# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BuildLogStream
extends Node
## Follows one build's log straight from the API: `POST api/v1/builds/{build}/log` answers an
## NDJSON stream, the whole log so far first, then every chunk as it lands, and closes once the
## build has left the building state; empty strings are keepalives. The stream is read as it
## arrives (an HTTPClient polled every frame), so the pane grows with the log. A stream the server
## cut while the build still builds is opened again after RETRY seconds (it starts over with the
## whole log). `state` is pure and apply() is where a line lands, so both are testable.

signal updated(state: Dictionary)

const RETRY := 3.0
const CHUNK := 65536
const UUID := "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
const PATH := "api/v1/builds/%s/log"
const WAITING := [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING]
const BROKEN := {
	HTTPClient.STATUS_CANT_RESOLVE: "cannot resolve the host",
	HTTPClient.STATUS_CANT_CONNECT: "cannot connect",
	HTTPClient.STATUS_CONNECTION_ERROR: "stream cut",
	HTTPClient.STATUS_TLS_HANDSHAKE_ERROR: "TLS handshake failed",
}

## The API's base URL ("" in a replay: nothing is followed) and the bearer token.
var base := ""
var token := ""
var id := ""
var state := fresh()
var _client: HTTPClient = null
var _path := ""
var _buffer := PackedByteArray()
var _code := 0
var _error_body := PackedByteArray()
var _sent := false
var _retry := -1.0


static func fresh() -> Dictionary:
	return {"text": "", "done": false, "error": "", "chunks": 0, "connects": 0}


## The build's uuid in a picked body's id (a build's is `evaluation/build`), lower case; "" when
## the id is not one (a replay's made-up ids have no log to fetch).
static func uuid_of(body_id: String) -> String:
	var last := body_id.get_slice("/", body_id.get_slice_count("/") - 1).to_lower()
	return last if RegEx.create_from_string(UUID).search(last) else ""


## Where the stream is: the base's host and port (80 or 443 unless given), whether it is https,
## and the request path with the base's own path prefix kept.
static func endpoint(base_: String, id_: String) -> Dictionary:
	var tls := base_.begins_with("https://")
	var rest := base_.trim_prefix("https://").trim_prefix("http://")
	var slash := rest.find("/")
	var authority := rest if slash < 0 else rest.left(slash)
	var prefix := "" if slash < 0 else rest.substr(slash).rstrip("/")
	var host := authority
	var port := 443 if tls else 80
	if authority.begins_with("["):
		var close := authority.find("]")
		host = authority.substr(1, close - 1)
		if authority.length() > close + 1 and authority[close + 1] == ":":
			port = authority.substr(close + 2).to_int()
	elif ":" in authority:
		host = authority.get_slice(":", 0)
		port = authority.get_slice(":", 1).to_int()
	return {"host": host, "port": port, "tls": tls, "path": "%s/%s" % [prefix, PATH % id_]}


## The whole lines in a byte buffer and the bytes after the last line end (a chunk can cut a line,
## even a character): [lines, rest].
static func split_lines(buffer: PackedByteArray) -> Array:
	var last := buffer.rfind(10)
	if last < 0:
		return [PackedStringArray(), buffer]
	return [buffer.slice(0, last).get_string_from_utf8().split("\n"), buffer.slice(last + 1)]


## An NDJSON line lands on the state: a string joins the text (an empty one is a keepalive and
## changes nothing), an object with an error names it, anything else is ignored.
static func apply(state_: Dictionary, line: String) -> Dictionary:
	var next := state_.duplicate()
	var json := JSON.new()
	if json.parse(line) != OK:
		return next
	var decoded: Variant = json.data
	if decoded is String:
		if decoded != "":
			next["text"] = str(state_["text"]) + decoded
			next["chunks"] = int(state_["chunks"]) + 1
			next["error"] = ""
	elif decoded is Dictionary and (decoded.has("error") or decoded.has("message")):
		next["error"] = str(decoded.get("error", decoded.get("message")))
	return next


func following() -> bool:
	return id != ""


func follows(id_: String) -> bool:
	return id == id_


## Starts following a build's log (nothing without a base): the state starts over and the stream
## opens at once.
func follow(id_: String) -> void:
	stop()
	if base == "" or id_ == "":
		return
	id = id_
	state = fresh()
	_open()


func stop() -> void:
	id = ""
	_retry = -1.0
	_close()


func _open() -> void:
	_close()
	var point := endpoint(base, id)
	_path = point["path"]
	_buffer = PackedByteArray()
	_error_body = PackedByteArray()
	_code = 0
	_sent = false
	_retry = -1.0
	_client = HTTPClient.new()
	_client.read_chunk_size = CHUNK
	state["connects"] = int(state["connects"]) + 1
	var error := _client.connect_to_host(point["host"], point["port"], TLSOptions.client() if point["tls"] else null)
	if error != OK:
		_fail("cannot connect (%s)" % error_string(error), false)


func _close() -> void:
	if _client:
		_client.close()
		_client = null


func _process(delta: float) -> void:
	if id == "":
		return
	if _client == null:
		if _retry >= 0.0:
			_retry -= delta
			if _retry < 0.0:
				_open()
		return
	_client.poll()
	var status := _client.get_status()
	if status in WAITING:
		return
	if BROKEN.has(status):
		_fail(BROKEN[status], _sent)
	elif status == HTTPClient.STATUS_CONNECTED:
		if not _sent:
			_send()
		else:
			_finish()
	elif status == HTTPClient.STATUS_BODY:
		if _code == 0:
			_code = _client.get_response_code()
		_receive(_client.read_response_body_chunk())
	elif status == HTTPClient.STATUS_DISCONNECTED:
		_finish()


func _send() -> void:
	var headers := Endpoints.bearer(token)
	headers.append("Accept: application/x-ndjson")
	var error := _client.request(HTTPClient.METHOD_POST, _path, headers)
	if error != OK:
		_fail("cannot send the request (%s)" % error_string(error), false)
	else:
		_sent = true


func _receive(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		return
	if _code != HTTPClient.RESPONSE_OK:
		_error_body.append_array(bytes)
		return
	_buffer.append_array(bytes)
	var parts := split_lines(_buffer)
	_buffer = parts[1]
	var before := state
	for line in parts[0]:
		state = apply(state, line)
	if state != before:
		updated.emit(state)


## The server closed the stream: the build has left the building state (the log is whole), or it
## refused the request.
func _finish() -> void:
	if not _buffer.is_empty():
		state = apply(state, _buffer.get_string_from_utf8())
		_buffer = PackedByteArray()
	if _code != 0 and _code != HTTPClient.RESPONSE_OK:
		var message: Variant = ApiSource.message(_error_body.get_string_from_utf8())
		state["error"] = "HTTP %d%s" % [_code, (": %s" % message) if message is String and message else ""]
	state["done"] = true
	_close()
	updated.emit(state)


## The link failed: a stream cut after it started is opened again after RETRY seconds (the server
## sends the whole log again, so the text starts over); a connection that never came is given up.
func _fail(reason: String, retry: bool) -> void:
	_close()
	state["error"] = reason + (" · reconnecting" if retry else "")
	if retry:
		state["text"] = ""
		_retry = RETRY
	else:
		state["done"] = true
	updated.emit(state)

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## Talks to a control server: polls its state (`GET /control/state`, guarded like the other polls)
## and sends the panel's requests (`POST /control/{select,armed,arm,fire}`), each answered through
## `answered` with the server's JSON, or `{"error": ...}` when it refused or did not answer; a read
## of another path (`GET /control/result?...`) comes back through `fetched` the same way.
class_name ControlPoll
extends Node

signal state_ready(controls: Controls)
signal answered(path: String, ok: bool, answer: Dictionary)
signal fetched(path: String, ok: bool, answer: Dictionary)
## The answer to a request of the resolve view (`ask`, `read`): never through the desk.
signal replied(path: String, ok: bool, answer: Dictionary)
## A probe (a URL derived from the server's) found no control server there: the polling has stopped.
signal server_absent(reason: String)

const KEY := "control"
const STATE_PATH := "/control/state"
const HEADERS := ["Content-Type: application/json"]
const REQUEST_TIMEOUT := 20.0
## The header a change of the resolve view carries its key in.
const KEY_HEADER := "X-Dispatch-Key"

var _base: String
## Whether the URL is a probe (derived, not given): a 404 on the state ends the polling (`absent`).
var probe := false
var absent := false
var _timer := Timer.new()
var _watch := Timer.new()
var _guard := PollGuard.new()
var _failure := ""


func _init(url: String, interval: float, p_probe: bool = false) -> void:
	_base = base_of(url)
	probe = p_probe
	_timer.wait_time = interval
	_watch.wait_time = ApiSource.WATCH_INTERVAL
	_watch.autostart = true
	_watch.timeout.connect(_reap)
	add_child(_watch)


func _ready() -> void:
	add_child(_timer)
	_timer.timeout.connect(poll)
	_timer.start()
	poll()


## The server's base from the URL given: a trailing `/` or `/control` is dropped.
static func base_of(url: String) -> String:
	var base := url.rstrip("/")
	if base.ends_with("/control"):
		base = base.left(base.length() - "/control".length())
	return base


func url_of(path: String) -> String:
	return _base + path


## Seconds the server has failed to answer the state poll, 0 while it answers.
func failing_for() -> float:
	return _guard.failing_for(ApiSource.now())


## The link is known to answer again (LinkWatch): a poll waiting out a failure's pause asks now.
func retry_now() -> void:
	if absent or not _guard.failing():
		return
	_guard.release()
	poll()


func poll() -> void:
	var now := ApiSource.now()
	if _guard.running(KEY) or _guard.held(KEY, now):
		return
	var request := HTTPRequest.new()
	request.timeout = PollGuard.LONGEST_REQUEST
	request.max_redirects = 0
	add_child(request)
	_guard.begin(KEY, request, now)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_done(request, "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code], body, code))
	var error := request.request(url_of(STATE_PATH))
	if error != OK:
		_done(request, error_string(error), PackedByteArray())


## Sends a request; the answer (or the refusal) comes back through `answered`.
func post(path: String, body: Dictionary) -> void:
	var request := HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		request.queue_free()
		answered.emit(path, result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK, answer_of(result, code, bytes.get_string_from_utf8())))
	var error := request.request(url_of(path), HEADERS, HTTPClient.METHOD_POST, JSON.stringify(body))
	if error != OK:
		request.queue_free()
		answered.emit(path, false, {"error": error_string(error)})


## Reads a path; the answer comes back through `fetched` (never through the desk).
func fetch(path: String) -> void:
	var request := HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		request.queue_free()
		fetched.emit(path, result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK, answer_of(result, code, bytes.get_string_from_utf8())))
	var error := request.request(url_of(path))
	if error != OK:
		request.queue_free()
		fetched.emit(path, false, {"error": error_string(error)})


## A request of the resolve view: a POST of `body` to `path`, with `key` as the `X-Dispatch-Key`
## header when one is given; the answer comes back through `replied`.
func ask(path: String, body: Dictionary, key: String = "") -> void:
	_resolve(path, HTTPClient.METHOD_POST, JSON.stringify(body), key)


## A read of the resolve view's; the answer comes back through `replied`.
func read(path: String) -> void:
	_resolve(path, HTTPClient.METHOD_GET, "", "")


func _resolve(path: String, method: int, text: String, key: String) -> void:
	var request := HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		request.queue_free()
		var answer := answer_of(result, code, bytes.get_string_from_utf8())
		answer["http"] = code
		replied.emit(path, result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK, answer))
	var headers := PackedStringArray(HEADERS)
	if not key.is_empty():
		headers.append("%s: %s" % [KEY_HEADER, key])
	var error := request.request(url_of(path), headers, method, text)
	if error != OK:
		request.queue_free()
		replied.emit(path, false, {"error": error_string(error)})


## The server's JSON for an answer, with an `error` line when the request failed and it gave none.
static func answer_of(result: int, code: int, text: String) -> Dictionary:
	var decoded: Variant = EventDecoder.decode(text)
	var answer: Dictionary = decoded if decoded is Dictionary else {}
	if (result != HTTPRequest.RESULT_SUCCESS or code != HTTPClient.RESPONSE_OK) and not answer.has("error"):
		answer["error"] = "no answer (result %d, HTTP %d)" % [result, code]
	return answer


func _done(request: HTTPRequest, failure: String, body: PackedByteArray, code: int = 0) -> void:
	if not _guard.owns(KEY, request):
		return
	_guard.finish(KEY, failure.is_empty(), ApiSource.now())
	request.queue_free()
	_record_failure(failure)
	if probe and not absent and code in FleetPoll.GONE_CODES:
		absent = true
		_timer.stop()
		server_absent.emit("HTTP %d" % code)
		return
	if not failure:
		var controls := Controls.parse(EventDecoder.decode(body.get_string_from_utf8()))
		controls.received = ApiSource.now()
		state_ready.emit(controls)


func _reap() -> void:
	for dropped in _guard.reap(ApiSource.now()):
		dropped[1].queue_free()
		_record_failure(dropped[2])


func _record_failure(failure: String) -> void:
	if not failure:
		_failure = ""
	elif _failure != failure:
		_failure = failure
		if probe:
			print_verbose("Control server request to %s failed: %s" % [_base, failure])  # a server nobody asked for by name: no word of it unless asked
		else:
			push_warning("Control server request to %s failed: %s" % [_base, failure])

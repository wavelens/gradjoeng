# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LogTail
extends Node
## Follows one log through the bridge that serves the fleet feed (`GET /log/<kind>/<uuid>` on the
## same base): a build's log or an exec job's. The first poll asks for the newest WINDOW characters
## (`since=-1`), then the text past the cursor every INTERVAL seconds while the log grows, until the
## bridge says it is done; `fetch` asks for a window of the whole log (`from=N&limit=N`, the bridge
## spools it) when the console pages back. Each document goes out through `updated` as it came
## (the output pane's window merges them); the tail keeps no text, only the cursor and the counts.
## The console's own bearer goes along (the bridge reads with it, or with its own account without
## one). One request in flight at a time; `state` is pure and apply() is where a document lands,
## so both are testable.

signal updated(state: Dictionary)

const INTERVAL := 1.0
const REQUEST_TIMEOUT := 20.0
const UUID := "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
## The kinds of body with a log to tail (the bridge's path names them the same).
const KINDS := ["build", "exec"]
## Characters of the newest part asked for first.
const WINDOW := 32768
## The `from` of a fetch that asks for the newest window.
const NEWEST := -1

## The bridge's base URL ("" without a fleet feed: nothing is followed).
var base := ""
var token := ""
var kind := ""
var id := ""
var state := fresh()
var _timer := Timer.new()
var _request: HTTPRequest = null
## A window asked for while a request was in flight: [from, limit], sent when it lands.
var _pending := []


func _init() -> void:
	_timer.wait_time = INTERVAL
	_timer.timeout.connect(poll)
	add_child(_timer)


## The state: `cursor` where the next tail read starts, `from` and `text` the document that landed
## last, `head` the first character the bridge still serves, `truncated` when that is past 0.
static func fresh() -> Dictionary:
	return {"cursor": NEWEST, "from": 0, "text": "", "head": 0, "done": false, "error": "", "truncated": false, "polls": 0}


## The bridge's base from the fleet feed's URL: a trailing `/` or `/fleet` is dropped.
static func bridge_base(fleet_url: String) -> String:
	var base_ := fleet_url.rstrip("/")
	if base_.ends_with(Cli.FLEET_PATH):
		base_ = base_.left(base_.length() - Cli.FLEET_PATH.length())
	return base_


## The Gradient uuid in a body's id (a build's is `evaluation/build`, an exec job's `exec:<uuid>`),
## lower case; "" when the id is not one (a replay's made-up ids have no log to fetch).
static func uuid_of(body_id: String) -> String:
	var last := body_id.get_slice("/", body_id.get_slice_count("/") - 1)
	last = last.get_slice(":", last.get_slice_count(":") - 1).to_lower()
	return last if RegEx.create_from_string(UUID).search(last) else ""


## A tail's error in the operator's words: a 404 or 403 means the account the bridge reads with
## cannot see the build (it is not gone), anything else as the bridge said it.
static func error_text(error: String) -> String:
	if error.begins_with("HTTP 404") or error.begins_with("HTTP 403"):
		return "log not visible to the reading account (%s)" % error.substr(0, 8)
	return error


## The tail read's path: the text from the cursor, or the newest WINDOW characters (cursor -1).
static func path_of(kind_: String, id_: String, cursor: int) -> String:
	if cursor < 0:
		return "/log/%s/%s?since=-1&limit=%d" % [kind_, id_, WINDOW]
	return "/log/%s/%s?since=%d" % [kind_, id_, cursor]


## A window's path: `limit` characters from `from` (the newest `limit` when from is NEWEST).
static func window_path(kind_: String, id_: String, from: int, limit: int) -> String:
	if from < 0:
		return "/log/%s/%s?since=-1&limit=%d" % [kind_, id_, maxi(limit, 1)]
	return "/log/%s/%s?from=%d&limit=%d" % [kind_, id_, from, maxi(limit, 1)]


## A document of the bridge lands on the state: its text and `from` as they came (a window of the
## whole), the cursor from the bridge (the next tail read starts there), the head and the flags.
static func apply(state_: Dictionary, document: Dictionary) -> Dictionary:
	var next := state_.duplicate()
	var from := int(document.get("from", 0))
	var text := str(document.get("text", ""))
	next["from"] = from
	next["text"] = text
	next["cursor"] = maxi(int(document.get("cursor", from + text.length())), maxi(int(state_["cursor"]), 0))
	next["head"] = int(document.get("head", 0))
	next["truncated"] = bool(document.get("truncated", false)) or int(next["head"]) > 0
	next["done"] = bool(document.get("done", false))
	next["error"] = str(document.get("error", ""))
	next["polls"] = int(state_["polls"]) + 1
	return next


func following() -> bool:
	return id != ""


func follows(kind_: String, id_: String) -> bool:
	return kind == kind_ and id == id_


## Starts following a log (nothing without a bridge base): the state starts over and the first
## poll (the newest window) goes out at once.
func follow(kind_: String, id_: String) -> void:
	stop()
	if base == "" or id_ == "":
		return
	kind = kind_
	id = id_
	state = fresh()
	if is_inside_tree():
		_timer.start()
	poll()


func stop() -> void:
	kind = ""
	id = ""
	_pending = []
	_timer.stop()
	if _request:
		_request.queue_free()
		_request = null


## The tail read: the text past the cursor (the newest window first).
func poll() -> void:
	if id == "" or _request != null:
		return
	_send(path_of(kind, id, int(state["cursor"])))


## A window of the whole log (the console paging back); sent once the request in flight lands.
func fetch(from: int, limit: int) -> void:
	if id == "":
		return
	if _request != null:
		_pending = [from, limit]
		return
	_send(window_path(kind, id, from, limit))


func _send(path: String) -> void:
	var request := HTTPRequest.new()
	request.timeout = REQUEST_TIMEOUT
	request.max_redirects = 0
	add_child(request)
	_request = request
	var asked_kind := kind
	var asked_id := id
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		_done(request, asked_kind, asked_id, result, code, bytes))
	var error := request.request(base + path, Endpoints.bearer(token))
	if error != OK:
		_done(request, asked_kind, asked_id, HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray())


func _done(request: HTTPRequest, asked_kind: String, asked_id: String, result: int, code: int, bytes: PackedByteArray) -> void:
	if request == _request:
		_request = null
	request.queue_free()
	if not follows(asked_kind, asked_id):
		return
	var decoded: Variant = EventDecoder.decode(bytes.get_string_from_utf8())
	var document: Dictionary = decoded if decoded is Dictionary else {}
	if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK:
		state = apply(state, document)
	else:
		state["error"] = str(document.get("error", "no answer (result %d, HTTP %d)" % [result, code]))
		state["text"] = ""
		state["polls"] = int(state["polls"]) + 1
		if code == HTTPClient.RESPONSE_BAD_REQUEST or code == HTTPClient.RESPONSE_NOT_FOUND:
			state["done"] = true
	if state["done"] and _pending.is_empty():
		_timer.stop()
	updated.emit(state)
	if not _pending.is_empty() and _request == null and id != "":
		var pending: Array = _pending
		_pending = []
		fetch(int(pending[0]), int(pending[1]))

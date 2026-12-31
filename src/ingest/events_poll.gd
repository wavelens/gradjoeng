# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## Polls the operator's event stream (`GET <url>?since=N&wait=S`, a long-poll that answers as
## soon as a newer line exists), guarded like the other polls; each answer lands as a Dictionary.
class_name EventsPoll
extends Node

signal events_ready(answer: Dictionary)
## A probe (a URL derived from the server's) found no event stream there: the polling has stopped.
signal stream_absent(reason: String)

const KEY := "events"
## Seconds the server may hold a poll: under the guard's stall limit.
const WAIT := 8.0

var cursor := 0
var _url: String
## Whether the URL is a probe (derived, not given): a 404 ends the polling (`absent`).
var probe := false
var absent := false
var _timer := Timer.new()
var _watch := Timer.new()
var _guard := PollGuard.new()
var _failure := ""


func _init(url: String, interval: float, p_probe: bool = false) -> void:
	_url = url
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


## The poll's URL for a cursor: the query joins what the URL already has.
static func url_for(base: String, since: int, wait: float) -> String:
	return "%s%ssince=%d&wait=%d" % [base, "&" if "?" in base else "?", since, int(wait)]


## Seconds the stream has failed to answer, 0 while it answers.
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
	var error := request.request(url_for(_url, cursor, WAIT))
	if error != OK:
		_done(request, error_string(error), PackedByteArray())


func _done(request: HTTPRequest, failure: String, body: PackedByteArray, code: int = 0) -> void:
	if not _guard.owns(KEY, request):
		return
	_guard.finish(KEY, failure.is_empty(), ApiSource.now())
	request.queue_free()
	_record_failure(failure)
	if probe and not absent and code in FleetPoll.GONE_CODES:
		absent = true
		_timer.stop()
		stream_absent.emit("HTTP %d" % code)
		return
	if failure:
		return
	var answer: Variant = EventDecoder.decode(body.get_string_from_utf8())
	if answer is Dictionary:
		cursor = maxi(cursor, int(answer.get("cursor", cursor)))
		events_ready.emit(answer)


func _reap() -> void:
	for dropped in _guard.reap(ApiSource.now()):
		dropped[1].queue_free()
		_record_failure(dropped[2])


func _record_failure(failure: String) -> void:
	if not failure:
		_failure = ""
	elif _failure != failure:
		_failure = failure
		push_warning("Event stream request to %s failed: %s" % [_url, failure])

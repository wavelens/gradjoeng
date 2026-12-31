# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ApiSource
extends Node

signal effects_ready(effects: Array)

const WATCH_INTERVAL := 1.0

var _base: String
var _headers: PackedStringArray
var _guard := PollGuard.new()
var _failures := {}
var _watch := Timer.new()


func _init(base: String, token: String) -> void:
	_base = base
	_headers = Endpoints.bearer(token)
	_watch.wait_time = WATCH_INTERVAL
	_watch.autostart = true
	_watch.timeout.connect(_reap)
	add_child(_watch)


static func message(body: String) -> Variant:
	var response: Variant = EventDecoder.decode(body)
	return response.get("message") if response is Dictionary else null


static func rows(list: Variant) -> Array:
	return list.filter(func(row): return row is Dictionary) if list is Array else []


## The clock every poll, panel and countdown reads: the system's, or the moment the console was
## paused at while it is paused (`frozen_at` >= 0), so nothing ages during a pause.
static var frozen_at := -1.0


static func now() -> float:
	return frozen_at if frozen_at >= 0.0 else Time.get_unix_time_from_system()


## The API link's round trip now (PollGuard.round_trip), and whether late answers are arriving.
func round_trip() -> float:
	return _guard.round_trip(now())


func arriving() -> bool:
	return _guard.arriving(now())


## Seconds the API has failed to answer, 0 while it answers.
func failing_for() -> float:
	return _guard.failing_for(now())


## Seconds until the next try of a failed request, 0 when none waits.
func retry_in() -> float:
	return _guard.retry_in(now())


## Why a request fails now, in the words of its warning ("" while every path answers).
func failure() -> String:
	return "" if _failures.is_empty() else str(_failures.values()[0])


## The link is known to answer again (LinkWatch): the paths waiting out a failure's pause may be
## asked now (the owner's next poll asks them).
func release() -> void:
	_guard.release()


func _fetch(path: String, headers: PackedStringArray, on_message: Callable) -> void:
	var key := [path, headers.is_empty()]
	if _guard.running(key) or _guard.held(key, now()):
		return
	var request := HTTPRequest.new()
	request.timeout = PollGuard.LONGEST_REQUEST
	request.max_redirects = 0
	add_child(request)
	_guard.begin(key, request, now())
	request.request_completed.connect(func(result: int, code: int, _headers_received: PackedStringArray, body: PackedByteArray) -> void:
		_done(key, request, "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code], body, on_message))
	var error := request.request(Endpoints.api_url(_base, path), headers)
	if error != OK:
		_done(key, request, error_string(error), PackedByteArray(), on_message)


func _done(key: Array, request: HTTPRequest, failure: String, body: PackedByteArray, on_message: Callable) -> void:
	if not _guard.owns(key, request):
		return
	_guard.finish(key, failure.is_empty(), now())
	request.queue_free()
	_record_request_failure(key, failure)
	if not failure:
		on_message.call(message(body.get_string_from_utf8()))


## Drops the requests that stopped receiving, so a dead link never pins a path.
func _reap() -> void:
	for dropped in _guard.reap(now()):
		dropped[1].queue_free()
		_record_request_failure(dropped[0], dropped[2])


func _record_request_failure(key: Array, failure: String) -> void:
	if not failure:
		_failures.erase(key)
	elif _failures.get(key) != failure:
		_failures[key] = failure
		push_warning("Request to %s failed: %s" % [key[0], failure])

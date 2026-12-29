# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## Polls the fleet feed: a JSON snapshot of hosts and jobs, see README. The feed is asked for a
## lean document (`?lean=1`): a feed that honours it leaves its long `substitutions` and `cached`
## lists out, and the poll follows them through the `/substitutions` and `/cached` routes beside
## the feed, asking each time only for the rows since the newest it saw (they come as
## `rows_ready`), so a poll stays small; a feed that ignores the flag answers whole and is read
## as it is. A route the feed does not serve (404) is left alone from then on.
class_name FleetPoll
extends Node

signal fleet_ready(fleet: Fleet)
## The rows of a lean feed's routes: `kind` is "substitutions" (Fleet.Substitution) or "cached" (Fleet.Cached).
signal rows_ready(kind: String, rows: Array)

const KEY := "fleet"
const ROUTES := ["substitutions", "cached"]

var _url: String
var _timer := Timer.new()
var _watch := Timer.new()
var _guard := PollGuard.new()
var _failures := {}
## The newest row time each route served, asked from next time ("" asks for every row).
var since := {"substitutions": "", "cached": ""}
## The routes the feed answered 404 to: not asked again.
var missing := {}


func _init(url: String, interval: float) -> void:
	_url = url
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


## Seconds the feed has failed to answer, 0 while it answers.
func failing_for() -> float:
	return _guard.failing_for(ApiSource.now())


func poll() -> void:
	_request(KEY, Fleet.lean_url(_url))


## The URL a route is asked at: beside the feed, from the newest row time seen.
func route_url(route: String) -> String:
	return Fleet.sibling_url(_url, route) + "?since=" + str(since.get(route, "")).uri_encode()


func _request(key: String, url: String) -> void:
	var now := ApiSource.now()
	if _guard.running(key) or _guard.held(key, now):
		return
	var request := HTTPRequest.new()
	request.timeout = PollGuard.LONGEST_REQUEST
	request.max_redirects = 0
	add_child(request)
	_guard.begin(key, request, now)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		_done(key, request, "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code], body, code))
	var error := request.request(url)
	if error != OK:
		_done(key, request, error_string(error), PackedByteArray())


func _done(key: String, request: HTTPRequest, failure: String, body: PackedByteArray, code: int = 0) -> void:
	if not _guard.owns(key, request):
		return
	var gone := key != KEY and code == HTTPClient.RESPONSE_NOT_FOUND
	if gone:
		missing[key] = true
	_guard.finish(key, failure.is_empty() or gone, ApiSource.now())
	request.queue_free()
	_record_failure(key, "" if gone else failure)
	if failure:
		return
	var document: Variant = EventDecoder.decode(body.get_string_from_utf8())
	if key == KEY:
		var fleet := Fleet.parse(document)
		fleet_ready.emit(fleet)
		if fleet.lean:
			for route in ROUTES:
				if not missing.has(route):
					_request(route, route_url(route))
	elif document is Dictionary:
		var newest := str(document.get("newest", ""))
		if newest:
			since[key] = newest
		rows_ready.emit(key, Fleet.substitutions_of(document.get("rows")) if key == "substitutions" else Fleet.cached_of(document.get("rows")))


func _reap() -> void:
	for dropped in _guard.reap(ApiSource.now()):
		dropped[1].queue_free()
		_record_failure(str(dropped[0]), dropped[2])


func _record_failure(key: String, failure: String) -> void:
	if not failure:
		_failures.erase(key)
	elif _failures.get(key, "") != failure:
		_failures[key] = failure
		push_warning("Fleet feed request to %s failed: %s" % [_url if key == KEY else Fleet.sibling_url(_url, key), failure])

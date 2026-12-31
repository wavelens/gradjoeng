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
## A probe (a feed URL derived from the server's) answered definitively that there is no feed
## there: a 404 (or the like), or a page that is no feed document; the polling has stopped.
signal feed_absent(reason: String)
## The rows of a lean feed's routes: `kind` is "substitutions" (Fleet.Substitution) or "cached" (Fleet.Cached).
signal rows_ready(kind: String, rows: Array)
## A feed's answer to a note posted beside it (`post`): the route, whether it was taken (HTTP
## 200 and `ok` not false) and the answer's document ({error} when there was none to read).
signal posted(route: String, ok: bool, answer: Dictionary)

const KEY := "fleet"
const ROUTES := ["substitutions", "cached"]
## The answers that settle a probe: nothing is served at the path.
const GONE_CODES := [HTTPClient.RESPONSE_NOT_FOUND, HTTPClient.RESPONSE_METHOD_NOT_ALLOWED, HTTPClient.RESPONSE_GONE, HTTPClient.RESPONSE_NOT_IMPLEMENTED]
const NOT_A_FEED := "not a fleet feed"

var _url: String
## The key the feed wants with a note (`--dispatch-key-file`); "" when this console has none.
## It is sent in the note's header and never shown, logged or put in a URL.
var note_key := ""
## Whether the URL is a probe (derived, not given): a definitive no ends the polling (`absent`).
var probe := false
var absent := false
var _timer := Timer.new()
var _watch := Timer.new()
var _guard := PollGuard.new()
## The digest of the fleet held (the feed's `digest`) and the fleet itself: the next poll asks with
## `have=<digest>` and a feed that knows the parameter answers `{unchanged: true}` in a few bytes
## while nothing changed.
var _digest := ""
var _last: Fleet = null
var _failures := {}
## The newest row time each route served, asked from next time ("" asks for every row).
var since := {"substitutions": "", "cached": ""}
## The routes the feed answered 404 to: not asked again.
var missing := {}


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


## Seconds the feed has failed to answer, 0 while it answers.
func failing_for() -> float:
	return _guard.failing_for(ApiSource.now())


## Why the feed's own document fails now ("" while it answers).
func failure() -> String:
	return str(_failures.get(KEY, ""))


## The link is known to answer again (LinkWatch): a poll waiting out a failure's pause asks now.
func retry_now() -> void:
	if absent or not _guard.failing():
		return
	_guard.release()
	poll()


func poll() -> void:
	_request(KEY, Fleet.lean_url(_url) + ("&have=" + _digest if _digest and _last else ""))


## The headers of a note: JSON, and the feed's key (Dispatch.KEY_HEADER) when this console has one.
static func note_headers(key: String) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if key:
		headers.append("%s: %s" % [Dispatch.KEY_HEADER, key])
	return headers


## Posts a small JSON note to a route beside the feed (Dispatch.REQUEST_ROUTE: a request for
## the server's machine, which the feed only writes down) and tells the owner what the feed
## said (`posted`); the feed is polled again at once so the document that shows it comes soon.
## A feed that wants a key gets `note_key` in a header of this request alone.
func post(route: String, body: Dictionary = {}) -> void:
	var request := HTTPRequest.new()
	request.timeout = PollGuard.LONGEST_REQUEST
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, answer: PackedByteArray) -> void:
		request.queue_free()
		var document: Variant = EventDecoder.decode(answer.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
		posted.emit(route, post_ok(result, code, document), document if document is Dictionary else {"error": "no answer (result %d, HTTP %d)" % [result, code]})
		poll())
	var error := request.request(Fleet.sibling_url(_url, route), FleetPoll.note_headers(note_key), HTTPClient.METHOD_POST, JSON.stringify(body))
	if error != OK:
		request.queue_free()
		posted.emit.call_deferred(route, false, {"error": error_string(error)})


## Whether a posted note was taken: the request went through, the feed answered 200 and its
## document does not say `ok: false`.
static func post_ok(result: int, code: int, document: Variant) -> bool:
	if result != HTTPRequest.RESULT_SUCCESS or code != HTTPClient.RESPONSE_OK or not document is Dictionary:
		return false
	var said: Variant = document.get("ok", true)
	return not (said is bool and not said)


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
	var document: Variant = EventDecoder.decode(body.get_string_from_utf8()) if failure.is_empty() else null
	if key == KEY and failure.is_empty() and not Fleet.is_feed(document):
		failure = NOT_A_FEED
	_guard.finish(key, failure.is_empty() or gone, ApiSource.now())
	request.queue_free()
	_record_failure(key, "" if gone else failure)
	if key == KEY and probe and not absent and (code in GONE_CODES or failure == NOT_A_FEED):
		_give_up(failure if failure == NOT_A_FEED else "HTTP %d" % code)
		return
	if failure:
		return
	if key == KEY:
		var fleet := held(document, _last, ApiSource.now())
		if fleet == null:
			fleet = Fleet.parse(document)
			_digest = str(document.get("digest", "")) if document is Dictionary else ""
		_last = fleet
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


## The fleet a feed's `unchanged` answer stands for: the one already held (asked with `have=` its
## digest), its clocks set to the answer's; null for a whole document, or when nothing is held.
static func held(document: Variant, last: Fleet, now: float) -> Fleet:
	if last == null or not document is Dictionary or not document.get("unchanged") is bool or not document["unchanged"]:
		return null
	last.polled_at = str(document.get("polled_at", last.polled_at))
	last.received = now
	var stale: Variant = document.get("stale", false)
	last.stale = stale is bool and stale
	last.error = str(document.get("error", ""))
	return last


## A probe's definitive no: the polling stops and the owner hears of it once.
func _give_up(reason: String) -> void:
	absent = true
	_timer.stop()
	feed_absent.emit(reason)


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

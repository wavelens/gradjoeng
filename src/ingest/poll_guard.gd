# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## Keeps the polling loops honest: one request per key, a request that stops receiving bytes is
## dropped, a key that failed waits a growing pause before its next try, a key that answered slowly
## is polled less often, and the time since the link started failing is known for the HUD.
class_name PollGuard
extends RefCounted

## Seconds without new bytes before a request is dropped.
const STALL := 12.0
## Seconds a request may take in all, however steadily it receives.
const LONGEST_REQUEST := 90.0
## Pause after the first failure of a key; every further failure doubles it.
const FIRST_PAUSE := 1.0
## Longest pause between tries of a failing key.
const LONGEST_PAUSE := 30.0
## A key that took this long to answer waits that many times its duration before the next try.
const SLOW_FACTOR := 2.0

var _running := {}
var _pause := {}
var _held_until := {}
var _failing_since := -1.0
var _last_ok := -1.0
## How long the newest answer took, by key.
var _took := {}


func running(key: Variant) -> bool:
	return _running.has(key)


func owns(key: Variant, request: Variant) -> bool:
	return _running.has(key) and _running[key]["request"] == request


func held(key: Variant, now: float) -> bool:
	return _held_until.get(key, -INF) > now


## Registers a request that just started for the key.
func begin(key: Variant, request: Variant, now: float) -> void:
	_running[key] = {"request": request, "started": now, "progressed": now, "bytes": 0}


## Closes the key after its request ended; a failure starts or doubles the pause, a success clears it
## and a slow success paces the next try.
func finish(key: Variant, ok: bool, now: float) -> void:
	var entry: Dictionary = _running.get(key, {})
	_running.erase(key)
	if ok:
		_pause.erase(key)
		_held_until.erase(key)
		_failing_since = -1.0
		_last_ok = now
		var took: float = now - entry.get("started", now)
		_took[key] = took
		if took * SLOW_FACTOR > FIRST_PAUSE:
			_held_until[key] = now + minf(took * SLOW_FACTOR, LONGEST_PAUSE)
		return
	var pause: float = minf(_pause.get(key, FIRST_PAUSE / 2.0) * 2.0, LONGEST_PAUSE)
	_pause[key] = pause
	_held_until[key] = now + pause
	if _failing_since < 0.0:
		_failing_since = now


## Drops every request that received nothing for STALL seconds or ran for LONGEST_REQUEST; returns
## [key, request, reason] per dropped request, the request cancelled and the key put on pause.
func reap(now: float) -> Array:
	var dropped := []
	for key in _running.keys():
		var entry: Dictionary = _running[key]
		var bytes: int = entry["request"].get_downloaded_bytes()
		if bytes > entry["bytes"]:
			entry["bytes"] = bytes
			entry["progressed"] = now
		var reason := ""
		if now - entry["progressed"] >= STALL:
			reason = "no answer for %d s" % int(now - entry["progressed"])
		elif now - entry["started"] >= LONGEST_REQUEST:
			reason = "not finished after %d s" % int(now - entry["started"])
		if reason:
			entry["request"].cancel_request()
			dropped.append([key, entry["request"], reason])
			finish(key, false, now)
	return dropped


## The link's round trip as it is now: the longest of what each key's newest answer took and how
## long any request still running has taken (so a link that answers late shows it while it does).
func round_trip(now: float) -> float:
	var longest := 0.0
	for key in _took:
		longest = maxf(longest, _took[key])
	for key in _running:
		longest = maxf(longest, now - _running[key]["started"])
	return longest


## Whether a request still running is receiving bytes: the link is slow, not gone.
func arriving(now: float) -> bool:
	for key in _running:
		if _running[key]["bytes"] > 0 and now - _running[key]["progressed"] < STALL:
			return true
	return false


## Seconds since the first failure of the current outage, 0 while the link answers.
func failing_for(now: float) -> float:
	return now - _failing_since if _failing_since >= 0.0 else 0.0


## Seconds until the next try of any paused key, 0 when nothing waits.
func retry_in(now: float) -> float:
	var soonest := INF
	for key in _held_until:
		if _held_until[key] > now:
			soonest = minf(soonest, _held_until[key] - now)
	return 0.0 if soonest == INF else soonest


func pause_of(key: Variant) -> float:
	return _pause.get(key, 0.0)


## The link is known to answer again: the keys waiting out a failure's pause may try now. What
## each key's next failure would wait is kept, so a key that fails again waits longer still.
func release() -> void:
	for key in _pause:
		_held_until.erase(key)


## Whether a key is waiting out a failure's pause.
func failing() -> bool:
	return _failing_since >= 0.0

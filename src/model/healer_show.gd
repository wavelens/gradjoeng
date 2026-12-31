# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HealerShow
extends RefCounted
## What the scene shows of the healer (Healer). It has a station over the sun: nearly dark while
## it only watches, lit while it acts, red while its breaker is open, amber while the hour's
## budget is spent. An action the feed newly lists becomes an event with a clock of its own. A
## retry is a mend: a pulse travels from the station to the evaluation (travel()), a ring of
## stitches closes round it (stitch()), and it glows as it starts again (glow()). A failure it
## looked at and declined, or that a deny-list refused, is a short shake and dimming at the
## evaluation (shake(), fade()) with no pulse. One it could not retry for its budget or its
## breaker only flashes the station. An action already old when first seen (the list a console
## finds when it connects) plays nothing. Pure: the view draws.

## Seconds of a mend: the pulse's flight, then the stitches, then the glow.
const TRAVEL := 1.2
const STITCH := 1.7
const GLOW := 1.9
const MEND := TRAVEL + STITCH + GLOW
## Seconds of a decline's shake.
const DECLINE := 1.8
## Seconds the station flashes for an action without a body cue.
const FLASH := 1.5
## An action older than this (by the feed's own clock) when first seen plays nothing.
const FRESH := 45.0
const EASE := 1.0
## The most events alive at once (a flood shows these).
const EVENTS := 16
## How lit the station is while it only watches.
const WATCHING := 0.14
## Stitches in the closing ring.
const STITCHES := 12


class Event:
	var kind := ""
	var evaluation := ""
	var born := 0.0
	var seed := 0.0

	func life() -> float:
		match kind:
			Healer.RETRY:
				return HealerShow.MEND
			Healer.DECLINED, Healer.DENIED:
				return HealerShow.DECLINE
		return HealerShow.FLASH


var presence := 0.0
## Eased: the breaker open, the budget spent.
var alarm := 0.0
var spent := 0.0
var per_hour := 0
var used := 0
var events: Array[Event] = []
## How many mends and declines were ever played.
var mends := 0
var declines := 0
var _known := false
var _alarm := false
var _spent := false
var _seen := {}


func observe(healer: Healer, now: float) -> void:
	_known = healer != null and healer.known
	if not _known:
		_alarm = false
		_spent = false
		return
	_alarm = healer.breaker_open
	_spent = healer.spent()
	per_hour = healer.per_hour
	used = healer.used
	var listed := {}
	for action in healer.actions:
		var key := action.key()
		listed[key] = true
		if _seen.has(key):
			continue
		_seen[key] = true
		if healer.now - action.at > FRESH or not action.kind in [Healer.RETRY, Healer.DECLINED, Healer.DENIED, Healer.BUDGET, Healer.BREAKER]:
			continue
		if events.size() >= EVENTS:
			continue
		var event := Event.new()
		event.kind = action.kind
		event.evaluation = action.evaluation
		event.born = now
		event.seed = float(hash(key) % 1000) / 1000.0
		events.append(event)
		if event.kind == Healer.RETRY:
			mends += 1
		elif event.kind in [Healer.DECLINED, Healer.DENIED]:
			declines += 1
	for key in _seen.keys():
		if not listed.has(key):
			_seen.erase(key)


func update(dt: float, now: float) -> void:
	var rate := dt / EASE
	presence = move_toward(presence, 1.0 if _known else 0.0, rate)
	alarm = move_toward(alarm, 1.0 if _alarm else 0.0, rate)
	spent = move_toward(spent, 1.0 if _spent else 0.0, rate)
	var alive: Array[Event] = []
	for event in events:
		if now - event.born < event.life():
			alive.append(event)
	events = alive


func any() -> bool:
	return presence > 0.0


## How lit the station is at `now`: WATCHING at rest, full while an event runs (eased at both
## ends of it), at least most of the way while the breaker is open or the budget is spent.
func station(now: float) -> float:
	var light := WATCHING
	for event in events:
		var age := now - event.born
		var life := event.life()
		light = maxf(light, SolverShow.smooth(age / 0.25) * SolverShow.smooth((life - age) / 0.6))
	return maxf(light, 0.85 * maxf(alarm, spent))


## Where a mend's pulse is on its way (0 at the station, 1 at the body) `age` seconds in.
static func travel(age: float) -> float:
	return SolverShow.smooth(age / TRAVEL)


## How much of the ring of stitches is closed (0 none, 1 whole).
static func stitch(age: float) -> float:
	return SolverShow.smooth((age - TRAVEL * 0.85) / STITCH)


## The glow of the body starting again: nothing until the ring is closed, a quick rise, a slow fall.
static func glow(age: float) -> float:
	var into := age - TRAVEL - STITCH * 0.9
	if into <= 0.0 or age >= MEND:
		return 0.0
	return SolverShow.smooth(into / 0.3) * pow(1.0 - clampf(into / (MEND - TRAVEL - STITCH * 0.9), 0.0, 1.0), 1.6)


## The age an event is drawn at for all its life on a still screen (Calm): a mend with its ring
## of stitches whole round the body, a decline's ring at its fullest.
static func still_age(kind: String) -> float:
	return TRAVEL + STITCH if kind == Healer.RETRY else 0.12


## A decline's sideways shake (-1..1), dying away, and how much of its cue is left.
static func shake(age: float) -> float:
	return sin(age * 24.0) * pow(1.0 - clampf(age / (DECLINE * 0.6), 0.0, 1.0), 2.0)


static func fade(age: float) -> float:
	return SolverShow.smooth(age / 0.12) * (1.0 - SolverShow.smooth(age / DECLINE))

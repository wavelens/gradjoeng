# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Startup
extends RefCounted
## What the startup screen stands on: the feeds the console waits for (a lane each: a system's
## API, a system's fleet feed), and the turn of the logo's three rings. The screen covers the
## console from the first frame and never waits for every feed: it goes when every lane has had
## data, or SETTLE seconds after the first lane had some, or after WAIT seconds (`--startup-wait`)
## with none at all. A lane that is not in by then is a link that is down: the console starts
## without it, shows it as down where it shows links, and takes it in when it answers.

const CONNECTING := 0
const OK := 1
const FAILED := 2

## The rings click round as the node planner's do (SolverShow's click), one click a BEAT; through
## a phase of PHASE_BEATS beats the rings of one row of RESTS stand still, so one or two of the
## three are at rest at any time. The middle ring turns the other way. A click is a twelfth of a
## turn, half the angle between two corners of a hexagon: a ring at rest stands with a corner or
## a side straight up, so the three always nest about the same upright and level lines, corner
## over corner or corner over the middle of a side, as they do in the logo. (A finer click left
## them a few degrees off each other between those, which reads as rings that are bent.)
const CLICKS := 12
const BEAT := 0.34
const PHASE_BEATS := 5
const RESTS := [[0], [1, 2], [2], [0, 1], [1], [0, 2]]
const WAYS := [1, -1, 1]
const RINGS := 3
## A reason is cut to this many characters on the strip.
const REASON := 56
## Seconds the screen waits for a first answer of any feed before the console starts without one.
const WAIT := 4.0
const WAIT_MOST := 60.0
## Seconds the other lanes get after the first one is in (they are usually a moment behind).
const SETTLE := 1.0


class Lane:
	extends RefCounted
	var system := ""
	var kind := ""
	var state := Startup.CONNECTING
	var reason := ""


var lanes: Array[Lane] = []
## When the first lane had data (seconds since the screen came up; negative while none had).
var first_in := -1.0


func add(system: String, kind: String) -> Lane:
	var lane := Lane.new()
	lane.system = system
	lane.kind = kind
	lanes.append(lane)
	return lane


## A lane that turned out not to be there (a probed feed the server does not have) is no lane.
func drop(lane: Lane) -> void:
	lanes.erase(lane)


func set_state(lane: Lane, state: int, reason: String = "") -> void:
	lane.state = state
	lane.reason = short(reason) if state == FAILED else ""


## Every lane has had data (and so at once with no lane at all: a file, the demo).
func done() -> bool:
	for lane in lanes:
		if lane.state != OK:
			return false
	return true


## Whether any lane has had data.
func any_in() -> bool:
	for lane in lanes:
		if lane.state == OK:
			return true
	return false


## Whether the console starts now, `elapsed` seconds after the screen came up: every lane is in,
## or one has been for SETTLE seconds, or `wait` seconds have gone with none (the lanes still
## out are down links, taken in when they answer).
func ready(elapsed: float, wait: float = WAIT) -> bool:
	if done():
		return true
	if any_in():
		if first_in < 0.0:
			first_in = elapsed
		return elapsed - first_in >= minf(SETTLE, wait)
	return elapsed >= wait


## The lanes that are not in.
func out() -> Array[Lane]:
	var found: Array[Lane] = []
	for lane in lanes:
		if lane.state != OK:
			found.append(lane)
	return found


## Whether a system's lanes say it is down: one of them failed and none is in.
static func dark(of_system: Array) -> bool:
	var failed_ := false
	for lane: Lane in of_system:
		if lane.state == OK:
			return false
		failed_ = failed_ or lane.state == FAILED
	return failed_


## Whether one of a system's lanes is in.
static func lit(of_system: Array) -> bool:
	for lane: Lane in of_system:
		if lane.state == OK:
			return true
	return false


func failed() -> bool:
	for lane in lanes:
		if lane.state == FAILED:
			return true
	return false


## The systems in the order their first lane was added.
func systems() -> PackedStringArray:
	var names := PackedStringArray()
	for lane in lanes:
		if not names.has(lane.system):
			names.append(lane.system)
	return names


func lanes_of(system: String) -> Array[Lane]:
	var found: Array[Lane] = []
	for lane in lanes:
		if lane.system == system:
			found.append(lane)
	return found


## What a request's failure ("result R, HTTP C", as the polls word it) is in plain words on the
## strip: how the connection failed, or the answer's code; any other reason as it is.
const RESULTS := {
	HTTPRequest.RESULT_CANT_CONNECT: "refused",
	HTTPRequest.RESULT_CANT_RESOLVE: "unknown host",
	HTTPRequest.RESULT_CONNECTION_ERROR: "connection dropped",
	HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "TLS failed",
	HTTPRequest.RESULT_NO_RESPONSE: "no response",
	HTTPRequest.RESULT_TIMEOUT: "timed out",
}


static func plain(reason: String) -> String:
	var found := RegEx.create_from_string("^result (\\d+), HTTP (\\d+)$").search(reason)
	if found == null:
		return reason
	var result := found.get_string(1).to_int()
	if result == HTTPRequest.RESULT_SUCCESS:
		return "HTTP %s" % found.get_string(2)
	return RESULTS.get(result, reason)


static func short(reason: String) -> String:
	var line := reason.strip_edges().get_slice("\n", 0)
	return line if line.length() <= REASON else line.left(REASON - 1) + "…"


## Whether `ring` stands still through the beat `beat`.
static func resting(ring: int, beat: int) -> bool:
	return ring in RESTS[posmod(beat / PHASE_BEATS, RESTS.size())]


## The clicks `ring` has gone by `now` (seconds since the screen came up): whole between two
## clicks, on its way (SolverShow.snap) through the first CLICK seconds of a beat it moves in.
static func clicks_at(ring: int, now: float) -> float:
	if now <= 0.0:
		return 0.0
	var beat := int(now / BEAT)
	var cycle := PHASE_BEATS * RESTS.size()
	var moving := 0
	for phase in RESTS.size():
		if not ring in RESTS[phase]:
			moving += PHASE_BEATS
	var clicks := float(beat / cycle * moving)
	for past in range(beat / cycle * cycle, beat):
		if not resting(ring, past):
			clicks += 1.0
	if not resting(ring, beat):
		clicks += SolverShow.snap((now - beat * BEAT) / SolverShow.CLICK)
	return clicks


## The angle of `ring` at `now`, standing at 0 on a still screen.
static func angle_at(ring: int, now: float) -> float:
	return WAYS[ring] * clicks_at(ring, Calm.beat(now)) * TAU / CLICKS

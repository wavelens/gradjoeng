# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Startup
extends RefCounted
## What the startup screen stands on: the feeds the console waits for (a lane each: a system's
## API, a system's fleet feed), and the turn of the logo's three rings. The screen covers the
## console from the first frame until every lane has had data; a lane that cannot be reached
## keeps it up, with the reason.

const CONNECTING := 0
const OK := 1
const FAILED := 2

## The rings click round as the node planner's do (SolverShow's click and its count of clicks to
## a turn), one click a BEAT; through a phase of PHASE_BEATS beats the rings of one row of RESTS
## stand still, so one or two of the three are at rest at any time. The middle ring turns the
## other way.
const BEAT := 0.34
const PHASE_BEATS := 5
const RESTS := [[0], [1, 2], [2], [0, 1], [1], [0, 2]]
const WAYS := [1, -1, 1]
const RINGS := 3
## A reason is cut to this many characters on the strip.
const REASON := 56


class Lane:
	extends RefCounted
	var system := ""
	var kind := ""
	var state := Startup.CONNECTING
	var reason := ""


var lanes: Array[Lane] = []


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
	return WAYS[ring] * clicks_at(ring, Calm.beat(now)) * TAU / SolverShow.CLICKS

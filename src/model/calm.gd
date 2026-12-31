# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Calm
extends RefCounted
## The still screen of `--calm` (and `--screen-fx 0`): a change of state still shows, at once (a
## body at its new place, a new colour, a new number), and nothing loops, pulses, drifts or
## travels by itself, the bodies on their orbits included: each stands where it is and a new one
## takes its place at once. What draws a loop, an orbit among them, asks `beat` for its clock,
## what flies or eases to a place asks `jump` for its step, and the rest reads `on`.

static var on := false


## The clock of what loops (a pulse, a blink, a turn, a sweep, an orbit): `now`, and standing
## at 0 on a still screen.
static func beat(now: float) -> float:
	return 0.0 if on else now


## The seconds of a step for what flies or eases to a new place: `dt`, and on a still screen
## long enough to be there at once.
static func jump(dt: float) -> float:
	return 1.0e6 if on else dt

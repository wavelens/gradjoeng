# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Spacing
extends RefCounted
## How the scene re-lays itself when a count changes: every place eases to its new slot the same
## way (SETTLE per second of what is left, never faster than a cap), so nothing jumps when a
## worker, a job or a cache comes or goes. Pure.

## The share of the way left that a body covers per second.
const SETTLE := 2.5
## The fastest a body turns along a ring while it settles (radians per second).
const MAX_TURN := 0.9
## The fastest a place moves while it settles (world units per second).
const MAX_SPEED := 45.0
## Seconds a body takes to grow in when it appears and to shrink out before it leaves.
const GROW := 0.6
## The sizes a ring or an arc of places grows through (capacity).
const STEPS: Array[int] = [18, 24, 32, 40, 48, 64, 96, 128, 192, 256]


## The step from `from` towards `to` after `dt`: SETTLE of the way, at most `cap` per second.
static func step(from: float, to: float, dt: float, cap: float = MAX_SPEED) -> float:
	dt = Calm.jump(dt)  # a still screen: there at once
	var move := (to - from) * minf(dt * SETTLE, 1.0)
	return from + clampf(move, -cap * dt, cap * dt)


## The same along a circle: the short way round, at most MAX_TURN per second.
static func turn(from: float, to: float, dt: float, cap: float = MAX_TURN) -> float:
	dt = Calm.jump(dt)  # a still screen: there at once
	var move := wrapf(to - from, -PI, PI) * minf(dt * SETTLE, 1.0)
	return from + clampf(move, -cap * dt, cap * dt)


## The same for a place in space.
static func glide(from: Vector3, to: Vector3, dt: float, cap: float = MAX_SPEED) -> Vector3:
	dt = Calm.jump(dt)  # a still screen: there at once
	var move := (to - from) * minf(dt * SETTLE, 1.0)
	return from + move.limit_length(cap * dt)


## The turn of a whole ring that keeps its bodies closest to where they are: the mean of
## `angles[i] - slots[i]` around the circle (0 without any).
static func ring_turn(angles: PackedFloat32Array, slots: PackedFloat32Array) -> float:
	var sum := Vector2.ZERO
	for index in mini(angles.size(), slots.size()):
		sum += Vector2.from_angle(angles[index] - slots[index])
	return sum.angle() if sum.length() > 1e-6 else 0.0


## The radius of a ring that holds `count` bodies `pitch` apart (along the arc), never under `least`.
static func ring_of(count: int, pitch: float, least: float) -> float:
	return maxf(least, count * pitch / TAU)


## The van der Corput turn of `slot` (0, 1/2, 1/4, 3/4, 1/8, ...): a place on a round that
## depends on the slot alone, so a body keeps its place whoever else comes or goes, and any
## `count` first slots are spread over the whole round, never closer than 1 / (2 * count).
static func spread(slot: int) -> float:
	var turn := 0.0
	var step := 0.5
	var rest := slot
	while rest > 0:
		if rest & 1:
			turn += step
		step /= 2.0
		rest >>= 1
	return turn


## The places a ring or an arc is cut into for `count` bodies: the smallest of STEPS that holds
## them, with hysteresis against `current` (it grows as soon as it must and shrinks only once
## the bodies would fit half the step below), so a count hovering at a step's edge does not flip
## the layout between two sizes.
static func capacity(count: int, current: int = 0) -> int:
	var fit: int = STEPS[STEPS.size() - 1]
	for step in STEPS:
		if count <= step:
			fit = step
			break
	if current <= 0 or fit > current:
		return maxi(fit, count)
	for step in STEPS:
		if step < current and count <= step / 2:
			return maxi(fit, step) if fit >= step else step
	return current


## A slot's place counted out from the middle: 0, 1, -1, 2, -2, ...
static func centred(slot: int) -> int:
	return (slot + 1) / 2 * (1 if slot % 2 else -1)


## The index-th smallest free number: the first integer from 0 that `taken` does not hold.
static func free_slot(taken: Array) -> int:
	var slot := 0
	while taken.has(slot):
		slot += 1
	return slot

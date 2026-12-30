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


## The step from `from` towards `to` after `dt`: SETTLE of the way, at most `cap` per second.
static func step(from: float, to: float, dt: float, cap: float = MAX_SPEED) -> float:
	var move := (to - from) * minf(dt * SETTLE, 1.0)
	return from + clampf(move, -cap * dt, cap * dt)


## The same along a circle: the short way round, at most MAX_TURN per second.
static func turn(from: float, to: float, dt: float, cap: float = MAX_TURN) -> float:
	var move := wrapf(to - from, -PI, PI) * minf(dt * SETTLE, 1.0)
	return from + clampf(move, -cap * dt, cap * dt)


## The same for a place in space.
static func glide(from: Vector3, to: Vector3, dt: float, cap: float = MAX_SPEED) -> Vector3:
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


## The index-th smallest free number: the first integer from 0 that `taken` does not hold.
static func free_slot(taken: Array) -> int:
	var slot := 0
	while taken.has(slot):
		slot += 1
	return slot

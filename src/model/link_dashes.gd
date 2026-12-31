# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LinkDashes
extends RefCounted
## The dash pattern of an activity link (an evaluation to a fleet host building for it): dashes
## as long as the gaps between them, both scaled with the host's activity ring (DASH of its
## radius), marching from the evaluation to the host a dash length every DASH_SECONDS. The
## solar system's lanes draw it in their shader (the lane counts its periods along it, the
## shader's offset is the phase); the tree's overlay draws the same dashes along its lines
## (segments). Pure.

## A dash's length in ring radii, its share of a period (a dash and its gap), and the seconds a
## dash takes to travel its own length.
const DASH := 0.6
const FILL := 0.5
const DASH_SECONDS := 0.5


## The period (a dash and its gap) for a ring of `ring_radius` (world units or pixels).
static func period_for(ring_radius: float) -> float:
	return maxf(ring_radius, 1e-3) * DASH / FILL


## How far the pattern has marched at `time`, in periods (0..1): a dash length every DASH_SECONDS.
static func phase(time: float) -> float:
	return fposmod(Calm.beat(time) * FILL / DASH_SECONDS, 1.0)


## The dashes along a line of `length` with a `period`, the pattern shifted `phase` periods
## toward the line's end: [start, end, start, end, ...] in the line's units, clipped to it.
static func segments(length: float, period: float, phase: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	if length <= 0.0 or period <= 0.0:
		return result
	var dash := period * FILL
	var start := fposmod(phase, 1.0) * period - period
	while start < length:
		var from := maxf(start, 0.0)
		var to := minf(start + dash, length)
		if to > from:
			result.append(from)
			result.append(to)
		start += period
	return result

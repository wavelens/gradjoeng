# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Focus
extends RefCounted
## The one body held by a click: a worker, an evaluation, one of its builds or a cache. A click
## on another body moves the hold, a second click on the same body or a release clears it; a body
## that leaves the world hands the hold to its parent (a build's evaluation) or clears it. The
## body under the pointer is highlighted ahead of the held one (a preview); there is one
## highlight at a time. Pure.

## Pixels past a body's screen radius that still count as a click on it.
const REACH := 6.0

var kind := ""
var id := ""


func active() -> bool:
	return kind != ""


func is_on(p_kind: String, p_id: String) -> bool:
	return kind == p_kind and id == p_id


## Picks the body, or releases it when it is the one picked already; true while a body is picked after.
func toggle(p_kind: String, p_id: String) -> bool:
	if is_on(p_kind, p_id):
		release()
		return false
	kind = p_kind
	id = p_id
	return true


func release() -> void:
	kind = ""
	id = ""


## Hands the pick to another body (none for kind "").
func fall_back(p_kind: String, p_id: String) -> void:
	kind = p_kind
	id = p_id


## The body the pick falls back to when a picked body leaves the world: a build's evaluation, else
## none ([kind, id], kind "" for none).
static func parent_of(p_kind: String, p_id: String) -> PackedStringArray:
	if p_kind == "build" and "/" in p_id:
		return PackedStringArray(["evaluation", p_id.get_slice("/", 0)])
	return PackedStringArray(["", ""])


## The highlighted body ({kind, id}, {} for none): the one under the pointer, else the held one.
static func highlighted(hover: Dictionary, held_kind: String, held_id: String) -> Dictionary:
	if not hover.is_empty():
		return {"kind": hover["kind"], "id": hover["id"]}
	if held_kind:
		return {"kind": held_kind, "id": held_id}
	return {}


## The spot ({kind, id, center, radius} in screen pixels) under the point: among the bodies within
## reach, the smallest one (a build over the evaluation it orbits), then the nearest; {} when none.
static func nearest(spots: Array[Dictionary], point: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for spot in spots:
		var distance := point.distance_to(spot["center"])
		if distance > spot["radius"] + REACH:
			continue
		if best.is_empty() or spot["radius"] < best["radius"] or (spot["radius"] == best["radius"] and distance < best_distance):
			best = spot
			best_distance = distance
	return best

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Focus
extends RefCounted
## What the camera is locked on: a body picked by a click (the server, an evaluation, a build, a
## worker, a cache, a fleet moon), or the central body (the overview) when nothing is picked. The
## centre eases toward the body and keeps following it while it orbits; a second click on the same
## body or a release eases back to the centre; a body that leaves hands the lock to its parent (a
## build's evaluation) or the central body, easing from where it was. The camera is never on empty
## space. Pure.

## Seconds for the centre to close most of the gap to the body.
const SETTLE := 0.45
## Pixels past a body's screen radius that still count as a click on it.
const REACH := 6.0

var kind := ""
var id := ""
var anchor := Vector3.ZERO
var centre := Vector3.ZERO


## Whether a picked body is followed (false = the central body).
func active() -> bool:
	return kind != ""


func is_on(p_kind: String, p_id: String) -> bool:
	return kind == p_kind and id == p_id


## Focus the body, or release it when it is the one focused already; true while focused after.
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


## Hands the lock to another body (the central one for kind ""); the centre keeps easing from where
## it is, so the camera glides over instead of jumping.
func fall_back(p_kind: String, p_id: String) -> void:
	kind = p_kind
	id = p_id


## The body the lock falls back to when a followed body leaves the world: a build's evaluation,
## else the central body ([kind, id], kind "" for the centre).
static func parent_of(p_kind: String, p_id: String) -> PackedStringArray:
	if p_kind == "build" and "/" in p_id:
		return PackedStringArray(["evaluation", p_id.get_slice("/", 0)])
	if p_kind == "ship" and "#" in p_id:
		return PackedStringArray(["queue", QueueBodies.repo_of(p_id)])
	return PackedStringArray(["", ""])


## Eases the centre toward the body's position now (the central body's origin when nothing is picked).
func update(delta: float, body_at: Vector3) -> void:
	if active():
		anchor = body_at
	var goal := anchor if active() else Vector3.ZERO
	centre = centre.lerp(goal, 1.0 - exp(-delta / SETTLE))


## The spot ({kind, id, center, radius} in screen pixels, `box` a Rect2 for a body that is more
## than a disc) under the point: among the bodies within reach, a clearly smaller one (a build
## over the server it orbits) beats a larger whatever the distance; bodies alike in size (ships in
## a line) go to the nearer centre; {} when none.
static func nearest(spots: Array[Dictionary], point: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for spot in spots:
		if not within(spot, point):
			continue
		var distance := point.distance_to(spot["center"])
		if best.is_empty() or _wins(spot, distance, best, best_distance):
			best = spot
			best_distance = distance
	return best


## Whether the point is on the spot: within REACH of its disc, or of its `box` when it has one (a
## warp gate: the box takes in its pylons, its portal and its labels, the disc is its hub).
static func within(spot: Dictionary, point: Vector2) -> bool:
	if spot.has("box"):
		return (spot["box"] as Rect2).grow(REACH).has_point(point)
	return point.distance_to(spot["center"]) <= spot["radius"] + REACH


## Radii within this ratio of each other count as alike.
const ALIKE := 0.75


## What the activity links light and the moons' ring labels show: {evaluations, nodes} from what
## is in focus this frame and nothing else: the moon under the pointer (its disc, or its row in
## the tree), the evaluation under the pointer, and the held body (`held`: the followed one or
## the list's row as "kind:id", "" for none) when it is a moon or an evaluation. A host selection
## the focus has left, or a view left behind, lights nothing.
static func lit(hovered_moon: String, hovered_row_moon: String, hovered_evaluation: String, held: String) -> Dictionary:
	var nodes := []
	var evaluations := []
	for name in [hovered_moon, hovered_row_moon]:
		if name and not nodes.has(name):
			nodes.append(name)
	if hovered_evaluation:
		evaluations.append(hovered_evaluation)
	if held.begins_with("moon:") and not nodes.has(held.substr(5)):
		nodes.append(held.substr(5))
	elif held.begins_with("evaluation:") and not evaluations.has(held.substr(11)):
		evaluations.append(held.substr(11))
	return {"evaluations": evaluations, "nodes": nodes}


static func _wins(spot: Dictionary, distance: float, best: Dictionary, best_distance: float) -> bool:
	if spot["radius"] < best["radius"] * ALIKE:
		return true
	if best["radius"] < spot["radius"] * ALIKE:
		return false
	return distance < best_distance

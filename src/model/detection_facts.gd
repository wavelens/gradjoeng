# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DetectionFacts
extends RefCounted
## What a detection's pill says about the body under its name: a state word beside the kind and
## one line of facts the model holds, the most telling first (`facts`), cut to the pill's width
## from the end (`fit`). A body with nothing known says nothing.

const JOIN := " · "
const SYSTEMS_SHOWN := 2


## The state word beside the kind: an evaluation's phase, a worker's link, whether a cache is
## public ("" while the cache list has not said).
static func state_of(world: World, body: Variant) -> String:
	if body is Bodies.Evaluation:
		return body.phase
	if body is Bodies.Worker:
		return "offline" if not body.connected else ("unstable" if body.unstable else "connected")
	if body is Bodies.Cache and body.public != null:
		return "public" if body.public else "private"
	return ""


static func tone_of(body: Variant, fallback: Color) -> Color:
	if body is Bodies.Evaluation:
		return Palette.state(body.phase)
	if body is Bodies.Worker:
		return WorkerFacts.state_color(state_of(null, body)) if not body.connected or body.unstable else fallback
	return fallback


static func facts(world: World, body: Variant) -> PackedStringArray:
	if body is Bodies.Evaluation:
		return evaluation(body)
	if body is Bodies.Worker:
		return worker(world, body)
	if body is Bodies.Cache:
		return cache(world, body)
	return PackedStringArray()


## An evaluation: its task's tag (unless its name already starts with it), its source
## (`repo @ commit`), the builds known so far.
static func evaluation(body: Bodies.Evaluation) -> PackedStringArray:
	var parts := PackedStringArray()
	var tag := EvaluationNaming.tag_of(body.task_name, body.task_display)
	if tag and not body.label.to_lower().begins_with(tag.to_lower()):
		parts.append(tag)
	if body.source and body.source != body.label:
		parts.append(body.source)
	var builds := maxi(body.build_states.size(), body.builds.size())
	if builds > 0:
		parts.append("%d build%s" % [builds, "" if builds == 1 else "s"])
	return parts


## A worker: the systems it builds for, its assigned jobs against its slots, its cpu load; a
## proxy first says how many workers it relays.
static func worker(world: World, body: Bodies.Worker) -> PackedStringArray:
	var parts := PackedStringArray()
	if body.is_proxy_worker and world:
		var relayed := 0
		for other in world.workers.values():
			relayed += int(other.proxy_worker_id == body.id)
		if relayed > 0:
			parts.append("relays %d" % relayed)
	if not body.systems.is_empty():
		var shown := ", ".join(body.systems.slice(0, SYSTEMS_SHOWN))
		parts.append(shown if body.systems.size() <= SYSTEMS_SHOWN else "%s +%d" % [shown, body.systems.size() - SYSTEMS_SHOWN])
	if body.slots >= 0 and body.assigned >= 0:
		parts.append("%d/%d jobs" % [body.assigned, body.slots])
	elif body.slots >= 0:
		parts.append("%d slots" % body.slots)
	if body.cpu != null:
		parts.append("cpu %d%%" % roundi(float(body.cpu)))
	return parts


## A cache: the builds stored here and the substitutions served from here this session, then
## its priority and its storage limit.
static func cache(world: World, body: Bodies.Cache) -> PackedStringArray:
	var parts := PackedStringArray()
	if body.landed > 0:
		parts.append("%d stored" % body.landed)
	var fetched := world.substituters.folded_count(body.id) if world else 0
	if fetched > 0:
		parts.append("%d fetched" % fetched)
	if body.priority != null:
		parts.append("priority %d" % int(body.priority))
	if body.storage_gb > 0:
		parts.append("limit %d GB" % body.storage_gb)
	return parts


## The facts as one line no wider than `width` at `size`: whole facts leave from the end, and a
## single fact still too wide ends in an ellipsis ("" without facts).
static func fit(parts: PackedStringArray, font: Font, size: int, width: float) -> String:
	var kept := parts.duplicate()
	while kept.size() > 1 and _width(JOIN.join(kept), font, size) > width:
		kept.remove_at(kept.size() - 1)
	var text := JOIN.join(kept)
	if _width(text, font, size) <= width:
		return text
	while text.length() > 1 and _width(text + "…", font, size) > width:
		text = text.left(text.length() - 1)
	return text.rstrip(" ·@,") + "…"


## The largest of `sizes` at which every fact fits `width`, else the last (smallest) of them.
static func size_for(parts: PackedStringArray, font: Font, sizes: PackedInt32Array, width: float) -> int:
	for size in sizes:
		if _width(JOIN.join(parts), font, size) <= width:
			return size
	return sizes[sizes.size() - 1]


static func _width(text: String, font: Font, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

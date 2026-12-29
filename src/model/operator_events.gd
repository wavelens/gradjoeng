# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name OperatorEvents
extends RefCounted
## The operator's event stream as the console keeps it: lines of a watch log served by the bridge
## (`GET /events`), each with its time, source tag, text, a class from a fixed set and the bodies
## it names. The newest KEEP stay. `resolve` maps a named body to one of the view's (a short id
## to the evaluation, build or worker it begins). Pure, no nodes.

const KEEP := 300
## The classes a line can have (the bridge's set); `info` is everything else.
const CLASSES := ["drain", "resume", "scale-in", "scale-out", "retry", "reload", "fail", "ok", "info"]
## The feed's timestamp and tag columns (the tag bare, no brackets: the tight form).
const CLOCK_WIDTH := 7
const TAG_WIDTH := 8


class Event:
	var seq := 0
	var ts := ""
	var tag := ""
	var text := ""
	var cls := "info"
	var refs: Array[Dictionary] = []

	func line() -> String:
		return "%s [%s] %s" % [ts, tag, text]

	## The line as the headline feed shows it: the clock (the timestamp's time of day) and the tag
	## in fixed columns, the text after them; `indent()` is the text's column, where the wrapped
	## lines of the whole text hang.
	func row() -> String:
		return "%s %s %s" % [clock().rpad(CLOCK_WIDTH), tag.rpad(TAG_WIDTH), text]

	## The time of day of the timestamp (`12-27 1:05AM` -> `1:05AM`).
	func clock() -> String:
		var parts := ts.split(" ", false)
		return parts[parts.size() - 1] if parts.size() > 0 else ""

	func indent() -> int:
		return CLOCK_WIDTH + 1 + maxi(TAG_WIDTH, tag.length()) + 1


var events: Array[Event] = []
## The newest seq seen: the next poll asks for what came after it.
var cursor := 0
var error := ""
var polled_at := ""


## One answer of the stream: the events newer than the cursor are kept and returned, in order.
func ingest(answer: Dictionary) -> Array[Event]:
	var fresh: Array[Event] = []
	var rows: Variant = answer.get("events", [])
	if rows is Array:
		for row in rows:
			if not row is Dictionary:
				continue
			var event := parse_event(row)
			if event.seq <= cursor and cursor > 0:
				continue
			events.append(event)
			fresh.append(event)
			cursor = maxi(cursor, event.seq)
	cursor = maxi(cursor, int(answer.get("cursor", 0)))
	error = str(answer.get("error", ""))
	polled_at = str(answer.get("polled_at", ""))
	if events.size() > KEEP:
		events = events.slice(events.size() - KEEP)
	return fresh


static func parse_event(row: Dictionary) -> Event:
	var event := Event.new()
	event.seq = int(row.get("seq", 0))
	event.ts = str(row.get("ts", ""))
	event.tag = str(row.get("tag", ""))
	event.text = str(row.get("text", ""))
	var cls := str(row.get("class", "info"))
	event.cls = cls if cls in CLASSES else "info"
	var refs: Variant = row.get("refs", [])
	if refs is Array:
		for ref in refs:
			if ref is Dictionary and ref.has("kind"):
				event.refs.append({"kind": str(ref["kind"]), "id": str(ref.get("id", ""))})
	return event


func latest() -> Event:
	return events.back() if not events.is_empty() else null


func by_seq(seq: int) -> Event:
	for event in events:
		if event.seq == seq:
			return event
	return null


## The body of the view a reference names: {kind, id} as the view knows it, {} when it is not
## there. A short id resolves to the one evaluation, build, worker or cache that begins with it;
## `any` tries them in that order; a moon by its name, a substituter by its id or display name.
static func resolve(ref: Dictionary, world: World, moons: FleetMoons) -> Dictionary:
	var kind := str(ref.get("kind", ""))
	var id := str(ref.get("id", ""))
	match kind:
		"sun":
			return {"kind": "sun", "id": ""}
		"moon":
			return {"kind": "moon", "id": id} if moons and moons.moons.has(id) and not moons.moons[id].gone else {}
		"evaluation":
			var found := _prefixed(world.evaluations.keys(), id)
			return {"kind": "evaluation", "id": found} if found else {}
		"build":
			return _build(world, id)
		"worker":
			var found := _prefixed(world.workers.keys(), id)
			if not found:
				for worker in world.workers.values():
					if world.worker_label(worker).to_lower() == id.to_lower():
						found = worker.id
			return {"kind": "worker", "id": found} if found else {}
		"cache":
			var found := _prefixed(world.caches.keys(), id)
			if not found:
				for cache in world.caches.values():
					if world.cache_label(cache).to_lower() == id.to_lower():
						found = cache.id
			return {"kind": "cache", "id": found} if found else {}
		"beacon":
			for entry in world.substituters.entries.values():
				if entry.id.to_lower() == id.to_lower() or entry.display.to_lower() == id.to_lower():
					return {"kind": "beacon", "id": entry.id}
			return {}
		"any":
			for try in ["evaluation", "build", "worker", "cache"]:
				var found := resolve({"kind": try, "id": id}, world, moons)
				if not found.is_empty():
					return found
	return {}


static func _build(world: World, id: String) -> Dictionary:
	if "/" in id:
		var evaluation := id.get_slice("/", 0)
		if world.evaluations.has(evaluation):
			var build := _prefixed(world.evaluations[evaluation].builds.keys(), id.get_slice("/", 1))
			return {"kind": "build", "id": "%s/%s" % [evaluation, build]} if build else {}
		return {}
	for evaluation in world.evaluations.values():
		var build := _prefixed(evaluation.builds.keys(), id)
		if build:
			return {"kind": "build", "id": "%s/%s" % [evaluation.id, build]}
	return {}


## The one key equal to the id or starting with it ("" when none or several).
static func _prefixed(keys: Array, id: String) -> String:
	if id.is_empty():
		return ""
	var found := ""
	for key in keys:
		var text := str(key)
		if text == id:
			return text
		if text.begins_with(id):
			if found:
				return ""
			found = text
	return found

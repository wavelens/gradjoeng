# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TreeLayout
extends RefCounted
## The tree view: every body in one indented tree in screen space, the server at the root; under
## it the workers, each with the fleet hosts that orbit it (its share of the partition it
## dispatches into) and its guests; the hosts without a dispatcher; the binary caches; the
## substituters; the merge queues; the evaluations newest
## first, each with its builds while they fit. The rows keep a fixed pitch in one column, the pitch shrinking and then
## more columns opening when they outgrow it. The bodies glide between their orbits and their
## rows: `blend` runs from 0 (the solar system) to 1 (the tree), every body's position reads
## through `at` (its orbit eased toward its row's place in the world, the row projected at the
## camera's depth), so the same bodies serve both views with their hit tests and effects. A row
## that moves glides to its new place in REFLOW seconds. Pure layout: the view projects.

const PITCH_MAX := 15.0
const PITCH_MIN := 11.0
const COLUMNS := 3
const COLUMN_MAX := 540.0
const INDENT := 22.0
const LEFT := 12.0
const LABEL_GAP := 6.0
## Body radii in the tree, in pixels, per kind; a fleet moon's follows its size.
const PIXELS := {"sun": 7.0, "worker": 6.0, "cache": 6.0, "beacon": 5.0, "queue": 5.5, "evaluation": 4.5, "moon": 4.5, "vm": 3.5, "ship": 3.5, "build": 3.0}
const MOON_PIXELS := Vector2(3.5, 5.5)
## A moon's activity ring in the tree: RING_REACH of its glyph (WorldView.ACTIVITY_REACH, the
## ring's reach over the moon) but never more than RING_SHARE of the row pitch, so the rings of
## neighbouring rows stay apart and the label beside the glyph stays clear; the glyph under it
## shrinks to RING_CLEAR of the ring so the ring's band clears the disc.
const RING_REACH := 2.0
const RING_SHARE := 0.42
const RING_CLEAR := 0.68
## Seconds a row takes to glide to a new place when the tree reflows.
const REFLOW := 0.25
const ROOT := "sun:"

static var blend := 0.0
## The row pitch of the last layout in pixels (place sets it).
static var pitch := PITCH_MAX
## World units per screen pixel at the tree's depth (the view sets it).
static var unit := 0.08
## "kind:id" -> the row's place on screen (the goal), its eased place (the slot), and the slot's
## place in the world (the target the body glides to).
static var goals := {}
static var slots := {}
static var targets := {}


static func key_of(kind: String, id: String) -> String:
	return "%s:%s" % [kind, id]


static func eased(t: float = blend) -> float:
	return smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))


## Whether a body has a row in the tree as it is laid out now (one that the rows had no room
## for, or that the tree does not list, has none and would stay on its orbit).
static func placed(kind: String, id: String) -> bool:
	return targets.has(key_of(kind, id))


## Where a body is: on its orbit, in its row, or between the two.
static func at(kind: String, id: String, orbit: Vector3) -> Vector3:
	if blend <= 0.0:
		return orbit
	var target: Variant = targets.get(key_of(kind, id))
	if target == null:
		return orbit
	return orbit.lerp(target, eased())


## A body's radius in world units: its own in the solar system, its kind's pixels in the tree.
static func radius(kind: String, base: float, pixels: float = -1.0) -> float:
	if blend <= 0.0:
		return base
	return lerpf(base, (pixels if pixels > 0.0 else float(PIXELS.get(kind, 4.0))) * unit, eased())


static func moon_pixels(size: float) -> float:
	return lerpf(MOON_PIXELS.x, MOON_PIXELS.y, clampf(inverse_lerp(FleetMoons.SIZE * InstanceSize.least(), FleetMoons.SIZE * InstanceSize.most(), size), 0.0, 1.0))


## A moon's activity ring radius in the tree, in pixels, for a glyph of `glyph` pixels: RING_REACH
## of the glyph, capped at RING_SHARE of the row pitch; and the glyph's own radius under that
## ring, RING_CLEAR of it at most.
static func ring_pixels(glyph: float) -> float:
	return minf(glyph * RING_REACH, RING_SHARE * pitch)


static func glyph_pixels(glyph: float) -> float:
	return minf(glyph, ring_pixels(glyph) * RING_CLEAR)


## How visible a body is: one without a row (a build past the tree's room) fades out with the tree.
static func alpha(kind: String, id: String) -> float:
	if blend <= 0.0 or targets.has(key_of(kind, id)):
		return 1.0
	return 1.0 - eased()


## How much of the solar system's dressing (orbit rings, links, shards) still shows.
static func dressing() -> float:
	return 1.0 - eased()


static func clear() -> void:
	goals.clear()
	slots.clear()
	targets.clear()
	pitch = PITCH_MAX


## The rows' new places on screen: a new row starts in its place, a known one glides over.
static func aim(places: Dictionary) -> void:
	goals = places.duplicate()
	for key in slots.keys():
		if not goals.has(key):
			slots.erase(key)
			targets.erase(key)
	for key in goals:
		if not slots.has(key):
			slots[key] = goals[key]


static func settle(delta: float) -> void:
	var ease := 1.0 - exp(-Calm.jump(delta) / REFLOW)
	for key in goals:
		slots[key] = (slots[key] as Vector2).lerp(goals[key], ease)


## How many rows `room` can hold at the tightest pitch over every column.
static func capacity(room: Rect2) -> int:
	return maxi(floori(room.size.y / PITCH_MIN), 1) * COLUMNS


## The rows of the tree in order, {key, kind, id, depth, parent, name, color, facts}: the server;
## the workers by name, each with the fleet hosts that orbit it and its lit guests; the hosts
## without a dispatcher; the binary caches; the substituters; the evaluations newest first. At
## most `limit` rows: the builds of the newest evaluations are listed while they fit, the rest of
## the evaluations go without.
static func rows(world: World, fleet: Fleet, moons: FleetMoons, limit: int, links: BuildLinks = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var tags := MergeQueues.tags_of(fleet.queues, world) if fleet else {}
	var hosts := 0
	var by_parent := {}
	var orphans := []
	if moons:
		for moon in moons.moons.values():
			if moon.gone or moon.alpha <= 0.0:
				continue
			hosts += 1
			if moon.parent and world.workers.has(moon.parent):
				if not by_parent.has(moon.parent):
					by_parent[moon.parent] = []
				by_parent[moon.parent].append(moon)
			else:
				orphans.append(moon)
	var facts := "%d evaluations · %d workers" % [world.evaluations.size(), world.workers.size()]
	if hosts:
		facts += " · %d hosts" % hosts
	if fleet and fleet.dispatch.known:
		facts += " · on %s" % WorkerFacts.short_type(fleet.dispatch.instance_type)
		if fleet.dispatch.pending():
			facts += " → %s requested" % WorkerFacts.short_type(fleet.dispatch.requested)
	_row(result, "sun", "", 0, "", world.title, Palette.kind("sun"), facts)
	var jobs := _jobs(world)
	var guests := {}
	for vm in world.vms.values():
		if vm.lit:
			if not guests.has(vm.worker_id):
				guests[vm.worker_id] = []
			guests[vm.worker_id].append(vm)
	var workers := world.workers.values()
	workers.sort_custom(func(a: Bodies.Worker, b: Bodies.Worker) -> bool: return world.worker_label(a).naturalnocasecmp_to(world.worker_label(b)) < 0)
	for worker in workers:
		var key := _row(result, "worker", worker.id, 1, ROOT, world.worker_label(worker), Palette.kind("worker") if worker.connected else Palette.TONES["bad"], worker_facts(worker, fleet.topology.role_of(worker.id, world), jobs.get(World.worker_host(worker.id), 0)))
		var family: Array = by_parent.get(worker.id, [])
		family.sort_custom(_by_name)
		for moon in family:
			_row(result, "moon", moon.name, 2, key, moon.name, moons.color_of(moon), moon_facts(moon, false, links.of_node(moon.name).size() if links else 0), moon.size)
		for vm in guests.get(worker.id, []):
			_row(result, "vm", vm.id, 2, key, world.names.get(vm.job_id, vm.id.left(8)), vm.color, "guest")
	orphans.sort_custom(func(a: FleetMoons.Moon, b: FleetMoons.Moon) -> bool: return a.pool < b.pool if a.pool != b.pool else a.name.naturalnocasecmp_to(b.name) < 0)
	for moon in orphans:
		_row(result, "moon", moon.name, 1, ROOT, moon.name, moons.color_of(moon), moon_facts(moon, true, links.of_node(moon.name).size() if links else 0), moon.size)
	var caches := world.caches.values()
	caches.sort_custom(func(a: Bodies.Cache, b: Bodies.Cache) -> bool: return world.cache_label(a).naturalnocasecmp_to(world.cache_label(b)) < 0)
	for cache in caches:
		_row(result, "cache", cache.id, 1, ROOT, world.cache_label(cache), Palette.CACHE, "binary cache · %d fetched" % world.substituters.folded_count(cache.id))
	for beacon in world.substituters.ordered():
		_row(result, "beacon", beacon.id, 1, ROOT, beacon.display, beacon.color, "%d fetched · %s" % [beacon.count, Substituters.kind_text(beacon.kind)])
	var queues: Array = fleet.queues.duplicate()
	queues.sort_custom(func(a: Fleet.Queue, b: Fleet.Queue) -> bool: return a.label.naturalnocasecmp_to(b.label) < 0)
	for queue in queues:
		if queue.repo:
			var queue_key := _row(result, "queue", queue.repo, 1, ROOT, queue.label if queue.label else queue.repo, Palette.kind("queue"), "merge queue · %d queued · %s" % [maxi(queue.total, queue.entries.size()), queue.branch])
			for entry in queue.entries:
				var number := int(entry.get("number", 0))
				if number > 0:
					_row(result, "ship", QueueBodies.ship_id(queue.repo, number), 2, queue_key, "#%d %s" % [number, str(entry.get("title", "")).left(36)], QueueFacts.color_of(str(entry.get("state", ""))), "%s · %s" % [str(entry.get("word", "")), str(entry.get("author", ""))])
	var evaluations := world.evaluations.values()
	evaluations.sort_custom(func(a: Bodies.Evaluation, b: Bodies.Evaluation) -> bool: return a.born > b.born if a.born != b.born else a.id < b.id)
	var room := limit - result.size() - evaluations.size()
	var with_builds := 0
	for evaluation in evaluations:
		var count: int = evaluation.visible_builds().size()
		if count > room:
			break
		room -= count
		with_builds += 1
	for index in evaluations.size():
		var evaluation: Bodies.Evaluation = evaluations[index]
		var facts_ := "%s · %s" % [evaluation.phase, Celestials.evaluation_detail(evaluation)]
		if links:
			facts_ += on_nodes(links.nodes_of(evaluation.id))
		var key := _row(result, "evaluation", evaluation.id, 1, ROOT, Celestials.evaluation_name(world, evaluation), Palette.state(evaluation.phase), facts_)
		if tags.has(evaluation.id):
			# its place in its merge queue, as a badge in the queue's colour
			result[result.size() - 1]["badge"] = {"text": str(tags[evaluation.id]["position"]), "color": tags[evaluation.id]["color"]}
		if index >= with_builds:
			continue
		var builds: Array = evaluation.visible_builds()
		builds.sort_custom(func(a: Bodies.Build, b: Bodies.Build) -> bool: return a.index < b.index)
		for build in builds:
			_row(result, "build", "%s/%s" % [evaluation.id, build.id], 2, key, build.id.left(8), Palette.state(build.state), build.state)
	return result


static func _by_name(a: FleetMoons.Moon, b: FleetMoons.Moon) -> bool:
	return a.name.naturalnocasecmp_to(b.name) < 0


static func _row(result: Array[Dictionary], kind: String, id: String, depth: int, parent: String, name: String, color: Color, facts: String, size: float = 0.0) -> String:
	var key := key_of(kind, id)
	result.append({"key": key, "kind": kind, "id": id, "depth": depth, "parent": parent, "name": name, "color": color, "facts": facts, "size": size})
	return key


## `dispatches to x86 · cpu 37% · 3 jobs`, `exec host · offline`: the worker's role, its state
## when not plainly connected, its cpu and the jobs it holds.
static func worker_facts(worker: Bodies.Worker, role: Dictionary, jobs: int) -> String:
	var parts := PackedStringArray()
	match role["role"]:
		Topology.ROLE_DISPATCHER:
			parts.append("dispatches to %s" % role["which"])
		Topology.ROLE_EXEC_HOST:
			parts.append("exec host")
	if not worker.connected:
		parts.append("offline")
	elif worker.unstable:
		parts.append("unstable")
	if worker.cpu != null and worker.connected:
		parts.append("cpu %d%%" % roundi(float(worker.cpu)))
	if jobs:
		parts.append("%d job%s" % [jobs, "" if jobs == 1 else "s"])
	return " · ".join(parts)


## `idle · 3 jobs · x86 · for 2 evaluations · 5 fetched`: the host's state, its running jobs, its
## pool when it sits under the server rather than under its dispatcher, the evaluations it builds
## for, and the substituted paths that landed in its store this session.
static func moon_facts(moon: FleetMoons.Moon, with_pool: bool, evaluations: int = 0) -> String:
	var parts := PackedStringArray([moon.state])
	if moon.jobs:
		parts.append("%d job%s" % [moon.jobs, "" if moon.jobs == 1 else "s"])
	if with_pool:
		var partition: String = moon.host.partition if moon.host and moon.host.partition else moon.pool
		if partition:
			parts.append(partition)
	if evaluations > 0:
		parts.append("for %d evaluation%s" % [evaluations, "" if evaluations == 1 else "s"])
	if moon.landed > 0:
		parts.append("%d fetched" % moon.landed)
	return " · ".join(parts)


## ` · on x86-0, x86-3` (at most three named, the rest counted); "" without a node.
static func on_nodes(nodes: PackedStringArray) -> String:
	if nodes.is_empty():
		return ""
	var named := " · on " + ", ".join(nodes.slice(0, 3))
	if nodes.size() > 3:
		named += " +%d" % (nodes.size() - 3)
	return named


## The activity links for the tree's overlay: {from: the evaluation's key, to: the node's key,
## color, alpha} per lit live link (the rest are told by the rows' facts).
static func link_lines(links: BuildLinks, moons: FleetMoons) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if links == null:
		return result
	for link in links.active():
		if not links.lit(link):
			continue
		var moon: FleetMoons.Moon = moons.moons.get(link.node) if moons else null
		var color: Color = moons.color_of(moon) if moon else Palette.kind("moon")
		result.append({"from": key_of("evaluation", link.evaluation), "to": key_of("moon", link.node), "color": color, "alpha": link.alpha})
	return result


static func _jobs(world: World) -> Dictionary:
	var jobs := {}
	for evaluation in world.evaluations.values():
		jobs[evaluation.electron.host] = jobs.get(evaluation.electron.host, 0) + 1
		for build in evaluation.builds.values():
			jobs[build.electron.host] = jobs.get(build.electron.host, 0) + 1
	return jobs


## Lays the rows out in `room`: one column at PITCH_MAX, the pitch shrinking to PITCH_MIN, then
## up to COLUMNS columns of equal width (at most COLUMN_MAX, from the room's left), the rows past
## the last column's end dropped. A row's body sits LEFT in from its column's edge plus INDENT
## per depth; its label gets the rest of the column. Returns {slots: key -> the body's centre,
## rows: the rows shown with their radius, column and label room, edges: [{parent, child, column,
## local, x}] for every parent-child pair shown, with the rail's x in the child's column (the
## parent's own place when it is in that column, `local`; else where it would sit there, so a
## column shows the nesting of rows whose parents are in an earlier one), top: the room's top,
## where such a continuing rail starts, pitch, columns, dropped}.
static func place(rows_: Array[Dictionary], room: Rect2) -> Dictionary:
	var count := rows_.size()
	var columns := 1
	var pitch_ := PITCH_MAX
	var height := maxf(room.size.y, 1.0)
	if count * PITCH_MAX > height:
		columns = clampi(ceili(count * PITCH_MIN / height), 1, COLUMNS)
		pitch_ = clampf(height / ceilf(float(count) / columns), PITCH_MIN, PITCH_MAX)
	var per_column := maxi(floori(height / pitch_), 1)
	var shown := mini(count, per_column * columns)
	var width := minf(room.size.x / columns, COLUMN_MAX)
	var left := room.position.x
	var slots_ := {}
	var placed: Array[Dictionary] = []
	for index in shown:
		var row: Dictionary = rows_[index].duplicate()
		var column := index / per_column
		var line := index % per_column
		var r := radius_px(row["kind"], row.get("size", 0.0))
		var x := left + column * width + LEFT + float(row["depth"]) * INDENT + r
		var y := room.position.y + pitch_ * (line + 0.5)
		row["column"] = column
		row["radius"] = r
		row["room"] = left + (column + 1) * width - x - r - LABEL_GAP
		slots_[row["key"]] = Vector2(x, y)
		placed.append(row)
	var by_key := {}
	for row in placed:
		by_key[row["key"]] = row
	var edges: Array[Dictionary] = []
	for row in placed:
		if not (row["parent"] and by_key.has(row["parent"])):
			continue
		var parent: Dictionary = by_key[row["parent"]]
		var column: int = row["column"]
		edges.append({"parent": row["parent"], "child": row["key"], "column": column, "local": int(parent["column"]) == column,
			"x": left + column * width + LEFT + float(parent["depth"]) * INDENT + float(parent["radius"])})
		pitch = pitch_
	return {"slots": slots_, "rows": placed, "edges": edges, "pitch": pitch_, "columns": columns, "dropped": count - shown, "top": room.position.y}


static func radius_px(kind: String, size: float = 0.0) -> float:
	if kind == "moon" and size > 0.0:
		return moon_pixels(size)
	return float(PIXELS.get(kind, 4.0))

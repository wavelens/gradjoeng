# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EvaluationFacts
extends RefCounted
## An evaluation by the numbers for its card: its phase, its builds by state (the exact counts
## of every build the events named, dots or not), the shards it split into, the worker that
## evaluates it, the caches it uploads to, how long it has been quiet against when it fades.
## Pure: of() gathers, card() draws.

const ACTIVE := ["building", "retrying"]
const QUEUED := ["queued", "created", "waiting"]


## With the fleet feed, `queue` is the merge-queue entry the evaluation stands for (QueueFacts.link_of;
## {} without one), and `nodes` the fleet hosts building for it now (BuildLinks): one per node, with the
## jobs and builds behind it, whether every one is a shared build, the pool's colour and the hover lines.
static func of(world: World, id: String, fleet: Fleet = null, links: BuildLinks = null, moons: FleetMoons = null) -> Dictionary:
	if world == null or not world.evaluations.has(id):
		return {}
	var evaluation: Bodies.Evaluation = world.evaluations[id]
	var counts := {}
	var total := 0
	for state in evaluation.state_counts:
		counts[str(state)] = int(evaluation.state_counts[state])
		total += int(evaluation.state_counts[state])
	var worker: Bodies.Worker = world.workers.get(evaluation.primary_worker)
	return {"id": id, "name": Celestials.evaluation_name(world, evaluation), "phase": evaluation.phase,
		"finished": evaluation.finished, "busy": evaluation.busy, "counts": counts, "total": total, "dots": evaluation.builds.size(),
		"shards": evaluation.shards.size(), "ended_shards": evaluation.ended_shards.size(), "uploads": evaluation.uploads.size(),
		"worker": world.worker_label(worker) if worker else "", "idle": evaluation.idle,
		"fade": world._get_evaluation_fade_delay(evaluation), "age": world.time - evaluation.born, "tips": tips_of(world, evaluation),
		"queue": QueueFacts.link_of(fleet, world, id), "nodes": nodes_of(links, moons, id),
		"tag": EvaluationNaming.tag_of(evaluation.task_name, evaluation.task_display) if evaluation.described else "",
		"source": evaluation.source, "attrs": evaluation.attrs}


## The fleet hosts an evaluation builds on: [{node, jobs, builds, shared, color, tip}] by node name.
static func nodes_of(links: BuildLinks, moons: FleetMoons, id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if links == null:
		return result
	for link in links.of_evaluation(id):
		var moon: FleetMoons.Moon = moons.moons.get(link.node) if moons else null
		var tip := PackedStringArray([link.node + (" · shared build" if link.shared else "")])
		for index in mini(link.jobs.size(), 3):
			var line := "job %s" % link.jobs[index]
			if index < link.builds.size():
				line += " · " + link.builds[index]
			tip.append(line)
		if link.jobs.size() > 3:
			tip.append("+%d more" % (link.jobs.size() - 3))
		result.append({"node": link.node, "jobs": link.jobs.duplicate(), "builds": link.builds.duplicate(), "shared": link.shared,
			"color": moons.color_of(moon) if moon else Palette.kind("moon"), "tip": tip})
	return result


## The hover lines behind the pips: the builds by their rows (active, queued, good, bad: the
## build's name and state), the shards (the worker each runs on, whether it ended), the uploads
## (the cache each goes to).
static func tips_of(world: World, evaluation: Bodies.Evaluation) -> Dictionary:
	var tips := {"active": [], "queued": [], "good": [], "bad": [], "shards": [], "uploads": []}
	for build in evaluation.builds.values():
		var row := ""
		if build.state in ACTIVE:
			row = "active"
		elif build.state in QUEUED:
			row = "queued"
		elif build.state in EventParser.GOOD:
			row = "good"
		elif build.state in EventParser.BAD:
			row = "bad"
		if row:
			tips[row].append(PackedStringArray([str(world.names.get(build.id, "build %s" % build.id.left(8))), build.state]))
	for shard_id in evaluation.shards:
		var shard: Bodies.Shard = evaluation.shards[shard_id]
		var worker: Bodies.Worker = world.workers.get(shard.worker_id)
		tips["shards"].append(PackedStringArray(["shard on %s" % (world.worker_label(worker) if worker else shard.worker_id.left(8)), "ended" if evaluation.ended_shards.has(shard_id) else ("merging" if shard.merging else "running")]))
	for cache_id in evaluation.uploads:
		var cache: Bodies.Cache = world.caches.get(cache_id)
		tips["uploads"].append(PackedStringArray([world.cache_label(cache) if cache else str(cache_id), "uploading here"]))
	return tips


static func sum(counts: Dictionary, states: Array) -> int:
	var total := 0
	for state in states:
		total += int(counts.get(state, 0))
	return total


## The card: the caption (the evaluation's name in its phase's colour, the phase and the build
## count, SELECTED while the server holds it), then the finished share as a bar (red once a build
## failed), a pip per active, queued, good and bad build, a pip per shard with how many ended, the
## evaluating worker as a dot, a tile per fleet host building for it in the pool's colour (outlined
## when its own dispatch builds there, plain for a shared build), a pip per cache uploaded to, its merge-queue entry as a pip in the
## entry's state colour when the evaluation stands for a queued pull request, and how long it has
## been quiet as a bar that fills towards its fade.
## The task row's text: the task's tag and the source (`Build Requests · shop @ 9f1c2d3`), either
## alone, "" without both (the row is left out).
static func task_text(tag: String, source: String) -> String:
	var parts := PackedStringArray()
	for part in [tag, source]:
		if part:
			parts.append(part)
	return " · ".join(parts)


static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var phase := str(data.get("phase", ""))
	var color: Color = Palette.state(phase) if Palette.STATES.has(phase) else Palette.kind("evaluation")
	var total := int(data.get("total", 0))
	var caption := {"name": str(data.get("name", "")), "color": color, "text": "%s · %s" % [phase, ServerFacts.plural(total, "build")], "badge": "SELECTED" if selected else ""}
	var counts: Dictionary = data.get("counts", {})
	var active := sum(counts, ACTIVE)
	var queued := sum(counts, QUEUED)
	var good := sum(counts, EventParser.GOOD)
	var bad := sum(counts, EventParser.BAD)
	var done := good + bad + int(counts.get("skipped", 0))
	var rows: Array[Dictionary] = []
	rows.append(CardRows.bar("done", float(done) / float(maxi(total, 1)), Palette.state("failed") if bad > 0 else Palette.state("completed"), "%d/%d" % [done, total]))
	var task_row := task_text(str(data.get("tag", "")), str(data.get("source", "")))
	if task_row:
		var attrs: PackedStringArray = data.get("attrs", PackedStringArray())
		rows.append(CardRows.dot("task", Palette.kind("evaluation"), task_row, attrs))
	var tips: Dictionary = data.get("tips", {})
	rows.append(CardRows.pips("active", active, Palette.state("building"), str(active), "dot", tips.get("active", [])))
	rows.append(CardRows.pips("queued", queued, Palette.state("queued"), str(queued), "dot", tips.get("queued", [])))
	rows.append(CardRows.pips("good", good, Palette.state("completed"), str(good), "dot", tips.get("good", [])))
	rows.append(CardRows.pips("bad", bad, Palette.state("failed"), str(bad), "dot", tips.get("bad", [])))
	var shards := int(data.get("shards", 0))
	if shards > 0:
		rows.append(CardRows.pips("shards", shards, Palette.SHARD, "%d · %d done" % [shards, int(data.get("ended_shards", 0))], "square", data.get("tips", {}).get("shards", [])))
	var worker := str(data.get("worker", ""))
	if worker:
		rows.append(CardRows.dot("worker", Palette.kind("worker"), worker))
	var nodes: Array = data.get("nodes", [])
	if not nodes.is_empty():
		var cells: Array[Dictionary] = []
		for entry in nodes:
			cells.append(CardRows.tile(entry["color"], true, not bool(entry.get("shared", false)), false, PackedStringArray(entry.get("tip", []))))
		rows.append(CardRows.tiles("nodes", cells, "%d" % nodes.size()))
	var uploads := int(data.get("uploads", 0))
	if uploads > 0:
		rows.append(CardRows.pips("uploads", uploads, Palette.kind("cache"), str(uploads), "dot", data.get("tips", {}).get("uploads", [])))
	var link: Dictionary = data.get("queue", {})
	if not link.is_empty():
		rows.append(QueueFacts.pip_row(link))
	var idle := float(data.get("idle", 0.0))
	rows.append(CardRows.bar("quiet", idle / maxf(float(data.get("fade", 1.0)), 1.0), ControlsPanel.DIM, CardRows.age(idle), PackedStringArray(["quiet for %s" % CardRows.age(idle), "fades after %s" % CardRows.age(float(data.get("fade", 0.0)))])))
	return {"caption": caption, "rows": rows, "tooltip": ""}

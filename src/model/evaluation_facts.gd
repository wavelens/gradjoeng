# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EvaluationFacts
extends RefCounted
## An evaluation by the numbers for its card: its phase, its builds by state, the shards it split
## into, the worker that evaluates it, the caches it uploads to, how long it has been quiet
## against when it fades. Pure: of() gathers, card() draws.

const ACTIVE := ["building", "retrying"]
const QUEUED := ["queued", "created", "waiting"]


static func of(world: World, id: String) -> Dictionary:
	if world == null or not world.evaluations.has(id):
		return {}
	var evaluation: Bodies.Evaluation = world.evaluations[id]
	var counts := {}
	for build in evaluation.builds.values():
		counts[build.state] = int(counts.get(build.state, 0)) + 1
	var worker: Bodies.Worker = world.workers.get(evaluation.primary_worker)
	return {"id": id, "name": evaluation.label, "phase": evaluation.phase, "finished": evaluation.finished, "busy": evaluation.busy,
		"counts": counts, "total": evaluation.builds.size(), "shards": evaluation.shards.size(), "ended_shards": evaluation.ended_shards.size(),
		"uploads": evaluation.uploads.size(), "worker": world.worker_label(worker) if worker else "", "idle": evaluation.idle,
		"fade": world._get_evaluation_fade_delay(evaluation), "age": world.time - evaluation.born, "tips": tips_of(world, evaluation)}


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
			tips[row].append(PackedStringArray([BuildFacts.name_of(build.id), build.state]))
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


static func plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]


## The card: the caption (the evaluation's name in its phase's colour, the phase and the build
## count), then the finished share as a bar (red once a build failed), a pip per active, queued,
## good and bad build, a pip per shard with how many ended, the evaluating worker as a dot, a pip
## per cache uploaded to, and how long it has been quiet as a bar that fills towards its fade.
## SELECTED marks the held body's card (the pointer previews the others); the clipboard glyph
## copies the evaluation's id.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var phase := str(data.get("phase", ""))
	var color := Palette.state(phase)
	var total := int(data.get("total", 0))
	var caption := {"name": str(data.get("name", "")), "color": color, "text": "%s · %s" % [phase, plural(total, "build")], "badge": "SELECTED" if selected else ""}
	var counts: Dictionary = data.get("counts", {})
	var active := sum(counts, ACTIVE)
	var queued := sum(counts, QUEUED)
	var good := sum(counts, EventParser.GOOD)
	var bad := sum(counts, EventParser.BAD)
	var done := good + bad + int(counts.get("skipped", 0))
	var rows: Array[Dictionary] = []
	rows.append(CardRows.bar("done", float(done) / float(maxi(total, 1)), Palette.state("failed") if bad > 0 else Palette.state("completed"), "%d/%d" % [done, total]))
	var tips: Dictionary = data.get("tips", {})
	rows.append(CardRows.pips("active", active, Palette.state("building"), str(active), "dot", tips.get("active", [])))
	rows.append(CardRows.pips("queued", queued, Palette.state("queued"), str(queued), "dot", tips.get("queued", [])))
	rows.append(CardRows.pips("good", good, Palette.state("completed"), str(good), "dot", tips.get("good", [])))
	rows.append(CardRows.pips("bad", bad, Palette.state("failed"), str(bad), "dot", tips.get("bad", [])))
	var shards := int(data.get("shards", 0))
	if shards > 0:
		rows.append(CardRows.pips("shards", shards, Palette.SHARD, "%d · %d done" % [shards, int(data.get("ended_shards", 0))], "square", tips.get("shards", [])))
	var worker := str(data.get("worker", ""))
	if worker:
		rows.append(CardRows.dot("worker", Palette.WORKER, worker))
	var uploads := int(data.get("uploads", 0))
	if uploads > 0:
		rows.append(CardRows.pips("uploads", uploads, Palette.CACHE, str(uploads), "dot", tips.get("uploads", [])))
	var idle := float(data.get("idle", 0.0))
	rows.append(CardRows.bar("quiet", idle / maxf(float(data.get("fade", 1.0)), 1.0), FactCard.DIM, CardRows.age(idle), PackedStringArray(["quiet for %s" % CardRows.age(idle), "fades after %s" % CardRows.age(float(data.get("fade", 0.0)))])))
	return {"caption": caption, "rows": rows, "tooltip": "", "copy": {"what": "the evaluation's id", "text": str(data.get("id", ""))}}

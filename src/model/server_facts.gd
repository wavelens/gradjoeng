# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ServerFacts
extends RefCounted
## The Gradient server (the sun) by the numbers for its card: the link, the workers by their link
## state, the evaluations by phase, the builds by state, the caches and the substitution sources
## seen. Pure: of() gathers, card() draws.

const LINK_TONES := {"ok": "good", "busy": "warn", "reconnecting": "bad", "no signal": "bad"}


static func of(world: World, transmission: Transmission = null) -> Dictionary:
	if world == null:
		return {}
	var workers := {"connected": 0, "unstable": 0, "offline": 0}
	var worker_tips := {"connected": [], "unstable": [], "offline": []}
	for worker in world.workers.values():
		var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
		workers[state] += 1
		worker_tips[state].append(PackedStringArray([world.worker_label(worker), state]))
	var evaluations: Array[String] = []
	var eval_tips: Array = []
	var builds := {"building": 0, "queued": 0, "failed": 0, "completed": 0, "other": 0}
	for evaluation in world.evaluations.values():
		evaluations.append(str(evaluation.phase))
		eval_tips.append(PackedStringArray([Celestials.evaluation_name(world, evaluation), str(evaluation.phase), plural(evaluation.builds.size(), "build")]))
		for build in evaluation.builds.values():
			var key: String = build.state if builds.has(build.state) else "other"
			builds[key] += 1
	var cache_tips: Array = []
	for cache in world.caches.values():
		cache_tips.append(PackedStringArray([world.cache_label(cache), "stored %d" % cache.landed]))
	var link := "ok"
	if transmission != null:
		if not transmission.connected:
			link = "no signal"
		elif transmission.reconnecting > 0.0:
			link = "reconnecting"
		elif transmission.link_degraded:
			link = "busy"
	return {"id": "", "name": world.title, "link": link, "workers": workers, "evaluations": evaluations, "builds": builds,
		"caches": world.caches.size(), "sources": world.substituters.order.size(),
		"worker_tips": worker_tips["connected"] + worker_tips["unstable"] + worker_tips["offline"], "eval_tips": eval_tips, "cache_tips": cache_tips}


static func plural(count: int, word: String) -> String:
	return "%d %s%s" % [count, word, "" if count == 1 else "s"]


## The card: the caption (the instance's name in the sun's colour, the counts), then the link as a
## dot, a pip per worker in its link state's colour, a pip per evaluation in its phase's colour, the
## builds as a bar of the building share with the counts, and a pip per cache (the substitution
## sources seen beside them).
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var workers: Dictionary = data.get("workers", {})
	var worker_count := int(workers.get("connected", 0)) + int(workers.get("unstable", 0)) + int(workers.get("offline", 0))
	var evaluations: Array = data.get("evaluations", [])
	var caches := int(data.get("caches", 0))
	var caption := {"name": str(data.get("name", "")), "color": Palette.kind("sun"),
		"text": " · ".join([plural(worker_count, "worker"), plural(evaluations.size(), "evaluation"), plural(caches, "cache")]), "badge": ""}
	var rows: Array[Dictionary] = []
	var link := str(data.get("link", "ok"))
	rows.append(CardRows.dot("link", Header.TONES[LINK_TONES.get(link, "good")], "link %s" % link))
	var pips: Array[Dictionary] = []
	for _index in int(workers.get("connected", 0)):
		pips.append({"shape": "dot", "color": Palette.kind("worker")})
	for _index in int(workers.get("unstable", 0)):
		pips.append({"shape": "dot", "color": Header.TONES["warn"]})
	for _index in int(workers.get("offline", 0)):
		pips.append({"shape": "dot", "color": Header.TONES["bad"]})
	_tip_each(pips, data.get("worker_tips", []))
	var off := int(workers.get("offline", 0))
	rows.append(CardRows.pips_of("workers", pips, str(worker_count) if off == 0 else "%d · %d off" % [worker_count, off]))
	var phases: Array[Dictionary] = []
	for phase in evaluations:
		phases.append({"shape": "dot", "color": Palette.state(str(phase))})
	_tip_each(phases, data.get("eval_tips", []))
	rows.append(CardRows.pips_of("evals", phases, str(evaluations.size())))
	var builds: Dictionary = data.get("builds", {})
	var building := int(builds.get("building", 0))
	var total := 0
	for count in builds.values():
		total += int(count)
	rows.append(CardRows.bar("builds", float(building) / float(maxi(total, 1)), Palette.state("building"),
		"%d bld · %d q · %d fail" % [building, int(builds.get("queued", 0)), int(builds.get("failed", 0))]))
	var sources := int(data.get("sources", 0))
	rows.append(CardRows.pips("caches", caches, Palette.kind("cache"), str(caches) if sources == 0 else "%d · %d sources" % [caches, sources], "dot", data.get("cache_tips", [])))
	return {"caption": caption, "rows": rows, "tooltip": ""}


## The first pips get the hover lines given, one each.
static func _tip_each(pips: Array[Dictionary], tips: Array) -> void:
	for index in mini(pips.size(), tips.size()):
		pips[index]["tip"] = PackedStringArray(tips[index])

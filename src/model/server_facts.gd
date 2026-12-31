# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ServerFacts
extends RefCounted
## The Gradient server (the sun) by the numbers for its card: the link, the workers by their link
## state, the evaluations by phase, the builds by state, the caches and the substitution sources
## seen, and (with a feed that carries `dispatch`) the machine it runs on: the instance type
## among the types it could run on, its vcpus, memory and price as bars, and the type asked for
## while a request is pending. Pure: of() gathers, card() draws.

const LINK_TONES := {"ok": "good", "busy": "warn", "reconnecting": "bad", "no signal": "bad"}


static func of(world: World, transmission: Transmission = null, dispatch: Dispatch = null, now: float = 0.0) -> Dictionary:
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
	return {"id": "", "name": world.title, "link": link, "workers": workers, "evaluations": evaluations, "builds": builds, "dispatch": dispatch if dispatch and dispatch.known else null, "now": now,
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
	rows.append_array(machine_rows(data.get("dispatch"), float(data.get("now", 0.0))))
	return {"caption": caption, "rows": rows, "tooltip": ""}


## The most instance types the card shows as badges.
const TYPE_BADGES := 5


## The rows of the machine the server runs on: the types as badges (the one in use in the
## accent, the others toned by their price against it, the one asked for outlined; the badges
## are a window of the options round the current type), the vcpus, memory and price per hour of
## the type asked for (else the current one) as bars against the largest option, and while a
## request is pending a dot with the move and its age. Nothing without the feed's `dispatch`.
static func machine_rows(dispatch: Dispatch, now: float = 0.0) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if dispatch == null or not dispatch.known:
		return rows
	var shown := badge_window(dispatch)
	var items: Array[String] = []
	var values: Array[String] = []
	var tones: Array[Color] = []
	var tips: Array = []
	var picked := -1
	for index in shown.size():
		var option: Dictionary = shown[index]
		var type := str(option["type"])
		var in_use := type == dispatch.instance_type
		var band := dispatch.band(type)
		items.append(WorkerFacts.short_type(type))
		values.append(type)
		tones.append(DetectionOverlay.ACCENT if in_use else (Header.TONES["good"] if band in [1, 2] else (Header.TONES["warn"] if band in [4, 5] else ControlsPanel.TEXT)))
		var tip := PackedStringArray([type + (" · in use" if in_use else (" · requested" if type == dispatch.requested else "")), "%d vcpu · %s GiB · %s" % [int(option["vcpu"]), String.num(float(option["mem_gb"]), 1).trim_suffix(".0"), Dispatch.price_text(float(option["usd_h"]))]])
		if band and not in_use:
			tip.append("%s %s" % [CardRows.band_glyph(band), CardRows.band_word(band)])
		if not in_use:
			tip.append("click: open the instance-type panel on it")
		tips.append(tip)
		if type == dispatch.requested:
			picked = index
	rows.append(CardRows.toned_badges("type", items, tones, tips, picked, "+%d" % (dispatch.options.size() - shown.size()) if dispatch.options.size() > shown.size() else "", values))
	var chosen := dispatch.option(dispatch.requested if dispatch.pending() else dispatch.instance_type)
	var top := dispatch.most()
	var tone: Color = Header.TONES["warn"] if dispatch.pending() else DetectionOverlay.ACCENT
	var name := str(chosen.get("type", dispatch.instance_type))
	rows.append(CardRows.bar("vcpu", float(chosen.get("vcpu", 0)) / float(top["vcpu"]), tone, str(int(chosen.get("vcpu", 0))),
		PackedStringArray(["%s: %d vcpus of the largest option's %d" % [name, int(chosen.get("vcpu", 0)), int(top["vcpu"])]])))
	rows.append(CardRows.bar("ram", float(chosen.get("mem_gb", 0.0)) / float(top["mem_gb"]), tone, "%d GiB" % int(roundf(float(chosen.get("mem_gb", 0.0)))),
		PackedStringArray(["%s: %d GiB of the largest option's %d" % [name, int(roundf(float(chosen.get("mem_gb", 0.0)))), int(roundf(float(top["mem_gb"])))]])))
	rows.append(CardRows.bar("$/h", float(chosen.get("usd_h", 0.0)) / float(top["usd_h"]), tone, Dispatch.price_text(float(chosen.get("usd_h", 0.0))).trim_suffix("/h"),
		PackedStringArray(["%s: %s%s" % [name, Dispatch.price_text(float(chosen.get("usd_h", 0.0))), " at %s" % dispatch.basis if dispatch.basis else ""]])))
	if dispatch.pending():
		var age := " · %s" % CardRows.age(now - dispatch.requested_at) if dispatch.requested_at > 0.0 and now > dispatch.requested_at else ""
		rows.append(CardRows.dot("ask", Header.TONES["warn"], "%s → %s%s" % [WorkerFacts.short_type(dispatch.instance_type), WorkerFacts.short_type(dispatch.requested), age],
			PackedStringArray(["%s requested, the server runs on %s" % [dispatch.requested, dispatch.instance_type], "pending: an operator resizes the server, nothing is resized from here", "t opens the panel · del there cancels the request"])))
	return rows


## The options the card's badges show: TYPE_BADGES of them in the feed's order (the smallest
## first), a window that holds the current type and, when there is one, the type asked for.
static func badge_window(dispatch: Dispatch) -> Array[Dictionary]:
	var all := dispatch.options
	if all.size() <= TYPE_BADGES:
		return all
	var current := 0
	var asked := -1
	for index in all.size():
		if all[index]["type"] == dispatch.instance_type:
			current = index
		if all[index]["type"] == dispatch.requested:
			asked = index
	var low := mini(current, asked) if asked >= 0 else current
	var high := maxi(current, asked) if asked >= 0 else current
	var first := clampi(low - maxi(TYPE_BADGES - (high - low + 1), 0) / 2, 0, all.size() - TYPE_BADGES)
	var shown: Array[Dictionary] = all.slice(first, first + TYPE_BADGES)
	if high >= first + TYPE_BADGES:
		shown[TYPE_BADGES - 1] = all[high]  # too far apart for one window: the farther one takes the last badge
	return shown


## The first pips get the hover lines given, one each.
static func _tip_each(pips: Array[Dictionary], tips: Array) -> void:
	for index in mini(pips.size(), tips.size()):
		pips[index]["tip"] = PackedStringArray(tips[index])

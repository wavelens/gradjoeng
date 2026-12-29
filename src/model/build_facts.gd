# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BuildFacts
extends RefCounted
## A build by the numbers for its card: its state, its evaluation, the worker it runs on and for
## how long, whether its output is stored and in which cache. The build's id is its tree row's
## key, "<evaluation>/<build>". Pure: of() gathers, card() draws.


static func of(world: World, id: String) -> Dictionary:
	if world == null:
		return {}
	var evaluation_id := id.get_slice("/", 0)
	var build_id := id.get_slice("/", 1)
	if not world.evaluations.has(evaluation_id) or not world.evaluations[evaluation_id].builds.has(build_id):
		return {}
	var evaluation: Bodies.Evaluation = world.evaluations[evaluation_id]
	var build: Bodies.Build = evaluation.builds[build_id]
	var host: String = build.electron.host
	var worker: Bodies.Worker = world.workers.get(host.trim_prefix("worker:")) if host.begins_with("worker:") else null
	var worker_state := ""
	if worker:
		worker_state = "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	var cache: Bodies.Cache = world.caches.get(build.bound) if build.bound else null
	return {"id": id, "build_id": build_id, "name": world.names.get(build_id, "build %s" % build_id.substr(0, 8)), "state": build.state,
		"finished": build.finished, "evaluation_id": evaluation_id, "evaluation": Celestials.evaluation_name(world, evaluation),
		"evaluation_phase": evaluation.phase, "worker": world.worker_label(worker) if worker else "", "worker_state": worker_state,
		"on_worker": world.time - build.last_assigned_at if worker and build.last_assigned_at > 0.0 else -1.0,
		"stored": build.stored, "cache": world.cache_label(cache) if cache else "", "incoming": build.incoming,
		"derivation_build": build.derivation_build}


## The card: the caption (the build's name in its state's colour, the state, SELECTED while the
## server holds it), then the state as a dot, its evaluation as a pip in the evaluation's phase
## colour, the worker it runs on as a dot in the worker's link colour with the time on it (or
## that it sits in its evaluation), and its output as a dot: stored in which cache, streaking in
## from a substituter, or not stored yet.
static func card(data: Dictionary, selected: bool = false, verdict: Dictionary = {}) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", ""))
	var color := Palette.state(state)
	var caption := {"name": str(data.get("name", "")), "color": color, "text": state, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	rows.append(CardRows.dot("state", color, state))
	rows.append(CardRows.pips("eval", 1, Palette.state(str(data.get("evaluation_phase", ""))), str(data.get("evaluation", "")), "dot", [PackedStringArray([str(data.get("evaluation", "")), str(data.get("evaluation_phase", ""))])]))
	var worker := str(data.get("worker", ""))
	if worker:
		var on_worker := float(data.get("on_worker", -1.0))
		var text := worker if on_worker < 0.0 else "%s · %s" % [worker, CardRows.age(on_worker)]
		rows.append(CardRows.dot("worker", WorkerFacts.state_color(str(data.get("worker_state", ""))), text))
	else:
		rows.append(CardRows.dot("worker", ControlsPanel.DIM, "in its evaluation"))
	var output := "not stored yet"
	var output_color := ControlsPanel.DIM
	if data.get("stored", false):
		var cache := str(data.get("cache", ""))
		output = "stored in %s" % cache if cache else "stored"
		output_color = Palette.STORE
	elif data.get("incoming", false):
		output = "streaking in"
		output_color = Palette.state("substituted")
	rows.append(CardRows.dot("output", output_color, output))
	if not verdict.is_empty():
		rows.append(HealFacts.verdict_row(verdict))
	return {"caption": caption, "rows": rows, "tooltip": str(verdict.get("sig", ""))}

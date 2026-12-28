# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BuildFacts
extends RefCounted
## A build by the numbers for its card: its state, its evaluation, the worker it runs on and for
## how long, what became of its output. A build's id for the pick is "<evaluation>/<build>".
## Pure: of() gathers, card() draws.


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
	return {"id": id, "build_id": build_id, "name": name_of(build_id), "state": build.state, "finished": build.finished,
		"evaluation_id": evaluation_id, "evaluation": evaluation.label, "evaluation_phase": evaluation.phase,
		"worker": world.worker_label(worker) if worker else "", "worker_state": worker_state,
		"on_worker": world.time - build.last_assigned_at if worker and build.last_assigned_at > 0.0 else -1.0,
		"incoming": build.incoming, "derivation_build": build.derivation_build}


## A build has no name of its own in the events: the first eight characters of its id.
static func name_of(build_id: String) -> String:
	return "build %s" % build_id.substr(0, 8)


## The card: the caption (the build's name in its state's colour, the state), then the state as a
## dot, its evaluation as a pip in the evaluation's phase colour, the worker it runs on as a dot
## in the worker's link colour with the time on it (or that it sits in its evaluation), and its
## output as a dot: built, fetched from a cache (or streaking in from one), lost to a failure, or
## still to come. SELECTED marks the held body's card (the pointer previews the others); the
## clipboard glyph copies the build's id.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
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
		rows.append(CardRows.dot("worker", FactCard.DIM, "in its evaluation"))
	var output := "still to come"
	var output_color := FactCard.DIM
	if state == "substituted":
		output = "streaking in from a cache" if data.get("incoming", false) else "fetched from a cache"
		output_color = color
	elif state in EventParser.GOOD:
		output = "built"
		output_color = Palette.STORE
	elif state in EventParser.BAD or state == "skipped":
		output = "none · %s" % state
		output_color = color
	rows.append(CardRows.dot("output", output_color, output))
	return {"caption": caption, "rows": rows, "tooltip": "", "copy": {"what": "the build's id", "text": str(data.get("build_id", ""))}}

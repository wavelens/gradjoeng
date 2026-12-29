# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ExecFacts
extends RefCounted
## An exec job (a program `gradient run` launched on an exec worker: the lit guest moon) by the
## numbers for its card: the program, its state, the worker it runs on, its evaluation, its guest.
## The job's id is the feed's key, `exec:<uuid>`. Pure: of() gathers, card() draws.

const STORE := "/nix/store/"


static func of(world: World, id: String) -> Dictionary:
	if world == null:
		return {}
	var job: Effects.ExecJobChanged = world.exec_jobs.get(id)
	var moon: Bodies.Vm = VmMoons.moon_of(world, id)
	if job == null and moon == null:
		return {}
	var worker_id: String = moon.worker_id if moon else ""
	var worker: Bodies.Worker = world.workers.get(worker_id)
	var evaluation: Bodies.Evaluation = world.evaluations.get(job.evaluation_id) if job else null
	var state: String = job.state if job else ("running" if moon.lit else "warm")
	var worker_state := ""
	if worker:
		worker_state = "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	return {"id": id, "name": world.names.get(id, "exec %s" % id.trim_prefix("exec:").left(8)), "state": state,
		"ended": state in Bodies.TERMINAL_PHASES or world.exec_job_end_times.has(id),
		"worker_id": worker_id, "worker": world.worker_label(worker) if worker else worker_id.left(8), "worker_state": worker_state,
		"evaluation_id": job.evaluation_id if job else "", "evaluation": Celestials.evaluation_name(world, evaluation) if evaluation else "",
		"evaluation_phase": evaluation.phase if evaluation else "",
		"guest": moon.id if moon else "", "lit": moon.lit if moon else false, "fading": moon.fading if moon else false}


## A program's name without its store path and hash.
static func program_name(name: String) -> String:
	if name.begins_with(STORE):
		var rest := name.substr(STORE.length())
		var dash := rest.find("-")
		return rest.substr(dash + 1) if dash >= 0 else rest
	return name


static func state_color(state: String) -> Color:
	return Palette.state(state) if Palette.STATES.has(state) else Palette.kind("worker")


## The card: the caption (the program's name in its state's colour, the state, SELECTED while the
## server holds it), then the state as a dot, the worker it runs on as a dot in the worker's link
## colour, its evaluation as a pip in the evaluation's phase colour, and its guest as a tile (lit
## while the program runs).
static func card(data: Dictionary, selected: bool = false, verdict: Dictionary = {}) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", ""))
	var color := state_color(state)
	var caption := {"name": program_name(str(data.get("name", ""))), "color": color, "text": state, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	rows.append(CardRows.dot("state", color, state))
	var worker_state := str(data.get("worker_state", ""))
	var worker_color: Color = WorkerFacts.state_color(worker_state) if worker_state else ControlsPanel.DIM
	rows.append(CardRows.dot("worker", worker_color, str(data.get("worker", "")) if data.get("worker", "") else "no guest yet"))
	var evaluation := str(data.get("evaluation", ""))
	if evaluation:
		rows.append(CardRows.pips("eval", 1, Palette.state(str(data.get("evaluation_phase", ""))), evaluation, "dot", [PackedStringArray([evaluation, str(data.get("evaluation_phase", ""))])]))
	var lit := bool(data.get("lit", false))
	var guest_text := "lit" if lit else ("fading" if data.get("fading", false) else "warm")
	rows.append(CardRows.tiles("guest", [CardRows.tile(DetectionOverlay.ACCENT if lit else Palette.VM_DARK, lit, true, false, PackedStringArray(["guest %s" % str(data.get("guest", "")).left(12), "live" if lit else "warm", str(data.get("worker", ""))]))], guest_text))
	if not verdict.is_empty():
		rows.append(HealFacts.verdict_row(verdict))
	return {"caption": caption, "rows": rows, "tooltip": str(verdict.get("sig", ""))}

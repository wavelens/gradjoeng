# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ToolkitLive
extends Node
## The resolve view's keeper: it owns the panel and its mark in the chrome, reads the shown
## system's feeds twice a second into its findings, and hands them to both. Each system keeps
## its own findings, so one that was seen before the operator looked elsewhere keeps its age.

const EVERY := 0.5
## Seconds between reads of the control server's resolve document, and before one that was
## not there is asked for again.
const DOCUMENT_EVERY := 4.0
const ABSENT_FOR := 60.0
const KEY := 33  # `!`, by its character: it sits on different keys
const INPUTS_KEY := 35  # `#`: the planner's inputs
## Seconds between reads of the planner's inputs while their page shows, and while it does not.
const INPUTS_EVERY := 5.0
const INPUTS_IDLE := 30.0

var main: Node
var panel: ResolvePanel
var mark: ResolveMark
var _findings := {}
var _levers := {}
## Per system: the control server's last resolve document, and when to ask again.
var _documents := {}
var _ask_at := {}
var _wired := {}
var _demo := {}
var _inputs := {}
var _inputs_at := {}
var _next := 0.0


func _init(p_main: Node = null) -> void:
	main = p_main
	name = "ToolkitLive"


## After the console is built: the panel and the mark go on the head-up display.
func attach() -> void:
	panel = ResolvePanel.new()
	mark = ResolveMark.new()
	mark.pressed.connect(toggle.bind(""))
	panel.requested.connect(_on_requested)
	mark.beside = main.music.button if main.get("music") != null else null
	main.hud.add_child(panel)
	main.hud.add_child(mark)
	main.moon_overlay.shields.append(panel)
	main.moon_overlay.shields.append(mark)


## The panel's key and the mark; `tab` to open it on a page (and to turn to it when open).
func toggle(tab: String = "") -> void:
	if panel.visible and (tab.is_empty() or panel.tab == tab):
		panel.close()
		return
	if not tab.is_empty():
		panel.tab = tab
	if not panel.visible:
		refresh()
		panel.open()


func _process(_delta: float) -> void:
	if main == null or panel == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _next:
		return
	_next = now + EVERY
	refresh()


## The shown system's findings, read now.
func refresh() -> void:
	var star: StarSystem = main.system
	if star == null:
		return
	if not _findings.has(star.index):
		_findings[star.index] = Findings.new()
		_levers[star.index] = ResolveLevers.new()
	var findings: Findings = _findings[star.index]
	var levers: ResolveLevers = _levers[star.index]
	_read_document(star)
	var document: Dictionary = _documents.get(star.index, {})
	levers.reachable = star.demo != null or (star.control_poll != null and star.control_seen)
	levers.update(document if not document.is_empty() else null)
	var facts := facts_of(star)
	if document.get("triage") is Dictionary:
		facts["triage"] = document["triage"]
	findings.observe(star.fleet if star.feed.answered else null, facts, ApiSource.now())
	panel.findings = findings
	panel.levers = levers
	panel.audit = document["audit"] if document.get("audit") is Array else []
	panel.standing = document["standing"] if document.get("standing") is Array else []
	panel.changes = document["changes"] if document.get("changes") is Array else []
	_read_inputs(star)
	panel.page.inputs = _inputs[star.index]
	panel.focus = focus_of(star)
	panel.candidates = candidates_of(star)
	if star.demo:
		panel.seat = {"view_only": false, "operator": main.operator if main.operator else "demo", "key": true}
	else:
		panel.seat = {"view_only": main.view_only, "operator": main.operator, "key": star.options != null and star.options.dispatch_key != ""}
	panel.feed_state = star.feed.state() if star.feed.configured else ""
	panel.title = star.fleet.label
	mark.count = findings.listed.size()
	mark.worst = findings.worst()
	mark.lit = panel.visible


## What Findings.observe wants of a system besides its fleet.
static func facts_of(star: StarSystem) -> Dictionary:
	var workers := []
	for worker: Bodies.Worker in star.world.workers.values():
		if worker.assigned <= 0 or not worker.connected:
			continue
		var role := star.fleet.topology.role_of(worker.id, star.world)
		workers.append({"id": worker.id, "name": star.world.worker_label(worker), "assigned": worker.assigned, "pool": str(role["which"]) if role["role"] == Topology.ROLE_DISPATCHER else ""})
	return {
		"feed_silent": star.fleet_poll.failing_for() if star.fleet_poll else 0.0,
		"control_silent": star.control_poll.failing_for() if star.control_poll else 0.0,
		"workers": workers,
		"triage": {},
	}


## The body the console has picked, as a lever's target: {kind, id, name} ({} for none).
func focus_of(star: StarSystem) -> Dictionary:
	var kind: String = main.focus.kind
	var id: String = main.focus.id
	if id.is_empty():
		return {}
	var name := id.left(8)
	match kind:
		"worker":
			if star.world.workers.has(id):
				name = star.world.worker_label(star.world.workers[id])
		"moon":
			kind = "node"
			name = id
	return {"kind": kind, "id": id, "name": name}


## The bodies a lever may be pulled on, by kind: the pools the feed scales or lists, the
## workers, the hosts that are out first, the evaluations in flight (newest first), the exec
## hosts, the healer.
const CANDIDATES_MOST := 24
static func candidates_of(star: StarSystem) -> Dictionary:
	var pools := []
	var seen := {}
	for pool: String in star.fleet.topology.scaling.get("entries", {}):
		seen[pool] = true
	for host in star.fleet.hosts:
		seen[host.partition] = true
	for pool: String in seen:
		if not pool.is_empty():
			pools.append({"kind": "pool", "id": pool, "name": pool})
	var workers := []
	for worker: Bodies.Worker in star.world.workers.values():
		if not worker.is_proxy_worker:
			workers.append({"kind": "worker", "id": worker.id, "name": star.world.worker_label(worker)})
	workers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"]))
	var nodes := []
	for wanted in [true, false]:
		for host in star.fleet.hosts:
			if (host.state in ["down", "drain"]) == wanted and nodes.size() < CANDIDATES_MOST:
				nodes.append({"kind": "node", "id": host.name, "name": host.name})
	var evaluations := []
	for row in star.fleet.evaluations:
		if row.status in ["building", "evaluating", "fetching", "waiting", "queued", "failed"] and evaluations.size() < CANDIDATES_MOST:
			evaluations.append({"kind": "evaluation", "id": row.id, "name": "%s %s" % [row.id.left(8), row.status]})
	var hosts := []
	for host: String in star.fleet.topology.exec_hosts:
		hosts.append({"kind": "exec_host", "id": host, "name": host})
	return {"pool": pools, "worker": workers.slice(0, CANDIDATES_MOST), "node": nodes, "evaluation": evaluations, "exec_host": hosts,
		"healer": [{"kind": "healer", "id": "healer", "name": "healer"}] if star.fleet.healer.known else []}


## Asks the system's control server for its resolve document when that is due; the demo's
## stand-in answers at once.
func _read_document(star: StarSystem) -> void:
	if star.demo:
		if not _demo.has(star.index):
			_demo[star.index] = DemoResolve.new(ApiSource.now())
		_documents[star.index] = _demo[star.index].document(star.demo.feed.clock, ApiSource.now())
		return
	if star.control_poll == null:
		_documents.erase(star.index)
		return
	if not _wired.has(star.control_poll.get_instance_id()):
		_wired[star.control_poll.get_instance_id()] = true
		star.control_poll.replied.connect(_on_replied.bind(star))
	var now := Time.get_ticks_msec() / 1000.0
	if now >= float(_ask_at.get(star.index, 0.0)):
		_ask_at[star.index] = now + DOCUMENT_EVERY
		star.control_poll.read(ResolveDesk.DOCUMENT)


## Reads the planner's inputs and their log when due; the demo's stand-in answers at once.
func _read_inputs(star: StarSystem) -> void:
	if not _inputs.has(star.index):
		_inputs[star.index] = SolverInputs.new()
	var inputs: SolverInputs = _inputs[star.index]
	if star.demo:
		var demo: DemoResolve = _demo[star.index]
		inputs.update(demo.solver.document())
		inputs.entries = demo.solver.entries
		return
	if star.control_poll == null:
		inputs.update(null)
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now >= float(_inputs_at.get(star.index, 0.0)):
		_inputs_at[star.index] = now + (INPUTS_EVERY if panel.visible and panel.tab == "inputs" else INPUTS_IDLE)
		star.control_poll.read(SolverInputs.INPUTS)
		if panel.visible and panel.tab == "inputs":
			star.control_poll.read(SolverInputs.LOG)


func _on_replied(path: String, ok: bool, answer: Dictionary, star: StarSystem) -> void:
	if path == SolverInputs.INPUTS:
		var inputs: SolverInputs = _inputs.get(star.index)
		if inputs != null:
			inputs.update(answer if ok else null)
		if not ok and int(answer.get("http", 0)) in FleetPoll.GONE_CODES:
			_inputs_at[star.index] = Time.get_ticks_msec() / 1000.0 + ABSENT_FOR
		return
	if path == SolverInputs.LOG:
		if ok and answer.get("entries") is Array and _inputs.has(star.index):
			_inputs[star.index].entries = answer["entries"]
		return
	if path == ResolveDesk.DOCUMENT:
		if ok and answer.get("levers") is Array:
			_documents[star.index] = answer
		else:
			_documents.erase(star.index)
			if int(answer.get("http", 0)) in FleetPoll.GONE_CODES:
				_ask_at[star.index] = Time.get_ticks_msec() / 1000.0 + ABSENT_FOR
		return
	if star == main.system:
		panel.answer(path, ok, answer)
		if path != SolverInputs.DRY_RUN:
			_ask_at[star.index] = 0.0  # the log has a new line: read it now
			_inputs_at[star.index] = 0.0


## A request of the panel's desk goes to the shown system's control server, with the key.
func _on_requested(path: String, body: Dictionary) -> void:
	var star: StarSystem = main.system
	if star.demo:
		if path == SolverInputs.DRY_RUN:
			var changes: Dictionary = body["changes"] if body.get("changes") is Dictionary else {}
			panel.answer.call_deferred(path, true, _demo[star.index].solver.dry_run(changes, ApiSource.now()))
			return
		var reply: Dictionary = _demo[star.index].post(path, body, ApiSource.now())
		panel.answer.call_deferred(path, reply["ok"], reply["answer"])
	elif star.control_poll and not main.view_only:
		star.control_poll.ask(path, body, star.options.dispatch_key if star.options else "")
	else:
		panel.answer.call_deferred(path, false, {"error": "no control server to ask"})

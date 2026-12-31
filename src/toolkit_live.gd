# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ToolkitLive
extends Node
## The resolve view's keeper: it owns the panel and its mark in the chrome, reads the shown
## system's feeds twice a second into its findings, and hands them to both. Each system keeps
## its own findings, so one that was seen before the operator looked elsewhere keeps its age.

const EVERY := 0.5
const KEY := 33  # `!`, by its character: it sits on different keys

var main: Node
var panel: ResolvePanel
var mark: ResolveMark
var _findings := {}
var _levers := {}
var _next := 0.0


func _init(p_main: Node = null) -> void:
	main = p_main
	name = "ToolkitLive"


## After the console is built: the panel and the mark go on the head-up display.
func attach() -> void:
	panel = ResolvePanel.new()
	mark = ResolveMark.new()
	mark.pressed.connect(toggle)
	mark.beside = main.music.button if main.get("music") != null else null
	main.hud.add_child(panel)
	main.hud.add_child(mark)
	main.moon_overlay.shields.append(panel)
	main.moon_overlay.shields.append(mark)


## The panel's key and the mark.
func toggle() -> void:
	if panel.visible:
		panel.close()
	else:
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
	findings.observe(star.fleet if star.feed.answered else null, facts_of(star), ApiSource.now())
	panel.findings = findings
	panel.levers = _levers[star.index]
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
		"triage": DemoIncidents.triage(star.demo.feed.clock) if star.demo else {},
	}

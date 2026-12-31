# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const NOW := 1767225600.0
const POOL := {"kind": "pool", "id": "arm", "name": "arm"}
const WORKER := {"kind": "worker", "id": "w3", "name": "builder-3"}


## A desk, the demo's server and its levers as that server offers them.
static func bench() -> Array:
	var server := DemoResolve.new(NOW)
	var levers := ResolveLevers.new()
	levers.update(server.document(0.0, NOW))
	return [ResolveDesk.new(), server, levers]


static func send(desk: ResolveDesk, server: DemoResolve, request: Dictionary, now: float = NOW) -> void:
	if request.is_empty():
		return
	var reply := server.post(str(request["path"]), request["body"], now)
	desk.answer(str(request["path"]), reply["ok"], reply["answer"], now)


func test_a_read_is_asked_at_once_and_its_lines_shown() -> void:
	var b := bench()
	var desk: ResolveDesk = b[0]
	var request := desk.begin(b[2].by_id("queue-reasons"), POOL, "sam")
	equal(request["path"], ResolveDesk.READ)
	send(desk, b[1], request)
	equal(desk.stage, ResolveDesk.DONE)
	check(desk.result["ok"])
	check(str(desk.result["lines"][0]).begins_with("arm"))
	check(b[1].audit.is_empty(), "a look leaves no line")


func test_a_change_needs_a_reason_a_preview_and_a_held_confirmation() -> void:
	var b := bench()
	var desk: ResolveDesk = b[0]
	var server: DemoResolve = b[1]
	check(desk.begin(b[2].by_id("pin-scaler-min"), POOL, "sam").is_empty(), "nothing is sent on opening")
	equal(desk.stage, ResolveDesk.REASON)
	check(desk.ask_preview().is_empty(), "no preview without a reason")
	equal(desk.error, "a reason first")
	desk.set_reason("a wave of pull requests")
	desk.step_value(2)
	desk.step_minutes(3)
	equal([desk.value, desk.minutes], [4, 45])
	desk.step_minutes(99)
	equal(desk.minutes, 60, "bounded")
	send(desk, server, desk.ask_preview())
	equal(desk.stage, ResolveDesk.READY)
	equal(desk.confirm(), ResolveLevers.HOLD)
	equal(desk.preview["will"][0], "arm minimum 1 -> 4 nodes")
	near(desk.preview["ends_in"], 3600.0)
	check(desk.press().is_empty(), "a press is not a hold")
	check(desk.hold(0.5).is_empty())
	desk.release()
	check(desk.hold(1.0).is_empty(), "the hold starts over")
	var request := desk.hold(0.3)
	equal(request["path"], ResolveDesk.APPLY)
	send(desk, server, request)
	equal(desk.stage, ResolveDesk.DONE)
	check(desk.result["ok"])
	equal(desk.result["undo"]["word"], "release")
	equal(server.audit[0]["by"], "sam")
	equal(server.audit[0]["reason"], "a wave of pull requests")
	equal(server.standing.size(), 1)
	# the way back: a preview and a press
	check(desk.begin(b[2].by_id("pin-scaler-min"), POOL, "sam", true).is_empty())
	desk.set_reason("wave over")
	send(desk, server, desk.ask_preview())
	equal(desk.confirm(), ResolveLevers.PRESS)
	send(desk, server, desk.press())
	check(desk.result["ok"])
	check(server.standing.is_empty())
	equal(server.audit.size(), 2)


func test_a_lever_without_a_way_back_wants_the_name_typed() -> void:
	var b := bench()
	var desk: ResolveDesk = b[0]
	desk.begin(b[2].by_id("restart-worker"), WORKER, "sam")
	desk.set_reason("holds builds with nothing behind them")
	send(desk, b[1], desk.ask_preview())
	equal(desk.confirm(), ResolveLevers.TYPE)
	equal(desk.preview["loses"], 14)
	desk.typed = "builder"
	check(desk.press().is_empty())
	equal(desk.error, "type builder-3")
	desk.typed = "builder-3"
	send(desk, b[1], desk.press())
	check(desk.result["ok"])
	equal(b[1].audit[0]["lever"], "restart-worker")


func test_a_change_of_the_numbers_or_a_stale_preview_asks_again() -> void:
	var b := bench()
	var desk: ResolveDesk = b[0]
	desk.begin(b[2].by_id("pin-scaler-min"), POOL, "sam")
	desk.set_reason("why")
	send(desk, b[1], desk.ask_preview())
	desk.step_value(1)
	equal(desk.stage, ResolveDesk.REASON, "the preview was of another number")
	send(desk, b[1], desk.ask_preview())
	desk.tick(NOW + 61.0)
	equal(desk.stage, ResolveDesk.REASON)
	equal(desk.error, "the preview ran out")
	# and the server holds a token no longer than it said
	send(desk, b[1], desk.ask_preview())
	var request := desk.hold(2.0)
	send(desk, b[1], request, NOW + 200.0)
	check(not desk.result["ok"])


func test_the_server_refuses_what_is_off_unnamed_or_unregistered() -> void:
	var server := DemoResolve.new(NOW)
	var body := {"lever": "exec-host-override", "target": {"kind": "exec_host", "id": "h", "name": "h"}, "reason": "r", "by": "sam"}
	equal(server.post(ResolveDesk.PREVIEW, body, NOW)["answer"]["error"], "exec-host-override is off")
	body["lever"] = "hold-node"
	body["by"] = ""
	check(not server.post(ResolveDesk.PREVIEW, body, NOW)["ok"], "no name, no change")
	var roll := {"lever": "rollback-live-change", "target": {"kind": "change", "id": "pool-arm-12", "name": "pool-arm-12"}, "reason": "r", "by": "sam"}
	equal(server.post(ResolveDesk.PREVIEW, roll, NOW)["answer"]["error"], "no rollback registered")
	roll["target"]["id"] = "server-41"
	check(server.post(ResolveDesk.PREVIEW, roll, NOW)["ok"])
	check(not server.post(ResolveDesk.APPLY, {"token": "made-up"}, NOW)["ok"])


func test_a_held_lever_ends_by_itself() -> void:
	var b := bench()
	var desk: ResolveDesk = b[0]
	var server: DemoResolve = b[1]
	desk.begin(b[2].by_id("pin-scaler-min"), POOL, "sam")
	desk.set_reason("why")
	send(desk, server, desk.ask_preview())
	send(desk, server, desk.hold(2.0))
	equal(server.document(0.0, NOW + 60.0)["standing"].size(), 1)
	check(server.document(0.0, NOW + 1801.0)["standing"].is_empty())
	equal(server.audit[0]["reason"], "ended by itself")


func test_the_panel_pulls_a_lever_on_the_finding_or_says_what_is_missing() -> void:
	var panel := ResolvePanel.new()
	var server := DemoResolve.new(NOW)
	panel.levers.update(server.document(0.0, NOW))
	panel.findings.observe(Fleet.new(), {"triage": {"orphans": [{"worker": "w3", "name": "builder-3", "builds": 14, "since_s": 400.0}]}}, NOW)
	var sent := []
	panel.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	panel.pull(panel.levers.by_id("restart-worker"))
	check(not panel.desk.active(), "no name at the console")
	panel.seat = {"operator": "sam", "key": true}
	panel.pull(panel.levers.by_id("abort-evaluation"))
	check(not panel.desk.active(), "nothing picked that it could act on")
	panel.focus = {"kind": "evaluation", "id": "e1", "name": "tools"}
	panel.pull(panel.levers.by_id("abort-evaluation"))
	equal(panel.desk.target["id"], "e1")
	panel.escape()
	panel.key(KEY_ENTER)
	equal(panel.desk.lever.id, "release-orphan-builds", "the finding's first lever, on its worker")
	equal(panel.desk.target["id"], "w3")
	panel.desk.set_reason("stuck")
	panel.enter()
	equal(sent[-1][0], ResolveDesk.PREVIEW)
	equal(sent[-1][1]["by"], "sam")
	panel.escape()
	check(not panel.desk.active())
	panel.key(KEY_TAB)
	equal(panel.tab, "inputs")
	panel.key(KEY_3)
	equal(panel.tab, "log")
	panel.free()

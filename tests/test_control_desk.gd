# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const ARM := {"control": "drain", "target": "n1", "confirm": "lab: D drains n1", "runs": "scontrol update nodename=n1 state=drain", "seconds": 10.0}


## A desk on the fixture state, with the fleet host n1 highlighted (the camera on its moon, or its
## row in the list) unless `highlighted` is false.
func desk(now: float = 100.0, highlighted: bool = true) -> ControlDesk:
	var desk_ := ControlDesk.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = now
	desk_.update(controls)
	if highlighted:
		desk_.set_highlight("moon", "n1", "n1")
	return desk_


func test_a_key_arms_and_the_same_key_fires_within_the_window() -> void:
	var desk_ := desk()
	equal(desk_.press("d", 100.0), {"path": "/control/arm", "body": {"control": "drain"}}, "lower case works")
	equal(desk_.awaiting, "/control/arm")
	equal(desk_.press("U", 100.5), {}, "nothing else goes out while an answer is awaited")
	desk_.answer("/control/arm", true, ARM, 101.0)
	equal(desk_.awaiting, "")
	check(desk_.pending != null and desk_.open_pending(105.0) != null)
	equal([desk_.pending.id, desk_.pending.key, desk_.pending.confirm, desk_.pending.runs, desk_.pending.reason], ["drain", "D", ARM["confirm"], ARM["runs"], true], "the key and the reason flag come from the control")
	equal(ControlDesk.countdown_text(desk_.pending, 103.0), "FIRE within 8 s: D again, or the button")
	desk_.reason = " disk full "
	equal(desk_.press("D", 105.0), {"path": "/control/fire", "body": {"control": "drain", "reason": "disk full"}})
	desk_.answer("/control/fire", true, {"control": "drain", "target": "n1", "started": true}, 105.5)
	equal(desk_.pending, null)
	equal(desk_.notice_text(106.0), "FIRE drain n1 sent")
	check(not desk_.notice_error)
	equal(desk_.notice_text(106.0 + ControlDesk.NOTICE_SECONDS), "", "the notice fades")


func test_the_window_lapses_and_another_key_rearms() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	equal(desk_.press("D", 111.0), {}, "after the window: no fire")
	equal(desk_.pending, null)
	check(desk_.notice_error and desk_.notice_text(111.0).contains("lapsed"), desk_.notice_text(111.0))
	desk_.press("D", 112.0)
	desk_.answer("/control/arm", true, ARM, 112.0)
	equal(desk_.press("U", 113.0), {"path": "/control/arm", "body": {"control": "resume"}}, "another key arms that control")
	equal(desk_.pending, null, "and drops the pending one")
	desk_.answer("/control/arm", true, {"control": "resume", "target": "n1", "confirm": "lab: U resumes n1", "runs": "scontrol update nodename=n1 state=resume", "seconds": 10.0}, 113.0)
	equal([desk_.pending.id, desk_.pending.key, desk_.pending.reason], ["resume", "U", false])
	desk_.tick(130.0)
	equal(desk_.pending, null, "a tick closes a lapsed window")
	check(desk_.notice_text(130.0).contains("press U again"))


func test_disabled_controls_and_unknown_keys_send_nothing() -> void:
	var desk_ := desk()
	equal(desk_.press("K", 100.0), {}, "cancel job needs a job")
	equal(desk_.notice_text(100.0), "cancel job: select a job")
	check(desk_.notice_error)
	equal(desk_.press("Z", 100.0), {})
	check(desk_.handles("k") and desk_.handles("a") and not desk_.handles("z"))
	equal(desk_.activate("nope", 100.0), {})
	equal(desk_.fire(100.0), {}, "nothing armed")
	equal(desk_.notice_text(100.0), "nothing is armed")


func test_the_armed_toggle_lands_in_the_state_at_once() -> void:
	var desk_ := desk()
	equal(desk_.press("a", 100.0), {"path": "/control/armed", "body": {"on": false}}, "it was on")
	desk_.answer("/control/armed", true, {"armed": false, "armed_for": 0.0}, 100.0)
	check(not desk_.controls.armed)
	equal(desk_.notice_text(100.0), "ARMED off")
	equal(desk_.press("A", 101.0), {"path": "/control/armed", "body": {"on": true}})
	desk_.answer("/control/armed", true, {"armed": true, "armed_for": 180.0}, 101.0)
	equal([desk_.controls.armed, desk_.controls.armed_for, desk_.controls.received], [true, 180.0, 101.0])
	equal(desk_.notice_text(101.0), "ARMED on for 180 s")
	equal(desk_.controls.header(161.0)["armed_for"], 120.0, "the header counts from the answer")


func test_disarming_gates_the_controls_at_once_and_arming_frees_them() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	check(desk_.pending != null and desk_.controls.action_of("drain").enabled)
	desk_.press("A", 101.0)
	desk_.answer("/control/armed", true, {"armed": false, "armed_for": 0.0}, 101.0)
	equal([desk_.controls.action_of("drain").enabled, desk_.controls.action_of("drain").hint], [false, "ARMED off"], "a mutating control is held back the moment the toggle is off")
	equal([desk_.controls.action_of("delete").enabled, desk_.controls.action_of("delete").armed_left], [false, 0.0])
	check(desk_.controls.action_of("inspect").enabled, "a read-only control stays free")
	equal(desk_.pending, null, "the pending arm of a mutating control is dropped")
	equal(desk_.badges(101.0)[0]["text"], "SAFE")
	desk_.press("A", 102.0)
	desk_.answer("/control/armed", true, {"armed": true, "armed_for": 180.0}, 102.0)
	equal([desk_.controls.action_of("drain").enabled, desk_.controls.action_of("drain").hint], [true, ""], "free again at once")
	equal([desk_.controls.action_of("cancel").enabled, desk_.controls.action_of("cancel").hint], [false, "select a job"], "another guard keeps its own words")
	equal(desk_.badges(102.0)[0]["text"], "ARMED 180s")
	desk_.tick(102.0 + 180.0)
	check(not desk_.controls.armed and not desk_.controls.action_of("drain").enabled, "the toggle running out gates them too")


func test_refusals_become_the_notice_and_drop_the_arm() -> void:
	var desk_ := desk()
	desk_.press("X", 100.0)
	desk_.answer("/control/arm", false, {"error": "ARMED is off: switch it on first"}, 100.0)
	equal([desk_.pending, desk_.awaiting, desk_.notice_text(100.0), desk_.notice_error], [null, "", "ARMED is off: switch it on first", true])
	desk_.press("D", 101.0)
	desk_.answer("/control/arm", true, ARM, 101.0)
	desk_.press("D", 102.0)
	desk_.answer("/control/fire", false, {}, 102.0)
	equal([desk_.pending, desk_.notice_text(102.0)], [null, "refused"])


func test_cancel_select_and_badges() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	desk_.cancel(101.0)
	equal([desk_.pending, desk_.notice_text(101.0), desk_.notice_error], [null, "drain cancelled", false])
	equal(desk_.select_job("8"), {"path": "/control/select", "body": {"job": "8"}})
	equal(desk_.select_node("n2"), {"path": "/control/select", "body": {"node": "n2"}})
	desk_.answer("/control/select", true, {"node": "", "job": "8", "kind": "job", "id": "8", "name": "8", "role": ""}, 101.0)
	equal([desk_.controls.selection_text(), desk_.controls.selected_node], ["job 8", ""], "the server holds one body: the job replaced the node")
	equal(desk_.badges(100.0), [{"text": "ARMED 170s", "tone": "armed"}])
	desk_.controls.armed = false
	desk_.controls.hold = true
	desk_.controls.busy = "drain n1"
	equal(desk_.badges(100.0).map(func(badge: Dictionary) -> String: return badge["text"]), ["SAFE", "HOLD", "busy: drain n1"])
	equal(ControlDesk.new().badges(0.0), [{"text": "control: unreachable", "tone": "error"}])
	equal(ControlDesk.new().status_text(0.0), "waiting for the control server's first answer")
	equal(ControlDesk.new().status_text(0.0, false), "no --control-url given: nothing to arm from here")
	equal(desk_.status_text(0.0), "")
	equal(desk_.status_text(7.2), "control server unreachable for 7 s")
	desk_.controls.poll_error = "no pod"
	equal(desk_.status_text(0.0), "poll: no pod")


func test_at_the_start_the_camera_rests_on_the_server_and_the_panel_says_so() -> void:
	equal(ControlDesk.highlighted({}, "", "", false), {"kind": "sun", "id": ""}, "no list, no followed body: the server")
	equal(ControlDesk.highlighted({}, "evaluation", "e1", true), {"kind": "evaluation", "id": "e1"}, "the followed body")
	equal(ControlDesk.highlighted({"kind": "worker", "id": "w1"}, "evaluation", "e1", true), {"kind": "worker", "id": "w1"}, "the list's cursor row before the followed body")
	var desk_ := desk(100.0, false)
	equal([desk_.controls.selected_node, desk_.controls.selected_job], ["n1", "7"], "an old server naming a node and a job")
	equal(desk_.header_text(), ControlDesk.NOTHING_HIGHLIGHTED, "but that never stands in for the highlight")
	equal(desk_.active_kind(), "")
	check(not desk_.handles("d"))
	var start := ControlDesk.highlighted({}, "", "", false)
	desk_.set_highlight(start["kind"], start["id"], "the server", PackedStringArray(["server"]))
	equal(desk_.header_text(), "highlighted: server")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.title), ["SERVER"])
	check(not desk_.handles("d") and not desk_.handles("i"), "no fleet keys on the server")
	desk_.set_highlight("worker", "w1", "worker one")
	equal(desk_.header_text(), "highlighted: worker one", "another body followed: that one, whatever the server selected")
	desk_.set_highlight("build", "e1/b1", "build 01a2b5bb")
	equal(desk_.header_text(), "highlighted: build 01a2b5bb", "the kind once")
	check(not desk_.shows_node_jobs())
	desk_.set_highlight("moon", "n2", "n2")
	desk_.press("I", 100.0)
	desk_.answer("/control/select", true, {"node": "n2", "job": ""}, 100.5)
	equal(desk_.controls.selection_text(), "node n2")
	check(desk_.shows_node_jobs(), "its jobs belong on the panel")
	desk_.set_highlight("moon", "n1", "n1")
	check(desk_.shows_node_jobs(), "another host highlighted: that one's jobs, whatever the server holds")
	desk_.set_highlight("worker", "w1", "worker one")
	check(not desk_.shows_node_jobs(), "no host: no jobs")


func test_the_highlight_picks_the_kind_and_the_header_names_it() -> void:
	var desk_ := desk()
	equal(desk_.active_kind(), "moon")
	equal(desk_.header_text(), "highlighted: slurm node n1")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["fleet"])
	desk_.set_highlight("evaluation", "e1", "gobgp.nix", PackedStringArray(["evaluation: gobgp.nix", "state: queued"]))
	equal(desk_.active_kind(), "evaluation")
	equal(desk_.header_text(), "highlighted: evaluation gobgp.nix")
	equal(desk_.facts(), PackedStringArray(["evaluation: gobgp.nix", "state: queued"]))
	var shown := desk_.groups()
	equal([shown.size(), shown[0].title, shown[0].kind, shown[0].actions.size()], [1, "EVALUATION", "evaluation", 0], "no server controls for it yet")
	equal(shown[0].lines, PackedStringArray([ControlDesk.NO_ACTIONS]))
	check(desk_.handles("a") and not desk_.handles("d") and not desk_.handles("i"), "the fleet's keys do not apply")
	equal(desk_.press("D", 100.0), {}, "nor do they arm anything")
	desk_.set_highlight("beacon", "cache.nixos.org", "", PackedStringArray(["substituter: cache.nixos.org", "×3"]))
	equal(desk_.header_text(), "highlighted: substituter cache.nixos.org", "the id names a body without a name")
	equal(desk_.groups()[0].title, "SUBSTITUTER")
	desk_.set_highlight("moon", "n2", "n2")
	equal(desk_.header_text(), "highlighted: slurm node n2")
	equal(desk_.groups()[0].id, "fleet", "a fleet host shows the fleet's controls")
	check(desk_.handles("d"))
	desk_.set_highlight("", "")
	equal(desk_.header_text(), ControlDesk.NOTHING_HIGHLIGHTED)
	var bare := ControlDesk.new()
	equal([bare.active_kind(), bare.header_text(), bare.groups().size()], ["", ControlDesk.NOTHING_HIGHLIGHTED, 0])
	bare.set_highlight("moon", "n1")
	equal(bare.groups()[0].lines, PackedStringArray([ControlDesk.NO_SERVER]), "before the server's first answer")


## The pointer rests on evaluation e2 while the camera follows e1 and K (abort) is pressed twice:
## the highlight has no pointer to read (ControlDesk.highlighted takes none), so the select, the
## arm and the fire all name e1, and nothing ever names e2.
func test_a_hovered_body_under_an_armed_key_never_receives_the_action() -> void:
	var desk_ := desk(100.0, false)
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["armed"] = true
	snapshot["armed_for"] = 60.0
	snapshot["groups"] = snapshot["groups"] + [
		{"id": "evaluation", "title": "EVALUATION", "kind": "evaluation", "lines": [], "controls": [
			{"id": "eval_abort", "key": "K", "label": "abort", "needs": "evaluation", "two_press": false, "mutates": true, "enabled": true, "hint": ""}]}]
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	desk_.update(controls)
	var hovered := {"kind": "evaluation", "id": "e2"}
	var picked := ControlDesk.highlighted({}, "evaluation", "e1", true)
	equal(picked, {"kind": "evaluation", "id": "e1"}, "the followed body, whatever the pointer rests on")
	check(picked != hovered)
	desk_.set_highlight(picked["kind"], picked["id"], "proj/task@e1")
	equal(desk_.press("K", 101.0), {"path": "/control/select", "body": {"kind": "evaluation", "id": "e1", "name": "proj/task@e1"}}, "the armed key selects the followed body on the server")
	equal(desk_.answer("/control/select", true, {"node": "", "job": "", "kind": "evaluation", "id": "e1", "name": "proj/task@e1", "role": ""}, 101.5), {"path": "/control/arm", "body": {"control": "eval_abort"}})
	desk_.answer("/control/arm", true, {"control": "eval_abort", "target": "e1", "confirm": "lab: K aborts e1", "runs": "gradient --json evaluation abort e1", "seconds": 10.0}, 102.0)
	equal([desk_.pending.id, desk_.pending.runs], ["eval_abort", "gradient --json evaluation abort e1"], "the arm names the followed body")
	equal(desk_.press("K", 103.0), {"path": "/control/fire", "body": {"control": "eval_abort"}}, "the second press fires it")
	equal([desk_.highlight["kind"], desk_.highlight["id"], desk_.controls.selected_id], ["evaluation", "e1", "e1"], "e2 was never named")


func test_a_highlighted_host_is_selected_before_its_control_and_the_arm_follows() -> void:
	var desk_ := desk()
	desk_.set_highlight("moon", "n2", "n2")
	equal(desk_.press("I", 100.0), {"path": "/control/select", "body": {"node": "n2"}}, "the server takes the host first")
	equal(desk_.awaiting, "/control/select")
	equal(desk_.press("D", 100.2), {}, "nothing else while the select is out")
	equal(desk_.answer("/control/select", true, {"node": "n2", "job": ""}, 100.5), {"path": "/control/arm", "body": {"control": "inspect"}}, "then the arm goes out")
	equal([desk_.controls.selected_node, desk_.awaiting], ["n2", "/control/arm"])
	equal(desk_.answer("/control/arm", true, {"control": "inspect", "target": "n2", "confirm": "lab: I inspects n2", "runs": "kubectl describe pod w-n2", "seconds": 10.0}, 101.0),
		{"path": "/control/fire", "body": {"control": "inspect"}}, "a control that changes nothing fires with its arm's answer")
	equal([desk_.pending, desk_.awaiting], [null, "/control/fire"], "no confirm, no window")
	equal(desk_.answer("/control/fire", true, {"control": "inspect", "target": "n2", "started": true}, 102.5), {})
	equal(desk_.press("I", 103.0), {"path": "/control/arm", "body": {"control": "inspect"}}, "the host is the server's now: the arm goes straight out")
	desk_.answer("/control/arm", false, {"error": "busy"}, 103.5)
	desk_.set_highlight("moon", "n9", "n9")
	desk_.press("U", 104.0)
	equal(desk_.answer("/control/select", false, {"error": "no node 'n9' in the last poll"}, 104.5), {}, "a refused select drops the waiting arm")
	equal([desk_._arm_after_select, desk_.awaiting, desk_.notice_text(105.0)], ["", "", "no node 'n9' in the last poll"])
	equal(desk_.press("H", 106.0), {"path": "/control/arm", "body": {"control": "hold"}}, "a control that needs no node does not select")


func test_a_new_state_without_the_pending_control_drops_it() -> void:
	var desk_ := desk()
	desk_.press("D", 100.0)
	desk_.answer("/control/arm", true, ARM, 100.0)
	desk_.update(Controls.parse({"armed": false, "groups": []}))
	equal(desk_.pending, null)


func test_a_dispatching_worker_shows_its_role_groups_and_is_selected_before_the_arm() -> void:
	var desk_ := desk(100.0, false)
	desk_.set_highlight("worker", "w9", "builder-a-0", PackedStringArray(["dispatches to: partition pool-a"]), "dispatcher")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["scale"], "the dispatcher's group only")
	equal(desk_.facts(), PackedStringArray(["dispatches to: partition pool-a"]))
	check(desk_.handles("u") and desk_.handles("N") and not desk_.handles("T") and not desk_.handles("D"), "its keys, not the exec host's or the fleet's")
	equal(desk_.press("U", 100.0), {"path": "/control/select", "body": {"kind": "worker", "id": "w9", "name": "builder-a-0"}}, "the server takes the worker first")
	equal(desk_.awaiting, "/control/select")
	var next := desk_.answer("/control/select", true, {"node": "n1", "job": "7", "kind": "worker", "id": "w9", "name": "builder-a-0", "role": "dispatcher"}, 100.5)
	equal(next, {"path": "/control/arm", "body": {"control": "scale_up"}}, "then the arm goes out")
	equal([desk_.controls.selected_id, desk_.controls.selected_role], ["w9", "dispatcher"])
	desk_.answer("/control/arm", true, {"control": "scale_up", "target": "pool-a", "confirm": "lab: U again raises pool-a's target", "runs": "write overrides: pool-a hold_target 4", "seconds": 10.0}, 101.0)
	equal([desk_.pending.id, desk_.pending.reason, desk_.pending.prompt], ["scale_up", true, "hold minutes (default 30)"], "the prompt for the text line comes from the control")
	equal(desk_.press("N", 102.0), {"path": "/control/arm", "body": {"control": "set_min"}}, "the worker is selected: another key arms at once")
	desk_.set_highlight("worker", "w8", "exec-host-a", PackedStringArray(), "exec_host")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["exec"])
	check(desk_.handles("T") and not desk_.handles("U"))
	desk_.set_highlight("worker", "w7", "plain", PackedStringArray(), "")
	var shown := desk_.groups()
	equal([shown.size(), shown[0].title, shown[0].lines], [1, "WORKER", PackedStringArray([ControlDesk.NO_ACTIONS])], "a worker with no role has no controls yet")


func test_an_evaluation_a_build_or_a_plain_worker_is_selected_on_the_server_before_its_control_arms() -> void:
	var desk_ := desk(100.0, false)
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["groups"] = snapshot["groups"] + [
		{"id": "evaluation", "title": "EVALUATION", "kind": "evaluation", "lines": ["gradient cli: gradient"], "controls": [
			{"id": "eval_summary", "key": "I", "label": "summary (failed builds)", "needs": "evaluation", "two_press": false, "mutates": false, "enabled": false, "hint": "select an evaluation"},
			{"id": "eval_abort", "key": "K", "label": "abort", "needs": "evaluation", "two_press": false, "mutates": true, "enabled": false, "hint": "ARMED off"}]},
		{"id": "build", "title": "BUILD", "kind": "build", "lines": ["gradient cli: gradient"], "controls": [
			{"id": "build_log", "key": "I", "label": "log (last lines)", "needs": "build", "two_press": false, "mutates": false, "enabled": false, "hint": "select a build"}]},
		{"id": "worker", "title": "WORKER", "kind": "worker", "lines": ["gradient cli: gradient"], "controls": [
			{"id": "worker_check", "key": "V", "label": "check connection", "needs": "worker", "two_press": false, "mutates": false, "enabled": false, "hint": "select a worker"}]}]
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	desk_.update(controls)
	desk_.set_highlight("evaluation", "e1", "proj/task@abc")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["evaluation"])
	check(desk_.handles("i") and desk_.handles("K") and not desk_.handles("D"), "the evaluation's keys only")
	equal(desk_.press("i", 100.0), {"path": "/control/select", "body": {"kind": "evaluation", "id": "e1", "name": "proj/task@abc"}}, "the server takes the evaluation first, disabled as the control reads before that")
	var next := desk_.answer("/control/select", true, {"node": "n1", "job": "7", "kind": "evaluation", "id": "e1", "name": "proj/task@abc", "role": ""}, 100.5)
	equal(next, {"path": "/control/arm", "body": {"control": "eval_summary"}}, "then the arm goes out")
	equal([desk_.controls.selected_kind, desk_.controls.selected_id], ["evaluation", "e1"])
	equal(desk_.answer("/control/arm", true, {"control": "eval_summary", "target": "e1", "confirm": "lab: I summary e1", "runs": "gradient --json evaluation summary e1", "seconds": 10.0}, 101.0),
		{"path": "/control/fire", "body": {"control": "eval_summary"}}, "a read fires on the one press")
	equal(desk_.pending, null)
	desk_.answer("/control/fire", true, {"control": "eval_summary", "target": "e1", "started": true}, 102.5)
	desk_.set_highlight("build", "e1/b1", "pkg-a")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["build"])
	equal(desk_.press("i", 103.0), {"path": "/control/select", "body": {"kind": "build", "id": "e1/b1", "name": "pkg-a"}}, "a build is selected by its console id")
	equal(desk_.answer("/control/select", true, {"node": "n1", "job": "7", "kind": "build", "id": "e1/b1", "name": "pkg-a", "role": ""}, 103.5), {"path": "/control/arm", "body": {"control": "build_log"}})
	desk_.answer("/control/arm", true, {"control": "build_log", "target": "b1", "confirm": "lab: I log b1", "runs": "gradient --json builds log b1", "seconds": 10.0}, 103.6)
	desk_.answer("/control/fire", true, {"control": "build_log", "target": "b1", "started": true}, 103.7)
	desk_.set_highlight("worker", "w7", "plain", PackedStringArray(), "")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["worker"], "a plain worker gets the worker group alone")
	equal(desk_.press("v", 104.0), {"path": "/control/select", "body": {"kind": "worker", "id": "w7", "name": "plain"}})
	desk_.answer("/control/select", true, {"node": "n1", "job": "7", "kind": "worker", "id": "w7", "name": "plain", "role": ""}, 104.5)
	desk_.set_highlight("worker", "w9", "builder-a-0", PackedStringArray(), "dispatcher")
	equal(desk_.groups().map(func(group: Controls.Group) -> String: return group.id), ["scale", "worker"], "a dispatching worker gets its gate group and the worker group")


func test_the_fired_controls_outcome_shows_under_it_and_reaches_the_feed() -> void:
	var desk_ := desk()
	desk_.controls.log_seq = 5
	equal(desk_.press("i", 100.0), {"path": "/control/arm", "body": {"control": "inspect"}}, "n1 is the server's node already")
	equal(desk_.answer("/control/arm", true, {"control": "inspect", "target": "n1", "confirm": "lab: I inspects n1", "runs": "kubectl get pod w-n1", "seconds": 10.0}, 100.5), {"path": "/control/fire", "body": {"control": "inspect"}})
	desk_.answer("/control/fire", true, {"control": "inspect", "target": "n1", "started": true}, 101.5)
	equal(desk_.outcome_text("inspect", 103.5), "running… 2 s")
	equal(desk_.outcome_text("drain", 103.5), "", "only the fired control carries it")
	check(desk_.wants_poll(102.6) and not desk_.wants_poll(102.9) and desk_.wants_poll(103.7), "the state is polled every second while the outcome is awaited")
	equal(desk_.take_news(), [{"text": "inspect n1 sent", "tone": "text"}])
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["log_seq"] = 5
	snapshot["results"] = [{"seq": 4, "at": "11:00PM", "text": "RESULT inspect n1: ✗ n1: an old one"}]
	desk_.update(Controls.parse(snapshot))
	equal(desk_.outcome_text("inspect", 104.0), "running… 2 s", "a RESULT from before the fire is not this one")
	snapshot["log_seq"] = 8
	snapshot["results"] = [{"seq": 6, "at": "11:02PM", "text": "ARM inspect n1: lab: I inspects n1"}, {"seq": 7, "at": "11:02PM", "text": "FIRE inspect n1: kubectl get pod w-n1"},
		{"seq": 8, "at": "11:02PM", "text": "RESULT inspect n1: ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon"}]
	snapshot["inspections"] = {"n1": {"node": "n1", "at": "11:02PM", "ok": true, "summary": "✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon",
		"lines": ["pod w-n1: Running · ready · 0 restarts · 3h 2m", "has nix-daemon"]}}
	desk_.update(Controls.parse(snapshot))
	equal(desk_.outcome_text("inspect", 110.0), "✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon")
	check(not desk_.outcome_error("inspect") and not desk_.wants_poll(111.0), "landed: no error, no more hurry")
	equal(desk_.take_news(), [{"text": "inspect n1: ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon", "tone": "good"}])
	equal(desk_.take_news(), [], "news is taken once")
	equal(desk_.facts(), PackedStringArray(["inspected 11:02PM:", "pod w-n1: Running · ready · 0 restarts · 3h 2m", "has nix-daemon"]), "the inspect lines join the host's facts")
	desk_.set_highlight("moon", "n2", "n2")
	equal(desk_.facts(), PackedStringArray(), "another host has none")


func test_a_fires_whole_answer_is_asked_for_once_when_it_is_done() -> void:
	var desk_ := desk()
	desk_.controls.log_seq = 5
	equal(desk_.result_due(), {}, "nothing fired")
	desk_.press("i", 100.0)
	desk_.answer("/control/arm", true, {"control": "inspect", "target": "n1", "confirm": "lab: I inspects n1", "runs": "kubectl get pod w-n1", "seconds": 10.0}, 100.5)
	desk_.answer("/control/fire", true, {"control": "inspect", "target": "n1", "started": true}, 101.5)
	equal(desk_.result_due(), {}, "not done yet")
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["log_seq"] = 8
	snapshot["results"] = [{"seq": 7, "at": "11:02PM", "text": "FIRE inspect n1: kubectl get pod w-n1"}, {"seq": 8, "at": "11:02PM", "text": "RESULT inspect n1: ✓ n1: Running"}]
	desk_.update(Controls.parse(snapshot))
	equal(desk_.result_due(), {"control": "inspect", "target": "n1"}, "done: the whole answer is due")
	equal(desk_.result_due(), {}, "once")
	desk_.press("I", 110.0)
	desk_.answer("/control/arm", false, {"error": "ARMED off", "target": "n1"}, 110.5)
	equal(desk_.result_due(), {}, "a refusal has no answer on the server")


func test_a_refusal_and_a_held_back_control_show_their_reason_under_the_control() -> void:
	var desk_ := desk()
	equal(desk_.press("k", 100.0), {}, "cancel needs a job")
	equal(desk_.outcome_text("cancel", 100.0), "select a job", "the server's own hint, right under the control")
	check(desk_.outcome_error("cancel"))
	desk_.press("D", 101.0)
	desk_.answer("/control/arm", false, {"error": "lab: drain n1 refused: the node is down"}, 101.5)
	equal(desk_.outcome_text("drain", 102.0), "lab: drain n1 refused: the node is down")
	check(desk_.outcome_error("drain") and desk_.notice_error)
	equal(desk_.take_news(), [{"text": "drain refused: lab: drain n1 refused: the node is down", "tone": "bad"}])
	check(not desk_.wants_poll(102.0), "nothing to wait for")
	desk_.press("D", 103.0)
	desk_.answer("/control/arm", true, ARM, 103.5)
	desk_.press("D", 104.0)
	desk_.answer("/control/fire", true, {"control": "scale_up", "target": "pool-a", "started": true, "done": true, "action": "hold target 3 -> 4 for 30 min"}, 104.5)
	equal(desk_.outcome_text("scale_up", 105.0), "hold target 3 -> 4 for 30 min", "a fire the server finished at once carries its action")
	equal(desk_.take_news(), [{"text": "scale_up pool-a sent", "tone": "text"}, {"text": "scale_up pool-a: hold target 3 -> 4 for 30 min", "tone": "good"}])


func test_a_control_that_changes_nothing_runs_on_the_first_press_and_one_that_does_keeps_its_confirm() -> void:
	var desk_ := desk()
	var inspect := desk_.controls.action_of("inspect")
	var drain := desk_.controls.action_of("drain")
	check(ControlDesk.direct(inspect) and not ControlDesk.direct(drain) and not ControlDesk.direct(null), "only a control that changes nothing is direct")
	inspect.two_press = true
	check(ControlDesk.direct(inspect), "whatever the server's own press rule")
	equal(desk_.usable_hint(inspect), "", "no second press to announce")
	inspect.reason = true
	check(not ControlDesk.direct(inspect), "a control that takes a text line keeps its box for it")
	inspect.reason = false
	equal(desk_.press("I", 100.0), {"path": "/control/arm", "body": {"control": "inspect"}})
	equal(desk_.answer("/control/arm", true, {"control": "inspect", "target": "n1", "confirm": "lab: I inspects n1", "runs": "kubectl get pod w-n1", "seconds": 10.0}, 100.2), {"path": "/control/fire", "body": {"control": "inspect"}})
	equal([desk_.pending, desk_.open_pending(100.3), desk_.awaiting], [null, null, "/control/fire"])
	equal(desk_.press("I", 100.3), {}, "a second press while the fire is out sends nothing")
	desk_.answer("/control/fire", true, {"control": "inspect", "target": "n1", "started": true}, 100.5)
	equal([desk_.awaiting, desk_.outcome_text("inspect", 101.5)], ["", "running… 1 s"])
	equal(desk_.press("D", 102.0), {"path": "/control/arm", "body": {"control": "drain"}})
	equal(desk_.answer("/control/arm", true, ARM, 102.2), {}, "a control that changes something waits for the second press")
	equal([desk_.pending.id, desk_.awaiting], ["drain", ""])
	equal(desk_.press("D", 103.0), {"path": "/control/fire", "body": {"control": "drain"}})

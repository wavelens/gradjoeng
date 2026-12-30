# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func snapshot() -> Dictionary:
	return {
		"armed": true, "armed_for": 170.0, "armed_until": 1000.0, "cluster": "lab (dev)",
		"hold": false, "hold_mismatch": false, "busy": null, "action": "lab: n1 selected", "result": "",
		"selected": {"node": "n1", "job": "7", "kind": "", "id": "", "name": "", "role": ""},
		"nodes": [{"name": "n1", "state": "idle", "reason": "none", "partition": "p"}, {"name": "n2", "state": "allocated", "reason": "none", "partition": "p"}],
		"jobs": [{"id": "7", "partition": "p", "state": "RUNNING", "elapsed": "1:00", "node": "n2", "name": "job7", "user": "u"},
			{"id": "8", "partition": "p", "state": "PENDING", "elapsed": "0:00", "node": "", "name": "job8", "user": "u"}],
		"groups": [{"id": "fleet", "title": "FLEET", "kind": "moon", "lines": ["2 nodes: 1 allocated, 1 idle", "1 running · 1 pending", 7],
			"controls": [
				{"id": "drain", "key": "D", "label": "drain node", "needs": "node", "two_press": false, "mutates": true, "reason": true, "elevated": false, "enabled": true, "hint": "", "armed_left": 0.0},
				{"id": "resume", "key": "U", "label": "resume node", "needs": "node", "two_press": false, "mutates": true, "enabled": true, "hint": ""},
				{"id": "inspect", "key": "i", "label": "inspect pod", "needs": "node", "two_press": false, "mutates": false, "enabled": true, "hint": ""},
				{"id": "delete", "key": "X", "label": "delete pod", "needs": "node", "two_press": true, "mutates": true, "enabled": true, "hint": "", "armed_left": 4.5},
				{"id": "cancel", "key": "K", "label": "cancel job", "needs": "job", "two_press": true, "mutates": true, "enabled": false, "hint": "select a job"},
				{"id": "hold", "key": "H", "label": "cluster hold", "needs": "", "two_press": true, "mutates": true, "enabled": true, "hint": ""},
				{"key": "Z", "label": "no id"}]},
			{"id": "scale", "title": "SCALING", "kind": "worker", "role": "dispatcher", "lines": ["pool-a: target 3 · replicas 3"],
				"controls": [
					{"id": "scale_up", "key": "U", "label": "target +1 (hold)", "needs": "partition", "two_press": false, "mutates": true, "reason": true, "prompt": "hold minutes (default 30)", "enabled": true, "hint": ""},
					{"id": "set_min", "key": "N", "label": "set min", "needs": "partition", "two_press": false, "mutates": true, "reason": true, "prompt": "min nodes", "enabled": true, "hint": ""}]},
			{"id": "exec", "title": "EXEC HOST", "kind": "worker", "role": "exec_host", "lines": [],
				"controls": [{"id": "stop_host", "key": "T", "label": "stop host", "needs": "exec_host", "two_press": false, "mutates": true, "reason": false, "enabled": true, "hint": ""}]}],
		"results": [{"seq": 1, "at": "11:00PM", "text": "ARMED on for 180 s"}, {"seq": 2, "at": "11:01PM", "text": "ARM delete n1: lab: X again (10s) deletes pod w-n1"}],
		"polled_at": 999.0, "poll_error": "", "log_seq": 2, "alerts": 0}


## The control server's letters as this console expects them, group by group. None is a key of the
## console's own (Controls.GLOBAL_KEYS), none repeats within a group, and the groups shown together
## on one body share none: SERVER and HEAL on the sun, WORKER with SCALING or EXEC HOST on a worker.
const SERVER_KEYS := {
	"fleet": "DUIXKH", "scale": "UDNXPRZ", "exec": "STHZ", "evaluation": "IRK", "build": "RKS", "worker": "IV",
	"exec_job": "IVKS", "server": "IVSTPRZX", "heal": "HUDON", "autovon": "IHVONJEXTD"}
const TOGETHER := [["server", "heal"], ["worker", "scale"], ["worker", "exec"]]


func test_the_consoles_own_keys_are_never_a_groups_and_the_servers_letters_clash_with_none() -> void:
	equal(Controls.GLOBAL_KEYS.keys(), ["A", "B", "C", "F", "G", "L", "M", "Q", "Y"], "the console's own keys: ARMED, the band, the panel, flat, the feeds, the list, the moons, quit, copy")
	for group in SERVER_KEYS:
		var letters: String = SERVER_KEYS[group]
		for index in letters.length():
			var letter := letters[index]
			check(not Controls.GLOBAL_KEYS.has(letter), "%s spells %s, a key of the console's own" % [group, letter])
			check(letters.count(letter) == 1, "%s spells %s twice" % [group, letter])
	for pair in TOGETHER:
		for index in SERVER_KEYS[pair[0]].length():
			var letter: String = SERVER_KEYS[pair[0]][index]
			check(not SERVER_KEYS[pair[1]].contains(letter), "%s and %s share %s on one body" % [pair[0], pair[1], letter])
	var controls := Controls.parse({"groups": [{"id": "autovon", "title": "AUTOVON", "kind": "queue", "controls": [
		{"id": "mq_bump", "key": "F", "label": "FLASH OVERRIDE", "needs": "queue_pr", "mutates": true, "enabled": true},
		{"id": "mq_status", "key": "I", "label": "queue status", "needs": "queue", "enabled": true}]}]})
	var actions := controls.groups[0].actions
	equal([actions[0].key, actions[1].key], ["", "I"], "a group key of the console's own yields: the control keeps its button and loses its key")
	equal([actions[0].caption(), actions[1].caption()], ["FLASH OVERRIDE", "I  queue status"])
	equal(controls.by_key("F", "queue"), null, "so the key reaches the console's own binding")


func test_parse_reads_the_server_state() -> void:
	var controls := Controls.parse(snapshot())
	check(controls.known(), "a parsed snapshot is an answer")
	equal([controls.armed, controls.armed_for, controls.cluster], [true, 170.0, "lab (dev)"])
	equal([controls.selected_node, controls.selected_job], ["n1", "7"])
	equal(controls.busy, "", "a null busy reads as none")
	equal(controls.nodes.size(), 2)
	equal(controls.nodes[1]["state"], "allocated")
	equal(controls.jobs[0]["state"], "running", "job states are lower case")
	equal(controls.groups.size(), 3)
	equal(controls.groups[0].title, "FLEET")
	equal([controls.groups[0].role, controls.groups[1].kind, controls.groups[1].role, controls.groups[2].role], ["", "worker", "dispatcher", "exec_host"], "a worker group may be for one role")
	equal([controls.action_of("scale_up").prompt, controls.action_of("set_min").prompt, controls.action_of("drain").prompt], ["hold minutes (default 30)", "min nodes", ""], "a control's prompt for its text line")
	equal([controls.groups[1].title, controls.groups[0].title], ["SCALING", "FLEET"])
	equal([controls.by_key("U", "moon").id, controls.by_key("U", "worker").id, controls.by_key("T", "moon")], ["resume", "scale_up", null], "a key is scoped to its kind")
	equal(controls.groups[0].lines, PackedStringArray(["2 nodes: 1 allocated, 1 idle", "1 running · 1 pending"]), "only text lines")
	equal(controls.actions().size(), 9, "a control without an id is dropped")
	var delete := controls.action_of("delete")
	equal([delete.key, delete.label, delete.needs, delete.two_press, delete.mutates, delete.enabled, delete.armed_left], ["X", "delete pod", "node", true, true, true, 4.5])
	var drain := controls.action_of("drain")
	check(drain.reason and not drain.elevated, "the drain carries a reason")
	equal(drain.caption(), "D  drain node")
	equal(controls.action_of("cancel").hint, "select a job")
	equal(controls.action_of("inspect").key, "I", "keys are upper case")
	equal(controls.action_of("nope"), null)
	equal(controls.results.size(), 2)
	equal(controls.results[1]["text"], "ARM delete n1: lab: X again (10s) deletes pod w-n1")
	check(controls.known())


func test_parse_tolerates_nothing_and_junk() -> void:
	var nothing := Controls.parse(null)
	check(not nothing.known())
	equal([nothing.armed, nothing.groups.size(), nothing.results.size()], [false, 0, 0])
	equal(nothing.header(0.0), {"armed_for": 0.0, "hold": false, "alerts": 0})
	var junk := Controls.parse({"armed": "yes", "armed_for": "x", "groups": "x", "nodes": [1, "a", {"name": 5}], "selected": "n1", "results": {"a": 1}})
	check(junk.known(), "junk from a server is still an answer")
	equal(junk.armed_for, 0.0)
	equal(junk.nodes.size(), 1)
	equal(junk.nodes[0]["name"], "5")
	equal([junk.selected_node, junk.groups.size(), junk.results.size()], ["", 0, 0])
	var old := Controls.parse({"selection": {"node": "n9"}})
	equal(old.selected_node, "n9", "the older field name still reads")


func test_groups_carry_a_kind_and_keys_are_looked_up_per_kind() -> void:
	var controls := Controls.parse({"selected": {"kind": "Evaluation", "id": "e1", "name": "gobgp.nix"}, "groups": [
		{"id": "fleet", "title": "FLEET", "controls": [{"id": "inspect", "key": "I", "label": "inspect pod", "needs": "node"}]},
		{"id": "evaluation", "title": "EVALUATION", "kind": "evaluation", "controls": [
			{"id": "eval_summary", "key": "I", "label": "inspect (failure summary)", "needs": "evaluation"},
			{"id": "eval_abort", "key": "X", "label": "abort evaluation", "needs": "evaluation", "mutates": true}]}]})
	equal([controls.groups[0].kind, controls.groups[1].kind], ["moon", "evaluation"], "a group without a kind is the fleet's")
	equal([controls.selected_kind, controls.selected_id, controls.selected_name], ["evaluation", "e1", "gobgp.nix"])
	equal(controls.selection_text(), "evaluation gobgp.nix")
	equal(controls.groups_of("evaluation").size(), 1)
	equal(controls.groups_of("build").size(), 0)
	equal([controls.kind_of("eval_abort"), controls.kind_of("inspect"), controls.kind_of("nope")], ["evaluation", "moon", ""])
	equal(controls.by_key("i", "evaluation").id, "eval_summary", "a key is looked up among one kind")
	equal(controls.by_key("I", "moon").id, "inspect")
	equal(controls.by_key("I").id, "inspect", "every kind: the first")
	equal(controls.by_key("X", "moon"), null)


func test_header_counts_the_armed_window_down() -> void:
	var controls := Controls.parse(snapshot())
	controls.received = 100.0
	equal(controls.armed_left(100.0), 170.0)
	equal(controls.armed_left(150.0), 120.0)
	equal(controls.armed_left(400.0), 0.0, "never below zero")
	equal(controls.header(150.0), {"armed_for": 120.0, "hold": false, "alerts": 0})
	equal(Header.join(Header.ops_segments(controls.header(150.0))), "ARMED 120s", "what the header box shows")
	controls.armed = false
	equal(controls.armed_left(100.0), 0.0, "off: no countdown whatever the server's number")
	controls.hold = true
	equal(Header.join(Header.ops_segments(controls.header(100.0))), "HOLD")


func test_keys_are_the_dashboards_own() -> void:
	var controls := Controls.parse(snapshot())
	var expected := {"D": "drain", "U": "resume", "I": "inspect", "X": "delete", "K": "cancel", "H": "hold"}
	for key in expected:
		equal(controls.by_key(key).id, expected[key], "key %s" % key)
		equal(controls.by_key(key.to_lower()).id, expected[key], "lower case too")
	equal(controls.by_key("Z"), null, "no action behind an unknown key")
	equal(controls.by_key(""), null)
	equal(Controls.key_name(KEY_D), "D")
	equal(Controls.key_name(KEY_X), "X")
	check(Controls.key_name(KEY_ESCAPE) != "" and controls.by_key(Controls.key_name(KEY_ESCAPE)) == null, "escape is no action")
	check(Controls.KEY_ARMED not in expected and Controls.KEY_PANEL not in expected, "the toggle and the panel keys are free")


func test_jobs_on_a_node_and_the_selection_line() -> void:
	var controls := Controls.parse(snapshot())
	equal(controls.jobs_on("n2").map(func(job: Dictionary) -> String: return job["id"]), ["7"])
	equal(controls.jobs_on("n1"), [])
	equal(controls.selection_text(), "node n1", "the one selection (an old server naming both: the node)")
	controls.selected_node = ""
	equal(controls.selection_text(), "job 7")
	controls.selected_job = ""
	equal(controls.selection_text(), "nothing selected")


func test_a_pending_arm_counts_its_window_down() -> void:
	var pending := Controls.pending_from({"control": "delete", "target": "n1", "confirm": "lab: X again (10s) deletes pod w-n1", "runs": "kubectl delete pod w-n1", "seconds": 9.6}, 100.0, "x")
	equal([pending.id, pending.key, pending.target], ["delete", "X", "n1"])
	equal(pending.confirm, "lab: X again (10s) deletes pod w-n1")
	equal(pending.runs, "kubectl delete pod w-n1")
	near(pending.left(105.0), 4.6)
	check(pending.open(109.5) and not pending.open(109.7), "the window closes when the seconds are up")
	equal(pending.left(200.0), 0.0)
	var bare := Controls.pending_from({"control": "resume"}, 50.0)
	equal(bare.seconds, Controls.ARM_SECONDS, "the client's own window when the server names none")
	equal(bare.key, "")
	check(bare.open(59.0) and not bare.open(60.0))


func test_results_keep_the_newest() -> void:
	var rows := []
	for index in 20:
		rows.append({"seq": index + 1, "at": "t", "text": "line %d" % (index + 1)})
	var controls := Controls.parse({"results": rows})
	equal(controls.results.size(), Controls.RESULTS)
	equal(controls.results[0]["text"], "line %d" % (20 - Controls.RESULTS + 1))
	equal(controls.results.back()["text"], "line 20")


func test_control_poll_addresses() -> void:
	equal(ControlPoll.base_of("http://127.0.0.1:8082"), "http://127.0.0.1:8082")
	equal(ControlPoll.base_of("http://127.0.0.1:8082/"), "http://127.0.0.1:8082")
	equal(ControlPoll.base_of("http://127.0.0.1:8082/control/"), "http://127.0.0.1:8082")
	var poll := ControlPoll.new("http://h:1/control", 5.0)
	equal(poll.url_of(ControlPoll.STATE_PATH), "http://h:1/control/state")
	equal(poll.url_of("/control/arm"), "http://h:1/control/arm")
	equal(poll.failing_for(), 0.0)
	poll.free()
	equal(ControlPoll.answer_of(HTTPRequest.RESULT_SUCCESS, 200, '{"armed": true}'), {"armed": true})
	equal(ControlPoll.answer_of(HTTPRequest.RESULT_SUCCESS, 409, '{"error": "ARMED is off"}'), {"error": "ARMED is off"}, "the server's refusal as given")
	equal(ControlPoll.answer_of(HTTPRequest.RESULT_CANT_CONNECT, 0, ""), {"error": "no answer (result %d, HTTP 0)" % HTTPRequest.RESULT_CANT_CONNECT})
	equal(ControlPoll.answer_of(HTTPRequest.RESULT_SUCCESS, 500, "not json")["error"], "no answer (result 0, HTTP 500)")


func test_a_control_server_that_never_answered_is_one_quiet_line_and_one_that_went_away_is_an_error() -> void:
	var desk := ControlDesk.new()
	desk.update(Controls.new())
	check(desk.quiet())
	equal(desk.badges(0.0), [{"text": "view only", "tone": "dim"}])
	for failing in [0.0, 5.0, 122.0, 4000.0]:
		equal(desk.status_text(failing), ControlDesk.VIEW_ONLY, "no count of seconds, however long")
	equal(desk.status_text(0.0, false), ControlDesk.VIEW_ONLY, "the same line without any server configured")
	for word in ["127.", "refused", "Error", "unreachable", ":9", "http"]:
		check(not ControlDesk.VIEW_ONLY.contains(word))
	var answered := Controls.parse({"cluster": "demo", "groups": []})
	check(answered.known())
	desk.update(answered)
	check(not desk.quiet())
	equal(desk.status_text(0.0), "")
	desk.update(Controls.new())  # it answered once and is gone now
	equal(desk.badges(0.0), [{"text": "control: unreachable", "tone": "error"}])
	equal(desk.status_text(12.0), "control server unreachable for 12 s")

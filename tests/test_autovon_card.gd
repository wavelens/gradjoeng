# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func autovon(more: Dictionary = {}) -> Dictionary:
	var data := {"enabled": true, "repo": "org-a/repo-a", "branch": "main", "repos": ["org-a/repo-a"], "paused": false, "busy": "",
		"target": {"number": 42, "title": "fix the thing", "state": "LOCKED", "position": 1},
		"plan": {"ready": true, "resolving": false, "error": "", "verb": "rebase", "admin": false, "changes": [], "merge": "gh pr merge 42 --repo org-a/repo-a --rebase",
			"mss": "CLEAN", "review": "APPROVED", "base": "main", "head": "fix/thing"},
		"last": "12-21 14:36:04 #40 first in line (jump)", "log": ["12-21 14:36:01 FLASH OVERRIDE #40: 2 queued", "12-21 14:36:04 #40 first in line (jump)"]}
	data.merge(more, true)
	return data


static func group() -> Dictionary:
	return {"id": "autovon", "title": "AUTOVON", "kind": "queue", "lines": ["org-a/repo-a · main", "picked #42 fix the thing · rebase"], "controls": [
		{"id": "mq_status", "key": "I", "label": "queue status (depth · target · last bump)", "needs": "queue", "two_press": false, "mutates": false, "enabled": true, "hint": ""},
		{"id": "mq_bump", "key": "J", "label": "FLASH OVERRIDE #42 fix the thing: first in line", "needs": "queue_pr", "two_press": false, "mutates": true, "enabled": false, "hint": "ARMED off"},
		{"id": "mq_merge", "key": "D", "label": "DIRECT MERGE #42 fix the thing (bypass the queue)", "needs": "queue_pr", "two_press": false, "mutates": true, "elevated": true, "enabled": false, "hint": "ARMED off"}]}


static func snapshot() -> Dictionary:
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot_: Dictionary = script.snapshot()
	snapshot_["groups"] = snapshot_["groups"] + [group()]
	snapshot_["autovon"] = autovon()
	snapshot_["selected"] = {"node": "", "job": "", "kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "role": "", "pr": 42}
	return snapshot_


func test_parse_reads_the_autovon_object_and_the_picked_pr() -> void:
	var controls := Controls.parse(snapshot())
	equal([controls.selected_kind, controls.selected_id, controls.selected_pr], ["queue", "org-a/repo-a", 42])
	var a := controls.autovon
	equal([a["enabled"], a["repo"], a["branch"], a["paused"], a["busy"], a["last"]], [true, "org-a/repo-a", "main", false, "", "12-21 14:36:04 #40 first in line (jump)"])
	equal(a["target"], {"number": 42, "title": "fix the thing", "state": "LOCKED", "position": 1})
	equal([a["plan"]["ready"], a["plan"]["verb"], a["plan"]["admin"], a["plan"]["merge"], a["plan"]["changes"]], [true, "rebase", false, "gh pr merge 42 --repo org-a/repo-a --rebase", PackedStringArray()])
	equal(a["log"].size(), 2)
	equal(controls.action_of("mq_merge").elevated, true)
	equal(controls.action_of("mq_merge").label, "DIRECT MERGE #42 fix the thing (bypass the queue)")
	equal(AutovonFacts.parse(null), {})
	equal(AutovonFacts.parse({"enabled": false}), {"enabled": false})
	equal(AutovonFacts.parse({"enabled": true})["target"], {}, "no pick")
	equal(AutovonFacts.target_words(AutovonFacts.parse(autovon())), "#42 fix the thing")


func test_the_card_shows_the_state_the_pick_the_merge_plan_and_the_last_bump() -> void:
	var card := AutovonFacts.card(AutovonFacts.parse(autovon()))
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"], card["caption"]["color"]], ["AUTOVON", "org-a/repo-a · main", "LIVE", Palette.TONES["good"]])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["target", "merge", "last"])
	equal([card["rows"][0]["kind"], card["rows"][0]["items"], card["rows"][0]["tone"]], ["badges", ["#42", "fix the thing"], QueueFacts.color_of("LOCKED")])
	equal([card["rows"][1]["color"], card["rows"][1]["text"]], [Palette.TONES["good"], "rebase · bypasses the queue"])
	equal(card["rows"][1]["tip"], PackedStringArray(["gh pr merge 42 --repo org-a/repo-a --rebase"]))
	equal([card["rows"][2]["color"], card["rows"][2]["text"]], [Palette.TONES["good"], "12-21 14:36:04 #40 first in line (jump)"])
	equal(card["tooltip"], "12-21 14:36:01 FLASH OVERRIDE #40: 2 queued\n12-21 14:36:04 #40 first in line (jump)")
	# a bypass of the rules reads red with the changes in the hover box
	var admin := AutovonFacts.card(AutovonFacts.parse(autovon({"plan": {"ready": true, "resolving": false, "error": "", "verb": "force rebase --admin", "admin": true,
		"changes": ["ruleset 7 (main rules) bypass_actors [] → [RepositoryRole 5 (admin) always]"], "merge": "gh pr merge 42 --repo org-a/repo-a --rebase --admin", "mss": "BLOCKED", "review": "", "base": "main", "head": "x"}})))
	equal([admin["rows"][1]["color"], admin["rows"][1]["text"]], [Palette.TONES["bad"], "force rebase --admin · bypasses the queue and the rules · 1 changes"])
	equal(admin["rows"][1]["tip"], PackedStringArray(["gh pr merge 42 --repo org-a/repo-a --rebase --admin", "sets ruleset 7 (main rules) bypass_actors [] → [RepositoryRole 5 (admin) always]", "reverts every change after"]))
	# reading, refused, paused, running, no pick, off
	var reading := AutovonFacts.card(AutovonFacts.parse(autovon({"plan": {"ready": false, "resolving": true}})))
	equal([reading["rows"][1]["color"], reading["rows"][1]["text"]], [Header.TONES["warn"], "reading the PR…"])
	var refused := AutovonFacts.card(AutovonFacts.parse(autovon({"plan": {"ready": false, "error": "org-a/repo-a#42 is a draft: mark it ready for review first; nothing merged"}})))
	equal([refused["rows"][1]["color"], refused["rows"][1]["text"]], [AutovonFacts.DIM, "not possible: org-a/repo-a#42 is a draft: mark it ready for review first; "])
	var paused := AutovonFacts.card(AutovonFacts.parse(autovon({"paused": true, "busy": "mq_bump #42"})))
	equal([paused["caption"]["badge"], paused["caption"]["color"]], ["PAUSED", Header.TONES["warn"]])
	equal(paused["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["target", "merge", "runs", "last"])
	var running := AutovonFacts.card(AutovonFacts.parse(autovon({"busy": "mq_merge #42", "target": {}})))
	equal([running["caption"]["badge"], running["caption"]["color"], running["rows"][0]["text"]], ["RUNNING", DetectionOverlay.ACCENT, "none picked: click an entry on the lane"])
	var off := AutovonFacts.card({"enabled": false})
	equal([off["caption"]["badge"], off["caption"]["text"], off["rows"].size()], ["OFF", "no controls served", 0])
	equal(AutovonFacts.card({}), {})
	# the queue card's autovon dot names the pick
	var queue_script: GDScript = load("res://tests/test_queue_card.gd")
	var fleet := Fleet.parse(queue_script.feed())
	var queue_card := QueueFacts.card(QueueFacts.of(fleet, "org-a/repo-a", queue_script.world()), true, AutovonFacts.parse(autovon()), 42)
	var dot: Dictionary = queue_card["rows"].back()
	equal([dot["label"], dot["color"], dot["text"]], ["autovon", Palette.TONES["good"], "live · picked #42 fix the thing"])
	equal(dot["tip"].size(), 2, "the bump log's tail")
	equal(queue_card["caption"]["badge"], "SELECTED")
	equal(queue_card["rows"][0]["items"].map(func(tile: Dictionary) -> bool: return tile["outline"]), [true, false, false], "the picked entry's tile (#42, the head) is outlined")


func test_a_lane_click_picks_the_entry_and_the_server_takes_it_with_the_queue() -> void:
	var desk := ControlDesk.new()
	var snapshot_ := snapshot()
	snapshot_["selected"] = {"node": "", "job": "", "kind": "", "id": "", "name": "", "role": "", "pr": 0}
	var controls := Controls.parse(snapshot_)
	controls.received = 100.0
	desk.update(controls)
	desk.set_highlight("queue", "org-a/repo-a", "proj-a")
	equal(desk.groups().map(func(group_: Controls.Group) -> String: return group_.id), ["autovon"])
	equal(desk.pick_number("org-a/repo-a"), 0)
	# a read on the queue alone selects the queue without a pick
	equal(desk.press("i", 100.0), {"path": "/control/select", "body": {"kind": "queue", "id": "org-a/repo-a", "name": "proj-a"}})
	var next := desk.answer("/control/select", true, {"node": "", "job": "", "kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "role": "", "pr": 0}, 100.5)
	equal(next, {"path": "/control/arm", "body": {"control": "mq_status"}})
	equal(desk.answer("/control/arm", true, {"control": "mq_status", "target": "org-a/repo-a", "confirm": "I status", "runs": "read", "seconds": 10.0}, 100.6), {"path": "/control/fire", "body": {"control": "mq_status"}}, "a read runs on the one press")
	desk.answer("/control/fire", true, {"control": "mq_status", "target": "org-a/repo-a", "started": true}, 100.7)
	# the click: the pick goes to the server with the queue
	var request := desk.pick_entry("org-a/repo-a", "proj-a", {"number": 43, "title": "add a thing", "state": "AWAITING_CHECKS", "position": 2})
	equal(request, {"path": "/control/select", "body": {"kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "pr": 43, "title": "add a thing", "state": "AWAITING_CHECKS", "position": 2}})
	equal(desk.pick_number("org-a/repo-a"), 43)
	equal(desk.pick_number("org-b/other"), 0, "a pick is the queue's own")
	equal(desk.answer("/control/select", true, {"node": "", "job": "", "kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "role": "", "pr": 43}, 101.0), {})
	equal(desk.controls.selected_pr, 43)
	equal(desk.pick_entry("org-a/repo-a", "proj-a", {"number": 43, "title": "add a thing", "state": "AWAITING_CHECKS", "position": 2}), {}, "the server holds it already")
	# an entry control on the picked entry arms at once; a changed pick is selected first
	controls.armed = true
	desk._gate_armed()
	equal(desk.press("d", 102.0), {"path": "/control/arm", "body": {"control": "mq_merge"}})
	desk.answer("/control/arm", true, {"control": "mq_merge", "target": "org-a/repo-a#43", "confirm": "DIRECT MERGE #43 add a thing on org-a/repo-a: rebase onto main, bypassing the merge queue · CLEAN, APPROVED",
		"runs": "gh pr merge 43 --repo org-a/repo-a --rebase", "seconds": 10.0}, 102.5)
	equal([desk.pending.id, desk.pending.runs], ["mq_merge", "gh pr merge 43 --repo org-a/repo-a --rebase"])
	desk.cancel(103.0)
	desk.pick = {"id": "org-a/repo-a", "number": 42, "title": "fix the thing", "state": "LOCKED", "position": 1}
	equal(desk.press("j", 104.0), {"path": "/control/select", "body": {"kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "pr": 42, "title": "fix the thing", "state": "LOCKED", "position": 1}})


func test_the_panel_draws_the_autovon_card_and_a_lane_click_sends_the_pick() -> void:
	var panel := ControlsPanel.new()
	var controls := Controls.parse(snapshot())
	controls.received = 100.0
	panel.desk.update(controls)
	panel.desk.set_highlight("queue", "org-a/repo-a", "proj-a")
	var queue_script: GDScript = load("res://tests/test_queue_card.gd")
	var fleet := Fleet.parse(queue_script.feed())
	panel.show_card("queue", QueueFacts.of(fleet, "org-a/repo-a", queue_script.world()))
	panel.refresh(100.0)
	check(panel.group_cards.has("autovon"), "the AUTOVON group is drawn as a card")
	var group_card: FactCard = panel.group_cards["autovon"]
	check(group_card.visible)
	equal(group_card.card["caption"]["name"], "AUTOVON")
	equal(panel.button_captions(), PackedStringArray(["I  queue status (depth · target · last bump)", "J  FLASH OVERRIDE #42 fix the thing: first in line", "D  DIRECT MERGE #42 fix the thing (bypass the queue)"]))
	check(panel.card.visible and panel.card.card["caption"]["name"] == "proj-a")
	equal(panel.card.card["rows"][0]["items"].map(func(tile: Dictionary) -> bool: return tile["outline"]), [true, false, false], "the server's pick (#42, the head) is outlined")
	var sent: Array = []
	panel.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	panel.card.cell_clicked.emit("0:0")
	equal(sent, [], "the head tile is the server's pick already: nothing to send")
	panel.card.cell_clicked.emit("0:1")
	equal(sent, [["/control/select", {"kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "pr": 43, "title": "add a thing", "state": "AWAITING_CHECKS", "position": 2}]], "the second lane tile is the entry at position 2")
	panel.refresh(100.5)
	equal(panel.card.card["rows"][0]["items"].map(func(tile: Dictionary) -> bool: return tile["outline"]), [false, true, false], "the operator's pick is outlined at once")
	panel.desk.answer("/control/select", true, {"kind": "queue", "id": "org-a/repo-a", "name": "proj-a", "role": "", "pr": 43}, 100.6)
	panel.card.cell_clicked.emit("1:0")
	panel.card.cell_clicked.emit("0:9")
	equal(sent.size(), 1, "a bar or a tile past the lane picks nothing")
	panel.tab.free()
	panel.free()

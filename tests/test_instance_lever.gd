# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The instance-type lever: the server's levers, a pull and its what-if, the armed -> confirm
## sequence, a server that only reads, and the handle's eased travel.

const FRAME := 1.0 / 60.0


func document(apply: String = "not enabled") -> Dictionary:
	var allowed := [{"type": "m1.large", "vcpu": 2, "mem_gb": 8, "usd_h": 0.1}, {"type": "m1.xlarge", "vcpu": 4, "mem_gb": 16, "usd_h": 0.2}, {"type": "r1.xlarge", "vcpu": 4, "mem_gb": 32, "usd_h": 0.25}]
	return {"error": "", "levers": [
		{"id": "pool-a", "label": "pool a", "kind": "slurm_partition", "current": "m1.xlarge", "hosts": 6, "busy": 2, "allowed": allowed, "error": "", "mechanism": "values change, then the nodes are replaced", "apply": apply},
		{"id": "exec-a", "label": "exec hosts a", "kind": "exec_hosts", "current": "", "hosts": 3, "busy": 0, "allowed": [], "error": "current type unknown", "mechanism": "stop, change, start", "apply": apply},
		{"label": "no id"},
	]}


func whatif(to: String) -> Dictionary:
	return {"class": "pool-a", "from": "m1.xlarge", "to": to, "same": false, "hosts": 6, "affected": 6, "busy": 2, "disturbs": true, "usd_h_from": 1.2, "usd_h_to": 0.6, "usd_h_delta": -0.6, "mechanism": "values change, then the nodes are replaced", "apply": "not enabled"}


func lever(apply: String = "not enabled") -> InstanceLever:
	var model := InstanceLever.new()
	model.observe(document(apply))
	return model


func test_the_servers_levers_are_read_with_their_current_type_and_allowed_types() -> void:
	var model := lever()
	equal(model.levers.size(), 2, "a row without an id is left out")
	equal([model.lever()["id"], model.lever()["current"], model.lever()["hosts"], model.lever()["busy"]], ["pool-a", "m1.xlarge", 6, 2])
	equal(model.types(), ["m1.large", "m1.xlarge", "r1.xlarge"])
	equal([model.current_detent(), model.detent, model.stage], [1, 1, "rest"], "the handle rests on the current type")
	equal(InstanceLever.parse(null), [] as Array[Dictionary])
	equal(InstanceLever.parse({"levers": "no"}), [] as Array[Dictionary])
	var bars := InstanceLever.bars(model.lever()["allowed"])
	equal([bars[0]["vcpu"], bars[2]["mem"], bars[2]["price"], bars[1]["price"]], [0.5, 1.0, 1.0, 0.8], "each bar against the lever's largest")
	model.next_lever(1)
	equal([model.lever()["id"], model.lever()["error"], model.types()], ["exec-a", "current type unknown", []])
	model.pull(1)
	equal(model.stage, "rest", "a lever without detents cannot be pulled")
	model.next_lever(1)
	equal(model.lever()["id"], "pool-a", "round the list")


func test_a_pull_arms_the_lever_and_asks_the_what_if_once() -> void:
	var model := lever()
	equal(model.whatif_due(), "", "at rest nothing is asked")
	model.pull(-1)
	equal([model.detent, model.stage, model.pulled_type()], [0, "armed", "m1.large"])
	var path := model.whatif_due()
	equal(path, "/control/lever/whatif?class=pool-a&type=m1.large")
	equal(model.whatif_due(), "", "once per pull")
	equal(model.press(), "")
	equal(model.stage, "armed", "no confirm before the what-if has answered")
	model.observe_whatif("/control/lever/whatif?class=pool-a&type=other", true, whatif("other"))
	check(model.whatif.is_empty(), "an answer for another pull is dropped")
	model.observe_whatif(path, true, whatif("m1.large"))
	var readout := InstanceLever.readout(model.whatif)
	equal([readout["from"], readout["to"], readout["affected"], readout["delta"], readout["cheaper"], readout["disturbs"]], ["m1.xlarge", "m1.large", 6, "-$0.60/h", true, "yes"])
	model.pull(1)
	equal([model.stage, model.whatif], ["rest", {}], "back on the current type the lever is at rest")
	model.pull(1)
	check(model.whatif_due() != "", "and a new pull asks again")
	model.observe_whatif(model._asked, false, {"error": "no answer"})
	equal(InstanceLever.readout(model.whatif)["error"], "no answer")
	model.press()
	equal(model.stage, "armed", "a what-if that failed cannot be confirmed")
	equal([InstanceLever.price_text(1.204), InstanceLever.price_text(-0.433), InstanceLever.price_text(0.001)], ["+$1.20/h", "-$0.43/h", "±$0/h"])
	var unknown := whatif("m1.large")
	unknown["disturbs"] = null
	unknown["usd_h_delta"] = null
	equal([InstanceLever.readout(unknown)["disturbs"], InstanceLever.readout(unknown)["delta"]], ["unknown", "?"], "an unknown is said, never taken for a no")


func test_a_server_that_only_reads_locks_the_lever_and_the_handle_springs_back() -> void:
	var model := lever()
	model.pull(1)
	model.observe_whatif(model.whatif_due(), true, whatif("r1.xlarge"))
	equal(model.press(), "")
	equal([model.stage, model.lamp()], ["confirm", 1])
	equal(model.press(), "", "nothing is sent")
	equal([model.stage, model.lamp()], ["locked", -1])
	for frame in ceili((InstanceLever.LOCK_SECONDS + 0.2) / FRAME):
		model.update(FRAME)
	equal([model.stage, model.detent], ["rest", 1], "the handle is back on the current type")
	check(model.handle > 1.0, "easing there, not snapped: %.2f" % model.handle)
	for frame in 180:
		model.update(FRAME)
	near(model.handle, 1.0, 0.02, "eased there")


func test_the_sequence_runs_armed_confirm_applying_done_where_the_server_applies() -> void:
	var model := lever("enabled")
	model.pull(-1)
	model.observe_whatif(model.whatif_due(), true, whatif("m1.large"))
	equal(model.lamp(), 0, "ARMED")
	model.press()
	equal(model.lamp(), 1, "CONFIRM")
	check(model.back(), "esc steps back")
	equal(model.stage, "armed")
	model.press()
	equal(model.press(), "apply", "the second enter is the one that applies")
	equal([model.stage, model.lamp()], ["applying", 2])
	model.pull(1)
	equal(model.detent, 0, "no pulling while it applies")
	model.observe_apply(true, {"stage": "awaiting"})
	equal([model.stage, model.lamp()], ["awaiting", 2], "awaiting an operator holds the APPLYING lamp")
	model.observe_apply(true, {"stage": "done"})
	equal([model.stage, model.lamp()], ["done", 3])
	model.press()
	equal(model.stage, "rest")
	model.pull(-1)
	model.observe_whatif(model.whatif_due(), true, whatif("m1.large"))
	model.press()
	model.press()
	model.observe_apply(false, {})
	equal(model.stage, "failed")
	check(model.back() and model.stage == "rest", "esc clears a failure")
	check(not model.back(), "and at rest there is nothing to step back from")


func test_the_handle_eases_between_detents_and_the_levers_refresh_keeps_a_pull() -> void:
	var model := lever()
	model.handle = 1.0
	model.pull(1)
	var widest := 0.0
	var before := model.handle
	for frame in 180:
		model.update(FRAME)
		widest = maxf(widest, absf(model.handle - before))
		before = model.handle
	near(model.handle, 2.0, 0.02, "the handle reaches its detent")
	check(widest <= InstanceLever.HANDLE_SPEED * FRAME + 1e-6 and widest < 0.11, "by small steps, never a jump: %.3f of a detent in a frame" % widest)
	model.observe(document())
	equal([model.stage, model.detent], ["armed", 2], "a refresh of the levers keeps the pull under way")
	var gone := document()
	gone["levers"][0]["allowed"].remove_at(2)
	model.observe(gone)
	equal([model.stage, model.detent], ["rest", 1], "unless the pulled type left the lever")
	model.observe({"levers": [], "error": "levers file: missing"})
	equal([model.levers.size(), model.error, model.lever()], [0, "levers file: missing", {}])


func test_the_panel_takes_its_keys_and_places_its_parts() -> void:
	var panel := LeverPanel.new()
	panel.model.observe(document())
	check(panel.key(KEY_UP), "up pulls")
	equal(panel.model.detent, 0)
	check(panel.key(KEY_DOWN) and panel.key(KEY_DOWN))
	equal(panel.model.detent, 2)
	check(panel.key(KEY_RIGHT))
	equal(panel.model.lever()["id"], "exec-a")
	check(panel.key(KEY_LEFT))
	check(not panel.key(KEY_F), "other keys are left alone")
	var layout := LeverPanel.geometry(Vector2(60.0, 50.0), 3)
	near(LeverPanel.handle_y(layout, 0.0), layout["top"], 1e-6)
	near(LeverPanel.handle_y(layout, 2.0), layout["bottom"], 1e-6)
	near(LeverPanel.handle_y(layout, 1.5), float(layout["top"]) + 1.5 * LeverPanel.DETENT, 1e-6, "a travelling handle is between two detents")
	check(Vector2(layout["pivot"]).x < float(layout["slot_x"]), "the rod's pivot is left of the slot")
	panel.model.pull(-1)
	equal(panel.note(), "", "armed without its what-if says nothing yet")
	panel.model.observe_whatif(panel.model.whatif_due(), true, whatif("m1.xlarge"))
	equal(panel.note(), "⏎ to confirm")
	panel.key(KEY_ENTER)
	equal(panel.note(), "⏎ again applies")
	panel.key(KEY_ENTER)
	check(panel.note().begins_with("LOCKED"), "a server that only reads: " + panel.note())
	equal(panel.stage_color(), LeverPanel.BAD)
	panel.free()

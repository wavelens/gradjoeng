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


## A lever with a catalogue of `count` types (the current one in the middle of the price range).
func catalogue(count: int = 40, hosts: int = 6, busy: int = 2) -> Dictionary:
	var allowed := []
	for index in count:
		var family: String = ["m1", "c1", "r1", "m2"][index % 4]
		var step := index / 4 + 1
		allowed.append({"type": "%s.%dxlarge" % [family, step], "vcpu": 4 * step, "mem_gb": [16, 8, 32, 16][index % 4] * step, "usd_h": 0.0 if index == 7 else 0.05 * step * [4, 3, 5, 4][index % 4]})
	return {"error": "", "levers": [{"id": "pool-a", "label": "pool a", "kind": "slurm_partition", "current": "m1.3xlarge", "hosts": hosts, "busy": busy, "allowed": allowed, "error": "", "mechanism": "values change, then the nodes are replaced", "apply": "not enabled"}]}


func test_every_type_is_a_row_with_its_change_against_the_current_one_worked_out() -> void:
	var model := InstanceLever.new()
	model.observe(catalogue())
	var rows := model.rows()
	equal(rows.size(), 40, "every type the class could run on, not a picked few")
	var current := rows.filter(func(row: Dictionary) -> bool: return row["current"])
	equal(current.map(func(row: Dictionary) -> String: return row["type"]), ["m1.3xlarge"])
	equal([current[0]["d_vcpu"], current[0]["d_mem"], current[0]["d_usd"], current[0]["disturbs"]], [0, 0.0, 0.0, "no"], "the current type changes nothing")
	equal(rows[model.cursor]["type"], "m1.3xlarge", "the cursor starts on the current type")
	var bigger: Dictionary = rows.filter(func(row: Dictionary) -> bool: return row["type"] == "r1.5xlarge")[0]
	equal([bigger["d_vcpu"], bigger["d_mem"]], [8, 112.0], "vcpus and memory against the current type")
	near(bigger["d_usd"], 0.05 * 5 * 5 - 0.05 * 3 * 4, 1e-6, "the price per hour for one host")
	near(bigger["d_class"], bigger["d_usd"] * 6.0, 1e-6, "and for the whole class at its host count")
	equal(bigger["disturbs"], "yes", "the class has running work")
	var unpriced := rows.filter(func(row: Dictionary) -> bool: return not row["priced"])
	equal(unpriced.size(), 1)
	equal([unpriced[0]["d_usd"], unpriced[0]["d_class"]], [null, null], "a type without a price says so, it is not free")
	equal(rows[-1]["priced"], false, "and sorts after the priced ones")
	var prices := rows.filter(func(row: Dictionary) -> bool: return row["priced"]).map(func(row: Dictionary) -> float: return row["usd_h"])
	var ordered := prices.duplicate()
	ordered.sort()
	equal(prices, ordered, "by price, the cheapest first")
	equal(InstanceLever.rows_of(model.lever(), "", "vcpu")[0]["vcpu"], 4)
	equal(InstanceLever.rows_of(model.lever(), "", "memory")[0]["mem_gb"], 8.0)
	equal(InstanceLever.rows_of(model.lever(), "", "name")[0]["type"], "c1.1xlarge")
	var quiet := InstanceLever.new()
	quiet.observe(catalogue(8, 3, 0))
	equal(quiet.rows()[0]["disturbs"], "no", "nothing running: nothing disturbed")
	var unknown := InstanceLever.new()
	unknown.observe(catalogue(8, 3, -1))
	equal(unknown.rows().filter(func(row: Dictionary) -> bool: return not row["current"])[0]["disturbs"], "unknown", "an unknown busy count is said")
	equal([InstanceLever.delta_text(8.0), InstanceLever.delta_text(-16.0), InstanceLever.delta_text(0.0), InstanceLever.delta_text(0.5)], ["+8", "-16", "±0", "+0.5"])


func test_typing_filters_the_list_and_a_picked_row_arms_the_same_sequence() -> void:
	var panel := LeverPanel.new()
	panel.model.observe(catalogue())
	check(panel.typed("r".unicode_at(0)) and panel.typed("1".unicode_at(0)) and panel.typed(".".unicode_at(0)), "letters, digits and dots filter")
	equal(panel.model.filter, "r1.")
	equal(panel.model.rows().size(), 10, "the r1 family only")
	check(not panel.typed(" ".unicode_at(0)) and not panel.typed(0), "other keys are not typed into the filter")
	check(panel.key(KEY_BACKSPACE))
	equal(panel.model.filter, "r1")
	check(panel.key(KEY_DOWN) and panel.key(KEY_DOWN))
	equal(panel.model.cursor, 2)
	var under: String = panel.model.rows()[2]["type"]
	check(panel.key(KEY_ENTER), "enter picks the row")
	equal([panel.model.stage, panel.model.pulled_type()], ["armed", under])
	equal(panel.model.whatif_due(), "/control/lever/whatif?class=pool-a&type=%s" % under, "and asks the server what it would mean")
	var row: Dictionary = panel.model.rows()[2]
	var local := InstanceLever.readout(panel.model.shown_whatif())
	equal([local["to"], local["affected"], local["delta"], local["disturbs"]], [under, 6, InstanceLever.price_text(row["d_class"]), row["disturbs"]], "until it answers the readout shows the picked row's own numbers, never another's")
	panel.model.observe_whatif(panel.model._asked, true, whatif(under))
	panel.key(KEY_ENTER)
	equal([panel.model.stage, panel.note()], ["confirm", "⏎ again applies"])
	panel.key(KEY_ENTER)
	check(panel.note().begins_with("LOCKED"), "a server that only reads: " + panel.note())
	equal(panel.stage_color(), LeverPanel.BAD)
	check(panel.escape(), "esc clears the filter first")
	equal(panel.model.filter, "")
	check(panel.escape(), "then steps the sequence back")
	equal(panel.model.stage, "rest")
	check(not panel.escape(), "and then it is the owner's to close the panel")
	check(panel.key(KEY_TAB))
	equal(panel.model.sort, "vcpu", "tab changes the sort")
	equal(panel.model.rows()[panel.model.cursor]["type"], "m1.3xlarge", "and the cursor stays with the current type")
	panel._rows_rect = Rect2(12.0, 80.0, 540.0, LeverPanel.ROW * 12)
	panel.model.cursor = 0
	panel.click(Vector2(100.0, 80.0 + LeverPanel.ROW * 3.5))
	equal([panel.model.cursor, panel.model.stage], [3, "armed"], "a click picks its row")
	panel._sort_rect = Rect2(500.0, 40.0, 50.0, 15.0)
	panel.click(Vector2(510.0, 45.0))
	equal(panel.model.sort, "memory", "a click on the sort chip changes the sort")
	check(panel.key(KEY_RIGHT) and not panel.key(KEY_F1), "left and right change the class; other keys are left alone")
	var columns := LeverPanel.COLUMNS
	var order := ["mark", "type", "vcpu", "mem", "host", "class", "lamp"]
	for index in range(1, order.size()):
		check(columns[order[index]] > columns[order[index - 1]], "%s is right of %s" % [order[index], order[index - 1]])
	check(columns["lamp"] + 12.0 <= LeverPanel.LIST, "every column inside the list")
	panel.free()


func test_a_pull_asks_for_its_plan_and_the_readout_never_shows_a_bare_error() -> void:
	var model := lever()
	equal(model.plan_due(0.0), "", "at rest no plan is asked")
	model.pull(-1)
	var path := model.plan_due(10.0)
	equal(path, "/control/lever/plan?class=pool-a&type=m1.large")
	equal(model.plan_due(11.0), "", "not again within the wait")
	model.observe_plan(path, true, {"status": "running", "computed": ["the nodes are replaced one by one"]})
	equal(InstanceLever.plan_lines(model.plan)[0], {"text": "planning…", "tone": "dim"})
	equal(model.plan_due(10.0 + InstanceLever.PLAN_EVERY), path, "a running plan is asked again")
	model.observe_plan("/control/lever/plan?class=pool-a&type=other", true, {"status": "done"})
	equal(model.plan["status"], "running", "an answer for another pull is dropped")
	model.observe_plan(path, true, {"status": "done", "summary": "1 resource changes with this type", "pending": 30, "computed": ["the nodes are replaced one by one"],
		"changes": [{"address": "module.clusters[\"c1\"].aws_eks_node_group.workers[\"group-a\"]", "action": "replaced"}]})
	var lines := InstanceLever.plan_lines(model.plan)
	equal(lines.map(func(line: Dictionary) -> String: return line["text"]), ["1 resource changes with this type", "⟳ aws_eks_node_group.workers[\"group-a\"]", "30 other changes pending whatever the type"])
	equal(model.plan_due(100.0), "", "a finished plan is not asked again")
	model.pull(1)
	model.pull(1)
	equal(model.plan, {}, "another pull starts another plan")
	var next := model.plan_due(200.0)
	model.observe_plan(next, false, {"error": "no answer (result 13, HTTP 0)"})
	var failed := InstanceLever.plan_lines(model.plan)
	equal([failed[0]["tone"], failed[0]["text"]], ["warn", "no answer (result 13, HTTP 0)"], "a failed read is an unavailable plan in words")
	var unavailable := InstanceLever.plan_lines({"status": "unavailable", "missing": "exec hosts are not managed by Terraform", "computed": ["each host: stop, change its type, start"]})
	equal(unavailable.map(func(line: Dictionary) -> String: return line["text"]), ["exec hosts are not managed by Terraform", "· each host: stop, change its type, start"], "what is missing in plain words, and the computed plan still shows")
	equal([InstanceLever.short_address("aws_iam_role.cache[\"c1\"]"), InstanceLever.short_address("module.a.module.b[\"x\"].aws_instance.host"), InstanceLever.action_glyph("created"), InstanceLever.action_glyph("odd")], ["aws_iam_role.cache[\"c1\"]", "aws_instance.host", "+", "•"])
	var many := []
	for index in 9:
		many.append({"address": "aws_instance.host[%d]" % index, "action": "replaced"})
	check(InstanceLever.plan_lines({"status": "done", "summary": "9 resources change with this type", "changes": many}).any(func(line: Dictionary) -> bool: return line["text"] == "+4 more"), "a long plan lists its first rows and counts the rest")


func test_the_row_and_the_readout_count_the_same_hosts_and_follow_a_count_that_changes() -> void:
	var panel := LeverPanel.new()
	panel.model.observe(catalogue(40, 8, 0))
	panel.model.cursor = 3
	panel.model.choose()
	var picked: String = panel.model.pulled_type()
	var stale := whatif(picked)
	stale["hosts"] = 8
	stale["affected"] = 8
	stale["usd_h_delta"] = 99.0
	stale["mechanism"] = "the nodes are replaced"
	panel.model.observe_whatif(panel.model.whatif_due(), true, stale)
	panel.model.observe(catalogue(40, 7, 0))
	equal(panel.model.pulled_type(), picked, "the pick holds through a refresh")
	var row: Dictionary = panel.model.rows().filter(func(entry: Dictionary) -> bool: return entry["type"] == picked)[0]
	var readout := InstanceLever.readout(panel.model.shown_whatif())
	equal([readout["hosts"], readout["affected"]], [7, 7], "the readout counts the hosts the list shows now, not the count at the pick")
	equal(readout["delta"], InstanceLever.price_text(row["d_class"]), "and its price change is the row's own")
	equal(readout["mechanism"], "the nodes are replaced", "how an apply would go about it is still the server's word")
	panel.model.observe(catalogue(40, 9, 3))
	readout = InstanceLever.readout(panel.model.shown_whatif())
	equal([readout["hosts"], readout["affected"], readout["disturbs"]], [9, 9, "yes"], "and it follows the count while the panel is open")
	panel.free()


func test_the_plan_state_chip_says_ok_with_the_baselines_age_and_what_is_pending() -> void:
	var lever := InstanceLever.new()
	lever.observe({"levers": [], "error": "", "keeper": {"state": "ok", "since": 1000.0, "baseline_at": 1700.0, "drift": 34, "pending": [{"address": "a.b", "action": "replaced"}]}})
	var chip := InstanceLever.keeper_chip(lever.keeper, 2000.0)
	equal(chip["text"], "plan state ok · 5 m · 34 pending")
	equal(chip["tone"], "good")
	check(not lever.keeper.has("pending"), "the chip keeps no resource address")


func test_the_plan_state_chip_warns_when_stale_or_signed_out_and_is_absent_without_a_keeper() -> void:
	equal(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "stale", "since": 1000.0}), 1000.0 + 7300.0), {"text": "plan state stale · 2 h", "tone": "warn"})
	equal(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "creds expired", "since": 1000.0}), 1030.0)["text"], "plan state: sign-in expired · <1 m")
	equal(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "init failed", "since": 0.0}), 3.0 * 86400.0)["text"], "plan state: init failed · 3 d")
	equal(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "no state"}), 5.0)["tone"], "warn")
	equal(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "starting"}), 5.0)["tone"], "dim")
	check(InstanceLever.keeper_chip(InstanceLever.keeper_of({"state": "off"}), 5.0).is_empty())
	check(InstanceLever.keeper_chip(InstanceLever.keeper_of(null), 5.0).is_empty())
	var lever := InstanceLever.new()
	lever.observe({"levers": [], "error": ""})
	check(lever.keeper.is_empty())


func test_a_class_that_stops_idle_hosts_prices_a_change_for_the_hosts_awake_now() -> void:
	var document := catalogue(40, 12, 0)
	var model := InstanceLever.new()
	model.observe(document)
	equal([model.lever()["awake"], InstanceLever.paying(model.lever())], [-1, 12], "a server that says nothing of it: every host is paid for")
	model.cursor = 3
	model.choose()
	var picked := model.pulled_type()
	var per_host: float = model.rows().filter(func(entry: Dictionary) -> bool: return entry["type"] == picked)[0]["d_usd"]
	near(float(model.row_whatif()["usd_h_delta"]), per_host * 12.0)
	document["levers"][0]["awake"] = 12
	model.observe(document)
	near(float(model.row_whatif()["usd_h_delta"]), per_host * 12.0, 1e-6, "twelve awake: the same")
	document["levers"][0]["awake"] = 2
	model.observe(document)
	equal([model.pulled_type(), InstanceLever.paying(model.lever())], [picked, 2])
	near(float(model.row_whatif()["usd_h_delta"]), per_host * 2.0, 1e-6, "ten went to sleep while the panel was open: the class's price change counts the two awake")
	var readout := InstanceLever.readout(model.shown_whatif())
	equal([readout["hosts"], readout["affected"], readout["awake"]], [12, 12, 2], "all twelve would still change type; two are awake")
	document["levers"][0]["awake"] = 0
	model.observe(document)
	near(float(model.row_whatif()["usd_h_delta"]), 0.0, 1e-6, "none awake, nothing paid by the hour")

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const NOW := 1767225600.0


static func loaded(server: DemoSolverInputs) -> SolverInputs:
	var inputs := SolverInputs.new()
	inputs.update(server.document())
	inputs.entries = server.entries
	return inputs


func test_the_list_parses_with_bounds_sources_and_owners() -> void:
	var inputs := loaded(DemoSolverInputs.new(NOW))
	check(inputs.known)
	equal(inputs.revision, 3)
	var wait := inputs.by_key("plan_wait_value_per_hour")
	check(wait.overridden)
	equal(wait.changed_by, "sam")
	equal(wait.label(), "wait value per hour")
	equal(wait.word(wait.value), "$36")
	var floor_x86 := inputs.by_key("pool_min_nodes@x86_64-linux")
	equal(floor_x86.label(), "min nodes x86")
	equal([floor_x86.low, floor_x86.high], [0.0, 16.0])
	equal(inputs.by_key("plan_objective").choices, PackedStringArray(["time", "cost"]))
	equal(inputs.listed_only().size(), 3)
	equal(inputs.listed_only()[0].owner, "infra")
	near(inputs.acting(), 1.0)
	inputs.update({"error": "no such path"})
	check(not inputs.known, "a server without the list")
	near(inputs.acting(), -1.0)


func test_a_step_stays_in_bounds_and_a_wide_range_steps_by_its_size() -> void:
	var inputs := loaded(DemoSolverInputs.new(NOW))
	var floor_x86 := inputs.by_key("pool_min_nodes@x86_64-linux")
	inputs.step(floor_x86, 1)
	equal(inputs.shown(floor_x86), 2)
	for press in 40:
		inputs.step(floor_x86, 1)
	equal(inputs.shown(floor_x86), 16)
	var budget := inputs.by_key("plan_budget_per_week")
	check(budget.wide())
	inputs.step(budget, 1)
	near(float(inputs.shown(budget)), 5000.0)
	near(budget.share(budget.at_share(0.5)), 0.5, 0.01)
	inputs.step(inputs.by_key("plan_side_by_side"), 1)
	equal(inputs.shown(inputs.by_key("plan_side_by_side")), false)
	inputs.step(inputs.by_key("plan_objective"), 1)
	equal(inputs.shown(inputs.by_key("plan_objective")), "cost")


func test_staging_changes_nothing_and_staging_what_stands_unstages() -> void:
	var server := DemoSolverInputs.new(NOW)
	var inputs := loaded(server)
	var floor_x86 := inputs.by_key("pool_min_nodes@x86_64-linux")
	inputs.stage(floor_x86, 3)
	equal(inputs.staged, {"pool_min_nodes@x86_64-linux": 3})
	equal(server.values()["pool_min_nodes@x86_64-linux"], 1)
	inputs.stage(floor_x86, 1)
	check(inputs.staged.is_empty())
	inputs.stage(floor_x86, null)
	check(inputs.staged.is_empty(), "it stands at its default")
	var wait := inputs.by_key("plan_wait_value_per_hour")
	inputs.stage(wait, null)
	equal(inputs.staged, {"plan_wait_value_per_hour": null})
	equal(inputs.shown(wait), 0.0)
	inputs.stage(inputs.listed_only()[0], 32)
	equal(inputs.staged.size(), 1, "an input somebody else owns cannot be staged")


func test_the_dry_run_shows_the_plan_as_it_is_and_as_it_would_be() -> void:
	var server := DemoSolverInputs.new(NOW)
	var inputs := loaded(server)
	check(not inputs.ready())
	inputs.stage(inputs.by_key("plan_objective"), "cost")
	check(not inputs.ready(), "no dry run yet")
	inputs.take_dry(true, server.dry_run(inputs.dry_request()["body"]["changes"], NOW))
	check(inputs.ready())
	var now := inputs.plan_of("now", "pool")
	var would := inputs.plan_of("would", "pool")
	check(float(would["rate"]) < float(now["rate"]))
	check(float(would["horizon"]) > float(now["horizon"]))
	equal(would["types"]["m8i.2xlarge"], {"keep": 3, "add": 0, "release": 1})
	equal(server.revision, 3, "nothing was changed")
	inputs.stage(inputs.by_key("pool_min_nodes@x86_64-linux"), 2)
	check(not inputs.ready(), "the dry run was of something else")
	inputs.take_dry(true, server.dry_run({"pool_min_nodes@x86_64-linux": 99}, NOW))
	check(not inputs.ready())
	check(inputs.error.contains("above the maximum"))


func test_the_page_applies_only_after_a_reason_and_a_held_enter() -> void:
	var resolve := DemoResolve.new(NOW)
	var page := SolverInputsPage.new()
	page.inputs = loaded(resolve.solver)
	page.inputs.stage(page.inputs.by_key("pool_min_nodes@aarch64-linux"), 2)
	page.enter("")
	equal(page.phase, SolverInputsPage.EDIT, "no dry run, no reason asked")
	var dry := page.due(0.0)
	check(dry.is_empty(), "a moment after the change")
	dry = page.due(1.0)
	equal(dry["path"], SolverInputs.DRY_RUN)
	page.answer(SolverInputs.DRY_RUN, true, resolve.solver.dry_run(dry["body"]["changes"], NOW), "kim")
	page.enter("")
	equal(page.phase, SolverInputsPage.REASON)
	page.enter("  ")
	equal(page.phase, SolverInputsPage.REASON, "an empty reason is none")
	page.enter("arm queue grows")
	equal(page.phase, SolverInputsPage.ARMED)
	check(page.hold(0.5, "kim").is_empty())
	page.release()
	check(page.hold(1.0, "kim").is_empty())
	var preview := page.hold(0.3, "kim")
	equal(preview["path"], ResolveDesk.PREVIEW)
	equal(preview["body"]["lever"], "solver-inputs")
	equal(preview["body"]["expect_revision"], 3)
	check(page.awaits(ResolveDesk.PREVIEW))
	var reply := resolve.post(preview["path"], preview["body"], NOW)
	var apply := page.answer(preview["path"], reply["ok"], reply["answer"], "kim")
	equal(apply["path"], ResolveDesk.APPLY)
	reply = resolve.post(apply["path"], apply["body"], NOW)
	check(page.answer(apply["path"], reply["ok"], reply["answer"], "kim").is_empty())
	equal(page.phase, SolverInputsPage.EDIT)
	check(page.notice_good)
	equal(resolve.solver.values()["pool_min_nodes@aarch64-linux"], 2)
	equal(resolve.solver.entries[0]["operator"], "kim")
	equal(resolve.audit[0]["lever"], "solver-inputs")
	# the undoing of the operator's own last change is staged, not made
	page.inputs.update(resolve.solver.document())
	page.inputs.entries = resolve.solver.entries
	check(page.key(KEY_Z, true, "kim"))
	equal(page.inputs.staged, {"pool_min_nodes@aarch64-linux": null})
	check(not page.inputs.stage_revert("nobody"))


func test_the_switch_to_advisory_turns_every_acting_input_off_and_back() -> void:
	var resolve := DemoResolve.new(NOW)
	var levers := ResolveLevers.new()
	levers.update(resolve.document(0.0, NOW))
	var desk := ResolveDesk.new()
	desk.begin(levers.by_id("solver-kill-switch"), {"kind": "", "id": "", "name": ""}, "kim")
	desk.set_reason("plans fail")
	var request := desk.ask_preview()
	var reply := resolve.post(request["path"], request["body"], NOW)
	desk.answer(request["path"], reply["ok"], reply["answer"], NOW)
	request = desk.hold(2.0)
	reply = resolve.post(request["path"], request["body"], NOW)
	desk.answer(request["path"], reply["ok"], reply["answer"], NOW)
	check(desk.result["ok"])
	var inputs := loaded(resolve.solver)
	near(inputs.acting(), 0.0)
	equal(resolve.solver.entries[0]["kind"], "advisory")
	desk.begin(levers.by_id("solver-kill-switch"), {"kind": "", "id": "", "name": ""}, "kim", true)
	desk.set_reason("fixed")
	request = desk.ask_preview()
	reply = resolve.post(request["path"], request["body"], NOW)
	desk.answer(request["path"], reply["ok"], reply["answer"], NOW)
	request = desk.press()
	reply = resolve.post(request["path"], request["body"], NOW)
	near(loaded(resolve.solver).acting(), 1.0)


func test_a_changed_revision_refuses_a_stale_apply() -> void:
	var resolve := DemoResolve.new(NOW)
	var inputs := loaded(resolve.solver)
	inputs.stage(inputs.by_key("pool_boot_secs"), 200)
	var request := inputs.apply_request("kim", "why")
	resolve.solver.apply({"plan_solver_secs": 8.0}, "sam", "other", NOW)
	equal(resolve.post(request["path"], request["body"], NOW)["answer"]["error"], "the inputs changed meanwhile: look again")

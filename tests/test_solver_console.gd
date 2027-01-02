# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


## A plan in round numbers: the workers and a pool of hosts whose autoscaler the server sets.
static func document(planned_at: String = "2026-01-01T00:00:30Z", extra: Dictionary = {}, workers: Dictionary = {}, hosts: Dictionary = {}) -> Dictionary:
	var first := {"name": "workers", "nodes_now": 3, "nodes_planned": 4, "add": 2, "release": 1, "actual_per_hour": 20.0, "planned_per_hour": 10.0, "objective": "cost", "method": "exact",
		"ceiling_per_hour": 40.0, "ceiling_binds": false, "horizon_secs": 600.0, "other_horizon_secs": 60.0, "other_per_hour": 30.0, "held": 2, "jobs": 7, "unplaced": 0, "solve_millis": 12}
	var second := {"name": "hosts/x86_64-linux", "architecture": "x86_64-linux", "instance_type": "big.2xlarge", "queued": 4, "running": 5, "nodes_now": 6, "nodes_planned": 5, "add": 0, "release": 1,
		"actual_per_hour": 12.0, "planned_per_hour": 10.0, "acting": true, "wrote": true, "objective": "time", "method": "greedy", "ceiling_per_hour": 50.0, "ceiling_binds": false,
		"horizon_secs": 200.0, "other_horizon_secs": 400.0, "other_per_hour": 8.0, "held": 5, "jobs": 9, "demand": 5, "replicas": 6, "unplaced": 0, "boot_secs": 150.0}
	first.merge(workers, true)
	second.merge(hosts, true)
	var solver := {"known": true, "planned_at": planned_at, "method": "exact", "objective": "cost", "mode": "act", "actual_per_hour": 20.0, "planned_per_hour": 10.0, "ceiling_binds": false,
		"horizon_secs": 600.0, "ceiling_per_hour": 100.0, "unplaced": 0,
		"types": [{"instance_type": "big.2xlarge", "existing": 3, "keep": 2, "add": 0, "release": 1, "held": 2, "jobs": 2.0, "price_per_hour": 4.0},
			{"instance_type": "mid.xlarge", "existing": 0, "keep": 0, "add": 2, "release": 0, "held": 0, "jobs": 5.0, "price_per_hour": 2.0}],
		"nodes": [{"worker_id": "a", "instance_type": "big.2xlarge", "release": false, "ahead": false, "holds_work": true, "ready": true},
			{"worker_id": "b", "instance_type": "big.2xlarge", "release": true, "ahead": false, "holds_work": false, "ready": true},
			{"worker_id": "c", "instance_type": "big.2xlarge", "release": false, "ahead": true, "holds_work": false, "ready": true}],
		"work": [{"architecture": "x86_64-linux", "cpus_milli": 2000, "memory_mb": 4096, "secs": 50.0, "jobs": 7}], "unplaced_work": [],
		"other": {"objective": "time", "planned_per_hour": 30.0, "horizon_secs": 60.0, "types": []},
		"pools": [first, second],
		"considered": {"workers": {"binding": "time", "horizons": [{"secs": 300.0, "per_hour": 25.0, "feasible": false}, {"secs": 600.0, "per_hour": 10.0, "feasible": true}]}}}
	solver.merge(extra, true)
	return {"polled_at": "x", "solver": solver}


static func plan(planned_at: String = "2026-01-01T00:00:30Z", extra: Dictionary = {}, workers: Dictionary = {}, hosts: Dictionary = {}) -> Solver:
	return Fleet.parse(document(planned_at, extra, workers, hosts)).solver


static func seen(plans: Array) -> SolverConsole:
	var console := SolverConsole.new()
	for index in plans.size():
		console.observe(plans[index], 30.0 * index)
	return console


static func screen(console: SolverConsole, label: String) -> Dictionary:
	for row in console.screens():
		if row["label"] == label:
			return row
	return {}


static func page(console: SolverConsole, label: String, title: String) -> Dictionary:
	for row in screen(console, label)["pages"]:
		if row["title"] == title:
			return row
	return {}


static func cells(table: Dictionary) -> Array:
	return table["rows"].map(func(row: Dictionary) -> Array: return row["cells"])


func test_there_are_eight_screens_and_a_feed_without_a_plan_lights_none() -> void:
	var console := SolverConsole.new()
	check(not console.observe(Fleet.parse({"polled_at": "x"}).solver, 0.0), "no plan is no new plan")
	equal(console.screens().map(func(row: Dictionary) -> String: return row["label"]), SolverConsole.LABELS)
	check(console.screens().all(func(row: Dictionary) -> bool: return row["state"] == "dark" and row["pages"].is_empty()), "every screen is dark")
	check(console.observe(plan(), 1.0) and not console.observe(plan(), 2.0), "a plan is new once")
	equal(console.plans, 1)
	equal(console.screens().map(func(row: Dictionary) -> String: return row["state"]), ["", "", "", "", "", "", "dark", ""], "no lines: that screen stays dark; no reticle: the target's keeps its card")
	console.observe(null, 3.0)
	check(console.screens().slice(0, 6).all(func(row: Dictionary) -> bool: return row["state"] == "dark"), "the planner gone from the feed: dark again")


func test_every_lit_screen_opens_with_its_label_card_and_every_page_names_its_fields() -> void:
	var console := seen([plan("a"), plan("b", {"trace": {"gap": 0.5}, "performance": measured()})])
	console.say("solver  plan  keep 2", "info")
	for row in console.screens():
		equal([row["pages"][0]["kind"], row["pages"][0]["title"]], ["card", row["label"]])
		for sheet in row["pages"]:
			check(row["label"] == "MSG" or not sheet["from"].is_empty(), "%s %s names the feed's fields" % [row["label"], sheet["title"]])


func test_the_money_screen_is_the_pools_spend_of_their_ceilings() -> void:
	var console := seen([plan()])
	equal(screen(console, "MNY")["pages"][0]["figure"], "$20.00/H", "the card: the pools' planned spend together")
	var bars: Array = page(console, "MNY", "$/H OF CEILING")["rows"]
	equal(bars.map(func(row: Dictionary) -> Array: return [row["name"], row["share"], row["mark"], row["text"]]), [["WOR", 0.25, 0.5, "$10.00"], ["X86", 0.2, 0.24, "$10.00"]])
	equal(cells(page(console, "MNY", "$/H")), [["WOR", "20.00", "10.00", "40.00"], ["X86", "12.00", "10.00", "50.00"]])
	check(page(console, "MNY", "$/H PLAN 1").is_empty(), "one plan is no plot")
	var bare := seen([plan("a", {}, {"ceiling_per_hour": null})])
	equal([page(bare, "MNY", "$/H OF CEILING")["rows"][0]["share"], cells(page(bare, "MNY", "$/H"))[0][3]], [-1.0, "--"], "a pool without a ceiling: a bar without a reading, no figure")


func test_the_plots_are_the_plans_seen_this_session() -> void:
	var console := seen([plan("a"), plan("b", {}, {"planned_per_hour": 30.0, "horizon_secs": 300.0}), plan("b", {}, {"planned_per_hour": 99.0})])
	var money := page(console, "MNY", "$/H PLAN 2")
	equal([money["series"][0]["values"], money["series"][1]["values"], money["level"], money["high"], money["last"]], [[32.0, 32.0], [20.0, 40.0], 100.0, "$100", "$40.00"], "the spend now, the planned spend, the ceiling's line")
	var time := page(console, "TIM", "HORIZON PLAN 2")
	equal([time["series"].map(func(row: Dictionary) -> Array: return row["values"]), time["high"]], [[[600.0, 300.0], [200.0, 200.0]], "600S"], "a line per pool")
	for index in 40:
		console.observe(plan("p%d" % index), 100.0 + index)
	equal([console.plans, console.history.size()], [42, SolverConsole.HISTORY], "the oldest plans are forgotten")


func test_the_time_screen_is_the_horizons_of_their_targets() -> void:
	var console := seen([plan()])
	equal(screen(console, "TIM")["pages"][0]["figure"], "600S", "the card: the longest horizon")
	equal(page(console, "TIM", "HORIZON OF TARGET")["rows"].map(func(row: Dictionary) -> Array: return [row["name"], row["share"], row["text"]]), [["WOR", 1.0, "600S"], ["X86", 0.5, "200S"]])
	equal(cells(page(console, "TIM", "SECONDS")), [["WOR", "600", "600", "--"], ["X86", "200", "400", "150"]], "the horizon, the target (the plan for the least cost) and the boot")
	check(screen(seen([plan("a", {"horizon_secs": null}, {"horizon_secs": null}, {"horizon_secs": null})]), "TIM")["state"] == "dark", "a feed without horizons: the screen is dark")


func test_the_nodes_screen_is_the_types_the_pools_and_the_single_nodes() -> void:
	var console := seen([plan()])
	equal(screen(console, "NOD")["pages"][0]["figure"], "+2 -2")
	var types := page(console, "NOD", "TYPES")
	equal([cells(types), types["rows"][0]["type"], types["chips"]], [[["big.2xl", "2", "+0", "-1"], ["mid.xl", "0", "+2", "-0"]], "big.2xlarge", true])
	equal(types["head"], ["", "KEP", "ADD", "REL"])
	equal(page(console, "NOD", "NODES KEEP REL ADD")["rows"].map(func(row: Dictionary) -> Array: return [row["name"], row["keep"], row["release"], row["add"], row["text"]]), [["WOR", 2, 1, 2, "3"], ["X86", 5, 1, 0, "6"]])
	equal(page(console, "NOD", "NODES 3")["cells"].map(func(cell: Dictionary) -> Array: return [cell["state"], cell["held"]]), [["keep", true], ["release", false], ["ahead", false]])
	check(page(seen([plan("a", {"nodes": [], "types": []})]), "NOD", "TYPES").is_empty(), "no types in the plan: no such page")


func test_the_method_screen_says_how_each_pool_was_solved_and_what_the_objectives_trade() -> void:
	var console := seen([plan()])
	equal(screen(console, "MTH")["pages"][0]["figure"], "EXACT")
	var table := page(console, "MTH", "SOLVE")
	equal([table["head"], cells(table), table["rows"][1]["tone"]], [["", "FOR", "BY", "MS"], [["WOR", "COST", "EXACT", "12"], ["X86", "TIME", "GREEDY", "--"]], "warn"], "a fallback is amber")
	var trade := page(console, "MTH", "WOR $/H BY SECS")
	var spots := func(sheet: Dictionary) -> Array: return sheet["points"].map(func(point: Dictionary) -> Array: return [point["x"], point["y"], point["kind"]])
	equal(spots.call(trade), [[600.0, 10.0, "plan"], [60.0, 30.0, "other"], [300.0, 25.0, "refused"], [600.0, 10.0, "tried"]])
	equal([trade["x"], trade["y"]], ["600S", "$30.00"])
	equal(spots.call(page(console, "MTH", "X86 $/H BY SECS")), [[200.0, 10.0, "plan"], [400.0, 8.0, "other"]])
	var bare := seen([plan("a", {}, {"solve_millis": null})])
	equal([page(bare, "MTH", "SOLVE")["head"], cells(page(bare, "MTH", "SOLVE"))[0]], [["", "FOR", "BY", ""], ["WOR", "COST", "EXACT", "TIME"]], "without the solve's time: the bound that holds the plan")


func test_the_demand_screen_is_the_jobs_the_scalers_and_the_work() -> void:
	var console := seen([plan("a", {"unplaced_work": [{"architecture": "x86_64-linux", "cpus_milli": 500, "memory_mb": 1024, "secs": 9.0, "jobs": 3}]})])
	equal(screen(console, "DMD")["pages"][0]["figure"], "16 JOBS")
	equal(page(console, "DMD", "JOBS TO PLACE")["rows"].map(func(row: Dictionary) -> Array: return [row["name"], row["share"], row["text"]]), [["WOR", 7.0 / 9.0, "7"], ["X86", 1.0, "9"]])
	equal(cells(page(console, "DMD", "SCALERS")), [["X86", "5", "4", "5", "6"]], "only a pool with an autoscaler")
	var work := page(console, "DMD", "WORK")
	equal([cells(work), work["rows"][1]["tone"]], [[["2.0", "4G", "50", "7"], ["0.5", "1G", "9", "3"]], "warn"], "work without a node in amber")
	equal(screen(console, "NOD")["state"], "warn", "and the nodes' screen is bound")


func test_the_acting_screen_is_the_writes_and_remembers_the_last_one() -> void:
	var console := seen([plan()])
	var lamps := page(console, "DMD", "WRITES")
	equal([lamps["head"], lamps["rows"].map(func(row: Dictionary) -> Array: return [row["cells"], row["lamps"]])], [["ACT", "WRT", "NODES"], [[["X86", "6>5"], [true, true]]]], "the workers' row says nothing of an autoscaler")
	equal(cells(page(console, "DMD", "LAST WRITE")), [["X86", "00:00:30", "6>5"]])
	console.observe(plan("2026-01-01T00:01:00Z", {}, {}, {"wrote": false, "nodes_now": 5, "release": 0}), 60.0)
	equal([page(console, "DMD", "WRITES")["rows"][0]["lamps"], cells(page(console, "DMD", "LAST WRITE"))], [[true, false], [["X86", "00:00:30", "6>5"]]], "the last write stays")
	check(page(seen([plan("a", {}, {}, {"acting": null})]), "DMD", "WRITES").is_empty(), "no pool says acting: no such page")


func test_the_message_screen_carries_the_lines_as_they_are_newest_first() -> void:
	var console := seen([plan()])
	for index in 8:
		console.say("solver  line %d → x" % index, "warn" if index == 7 else "info")
	var lines: Array = page(console, "MSG", "NEWEST FIRST")["lines"]
	equal([lines.size(), lines[0], lines[5]["text"]], [SolverConsole.MESSAGES, {"text": "solver  line 7 → x", "tone": "warn"}, "solver  line 2 → x"])


func test_a_message_is_shown_whole_or_not_at_all() -> void:
	var texts := PackedStringArray(["one two three four five six", "short", "seven eight nine ten eleven twelve", "last"])
	# a body 30 high at a size of 8: lines at 8, 17 and 26, two more between two messages
	equal(SolverConsolePanel.lay_messages(texts, 12, 30.0, 8).map(func(parts: PackedStringArray) -> Array: return Array(parts)), [["one two", "three four", "five six"]], "the next has no room for its one line under the first's three")
	equal(SolverConsolePanel.lay_messages(texts.slice(1), 12, 30.0, 8).map(func(parts: PackedStringArray) -> Array: return Array(parts)), [["short"]], "the second would need three lines and has room for one: it is left out whole, and nothing after it is shown before it")
	equal(SolverConsolePanel.lay_messages(texts.slice(1), 12, 48.0, 8).map(func(parts: PackedStringArray) -> Array: return Array(parts)), [["short"], ["seven eight", "nine ten", "eleven", "twelve"]])
	equal(SolverConsolePanel.lay_messages(texts.slice(2), 12, 20.0, 8).map(func(parts: PackedStringArray) -> Array: return Array(parts)), [["seven eight", "nine ten…"]], "the newest alone, longer than the screen: as far as it goes, and it says that it is cut")
	equal(SolverConsolePanel.lay_messages(PackedStringArray(["a", "b", "c", "d"]), 12, 30.0, 8).size(), 3, "8, 19 and 30: three messages of a line")
	check(SolverConsolePanel.lay_messages(PackedStringArray(), 12, 30.0, 8).is_empty())


func test_the_trace_is_on_the_methods_screen_when_the_feed_carries_one() -> void:
	var titles := func(console: SolverConsole) -> Array: return screen(console, "MTH")["pages"].map(func(sheet: Dictionary) -> String: return sheet["title"])
	equal([titles.call(seen([plan()])), titles.call(seen([plan("a", {"trace": {}})]))], [["MTH", "SOLVE", "WOR $/H BY SECS", "X86 $/H BY SECS"], ["MTH", "SOLVE", "WOR $/H BY SECS", "X86 $/H BY SECS"]], "no trace, or an empty one: no page of it")
	var trace := {"pool": "workers", "incumbents": [{"millis": 0, "per_hour": 40.0}, {"millis": 250, "per_hour": 20.0}, {"ms": 500, "objective": 10.0}], "bound": 8.0, "gap": 0.2, "nodes_explored": 90}
	var console := seen([plan("a", {"trace": trace})])
	var steps := page(console, "MTH", "INCUMBENTS 3")
	equal([steps["series"][0]["values"], steps["level"], steps["steps"], steps["high"]], [[40.0, 20.0, 10.0], 8.0, true, "$40.00"])
	equal(cells(page(console, "MTH", "TRACE WOR")), [["BEST", "$10.00"], ["BOUND", "$8.00"], ["GAP", "20.0%"], ["NODES", "90"]])
	equal(cells(page(seen([plan("a", {"trace": {"gap": 0.5}})]), "MTH", "TRACE")), [["GAP", "50.0%"]], "only what the trace says")
	console.observe(plan("b", {"trace": {"pool": "workers", "incumbents": [{"millis": 0, "per_hour": 40.0}, {"millis": 250, "per_hour": 9.0}], "bound": 8.0, "gap": 0.1, "nodes": 90}}), 30.0)
	equal(SolverConsole.highlights(page(console, "MTH", "INCUMBENTS 2"), console.changed), ["pt"], "a new best: the newest incumbent is what changed")


func test_a_bound_screen_is_amber_and_a_plan_for_the_better_flashes() -> void:
	var console := seen([plan("a", {}, {"ceiling_binds": true})])
	equal([screen(console, "MNY")["state"], page(console, "MNY", "$/H OF CEILING")["rows"][0]["tone"], console.flashes], ["warn", "warn", {}], "the first plan flashes nothing")
	console.observe(plan("b", {}, {"planned_per_hour": 5.0, "horizon_secs": 300.0}, {"wrote": false}), 30.0)
	equal([screen(console, "MNY")["state"], console.flashes.keys()], ["", ["MNY", "TIM"]], "a lower spend and a shorter horizon")
	check(console.flashing("MNY", 30.1) and not console.flashing("MNY", 30.0 + SolverConsole.FLASH_SECS + 0.01) and not console.flashing("NOD", 30.1), "for a moment")
	console.observe(plan("c", {}, {"planned_per_hour": 5.0, "horizon_secs": 300.0}, {"wrote": false}), 60.0)
	equal(console.flashes, {}, "the same numbers again: nothing")
	console.observe(plan("d", {"method": "greedy", "unplaced_work": [{"architecture": "x", "cpus_milli": 1, "memory_mb": 1, "secs": 1.0, "jobs": 3}]}, {"planned_per_hour": 9.0, "horizon_secs": 400.0}), 90.0)
	equal(console.flashes.keys(), ["DMD"], "a dearer, slower plan flashes only for its write")
	console.observe(plan("e", {}, {"planned_per_hour": 9.0, "horizon_secs": 400.0}, {"wrote": false}), 120.0)
	equal(console.flashes.keys(), ["NOD", "MTH"], "the work placed again, the exact method again")


func test_a_screen_cuts_to_its_next_page_on_every_plan_and_stands_still_between() -> void:
	var console := seen([plan("a")])
	equal([console.before["MNY"], console.shown["MNY"], console.shown["MSG"]], [0, 1, 0], "the first plan: from the card to the first readout; a dark screen has no page")
	console.observe(plan("a"), 31.0)
	console.observe(plan("b"), 60.0)
	equal([console.before["MNY"], console.shown["MNY"]], [1, 2], "the next page on each plan, and only then")
	var step := SolverConsole.STAGGER
	equal([console.page_of(0, "MNY", 3, 0.0), console.page_of(2, "MNY", 3, 2.0 * step - 0.01), console.page_of(2, "MNY", 3, 2.0 * step), console.page_of(2, "MNY", 3, 500.0)], [2, 1, 2, 2],
		"the screens cut one after the other as a plan lands, and nothing moves after, however long")
	equal([console.page_of(2, "MNY", 3, 0.0, true), console.page_of(1, "MNY", 0, 1.0), console.page_of(0, "MNY", 2, 9.0)], [2, 0, 0], "still: all at once; no pages: none; fewer pages than before: one of them")


func test_a_plan_is_told_from_the_one_before_number_by_number() -> void:
	var console := seen([plan("a")])
	equal(console.changed, {}, "the first plan changes nothing")
	console.observe(plan("b", {}, {"planned_per_hour": 15.0}, {"wrote": false, "queued": 9}), 30.0)
	equal(console.changed.keys(), ["MNY/workers/planned", "DMD/hosts/x86_64-linux/queued"], "the numbers that differ, and nothing else")
	console.observe(plan("c", {}, {"planned_per_hour": 15.0}, {"queued": 9}), 60.0)
	equal(console.changed.keys(), ["ACT/hosts/x86_64-linux/wrote"], "a plan that wrote an autoscaler says so each time")
	console.observe(plan("d", {"types": [{"instance_type": "big.2xlarge", "existing": 3, "keep": 3, "add": 0, "release": 0, "held": 2, "jobs": 2.0, "price_per_hour": 4.0}],
		"trace": {"incumbents": [{"millis": 0, "per_hour": 9.0}], "gap": 0.1}}, {"planned_per_hour": 15.0, "ceiling_binds": true}, {"queued": 9, "wrote": false}), 90.0)
	equal(console.changed.keys(), ["MNY/workers/binds", "NOD/type:big.2xlarge/keep", "NOD/type:big.2xlarge/release"], "a ceiling that starts to bind, a type's counts; a trace seen for the first time is no change")
	equal(SolverConsole.differing({"a": 1, "b": 2.0, "c": "x"}, {"a": 1, "b": 2.5, "c": "y", "d": 4}).keys(), ["b", "c"], "a key only one plan has is no change")
	console.say("solver  spend ceiling binds the plan", "warn")
	console.say("solver  plan  keep 3", "info")
	check(console.changed.has("MSG/0") and console.changed.has("MSG/1") and not console.changed.has("MSG/2"), "the lines said since the plan")
	console.observe(plan("e", {}, {"planned_per_hour": 15.0, "ceiling_binds": true}, {"queued": 9, "wrote": false}), 120.0)
	check(not console.changed.has("MSG/0"), "a new plan: those lines are no longer new")


func test_a_screen_cuts_to_the_page_with_what_changed_and_names_the_changed_things() -> void:
	var console := seen([plan("a"), plan("b", {}, {"horizon_secs": 300.0, "planned_per_hour": 15.0}, {"wrote": false})])
	var money: Array = screen(console, "MNY")["pages"]
	equal(money.map(func(sheet: Dictionary) -> Array: return SolverConsole.highlights(sheet, console.changed)), [[], ["r0"], ["pt"], ["r0c2"]], "the card nothing, the pool's bar, the plot's newest point, the planned figure")
	equal(SolverConsole.highlights(page(console, "TIM", "SECONDS"), console.changed), ["r0c1", "r0c2"], "the horizon and, the plan being for the least cost, its target")
	equal(SolverConsole.highlights(page(console, "MTH", "WOR $/H BY SECS"), console.changed), ["p0"], "the plan's point")
	equal([console.before["DMD"], console.shown["DMD"], console.shown["MNY"]], [1, 2, 2], "nothing changed: the next page; something changed: the next page that shows it")
	console.observe(plan("c", {}, {"horizon_secs": 300.0, "planned_per_hour": 15.0}, {"wrote": false, "replicas": 7}), 60.0)
	equal([console.before["DMD"], console.shown["DMD"], screen(console, "DMD")["pages"][2]["title"]], [2, 2, "SCALERS"], "the page with the change, even when it is the one that stands")
	equal(SolverConsole.next_page([], 3, {"x": true}), 0)
	var nodes := seen([plan("a"), plan("b", {"nodes": [{"worker_id": "a", "instance_type": "big.2xlarge", "release": true, "ahead": false, "holds_work": true, "ready": true}]})])
	equal(SolverConsole.highlights(page(nodes, "NOD", "NODES 1"), nodes.changed), ["g0"], "a node whose word changed")
	nodes.say("solver  plan  keep 2", "info")
	equal(SolverConsole.highlights(page(nodes, "MSG", "NEWEST FIRST"), nodes.changed), ["l0"], "the newest line")


func test_a_page_builds_in_steps_then_the_changes_are_pointed_at_one_after_the_other() -> void:
	var step := SolverConsole.BUILD_STEP
	equal([SolverConsole.build_share(-1.0), SolverConsole.build_share(0.0), SolverConsole.build_share(step), SolverConsole.build_share(3.0 * step), SolverConsole.build_share(99.0)], [1.0, 0.25, 0.5, 1.0, 1.0],
		"the page that stands is whole; a new one comes in four steps")
	var built := SolverConsole.BUILD_STEPS * step
	var turn := SolverConsole.POINT_SECS
	equal([SolverConsole.pointer_at(built - 0.01, 3), SolverConsole.pointer_at(built, 3), SolverConsole.pointer_at(built + turn, 3), SolverConsole.pointer_at(built + 2.5 * turn, 3), SolverConsole.pointer_at(built + 3.0 * turn, 3),
		SolverConsole.pointer_at(built, 0), SolverConsole.pointer_at(built + SolverConsole.POINTS * turn, 9)], [-1, 0, 1, 2, -1, -1, -1], "one thing at a time, in order, POINTS at most, then nothing")
	var blink := SolverConsole.BLINK
	equal([SolverConsole.blink_on(built), SolverConsole.blink_on(built + 1.5 * blink), SolverConsole.blink_on(built + 2.5 * blink), SolverConsole.blink_on(built + 3.5 * blink), SolverConsole.blink_on(built + turn + 0.01), SolverConsole.blink_on(0.0)],
		[true, false, true, false, true, false], "two blinks at the start of each turn, none while the page builds")
	check(3.0 * blink < turn, "a thing shows plain for most of its turn: the figure is never hidden for more than a blink")
	check(7 * SolverConsole.STAGGER + built + SolverConsole.POINTS * turn < 4.0, "everything is over within four seconds of the plan")
	equal([SolverConsole.counted("$12.00", 0.5), SolverConsole.counted("126>131", 0.5), SolverConsole.counted("+12", 0.25), SolverConsole.counted("EXACT", 0.5), SolverConsole.counted("600S", 0.75), SolverConsole.counted("20.0%", 1.0), SolverConsole.counted("--", 0.5)],
		["$6.00", "63>131", "+3", "EXACT", "450S", "20.0%", "--"], "a figure counts up in the page's steps, in its own form")


func test_the_names_and_the_figures() -> void:
	equal([SolverConsole.tag("workers"), SolverConsole.tag("slurm/x86_64-linux"), SolverConsole.tag("pool/a-b"), SolverConsole.tag("")], ["WOR", "X86", "AB", ""])
	equal([SolverConsole.money(9.5), SolverConsole.money(120.4), SolverConsole.secs(59.6), SolverConsole.clock("2026-01-01T12:34:56Z"), SolverConsole.clock("soon")], ["$9.50", "$120", "60S", "12:34:56", "soon"])


func test_a_plan_without_pools_is_one_row_of_its_own_numbers() -> void:
	var console := seen([plan("a", {"pools": []})])
	equal(cells(page(console, "MNY", "$/H")), [["PLA", "20.00", "10.00", "100"]])
	equal(cells(page(console, "TIM", "SECONDS")), [["PLA", "600", "600", "--"]])
	equal(screen(console, "PRF")["state"], "", "no performance in the feed: that screen is lit all the same")


func test_the_block_gives_way_to_a_strip_and_the_strip_to_nothing() -> void:
	var full := SolverConsolePanel.full_size()
	check(full.x < 450.0 and full.y < 180.0 and SolverConsolePanel.strip_size().y < 20.0, "a compact block, a one-line strip")
	equal(SolverConsolePanel.mode_for(1.11, 800.0, true, true), SolverConsolePanel.FULL, "the default window")
	equal(SolverConsolePanel.mode_for(0.78, 800.0, true, true), SolverConsolePanel.STRIP, "a small window: everything is drawn smaller, the figures could not be read")
	equal(SolverConsolePanel.mode_for(1.11, 400.0, true, true), SolverConsolePanel.STRIP, "too little room between the panels: the strip")
	equal(SolverConsolePanel.mode_for(1.11, 200.0, true, true), SolverConsolePanel.HIDDEN, "no room at all")
	equal([SolverConsolePanel.mode_for(1.11, 800.0, false, true), SolverConsolePanel.mode_for(1.11, 800.0, true, false)], [SolverConsolePanel.HIDDEN, SolverConsolePanel.HIDDEN], "switched off, or no plan")
	equal(Array(SolverConsolePanel.fold("solver  resize  big.2xlarge → mid.xlarge  upgrade", 14)), ["solver resize", "big.2xlarge →", "mid.xlarge", "upgrade"])
	equal(Array(SolverConsolePanel.fold("abcdefghij", 4)), ["abcd", "efgh", "ij"])
	var letters := func(text: String) -> float: return text.length() * 4.0
	var short: Dictionary = SolverConsolePanel.column_places([["", "NOW", "PLAN"], ["WOR", "20.00", "10.00"]], 80.0, letters, 4.0)
	equal([Array(short["rights"]), short["name"]], [[12.0, 46.0, 80.0], 12.0], "short names: the columns spread out, the last at the edge")


func test_the_panel_places_itself_under_the_tab_and_follows_the_console() -> void:
	var panel := SolverConsolePanel.new()
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	check(not panel.visible, "no console: nothing")
	panel.console = seen([plan()])
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	equal([panel.visible, panel.mode(), panel.position, panel.size], [true, SolverConsolePanel.FULL, Vector2(1152.0 - 10.0 - SolverConsolePanel.full_size().x, 34.0), SolverConsolePanel.full_size()])
	equal(panel.debug_line(), "mode=2 MNY:1b1 TIM:0 NOD:0 MTH:0 DMD:0 PRF:0 MSG:- TGT:0", "as the plan lands: the first screen builds its page, the others wait their turn")
	panel.place(Vector2(1152.0, 720.0), 0.7, 34.0, 0.0, 200.0)
	check(panel.mode() == SolverConsolePanel.STRIP and panel.size.is_equal_approx(SolverConsolePanel.strip_size()), "the strip: %s" % panel.size)
	Calm.on = true
	equal(panel.debug_line(), "mode=1 MNY:1 TIM:1 NOD:1 MTH:1 DMD:1 PRF:1 MSG:- TGT:0", "a still screen: every screen is on the plan's page at once, whole")
	Calm.on = false
	panel.wanted = false
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	check(not panel.visible, "switched off")
	panel.free()


func test_a_system_without_a_plan_shows_the_unlit_strip() -> void:
	var room := SolverConsolePanel.absent_size().x + 2.0 * SolverConsolePanel.MARGIN
	check(SolverConsolePanel.absent_size().x > SolverConsolePanel.strip_size().x and SolverConsolePanel.absent_size().y == SolverConsolePanel.strip_size().y, "the strip with the planner's mark before it")
	equal([SolverConsolePanel.absent_for(room, true, true, false), SolverConsolePanel.absent_for(room - 1.0, true, true, false)], [true, false], "with room for it")
	equal([SolverConsolePanel.absent_for(800.0, false, true, false), SolverConsolePanel.absent_for(800.0, true, false, false), SolverConsolePanel.absent_for(800.0, true, true, true)], [false, false, false], "not while switched off, without a system with a feed, or with a plan")
	equal(SolverConsolePanel.absent_mark(Vector2(10.0, 10.0), 5.0).size(), 7, "a closed hexagon")
	var panel := SolverConsolePanel.new()
	panel.console = SolverConsole.new()
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	equal([panel.visible, panel.absent, panel.mode(), panel.size, panel.tooltip_text], [true, true, SolverConsolePanel.STRIP, SolverConsolePanel.absent_size(), SolverConsolePanel.ABSENT_HINT], "a feed without a plan: the unlit strip, and the pointer is told why")
	equal(panel.position, Vector2(1152.0 - 10.0 - SolverConsolePanel.absent_size().x, 34.0), "where the console stands")
	var presses := [0]
	panel.pressed.connect(func() -> void: presses[0] += 1)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	panel._gui_input(release)
	equal(presses[0], 0, "a click on the unlit strip opens no grid")
	panel.wanted = false
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	check(not panel.visible and not panel.absent, "switched off: nothing")
	panel.wanted = true
	panel.console = seen([plan()])
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	equal([panel.absent, panel.mode(), panel.size, panel.tooltip_text], [false, SolverConsolePanel.FULL, SolverConsolePanel.full_size(), ""], "a plan lands: the block")
	panel.console.observe(null, 9.0)
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	equal([panel.visible, panel.absent, panel.size], [true, true, SolverConsolePanel.absent_size()], "the planner leaves the feed: the unlit strip again")
	panel.console = null
	panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
	check(not panel.visible and not panel.absent, "no system with a feed in sight: nothing")
	panel.free()


func test_the_planners_lines_go_to_the_console_and_to_the_log_only_while_it_is_off() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.solver_console = SolverConsolePanel.new()
	var star := StarSystem.new()
	main._planner_line(star, "solver  plan  keep 2", "info")
	equal([star.solver_console.messages.size(), star.world.headlines.size()], [1, 0], "on: the console alone")
	main.solver_console.wanted = false
	main._planner_line(star, "solver  spend ceiling binds the plan", "warn")
	equal([star.solver_console.messages[0]["text"], star.world.headlines[0].text], ["solver  spend ceiling binds the plan", "solver  spend ceiling binds the plan"], "off: the log has it, and the console keeps it for later")
	check(Header.KEYS_HINT.contains("p planner") and not Header.keys_hint(false, true).contains("p planner"), "the key is in the hints with a fleet feed")
	main.solver_console.free()
	star.free()
	main.free()


## A plan shaped like a large fleet's: long type names, counts of three digits, spends of three
## and four digits (made-up numbers).
static func large() -> Solver:
	var types := []
	for row in [["c7i.metal-24xl", 126, 12, 131], ["m7i.metal-24xl", 6, 0, 0], ["m8g.4xlarge", 104, 100, 7], ["g6.4xlarge", 1, 0, 0]]:
		types.append({"instance_type": row[0], "existing": row[1] + row[3], "keep": row[1], "add": row[2], "release": row[3], "held": row[1], "jobs": 1.0, "price_per_hour": 5.0})
	return plan("2026-01-01T00:00:30Z", {"types": types}, {"nodes_now": 250, "nodes_planned": 362, "add": 112, "release": 138, "actual_per_hour": 1250.0, "planned_per_hour": 1810.5, "ceiling_per_hour": 2400.0,
		"horizon_secs": 1200.0, "other_horizon_secs": 3600.0, "jobs": 4200},
		{"nodes_now": 126, "nodes_planned": 131, "add": 5, "release": 0, "running": 118, "queued": 240, "demand": 131, "replicas": 126, "actual_per_hour": 630.0, "planned_per_hour": 655.0, "ceiling_per_hour": 900.0, "jobs": 358})


func test_a_tables_figures_never_touch_and_a_long_name_is_cut_before_them() -> void:
	var letters := func(text: String) -> float: return text.length() * 4.0
	var console := seen([large()])
	var pages := []
	for row in console.screens():
		pages.append_array(row["pages"].filter(func(sheet: Dictionary) -> bool: return sheet["kind"] == "table"))
	check(pages.size() >= 7, "every table of the console: %d" % pages.size())
	for width in [79.0, 86.0, 98.0]:
		for sheet in pages:
			var texts := ([sheet["head"]] if not sheet["head"].is_empty() else []) + cells(sheet)
			var layout: Dictionary = SolverConsolePanel.column_places(texts, width, letters, 4.0)
			var rights: Array = Array(layout["rights"])
			for line in texts:
				var edge: float = layout["name"]
				check(letters.call(SolverConsolePanel.clip(line[0], layout["name"], letters)) <= layout["name"], "%s: the name fits its column" % sheet["title"])
				for column in range(1, line.size()):
					var left: float = rights[column] - letters.call(line[column])
					check(left >= edge + 4.0 - 0.01, "%s in %d: %s keeps clear of the column before it (%s)" % [sheet["title"], width, line[column], line])
					edge = rights[column]
				check(edge <= width + 0.01, "%s: nothing past the screen's edge" % sheet["title"])
	var types := page(console, "NOD", "TYPES")
	equal(cells(types)[0], ["c7i.metal-24xl", "126", "+12", "-131"])
	var layout: Dictionary = SolverConsolePanel.column_places([types["head"]] + cells(types), 79.0, letters, 4.0)
	equal([Array(layout["rights"]), layout["name"], SolverConsolePanel.clip("c7i.metal-24xl", layout["name"], letters)], [[23.0, 39.0, 59.0, 79.0], 23.0, "c7i.…"], "the figures keep their columns, the name gives way")
	equal([SolverConsolePanel.clip("abc", 12.0, letters), SolverConsolePanel.clip("abcdef", 4.0, letters), SolverConsolePanel.clip("abcdef", 100.0, letters)], ["abc", "", "abcdef"])
	equal(page(console, "DMD", "WRITES")["rows"][0]["cells"], ["X86", "126>131"])


func test_the_panel_steps_through_a_plans_changes_and_a_still_screen_marks_them_at_once() -> void:
	var panel := SolverConsolePanel.new()
	panel.console = seen([plan("a"), plan("b", {}, {"horizon_secs": 300.0, "planned_per_hour": 15.0}, {"wrote": false})])
	var built := SolverConsole.BUILD_STEPS * SolverConsole.BUILD_STEP
	var lines := []
	for at in [0.0, SolverConsole.BUILD_STEP + 0.01, built, built + 1.5 * SolverConsole.BLINK, built + SolverConsole.POINT_SECS, 3.9, 500.0]:
		panel.clock = 30.0 + at
		panel.place(Vector2(1152.0, 720.0), 1.0, 34.0, 0.0, 300.0)
		lines.append(panel.debug_line().get_slice(" ", 1) + " " + panel.debug_line().get_slice(" ", 2))
	equal(lines, ["MNY:2b1 TIM:1", "MNY:2b2 TIM:2b1", "MNY:2>pt* TIM:2", "MNY:2>pt TIM:2>pt*", "MNY:2+1 TIM:2>pt", "MNY:2+1 TIM:2+1", "MNY:2+1 TIM:2+1"],
		"the page builds, the reticle goes to the change and it blinks, the next screen follows; then the corner marks alone, for good")
	Calm.on = true
	panel.clock = 30.0
	equal([panel.state(0)["build"], panel.state(0)["pointer"], panel.state(0)["lit"], panel.state(1)["marked"], panel.state(4)["pointer"]], [1.0, 0, false, 1, -1], "still: whole at once, one reticle that does not blink, every mark, none where nothing changed")
	Calm.on = false
	panel.clock = 30.0 + SolverConsole.BLINK
	panel.place(Vector2(1152.0, 720.0), 0.7, 34.0, 0.0, 200.0)
	check(panel.debug_line().begins_with("mode=1 MNY:2b1* TIM:1 "), "the strip: the label of a screen with a change blinks once: %s" % panel.debug_line())
	panel.free()


func test_a_detection_pill_keeps_clear_of_the_console() -> void:
	var screen_size := Vector2(1152.0, 720.0)
	var console_box := Rect2(Vector2(700.0, 34.0), SolverConsolePanel.full_size())
	var home := DetectionOverlay.place(Vector2(660.0, 80.0), 1.0, Vector2(180.0, 40.0), screen_size)
	check(home.intersects(console_box), "the pill's own place is under the console")
	check(not DetectionOverlay.clear_of(home, [console_box], screen_size).intersects(console_box), "it is moved clear of it")


## A scene's planner show with the plan of `document`: three planned workers and four hosts of its pool.
static func show_of() -> Dictionary:
	var feed := document()
	feed["nodes"] = [{"name": "node-10", "arch": "x86_64", "state": "idle", "cpus_total": 8, "cpus_alloc": 0}, {"name": "node-2", "arch": "x86_64", "state": "allocated", "cpus_total": 8, "cpus_alloc": 6, "jobs": ["j1", "j2"]},
		{"name": "node-1", "arch": "x86_64", "state": "idle", "cpus_total": 8, "cpus_alloc": 0}, {"name": "node-3", "arch": "x86_64", "state": "idle", "cpus_total": 8, "cpus_alloc": 0}]
	var fleet := Fleet.parse(feed)
	var show := SolverShow.new()
	show.observe(fleet.solver, 0.0, fleet.hosts)
	return {"show": show, "fleet": fleet}


func test_the_target_screen_is_on_the_body_the_scenes_reticle_is_on_at_every_moment() -> void:
	for pace in [1.0 / 60.0, 0.1, 0.31]:  # a frame, a slow frame, a demo played fast
		var made := show_of()
		var show: SolverShow = made["show"]
		var console := seen([made["fleet"].solver])
		var seen_workers := {}
		var seen_hosts := {}
		var now := 0.0
		for step in int(24.0 / pace):
			now += pace
			show.update(pace, now)
			console.aim(SolverConsole.target_rows(show.targets(now), null, made["fleet"]))
			var page_now: Dictionary = screen(console, "TGT")["pages"].back()
			var ids := {}
			for row in page_now["rows"] if page_now["kind"] == "target" else []:
				ids[row["kind"]] = row["id"]
			equal([ids.get("worker", ""), SolverShow.HOST + str(ids["host"]) if ids.has("host") else ""], [show.scan_id, show.host_scan_id], "at %.2f s, paced %.3f: the screen's bodies are the reticles'" % [now, pace])
			seen_workers[show.scan_id] = true
			seen_hosts[show.host_scan_id] = true
		equal([seen_workers.size(), seen_hosts.size()], [3, 4], "the reticles went round every worker and every host, and the screen with them")


func test_the_target_screen_says_the_reticles_own_state_and_what_the_model_knows_of_the_body() -> void:
	var made := show_of()
	var show: SolverShow = made["show"]
	show.update(0.05, 0.05)
	var first := SolverConsole.target_rows(show.targets(0.05), null, made["fleet"])
	equal(first.map(func(row: Dictionary) -> Array: return [row["kind"], row["id"], row["index"], row["count"], row["pool"], row["decided"], row["lit"]]),
		[["worker", "a", 0, 3, "workers", false, 0], ["host", "node-1", 0, 4, "hosts/x86_64-linux", false, 0]], "as the reticles arrive: the first of each round, nothing read out yet")
	check(first[0]["lock"] > 1.0, "the reticle is still closing")
	equal([first[0]["word"], first[0]["type"], first[0]["name"]], ["holds", "big.2xlarge", "a"], "the plan's word and type; a worker the model has no body for keeps its id")
	var late := SolverConsole.target_rows(show.targets(SolverShow.DWELL_LONG - 0.05), null, made["fleet"])
	equal([late[0]["lock"], late[0]["lit"], late[0]["decided"]], [1.0, SolverShow.READOUT, true], "before it moves on: locked, read out, the word shown")
	var hosts := {}
	var now := 0.05
	while hosts.size() < 4 and now < 20.0:
		now += 0.05
		show.update(0.05, now)
		for row in SolverConsole.target_rows(show.targets(now), null, made["fleet"]):
			if row["kind"] == "host":
				hosts[row["id"]] = [row["index"], row.get("cpu", ""), row.get("jobs", ""), row["type"]]
	equal(hosts, {"node-1": [0, "0/8", "0", "big.2xlarge"], "node-2": [1, "6/8", "2", "big.2xlarge"], "node-3": [2, "0/8", "0", "big.2xlarge"], "node-10": [3, "0/8", "0", "big.2xlarge"]},
		"the hosts in the round's own order, with the cpus and jobs the feed says and the pool's type")
	var console := seen([made["fleet"].solver])
	var before := console.revision
	console.aim(first)
	console.aim(first)
	equal(console.revision, before + 1, "the screens are made again only when the target or its readout changed")
	console.aim([] as Array[Dictionary])
	equal([screen(console, "TGT")["pages"].size(), screen(console, "TGT")["pages"][0]["kind"]], [1, "card"], "no reticle: the card alone, standing still")


func test_a_still_screen_has_the_reticles_and_the_target_screen_agree_without_stepping() -> void:
	Calm.on = true
	var made := show_of()
	var show: SolverShow = made["show"]
	var targets := {}
	for step in 200:
		show.update(0.1, 0.1 * step)
		targets[str(SolverConsole.target_rows(show.targets(0.1 * step), null, made["fleet"]).map(func(row: Dictionary) -> String: return row["id"]))] = [show.scan_id, show.host_scan_id]
	Calm.on = false
	equal(targets.size(), 1, "one state for the whole time: nothing steps")
	var scene := []
	if show.marks.has(show.scan_id):
		scene.append(show.scan_id)
	if show.host_marks.has(show.host_scan_id):
		scene.append(show.host_marks[show.host_scan_id].host)
	equal(targets.keys()[0], str(scene), "and it is the scene's: %s" % [targets])
	check(not scene.is_empty(), "the reticles stand on their nodes on a still screen")


func test_the_rounds_row_is_clean_for_any_round_and_nothing_for_a_round_of_one() -> void:
	equal([SolverConsolePanel.round_cells(0, 98.0, 1.0), SolverConsolePanel.round_cells(1, 98.0, 1.0)], [[], []], "no round, or a round of one: no row at all")
	equal(SolverConsolePanel.round_cells(2, 98.0, 1.0), [[0.0, 48.0], [49.0, 48.0]], "a round of two: two halves with a stroke between")
	for count in [2, 3, 6, 17, 31, 32]:
		for unit in [1.0, 0.9, 0.72, 0.5]:
			var cells := SolverConsolePanel.round_cells(count, 98.0, unit)
			equal(cells.size(), count, "%d bodies, a cell each" % count)
			var edge: float = -unit
			for cell in cells:
				near(cell[0], edge + unit, 0.001, "one stroke between two cells")
				check(cell[1] >= 2.0 * unit - 0.001 and is_equal_approx(cell[1] / unit, roundf(cell[1] / unit)) and is_equal_approx(cell[0] / unit, roundf(cell[0] / unit)), "a cell is whole strokes wide, on whole strokes")
				edge = cell[0] + cell[1]
			check(edge <= 98.0 + 0.001, "the row ends inside the screen")
	equal(SolverConsolePanel.round_cells(60, 98.0, 1.0), [[0.0, 98.0]], "a round too long for cells: one unbroken line")


func test_the_consoles_strokes_stand_on_the_windows_pixels_at_any_scale() -> void:
	var panel := SolverConsolePanel.new()
	panel.console = seen([plan()])
	for scale in [1.0, 1.1111, 1.3889, 0.9549, 2.0, 2.25]:
		panel.place(Vector2(1152.0, 720.0), scale, 34.0, 0.0, 300.0)
		var unit: float = panel.stroke()
		check(is_equal_approx(unit * scale, roundf(unit * scale)) and unit * scale >= 0.999, "a stroke is whole pixels of the window at %.3f: %.3f" % [scale, unit * scale])
		for at: Vector2 in [Vector2(3.3, 7.9), Vector2(101.5, 60.25), Vector2(0.0, 0.0)]:
			var on_window: Vector2 = (panel.position + panel._px(at)) * scale
			check(on_window.is_equal_approx(on_window.round()), "a stroke starts on a pixel of the window at %.3f: %s" % [scale, on_window])
			check((panel._px(at) - at).abs().x <= 0.5 / scale + 0.001 and (panel._px(at) - at).abs().y <= 0.5 / scale + 0.001, "the nearest one")
	panel.free()


## The pixels of the window a filled box from `from` to `to` (the window's pixels, not whole)
## covers along one axis: those whose middle is inside it, as [first, one past the last].
static func covered(from: float, to: float) -> Array:
	return [ceilf(from - 0.5), ceilf(to - 0.5)]


## Whether an edge at `at` (the window's pixels) runs through the middle of a pixel, where a
## renderer may give the pixel to either side.
static func on_a_middle(at: float) -> bool:
	return absf(at - floorf(at) - 0.5) < 0.01


func test_a_mark_is_as_wide_as_the_thing_over_it_looks_wherever_the_console_stands() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var panel := SolverConsolePanel.new()
	panel.console = seen([plan()])
	root.add_child(panel)
	check(root.gui_snap_controls_to_pixels, "the window sets its controls on whole pixels of the canvas")
	var compared := 0
	for scale: float in [1.0, 1.1111, 1.25, 1.3889, 0.9549, 1.6667, 2.0, 2.2222, 2.25]:
		for inset: float in [0.0, 0.3, 0.45, 0.7]:
			panel.place(Vector2(1152.0, 720.0), scale, 34.2, inset, 300.0)
			var corner := panel.drawn_at()
			equal(corner, (panel.position + Vector2(0.5, 0.5)).floor(), "the console is drawn from a whole pixel of the canvas")
			for index in 9:  # the cells of a page of nodes, 11 apart
				var cell := Rect2(Vector2(222.0 + index * 11.0, 16.0), Vector2(8.0, 8.0))
				var mark := panel.mark_drawn(cell)
				near(mark.size.y * scale, maxf(roundf(scale), 1.0), 0.001, "a stroke high")
				var left := (corner.x + cell.position.x) * scale
				var right := (corner.x + cell.end.x) * scale
				var bottom := (corner.y + cell.end.y) * scale
				if on_a_middle(left) or on_a_middle(right) or on_a_middle(bottom):
					continue
				compared += 1
				equal(covered((corner.x + mark.position.x) * scale, (corner.x + mark.end.x) * scale), covered(left, right),
					"the mark starts and ends on the cell's own pixels at %.4f, %.2f in, cell %d" % [scale, inset, index])
				var clear := covered(bottom, (corner.y + mark.position.y) * scale)
				near(clear[1] - clear[0], maxf(roundf(scale), 1.0), 0.001, "one stroke clear under the cell at %.4f" % scale)
	check(compared > 200, "most cells' edges are clear of a pixel's middle: %d" % compared)
	root.remove_child(panel)
	panel.free()


func test_one_reticle_is_one_block_and_a_reticle_that_leaves_takes_its_block_with_it() -> void:
	var feed := document("2026-01-01T00:00:30Z", {"nodes": []})
	feed["nodes"] = [{"name": "x86-5", "arch": "x86_64", "state": "idle", "cpus_total": 16, "cpus_alloc": 0}, {"name": "x86-4", "arch": "x86_64", "state": "idle", "cpus_total": 16, "cpus_alloc": 0}]
	var fleet := Fleet.parse(feed)
	var show := SolverShow.new()
	show.observe(fleet.solver, 0.0, fleet.hosts)
	show.update(0.05, 0.05)
	var console := seen([fleet.solver])
	console.aim(SolverConsole.target_rows(show.targets(0.05), null, fleet))
	var rows: Array = screen(console, "TGT")["pages"].back()["rows"]
	equal(rows.map(func(row: Dictionary) -> Array: return [row["kind"], row["id"], row["index"], row["count"], row["cpu"], row["jobs"]]), [["host", "x86-4", 0, 2, "0/16", "0"]], "a plan without planned workers: the hosts' reticle alone, one block")
	var revision := console.revision
	console.aim([] as Array[Dictionary])
	check(console.revision > revision and screen(console, "TGT")["pages"].back()["kind"] == "card", "the reticle gone: the screen is made again, without the block")


func test_a_changed_things_mark_is_a_line_under_it_inside_its_own_bounds() -> void:
	for unit: float in [1.0, 0.9, 0.72, 0.5]:
		var figure := Rect2(40.0, 20.0, 12.0, 9.0)
		var mark := SolverConsolePanel.mark_box(figure, unit)
		equal([mark.position.x, mark.size.x], [figure.position.x, figure.size.x], "as wide as the figure, under its own column")
		near(mark.size.y, unit, 0.001, "a stroke high")
		check(mark.position.y >= figure.end.y and mark.end.y <= figure.end.y + 2.0 * unit + 0.001 and not mark.intersects(figure), "just under the figure, never on its digits")
		var long := Rect2(60.0, 20.0, 27.5, 9.0)
		equal([SolverConsolePanel.mark_box(long, unit, SolverConsolePanel.mark_most("r1c2")).position.x, SolverConsolePanel.mark_box(long, unit, SolverConsolePanel.mark_most("r1c2")).size.x], [long.position.x, long.size.x],
			"a long figure's line reaches its last glyph")
		var row := SolverConsolePanel.mark_box(Rect2(3.0, 20.0, 98.0, 9.0), unit, SolverConsolePanel.mark_most("r1"))
		equal([row.position.x, row.size.x], [3.0, SolverConsolePanel.MARK_MOST], "under a whole row: a short line under the row's name, inside the screen")
	equal(["r0", "r12", "r0c1", "r3c2", "g2", "pt", "p4"].map(func(place: String) -> bool: return SolverConsolePanel.mark_most(place) < INF), [true, true, false, false, false, false, false],
		"only a whole row's line is cut short")
	var faces := SolverConsolePanel.new()
	faces.console = seen([plan()])
	for width: float in [0.85, 1.0, 0.7]:  # the face narrowed, as cut, and a narrower one
		SolverConsolePanel.narrow_override = width
		for figure: String in ["43.40", "63.74", "126>131", "7"]:
			var full := SolverConsolePanel.wide(figure)
			var under := faces.mark_drawn(Rect2(80.0 - full, 20.0, full, 9.0), SolverConsolePanel.mark_most("r0c2"))
			near(under.position.x, 80.0 - full, 0.5, "the line starts at the figure's first glyph")
			near(under.end.x, 80.0, 0.5, "and ends at its last, at %.2f of the face: %s" % [width, figure])
	SolverConsolePanel.narrow_override = -1.0
	faces.free()
	var letters := func(text: String) -> float: return text.length() * 4.0
	var layout: Dictionary = SolverConsolePanel.column_places([["", "ACT", "WRT", "NODES"], ["X86", "1", "1", "126>131"]], 95.0, letters, SolverConsolePanel.COLUMN_GAP)
	var rights: Array = Array(layout["rights"])
	for column in range(1, 3):
		check(rights[column + 1] - letters.call(["", "ACT", "WRT", "NODES"][column + 1]) - rights[column] >= SolverConsolePanel.COLUMN_GAP - 0.001, "the gap is kept between two columns")


func test_a_figure_is_never_a_negative_nothing() -> void:
	equal([SolverConsole.money(-0.0004), SolverConsole.money(-0.004), SolverConsole.money(0.0), SolverConsole.money(-1.5), SolverConsole.secs(-0.2), SolverConsole.counted("0.00", 0.5), SolverShow.value_text(-0.001, "$")],
		["$0.00", "$0.00", "$0.00", "$-1.50", "0S", "0.00", "$0"], "a spend a hair under nothing is nothing; a real negative stays")
	var console := seen([plan("a", {}, {"actual_per_hour": -0.0000001})])
	equal(cells(page(console, "MNY", "$/H"))[0][1], "0.00", "in a table's cell too")

## What a feed measures of a planner that does well, in round numbers.
static func measured(change: Dictionary = {}) -> Dictionary:
	var performance := {"window_secs": 3600,
		"wait": {"target_secs": 600.0, "p50_secs": 60.0, "p95_secs": 300.0, "jobs": 180, "history_secs": 21600, "history": [{"at": "a", "p95_secs": 200.0}, {"at": "b", "p95_secs": 400.0}, {"at": "c", "p95_secs": 300.0}]},
		"money": {"actual_per_hour": 40.0, "ceiling_per_hour": 100.0, "oracle_per_hour": 32.0},
		"fit": {"pools": [{"name": "workers", "busy": 4, "idle": 1, "short": 0}, {"name": "hosts/x86_64-linux", "busy": 6, "idle": 2, "short": 0}], "overruled": 3, "plans": 120},
		"solve": {"millis": 40.0, "limit_millis": 5000.0, "gap": 0.0, "age_secs": 12.0, "shares": {"optimal": 0.9, "limit": 0.0, "greedy": 0.1, "fallback": 0.0}, "beat_greedy": {"plans": 16, "differed": 3, "saved_per_hour": 1.5}}}
	for key in change:
		if change[key] == null:
			performance.erase(key)
		else:
			performance[key].merge(change[key], true)
	return performance


func test_every_measure_stands_well_badly_or_not_at_all_and_the_verdict_follows_the_worst() -> void:
	var idle_heavy := {"pools": [{"name": "workers", "busy": 1, "idle": 6, "short": 0}]}
	equal([SolverConsole.states(measured()), SolverConsole.verdict(measured())], [{"wait": "good", "money": "good", "fit": "good", "solve": "good"}, {"word": "WELL", "driver": "", "tone": "good"}])
	equal(SolverConsole.verdict(measured({"wait": {"p95_secs": 900.0}})), {"word": "SLOW", "driver": "WAIT", "tone": "bad"}, "jobs waited longer than the target")
	equal(SolverConsole.verdict(measured({"fit": {"pools": [{"name": "workers", "busy": 4, "idle": 0, "short": 2}]}})), {"word": "SLOW", "driver": "FIT", "tone": "bad"}, "a pool short of nodes")
	equal(SolverConsole.verdict(measured({"money": {"oracle_per_hour": 10.0}, "fit": idle_heavy})), {"word": "COSTLY", "driver": "MNY", "tone": "bad"}, "three quarters of the spend bought nothing and the idle nodes outnumber the ones at work")
	equal(SolverConsole.states(measured({"money": {"oracle_per_hour": 10.0}}))["money"], "good", "the same waste with the fleet mostly at work: a small fleet's spare node, not a fault")
	equal(SolverConsole.verdict(measured({"money": {"actual_per_hour": 120.0, "oracle_per_hour": 110.0}})), {"word": "COSTLY", "driver": "MNY", "tone": "bad"}, "over the ceiling")
	equal(SolverConsole.verdict(measured({"solve": {"millis": 5000.0}})), {"word": "STUCK", "driver": "SLV", "tone": "bad"}, "the solve took its whole limit")
	equal([SolverConsole.states(measured({"solve": {"shares": {"optimal": 0.9, "limit": 0.0, "greedy": 0.0, "fallback": 0.1}}}))["solve"], SolverConsole.states(measured({"solve": {"shares": {"optimal": 0.9, "limit": 0.1, "greedy": 0.0, "fallback": 0.0}}}))["solve"]], ["bad", "bad"],
		"a plan made without the solver, or one stopped at the time limit")
	equal([SolverConsole.states(measured({"solve": {"beat_greedy": {"plans": 16, "differed": 0}}}))["solve"], SolverConsole.states(measured({"solve": {"shares": {"optimal": 0.5, "limit": 0.0, "greedy": 0.5, "fallback": 0.0}, "beat_greedy": {"plans": 16, "differed": 0}}}))["solve"]], ["dim", "dim"],
		"a solver whose plans match the greedy ones is at no fault and earns nothing: not judged")
	equal(SolverConsole.verdict(measured({"wait": {"p95_secs": 900.0}, "money": {"oracle_per_hour": 10.0}, "fit": idle_heavy})), {"word": "SLOW", "driver": "WAIT", "tone": "bad"}, "slow comes before costly")
	var idle := {"wait": {"target_secs": 600.0, "jobs": 0, "p50_secs": 0.0, "p95_secs": 0.0}, "money": {"actual_per_hour": 7.0, "ceiling_per_hour": 100.0, "oracle_per_hour": 0.0},
		"fit": {"pools": [{"name": "workers", "busy": 0, "idle": 1, "short": 0}, {"name": "hosts/x86_64-linux", "busy": 0, "idle": 1, "short": 0}]}, "solve": {"millis": 5.0, "limit_millis": 5000.0}}
	equal([SolverConsole.states(idle), SolverConsole.verdict(idle)], [{"wait": "dim", "money": "dim", "fit": "good", "solve": "dim"}, {"word": "WELL", "driver": "", "tone": "good"}],
		"an idle fleet on its floor: nobody waited and no work was done, so the wait and the money are not judged, and nothing is red")
	equal([SolverConsole.states({"solve": {"millis": 5.0}}), SolverConsole.verdict({"solve": {"millis": 5.0}})], [{"wait": "dim", "money": "dim", "fit": "dim", "solve": "dim"}, {"word": "NO DATA", "driver": "", "tone": "dim"}],
		"the solver's own health alone is no verdict on its job")
	equal(SolverConsole.states({"money": {"actual_per_hour": 40.0, "ceiling_per_hour": 100.0}})["money"], "dim", "without the least that would have done the work the spend is not judged: never green for want of a number")
	equal(SolverConsole.states({"money": {"actual_per_hour": 40.0, "oracle_per_hour": 10.0}})["money"], "bad", "without the fit's counts: on the waste alone")
	equal(SolverConsole.states({"money": {"actual_per_hour": 10.0, "oracle_per_hour": 2.4}})["money"], "bad", "a small spend is judged like a large one: the share decides, the dollars beside it say how much")
	equal([SolverConsole.rate(7.6), SolverConsole.rate(0.01), SolverConsole.rate(9.96), SolverConsole.rate(88.0)], ["$7.6", "$0.0", "$10", "$88"])
	equal([SolverConsole.waste({"actual_per_hour": 40.0, "oracle_per_hour": 32.0}), SolverConsole.waste({"actual_per_hour": 40.0}), SolverConsole.waste({"actual_per_hour": 0.0, "oracle_per_hour": 0.0})], [0.2, -1.0, -1.0])


func test_the_performance_screen_shows_each_measure_and_says_no_data_where_the_feed_has_none() -> void:
	var console := seen([plan("a", {"performance": measured()})])
	equal([screen(console, "PRF")["pages"][0]["figure"], screen(console, "PRF")["pages"][0]["tone"]], ["WELL", "good"], "the card is the verdict")
	var bands: Array = page(console, "PRF", "WELL")["rows"]
	equal(bands.map(func(row: Dictionary) -> Array: return [row["name"], row["share"], row["mark"], row["text"], row["tone"]]),
		[["WAIT", 0.25, 0.05, "300S", "good"], ["MNY", 0.4, 0.32, "20% $8.0/H", "good"], ["FIT", 10.0 / 13.0, -1.0, "+3 -0", "good"], ["SLV", 0.008, -1.0, "3:13", "good"]],
		"the wait of twice its target with the median, the spend of its ceiling with what was needed, the nodes at work of all, the solve's time of its limit")
	equal(bands[0]["limit"], 0.5, "the target stands half way along the wait's band")
	var plot := page(console, "PRF", "WAIT P95 6H")
	equal([plot["series"][0]["values"], plot["level"], plot["last"]], [[200.0, 400.0, 300.0], 600.0, "300S"])
	equal(cells(page(console, "PRF", "$/H")), [["SPENT", "$40.00"], ["NEEDED", "$32.00"], ["CEILING", "$100"], ["WASTE", "20% $8.00"]])
	equal(page(console, "PRF", "OVERRULED 3")["rows"], [{"name": "WOR", "over": 1, "under": 0}, {"name": "X86", "over": 2, "under": 0}])
	var solves := page(console, "PRF", "SOLVES")
	equal([solves["parts"].map(func(part: Dictionary) -> Array: return [part["name"], part["share"]]), cells(solves)],
		[[["optimal", 0.9], ["limit", 0.0], ["greedy", 0.1], ["fallback", 0.0]], [["OWN:GREEDY", "3:13"], ["$ SAVED", "--"], ["TIME SAVED", "--"], ["AGE", "12S"]]])
	equal([solves["rows"].map(func(row: Dictionary) -> String: return row["tone"]), solves["budget"]], [["good", "", "", ""], -1.0],
		"the solver earned something: green; a feed that sums nothing up leaves both sums open, and a solve as it should be shows no milliseconds, no gap and no stroke")
	var summed := seen([plan("a", {"performance": measured({"solve": {"beat_greedy": {"plans": 16, "differed": 3, "saved_per_hour": 1.5, "saved": {"window_secs": 86400, "plans": 5400, "dollars": 12.43, "secs": 5520.0}}}})})])
	equal([cells(page(summed, "PRF", "SOLVES")).slice(1, 3), page(summed, "PRF", "SOLVES")["rows"].slice(1, 3).map(func(row: Dictionary) -> String: return row["tone"])],
		[[["$ SAVED", "$12.4"], ["TIME SAVED", "1H 32M"]], ["good", "good"]], "what the feed summed up of the solver's plans against the greedy ones")
	var nothing := seen([plan("a", {"performance": measured({"solve": {"beat_greedy": {"plans": 16, "differed": 0, "saved": {"dollars": 0.0, "secs": 0}}}})})])
	equal([cells(page(nothing, "PRF", "SOLVES")).slice(1, 3), page(nothing, "PRF", "SOLVES")["rows"][1]["tone"]], [[["$ SAVED", "$0.00"], ["TIME SAVED", "0S"]], ""], "a sum of nothing is said as nothing, in the plain ink")
	var near := page(seen([plan("a", {"performance": measured({"solve": {"millis": 3000.0, "gap": 0.023}})})]), "PRF", "SOLVES")
	equal([cells(near), near["rows"].map(func(row: Dictionary) -> String: return row["tone"]), near["budget"], near["budget_tone"]],
		[[["OWN:GREEDY", "3:13"], ["$ SAVED", "--"], ["TIME SAVED", "--"], ["GAP", "2.3%"]], ["good", "", "", "warn"], 0.6, "warn"],
		"a solve that took over half its limit and a plan over the proven bound: the gap in amber where the age stood, the milliseconds as the stroke, the share of the limit")
	var spent := page(seen([plan("a", {"performance": measured({"solve": {"millis": 5000.0}})})]), "PRF", "SOLVES")
	equal([cells(spent).slice(3), spent["rows"][3]["tone"], spent["budget"], spent["budget_tone"]], [[["MS", "5000/5000"]], "bad", 1.0, "bad"], "the whole limit and no gap: the milliseconds in red")
	equal([SolverConsole.sum(0.04), SolverConsole.sum(9.87), SolverConsole.sum(12.43), SolverConsole.sum(124.4), SolverConsole.sum(12430.0), SolverConsole.sum(-3.2), SolverConsole.sum(-0.001)], ["$0.04", "$9.87", "$12.4", "$124", "$12.4K", "-$3.20", "$0.00"])
	equal([SolverConsole.span(0.2), SolverConsole.span(45.0), SolverConsole.span(1920.0), SolverConsole.span(5520.0), SolverConsole.span(7200.0), SolverConsole.span(273600.0), SolverConsole.span(-90.0)], ["0S", "45S", "32M", "1H 32M", "2H", "3D 4H", "-2M"])
	equal([SolverConsole.solve_marks({"millis": 2400.0, "limit_millis": 5000.0, "gap": 0.0004}), SolverConsole.solve_marks({"millis": 40.0}), SolverConsole.solve_marks({})],
		[{"millis": "", "gap": ""}, {"millis": "", "gap": ""}, {"millis": "", "gap": ""}], "under half the limit, a gap that rounds to nothing, a solve without a limit, no figures at all: as they should be")
	var matched := seen([plan("a", {"performance": measured({"solve": {"beat_greedy": {"plans": 4, "differed": 0}}})})])
	equal([page(matched, "PRF", "WELL")["rows"][3]["text"], page(matched, "PRF", "WELL")["rows"][3]["tone"], cells(page(matched, "PRF", "SOLVES"))[0], page(matched, "PRF", "SOLVES")["rows"][0]["tone"]], ["0:4", "dim", ["OWN:GREEDY", "0:4"], ""],
		"every plan matched the greedy one: no fault, only nothing earned: the plain ink")
	var bad := seen([plan("a", {"performance": measured({"wait": {"p95_secs": 1500.0}, "money": {"actual_per_hour": 120.0}, "fit": {"pools": [{"name": "workers", "busy": 4, "idle": 0, "short": 2}]}, "solve": {"millis": 5000.0}})})])
	equal(page(bad, "PRF", "SLOW")["rows"].map(func(row: Dictionary) -> Array: return [row["text"], row["tone"]]), [["1500S", "bad"], ["73% $88/H", "bad"], ["+0 -2", "bad"], ["3:13", "bad"]], "every measure in the tone of how it stands")
	check(bad.performance_bad and not console.performance_bad, "the screen knows whether anything on it stands badly")
	equal([screen(bad, "PRF")["pages"][0]["tone"], cells(page(bad, "PRF", "$/H")).back(), page(bad, "PRF", "$/H")["rows"].back()["tone"]], ["bad", ["WASTE", "73% $88.00"], "bad"], "the card and the figures follow")
	equal(page(bad, "PRF", "OVERRULED 3")["rows"], [{"name": "WOR", "over": 0, "under": 2}])


func test_without_the_feeds_measures_the_performance_screen_shows_what_the_plan_itself_says_marked_as_worked_out() -> void:
	var console := SolverConsole.new()
	console.observe(plan("2026-01-01T00:00:30Z"), 0.0, Time.get_unix_time_from_datetime_string("2026-01-01T00:00:50Z"))
	var own := console.derived()
	equal(own.keys(), ["money", "fit", "solve"], "no wait: a plan does not say what jobs waited")
	equal(own["money"], {"actual_per_hour": 32.0, "ceiling_per_hour": 100.0}, "what the pools cost now, of the ceiling for all nodes; no least that would have done the work")
	equal(own["fit"]["pools"], [{"name": "workers", "busy": 2, "idle": 1, "short": 2}, {"name": "hosts/x86_64-linux", "busy": 5, "idle": 1, "short": 0}],
		"the nodes that hold work, the nodes the plan releases as idle, the nodes it adds while work waits as short")
	equal([own["solve"]["millis"], own["solve"]["age_secs"], own["solve"]["shares"], own["solve"].has("limit_millis"), own["solve"].has("gap")], [12.0, 20.0, {"optimal": 1.0, "limit": 0.0, "greedy": 0.0, "fallback": 0.0}, false, false],
		"the solve's time, the plan's age by the clock, the plans seen so far; no limit and no gap without the server's word")
	equal([screen(console, "PRF")["state"], screen(console, "PRF")["pages"][0]["figure"], screen(console, "PRF")["pages"][0]["tone"], console.performance_bad], ["", "NO DATA~", "dim", false],
		"lit; what the console worked out itself never drives the verdict: no data, marked, in the plain ink")
	equal(page(console, "PRF", "NO DATA")["rows"].map(func(row: Dictionary) -> Array: return [row["name"], row["share"], row["text"], row["tone"]]),
		[["WAIT", -1.0, "--", "dim"], ["MNY~", 0.32, "$32.00", "dim"], ["FIT~", 7.0 / 11.0, "+2 -2", "dim"], ["SLV~", -1.0, "12MS", "dim"]], "the wait is no data; the others are the plan's, marked, and never red or green")
	equal([cells(page(console, "PRF", "$/H~")), page(console, "PRF", "SHORT IDLE~")["rows"].size(), cells(page(console, "PRF", "SOLVES~"))], [[["SPENT", "$32.00"], ["CEILING", "$100"]], 2, [["$ SAVED", "--"], ["TIME SAVED", "--"], ["AGE", "20S"]]], "no waste without the least that would have done; no sums of its own making")
	var served := SolverConsole.new()
	served.observe(plan("a", {"solve": {"millis": 30.0, "time_limit_secs": 5.0, "gap": 0.02, "status": "feasible"}, "performance": {"money": {"actual_per_hour": 40.0, "ceiling_per_hour": 100.0, "oracle_per_hour": 32.0}}}), 0.0)
	equal(page(served, "PRF", "WELL")["rows"].map(func(row: Dictionary) -> Array: return [row["name"], row["text"], row["tone"]]), [["WAIT", "--", "dim"], ["MNY", "20% $8.0/H", "good"], ["FIT~", "+2 -2", "dim"], ["SLV~", "30MS", "dim"]],
		"the feed's measure takes the place of the worked-out one, part by part, and it alone is judged")
	equal(served.derived()["fit"]["pools"][0]["short"], 2, "a plan that adds nodes while work waits is shown as short, and judged by nothing")
	equal(cells(page(served, "PRF", "SOLVES~")), [["$ SAVED", "--"], ["TIME SAVED", "--"], ["GAP", "2.0%"]], "the server's word of the solve: its gap shows, its milliseconds are far under the limit")
	var nothing := SolverConsole.new()
	nothing.observe(plan("soon", {"pools": [], "types": [], "nodes": [], "actual_per_hour": 0.0, "planned_per_hour": 0.0, "ceiling_per_hour": null, "method": ""}), 0.0)
	equal([screen(nothing, "PRF")["state"], screen(nothing, "PRF")["pages"][0]["figure"], screen(nothing, "PRF")["pages"].size() >= 2], ["", "NO DATA", true], "truly nothing to go on: a lit card that says so, and the four measures without data")


func test_what_stands_badly_flashes_between_two_levels_and_is_steady_on_a_still_screen() -> void:
	var panel := SolverConsolePanel.new()
	panel.console = seen([plan("a", {"performance": measured({"wait": {"p95_secs": 1500.0}})})])
	var levels := []
	for beat in 6:
		panel.clock = 100.0 + (beat + 0.5) * SolverConsolePanel.BAD_BEAT
		levels.append(panel.flashing_low())
	equal(levels.slice(0, 4).count(true), 2, "full and low by turns, a beat each: %s" % [levels])
	check(levels[0] != levels[1] and levels[1] != levels[2], "every beat the other level")
	SolverConsolePanel.bad_low = true
	near(SolverConsolePanel.tone_ink("bad", Color.WHITE, false).a, SolverConsolePanel.BAD_LOW, 0.001, "the low level is a paler red, never gone")
	equal(SolverConsolePanel.tone_ink("good", Color.WHITE, false), SolverConsolePanel.GOOD_INK, "green is the same at both levels")
	SolverConsolePanel.bad_low = false
	equal(SolverConsolePanel.tone_ink("bad", Color.WHITE, false), SolverConsolePanel.BAD_INK)
	Calm.on = true
	var still := []
	for beat in 6:
		panel.clock = 100.0 + (beat + 0.5) * SolverConsolePanel.BAD_BEAT
		still.append(panel.flashing_low())
	Calm.on = false
	equal(still.count(true), 0, "a still screen: steady at full strength")
	panel.console = seen([plan("a", {"performance": measured()})])
	panel.clock = 100.0 + 1.5 * SolverConsolePanel.BAD_BEAT
	check(not panel.flashing_low(), "nothing stands badly: nothing flashes")
	panel.free()


func test_the_grid_shows_every_page_of_every_screen_as_large_as_the_window_allows() -> void:
	var panel := SolverConsolePanel.new()
	panel.grid = true
	panel.console = seen([plan("a"), plan("b", {"performance": measured(), "trace": {"gap": 0.5}})])
	panel.console.say("solver  plan  keep 2", "info")
	panel.place(Vector2(1152.0, 720.0), 1.0, 0.0, 0.0, 0.0)
	check(not panel.visible, "closed: nothing of it is there, and nothing of the view under it is taken")
	panel.open = true
	panel.place(Vector2(1152.0, 720.0), 1.0, 0.0, 0.0, 0.0)
	equal([panel.visible, panel.position, panel.size, panel.mouse_filter], [true, Vector2.ZERO, Vector2(1152.0, 720.0), Control.MOUSE_FILTER_STOP], "open: over the whole window, and a press anywhere is its own")
	var tiles := panel.grid_tiles()
	var pages := 0
	for row in panel.console.screens():
		pages += maxi(row["pages"].size(), 1)
	equal(tiles.size(), pages, "a tile for every page of every screen, a dark screen's one tile too")
	equal([tiles[0], tiles[1], tiles.back()["screen"]], [{"screen": 0, "page": 0}, {"screen": 0, "page": 1}, SolverConsole.LABELS.size() - 1], "in the screens' order, each screen's pages one after the other")
	for window: Vector2 in [Vector2(1152.0, 720.0), Vector2(1152.0, 648.0), Vector2(1600.0, 900.0), Vector2(900.0, 1200.0)]:
		var area := Rect2(Vector2(14.0, 14.0), window - Vector2(28.0, 28.0))
		var layout: Dictionary = SolverConsolePanel.grid_layout(tiles.size(), area)
		var cell: Vector2 = (SolverConsolePanel.SCREEN + Vector2(SolverConsolePanel.GAP, SolverConsolePanel.GAP)) * float(layout["zoom"])
		check(int(layout["columns"]) * int(layout["rows"]) >= tiles.size(), "room for every tile")
		var last: Vector2 = layout["origin"] + Vector2(int(layout["columns"]) * cell.x, int(layout["rows"]) * cell.y) - Vector2(SolverConsolePanel.GAP, SolverConsolePanel.GAP) * float(layout["zoom"])
		check(layout["origin"].x >= area.position.x - 1.0 and layout["origin"].y >= area.position.y - 1.0 and last.x <= area.end.x + 1.0 and last.y <= area.end.y + 1.0, "inside the window (%s): %s" % [window, layout])
		check(float(layout["zoom"]) > 1.0, "larger than on the block (%s): %.2f" % [window, layout["zoom"]])
	check(SolverConsolePanel.grid_layout(tiles.size(), Rect2(0.0, 0.0, 1600.0, 900.0))["zoom"] > SolverConsolePanel.grid_layout(tiles.size(), Rect2(0.0, 0.0, 1152.0, 648.0))["zoom"], "a larger window: larger tiles")
	equal(SolverConsolePanel.grid_layout(1, Rect2(0.0, 0.0, 4000.0, 4000.0))["zoom"], SolverConsolePanel.GRID_ZOOM, "never larger than the most")
	panel.console = null
	panel.place(Vector2(1152.0, 720.0), 1.0, 0.0, 0.0, 0.0)
	check(not panel.visible, "no plan: no grid")
	panel.free()


func test_a_press_on_the_console_opens_the_grid_and_a_press_or_escape_closes_it() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.solver_console = SolverConsolePanel.new()
	main.solver_grid = SolverConsolePanel.new()
	main.solver_grid.grid = true
	main.solver_console.pressed.connect(func() -> void: main.solver_grid.open = true)
	main.solver_grid.pressed.connect(func() -> void: main.solver_grid.open = false)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = false
	main.solver_console._gui_input(down)
	check(not main.solver_grid.open, "the button down alone opens nothing: the click is whole at its release")
	var other := InputEventMouseButton.new()
	other.button_index = MOUSE_BUTTON_WHEEL_UP
	other.pressed = true
	main.solver_console._gui_input(other)
	check(not main.solver_grid.open, "the wheel over the console opens nothing")
	main.solver_console._gui_input(press)
	check(main.solver_grid.open, "a press on the console opens the grid")
	main.solver_grid._gui_input(press)
	check(not main.solver_grid.open, "a press on the grid (anywhere: it covers the window) closes it")
	main.solver_console._gui_input(press)
	main._escape()
	check(not main.solver_grid.open, "escape closes it, before anything else")
	check(main.solver_console.mouse_filter == Control.MOUSE_FILTER_STOP and not main.solver_console.visible, "the console takes presses on its own rectangle only, and none while it is not shown")
	main.solver_console.free()
	main.solver_grid.free()
	main.free()

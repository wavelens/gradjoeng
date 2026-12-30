# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


## A feed whose planner keeps two nodes, releases one and adds two of another type.
static func feed(planned_at: String = "2026-01-01T00:00:00Z", rebalancing: bool = true) -> Dictionary:
	return {
		"polled_at": "2026-01-01T00:00:00Z",
		"solver": {"known": true, "planned_at": planned_at, "method": "exact", "objective": "cost", "mode": "observe",
			"types": [
				{"instance_type": "big.a", "existing": 3, "keep": 2 if rebalancing else 3, "add": 0, "release": 1 if rebalancing else 0, "held": 2},
				{"instance_type": "small.b", "existing": 0, "keep": 0, "add": 2 if rebalancing else 0, "release": 0, "held": 0},
			],
			"nodes": [
				{"worker_id": "w1", "instance_type": "big.a", "release": false, "ahead": false, "holds_work": true, "ready": true},
				{"worker_id": "w2", "instance_type": "big.a", "release": rebalancing, "ahead": false, "holds_work": false, "ready": true},
				{"worker_id": "w3", "instance_type": "big.a", "release": false, "ahead": false, "holds_work": true, "ready": true},
			]},
	}


func test_the_feed_parses_into_a_plan_and_a_feed_without_one_is_unknown() -> void:
	var solver := Fleet.parse(feed()).solver
	check(solver.known)
	equal(solver.adds(), 2)
	equal(solver.releases(), 1)
	check(solver.rebalances())
	equal(solver.nodes[1].worker_id, "w2")
	check(solver.nodes[1].release)
	check(not Fleet.parse({"polled_at": "x"}).solver.known)
	check(not Fleet.parse({"solver": {"known": false, "planned_at": "x"}}).solver.known)
	check(not Fleet.parse({"solver": "nonsense"}).solver.known)
	check(not Fleet.parse(feed("t", false)).solver.rebalances())


func test_a_new_plan_time_is_one_solve_and_the_same_plan_is_none() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 10.0)
	show.observe(Fleet.parse(feed("a")).solver, 15.0)
	equal(show.solves, 1)
	near(show.landed, 10.0)
	show.observe(Fleet.parse(feed("b")).solver, 40.0)
	equal(show.solves, 2)
	near(show.landed, 40.0)


func test_a_solve_lights_from_the_sun_outward_and_settles() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 100.0)
	near(show.flash(100.0, 0.0), 0.0)
	check(show.flash(100.2, 0.0) > 0.8, "the sun's end is lit at once")
	near(show.flash(100.2, 1.0), 0.0, 1e-4, "the rim waits for the sweep")
	check(show.flash(100.2 + SolverShow.SWEEP, 1.0) > 0.8)
	near(show.flash(100.0 + SolverShow.SETTLE + 0.1, 1.0), 0.0)
	var before := 1.0
	for step in 40:  # it only fades once lit, without a step
		var light := show.flash(100.2 + step * 0.06, 0.0)
		check(light <= before + 1e-6 and before - light < 0.12)
		before = light
	near(show.front(100.0), 0.0)
	near(show.front(100.0 + SolverShow.SWEEP), 1.0)
	near(show.front(100.0 + SolverShow.SWEEP + 0.1), -1.0)


func test_the_rings_close_as_a_plan_lands_and_drift_apart_while_the_next_is_awaited() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 100.0)
	near(show.drift(100.0), SolverShow.DRIFT)
	near(show.drift(100.0 + SolverShow.SWEEP), 0.0)
	check(show.drift(115.0) > 0.05 and show.drift(115.0) < SolverShow.DRIFT)
	near(show.drift(100.0 + SolverShow.SOLVE_EVERY), SolverShow.DRIFT)
	near(show.drift(500.0), SolverShow.DRIFT, 1e-4, "a late plan does not open them further")


func test_a_plan_that_keeps_everything_is_calm_and_one_that_rebalances_eases_in() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	for step in 60:
		show.update(0.1)
	near(show.presence, 1.0)
	near(show.rebalance, 0.0)
	near(show.strength(), SolverShow.CALM)
	check(show.ghosts.is_empty())
	near(show.marks["w2"].release, 0.0)
	show.observe(Fleet.parse(feed("b")).solver, 6.0)
	show.update(0.1)
	check(show.rebalance > 0.0 and show.rebalance < 0.2, "no jump")
	equal(show.ghosts.size(), 2)
	for step in 60:
		show.update(0.1)
	near(show.strength(), 1.0)
	near(show.marks["w2"].release, 1.0)
	near(show.marks["w1"].release, 0.0)
	near(show.ghosts["small.b#0"].alpha, 1.0)
	show.observe(Fleet.parse(feed("c", false)).solver, 20.0)
	for step in 60:
		show.update(0.1)
	check(show.ghosts.is_empty(), "the ghosts fade and leave")
	near(show.rebalance, 0.0)


func test_a_feed_that_loses_its_planner_fades_everything() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 0.0)
	for step in 60:
		show.update(0.1)
	check(show.any())
	show.observe(Fleet.parse({"polled_at": "x"}).solver, 10.0)
	for step in 60:
		show.update(0.1)
	check(not show.any())
	check(show.marks.is_empty() and show.ghosts.is_empty())


func test_ghosts_hover_in_the_widest_gaps_and_ease_to_a_new_place() -> void:
	var gaps := SolverShow.gaps_of([0.0, 1.0, 1.5])
	near(gaps[0].x, 1.5)
	near(gaps[0].y, TAU - 1.5)
	near(SolverShow.gaps_of([])[0].y, TAU)
	near(SolverShow.gaps_of([2.0])[0].y, TAU)
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 0.0)
	show.place([0.0, 1.0, 1.5], 40.0, Vector3.ZERO, 0.1)
	var first: SolverShow.Ghost = show.ghosts["small.b#0"]
	var middle := 1.5 + (TAU - 1.5) * 0.5
	near(first.position.x, cos(middle) * 40.0, 1e-3)
	near(first.position.y, SolverShow.GHOST_LIFT)
	var second: SolverShow.Ghost = show.ghosts["small.b#1"]
	check(second.position.distance_to(first.position) > 10.0, "two ghosts do not share a place")
	var was := first.position
	show.place([0.0, 3.0, 4.0], 40.0, Vector3.ZERO, 0.1)
	check(first.position.distance_to(was) > 0.0 and first.position.distance_to(was) < 40.0, "it eases, it does not jump")


func test_the_view_draws_the_solver_only_with_one() -> void:
	var view := WorldView.new()
	view.with_environment = false
	var world := World.new()
	view.ribbons.begin()
	view.glows.begin()
	view._solver(world)
	equal(view.ribbons._count, 0)
	var show := SolverShow.new()
	view.solver = show
	show.observe(Fleet.parse(feed("a", false)).solver, world.time)
	for step in 30:
		show.update(0.1)
	view._solver(world)
	check(view.ribbons._count >= 18, "the sun's rings are there without any worker")
	view.free()


## A feed shaped like a live planner's: eleven-digit plan time, workers by UUID, a plan that
## releases three and adds none.
static func live_feed() -> Dictionary:
	var nodes := []
	for index in 10:
		nodes.append({"worker_id": "01a2c000-0000-7000-8000-%012d" % index, "instance_type": "big.a" if index < 7 else "mid.b",
			"release": index in [0, 4, 9], "ahead": false, "holds_work": index % 3 == 1, "ready": true})
	return {"polled_at": "2026-01-01T00:00:00Z", "nodes": [], "jobs": [],
		"solver": {"planned_at": "2026-01-01T00:00:10.556772050", "mode": "observe", "provider": "advisory", "method": "exact",
			"objective": "cost", "ceiling_binds": false, "unplaced": 0, "add": 0, "release": 3, "ahead": 0, "changed": true,
			"actual_per_hour": 52.0342, "planned_per_hour": 41.7312, "known": true, "polled_at": "2026-01-01T00:00:12Z",
			"solves": 63, "solved_at": 1767225612.6, "error": "",
			"types": [{"instance_type": "big.a", "existing": 7, "keep": 5, "add": 0, "release": 2, "held": 3},
				{"instance_type": "mid.b", "existing": 3, "keep": 2, "add": 0, "release": 1, "held": 1}],
			"nodes": nodes}}


func test_a_live_shaped_feed_marks_its_workers_and_draws_on_them() -> void:
	var solver := Fleet.parse(live_feed()).solver
	check(solver.known and solver.rebalances())
	equal(solver.releases(), 3)
	equal(solver.adds(), 0)
	var world := World.new()
	var loads := {}
	for node in solver.nodes:
		loads[node.worker_id] = 20.0
	world.apply(Effects.WorkersConnected.new(loads))
	for step in 40:
		world.update(0.1)
	var show := SolverShow.new()
	show.observe(solver, world.time)
	for step in 40:
		show.update(0.1)
	equal(show.marks.size(), 10)
	near(show.marks["01a2c000-0000-7000-8000-000000000004"].release, 1.0)
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0.0, 120.0, 180.0)
	view.ribbons.begin()
	view.glows.begin()
	view._solver(world)
	check(view.ribbons._count > 18 + 10 * 2, "the home rings, the lattice and the released workers' rings are drawn")
	check(view.glows._count >= 3 * 6, "motes rise from each released worker")
	view.free()


func test_the_lines_keep_a_width_on_the_screen_from_far_away() -> void:
	near(WorldView.solver_line(10.0), WorldView.SOLVER_LINE)
	var far := WorldView.solver_line(240.0)
	check(far > WorldView.SOLVER_LINE * 3.0, "a far system's lines are widened")
	near(far / 240.0 / WorldView.SOLVER_PIXEL, WorldView.SOLVER_PIXELS, 1e-3, "to the least pixels")

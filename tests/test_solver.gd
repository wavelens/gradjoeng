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
	view.hub.begin()
	view.glows.begin()
	view._solver(world)
	equal(view.ribbons._count, 0)
	var show := SolverShow.new()
	view.solver = show
	show.observe(Fleet.parse(feed("a", false)).solver, world.time)
	for step in 30:
		show.update(0.1)
	view._solver(world)
	check(view.hub._count >= 2 * (12 + 12 + SolverShow.CLICKS), "the sun's rings and the dial are there without any worker, each line over its dark stroke")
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


func test_a_line_is_never_a_band_from_close_nor_a_hair_from_far() -> void:
	for distance in [1.0, 5.0, 20.0, 82.0, 240.0, 900.0]:
		var pixels: float = WorldView.solver_line(distance) / (WorldView.SOLVER_PIXEL * distance)
		check(pixels >= WorldView.SOLVER_PIXELS - 1e-4 and pixels <= WorldView.SOLVER_PIXELS_MOST + 1e-4, "%.1f px at %d" % [pixels, distance])


func test_every_segment_is_as_wide_as_each_end_is_far_from_the_eye() -> void:
	var view := WorldView.new()
	view.with_environment = false
	view.eye = Vector3(0.0, 0.0, 10.0)
	view._solver_line = WorldView.solver_line(200.0)
	view.ribbons.begin()
	view._solver_segment(Vector3(0.0, 0.0, 8.0), Vector3(0.0, 0.0, -400.0), Color.WHITE, Color.WHITE, view._solver_line * 50.0)
	var near_width: float = view.ribbons._buffer[2]
	var far_width: float = view.ribbons._buffer[6]
	var most := WorldView.SOLVER_LINES_MOST * WorldView.SOLVER_PIXELS_MOST
	check(near_width / (WorldView.SOLVER_PIXEL * 2.0) <= most + 1e-3, "two units from the eye it is still a few pixels, whatever was asked")
	check(far_width / (WorldView.SOLVER_PIXEL * 410.0) <= most + 1e-3)
	check(far_width > near_width * 20.0, "the far end is wider in the world so that it is as wide on the screen")
	view.free()


## A feed with work to place and both objectives' plans.
static func working_feed() -> Dictionary:
	var document := feed("w")
	var solver: Dictionary = document["solver"]
	solver["actual_per_hour"] = 20.0
	solver["planned_per_hour"] = 15.0
	solver["types"][0]["jobs"] = 2.0
	solver["types"][0]["price_per_hour"] = 6.0
	solver["types"][1]["jobs"] = 1.0
	solver["types"][1]["price_per_hour"] = 1.5
	solver["work"] = [{"architecture": "x86_64-linux", "cpus_milli": 1000, "memory_mb": 2048, "secs": 51.0, "jobs": 3}]
	solver["unplaced_work"] = [{"architecture": "aarch64-linux", "cpus_milli": 4000, "memory_mb": 1024, "secs": 100.0, "jobs": 1}]
	solver["other"] = {"objective": "time", "planned_per_hour": 30.0, "types": [
		{"instance_type": "big.a", "keep": 3, "add": 1, "release": 0, "jobs": 3.0}, {"instance_type": "small.b", "keep": 0, "add": 0, "release": 0, "jobs": 0.0}]}
	return document


func test_the_plan_carries_its_work_its_prices_and_the_other_objective() -> void:
	var solver := Fleet.parse(working_feed()).solver
	equal(solver.work.size(), 2)
	check(solver.work[0].placed and not solver.work[1].placed)
	near(solver.types[0].price, 6.0)
	near(solver.change(), 0.25)
	near(solver.disagreement(), 4.0 / 6.0, 1e-4, "four of the six nodes either plan would run differ")
	near(Fleet.parse(feed()).solver.disagreement(), 0.0, 1e-4, "no second plan, no distance")


func test_every_packet_is_a_job_of_the_plan_and_every_token_a_type() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(working_feed()).solver, 0.0)
	equal(show.packets.size(), 4)
	equal(show.jobs, 4)
	equal(show.tokens.size(), 2)
	near(show.tokens["big.a"].weight, 1.0)
	near(show.tokens["small.b"].weight, 0.25)
	var on_big := 0
	var unplaced := 0
	for packet in show.packets.values():
		if not packet.placed:
			unplaced += 1
			equal(packet.instance_type, "")
			near(packet.size, 1.0)
		elif packet.instance_type == "big.a":
			on_big += 1
	equal(unplaced, 1)
	equal(on_big, 2, "the types take the packets by their share of the placed jobs")
	var many := working_feed()
	many["solver"]["work"][0]["jobs"] = 500
	show.observe(Fleet.parse(many).solver, 1.0)
	for step in 10:
		show.update(0.1, 1.0 + step * 0.1)
	equal(show.packets.size(), SolverShow.PACKETS, "a flood shows the cap")
	equal(show.jobs, 501)


func test_the_rings_turn_in_clicks_all_the_time_faster_with_a_plan_that_changes_more() -> void:
	var calm := SolverShow.new()
	calm.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	var busy := SolverShow.new()
	var changing := working_feed()
	changing["solver"]["planned_per_hour"] = 2.0
	busy.observe(Fleet.parse(changing).solver, 0.0)
	for step in 100:
		calm.update(0.05, step * 0.05)
		busy.update(0.05, step * 0.05)
	check(calm.clicks >= 5 and busy.clicks > calm.clicks * 2)
	near(SolverShow.snap(0.0), 0.0)
	check(SolverShow.snap(0.7) > 1.0, "a click passes its mark")
	near(SolverShow.snap(1.0), 1.0)
	near(calm.turn(calm.clicked + SolverShow.CLICK), calm.clicks * TAU / SolverShow.CLICKS, 1e-4, "and stands on it")
	near(calm.turn(calm.clicked + SolverShow.CLICK + 0.3), calm.clicks * TAU / SolverShow.CLICKS, 1e-4, "still between clicks")
	near(busy.lean_at(100.0), SolverShow.LEAN, 1e-4, "plans far apart lean the second ring all the way")
	near(calm.lean_at(100.0), 0.0)


func test_the_reticle_goes_round_the_planned_nodes_and_jumps_to_one_that_changed() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	var seen := {}
	var time := 0.0
	for step in 120:
		time = step * 0.05
		show.update(0.05, time)
		seen[show.scan_id] = true
	equal(seen.size(), 3, "every planned node gets its turn")
	near(show.lock(show.scanned), 2.6)
	near(show.lock(show.scanned + SolverShow.LOCK), 1.0)
	equal(show.readout(show.scanned), 0)
	check(not show.decided(show.scanned + SolverShow.LOCK + 0.01))
	equal(show.readout(show.scanned + show.dwell_of(show.scan_id) - 0.05), SolverShow.READOUT)
	check(show.decided(show.scanned + show.dwell_of(show.scan_id) - 0.05))
	check(show.dwell_of("w1") > show.dwell_of("w2"), "longer on a node that holds work")
	show.observe(Fleet.parse(feed("b", true)).solver, time)  # w2 is now released
	equal(show.urgent, ["w2"])
	var now_on := show.scan_id
	for step in 60:
		time += 0.05
		show.update(0.05, time)
		if show.scan_id != now_on:
			break
	equal(show.scan_id, "w2", "the node whose word changed is next")


func test_on_a_still_screen_the_reticle_is_shut_on_a_node_and_stays_so() -> void:
	var states := func(show: SolverShow, now: float) -> Array:
		return show.targets(now).map(func(row: Dictionary) -> Array: return [row["id"], row["lock"], row["lit"], row["decided"], row["since"]])
	# switched on while the reticle is on a node, a moment into its closing in
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	var time := 0.0
	show.update(0.05, time)
	var on := show.scan_id
	check(not on.is_empty() and show.lock(time) > 1.0, "the reticle is on a node and still closing in")
	Calm.on = true
	show.update(0.05, time + 0.05)
	var held: Array = states.call(show, time + 0.05)
	equal([show.scan_id, show.lock(time + 0.05), show.readout(time + 0.05), show.decided(time + 0.05)], [on, 1.0, SolverShow.READOUT, true], "at once shut, every mark lit, on the node it was on")
	for step in 400:  # twenty seconds: several rounds of the reticle otherwise
		time += 0.05
		show.update(0.05, time)
		equal(states.call(show, time), held, "nothing of it goes by the clock")
	show.observe(Fleet.parse(feed("b", true)).solver, time)  # w2 is now released
	show.update(0.05, time + 0.05)
	equal([show.scan_id, show.lock(time + 0.05), show.readout(time + 0.05)], ["w2", 1.0, SolverShow.READOUT], "it steps to the node whose word changed, once, and is shut there")
	var moved: Array = states.call(show, time + 0.05)
	for step in 200:
		time += 0.05
		show.update(0.05, time)
		equal(states.call(show, time), moved)
	# started still: the same
	var still := SolverShow.new()
	still.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	still.update(0.05, 0.05)
	equal([still.scan_id, still.lock(0.05), still.readout(0.05)], ["w1", 1.0, SolverShow.READOUT], "from the start: on the first node, shut")
	still.update(0.05, 30.0)
	equal([still.scan_id, still.lock(30.0), still.readout(30.0)], ["w1", 1.0, SolverShow.READOUT])
	equal([SolverShow.still_on({}, ["x"] as Array[String], "w1"), SolverShow.still_on({"b": 1, "a": 1}, [] as Array[String], "gone"), SolverShow.still_on({"b": 1, "a": 1}, ["gone", "b"] as Array[String], "a")], ["", "a", "b"])
	Calm.on = false
	time += 0.05
	show.update(0.05, time)
	check(show.scan_since(time) < SolverShow.LOCK and show.lock(time) > 1.0, "switched off again, it goes on: to the next node, closing in")


func test_the_node_under_the_reticle_has_its_connections_and_no_other_node_has() -> void:
	var world := World.new()
	var loads := {}
	for index in 6:
		loads["n%d" % index] = 20.0
	world.apply(Effects.WorkersConnected.new(loads))
	for step in 40:
		world.update(0.1)
	var nodes := []
	for index in 6:
		nodes.append({"worker_id": "n%d" % index, "instance_type": "big.a", "release": false, "holds_work": false})
	var solver := Fleet.parse({"polled_at": "x", "solver": {"known": true, "planned_at": "p", "nodes": nodes,
		"types": [{"instance_type": "big.a", "existing": 6, "keep": 6, "add": 0, "release": 0, "price_per_hour": 1.0}]}}).solver
	var show := SolverShow.new()
	show.observe(solver, world.time)
	show.update(0.1, world.time)
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0.0, 120.0, 180.0)
	var vertices := []
	for id in show.marks:
		vertices.append({"id": id, "at": world.workers[id].position, "mark": show.marks[id], "weight": 1.0, "angle": 0.0})
	world.time = show.scanned + 0.01  # before it locks: no scan line, no readout yet
	view.ribbons.begin()
	view._solver_machine(world, vertices, 1.0, 1.0)
	var with_node: int = view.ribbons._count
	show.scan_id = "none"
	view.ribbons.begin()
	view._solver_machine(world, vertices, 1.0, 1.0)
	equal(with_node - view.ribbons._count, 8 + 1 + 4, "the brackets, the spoke to the sun and four chords to its neighbours")
	view.free()


func test_a_packet_stands_at_its_token_then_its_line_is_there_then_it_stands_at_the_node() -> void:
	check(SolverShow.waiting(0.1) and not SolverShow.linked(0.1) and not SolverShow.landed_at(0.1))
	check(SolverShow.linked(0.45) and SolverShow.landed_at(0.45) and SolverShow.waiting(0.45))
	check(not SolverShow.linked(0.6) and SolverShow.landed_at(0.6) and not SolverShow.waiting(0.6))
	check(not SolverShow.landed_at(0.9) and not SolverShow.waiting(0.9), "then gone until its next turn")
	var first := SolverShow.Packet.new()
	var second := SolverShow.Packet.new()
	second.index = 1
	check(absf(SolverShow.round_of(first, 3.0) - SolverShow.round_of(second, 3.0)) > 0.1, "the packets take turns")
	near(SolverShow.step(0.3), 0.5)
	near(SolverShow.step(0.0), 0.0)
	near(SolverShow.step(1.0), 1.0)


func test_few_lines_are_there_at_once_however_much_work() -> void:
	var many := working_feed()
	many["solver"]["work"][0]["jobs"] = 500
	var linked := 0
	var show := SolverShow.new()
	show.observe(Fleet.parse(many).solver, 0.0)
	for packet in show.packets.values():
		if SolverShow.linked(SolverShow.round_of(packet, 2.0)):
			linked += 1
	check(linked <= SolverShow.LINKS, "the rounds are staggered")
	equal(show.packets.size(), SolverShow.PACKETS)
	equal(show.hidden(), 4, "the rest of the work is counted in steps")
	show.observe(Fleet.parse(working_feed()).solver, 1.0)
	equal(show.hidden(), 0)
	equal(SolverShow.LINKS, 3)


func test_the_machine_draws_with_work_and_types() -> void:
	var solver := Fleet.parse(working_feed()).solver
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 20.0, "w2": 20.0, "w3": 20.0}))
	for step in 40:
		world.update(0.1)
	var show := SolverShow.new()
	show.observe(solver, world.time)
	for step in 40:
		show.update(0.1, world.time + step * 0.1)
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0.0, 120.0, 180.0)
	view.ribbons.begin()
	view.glows.begin()
	view._solver(world)
	var drawn: int = view.ribbons._count
	check(drawn > 12 + 12 + SolverShow.CLICKS + 8, "rings with lugs, the dial, a reticle")
	view.ribbons.begin()
	view._solver_machine(world, [], 1.0, 1.0)
	equal(view.ribbons._count, 0, "the machine without a worker in sight draws nothing")
	view.free()


## A plan that releases the two nodes of one type and adds two of another at `ratio` times its price.
static func replacing_feed(ratio: float, planned_at: String = "r") -> Dictionary:
	return {"polled_at": "x", "solver": {"known": true, "planned_at": planned_at,
		"types": [{"instance_type": "old.a", "existing": 2, "keep": 0, "add": 0, "release": 2, "held": 0, "jobs": 0.0, "price_per_hour": 2.0},
			{"instance_type": "new.b", "existing": 0, "keep": 0, "add": 2, "release": 0, "held": 0, "jobs": 1.0, "price_per_hour": 2.0 * ratio},
			{"instance_type": "stay.c", "existing": 1, "keep": 1, "add": 0, "release": 0, "held": 1, "jobs": 0.0, "price_per_hour": 9.0}],
		"nodes": [{"worker_id": "w1", "instance_type": "old.a", "release": true}, {"worker_id": "w2", "instance_type": "old.a", "release": true},
			{"worker_id": "w3", "instance_type": "stay.c", "release": false, "holds_work": true}]}}


func test_a_release_of_one_type_with_an_add_of_another_is_an_upgrade_or_a_downgrade_by_price() -> void:
	var up := Fleet.parse(replacing_feed(1.3)).solver.replacements()
	equal(up.size(), 1)
	equal([up[0]["from"], up[0]["to"], up[0]["steps"]], ["old.a", "new.b", 1])
	equal(Fleet.parse(replacing_feed(2.0)).solver.replacements()[0]["steps"], 2)
	equal(Fleet.parse(replacing_feed(4.0)).solver.replacements()[0]["steps"], 3)
	equal(Fleet.parse(replacing_feed(0.5)).solver.replacements()[0]["steps"], -2)
	equal(Fleet.parse(replacing_feed(0.2)).solver.replacements()[0]["steps"], -3)
	check(Fleet.parse(replacing_feed(1.0)).solver.replacements().is_empty(), "the same price is neither")
	check(Fleet.parse(feed("a", false)).solver.replacements().is_empty())
	var two := replacing_feed(2.0)
	two["solver"]["types"][2] = {"instance_type": "also.c", "existing": 1, "keep": 0, "add": 0, "release": 1, "price_per_hour": 1.0}
	two["solver"]["types"].append({"instance_type": "also.d", "existing": 0, "keep": 0, "add": 1, "release": 0, "price_per_hour": 5.0})
	check(Fleet.parse(two).solver.replacements().is_empty(), "two released types and two added: which replaces which is not the plan's to say")
	var unpriced := replacing_feed(2.0)
	unpriced["solver"]["types"][0]["price_per_hour"] = 0.0
	check(Fleet.parse(unpriced).solver.replacements().is_empty())


func test_the_show_marks_the_added_types_token_and_the_released_nodes_and_nothing_else() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(replacing_feed(2.0, "p1")).solver, 0.0)
	equal(show.tokens["new.b"].shift, 2)
	equal(show.tokens["old.a"].shift, 0)
	equal(show.tokens["stay.c"].shift, 0)
	equal(show.marks["w1"].shift, 2)
	equal(show.marks["w3"].shift, 0)
	show.observe(Fleet.parse(replacing_feed(0.5, "p2")).solver, 30.0)
	equal(show.tokens["new.b"].shift, -2)
	equal(show.marks["w2"].shift, -2)
	var grown := feed("p3", false)  # more nodes of a type than before, nothing released for it: no resize
	grown["solver"]["types"][0]["add"] = 2
	show.observe(Fleet.parse(grown).solver, 60.0)
	for token in show.tokens.values():
		equal(token.shift, 0)
	for mark in show.marks.values():
		equal(mark.shift, 0)


func test_no_part_of_the_planner_is_brighter_than_its_cap() -> void:
	near(WorldView._ink(Color.WHITE, 50.0).a, WorldView.SOLVER_FULL * WorldView.SOLVER_INK)
	near(WorldView._ink(Color.WHITE, -1.0).a, 0.0)
	check(WorldView.SOLVER_FULL * WorldView.SOLVER_INK <= 0.25)


func test_a_nodes_marks_are_centred_on_its_body_and_face_the_eye() -> void:
	var eye := Vector3(30.0, 120.0, 180.0)
	for at in [Vector3(40.0, 0.0, 0.0), Vector3(-25.0, 0.0, 31.0), Vector3(0.0, 0.0, -50.0), Vector3(12.0, 3.0, 44.0)]:
		var frame := WorldView.host_frame(at, eye)
		var toward: Vector3 = (at - eye).normalized()
		near(frame["right"].dot(toward), 0.0, 1e-4, "the frame faces the eye")
		near(frame["up"].dot(toward), 0.0, 1e-4)
		near(frame["right"].dot(frame["up"]), 0.0, 1e-4)
		var centre := Vector3.ZERO
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			centre += at + frame["right"] * corner.x * frame["half"] + frame["up"] * corner.y * frame["half"]
		check((centre / 4.0).distance_to(at) < 1e-3, "its corners are centred on the body")
		check(frame["half"] >= WorldView.WORKER_RADIUS * 2.0, "and it is wider than the body")
		var slot := WorldView.packet_slot(frame, at, 0)
		near((slot - at).dot(frame["right"]), 0.0, 1e-3, "a packet stands straight under the frame")
		check((slot - at).dot(frame["up"]) < -frame["half"], "outside it")
		check(WorldView.packet_slot(frame, at, 1).distance_to(slot) > frame["half"] * 0.3, "the next beside it")


func test_a_resize_is_marked_only_beside_a_released_worker_that_has_a_body() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(replacing_feed(2.0)).solver, 0.0)  # w1 and w2 are released for a type twice the price
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0.0, 120.0, 180.0)
	var world := World.new()
	view.ribbons.begin()
	view._solver_machine(world, [], 1.0, 1.0)
	equal(view.ribbons._count, 0, "no body in sight: no chevron, no token, anywhere")
	var here := Vector3(40.0, 0.0, 0.0)
	view.ribbons.begin()
	view._solver_machine(world, [{"id": "w1", "at": here, "mark": show.marks["w1"], "weight": 1.0, "angle": 0.0}], 1.0, 1.0)
	var count: int = view.ribbons._count
	check(count >= 4, "two chevrons of two strokes beside the one body")
	var reach: float = WorldView.host_frame(here, view.eye)["half"] * 3.0
	for index in count:
		var from := Vector3(view.ribbons._buffer[index * SpriteBatch.STRIDE], view.ribbons._buffer[index * SpriteBatch.STRIDE + 4], view.ribbons._buffer[index * SpriteBatch.STRIDE + 8])
		check(from.distance_to(here) <= reach, "every stroke is at the body")
	view.ribbons.begin()
	view._solver_machine(world, [{"id": "w3", "at": here, "mark": show.marks["w3"], "weight": 1.0, "angle": 0.0}], 1.0, 1.0)
	equal(view.ribbons._count, 0, "a worker the plan keeps wears nothing")
	view.free()


func test_the_home_rings_are_centred_on_the_sun_and_inside_the_first_lane() -> void:
	var centre := World.server_position()
	var face := WorldView.dial_frame(centre, centre + Vector3(30, 40, 90))
	equal(face["normal"], Vector3.UP, "the dial lies in the plane of the orbits unless it is asked to face the eye")
	for index in WorldView.SOLVER_RINGS.size():
		var radius: float = World.SUN_RADIUS * WorldView.SOLVER_RINGS[index]
		var middle := Vector3.ZERO
		for side in 6:
			var point := WorldView.home_point(centre, side * TAU / 6.0 + 0.3, radius, face)
			near(point.distance_to(centre), radius, 1e-3)
			middle += point / 6.0
		check(middle.distance_to(centre) < 1e-3, "the ring's middle is the sun's centre")
		check(radius * cos(PI / 6.0) > World.SUN_RADIUS * 1.05, "its flats clear the sun's disc")
	equal(WorldView.SOLVER_RINGS.size(), SolverShow.RINGS, "three rings")
	var order := [SolverShow.NODES, SolverShow.MONEY, SolverShow.TIME]
	for index in range(1, order.size()):
		check(WorldView.SOLVER_RINGS[order[index - 1]] <= WorldView.SOLVER_RINGS[order[index]] * cos(PI / 6.0) * 1.03, "from the sun outward the nodes', the money's, the time's: each ring's corners reach the flats of the next and no further, one inside the other at rest")
		check(WorldView.SOLVER_RINGS[order[index - 1]] < WorldView.SOLVER_RINGS[order[index]] * 0.92, "and their sides stand clear of each other")
	var widest: float = WorldView.SOLVER_RINGS[SolverShow.TIME]
	check(widest * (1.0 + WorldView.SOLVER_APART) < widest * WorldView.SOLVER_DIAL, "the time's ring stays inside the dial when it stands off all the way")
	check(WorldView.SOLVER_PIN_DRIVEN[1] < WorldView.SOLVER_DIAL * 1.06 and WorldView.SOLVER_PIN[1] <= WorldView.SOLVER_DIAL, "the pins stay within the dial's marks")
	var outermost: float = World.SUN_RADIUS * widest * WorldView.SOLVER_DIAL * WorldView.SOLVER_CEILING
	check(World.EVAL_ORBIT - outermost >= 1.0, "the dial's outermost part, the ceiling's ring, is nearer the sun than the evaluations' first lane whichever way it faces: %.1f" % (World.EVAL_ORBIT - outermost))


func test_the_dial_lies_in_the_orbits_plane_from_every_camera_and_its_rings_lie_in_it_at_rest() -> void:
	var centre := World.server_position()
	for offset in [Vector3(0, 0, 120), Vector3(0, 60, 104), Vector3(0, 150, 0), Vector3(90, 30, -70), Vector3(3, 2, 14)]:
		var face := WorldView.dial_frame(centre, centre + offset)
		equal([face["right"], face["up"], face["normal"]], [Vector3.RIGHT, Vector3.BACK, Vector3.UP], "the same plane from %s" % offset)
		near(WorldView.home_point(centre, 1.3, 8.0, face).y, centre.y, 1e-5, "every point of a ring is in the plane of the orbits")
	var world := World.new()
	var far := feed("a", false)
	far["solver"]["actual_per_hour"] = 10.0
	far["solver"]["planned_per_hour"] = 10.0
	far["solver"]["other"] = {"objective": "time", "planned_per_hour": 40.0, "types": [{"instance_type": "big.a", "keep": 0, "add": 9, "release": 3}]}
	var show := SolverShow.new()
	show.observe(Fleet.parse(far).solver, 0.0)
	for frame in 40:
		show.update(0.1, frame * 0.1)
	world.time = 4.0  # drawn when the show was run to: the last click is over
	check(show.lean_at(4.0) > 0.0, "the two plans stand apart")
	check(not show.open, "the solve is over and the plan keeps the fleet: the rings are shut")
	var view := WorldView.new()
	view._ready()
	view.solver = show
	check(not view.dial_facing, "in the plane unless asked")
	for offset in [Vector3(0, 1, 120), Vector3(80, 90, -20)]:
		view.draw(world, centre + offset)
		check(view.hub._count > 0, "the dial is drawn")
		var widest := 0.0
		for index in view.hub._count:
			var from := Vector3(view.hub._buffer[index * SpriteBatch.STRIDE], view.hub._buffer[index * SpriteBatch.STRIDE + 4], view.hub._buffer[index * SpriteBatch.STRIDE + 8])
			var to := Vector3(view.hub._buffer[index * SpriteBatch.STRIDE + 1], view.hub._buffer[index * SpriteBatch.STRIDE + 5], view.hub._buffer[index * SpriteBatch.STRIDE + 9])
			near(from.y, centre.y, 1e-3, "every stroke of the three rings and the dial starts in the orbits' plane, the plans standing apart or not")
			near(to.y, centre.y, 1e-3, "and ends in it: at rest no ring tips against the other")
			widest = maxf(widest, from.distance_to(centre))
		check(widest > World.SUN_RADIUS * WorldView.SOLVER_RINGS[SolverShow.TIME], "the outermost stroke is the dial's")
	view.free()


func test_the_dial_faces_the_eye_from_every_side_when_asked_to() -> void:
	var centre := World.server_position()
	var eyes := [Vector3(0, 0, 120), Vector3(0, 0.5, 120), Vector3(0, 60, 104), Vector3(0, 104, 60), Vector3(0, 150, 0.01), Vector3(0, 150, 0), Vector3(0, -150, 0),
		Vector3(90, 30, -70), Vector3(-200, 5, 3), Vector3(3, 2, 14)]
	for offset in eyes:
		var eye: Vector3 = centre + offset
		var face := WorldView.dial_frame(centre, eye, true)
		var normal: Vector3 = face["normal"]
		near(normal.dot((eye - centre).normalized()), 1.0, 1e-4, "the dial's normal points at the eye from %s" % offset)
		near(absf(face["right"].dot(face["up"])) + absf(face["right"].dot(normal)) + absf(face["up"].dot(normal)), 0.0, 1e-4, "a square frame")
		near(face["right"].length() * face["up"].length(), 1.0, 1e-4)
		near(face["right"].y, 0.0, 1e-4, "its right is level: the rings turn about the line of sight and nothing else")
		for side in 6:
			var point := WorldView.home_point(centre, side * TAU / 6.0, 8.0, face)
			near((point - centre).dot(normal), 0.0, 1e-3, "every corner is in the plane that faces the eye")
			near(point.distance_to(eye), sqrt(offset.length_squared() + 64.0), 1e-2, "and as far from the eye as every other: a regular hexagon on the screen")
	var world := World.new()
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	for frame in 40:
		show.update(0.1, frame * 0.1)
	world.time = 4.0  # drawn when the show was run to: the last click is over
	var view := WorldView.new()
	view._ready()
	view.solver = show
	view.dial_facing = true
	for offset in [Vector3(0, 1, 120), Vector3(80, 90, -20)]:
		var eye: Vector3 = centre + offset
		var normal: Vector3 = (eye - centre).normalized()
		view.draw(world, eye)
		check(view.hub._count > 0, "the dial is drawn")
		var most := World.SUN_RADIUS * WorldView.SOLVER_RINGS[SolverShow.TIME] * WorldView.SOLVER_DIAL * 1.06 + 0.01
		for index in view.hub._count:
			var from := Vector3(view.hub._buffer[index * SpriteBatch.STRIDE], view.hub._buffer[index * SpriteBatch.STRIDE + 4], view.hub._buffer[index * SpriteBatch.STRIDE + 8])
			near((from - centre).dot(normal), 0.0, 1e-2, "at rest every stroke of the rings and the dial starts in the plane facing the eye at %s" % offset)
			check(from.distance_to(centre) <= most, "and within the dial")
	view.free()


func test_nothing_of_the_planner_is_drawn_on_a_worker_that_is_still_at_the_sun() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 20.0, "w2": 20.0, "w3": 20.0}))
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a", true)).solver, world.time)  # the workers have not left the sun yet
	for step in 20:
		show.update(0.1, world.time)
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0.0, 120.0, 180.0)
	var at_sun := true
	for worker in world.workers.values():
		at_sun = at_sun and worker.position.distance_to(World.server_position()) < World.SUN_RADIUS * 3.0
	if at_sun:
		view.ribbons.begin()
		view.glows.begin()
		view.hub.begin()
		view._solver(world)
		equal(view.ribbons._count, 0, "no reticle, no lattice, no release ring on the sun")
		check(view.hub._count > 0, "the rings are there")
	view.free()


## A feed whose plan also counts the hosts of a farm in two pools: six x86 hosts (the first
## three run a job) and two arm hosts (both run one); `release` of the x86 pool and `add` of
## the arm pool are the plan's.
static func pool_feed(release: int = 0, add: int = 0, planned_at: String = "p", acting: bool = false) -> Dictionary:
	var document := feed(planned_at, false)
	var nodes := []
	for index in 6:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "allocated" if index < 3 else "idle", "cpus_total": 16, "jobs": ["j%d" % index] if index < 3 else []})
	for index in 2:
		nodes.append({"name": "arm-%d" % index, "arch": "aarch64", "partition": "arm", "state": "allocated", "cpus_total": 16, "jobs": ["a%d" % index]})
	document["nodes"] = nodes
	document["solver"]["actual_per_hour"] = 12.0
	document["solver"]["planned_per_hour"] = 12.0
	document["solver"]["pools"] = [
		{"name": "workers", "nodes_now": 3, "nodes_planned": 3, "add": 0, "release": 0, "actual_per_hour": 12.0, "planned_per_hour": 12.0},
		{"name": "farm/x86_64-linux", "architecture": "x86_64-linux", "instance_type": "mid.x", "queued": 0, "running": 3, "nodes_now": 6, "nodes_planned": 6 - release, "add": 0, "release": release, "actual_per_hour": 6.0, "planned_per_hour": 6.0 - release, "acting": acting, "wrote": acting},
		{"name": "farm/aarch64-linux", "architecture": "aarch64-linux", "instance_type": "mid.a", "queued": add, "running": 2, "nodes_now": 2, "nodes_planned": 2 + add, "add": add, "release": 0, "actual_per_hour": 2.0, "planned_per_hour": 2.0 + add, "acting": acting},
		{"queued": 3}, "no row",
	]
	return document


func test_the_plans_pools_parse_and_a_pool_of_hosts_is_told_from_the_workers() -> void:
	var solver := Fleet.parse(pool_feed(2, 1)).solver
	equal(solver.pools.size(), 3, "a row without a name is no pool")
	check(not solver.pools[0].of_hosts(), "the workers' pool is the plan's own nodes")
	equal(solver.host_pools().size(), 2)
	var x86 := solver.pools[1]
	equal([x86.nodes_now, x86.nodes_planned, x86.release, x86.add, x86.instance_type], [6, 4, 2, 0, "mid.x"])
	check(x86.holds("x86_64") and x86.holds("x86_64-linux") and not x86.holds("aarch64") and not x86.holds(""))
	check(not solver.pools[0].holds("x86_64"))
	check(solver.rebalances(), "a pool of hosts that shrinks or grows is a change of the fleet")
	check(not Fleet.parse(pool_feed()).solver.rebalances())
	near(Fleet.parse(pool_feed(3, 0)).solver.change(), 3.0 / 20.0, 1e-4, "the spend the plan moves counts the pools of hosts")
	equal(Fleet.parse(feed()).solver.pools.size(), 0, "a feed without pools has none")


func test_a_pools_resize_is_its_step_up_or_down_and_nothing_when_it_keeps_its_nodes() -> void:
	var pool := Solver.Pool.new()
	pool.architecture = "x86_64-linux"
	pool.nodes_now = 8
	equal(pool.resize(), 0, "a pool the plan keeps is no resize")
	pool.release = 1
	equal(pool.resize(), -1)
	pool.release = 4
	equal(pool.resize(), -2)
	pool.release = 8
	equal(pool.resize(), -3)
	pool.release = 0
	pool.add = 1
	equal(pool.resize(), 1)
	pool.add = 20
	equal(pool.resize(), 3)
	pool.release = 2
	equal(pool.resize(), 0, "a pool that adds and releases at once has no one direction")
	pool.nodes_now = 0
	pool.release = 0
	equal(pool.resize(), 3, "nodes for a pool without any")


func test_the_hosts_a_release_would_take_are_free_ones_last_numbered_first_and_never_a_busy_one() -> void:
	var fleet := Fleet.parse(pool_feed(2, 0))
	var x86 := fleet.solver.pools[1]
	equal(Solver.released_hosts(x86, fleet.hosts), ["x86-5", "x86-4"] as Array[String])
	x86.release = 5
	equal(Solver.released_hosts(x86, fleet.hosts), ["x86-5", "x86-4", "x86-3"] as Array[String], "the three without a job, never one that runs a job")
	var arm := fleet.solver.pools[2]
	arm.release = 2
	equal(Solver.released_hosts(arm, fleet.hosts), [] as Array[String], "both arm hosts run a job")


func test_every_host_of_a_pool_is_a_planned_node_and_the_workers_marks_are_as_before() -> void:
	var show := SolverShow.new()
	var fleet := Fleet.parse(pool_feed())
	show.observe(fleet.solver, 1.0, fleet.hosts)
	equal(show.marks.size(), 3, "the workers' marks are the plan's nodes, as without pools")
	equal(show.host_marks.size(), 8)
	var mark: SolverShow.Mark = show.host_marks[SolverShow.HOST + "x86-1"]
	equal([mark.host, mark.pool, mark.instance_type, mark.wants_holds, mark.wants_release, mark.shift], ["x86-1", "farm/x86_64-linux", "mid.x", true, false, 0])
	check(not show.host_marks[SolverShow.HOST + "x86-4"].wants_holds)
	check(show.host_ghosts.is_empty() and show.ghosts.is_empty())
	for id in show.host_marks:
		equal(show.host_marks[id].shift, 0, "a pool the plan keeps: no host wears a step, whatever comes or goes by itself")
	var plain := SolverShow.new()
	plain.observe(Fleet.parse(feed("p", false)).solver, 1.0, fleet.hosts)
	check(plain.host_marks.is_empty(), "a plan without pools marks no host")
	show.observe(Solver.new(), 2.0, fleet.hosts)
	for id in show.host_marks:
		check(not show.host_marks[id].planned)
	show.update(5.0, 7.0)
	check(show.host_marks.is_empty() and show.host_scan_id.is_empty(), "nothing stays on the hosts once the planner is gone")


func test_a_pool_that_shrinks_marks_the_hosts_it_would_take_with_the_step_down() -> void:
	var show := SolverShow.new()
	var fleet := Fleet.parse(pool_feed(2, 0))
	show.observe(fleet.solver, 1.0, fleet.hosts)
	var taken := []
	for id in show.host_marks:
		var mark: SolverShow.Mark = show.host_marks[id]
		if mark.wants_release:
			taken.append(mark.host)
			equal(mark.shift, -2, "two of six: two steps down")
		else:
			equal(mark.shift, 0)
	taken.sort()
	equal(taken, ["x86-4", "x86-5"])
	check(show.host_ghosts.is_empty())
	near(show.host_strength("farm/x86_64-linux", 0.7), 0.7, 1e-4, "a plan that is advice only shows dimmer")
	fleet = Fleet.parse(pool_feed(2, 0, "q", true))
	show.observe(fleet.solver, 2.0, fleet.hosts)
	near(show.host_strength("farm/x86_64-linux", 0.7), 1.0, 1e-4, "whole once the server sets the autoscaler by the plan")
	fleet = Fleet.parse(pool_feed(0, 0, "r"))
	show.observe(fleet.solver, 3.0, fleet.hosts)
	for id in show.host_marks:
		check(not show.host_marks[id].wants_release and show.host_marks[id].shift == 0, "a plan that keeps the pool undoes it")


func test_a_pool_that_grows_has_a_ghost_per_added_node_beside_its_hosts_with_the_step_up() -> void:
	var show := SolverShow.new()
	var fleet := Fleet.parse(pool_feed(0, 2))
	show.observe(fleet.solver, 1.0, fleet.hosts)
	equal(show.host_ghosts.size(), 2)
	check(show.ghosts.is_empty(), "they are not the workers' ghosts")
	var spots := {"farm/aarch64-linux": [Vector3(30, 0, 0), Vector3(34, 0, 0)]}
	show.place_hosts(spots, 40.0, Vector3.ZERO, 0.1)
	for key in show.host_ghosts:
		var ghost: SolverShow.Ghost = show.host_ghosts[key]
		equal([ghost.pool, ghost.shift, ghost.instance_type], ["farm/aarch64-linux", 3, "mid.a"])
		check(ghost.placed)
		near(Vector2(ghost.position.x - 32.0, ghost.position.z).length(), 2.0 + SolverShow.HOST_GHOST_OUT, 1e-3, "outside the pool's hosts, round their middle")
		near(ghost.position.y, SolverShow.GHOST_LIFT)
	fleet = Fleet.parse(pool_feed(0, 40, "q"))
	show.observe(fleet.solver, 2.0, fleet.hosts)
	equal(show.host_ghosts.size(), SolverShow.HOST_GHOSTS, "a pool shows so many ghosts at most")
	fleet = Fleet.parse(pool_feed(0, 0, "r"))
	show.observe(fleet.solver, 3.0, fleet.hosts)
	show.update(5.0, 8.0)
	check(show.host_ghosts.is_empty())
	var lone := SolverShow.new()
	lone.observe(Fleet.parse(pool_feed(0, 1)).solver, 1.0, [])
	lone.place_hosts({}, 40.0, Vector3.ZERO, 0.1)
	near(Vector2(lone.host_ghosts.values()[0].position.x, lone.host_ghosts.values()[0].position.z).length(), 48.0, 1e-3, "a pool without a host in sight: outside the workers' ring")


func test_the_second_reticle_goes_round_the_hosts_in_order_and_out_of_turn_to_one_whose_release_changed() -> void:
	var show := SolverShow.new()
	var fleet := Fleet.parse(pool_feed())
	show.observe(fleet.solver, 0.0, fleet.hosts)
	show.update(0.1, 0.1)
	var worker_scan := show.scan_id
	check(show.marks.has(worker_scan), "the workers' reticle goes its own round")
	equal(show.host_scan_id, SolverShow.HOST + "arm-0")
	show.update(0.1, 0.2)
	equal(show.host_scan_id, SolverShow.HOST + "arm-0", "it stays for its time")
	show.update(0.1, 0.2 + SolverShow.HOST_DWELL)
	equal(show.host_scan_id, SolverShow.HOST + "arm-1")
	fleet = Fleet.parse(pool_feed(1, 0, "q"))
	show.observe(fleet.solver, 2.0, fleet.hosts)
	show.update(0.1, 0.3 + 2.0 * SolverShow.HOST_DWELL)
	equal(show.host_scan_id, SolverShow.HOST + "x86-5", "out of turn to the host the plan would now release")
	near(show.host_dwell_of(show.host_scan_id), SolverShow.HOST_DWELL_LONG)
	equal(SolverShow.readout_since(0.0, SolverShow.HOST_DWELL), 0)
	equal(SolverShow.readout_since(SolverShow.HOST_DWELL, SolverShow.HOST_DWELL), SolverShow.READOUT)
	near(SolverShow.lock_since(SolverShow.LOCK), 1.0)
	check(SolverShow.lock_since(0.0) > 2.0, "wide as it arrives")


func test_the_hosts_that_share_a_ring_round_their_worker_are_one_ring_of_the_lattice() -> void:
	var a := FleetMoons.Moon.new()
	a.parent = "w1"
	a.shell = 0
	var b := FleetMoons.Moon.new()
	b.parent = "w1"
	b.shell = 0
	b.shell_slot = 1
	var outer := FleetMoons.Moon.new()
	outer.parent = "w1"
	outer.shell = 1
	var other := FleetMoons.Moon.new()
	other.parent = "w2"
	equal(SolverShow.ring_of(a), SolverShow.ring_of(b), "two hosts on one shell of a worker's orbit")
	check(SolverShow.ring_of(a) != SolverShow.ring_of(outer), "the next shell out is its own ring")
	check(SolverShow.ring_of(a) != SolverShow.ring_of(other), "another worker's hosts are another ring")
	var free := FleetMoons.Moon.new()
	free.ring = 1
	var beside := FleetMoons.Moon.new()
	beside.ring = 1
	var inner := FleetMoons.Moon.new()
	inner.ring = 0
	equal(SolverShow.ring_of(free), SolverShow.ring_of(beside), "hosts without a worker: their pool's ring round the sun")
	check(SolverShow.ring_of(free) != SolverShow.ring_of(inner) and SolverShow.ring_of(free) != SolverShow.ring_of(a))


func test_a_pools_ghosts_stand_just_outside_the_rings_of_its_hosts_round_their_workers() -> void:
	var hosts := [
		["farm/aarch64-linux", "w2", Vector3(40, 0, 0), Vector3(48, 1, 0)],
		["farm/aarch64-linux", "w1", Vector3(-40, 0, 0), Vector3(-40, 0, 6)],
		["farm/aarch64-linux", "w1", Vector3(-40, 0, 0), Vector3(-50, 2, 0)],
		["farm/aarch64-linux", "", Vector3.ZERO, Vector3(0, 0, 26)],
		["farm/x86_64-linux", "w3", Vector3(0, 0, 40), Vector3(0, 0, 49)],
	]
	var families := SolverShow.families_of(hosts)
	equal(families.keys(), ["farm/aarch64-linux", "farm/x86_64-linux"])
	equal(families["farm/aarch64-linux"], [{"centre": Vector3(-40, 0, 0), "reach": 10.0}, {"centre": Vector3(40, 0, 0), "reach": 8.0}], "a ring per worker, in the order of their ids, as far out as its farthest host; a host that orbits none is in no ring")
	equal(SolverShow.families_of([]), {})
	var show := SolverShow.new()
	var fleet := Fleet.parse(pool_feed(0, 5))
	show.observe(fleet.solver, 1.0, fleet.hosts)
	equal(show.host_ghosts.size(), 5)
	show.place_hosts({"farm/aarch64-linux": [Vector3(48, 1, 0), Vector3(-40, 0, 6), Vector3(-50, 2, 0)]}, 40.0, Vector3.ZERO, 0.1, families)
	var beside := [0, 0]
	var seen := {}
	for ghost in show.host_ghosts.values():
		var family: int = ghost.index % 2
		var ring: Dictionary = families["farm/aarch64-linux"][family]
		beside[family] += 1
		near(Vector2(ghost.position.x - ring["centre"].x, ghost.position.z - ring["centre"].z).length(), ring["reach"] + SolverShow.HOST_GHOST_OUT, 1e-3, "just outside the ring of the worker it would join")
		near(ghost.position.y, SolverShow.GHOST_LIFT)
		seen[ghost.position.snappedf(0.01)] = true
	equal(beside, [3, 2], "the ghosts take the families in turn")
	equal(seen.size(), 5, "no two in one place")


static func strokes(view: WorldView) -> Array:
	var result := []
	for index in view.hub._count:
		result.append([Vector3(view.hub._buffer[index * SpriteBatch.STRIDE], view.hub._buffer[index * SpriteBatch.STRIDE + 4], view.hub._buffer[index * SpriteBatch.STRIDE + 8]),
			Vector3(view.hub._buffer[index * SpriteBatch.STRIDE + 1], view.hub._buffer[index * SpriteBatch.STRIDE + 5], view.hub._buffer[index * SpriteBatch.STRIDE + 9])])
	return result


func test_a_plan_parses_its_horizons_and_says_how_much_each_quantity_is_in_play() -> void:
	var plan := feed("a", false)
	var solver := Fleet.parse(plan).solver
	near(solver.horizon_secs, -1.0)
	near(solver.time_at_stake(), -1.0, 1e-6, "a feed without horizons says nothing of the time")
	near(solver.moved(), 0.0, 1e-6, "a plan that keeps the fleet moves none of it")
	plan["solver"]["horizon_secs"] = 150.0
	plan["solver"]["other"] = {"objective": "time", "planned_per_hour": 1.0, "horizon_secs": 600.0, "types": []}
	solver = Fleet.parse(plan).solver
	near(solver.horizon_secs, 150.0)
	near(solver.other_horizon_secs, 600.0)
	near(solver.time_at_stake(), 0.75, 1e-6, "a plan that takes a quarter of the other's time")
	plan["solver"]["horizon_secs"] = 2400.0
	near(Fleet.parse(plan).solver.time_at_stake(), 0.75, 1e-6, "or four times: the same either way")
	plan["solver"]["horizon_secs"] = 600.0
	near(Fleet.parse(plan).solver.time_at_stake(), 0.0, 1e-6, "plans done in the same time put none at stake")
	solver = Fleet.parse(feed("b")).solver
	near(solver.moved(), 3.0 / 5.0, 1e-6, "two added and one released of three there and two to come")
	equal(SolverShow.gear_of(-1.0), 1, "a quantity the feed says nothing of turns at the least gear")
	equal(SolverShow.gear_of(0.0), 1)
	equal(SolverShow.gear_of(0.5), 2)
	equal(SolverShow.gear_of(1.0), SolverShow.GEARS)


func test_three_rings_one_for_each_quantity_the_plan_trades() -> void:
	equal(SolverShow.RINGS, 3)
	equal([SolverShow.MONEY, SolverShow.TIME, SolverShow.NODES], [0, 1, 2], "the money, the time, the nodes")
	equal(WorldView.SOLVER_RING_TONES.size(), 3)
	check(WorldView.SOLVER_RING_TONES[0] != WorldView.SOLVER_RING_TONES[1] and WorldView.SOLVER_RING_TONES[1] != WorldView.SOLVER_RING_TONES[2] and WorldView.SOLVER_RING_TONES[0] != WorldView.SOLVER_RING_TONES[2], "each in its own tone")
	var plan := feed("a")
	plan["solver"]["actual_per_hour"] = 10.0
	plan["solver"]["planned_per_hour"] = 5.0
	plan["solver"]["horizon_secs"] = 150.0
	plan["solver"]["other"] = {"objective": "time", "planned_per_hour": 20.0, "horizon_secs": 600.0, "types": []}
	var show := SolverShow.new()
	show.observe(Fleet.parse(plan).solver, 0.0)
	near(show.amounts[SolverShow.MONEY], 0.5, 1e-6, "the money's ring goes by how much the plan changes the spend")
	near(show.amounts[SolverShow.TIME], 1.0, 1e-6, "the time's is the horizon's share of the target: a plan for the least cost takes all of it")
	near(show.amounts[SolverShow.NODES], 0.6, 1e-6, "the nodes' by how much of the fleet the plan moves")
	equal(show.gear, [2, 3, 2])
	equal(show.driven, SolverShow.MONEY, "a plan for the least cost drives the money's ring")
	equal(show.bound, [false, false, false])
	plan["solver"]["objective"] = "time"
	plan["solver"]["ceiling_binds"] = true
	plan["solver"]["unplaced"] = 2
	show.observe(Fleet.parse(plan).solver, 0.0)
	equal(show.driven, SolverShow.TIME)
	equal(show.bound, [true, false, true], "the spend ceiling binds the money, work without a node the nodes")
	var bare := SolverShow.new()
	bare.observe(Fleet.parse(feed("a", false)).solver, 0.0)
	equal(bare.gear, [1, 1, 1], "a plan that changes nothing, and a feed without horizons: every ring at the least gear")
	near(bare.amounts[SolverShow.TIME], -1.0)


func test_the_rings_axes_are_three_and_square_to_each_other_and_fixed_to_the_rest_plane() -> void:
	var centre := World.server_position()
	for eye in [Vector3(0, 0, 120), Vector3(90, 30, -70), Vector3(3, 150, 14)]:
		var face := WorldView.dial_frame(centre, centre + eye)
		var axes := [WorldView.ring_axis(face, SolverShow.MONEY), WorldView.ring_axis(face, SolverShow.TIME), WorldView.ring_axis(face, SolverShow.NODES)]
		equal(axes, [Vector3.RIGHT, Vector3.BACK, Vector3.UP], "the system's own axes from %s: nothing follows the camera" % eye)
		for a in 3:
			for b in a:
				near(axes[a].dot(axes[b]), 0.0, 1e-6, "square to each other")
		for ring in SolverShow.RINGS:
			for tilt in [0.0, 0.4, PI / 2.0, 2.5, PI]:
				var plane := WorldView.ring_frame(face, ring, tilt)
				var axis: Vector3 = axes[ring]
				near(plane["normal"].length(), 1.0, 1e-5)
				near(absf(plane["right"].dot(plane["up"])) + absf(plane["right"].dot(plane["normal"])) + absf(plane["up"].dot(plane["normal"])), 0.0, 1e-5, "a square frame")
				if ring == SolverShow.NODES:
					equal(plane["normal"], Vector3.UP, "the nodes' ring never leaves the plane the nodes are in")
					continue
				near(plane["normal"].dot(axis), 0.0, 1e-5, "the ring's axis stays in its plane: it turns about it")
				near(plane["normal"].dot(Vector3.UP), cos(tilt), 1e-5, "by the tilt")
				var middle := Vector3.ZERO
				for side in 6:
					var point := WorldView.home_point(centre, side * TAU / 6.0, 9.0, plane)
					near(point.distance_to(centre), 9.0, 1e-3, "every corner as far from the sun's centre as every other, however the ring stands")
					middle += point / 6.0
				check(middle.distance_to(centre) < 1e-3, "the ring stays centred on the sun")
			var flat := WorldView.ring_frame(face, ring, 0.0)
			equal([flat["right"], flat["up"], flat["normal"]], [face["right"], face["up"], face["normal"]], "with no tilt it is the rest plane")
	var facing := WorldView.dial_frame(centre, centre + Vector3(90, 30, -70), true)
	near(WorldView.ring_axis(facing, SolverShow.NODES).dot(Vector3(90, 30, -70).normalized()), 1.0, 1e-4, "asked to face the eye, the rest plane does and the axes are its own")


## A plan as a server with three pools says it (made-up round numbers):
## the workers and the two architectures of a pool of hosts, each with what the planner weighed.
static func weighed(planned_at: String = "2026-01-01T00:00:30Z") -> Dictionary:
	var solver := {
		"planned_at": "2026-01-01T00:00:30Z",
		"mode": "observe",
		"provider": "advisory",
		"method": "exact",
		"objective": "time",
		"ceiling_binds": false,
		"unplaced": 0,
		"add": 1,
		"release": 1,
		"ahead": 0,
		"changed": true,
		"actual_per_hour": 13.5,
		"planned_per_hour": 12.0,
		"horizon_secs": 160.0,
		"ceiling_per_hour": 100.0,
		"work": [
			{
				"architecture": "x86_64-linux",
				"cpus_milli": 1000,
				"memory_mb": 4096,
				"secs": 30.0,
				"jobs": 2
			}
		],
		"unplaced_work": [],
		"other": {
			"objective": "cost",
			"method": "exact",
			"planned_per_hour": 12.0,
			"horizon_secs": 600.0,
			"ceiling_binds": false,
			"unplaced": 0,
			"types": [
				{
					"instance_type": "big.a",
					"keep": 3,
					"add": 0,
					"release": 1,
					"jobs": 1.0
				},
				{
					"instance_type": "small.b",
					"keep": 1,
					"add": 1,
					"release": 0,
					"jobs": 1.0
				}
			]
		},
		"types": [
			{
				"instance_type": "big.a",
				"existing": 4,
				"keep": 3,
				"add": 0,
				"release": 1,
				"held": 3,
				"jobs": 1.0,
				"price_per_hour": 3.0
			},
			{
				"instance_type": "small.b",
				"existing": 1,
				"keep": 1,
				"add": 1,
				"release": 0,
				"held": 0,
				"jobs": 1.0,
				"price_per_hour": 1.5
			}
		],
		"nodes": [
			{
				"worker_id": "w1",
				"instance_type": "big.a",
				"release": false,
				"ahead": false,
				"holds_work": true,
				"ready": true
			},
			{
				"worker_id": "w2",
				"instance_type": "big.a",
				"release": false,
				"ahead": false,
				"holds_work": true,
				"ready": true
			},
			{
				"worker_id": "w3",
				"instance_type": "big.a",
				"release": false,
				"ahead": false,
				"holds_work": true,
				"ready": true
			},
			{
				"worker_id": "w4",
				"instance_type": "big.a",
				"release": true,
				"ahead": false,
				"holds_work": false,
				"ready": true
			},
			{
				"worker_id": "w5",
				"instance_type": "small.b",
				"release": false,
				"ahead": false,
				"holds_work": false,
				"ready": true
			}
		],
		"pools": [
			{
				"name": "workers",
				"architecture": "",
				"queued": 0,
				"running": 2,
				"nodes_now": 5,
				"nodes_planned": 5,
				"add": 1,
				"release": 1,
				"planned_per_hour": 12.0,
				"actual_per_hour": 13.5,
				"solve_millis": 0,
				"objective": "time",
				"method": "exact",
				"horizon_secs": 160.0,
				"ceiling_binds": false,
				"unplaced": 0,
				"other_horizon_secs": 600.0,
				"other_per_hour": 12.0,
				"ceiling_per_hour": 80.0,
				"held": 3,
				"jobs": 2
			},
			{
				"name": "slurm/aarch64-linux",
				"architecture": "aarch64-linux",
				"queued": 0,
				"running": 0,
				"nodes_now": 2,
				"nodes_planned": 2,
				"add": 0,
				"release": 0,
				"planned_per_hour": 2.0,
				"actual_per_hour": 2.0,
				"solve_millis": 0,
				"objective": "time",
				"method": "exact",
				"horizon_secs": 300.0,
				"ceiling_binds": false,
				"unplaced": 0,
				"other_horizon_secs": 600.0,
				"other_per_hour": 1.5,
				"ceiling_per_hour": 60.0,
				"window_secs": 120.0,
				"boot_secs": 150.0,
				"idle_release_secs": 300.0,
				"jobs": 2,
				"replicas": 2,
				"demand": 2,
				"held": 2,
				"instance_type": "mid.c",
				"share": false,
				"min": 1,
				"max": 64,
				"min_wanted": 2,
				"max_wanted": 64,
				"acting": true,
				"wrote": true,
				"failed": false
			},
			{
				"name": "slurm/x86_64-linux",
				"architecture": "x86_64-linux",
				"queued": 0,
				"running": 1,
				"nodes_now": 1,
				"nodes_planned": 1,
				"add": 0,
				"release": 0,
				"planned_per_hour": 1.0,
				"actual_per_hour": 1.0,
				"solve_millis": 0,
				"objective": "time",
				"method": "exact",
				"horizon_secs": 300.0,
				"ceiling_binds": false,
				"unplaced": 0,
				"other_horizon_secs": 600.0,
				"other_per_hour": 1.5,
				"ceiling_per_hour": 60.0,
				"window_secs": 120.0,
				"boot_secs": 150.0,
				"idle_release_secs": 300.0,
				"jobs": 0,
				"replicas": 1,
				"demand": 0,
				"held": 1,
				"instance_type": "mid.d",
				"share": false,
				"min": 1,
				"max": 64,
				"min_wanted": 1,
				"max_wanted": 64,
				"acting": true,
				"wrote": false,
				"failed": false
			}
		],
		"known": true
	}
	solver["planned_at"] = planned_at
	return {"polled_at": "2026-01-01T00:00:31Z", "solver": solver}


## A show with `plan` landed at 0 and the turns as its figure, whatever the plan's would be.
static func programmed(plan: Dictionary, figure: int = SolverShow.TURNS) -> SolverShow:
	var show := SolverShow.new()
	show.observe(Fleet.parse(plan).solver, 0.0)
	show.figure = figure
	return show


## Runs `show` from `from` to `until`; one row per click: what each ring moved in it (its plane
## about its axis, or the ring in its plane), how far each ring was spun in it, then the pool
## whose turn it was.
static func clicks_of(show: SolverShow, until: float, from: float = 0.0) -> Array:
	var rows := []
	var time := from
	while time < until:
		var before := show.clicks
		var whirl := show.whirl.duplicate()
		show.update(0.05, time)
		time += 0.05
		if show.clicks != before:
			var moved := []
			for ring in SolverShow.RINGS:
				moved.append(show.tumble[ring] - show.tumble_from[ring] if show.tumble[ring] != show.tumble_from[ring] else show.spin[ring] - show.spin_from[ring])
			for ring in SolverShow.RINGS:
				moved.append(show.whirl[ring] - whirl[ring])
			moved.append(show.cursor)
			rows.append(moved)
	return rows


static func movers(row: Array) -> int:
	var count := 0
	for index in 2 * SolverShow.RINGS:
		count += 1 if row[index] != 0 else 0
	return count


func test_a_plan_says_what_the_planner_weighed_for_each_pool() -> void:
	var solver := Fleet.parse(weighed()).solver
	near(solver.ceiling_per_hour, 100.0, 1e-4)
	var readings := solver.readings()
	equal(readings.size(), 3, "a reading for each pool")
	var workers := readings[0]
	equal([workers.pool, workers.objective, workers.method], ["workers", "time", "exact"])
	near(workers.planned_per_hour, 12.0, 1e-4)
	near(workers.actual_per_hour, 13.5, 1e-4)
	near(workers.ceiling_per_hour, 80.0, 1e-4)
	near(workers.spend_share(), 12.0 / 80.0, 1e-6, "the planned spend as a share of the ceiling")
	near(workers.actual_share(), 13.5 / 80.0, 1e-6)
	near(workers.horizon_secs, 160.0)
	near(workers.target_secs, 600.0, 1e-6, "the target is the horizon of the plan for the least cost: here the other objective's")
	near(workers.time_share(), 160.0 / 600.0, 1e-6)
	check(not workers.time_binds())
	equal([workers.nodes_now, workers.add, workers.release, workers.held, workers.jobs, workers.unplaced], [5, 1, 1, 3, 2, 0])
	near(workers.moved(), 2.0 / 6.0, 1e-6)
	near(workers.held_share(), 0.6, 1e-6)
	near(workers.kept_share(), 0.8, 1e-6)
	check(not workers.disagrees(), "both objectives' plans cost the same")
	var hosts := readings[1]
	equal(hosts.pool, "slurm/aarch64-linux")
	near(hosts.ceiling_per_hour, 60.0, 1e-4)
	near(hosts.time_share(), 0.5, 1e-6, "300 s of 600 s")
	near(hosts.boot_secs, 150.0)
	near(hosts.idle_release_secs, 300.0)
	equal([hosts.nodes_now, hosts.add, hosts.release, hosts.held, hosts.jobs], [2, 0, 0, 2, 2])
	check(hosts.acting and hosts.wrote and hosts.disagrees(), "the plan for the least cost would cost another sum")
	near(hosts.cpu, -1.0, 1e-6, "the plan does not say how full the nodes are packed")
	near(solver.pools[1].window_secs, 120.0)
	equal([solver.pools[1].demand, solver.pools[1].replicas], [2, 2])
	var cost := weighed()
	cost["solver"]["pools"][0]["objective"] = "cost"
	cost["solver"]["pools"][0]["horizon_secs"] = 600.0
	cost["solver"]["pools"][0]["other_horizon_secs"] = 150.0
	var under := Fleet.parse(cost).solver.readings()[0]
	near(under.target_secs, 600.0, 1e-6, "a plan for the least cost has the target as its own horizon")
	check(under.time_binds() and is_equal_approx(under.time_share(), 1.0), "and takes all of it")
	var old := weighed()
	for pool in old["solver"]["pools"]:
		for key in ["objective", "method", "ceiling_per_hour", "horizon_secs", "other_horizon_secs", "other_per_hour", "held", "jobs", "unplaced", "ceiling_binds"]:
			pool.erase(key)
	readings = Fleet.parse(old).solver.readings()
	near(readings[0].ceiling_per_hour, 100.0, 1e-4, "a feed whose pools say less: the workers' reading is the plan's own")
	near(readings[0].horizon_secs, 160.0)
	equal([readings[0].nodes_now, readings[0].held], [5, 3])
	near(readings[1].spend_share(), -1.0, 1e-6, "and a pool of hosts has no ceiling to be measured against")
	near(readings[1].time_share(), -1.0)
	var bare := Fleet.parse(feed("a")).solver.readings()
	equal(bare.size(), 1, "a plan without pools is one reading")
	equal([bare[0].pool, bare[0].nodes_now, bare[0].add, bare[0].release], ["plan", 3, 2, 1])
	near(bare[0].spend_share(), -1.0)
	equal(Fleet.parse({"polled_at": "x"}).solver.readings().size(), 0)


func test_what_a_plan_says_it_considered_is_taken_when_it_is_there() -> void:
	var plan := weighed()
	check(Fleet.parse(plan).solver.considered.is_empty(), "a server that says nothing of it")
	plan["solver"]["considered"] = {"workers": {"cpu": 0.41, "memory": 0.63, "binding": "time",
		"horizons": [{"secs": 150.0, "per_hour": 30.0, "feasible": false}, {"secs": 300.0, "per_hour": 20.0, "feasible": true}]}, "nonsense": 3}
	var solver := Fleet.parse(plan).solver
	var workers := solver.readings()[0]
	near(workers.cpu, 0.41)
	near(workers.memory, 0.63)
	equal(workers.binding, "time")
	equal(workers.horizons.size(), 2)
	near(solver.readings()[1].cpu, -1.0, 1e-6, "a pool it says nothing of")
	var show := SolverShow.new()
	show.observe(solver, 0.0)
	equal(WorldView.ring_gauges(show)[SolverShow.NODES], [0.41, 0.63], "the nodes' two traces are the CPU time and the memory time the work takes")
	equal(WorldView.ring_marks(show)[SolverShow.TIME], [0.25, 0.5], "the horizons tried are marks on the time's trace")
	equal([show.readings[0].binding, show.readings[0].cpu, show.readings[0].memory], ["time", 0.41, 0.63], "the bound that holds the plan and the shares, as the plan says them")


func test_the_rings_stand_by_their_gauges_and_the_traces_show_the_shares() -> void:
	equal(SolverShow.gauge_clicks(0.0), 0, "nothing of the ceiling: in the plane")
	equal(SolverShow.gauge_clicks(0.02), 1, "any of it: a click out at least")
	equal(SolverShow.gauge_clicks(0.5), SolverShow.QUARTER / 2)
	equal(SolverShow.gauge_clicks(1.0), SolverShow.QUARTER, "all of it: upright")
	equal(SolverShow.gauge_clicks(-1.0), SolverShow.OPEN_TILT, "a share the feed does not carry")
	var solver := Fleet.parse(weighed()).solver
	var readings := solver.readings()
	equal(SolverShow.clicks_for(readings[0]), [1, 2, 2], "the workers: 15% of the ceiling, 160 s of the 600 s target, a third of the pool moved")
	equal(SolverShow.clicks_for(readings[1]), [1, 3, 0], "a pool the plan keeps as it is turns the nodes' ring no click")
	var show := SolverShow.new()
	show.observe(solver, 0.0)
	var gauges := WorldView.ring_gauges(show)
	near(gauges[SolverShow.MONEY][0], readings[0].spend_share(), 1e-6)
	near(gauges[SolverShow.TIME][0], readings[0].time_share(), 1e-6)
	equal(gauges[SolverShow.NODES], [0.6, 0.8], "without the packing the nodes' traces are the nodes that hold work and the nodes the plan keeps")
	near(WorldView.ring_marks(show)[SolverShow.MONEY][0], readings[0].actual_share(), 1e-6, "the spend as it is: a mark on the money's trace")
	equal(WorldView.ring_marks(show)[SolverShow.TIME], [])
	show.cursor = 1
	near(WorldView.ring_gauges(show)[SolverShow.TIME][0], 0.5, 1e-6, "the traces are the pool's whose turn it is")
	var none := SolverShow.new()
	equal(WorldView.ring_gauges(none), [[-1.0], [-1.0], [-1.0, -1.0]])
	equal([WorldView.dial_pool(0, 3), WorldView.dial_pool(7, 3), WorldView.dial_pool(8, 3), WorldView.dial_pool(23, 3), WorldView.dial_pool(5, 1)], [0, 0, 1, 2, 0], "the dial is shared out among the pools")
	var centre := Vector3(1, 2, 3)
	var plane := WorldView.ring_frame(WorldView.dial_frame(centre, centre + Vector3(0, 9, 9)), SolverShow.MONEY, 0.4)
	near(WorldView.ring_point(centre, plane, 5.0, 0.3, 0.0).distance_to(WorldView.home_point(centre, 0.3, 5.0, plane)), 0.0, 1e-5, "a gauge starts at the ring's first corner")
	near(WorldView.ring_point(centre, plane, 5.0, 0.3, 0.5).distance_to(WorldView.home_point(centre, 0.3 + PI, 5.0, plane)), 0.0, 1e-4, "half of it is half the way round")
	near(WorldView.ring_point(centre, plane, 5.0, 0.3, 1.0).distance_to(WorldView.home_point(centre, 0.3, 5.0, plane)), 0.0, 1e-4)


func test_at_work_the_rings_go_over_the_pools_and_every_move_is_a_pools_number() -> void:
	var show := programmed(weighed())
	var readings := show.readings
	var rows := clicks_of(show, 12.0)
	check(show.open, "a plan that changes the fleet keeps them at work")
	var pools := []
	for index in rows.size():
		var row: Array = rows[index]
		check(movers(row) <= 2, "never all three rings in one click")
		equal(row[6], (index / SolverShow.RINGS) % 3, "three clicks a pool, the pools in their order")
		pools.append(row[6])
	equal(rows[0].slice(0, 3), [1, 0, 0], "the workers' turn: the money's ring stands out by its gauge")
	equal(rows[1].slice(0, 3), [0, -2, 0], "a click later the time's, the other way")
	equal(rows[2].slice(0, 3), [0, 0, 2], "then the nodes' ring turns by how much of the pool the plan moves")
	equal(rows[3].slice(0, 3), [0, -1, 0], "the next pool's objectives differ in cost: the money's ring and the time's take its readings in one click (the money's stays: the same click of the ceiling)")
	equal(rows[4].slice(0, 3), [0, 0, 0], "and the click the time's ring would have had is a rest")
	equal(rows[5].slice(0, 3), [0, 0, 0], "a pool the plan keeps as it is: the nodes' ring makes no move")
	equal(show.tilt[SolverShow.MONEY], SolverShow.clicks_for(readings[show.cursor])[SolverShow.MONEY] if rows.size() % 3 != 0 else show.tilt[SolverShow.MONEY])
	var time := 12.0
	for pool in 3:
		while show.cursor != pool or show.beat % SolverShow.RINGS != 0:
			show.update(0.05, time)
			time += 0.05
		equal([show.tilt[SolverShow.MONEY], show.tilt[SolverShow.TIME]], [SolverShow.clicks_for(readings[pool])[0], SolverShow.clicks_for(readings[pool])[1]], "after a pool's clicks the rings stand by that pool's gauges")
		near(absf(show.tumble_at(SolverShow.TIME, show.clicked + SolverShow.CLICK)), show.tilt[SolverShow.TIME] * TAU / SolverShow.CLICKS, 1e-5)
	equal(show.spin[SolverShow.MONEY] % SolverShow.PIVOT, 0, "a ring that is out has a corner on its axis")
	equal(show.spin[SolverShow.TIME] % SolverShow.PIVOT, 0)
	check(show.tumble[SolverShow.MONEY] > 0 and show.tumble[SolverShow.TIME] < 0, "one each way")
	equal(show.tumble[SolverShow.NODES], 0, "the nodes' ring never leaves the plane")
	var again := programmed(weighed())
	equal(clicks_of(again, 12.0), rows, "the same plan, the same motion, click for click")
	var still := weighed()
	still["solver"]["pools"][0]["unplaced"] = 1
	still["solver"]["pools"][0]["ceiling_binds"] = true
	var bound := programmed(still)
	equal(bound.bound, [true, false, true], "a ceiling that binds in a pool, work without a node in a pool")
	rows = clicks_of(bound, 2.0)
	equal(rows[2].slice(0, 3), [0, 0, 0], "the nodes' ring makes no move for a pool whose work has no node")
	equal(rows[0][0], 1, "the money's ring still stands by its gauge")


func test_after_the_solve_the_rings_go_back_into_the_plane_one_after_the_other() -> void:
	var plan := weighed()
	for pool in plan["solver"]["pools"]:
		pool["add"] = 0
		pool["release"] = 0
	plan["solver"]["types"] = []
	plan["solver"]["nodes"] = []
	var show := programmed(plan)
	check(not show.open)
	var time := 0.0
	var opened_on := [-1, -1, -1]
	while time < SolverShow.SOLVE:
		show.update(0.05, time)
		for ring in SolverShow.RINGS:
			if show.out[ring] and opened_on[ring] < 0:
				opened_on[ring] = show.clicks
		time += 0.05
	check(show.open and show.opened <= SolverShow.TICK + 0.05, "at work from the first click of a solve")
	check(opened_on[SolverShow.MONEY] > 0 and opened_on[SolverShow.TIME] == opened_on[SolverShow.MONEY] + 1, "they leave the plane one after the other")
	equal(opened_on[SolverShow.NODES], -1)
	var shut_on := [-1, -1, -1]
	while time < SolverShow.SOLVE + 5.0 * SolverShow.TICK:
		show.update(0.05, time)
		for ring in [SolverShow.MONEY, SolverShow.TIME]:
			if not show.out[ring] and shut_on[ring] < 0:
				shut_on[ring] = show.clicks
		time += 0.05
	check(not show.open, "at rest after the solve")
	check(shut_on[SolverShow.MONEY] > 0 and shut_on[SolverShow.TIME] == shut_on[SolverShow.MONEY] + 1, "and go back one a click")
	equal([show.tilt, show.cursor], [[0, 0, 0], 0])
	for ring in SolverShow.RINGS:
		equal(show.tumble[ring] % SolverShow.FLAT, 0, "each plane back in the flat it left")
		near(sin(show.tumble_at(ring, show.clicked + SolverShow.CLICK)), 0.0, 1e-5, "within a click: sharp")
	var turned := show.spin.duplicate()
	for step in 40:
		show.update(0.05, time)
		time += 0.05
	equal(show.spin, turned, "at rest no ring turns")
	var stood := show.clicks
	var first := [show.spin_at(0, time), show.spin_at(1, time), show.spin_at(2, time), show.tumble_at(0, time), show.tumble_at(1, time)]
	for step in 100:
		show.update(0.05, time)
		time += 0.05
	equal([show.spin_at(0, time), show.spin_at(1, time), show.spin_at(2, time), show.tumble_at(0, time), show.tumble_at(1, time)], first, "five seconds on every ring is where it was")
	equal(show.clicks, stood, "and no click was made")
	check(not show.working(time), "the planner is at rest")


## At rest the dial is a still picture: with a plan that keeps the fleet and no new plan, every
## stroke of the rings and the dial's marks is the same seconds apart, nothing breathes and a
## ring that is bound does not blink; a new plan sets the rings clicking again.
func test_at_rest_the_rings_and_the_dial_are_drawn_the_same_seconds_apart() -> void:
	var bound := feed("a", false)
	bound["solver"]["ceiling_binds"] = true
	var show := SolverShow.new()
	show.observe(Fleet.parse(bound).solver, 0.0)
	var world := World.new()
	for frame in 80:
		world.update(0.1)
		show.update(0.1, world.time)
	check(not show.open and not show.working(world.time) and show.ceiling, "at rest, the ceiling binding")
	var view := WorldView.new()
	view._ready()
	view.solver = show
	var eye := World.server_position() + Vector3(0, 60, 104)
	var frames := []
	for shot in 4:
		view.draw(world, eye)
		frames.append([view.hub._count, view.hub._buffer.slice(0, view.hub._count * SpriteBatch.STRIDE)])
		for frame in 13:  # 1.3 s: not a multiple of the old click, breath or blink
			world.update(0.1)
			show.update(0.1, world.time)
	check(frames[0][0] > 0, "the dial is drawn")
	for shot in range(1, 4):
		equal(frames[shot][0], frames[0][0])
		check(frames[shot][1] == frames[0][1], "every stroke of the rings and the dial is the same %.1f s later" % (shot * 1.3))
	var clicks := show.clicks
	show.observe(Fleet.parse(feed("b", false)).solver, world.time)
	for frame in 12:
		world.update(0.1)
		show.update(0.1, world.time)
	check(show.clicks > clicks and show.open and show.working(world.time), "a new plan and the rings click again")
	view.draw(world, eye)
	check(view.hub._buffer.slice(0, view.hub._count * SpriteBatch.STRIDE) != frames[0][1], "and are drawn where they moved to")
	view.free()
	var none := SolverShow.new()
	none.observe(Fleet.parse({"polled_at": "x"}).solver, 0.0)
	for frame in 40:
		none.update(0.1, frame * 0.1)
	equal([none.clicks, none.working(4.0)], [0, false], "a feed without a planner: nothing clicks")


func test_a_spin_says_that_a_pools_number_changed_between_two_plans() -> void:
	equal(SolverShow.spin_sides(10.0, 10.2), 0, "a number that hardly moved: no spin")
	equal(SolverShow.spin_sides(-1.0, 9.0), 0, "nor for a number the feed does not carry")
	equal(SolverShow.spin_sides(0.0, 0.0), 0)
	equal([SolverShow.spin_sides(10.0, 10.6), SolverShow.spin_sides(10.0, 12.0), SolverShow.spin_sides(10.0, 15.0), SolverShow.spin_sides(2.0, 10.0)], [1, 3, 6, 12], "the further apart the longer")
	equal(SolverShow.spin_sides(10.0, 2.0), -12, "the other way for a number that shrank")
	var show := programmed(weighed("a"))
	check(show.spins.is_empty(), "the first plan seen spins nothing")
	clicks_of(show, 3.0)
	show.observe(Fleet.parse(weighed("b")).solver, 3.0)
	check(show.spins.is_empty(), "nor a plan that weighs the same numbers")
	var next := weighed("c")
	next["solver"]["pools"][1]["planned_per_hour"] = 4.0
	next["solver"]["pools"][1]["nodes_planned"] = 4
	next["solver"]["pools"][1]["add"] = 2
	next["solver"]["pools"][2]["horizon_secs"] = 240.0
	show.observe(Fleet.parse(next).solver, 3.0)
	show.figure = SolverShow.TURNS
	equal(show.spins, [[SolverShow.MONEY, 12, 1], [SolverShow.NODES, 12, 1], [SolverShow.TIME, -3, 2]], "the second pool's spend and nodes doubled, the third's horizon is a fifth shorter")
	var rows := clicks_of(show, 9.0, 3.0)
	var starts := []
	for index in rows.size():
		for ring in SolverShow.RINGS:
			if rows[index][SolverShow.RINGS + ring] != 0:
				starts.append([index, ring, rows[index][6]])
				equal(movers(rows[index]), 1, "a spin takes its click alone")
	equal(starts.size(), 3)
	check(starts[1][0] > starts[0][0] and starts[2][0] > starts[1][0], "one after the other, never two at once")
	equal([starts[0][2], starts[1][2], starts[2][2]], [1, 1, 2], "and the pool whose turn it is is the pool whose number changed")
	var time := 9.0
	while show.tilt[SolverShow.MONEY] == 0:
		show.update(0.05, time)
		time += 0.05
	time = show.clicked + SolverShow.CLICK
	var lean := show.tumble_at(SolverShow.MONEY, time)
	var counts := [show.spin.duplicate(), show.tumble.duplicate()]
	var at := show.spin_at(SolverShow.MONEY, time)
	var others := [show.spin_at(SolverShow.TIME, time), show.spin_at(SolverShow.NODES, time)]
	show.spin_ring(SolverShow.MONEY, 6, time)
	check(show.spinning(time + 0.1))
	var secs := SolverShow.SPIN_SECS + 6 * SolverShow.SPIN_SIDE_SECS
	var last := at
	for step in 20:
		var now := time + secs * (step + 1) / 20.0
		var angle := show.spin_at(SolverShow.MONEY, now)
		if step < 16:
			check(angle < last, "it turns on, the money's ring its own way")
		if step == 0:
			check(absf(angle - last) > TAU / 20.0, "fast at first")
		last = angle
		near(show.tumble_at(SolverShow.MONEY, now), lean, 1e-6, "its plane does not move while it is spun")
		near(show.spin_at(SolverShow.TIME, now), others[0], 1e-6, "no other ring turns with it")
		near(show.spin_at(SolverShow.NODES, now), others[1], 1e-6)
	near(show.spin_at(SolverShow.MONEY, time + secs), at - TAU, 1e-4, "six sides: one whole turn, onto its place")
	equal([show.spin, show.tumble], counts, "its clicks in the plane and its plane's clicks about the axis are what they were: the spin is a third amount")
	check(SolverShow.whirl_ease(0.85) > 1.0, "a spin goes a little past its place")
	near(SolverShow.whirl_ease(1.0), 1.0)
	near(SolverShow.whirl_ease(0.0), 0.0)
	var held := weighed("d")
	held["solver"]["pools"][0]["ceiling_binds"] = true
	held["solver"]["pools"][0]["planned_per_hour"] = 60.0
	show.observe(Fleet.parse(held).solver, time)
	show.figure = SolverShow.TURNS
	var whirl := show.whirl[SolverShow.MONEY]
	clicks_of(show, time + 3.0, time)
	equal(show.whirl[SolverShow.MONEY], whirl, "a ring whose quantity is bound is not spun")


func test_the_other_figures_have_their_events() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(weighed("a")).solver, 0.0)
	equal([show.figure, show.settled], [SolverShow.TURNS, 0])
	var greedy := weighed("b")
	greedy["solver"]["method"] = "greedy"
	show.observe(Fleet.parse(greedy).solver, 1.0)
	equal(show.figure, SolverShow.WHEEL, "a plan by another method than the last: a wheel")
	var rows := clicks_of(show, 8.0, 1.0)
	var spun_order := []
	var spun_by := []
	for row in rows:
		var during := spun_order.size() < SolverShow.RINGS
		var spun_now := 0
		for ring in SolverShow.RINGS:
			if row[SolverShow.RINGS + ring] != 0:
				spun_order.append(ring)
				spun_by.append(row[SolverShow.RINGS + ring] / SolverShow.PIVOT)
				spun_now += 1
		check(spun_now <= 1, "one ring is spun at a time")
		if during:
			equal(row.slice(0, 3), [0, 0, 0], "and nothing else moves until the last was spun")
	equal(spun_order.slice(0, 3), [SolverShow.MONEY, SolverShow.TIME, SolverShow.NODES])
	equal(spun_by.slice(0, 3), SolverShow.WHEEL_SIDES, "two whole turns, a turn the other way, a turn")
	greedy["solver"]["planned_at"] = "c"
	show.observe(Fleet.parse(greedy).solver, 8.0)
	equal(show.figure, SolverShow.TURNS, "the same method again: no wheel")
	var calm := weighed("k0")
	for pool in calm["solver"]["pools"]:
		pool["add"] = 0
		pool["release"] = 0
	calm["solver"]["types"] = []
	calm["solver"]["nodes"] = []
	var settled := SolverShow.new()
	var figures := []
	var time := 0.0
	for index in 7:
		calm["solver"]["planned_at"] = "k%d" % index
		settled.observe(Fleet.parse(calm).solver, time)
		figures.append(settled.figure)
		if settled.figure == SolverShow.ALIGN:
			while settled.beat < 1:
				settled.update(0.05, time)
				time += 0.05
			for ring in SolverShow.RINGS:
				near(fposmod(settled.spin_at(ring, time + SolverShow.CLICK) + 1e-5, TAU / 6.0), 0.0, 1e-4, "a line-up: every ring's corners on the same six lines")
				check(not settled.out[ring], "in the plane")
			var held := settled.spin.duplicate()
			while settled.beat < SolverShow.ALIGN_BEATS:
				settled.update(0.05, time)
				time += 0.05
			equal(settled.spin, held, "held for a beat")
		while time < (index + 1) * 6.0:
			settled.update(0.05, time)
			time += 0.05
	equal(figures, [0, 0, 0, SolverShow.ALIGN, 0, 0, SolverShow.ALIGN], "every third plan in a row that keeps the fleet and weighs the same numbers: a line-up")
	calm["solver"]["planned_at"] = "k9"
	calm["solver"]["pools"][0]["planned_per_hour"] = 30.0
	settled.observe(Fleet.parse(calm).solver, time)
	equal(settled.settled, 0, "a plan that weighs another number is not settled")


func test_the_view_draws_three_rings_out_of_the_plane_while_open_and_flat_on_a_still_screen() -> void:
	var centre := World.server_position()
	var world := World.new()
	var show := SolverShow.new()
	show.observe(Fleet.parse(feed("a")).solver, 0.0)
	for frame in 30:
		show.update(0.1, frame * 0.1)
	world.time = 3.0
	check(show.open)
	var view := WorldView.new()
	view._ready()
	view.solver = show
	var eye := centre + Vector3(0, 60, 104)
	view.draw(world, eye)
	var above := 0
	var below := 0
	var radii := {}
	for stroke in strokes(view):
		var from: Vector3 = stroke[0]
		check(from.distance_to(centre) <= World.SUN_RADIUS * WorldView.SOLVER_RINGS[SolverShow.TIME] * WorldView.SOLVER_DIAL * 1.06 + 0.01, "every stroke within the dial's reach of the sun's centre")
		above += 1 if from.y - centre.y > 0.5 else 0
		below += 1 if from.y - centre.y < -0.5 else 0
		for ring in SolverShow.RINGS:
			if is_equal_approx(from.distance_to(centre), World.SUN_RADIUS * WorldView.SOLVER_RINGS[ring]):
				radii[ring] = true
	check(above > 0 and below > 0, "rings stand out of the plane, above it and under it")
	equal(radii.size(), 3, "corners of three rings, each at its own radius")
	near(WorldView.ring_lines(1.0), WorldView.SOLVER_RING_LINES, 1e-6, "from near a ring has its whole weight")
	check(WorldView.ring_lines(3.0) < WorldView.ring_lines(1.0) and WorldView.ring_lines(50.0) >= WorldView.SOLVER_RING_LINES_FAR, "from far away its lines are thinner, never under the least")
	view.set_screen_fx(0.0)
	view.draw(world, eye)
	for stroke in strokes(view):
		near(stroke[0].y, centre.y, 1e-3, "a still screen: every stroke in the plane")
		near(stroke[1].y, centre.y, 1e-3)
	near(SolverShow.tilt_shown(1.3, 0.0), 0.0)
	near(SolverShow.tilt_shown(1.3, 1.0), 1.3, 1e-6, "the whole turn at the usual effects")
	near(SolverShow.tilt_shown(PI / 2.0, 0.5), PI / 4.0, 1e-6, "half the effects: a rocking to half a quarter turn")
	near(SolverShow.tilt_shown(PI, 0.5), 0.0, 1e-6, "flat where the whole turn is flat")
	near(WorldView.host_mesh(Transmission.SCREEN_FX), 1.0, 1e-6)
	view.dial_facing = true
	view.set_screen_fx(Transmission.SCREEN_FX)
	view.draw(world, eye)
	var normal := (eye - centre).normalized()
	var out := 0
	for stroke in strokes(view):
		out += 1 if absf((stroke[0] - centre).dot(normal)) > 0.5 else 0
	check(out > 0, "asked to face the eye, the rest plane does, and the rings still open about its axes")
	view.free()


func test_the_demo_shows_the_rings_at_rest_opening_for_a_solve_and_at_work_by_its_plans_numbers() -> void:
	var feed := DemoFeed.new(7)
	var show := SolverShow.new()
	var time := 0.0
	var seen := {"rest": false, "solve": false, "work": false, "bound": false}
	var figures := {}
	var cursors := {}
	var tilts := {}
	var spun := {}
	var weighed_pools := 0
	while time < 150.0:
		feed.advance(0.1)
		var solver := Solver.parse(feed._solver)
		show.observe(solver, time)
		var before := show.clicks
		var whirl := show.whirl.duplicate()
		show.update(0.1, time)
		time += 0.1
		for ring in SolverShow.RINGS:
			if show.whirl[ring] != whirl[ring]:
				spun[absi(show.whirl[ring] - whirl[ring]) / SolverShow.PIVOT] = true
		if show.clicks != before and show.open:
			figures[show.figure] = true
			cursors[show.cursor] = true
			tilts[show.tilt[SolverShow.MONEY]] = true
			tilts[10 + show.tilt[SolverShow.TIME]] = true
			var moving := 0
			for ring in [SolverShow.MONEY, SolverShow.TIME]:
				moving += 1 if show.tumble[ring] != show.tumble_from[ring] else 0
			check(moving + (1 if show.spin[SolverShow.NODES] != show.spin_from[SolverShow.NODES] else 0) <= 2, "never all three rings in one click")
		if show.readings.size() == 3:
			weighed_pools = 0
			for reading in show.readings:
				weighed_pools += 1 if reading.spend_share() >= 0.0 and reading.time_share() >= 0.0 and reading.held >= 0 else 0
			check(show.readings[0].cpu >= 0.0 and not show.readings[0].horizons.is_empty(), "the demo's plan says what it considered for the workers")
		if not show.open and show.solves > 1:
			seen["rest"] = true
		elif show.open and not solver.rebalances():
			seen["solve"] = true
		elif show.open and solver.rebalances():
			seen["work"] = true
			if show.bound[SolverShow.MONEY]:
				seen["bound"] = true
	equal(seen, {"rest": true, "solve": true, "work": true, "bound": true}, "flat at rest, open for a solve that keeps the fleet, at work while a plan changes it, a ceiling that binds")
	equal(weighed_pools, 3, "the demo's three pools each say their ceiling, their horizon and their held nodes")
	equal(cursors.size(), 3, "the rings go over all three pools")
	check(tilts.size() >= 5, "and stand by several gauges: %s" % [tilts.keys()])
	check(figures.has(SolverShow.TURNS) and figures.has(SolverShow.WHEEL), "the method changes in it: a wheel: %s" % [figures.keys()])
	check(spun.size() >= 2, "and spins of more than one length: %s" % [spun.keys()])


func test_a_rings_corners_count_its_quantity_and_the_plans_own_value_is_marked() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(weighed()).solver, 0.0)
	var reading := show.readings[0]
	var money := SolverShow.scale_of(reading, SolverShow.MONEY)
	equal([money["top"], money["unit"], money["value"]], [reading.ceiling_per_hour, "$", reading.planned_per_hour], "the money's ring counts the spend up to the ceiling")
	near(money["share"], reading.planned_per_hour / reading.ceiling_per_hour, 0.0001, "the plan's spend is where its share of the ceiling is")
	var time := SolverShow.scale_of(reading, SolverShow.TIME)
	equal([time["top"], time["unit"], time["value"], time["share"]], [reading.target_secs, "s", reading.horizon_secs, reading.time_share()], "the time's the seconds up to the target")
	var nodes := SolverShow.scale_of(reading, SolverShow.NODES)
	check(nodes["top"] > 0.0 and nodes["unit"] in ["", "%"], "the nodes' the nodes that hold work, or the share of their CPU time")
	var six := {"top": 600.0, "unit": "s", "share": 0.5, "value": 300.0}
	equal(range(6).map(func(corner: int) -> String: return SolverShow.corner_text(six, corner)), ["600s", "100s", "200s", "300s", "400s", "500s"], "the whole at the first corner, a sixth more at each after it")
	var five := {"top": 5.0, "unit": "", "share": 0.6, "value": 3.0}
	equal(range(6).map(func(corner: int) -> String: return SolverShow.corner_text(five, corner)), ["5", "", "", "", "", ""], "whole things: a number only where a whole number falls")
	var twelve := {"top": 12.0, "unit": "", "share": 0.5, "value": 6.0}
	equal(range(6).map(func(corner: int) -> String: return SolverShow.corner_text(twelve, corner)), ["12", "2", "4", "6", "8", "10"])
	equal([SolverShow.value_text(12.4, "$"), SolverShow.value_text(2.5, "$"), SolverShow.value_text(3.0, "$"), SolverShow.value_text(41.4, "%"), SolverShow.value_text(159.6, "s"), SolverShow.value_text(7.0, "")], ["$12", "$2.50", "$3", "41%", "160s", "7"])
	var bare := Solver.Reading.new()
	equal([SolverShow.scale_of(bare, SolverShow.MONEY)["top"], SolverShow.scale_of(bare, SolverShow.TIME)["top"], SolverShow.scale_of(bare, SolverShow.NODES)["top"], SolverShow.corner_text(SolverShow.scale_of(bare, SolverShow.MONEY), 2)],
		[-1.0, -1.0, -1.0, ""], "a feed without the numbers: a ring without numbers")


func test_the_view_notes_every_rings_numbers_for_the_screen_and_none_without_a_planner() -> void:
	var show := SolverShow.new()
	show.observe(Fleet.parse(weighed()).solver, 0.0)
	var world := World.new()
	var view := WorldView.new()
	view._ready()
	view.draw(world, World.server_position() + Vector3(0, 30, 50))
	equal(view.ring_callouts.size(), 0, "no planner: no numbers")
	view.solver = show
	for step in 30:
		show.update(0.1, step * 0.1)
	view.draw(world, World.server_position() + Vector3(0, 30, 50))
	var reading := show.readings[mini(show.cursor, show.readings.size() - 1)]
	var chosen := {}
	var corners := {}
	for callout in view.ring_callouts:
		if callout["kind"] == "chosen":
			chosen[callout["ring"]] = callout["text"]
		else:
			corners["%d:%d" % [callout["ring"], callout["corner"]]] = callout["text"]
	equal([chosen[SolverShow.MONEY], chosen[SolverShow.TIME]], [SolverShow.value_text(reading.planned_per_hour, "$") + "/h", "%ds" % roundi(reading.horizon_secs)], "the plan's own spend and horizon, said with what they are")
	equal([corners.size(), corners["%d:0" % SolverShow.TIME], corners["%d:3" % SolverShow.TIME]], [18, "%ds" % roundi(reading.target_secs), "%ds" % roundi(reading.target_secs / 2.0)], "six corners a ring: the target at the first, half of it across")
	var before := str(view.ring_callouts)
	view.draw(world, World.server_position() + Vector3(0, 30, 50))
	equal(str(view.ring_callouts), before, "a still planner: the same numbers at the same places again")
	equal([SolverShow.chosen_text({"value": 2.5, "unit": "$"}), SolverShow.chosen_text({"value": 64.0, "unit": "s"}), SolverShow.chosen_text({"value": 68.0, "unit": "%"}), SolverShow.chosen_text({"value": 5.0, "unit": ""}), SolverShow.chosen_text({"value": 1.0, "unit": ""})],
		["$2.50/h", "64s", "68% cpu", "5 nodes", "1 node"])
	view.free()


static func callouts_at(sun: Vector2, reach: float, turn: float = 0.0) -> Array[Dictionary]:
	var callouts: Array[Dictionary] = []
	for ring in 3:
		for corner in 6:
			var way := Vector2.RIGHT.rotated(corner * TAU / 6.0 + ring * 0.3 + turn)
			callouts.append({"ring": ring, "kind": "corner", "corner": corner, "at": sun + way * reach * (0.8 + 0.1 * ring), "text": "%d00s" % corner, "tone": Color.WHITE})
		callouts.append({"ring": ring, "kind": "chosen", "at": sun + Vector2.RIGHT.rotated(ring * 2.2 + 0.4 + turn) * reach * (0.75 + 0.1 * ring), "text": ["$19/h", "64s", "4 nodes"][ring], "tone": Color.WHITE})
	return callouts


func test_the_rings_numbers_are_pinned_to_their_places_and_stand_clear_of_what_is_there() -> void:
	var letters := func(text: String, _bold: bool, text_size: int) -> Vector2: return Vector2(text.length() * text_size * 0.5, text_size + 2.0)
	var window := Vector2(1152.0, 720.0)
	var sun := Vector2(576.0, 360.0)
	var plate := Rect2(sun + Vector2(-80.0, 62.0), Vector2(160.0, 60.0))
	for reach: float in [30.0, 45.0, 70.0, 119.0, 160.0, 260.0]:
		for turn: float in [0.0, 0.7, 1.9, 3.3, 4.6]:
			var avoid: Array[Rect2] = [plate, Rect2(sun - Vector2(reach, reach) * 0.55, Vector2(reach, reach) * 1.1)]
			var callouts := callouts_at(sun, reach, turn)
			var placed := RingNumbers.layout(callouts, sun, reach, avoid, window, letters)
			var chosen := placed.filter(func(row: Dictionary) -> bool: return row["kind"] == "chosen")
			equal(chosen.size(), 3, "the three chosen values always show (reach %d)" % reach)
			equal(placed.size() > 3, reach >= RingNumbers.NEAR, "the corners' numbers only from near (reach %d: %d plates)" % [reach, placed.size()])
			for index in placed.size():
				var box: Rect2 = placed[index]["box"]
				var at: Vector2 = placed[index]["at"]
				check(not box.intersects(plate) and not box.intersects(avoid[1]), "not on the server's plate or the sun (reach %d turn %.1f): %s" % [reach, turn, placed[index]["text"]])
				for other in index:
					check(not box.intersects(placed[other]["box"]), "no two numbers on each other (reach %d turn %.1f): %s %s" % [reach, turn, placed[index]["text"], placed[other]["text"]])
				var out := (box.get_center() - at)
				check(out.length() > 0.0 and out.normalized().dot((at - sun).normalized()) > 0.97, "the plate stands out from its own place, on the line from the sun through it (reach %d turn %.1f): %s" % [reach, turn, placed[index]["text"]])
				var nearest := Vector2(clampf(at.x, box.position.x, box.end.x), clampf(at.y, box.position.y, box.end.y))
				check(at.distance_to(nearest) >= (RingNumbers.STUB if placed[index]["kind"] == "chosen" else RingNumbers.CORNER_OUT) - 1.5, "a stub's length from its place")
	var here := RingNumbers.layout(callouts_at(sun, 45.0, 0.0), sun, 45.0, [] as Array[Rect2], window, letters)
	var there := RingNumbers.layout(callouts_at(sun, 45.0, 1.0), sun, 45.0, [] as Array[Rect2], window, letters)
	for index in 3:
		var before: Rect2 = here[index]["box"]
		var after: Rect2 = there[index]["box"]
		near((after.get_center() - sun).angle_to(before.get_center() - sun), -1.0, 0.25, "the ring turns: its plate goes round with it")
		near(RingNumbers.pinned(sun, here[index]["at"], RingNumbers.STUB, before.size).position.distance_to(before.position), 0.0, 1.0, "with nothing in its way a plate stands one stub out")
	equal(RingNumbers.layout([] as Array[Dictionary], sun, 45.0, [] as Array[Rect2], window, letters).size(), 0, "no numbers: no plates")
	equal(str(RingNumbers.layout(callouts_at(sun, 45.0), sun, 45.0, [plate] as Array[Rect2], window, letters)), str(RingNumbers.layout(callouts_at(sun, 45.0), sun, 45.0, [plate] as Array[Rect2], window, letters)), "the same picture gives the same places: nothing moves by itself")

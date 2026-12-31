# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The still screen (`--calm`, Calm): what loops stands, what flies is there at once, and a
## change of state still shows.

const LATER := 3.0


## A plan that releases a node and adds two, as the node planner's tests have it.
static func plan(planned_at: String) -> Solver:
	return Fleet.parse({
		"polled_at": "2026-01-01T00:00:00Z",
		"solver": {"known": true, "planned_at": planned_at, "method": "exact", "objective": "cost", "mode": "observe",
			"types": [
				{"instance_type": "big.a", "existing": 3, "keep": 2, "add": 0, "release": 1, "held": 2},
				{"instance_type": "small.b", "existing": 0, "keep": 0, "add": 2, "release": 0, "held": 0},
			],
			"nodes": [
				{"worker_id": "w1", "instance_type": "big.a", "release": false, "ahead": false, "holds_work": true, "ready": true},
				{"worker_id": "w2", "instance_type": "big.a", "release": true, "ahead": false, "holds_work": false, "ready": true},
			]},
	}).solver


func test_the_clocks_of_a_still_screen() -> void:
	near(Calm.beat(7.5), 7.5)
	near(Calm.jump(0.1), 0.1)
	Calm.on = true
	near(Calm.beat(7.5), 0.0, 1e-4, "what loops stands")
	check(Calm.jump(0.1) > 1000.0, "what eases is there at once")
	near(Spacing.step(0.0, 10.0, 0.016), 10.0, 1e-4, "a place is taken at once")
	near(Spacing.turn(0.0, 1.0, 0.016), 1.0, 1e-4)
	check(Spacing.glide(Vector3.ZERO, Vector3(5, 0, 0), 0.016).is_equal_approx(Vector3(5, 0, 0)))
	Calm.on = false
	check(Spacing.step(0.0, 10.0, 0.016) < 1.0, "and eased to otherwise")


func test_what_loops_is_the_same_three_seconds_later() -> void:
	Calm.on = true
	var moon := FleetMoons.Moon.new()
	moon.jobs = 3
	var spot := FederationShow.Spot.new()
	spot.instance = Federation.Instance.new()
	spot.instance.evaluations.append(Federation.Evaluation.new())
	var packet := SolverShow.Packet.new()
	packet.index = 2
	for now in [5.0, 41.3]:
		equal(EffectsOverlay.selection_shapes(12.0, now), EffectsOverlay.selection_shapes(12.0, now + LATER), "the selection marker")
		near(LinkDashes.phase(now), LinkDashes.phase(now + LATER), 1e-6, "the dashes of a link")
		equal(FleetMoons.motes(moon, now), FleetMoons.motes(moon, now + LATER), "the motes of a host's jobs")
		near(FederationShow.turn(spot, now), FederationShow.turn(spot, now + LATER), 1e-6, "an instance's ring")
		near(SolverShow.round_of(packet, now), SolverShow.round_of(packet, now + LATER), 1e-6, "a packet's round")
		check(SolverShow.landed_at(SolverShow.round_of(packet, now)) and not SolverShow.linked(SolverShow.round_of(packet, now)), "a packet stands at its node")
		equal(Satellite.beacon(Calm.beat(now), 0.0), Satellite.beacon(Calm.beat(now + LATER), 0.0), "a cache's beacon")
	var flight := FederationShow.Flight.new()
	flight.born = 1.0
	near(FederationShow.progress(flight, 1.5), -1.0, 1e-6, "nothing flies between the instances")
	equal(Detection.decoded("worker-one", 0.6, 7), "worker-one", "a name is not decoded letter by letter")
	check(Detection.holding(Detection.STILL_AGE), "a detection is drawn decoded and holding")
	near(Detection.distortion(Detection.STILL_AGE, 7), 0.0, 1e-6, "and tears nothing")
	Calm.on = false
	check(not is_equal_approx(LinkDashes.phase(5.0), LinkDashes.phase(5.0 + 0.3)), "they move otherwise")
	check(FleetMoons.motes(moon, 5.0) != FleetMoons.motes(moon, 5.0 + LATER))
	check(Detection.decoded("worker-one", 0.6, 7) != "worker-one")


func test_the_bodies_stand_on_their_orbits() -> void:
	Calm.on = true
	var orbit := Orbit.new(2.0, 0.3, 0.0, 1.0, 0.7)
	orbit.advance(0.5)
	near(orbit.phase, 0.7, 1e-6, "a body stays where it is on its orbit")
	check(FleetMoons.place_on(10.0, 0, 0.0, 5.0).is_equal_approx(FleetMoons.place_on(10.0, 0, 0.0, 5.0 + LATER)), "a host on its pool's ring")
	check(FleetMoons.place_turned(Vector3.ZERO, 3.0, 0.4, 5.0).is_equal_approx(FleetMoons.place_turned(Vector3.ZERO, 3.0, 0.4, 5.0 + LATER)), "a host round its worker")
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 5.0}))
	world.apply(Effects.EvaluationChanged.new("e1", "building", "ci-smoke"))
	world.update(0.1)
	var worker: Vector3 = world.workers["w1"].position
	var evaluation: Vector3 = world.evaluations["e1"].position
	world.update(LATER)
	check(world.workers["w1"].position.is_equal_approx(worker), "a worker does not go round the sun")
	check(world.evaluations["e1"].position.is_equal_approx(evaluation), "an evaluation stays on its lane")
	world.apply(Effects.WorkersConnected.new({"w1": 5.0, "w2": 5.0}))
	world.update(0.1)
	check(world.workers.has("w2") and world.workers["w2"].position != world.workers["w1"].position, "a new worker takes its place")
	Calm.on = false
	orbit.advance(0.5)
	near(orbit.phase, 1.2, 1e-6, "and goes round otherwise")
	worker = world.workers["w1"].position
	world.update(LATER)
	check(not world.workers["w1"].position.is_equal_approx(worker))


func test_the_planner_rings_stand_and_no_reticle_goes_round() -> void:
	Calm.on = true
	var show := SolverShow.new()
	show.observe(plan("a"), 10.0)
	var before := []
	var after := []
	for step in 80:
		var now := 10.0 + step * 0.1
		show.update(0.1, now)
		var seen := [show.clicks, show.open, show.scan_id, show.host_scan_id, show.spinning(now), show.flash(now, 0.5), show.front(now), show.turn(now), show.lean_at(now + 1.0)]
		for ring in SolverShow.RINGS:
			seen.append_array([show.spin_at(ring, now), show.tumble_at(ring, now)])
		if step == 0:
			before = seen
		after = seen
	equal(after, before, "nothing of the rings changed in eight seconds")
	equal([show.clicks, show.open, show.host_scan_id], [0, false, ""])
	equal([show.scan_id, show.lock(18.0), show.readout(18.0)], ["w1", 1.0, SolverShow.READOUT], "the reticle stands on the first node, shut, every mark lit: it does not go round")
	check(show.marks["w2"].wants_release and show.ghosts.size() == 2, "the plan's marks and added nodes are there")
	Calm.on = false
	for step in 80:
		show.update(0.1, 18.0 + step * 0.1)
	check(show.clicks > 0 and show.scan_id != "", "they click and scan otherwise")


func test_a_new_plan_shows_the_next_pool_at_once() -> void:
	Calm.on = true
	var show := SolverShow.new()
	show.observe(plan("a"), 1.0)
	var pools := maxi(show.readings.size(), 1)
	var first := show.cursor
	show.observe(plan("a"), 2.0)
	equal(show.cursor, first, "the same plan: the same pool")
	show.observe(plan("b"), 3.0)
	equal(show.cursor, (first + 1) % pools, "a new plan: the next pool, without a click")
	Calm.on = false


func test_what_flies_has_landed_before_it_is_drawn() -> void:
	Calm.on = true
	var world := World.new()
	var landed := [0]
	var arrive := func() -> void: landed[0] += 1
	var here := func() -> Vector3: return Vector3.ZERO
	var there := func() -> Vector3: return Vector3(10, 0, 0)
	world.spawn_comet_along_points([here, there, here, there], Color.WHITE, 0.1, 3.0, 0.2, arrive, "", 1.5)
	world.spawn(Spark.burst(Vector3.ZERO, Color.WHITE, 6, 1.0, 5.0))
	world.spawn([Ripple.new(here, Color.WHITE, 2.0, 4.0)])
	world.update(0.016)
	equal(landed[0], 1, "a comet of three legs that waits has arrived in one frame")
	check(world.fx.is_empty(), "no comet, spark or ripple is left to draw")
	equal([world.comets_live, world.sparks], [0, 0])
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.workers["w1"].heat = 0.0
	world.update(0.016)
	check(world.fx.is_empty() and world.workers["w1"].heat > 0.0, "a message warms its worker without a flight")
	var electron := Electron.new("a", here, Orbit.new(0.0, 0.0, 0.0, 0.0), Vector3(4, 0, 0))
	electron.jump("b", there, Orbit.new(0.0, 0.0, 0.0, 0.0), 2.0)
	electron.update(0.016)
	check(electron.position.is_equal_approx(Vector3(10, 0, 0)) and electron.trail.size() <= 1, "a body is at its new host at once, without a trail")
	Calm.on = false
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.update(0.016)
	check(not world.fx.is_empty(), "a comet flies otherwise")


func test_a_healer_event_stands_and_a_cost_is_its_new_number() -> void:
	Calm.on = true
	near(HealerShow.stitch(HealerShow.still_age(Healer.RETRY)), 1.0, 1e-4, "a mend's ring is whole")
	check(HealerShow.fade(HealerShow.still_age(Healer.DECLINED)) > 0.5, "a decline's ring is there")
	var costs := CostEase.new()
	costs.observe([{"kind": "sun", "id": "s", "value": 1.0, "rate": 2.0}])
	costs.observe([{"kind": "sun", "id": "s", "value": 5.0, "rate": 8.0}])
	costs.step(0.016)
	near(costs.value_of("sun", "s"), 5.0, 1e-4, "a cost is its new number at once")
	near(costs.rate_of("sun", "s"), 8.0, 1e-4)
	Calm.on = false


## Forty seconds of the demo's scene on a still screen: after every frame nothing is in flight
## and the planner's rings and reticles have not moved, while the scene's own changes arrive.
func test_the_demo_plays_on_a_still_screen_with_nothing_in_flight() -> void:
	Calm.on = true
	var source := DemoSource.new(0, 1.0)
	var world := World.new()
	var show := SolverShow.new()
	source.effects_ready.connect(func(effects: Array) -> void:
		for effect in effects:
			world.apply(effect))
	source.event_received.connect(func(event: Dictionary) -> void:
		for effect in EventParser.parse(event):
			world.apply(effect))
	source.fleet_ready.connect(func(fleet: Fleet) -> void: show.observe(fleet.solver, world.time, fleet.hosts))
	var flying := 0
	var moved := 0
	for frame in 400:
		source.step(0.1)
		world.update(0.1)
		show.update(0.1, world.time)
		flying += world.fx.size()
		var shut := true
		for target in show.targets(world.time):
			shut = shut and target["lock"] == 1.0 and target["lit"] == SolverShow.READOUT
		if show.clicks != 0 or show.open or not shut or show.spinning(world.time):
			moved += 1
	equal(flying, 0, "no comet, spark, flare or wave was left to draw in any frame")
	equal(moved, 0, "the planner's rings and reticles stood in every frame")
	check(world.workers.size() > 0 and world.evaluations.size() > 0, "the scene's workers and evaluations are there")
	check(show.any() and show.solves > 0, "and the planner's plans arrived")
	Calm.on = false
	source.free()

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func instance(id: String, node: String, rows: int = 0, pushed: int = 0, evaluations: Array = [], state: String = "connected") -> Dictionary:
	var held := []
	for evaluation in evaluations:
		held.append({"id": evaluation, "status": "building", "builds": {"queued": 4, "building": 2, "done": 3, "substituted": 1, "failed": 0}})
	return {"id": id, "node": node, "worker": {"id": "w-" + id, "name": "worker", "connected": true}, "state": state, "last_seen_secs": 1.0,
		"evaluations": held, "building": [{"name": "a"}, {"name": "b"}] if not held.is_empty() else [], "queue_depth": 4 * held.size(), "claims_held": 2,
		"pushes": {"in_flight": {"paths": 0, "bytes": 0}, "queued_paths": 0, "done_paths": pushed, "done_bytes": pushed * 1000, "failed_attempts": 0},
		"statistics": {"rows_sent": rows, "rows_queued": 3 if state != "connected" else 0},
		"dedup": {"waits": 2, "cache_hits": 1, "built_here": 5, "failed_open": 0}}


static func document(instances: Array, events: Array = []) -> Dictionary:
	return {"version": 1, "generated_at": 100.0, "dispatcher": {"id": "dispatcher", "state": "up", "cache": "main", "evaluations_dispatched": 3, "claims_open": 4, "statistics_rows": 9},
		"instances": instances, "dedup_events": events}


static func event(at: float, kind: String, waiting: String, building: String) -> Dictionary:
	return {"at": at, "kind": kind, "path_hash": "h%s" % at, "name": "tree", "waiting_instance": waiting, "building_instance": building}


func test_a_federation_parses_from_the_feeds_object_and_from_a_document_that_is_one() -> void:
	var plain := document([instance("n0", "node-1", 5, 2, ["e1"]), instance("n1", "node-2", 0, 0, [], "lost"), instance("n0", "twice"), {"node": "nameless"}],
		[event(1.0, "wait", "n0", "n1"), event(2.0, "reuse", "n0", "n1"), event(3.0, "wait", "n0", "n0"), event(4.0, "wait", "", "n1")])
	for federation in [Federation.parse(plain), Fleet.parse(plain).federation, Fleet.parse({"polled_at": "x", "federation": plain}).federation]:
		check(federation.known)
		equal(federation.instances.size(), 2, "an instance without an id or with one seen before is none")
		equal(federation.cache, "main")
		check(federation.dispatcher_up)
		var first: Federation.Instance = federation.instance("n0")
		equal([first.node, first.worker_id, first.state, first.building, first.queue_depth, first.rows_sent, first.pushed_paths, first.waits], ["node-1", "w-n0", "connected", 2, 4, 5, 2, 2])
		equal(first.evaluations.size(), 1)
		equal(first.evaluations[0].total(), 10)
		near(first.evaluations[0].progress(), 0.4)
		equal(federation.instance("n1").state, Federation.LOST)
		equal(federation.dedup_events.size(), 2, "an event that names one instance twice, or none, is no dedup")
		equal(federation.dedup_events[1].kind, Federation.REUSE)
	check(Fleet.is_feed(plain), "a federation's document answers as a feed")
	check(not Fleet.parse({"polled_at": "x", "nodes": []}).federation.known)
	check(not Federation.parse("nonsense").known)
	check(not Federation.parse({"known": false, "dispatcher": {}, "instances": []}).known)
	var odd := Federation.parse(document([{"id": "n9", "state": "sideways", "worker": "none", "pushes": 3}]))
	equal(odd.instances[0].state, Federation.CONNECTED, "a state the console does not know is no alarm")


func test_every_instance_is_a_spot_and_one_the_feed_drops_leaves() -> void:
	var show := FederationShow.new()
	show.observe(Federation.parse(document([instance("n1", "b"), instance("n0", "a"), instance("n10", "c")])), 0.0)
	equal(show.spots.size(), 3)
	equal([show.spots["n0"].slot, show.spots["n1"].slot, show.spots["n10"].slot], [0, 1, 2], "in the order of their ids, the numbers as numbers")
	check(not show.any(), "nothing before it has eased in")
	show.update(5.0, 5.0)
	check(show.any())
	near(show.spots["n0"].alpha, 1.0)
	show.observe(Federation.parse(document([instance("n0", "a")])), 6.0)
	show.update(5.0, 11.0)
	equal(show.spots.keys(), ["n0"])
	show.observe(Federation.new(), 12.0)
	show.update(5.0, 17.0)
	check(show.spots.is_empty() and not show.any(), "a feed without a federation shows none")


func test_statistics_stream_while_rows_are_sent_and_stand_still_while_they_are_held_up() -> void:
	var show := FederationShow.new()
	show.observe(Federation.parse(document([instance("n0", "a", 5)])), 0.0)
	var spot: FederationShow.Spot = show.spots["n0"]
	check(not show.streaming(spot, 0.1), "the rows a console finds when it connects are history")
	show.observe(Federation.parse(document([instance("n0", "a", 5)])), 5.0)
	check(not show.streaming(spot, 5.1), "no new row: no stream")
	show.observe(Federation.parse(document([instance("n0", "a", 8)])), 10.0)
	check(show.streaming(spot, 10.1))
	check(show.streaming(spot, 10.0 + FederationShow.STREAM_HOLD - 0.1))
	check(not show.streaming(spot, 10.0 + FederationShow.STREAM_HOLD + 0.1), "it ends a while after the last rows")
	show.observe(Federation.parse(document([instance("n0", "a", 9, 0, [], "lost")])), 12.0)
	check(spot.held and not show.streaming(spot, 12.1), "rows that wait at an instance out of sight do not flow")


func test_a_push_is_a_flight_to_the_cache_and_a_new_evaluation_one_from_the_dispatcher() -> void:
	var show := FederationShow.new()
	show.observe(Federation.parse(document([instance("n0", "a", 0, 10, ["e1"])])), 0.0)
	check(show.flights.is_empty(), "what was pushed and handed out before the console looked is history")
	show.observe(Federation.parse(document([instance("n0", "a", 0, 12, ["e1"])])), 5.0)
	equal(show.flights.size(), 2, "one per push finished since the feed's last word")
	equal(show.flights[0].kind, FederationShow.PUSH)
	near(FederationShow.progress(show.flights[1], 5.0), -1.0, 1e-4, "the second leaves a moment after the first")
	near(FederationShow.progress(show.flights[0], 5.0 + FederationShow.FLIGHT * 0.5), 0.5)
	show.observe(Federation.parse(document([instance("n0", "a", 0, 99, ["e1", "e2"])])), 10.0)
	var pushes := show.flights.filter(func(flight: FederationShow.Flight) -> bool: return flight.kind == FederationShow.PUSH and flight.born >= 10.0)
	equal(pushes.size(), FederationShow.FLIGHTS, "so many comets a node and word at most")
	equal(show.flights.filter(func(flight: FederationShow.Flight) -> bool: return flight.kind == FederationShow.HAND_OUT).size(), 1, "the evaluation that appeared at the instance")
	show.update(0.1, 10.0 + FederationShow.FLIGHT + FederationShow.FLIGHTS * FederationShow.STAGGER + 0.1)
	check(show.flights.is_empty(), "a flight is over when it has arrived")
	show.observe(Federation.parse(document([instance("n0", "a", 0, 120, ["e1", "e2"], "lost")])), 20.0)
	check(show.flights.is_empty(), "nothing flies from an instance the dispatcher has lost")


func test_a_dedup_is_a_line_that_pops_between_the_two_instances_once() -> void:
	var show := FederationShow.new()
	var pair := [instance("n0", "a"), instance("n1", "b")]
	show.observe(Federation.parse(document(pair, [event(1.0, "wait", "n0", "n1")])), 0.0)
	check(show.pops.is_empty(), "the events a console finds when it connects are history")
	show.observe(Federation.parse(document(pair, [event(1.0, "wait", "n0", "n1"), event(2.0, "wait", "n0", "n1"), event(2.5, "wait", "n0", "n1"), event(3.0, "reuse", "n1", "n0"), event(4.0, "wait", "n0", "gone")])), 5.0)
	equal(show.pops.size(), 2, "one line per pair and kind, however many events")
	equal([show.pops[0].kind, show.pops[0].waiting, show.pops[0].building, show.pops[0].count], [Federation.WAIT, "n0", "n1", 2])
	equal(show.pops[1].kind, Federation.REUSE)
	check(FederationShow.popped(show.pops[0], 5.01), "whole at once")
	check(not FederationShow.popped(show.pops[1], 5.01), "the next a moment later")
	check(not FederationShow.popped(show.pops[0], 5.0 + FederationShow.POP * 0.75), "one blink before it goes")
	check(not FederationShow.popped(show.pops[0], 5.0 + FederationShow.POP + 0.01))
	show.observe(Federation.parse(document(pair, [event(2.0, "wait", "n0", "n1"), event(3.0, "reuse", "n1", "n0")])), 10.0)
	show.update(0.1, 10.0)
	check(show.pops.is_empty(), "an event is told once")


func test_a_lost_instance_and_one_that_catches_up_are_told_apart() -> void:
	var show := FederationShow.new()
	show.observe(Federation.parse(document([instance("n0", "a", 0, 0, ["e1"], "lost"), instance("n1", "b", 0, 0, ["e2"], "reconciling"), instance("n2", "c", 0, 0, ["e3"])])), 0.0)
	show.update(5.0, 5.0)
	equal([show.spots["n0"].lost, show.spots["n0"].reconciling, show.spots["n0"].heat], [1.0, 0.0, 0.0], "out of sight: nothing of it is known to run")
	equal([show.spots["n1"].lost, show.spots["n1"].reconciling], [0.0, 1.0])
	equal([show.spots["n2"].lost, show.spots["n2"].reconciling, show.spots["n2"].heat], [0.0, 0.0, 1.0])
	near(FederationShow.turn(show.spots["n0"], 3.0), FederationShow.turn(show.spots["n0"], 9.0), 1e-4, "a lost instance's ring stands still")
	check(FederationShow.turn(show.spots["n2"], 9.0) > FederationShow.turn(show.spots["n2"], 3.0), "one that holds an evaluation clicks round")


func test_a_node_stands_on_its_fleet_host_or_on_the_federations_ring_and_carries_two_things() -> void:
	var show := FederationShow.new()
	show.observe(Federation.parse(document([instance("n0", "host-a"), instance("n1", "elsewhere"), instance("n2", "nowhere")])), 0.0)
	show.update(5.0, 5.0)
	var centre := Vector3(1, 0, 2)
	show.place({"host-a": [Vector3(30, 1, 5), 0.9]}, 40.0, centre, 0.1, 5.0)
	var hosted: FederationShow.Spot = show.spots["n0"]
	check(hosted.hosted and hosted.position == Vector3(30, 1, 5), "on the host of its node's name")
	near(hosted.size, 0.9)
	for id in ["n1", "n2"]:
		var spot: FederationShow.Spot = show.spots[id]
		check(not spot.hosted)
		near(spot.position.distance_to(centre), 40.0, 1e-3, "on the federation's own ring")
		near(spot.size, FederationShow.NODE)
	check(show.spots["n1"].position.distance_to(show.spots["n2"].position) > 40.0, "spread round it")
	for eye in [Vector3(0, 60, 120), Vector3(100, 2, -40), Vector3(30, 200, 5.1)]:
		for spot in show.spots.values():
			var seats := FederationShow.seats(spot, eye)
			var core: Vector3 = seats["core"]
			var worker: Vector3 = seats["worker"]
			check(core.distance_to(worker) > spot.size, "the instance and its worker are two things side by side")
			check(core.distance_to(spot.position) < spot.size * 1.6 and worker.distance_to(spot.position) < spot.size * 1.6, "both on the one node")
			check(core.distance_to(eye) < spot.position.distance_to(eye) and worker.distance_to(eye) < spot.position.distance_to(eye), "on the side of the body the eye sees")
			check((worker - core).dot(seats["right"]) > 0.0, "the worker to the right of its instance from every side")


func test_the_queues_marks_grow_as_the_queue_doubles() -> void:
	equal([FederationShow.queue_marks(0), FederationShow.queue_marks(1), FederationShow.queue_marks(2), FederationShow.queue_marks(5), FederationShow.queue_marks(20), FederationShow.queue_marks(100000)],
		[0, 1, 2, 3, 5, FederationShow.QUEUE_MARKS])


func test_the_view_draws_an_instance_and_its_worker_on_every_node_and_nothing_without_a_federation() -> void:
	var world := World.new()
	var view := WorldView.new()
	view._ready()
	view.draw(world, Vector3(0, 60, 120))
	var plain := [view.bodies._count, view.planets._count, view.fleet_moons._count, view.ribbons._count]
	var show := FederationShow.new()
	var word := [instance("n0", "a", 0, 0, ["e1", "e2"]), instance("n1", "b", 0, 0, [], "lost")]
	show.observe(Federation.parse(document(word)), -2.0)
	show.observe(Federation.parse(document([instance("n0", "a", 4, 2, ["e1", "e2"]), word[1]], [event(9.0, "wait", "n0", "n1")])), -1.0)
	show.update(5.0, world.time)
	show.place({}, world.worker_ring, World.server_position(), 0.1, world.time)
	view.federation = show
	view.draw(world, Vector3(0, 60, 120))
	equal(view.planets._count - plain[1], 2, "a worker on each node")
	equal(view.fleet_moons._count - plain[2], 2, "a body for each node the fleet draws none for")
	check(view.bodies._count - plain[0] >= 2 + 2 + 2, "each instance's sun, the evaluations and the builds at the one that works: %d" % (view.bodies._count - plain[0]))
	check(view.comets._count >= 1, "a push flies to the cache")
	check(view.activity_lanes._count >= 1, "statistics stream to the dispatcher")
	check(view.ribbons._count > plain[3])
	show.place({"a": [Vector3(20, 0, 0), 1.0], "b": [Vector3(-20, 0, 0), 1.0]}, world.worker_ring, World.server_position(), 0.1, world.time)
	view.draw(world, Vector3(0, 60, 120))
	equal(view.fleet_moons._count - plain[2], 0, "a node that is a host of the fleet is that host's body")
	equal(view.planets._count - plain[1], 2, "and still carries the instance and its worker")
	view.free()


func test_the_demos_federated_act_plays_the_same_from_a_seed_and_shows_every_part() -> void:
	var act := DemoFederation.new(7)
	var twin := DemoFederation.new(7)
	var seen := {}
	var states := {}
	for step in 600:
		act.advance(0.5, ["x86-0", "x86-1", "arm-0"])
		twin.advance(0.5, ["x86-0", "x86-1", "arm-0"])
		var federation := Federation.parse(act.document())
		check(federation.known)
		for item in federation.instances:
			states[item.state] = true
			if item.building > 0:
				seen["building"] = true
			if item.pushed_paths > 0:
				seen["pushed"] = true
			if item.rows_queued > 0:
				seen["held"] = true
		for event in federation.dedup_events:
			seen[event.kind] = true
	equal(JSON.stringify(act.document()), JSON.stringify(twin.document()), "the same seed, the same scene")
	equal(Federation.parse(act.document()).instances.size(), 3, "an instance on every host of the fleet")
	for part in ["building", "pushed", "held", Federation.WAIT, Federation.REUSE]:
		check(seen.has(part), "the act shows %s" % part)
	for state in [Federation.CONNECTED, Federation.LOST, Federation.RECONCILING]:
		check(states.has(state), "an instance is %s at some time" % state)
	check(act.dispatched > 10, "the dispatcher keeps handing out")
	var own := DemoFederation.new(1)
	own.advance(1.0)
	equal(own.nodes.size(), DemoFederation.OWN, "nodes of its own while the fleet has no host")


func test_demo_federation_is_a_word_after_the_demo_flag() -> void:
	check(Cli.parse(PackedStringArray(["--demo", "federation"])).demo_federation)
	check(Cli.parse(PackedStringArray(["--demo", "federation"])).demo)
	check(not Cli.parse(PackedStringArray(["--demo"])).demo_federation)
	check(not Cli.parse(PackedStringArray(["--demo", "--calm"])).demo_federation)
	equal(Cli.parse(PackedStringArray(["--demo", "federation", "--demo-seed", "3"])).demo_seed, 3)


func test_an_instance_and_its_worker_keep_a_least_size_on_the_screen() -> void:
	near(WorldView.federation_size(2.6, 10.0), 2.6, 1e-4, "the body's own measure from close")
	var far := WorldView.federation_size(0.6, 200.0)
	near(far, WorldView.FEDERATION_PIXELS * WorldView.SOLVER_PIXEL * 200.0, 1e-4, "never under so many pixels from far")
	check(far > 0.6)
	var spot := FederationShow.Spot.new()
	spot.position = Vector3(40, 0, 0)
	spot.size = 0.6
	var seats := FederationShow.seats(spot, Vector3(0, 80, 180), far)
	check(seats["core"].distance_to(seats["worker"]) > far, "and still two things side by side at that measure")

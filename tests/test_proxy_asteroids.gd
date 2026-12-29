# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func step(world: World, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		world.update(dt)


func apply_event(world: World, name: String, content: Dictionary) -> void:
	for effect in EventParser.parse({"event": name, "content": content}):
		world.apply(effect)


func connect_proxy(world: World, proxy: String) -> void:
	apply_event(world, "worker.connected", {"worker_id": proxy, "manages_workers": true, "proxy_worker_id": null})


func add_worker(world: World, worker: String, proxy: String) -> void:
	apply_event(world, "worker.connected", {"worker_id": worker, "manages_workers": false, "proxy_worker_id": proxy})


func connect_direct_worker(world: World, worker: String) -> void:
	apply_event(world, "worker.connected", {"worker_id": worker, "manages_workers": false, "proxy_worker_id": null})


func disconnect_worker(world: World, worker: String) -> void:
	apply_event(world, "worker.disconnected", {"worker_id": worker})


func fx_of(world: World, kind: Variant) -> Array:
	return world.fx.filter(func(effect): return is_instance_of(effect, kind))


func angle_between(a: Bodies.Worker, b: Bodies.Worker) -> float:
	return absf(wrapf(a.target - b.target, -PI, PI))


func fleet() -> World:
	var world := World.new()
	for proxy in ["p1", "p2"]:
		connect_proxy(world, proxy)
	for worker in ["a", "m", "q", "z"]:
		connect_direct_worker(world, worker)
	for index in 5:
		add_worker(world, "v%d" % index, "p1")
	for index in 3:
		add_worker(world, "x%d" % index, "p2")
	step(world, 8.0)
	return world


func test_a_proxy_without_workers_orbits_below_the_workers() -> void:
	var world := World.new()
	connect_proxy(world, "p1")
	connect_direct_worker(world, "w1")
	world.update(0.05)
	near(world.workers["p1"].position.length(), ProxyAsteroids.PROXY_RING, 0.01)
	near(world.workers["w1"].position.length(), World.WORKER_RING, 0.01)
	check(world.worker_label(world.workers["p1"]).begins_with("proxy "), "labelled as a proxy")


func test_added_workers_stay_on_the_normal_orbit_close_to_their_proxy() -> void:
	var world := fleet()
	var proxy: Bodies.Worker = world.workers["p1"]
	for index in 5:
		var worker: Bodies.Worker = world.workers["v%d" % index]
		near(worker.position.length(), world.worker_ring, 0.01, "on the workers' ring, not the proxy's orbit")
		check(angle_between(worker, proxy) <= ProxyAsteroids.MAX_NEIGHBOR_ANGLE * 2.0 + 1e-4, "v%d stays close" % index)
	near(angle_between(world.workers["v2"], proxy), 0.0, 1e-4, "centred on the proxy")


func test_no_other_body_sits_between_the_workers_of_a_proxy() -> void:
	var world := fleet()
	var span := angle_between(world.workers["v0"], world.workers["v4"]) / 2.0
	for id in world.workers:
		if id != "p1" and not id.begins_with("v"):
			check(angle_between(world.workers[id], world.workers["p1"]) > span + 0.1, "%s is outside" % id)


func test_many_workers_of_one_proxy_never_reach_around_the_sun() -> void:
	var world := World.new()
	for index in 60:
		add_worker(world, "v%02d" % index, "p1")
	check(angle_between(world.workers["v00"], world.workers["p1"]) <= ProxyAsteroids.MAX_WORKER_ANGLE_SPAN / 2.0 + 1e-4, "first")
	check(angle_between(world.workers["v59"], world.workers["p1"]) <= ProxyAsteroids.MAX_WORKER_ANGLE_SPAN / 2.0 + 1e-4, "last")


func test_an_added_worker_grows_out_of_its_proxy() -> void:
	var world := World.new()
	connect_proxy(world, "p1")
	step(world, 1.0)
	add_worker(world, "v1", "p1")
	world.update(0.01)
	var worker: Bodies.Worker = world.workers["v1"]
	check(worker.attach_amount < 0.05 and worker.position.distance_to(world.workers["p1"].position) < 0.5, "starts at the proxy")
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
	equal(worker.attach_amount, 1.0)


func test_a_removed_worker_shrinks_away_without_the_offline_glitch() -> void:
	var world := fleet()
	world.names["v1"] = "vm one"
	var worker: Bodies.Worker = world.workers["v1"]
	disconnect_worker(world, "v1")
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS / 2.0)
	check(worker.attach_amount > 0.0 and worker.attach_amount < 1.0, "shrinking")
	equal(worker.link, 1.0, "link never breaks")
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS)
	check(not world.workers.has("v1"), "gone")
	near(angle_between(world.workers["v0"], world.workers["v2"]), ProxyAsteroids.MAX_NEIGHBOR_ANGLE, 1e-4, "the gap closes")


func test_late_messages_and_disconnects_do_not_bring_a_removed_worker_back() -> void:
	var world := fleet()
	disconnect_worker(world, "v1")
	for index in 1000:
		world.apply(Effects.WorkerMessage.new("v1", false, "log_line", 10))
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
	step(world, World.MESSAGE_LAG)
	disconnect_worker(world, "v1")
	check(not world.workers.has("v1"), "stays removed")


func test_late_events_do_not_bring_a_removed_worker_back() -> void:
	for late in [
		Effects.WorkerMessage.new("v1", false, "log_line", 10),
		Effects.JobDispatched.new("v1", "e1", "d1"),
		Effects.VmChanged.new("v1", "vm1", "warm", ""),
	]:
		var world := fleet()
		disconnect_worker(world, "v1")
		step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
		world.apply(late)
		check(not world.workers.has("v1"), "stays removed")
		add_worker(world, "v1", "p1")
		step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
		world.apply(late)
		equal(world.workers["v1"].attach_amount, 1.0, "added again")


func test_a_proxy_that_reconnects_as_a_plain_worker_leaves_the_lower_orbit() -> void:
	var world := World.new()
	connect_proxy(world, "p1")
	disconnect_worker(world, "p1")
	connect_direct_worker(world, "p1")
	world.update(0.05)
	near(world.workers["p1"].position.length(), World.WORKER_RING, 0.01)


func test_jobs_of_a_removed_worker_return_to_their_evaluation() -> void:
	var world := fleet()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	world.apply(Effects.JobDispatched.new("v1", "e1", "d1", 0.0, 1, "build:d1"))
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	equal(build.electron.host, World.worker_host("v1"))
	disconnect_worker(world, "v1")
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
	equal(build.electron.host, World.evaluation_host("e1"))


func test_vms_of_a_removed_worker_leave_with_it() -> void:
	var world := fleet()
	world.apply(Effects.VmChanged.new("v1", "vm1", "warm", ""))
	disconnect_worker(world, "v1")
	step(world, ProxyAsteroids.WORKER_ATTACH_SECONDS + 0.1)
	check(world.vms.is_empty(), "no moon around a missing worker")


func test_a_lost_proxy_glitches_and_its_workers_leave_cleanly() -> void:
	var world := fleet()
	for id in ["p1", "v0", "v1", "v2", "v3", "v4"]:
		disconnect_worker(world, id)
	step(world, World.LINK_FADE + 0.1)
	equal(world.workers["p1"].link, 0.0)
	check(not world.workers.keys().any(func(id): return id.begins_with("v")), "its workers are gone")


func test_messages_pass_through_the_proxy_in_both_directions() -> void:
	for outbound in [true, false]:
		var world := fleet()
		world.apply(Effects.WorkerMessage.new("v1", outbound, "log_line", 10))
		var at_proxy: Vector3 = world.workers["p1"].position
		var at_worker: Vector3 = world.workers["v1"].position
		var ends := [Vector3.ZERO, at_worker] if outbound else [at_worker, Vector3.ZERO]
		var comet: Comet = fx_of(world, Comet)[0]
		equal([comet.source.call(), comet.target.call()], [ends[0], at_proxy])
		while fx_of(world, Comet).has(comet):
			world.update(0.01)
		comet = fx_of(world, Comet)[0]
		check(comet.source.call().is_equal_approx(world.workers["p1"].position), "leaves the proxy")
		check(comet.target.call().is_equal_approx(world.workers["v1"].position if outbound else Vector3.ZERO), "reaches its end")


func test_a_job_offer_and_its_reply_pass_through_the_proxy() -> void:
	var world := fleet()
	world.apply(Effects.WorkerMessage.new("v1", true, "job_offer", 151))
	world.apply(Effects.WorkerMessage.new("v1", false, "request_job_chunk", 0))
	var stops := []
	for i in 200:
		world.update(0.01)
		for wave in fx_of(world, Shockwave):
			var at: Vector3 = wave.anchor.call()
			var stop: String = "server" if at == Vector3.ZERO else "proxy" if at == world.workers["p1"].position else "worker"
			if stops.is_empty() or stops[-1] != stop:
				stops.append(stop)
	equal(stops, ["server", "proxy", "worker", "proxy"])


func test_the_worker_list_names_proxies_and_added_workers() -> void:
	var world := World.new()
	for effect in MetricsPoll.workers_connected([
		{"id": "p1", "cpu_usage_pct": null, "manages_workers": true, "via": null},
		{"id": "v1", "cpu_usage_pct": 20.0, "manages_workers": false, "via": {"worker_id": "p1", "display_name": "rack"}},
		{"id": "w1", "cpu_usage_pct": 10.0},
	]):
		world.apply(effect)
	equal([world.workers["p1"].is_proxy_worker, world.workers["v1"].proxy_worker_id, world.workers["w1"].proxy_worker_id], [true, "p1", ""])

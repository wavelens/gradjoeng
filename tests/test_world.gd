# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const FIXTURE := "res://events/1.log"


func fx_of(world: World, type: Variant) -> Array:
	return world.fx.filter(func(effect): return is_instance_of(effect, type))


func queued(evaluation: String, group: String = "") -> Effects.EvaluationChanged:
	return Effects.EvaluationChanged.new(evaluation, "queued", "", group)


func step(world: World, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		world.update(dt)


func test_worker_message_spawns_worker_and_comet() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	check(world.workers.has("w1"), "worker exists")
	equal(fx_of(world, Comet).size(), 1)


func test_comet_arrival_heats_worker() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.workers["w1"].heat = 0.0
	step(world, 1.0, 1.0 / 60)
	check(fx_of(world, Comet).is_empty(), "comet landed")
	check(world.workers["w1"].heat > 0.0, "worker heated")


func test_workers_are_spread_evenly() -> void:
	var world := World.new()
	for worker in ["a", "b", "c", "d"]:
		world.apply(Effects.WorkerMessage.new(worker, false, "request_job", 0))
	var targets := world.workers.values().map(func(w): return w.target)
	targets.sort()
	for i in range(1, targets.size()):
		near(targets[i] - targets[i - 1], TAU / 4)


func test_messages_of_the_same_job_stream_share_a_route() -> void:
	var world := World.new()
	for kind in ["log_chunk", "log_chunk", "nar_push", "nar_push"]:
		world.apply(Effects.WorkerMessage.new("w1", false, kind, 10, "eval:e1"))
	world.update(4 * World.MESSAGE_GAP)
	var comets := fx_of(world, Comet)
	equal([comets[0].bend, comets[0].duration], [comets[1].bend, comets[1].duration])
	equal([comets[2].bend, comets[2].duration], [comets[3].bend, comets[3].duration])
	check(comets[0].bend != comets[2].bend, "different kinds take different routes")


func test_evaluation_lifecycle_retires_after_linger() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued", "gobgp.nix"))
	equal(world.evaluations["e1"].label, "gobgp.nix")
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	check(not fx_of(world, Spark).is_empty() and not fx_of(world, Ripple).is_empty(), "celebration")
	world.update(World.EVAL_LINGER + World.EVAL_FADE / 2)
	check(0.0 < world.evaluations["e1"].alpha and world.evaluations["e1"].alpha < 1.0, "fading")
	world.update(World.EVAL_FADE)
	check(not world.evaluations.has("e1"), "retired")


func test_unfinished_builds_show_their_unannounced_evaluation() -> void:
	for state in ["queued", "building", "retrying"]:
		var world := World.new()
		world.apply(Effects.BuildChanged.new("b1", "e1", state, "d1"))
		equal([world.evaluations["e1"].phase, world.evaluations["e1"].builds.keys()], ["building", ["b1"]], state)


func test_finished_builds_and_builds_without_evaluation_spawn_no_sphere() -> void:
	var world := World.new()
	for state in ["created", "completed", "failed"]:
		world.apply(Effects.BuildChanged.new("b1", "e1", state, "d1"))
	world.apply(Effects.BuildChanged.new("b2", "", "queued", "d2"))
	check(world.evaluations.is_empty(), "no phantom evaluations: %s" % [world.evaluations.keys()])


func test_retired_evaluation_returns_with_its_next_build() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	step(world, World.EVAL_STALE + World.EVAL_FADE + 1.0, 1.0)
	check(not world.evaluations.has("e1"), "quiet evaluation is gone")
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1", 1.0, 1))
	world.apply(Effects.BuildChanged.new("b1", "", "building", "d1"))
	check(world.evaluations.has("e1"), "shown again")


func test_inactive_evaluations_fade_out_after_the_job_lists_were_read() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building"))
	world.apply(Effects.EvaluationChanged.new("e2", "building"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building"))
	world.update(2.0)
	world.apply(Effects.ActiveEvaluations.new({"e2": true}, 1.0, {}))
	step(world, World.EVAL_FADE + 0.5)
	equal(world.evaluations.keys(), ["e2"])


func test_evaluation_newer_than_the_job_lists_stays() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(0.5)
	world.apply(Effects.ActiveEvaluations.new({}, 1.0, {}))
	step(world, World.EVAL_FADE + 0.5)
	check(world.evaluations.has("e1"), "queued after the request")


func test_builds_missing_in_the_job_list_leave_their_worker() -> void:
	var world := World.new()
	for number in [1, 2, 3]:
		world.apply(Effects.BuildChanged.new("b%d" % number, "e1", "building", "d%d" % number))
	for derivation_build in ["d1", "d2"]:
		world.apply(Effects.JobDispatched.new("w1", "e1", derivation_build, 0.0, 1))
	world.update(2.0)
	world.apply(Effects.JobDispatched.new("w1", "e1", "d3", 0.0, 1))
	world.apply(Effects.ActiveEvaluations.new({"e1": true}, 1.0, {"d2": true}))
	var builds: Dictionary = world.evaluations["e1"].builds
	equal(["b1", "b2", "b3"].map(func(id: String): return builds[id].electron.host), [World.evaluation_host("e1"), World.worker_host("w1"), World.worker_host("w1")])
	equal(world.dispatched.keys(), ["d2", "d3"])


func test_idle_evaluation_despawns_after_30_seconds() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued"))
	step(world, 29.0, 1.0)
	check(world.evaluations.has("e1") and world.evaluations["e1"].alpha == 1.0, "still shown")
	step(world, 1.0 + World.EVAL_FADE + 0.5, 0.5)
	check(not world.evaluations.has("e1"), "despawned")


func test_finished_builds_fall_into_their_evaluation_and_failed_ones_fade_in_their_orbit() -> void:
	for state in ["completed", "substituted", "failed", "dependency_failed", "aborted", "timeout", "skipped"]:
		var world := World.new()
		world.apply(queued("e1"))
		world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
		world.apply(Effects.BuildChanged.new("b2", "e1", "queued", "d2"))
		world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
		world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
		step(world, 2.0)
		world.apply(Effects.BuildChanged.new("b1", "e1", state, "d1"))
		var evaluation: Bodies.Evaluation = world.evaluations["e1"]
		step(world, 1.6)
		var build: Bodies.Build = evaluation.builds["b1"]
		equal(build.electron.host, World.evaluation_host("e1"), state)
		if state in EventParser.BAD:
			check(build.dying and not build.absorbed and build.electron.orbit.radius > 0.0, "%s fades in its orbit" % state)
			equal(evaluation.visible_builds().map(func(b): return b.id), ["b1", "b2"], state)
			for i in int(World.DEAD_FADE) + 2:
				world.update(1.0)
				evaluation.idle = 0.0
			check(not evaluation.builds.has("b1"), "%s: the dot left a minute later" % state)
			equal(evaluation.state_counts.get(state, 0), 1, "%s: still counted" % state)
			continue
		near(build.position.distance_to(evaluation.position), 0.0, 0.01, state)
		check(build.absorbed, "%s absorbed" % state)
		equal(evaluation.visible_builds().map(func(b): return b.id), ["b2"], state)
		step(world, 1.4)
		equal(evaluation.builds.has("b1"), state != "substituted", "%s: only a substituted build (its output stored) leaves" % state)


func test_stale_evaluation_retires() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "created"))
	world.update(World.EVAL_STALE / 2)
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued"))
	world.update(World.EVAL_STALE / 2 + World.EVAL_FADE / 2)
	check(world.evaluations.has("e1"), "activity keeps it alive")
	world.update(World.EVAL_STALE)
	check(not world.evaluations.has("e1"), "stale retired")


func test_evaluation_slots_are_reused() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	world.update(World.EVAL_LINGER + World.EVAL_FADE + 1)
	world.apply(queued("e2"))
	equal(world.evaluations["e2"].slot, 0)


func test_build_failure_shakes_once() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "failed"))
	var sparks := fx_of(world, Spark).size()
	world.apply(Effects.BuildChanged.new("b1", "e1", "failed"))
	equal(fx_of(world, Spark).size(), sparks)
	check(world.shake > 0.0, "shakes")
	equal(world.evaluations["e1"].builds["b1"].state, "failed")


func test_build_without_evaluation_uses_known_owner() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued"))
	world.apply(Effects.BuildChanged.new("b1", "", "completed"))
	equal(world.evaluations["e1"].builds["b1"].state, "completed")


func test_evaluation_electron_orbits_server_then_hops_to_worker_and_back() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	equal(world.evaluations["e1"].electron.host, "server")
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	equal(world.evaluations["e1"].electron.host, "worker:w1")
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	equal(world.evaluations["e1"].electron.host, "server")


func test_build_electron_hops_to_worker_and_back() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	equal(build.electron.host, "evaluation:e1")
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	equal(build.electron.host, "worker:w1")
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "d1"))
	equal(build.electron.host, "evaluation:e1")


func test_shared_derivation_build_sends_one_build_to_the_worker() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(queued("e2"))
	world.apply(queued("e3"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b3", "e3", "building", "d9"))
	equal(world.evaluations["e1"].builds["b1"].electron.host, "worker:w1")
	equal(world.evaluations["e2"].builds["b2"].electron.host, "evaluation:e2")
	equal(world.evaluations["e3"].builds["b3"].electron.host, "evaluation:e3")
	check(not world.evaluations["e1"].builds.has("d1"), "no phantom build")


func test_shared_derivation_build_boards_the_build_of_its_assigned_evaluation() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(queued("e2"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e2", "d1"))
	equal(world.evaluations["e1"].builds["b1"].electron.host, "evaluation:e1")
	equal(world.evaluations["e2"].builds["b2"].electron.host, "worker:w1")


func test_reassigned_derivation_build_sends_the_previous_build_home() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(queued("e2"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	world.apply(Effects.JobDispatched.new("w2", "e2", "d1"))
	equal(world.evaluations["e1"].builds["b1"].electron.host, "evaluation:e1")
	equal(world.evaluations["e2"].builds["b2"].electron.host, "worker:w2")


func test_shared_derivation_build_redispatch_moves_the_same_build() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(queued("e2"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	world.apply(Effects.JobDispatched.new("w2", "e1", "d1"))
	world.apply(Effects.WorkerMessage.new("w2", false, "job_update", 10, "build:d1"))
	var hosts := world.electrons().map(func(e: Electron): return e.host).filter(func(h: String): return h.begins_with("worker:"))
	equal(hosts, ["worker:w2"])


func test_finished_builds_do_not_board_on_dispatch() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e2", "d1"))
	equal(world.evaluations["e1"].builds["b1"].electron.host, "evaluation:e1")


func test_finished_evaluation_calls_its_builds_home_and_an_aborted_one_drops_the_unfinished() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	equal(world.evaluations["e1"].builds["b1"].electron.host, "evaluation:e1")
	var aborted := World.new()
	aborted.apply(queued("e2"))
	aborted.apply(Effects.BuildChanged.new("b1", "e2", "building", "d1"))
	aborted.apply(Effects.JobDispatched.new("w1", "e2", "d1"))
	aborted.apply(Effects.EvaluationChanged.new("e2", "aborted"))
	equal([aborted.evaluations["e2"].builds.size(), aborted.evaluations["e2"].state_counts], [0, {"aborted": 1}], "the building dot left at once, counted as aborted")


func test_worker_orbits_are_shelled_and_stay_near_the_worker() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	for build in ["b0", "b1", "b2", "b3", "b4"]:
		world.apply(Effects.BuildChanged.new(build, "e1", "queued", "d" + build))
		world.apply(Effects.JobDispatched.new("w1", "e1", "d" + build))
	var builds: Dictionary = world.evaluations["e1"].builds
	check(builds["b0"].electron.orbit.radius < builds["b1"].electron.orbit.radius, "shelled")
	step(world, 3.0)
	for build in builds.values():
		check(build.position.distance_to(world.workers["w1"].position) <= World.WORKER_ORBIT_MAX + 0.01, "near worker")


func test_electrons_settle_on_their_host_orbit() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	step(world, 3.0)
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	near(evaluation.position.distance_to(world.workers["w1"].position), evaluation.electron.orbit.radius, 0.05)


func test_evaluations_orbit_inside_the_worker_ring() -> void:
	var world := World.new()
	for i in 12:
		world.apply(queued("e%d" % i))
	step(world, 1.0)
	for evaluation in world.evaluations.values():
		check(evaluation.position.length() < World.WORKER_RING - 4.0, "inside worker ring")
		check(evaluation.position.length() > World.SUN_RADIUS + 2.0, "clear of the sun")


func test_evaluation_build_orbits_hug_evaluation() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued"))
	var radius: float = world.evaluations["e1"].builds["b1"].electron.orbit.radius
	check(radius >= 0.5 and radius < 0.9, "build orbit radius %s" % radius)


func test_server_pulse_flashes_core_and_headlines_are_kept() -> void:
	var world := World.new()
	world.apply(Effects.ServerPulse.new("graph"))
	world.apply(Effects.Headline.new("hello", "good"))
	check(world.core_flash > 0.0, "flash")
	equal(world.headlines[0].text, "hello")


func test_fx_expire() -> void:
	var world := World.new()
	world.apply(Effects.ServerPulse.new("cache"))
	step(world, 15.0, 1.0 / 30)
	check(world.fx.is_empty(), "fx gone")


func orbits_share_path(first: Orbit, second: Orbit) -> bool:
	return is_equal_approx(first.radius, second.radius) and first.normal.is_equal_approx(second.normal) and is_equal_approx(first.speed, second.speed)


func flare_arc_points(flare: Flare, segments: int) -> Array:
	return range(segments + 1).map(func(index: int) -> Vector3:
		var s := float(index) / segments
		return flare.frame() * Vector3(1.0, (s - 0.5) * flare.spread, 0.0).normalized() * (flare.radius + sin(s * PI) * flare.lifted()))


func test_full_replay_is_stable() -> void:
	var world := World.new()
	for line in FileAccess.get_file_as_string(FIXTURE).split("\n", false):
		for effect in EventParser.parse(EventDecoder.decode(line)):
			world.apply(effect)
		world.update(1.0 / 60)
	check(not world.workers.is_empty(), "workers seen")


func test_caches_lie_on_a_flat_half_circle_above_the_system() -> void:
	for count in [1, 3, 12]:
		var world := World.new()
		for i in 8:
			world.worker_body("w%d" % i)
		for i in count:
			world.apply(Effects.CacheStored.new("c%02d" % i))
		for frame in 240:
			world.update(0.05)
		var ids := world.caches.keys()
		ids.sort()
		var positions := ids.map(func(id): return world.caches[id].position)
		var centre := Vector3(0.0, world.band_height, 0.0)
		near(world.band_height, world.height_goal(), 0.05, "at the height the world asks for")
		var radius: float = positions[0].distance_to(centre)
		near(radius, Bodies.band_radius(count), 1e-2, "on the band's circle")
		for i in count:
			near(positions[i].y, world.band_height, 1e-3, "flat")
			near(positions[i].distance_to(centre), radius, 1e-2, "on the arc")
			check(positions[i].z < 0.0, "behind the server")
			if i > 0:
				check(positions[i].distance_to(positions[i - 1]) >= World.CACHE_SPACING * 0.95, "spaced: %s" % positions[i].distance_to(positions[i - 1]))
		check(world.band_height > World.SUN_RADIUS + 3.0, "above the sun")
		var edge := world.worker_ring + world.pitch_goal() / 2.0
		var tilt := World.VIEW_PITCH
		var depth := world.band_goal() * World.VIEW_DEPTH
		var band_seen := (world.band_height * cos(tilt) - radius * sin(tilt)) / (depth - world.band_height * sin(tilt) - radius * cos(tilt))
		var edge_seen := edge * sin(tilt) / (depth + edge * cos(tilt))
		check(band_seen > edge_seen, "and high enough to be seen above the far edge of the workers' ring by the resting camera, on whichever side of the band a body is: %.1f" % world.band_height)
		check(world.band_height * cos(tilt) < (edge + radius) * sin(tilt) + World.BAND_RISE, "and no higher than that takes (the far edge is farther from the eye than the band, so it is seen lower): %.1f" % world.band_height)


func test_stored_nar_flies_from_server_into_its_cache_only() -> void:
	var world := World.new()
	world.apply(Effects.CachesListed.new({"c1": "main", "c2": "mirror"}))
	world.apply(Effects.CacheStored.new("c2"))
	var comets := fx_of(world, Comet)
	equal(comets.size(), 1)
	equal(comets[0].source.call(), World.server_position())
	equal(comets[0].target.call(), world.caches["c2"].position)


func offer(world: World, worker: String = "w1") -> void:
	world.apply(Effects.WorkerMessage.new(worker, true, "job_offer", 151))
	world.update(World.MESSAGE_GAP)


func answer(world: World, worker: String = "w1") -> void:
	world.apply(Effects.WorkerMessage.new(worker, false, "request_job_chunk", 0))
	world.update(World.MESSAGE_GAP)


func test_job_offer_sends_a_shockwave_from_the_server_to_the_worker() -> void:
	var world := World.new()
	offer(world)
	var waves := fx_of(world, Shockwave)
	equal(waves.size(), 1)
	equal(waves[0].anchor.call(), World.server_position())
	near(waves[0].reach, world.workers["w1"].position.length(), 0.01)
	check(fx_of(world, Comet).is_empty(), "scoring rides the wave, not a comet")


func reflections(world: World) -> Array:
	return fx_of(world, Shockwave).filter(func(wave): return wave.toward.is_valid())


func test_worker_reflects_only_once_its_scores_come_in() -> void:
	var world := World.new()
	offer(world)
	step(world, World.SHOCK_TIME + 0.1)
	check(reflections(world).is_empty(), "no scores, no reflection")
	answer(world)
	var waves := reflections(world)
	equal(waves.size(), 1)
	equal(waves[0].anchor.call(), world.workers["w1"].position)
	equal(waves[0].toward.call(), World.server_position())
	near(waves[0].reach, world.workers["w1"].position.length(), 0.01)


func test_reflection_is_an_eighth_circle_facing_the_server() -> void:
	var worker := Vector3(40, 0, 0)
	var wave := Shockwave.new(func() -> Vector3: return worker, Color.WHITE, 40.0, 1.0, Callable(), World.server_position, 1.0)
	wave.update(0.5)
	var arc := wave.arc(8)
	for point in arc:
		near(point.distance_to(worker), 20.0, 1e-3, "on the front")
		near(point.y, 0.0, 1e-4, "flat")
	near(arc[0].direction_to(worker).angle_to(arc[arc.size() - 1].direction_to(worker)), PI / 4, 1e-3, "eighth circle")
	near(arc[4].distance_to(World.server_position()), 20.0, 1e-3, "centred on the server")


func test_early_scores_reflect_when_the_wave_arrives() -> void:
	var world := World.new()
	offer(world)
	answer(world)
	check(reflections(world).is_empty(), "wave still travelling")
	step(world, World.SHOCK_TIME + 0.05, 0.01)
	equal(reflections(world).size(), 1)


func reflected_wave(score: float) -> Shockwave:
	var world := World.new()
	world.apply(queued("e1"))
	offer(world)
	answer(world)
	world.apply(Effects.JobDispatched.new("w1", "e1", "", score))
	step(world, World.SHOCK_TIME + 0.05, 0.01)
	return reflections(world)[0]


func test_shockwave_expands_from_the_server_at_constant_speed() -> void:
	var wave := Shockwave.new(World.server_position, Color.WHITE, 40.0, 1.0)
	wave.update(0.5)
	near(wave.radius, 20.0)
	check(wave.update(0.6) == false, "done once it reaches the ring")


func test_dispatch_score_shapes_the_reflection() -> void:
	var good := reflected_wave(3000.0)
	var bad := reflected_wave(20.0)
	check(good.strength > 0.8 and bad.strength < 0.2, "strength by score")
	check(good.color.g > good.color.r and bad.color.r > bad.color.g, "color by score")


func test_dispatch_alone_sends_no_shockwave() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "", 500.0))
	check(fx_of(world, Shockwave).is_empty(), "waves come from job offers")


func test_evaluations_of_same_group_share_orbit_path_in_formation() -> void:
	var world := World.new()
	world.apply(queued("e1", "p1"))
	world.apply(queued("e2", "p2"))
	world.apply(queued("e3", "p1"))
	world.update(0.05)
	var e1: Orbit = world.evaluations["e1"].electron.orbit
	var e2: Orbit = world.evaluations["e2"].electron.orbit
	var e3: Orbit = world.evaluations["e3"].electron.orbit
	check(orbits_share_path(e1, e3), "same group, same path")
	check(not orbits_share_path(e1, e2), "other group, other path")
	check(e1.phase != e3.phase, "spread along the path")


func test_late_group_moves_evaluation_onto_group_orbit() -> void:
	var world := World.new()
	world.apply(queued("e1", "p1"))
	world.apply(queued("e2"))
	world.apply(Effects.EvaluationChanged.new("e2", "", "", "p1"))
	equal(world.evaluations["e2"].slot, world.evaluations["e1"].slot)
	check(orbits_share_path(world.evaluations["e2"].electron.orbit, world.evaluations["e1"].electron.orbit), "joined group path")


func test_evaluation_returning_home_rejoins_group_orbit() -> void:
	var world := World.new()
	world.apply(queued("e1", "p1"))
	world.apply(queued("e2", "p1"))
	world.apply(Effects.JobDispatched.new("w1", "e2", ""))
	world.apply(Effects.EvaluationChanged.new("e2", "building", "", "p1"))
	check(orbits_share_path(world.evaluations["e2"].electron.orbit, world.evaluations["e1"].electron.orbit), "rejoined")


func test_created_builds_are_hidden_until_they_progress() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "created"))
	world.apply(Effects.BuildChanged.new("b2", "e1", "queued"))
	equal(world.evaluations["e1"].visible_builds().map(func(b): return b.id), ["b2"])


func test_substituted_build_arrives_on_comet_from_cache() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CacheStored.new("c1"))
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted"))
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	var comets := fx_of(world, Comet)
	equal(comets.size(), 1)
	equal(comets[0].source.call(), world.caches["c1"].position)
	equal(comets[0].color, Palette.state("substituted"), "a cache of the instance streaks in the state's colour")
	equal(world.substitutions, {"cache": 1})
	check(world.substituters.is_empty(), "no beacon appears for a cache of the instance")
	check(not build.visible and fx_of(world, Spark).is_empty(), "hidden until landing")
	world.update(comets[0].duration + 0.01)
	check(build.visible and not fx_of(world, Spark).is_empty(), "lands with burst")


func test_substituted_build_comes_only_from_caches_the_evaluation_uploaded_to() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b0", "e1", "building", "d0"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d0"))
	for cache in ["c1", "c2", "c3"]:
		world.apply(Effects.CacheStored.new(cache))
	for cache in ["c2", "c3"]:
		world.apply(Effects.PackageUploaded.new("e1", cache))
	world.apply(Effects.PackageUploaded.new("e2", "c1"))
	equal(world.evaluations["e1"].uploads.keys(), ["c2", "c3"])
	check(not world.evaluations.has("e2"), "an upload creates no evaluation")
	for i in 20:
		world.fx.clear()
		world.apply(Effects.BuildChanged.new("s%d" % i, "e1", "substituted"))
		check(fx_of(world, Comet)[0].source.call() != world.caches["c1"].position, "never from a cache without uploads")


func test_substituted_build_without_a_cache_or_feed_streaks_in_from_the_unresolved_beacon() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted"))
	var comet: Comet = fx_of(world, Comet)[0]
	equal(world.substituters.order, [Substituters.UNRESOLVED], "the unresolved beacon appears on first use")
	var entry: Substituters.Entry = world.substituters.entries[Substituters.UNRESOLVED]
	equal(comet.source.call(), entry.position, "from the unresolved beacon's stack in the cache band")
	equal(comet.color, entry.color, "in the beacon's own colour")
	equal(entry.color, Palette.SUBSTITUTER, "the first beacon wears the palette's first colour")
	near(comet.source.call().y, Bodies.CACHE_BAND_CENTER.y, 0.001, "the stack sits at the band's height")
	near(Vector2(comet.source.call().x, comet.source.call().z).length(), Bodies.CACHE_BAND_RADIUS, 0.001, "on the band's circle, beside the instance's caches")
	equal(world.substitutions, {"unresolved": 1})
	equal(Array(entry.recent), ["unresolved feed/b1"], "labelled by the build it came for")
	equal(entry.flash, 1.0, "the beacon pulses")
	world.update(1.0)
	check(entry.flash < 0.2, "and fades")


func substitution(build: String, name: String, source: String, kind: String, cache_id := "") -> Fleet.Substitution:
	var row := Fleet.Substitution.new()
	row.build = build
	row.name = name
	row.source = source
	row.kind = kind
	row.cache_id = cache_id
	return row


func test_feed_names_the_source_and_the_build_streaks_from_that_beacon() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CacheStored.new("c1"))
	world.observe_substitutions([substitution("d1", "hello-2.12", "cache.nixos.org", "upstream")])
	equal(world.substituters.order, ["cache.nixos.org"], "a source appears when the feed first names it")
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	var comet: Comet = fx_of(world, Comet)[0]
	var entry: Substituters.Entry = world.substituters.entries["cache.nixos.org"]
	equal(comet.source.call(), entry.position, "from the named source, not the cache of the instance")
	equal(comet.color, entry.color)
	equal([entry.count, Array(entry.recent)], [1, ["hello-2.12"]], "the beacon remembers what came from it")
	equal(world.substitutions, {"upstream": 1})


## A world past its initial state: the stream opened, the feed swept its substitutions since and
## the settle ran out, so a substitution seen now is live work.
static func settled(world: World) -> void:
	world.stream_opened()
	world.observe_substitutions([])
	world.update(World.INITIAL_SETTLE + 0.1)
	world.fx.clear()


func test_with_a_feed_a_build_waits_for_its_source_then_falls_back_to_a_labelled_unresolved_streak() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	settled(world)
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e1", "substituted", "d2"))
	check(fx_of(world, Comet).is_empty(), "nothing streaks before the feed names the source")
	check(world.evaluations["e1"].builds["b1"].incoming, "the build waits hidden")
	equal(world.pending_substitutions.keys(), ["d1", "d2"])
	world.observe_substitutions([substitution("d1", "zlib-1.3", "FlakeHub", "upstream")])
	equal(fx_of(world, Comet).size(), 1, "the row releases its build")
	equal(fx_of(world, Comet)[0].source.call(), world.substituters.entries["FlakeHub"].position)
	equal(world.pending_substitutions.keys(), ["d2"])
	world.update(World.SUBSTITUTION_GRACE + 0.1)
	check(world.pending_substitutions.is_empty(), "the grace runs out")
	equal(world.substituters.order, ["FlakeHub", Substituters.UNRESOLVED], "the unnamed build streaks from the unresolved beacon")
	equal(world.substitutions, {"upstream": 1, "unresolved": 1})
	equal(world.unnamed_streaks, {"d2": "unresolved feed/d2"}, "and is remembered with its label for a late row")
	equal(Array(world.substituters.entries[Substituters.UNRESOLVED].recent), ["unresolved feed/d2"])
	world.fx.clear()
	world.observe_substitutions([substitution("d2", "late-1.0", "FlakeHub", "upstream")])
	check(fx_of(world, Comet).is_empty(), "a late row flies nothing")
	var flakehub: Substituters.Entry = world.substituters.entries["FlakeHub"]
	equal([flakehub.count, Array(flakehub.recent)], [2, ["late-1.0", "zlib-1.3"]], "the late row's streak moves to its source")
	equal(world.substitutions, {"upstream": 2}, "the unresolved count goes with it")
	check(world.unnamed_streaks.is_empty())
	world.update(0.1)
	equal(world.substituters.order, ["FlakeHub"], "the unresolved beacon leaves once its last streak is named")
	check(World.SUBSTITUTION_GRACE >= 90.0, "the grace covers the bridge's 10 s sweep that can take a minute, and the 5 s poll")


func test_every_feed_row_variant_names_a_beacon_and_none_is_unknown() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CacheStored.new("c1"))
	var labelled := substitution("d3", "x-1", "unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa", "unresolved")
	labelled.method = "unresolved"
	labelled.label = labelled.source
	var logged := substitution("d4", "y-1", "mirror.example", "upstream")
	logged.method = "node-log"
	world.observe_substitutions([substitution("d1", "hello-2.12", "cache.nixos.org", "upstream"), substitution("d2", "bash-5.3", "our cache", "cache", "c1"), labelled, logged],
		[{"source": "cache.nixos.org", "kind": "upstream", "count": 1}, {"source": "our cache", "kind": "cache", "count": 1}, {"source": "unresolved", "kind": "unresolved", "count": 1}, {"source": "mirror.example", "kind": "upstream", "count": 1}])
	equal(world.substituters.order, ["cache.nixos.org", "our cache", Substituters.UNRESOLVED, "mirror.example"], "an upstream, a cache, the one unresolved beacon, a node-log source")
	for key in ["d1", "d2", "d3", "d4"]:
		world.apply(Effects.BuildChanged.new("b" + key, "e1", "substituted", key))
	equal(world.substitutions, {"upstream": 2, "cache": 1, "unresolved": 1})
	var entry: Substituters.Entry = world.substituters.entries[Substituters.UNRESOLVED]
	equal([entry.count, entry.total, Array(entry.recent)], [1, 1, ["x-1 · unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa"]], "the unresolved row keeps its identifying label")
	check(Header.legend(world).contains("unresolved ×1"), "the legend counts it: %s" % Header.legend(world))
	check(not Header.legend(world).contains("unknown"), "never an unknown source: %s" % Header.legend(world))
	equal(world.unnamed_streaks, {"d3": "x-1 · unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa"}, "a labelled streak waits for a row that names it")
	world.observe_substitutions([labelled], [{"source": "unresolved", "kind": "unresolved", "count": 1}])
	equal([entry.count, world.substitutions["unresolved"]], [1, 1], "the same unresolved row again changes nothing")
	world.fx.clear()
	world.observe_substitutions([substitution("d3", "x-1", "cache.nixos.org", "upstream")], [{"source": "cache.nixos.org", "kind": "upstream", "count": 2}])
	check(fx_of(world, Comet).is_empty(), "a later row that names it flies nothing")
	equal([entry.count, Array(entry.recent), world.substitutions.get("unresolved", 0), world.substituters.entries["cache.nixos.org"].count], [0, [], 0, 2], "the streak and its label move to the named source")
	equal(world.substitution_rows["d3"].kind, "upstream", "and the row remembered is the named one")
	check(world.unnamed_streaks.is_empty())


func test_unresolved_leaves_once_the_totals_omit_it_but_rows_alone_keep_the_counts() -> void:
	var world := World.new()
	world.observe_substitutions([], [{"source": "unresolved", "kind": "unresolved", "count": 2}])
	world.update(0.1)
	world.observe_substitutions([])
	world.update(0.1)
	equal(world.substituters.entries[Substituters.UNRESOLVED].total, 2, "a lean feed's rows carry no totals")
	world.observe_substitutions([], [])
	world.update(0.1)
	check(not world.substituters.entries.has(Substituters.UNRESOLVED), "the feed stopped listing it")


func test_feed_source_that_is_a_cache_of_the_instance_streaks_from_the_cache_body() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CacheStored.new("c1"))
	world.observe_substitutions([substitution("d1", "bash-5.3", "our cache", "cache", "c1")], [{"source": "our cache", "kind": "cache", "count": 7}])
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	var comet: Comet = fx_of(world, Comet)[0]
	equal(comet.source.call(), world.caches["c1"].position, "from the cache body the feed names")
	equal(comet.color, Palette.state("substituted"), "in the state's colour")
	var entry: Substituters.Entry = world.substituters.entries["our cache"]
	equal([entry.kind, entry.count, entry.total, entry.folded], ["cache", 1, 7, "c1"], "the source is counted on the cache body it is folded into, with the feed's total")
	check(Header.legend(world).contains("substituters: our cache ×7 (binary cache)"), "the legend lists the sources seen and says which is a cache body")


func test_a_source_named_like_a_binary_cache_is_that_cache_and_not_a_second_body() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CacheStored.new("c1"))
	world.names["c1"] = "Main Cache"
	world.observe_substitutions([substitution("d1", "bash-5.3", "Main Cache", "cache", "c1"), substitution("d2", "zlib-1.3", "cache.example.org", "upstream")], [{"source": "Main Cache", "kind": "cache", "count": 7}, {"source": "cache.example.org", "kind": "upstream", "count": 2}])
	equal(world.substituters.ordered().map(func(entry: Substituters.Entry) -> String: return entry.id), ["cache.example.org"], "one body for the cache, a stack for the other source only")
	equal(world.substituters.entries["Main Cache"].folded, "c1")
	equal(world.substituters.ordered()[0].position, Substituters.position_of(0, 1), "the one stack takes the band alone")
	world.observe_substitutions([substitution("d3", "x-1", "main cache", "upstream")])
	equal(world.substituters.entries["main cache"].folded, "c1", "the name alone folds it, case aside, whatever the kind")
	world.observe_substitutions([substitution("d4", "y-1", "Second", "cache", "c2")])
	equal(world.substituters.entries["Second"].folded, "", "no body for the second cache yet: a stack of its own for now")
	equal(world.substituters.ordered().size(), 2)
	world.apply(Effects.CacheStored.new("c2"))
	world.names["c2"] = "Second"
	world.observe_substitutions([])
	equal(world.substituters.entries["Second"].folded, "c2", "the cache body and its name came: folded in")
	equal(world.substituters.ordered().size(), 1)
	world.fx.clear()
	world.caches["c1"].flash = 0.0
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	var comet: Comet = fx_of(world, Comet)[0]
	equal(comet.source.call(), world.caches["c1"].position, "the streak leaves the cache body")
	equal(world.caches["c1"].flash, 1.0, "and lights it")
	equal([world.substituters.entries["Main Cache"].count, Array(world.substituters.entries["Main Cache"].recent)], [1, ["bash-5.3"]], "counted on the folded source")
	world.update(0.1)
	equal(world.substituters.entries["Main Cache"].position, world.caches["c1"].position, "an event naming the source lands on the cache body")
	var facts := Array(Celestials.facts(world, Celestials.describe(world, null, "cache", "c1")))
	check(facts.any(func(line: String) -> bool: return line.contains("bash-5.3")), "the cache's facts carry what came from it: %s" % "; ".join(facts))
	check(facts.any(func(line: String) -> bool: return line.contains("×7 substituted from here")), "and the feed's count")
	check(Header.legend(world).contains("Main Cache ×7 (binary cache)"), "the legend still counts it and says what it is")
	equal(world.substituters.folded_count("c1"), 7)


func test_banner_fades_in_when_workers_idle_and_hides_when_busy() -> void:
	var world := World.new()
	equal(world.banner, 0.0)
	world.update(World.CALM_DELAY + World.CALM_FADE)
	equal(world.banner, 1.0)
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	world.update(0.1)
	equal(world.banner, 0.0)


func test_banner_waits_thirty_seconds() -> void:
	var world := World.new()
	world.update(29.0)
	equal(world.banner, 0.0)


func test_banner_hides_on_nar_and_log_pushes() -> void:
	for kind in ["nar_push", "log_chunk"]:
		var world := World.new()
		world.update(World.CALM_DELAY + World.CALM_FADE)
		world.apply(Effects.WorkerMessage.new("w1", false, kind, 10))
		world.update(0.1)
		equal(world.banner, 0.0, kind)


func test_evaluation_on_a_worker_stays_while_it_evaluates() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	world.apply(Effects.EvaluationChanged.new("e1", "evaluating"))
	step(world, World.EVAL_STALE + World.EVAL_FADE + 5.0, 1.0)
	check(world.evaluations.has("e1"), "evaluation stays while on the worker")


func test_job_messages_keep_their_evaluation_awake() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	step(world, World.EVAL_STALE - 1.0, 1.0)
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 10, "eval:e1"))
	equal(world.evaluations["e1"].idle, 0.0)


func test_building_build_keeps_evaluation_alive() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building"))
	step(world, World.EVAL_STALE + World.EVAL_FADE + 1.0, 1.0)
	check(world.evaluations.has("e1"), "evaluation stays while building")


func test_evaluating_evaluation_boards_worker_from_job_message() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "evaluating"))
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 10, "eval:e1"))
	equal(world.evaluations["e1"].electron.host, World.worker_host("w1"))


func test_finished_evaluation_ignores_late_job_message() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	world.apply(Effects.WorkerMessage.new("w1", false, "job_completed", 10, "eval:e1"))
	equal(world.evaluations["e1"].electron.host, World.SERVER)


func test_job_message_of_unassigned_build_waits_for_its_evaluation() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(queued("e2"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b2", "e2", "building", "d1"))
	world.apply(Effects.WorkerMessage.new("w1", false, "job_update", 10, "build:d1"))
	var hosts := world.electrons().map(func(e: Electron): return e.host).filter(func(h: String): return h.begins_with("worker:"))
	equal(hosts, [])
	world.apply(Effects.JobDispatched.new("w1", "e2", "d1"))
	equal(world.evaluations["e2"].builds["b2"].electron.host, World.worker_host("w1"))


func test_average_worker_network_ignores_workers_without_samples() -> void:
	var world := World.new()
	world.apply(Effects.WorkerNetwork.new("w0", 90.0))
	check(world.workers.is_empty(), "samples of unknown workers are dropped")
	world.apply(Effects.WorkersConnected.new({"w1": null, "w2": null, "w3": null}))
	equal(world.average_network(), null)
	world.apply(Effects.WorkerNetwork.new("w1", 10.0))
	world.apply(Effects.WorkerNetwork.new("w2", 30.0))
	world.apply(Effects.WorkerNetwork.new("w3", null))
	equal(world.average_network(), 20.0)


func test_disconnected_worker_loses_its_link_and_regains_it() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 10.0}))
	var worker: Bodies.Worker = world.workers["w1"]
	equal([worker.connected, worker.link], [true, 1.0])
	world.apply(Effects.WorkerLink.new("w1", false))
	world.update(World.LINK_FADE / 2)
	check(not worker.connected and worker.link > 0.0 and worker.link < 1.0, "glitching out: %s" % worker.link)
	world.update(World.LINK_FADE)
	equal(worker.link, 0.0)
	world.apply(Effects.WorkerLink.new("w1", true))
	world.update(World.LINK_FADE)
	equal([worker.connected, worker.link], [true, 1.0])


func test_worker_missing_in_two_lists_goes_offline() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 10.0, "w2": 20.0}))
	world.apply(Effects.WorkerNetwork.new("w1", 10.0))
	world.apply(Effects.WorkersConnected.new({"w2": 20.0}))
	check(world.workers["w1"].connected, "one list can be older than the connection")
	world.apply(Effects.WorkersConnected.new({"w2": 20.0}))
	equal([world.workers["w1"].connected, world.workers["w1"].cpu, world.workers["w1"].network], [false, null, null])
	world.apply(Effects.WorkersConnected.new({"w1": 10.0, "w2": 20.0}))
	check(world.workers["w1"].connected, "online again")


func test_offline_worker_leaves_the_ring_and_its_name_stays_in_the_log() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": null, "w2": null}))
	world.apply(Effects.Names.new({"w1": "builder-01"}))
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1", 1.0, 1))
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 10))
	world.apply(Effects.WorkerLink.new("w1", false))
	step(world, 1.0)
	check(world.workers.has("w1"), "a short outage keeps the worker")
	for i in ceili(World.OFFLINE_VISIBLE_SECONDS):
		world.evaluations["e1"].idle = 0.0
		world.update(1.0)
	equal(world.workers.keys(), ["w2"])
	equal(world.evaluations["e1"].builds["b1"].electron.host, World.evaluation_host("e1"))
	equal([world.dispatched, world.pacing, world.names], [{}, {}, {}])
	check(world.describe(world.messages[0]).begins_with("builder-01"), world.describe(world.messages[0]))


func test_worker_load_sets_cpu_and_overload_throws_sparks() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 40.0}))
	var worker: Bodies.Worker = world.workers["w1"]
	check(worker.cpu == 40.0 and not worker.unstable, "calm")
	world.apply(Effects.WorkersConnected.new({"w1": 95.0}))
	check(worker.unstable, "overloaded")
	var sparked := false
	for i in 60:
		world.update(0.05)
		sparked = sparked or not fx_of(world, Spark).is_empty()
	check(sparked, "sparks")


func test_smoothed_cpu_eases_toward_load_instead_of_jumping() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 80.0}))
	var worker: Bodies.Worker = world.workers["w1"]
	world.update(0.1)
	check(worker.smoothed_cpu > 0.0 and worker.smoothed_cpu < 0.4, "rising: %s" % worker.smoothed_cpu)
	for i in 200:
		world.update(0.05)
	check(absf(worker.smoothed_cpu - 0.8) < 0.01, "settled: %s" % worker.smoothed_cpu)
	world.apply(Effects.WorkersConnected.new({"w1": null}))
	for i in 200:
		world.update(0.05)
	check(worker.smoothed_cpu < 0.01, "cooled: %s" % worker.smoothed_cpu)


func test_retired_evaluations_are_freed() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	var gone: WeakRef = weakref(world.evaluations["e1"])
	step(world, World.EVAL_LINGER + World.EVAL_FADE + 3.0)
	check(gone.get_ref() == null, "evaluation freed")


func test_retired_builds_leave_no_derivation_behind() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "d1"))
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	var gone: WeakRef = weakref(world.evaluations["e1"].builds["b1"])
	step(world, World.EVAL_LINGER + World.EVAL_FADE + 3.0)
	check(gone.get_ref() == null, "build freed")


func test_comet_trail_covers_the_last_moments_of_its_path() -> void:
	var target := Vector3(10, 0, 0)
	var comet := Comet.new(func(): return Vector3.ZERO, func(): return target, Color.WHITE, 0.1, 1.0, 0.3)
	comet.update(0.05)
	equal(comet.tail, 0.0, "trail grows from the source")
	comet.update(0.5)
	near(comet.progress - comet.tail, Comet.TRAIL_TIME / comet.duration)
	equal([comet.path().x, comet.path().z], [Vector3.ZERO, target], "path runs from source to target")


func test_server_pulse_erupts_flare_from_the_sun_surface() -> void:
	var world := World.new()
	world.apply(Effects.ServerPulse.new("graph"))
	var flares := fx_of(world, Flare)
	equal(flares.size(), 1)
	world.update(2.0)
	for point in flare_arc_points(flares[0], 16):
		check(point.length() >= World.SUN_RADIUS - 0.01, "arc stays above the surface")
	check(flare_arc_points(flares[0], 16).any(func(p): return p.length() > World.SUN_RADIUS), "arc lifts off")
	check(fx_of(world, Spark).is_empty(), "no embers")


func test_most_flares_stay_small_and_few_tower() -> void:
	seed(7)
	var heights := []
	for i in 400:
		heights.append(World.flare_height())
	heights.sort()
	check(heights[200] < World.SUN_RADIUS * 0.12, "median flare is low: %s" % heights[200])
	check(heights[399] > World.SUN_RADIUS * 0.25, "rare flares tower: %s" % heights[399])
	check(heights.filter(func(h): return h > World.SUN_RADIUS * 0.25).size() < 40, "towering flares are rare")


func test_flare_plasma_climbs_the_legs_and_drains_back_down() -> void:
	var flare := Flare.new(Vector3.UP, 7.0, 1.5, Color.RED, 10.0)
	var reaches := []
	for i in 10:
		reaches.append(flare.reach)
		flare.update(1.0)
	equal(reaches[0], 0.0)
	check(reaches[1] < reaches[2] and reaches[2] < reaches[3], "climbs: %s" % [reaches])
	equal(reaches[5], 1.0)
	check(reaches[7] > reaches[8] and reaches[8] > reaches[9], "drains: %s" % [reaches])
	check(reaches[7] - reaches[8] < reaches[8] - reaches[9], "drain speeds up as it falls: %s" % [reaches])
	var draining := Flare.new(Vector3.UP, 7.0, 1.5, Color.RED, 10.0)
	draining.update(8.5)
	check(draining.fade > 0.5, "footpoints still glow while the loop drains")


func test_flare_footpoints_widen_with_height() -> void:
	var low := Flare.new(Vector3.UP, 7.0, 0.3, Color.RED, 5.0)
	var tall := Flare.new(Vector3.UP, 7.0, 3.0, Color.RED, 5.0)
	var span := func(flare: Flare) -> float:
		var arc := flare_arc_points(flare, 8)
		return arc[0].distance_to(arc[arc.size() - 1])
	check(span.call(low) < span.call(tall), "tall loops stand on wider footpoints")


func test_only_graph_events_erupt() -> void:
	var world := World.new()
	for effect in EventParser.parse({"event": "cache.changed", "content": {}}):
		world.apply(effect)
	check(world.core_flash > 0.0, "cache traffic still flashes the core")
	check(fx_of(world, Flare).is_empty(), "no flare from cache traffic")


func test_every_graph_event_erupts() -> void:
	var world := World.new()
	for effect in EventParser.parse({"event": "graph.transitioned", "content": {}}) + EventParser.parse({"event": "graph.requeued", "content": {"requeued": 0}}):
		world.apply(effect)
	for i in 20:
		world.apply(Effects.ServerPulse.new("graph"))
	equal(fx_of(world, Flare).size(), 22)


func test_bodies_remember_when_they_were_first_seen() -> void:
	var world := World.new()
	world.update(3.0)
	world.apply(queued("e1"))
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 1))
	world.apply(Effects.CacheStored.new("c1"))
	equal([world.evaluations["e1"].born, world.workers["w1"].born, world.caches["c1"].born], [3.0, 3.0, 3.0])


func test_resolved_names_label_bodies_and_replay_identification() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1-abcdef1234", true, "assign_job", 1))
	world.apply(Effects.CacheStored.new("c1-abcdef1234"))
	equal(world.worker_label(world.workers["w1-abcdef1234"]), "worker w1-abcde")
	equal(world.cache_label(world.caches["c1-abcdef1234"]), "cache c1-abcde")
	world.update(5.0)
	world.apply(Effects.Names.new({"w1-abcdef1234": "builder-01", "c1-abcdef1234": "main"}))
	equal(world.worker_label(world.workers["w1-abcdef1234"]), "builder-01")
	equal(world.cache_label(world.caches["c1-abcdef1234"]), "main")
	equal(world.workers["w1-abcdef1234"].born, 5.0)
	world.update(1.0)
	world.apply(Effects.Names.new({"w1-abcdef1234": "builder-01"}))
	equal(world.workers["w1-abcdef1234"].born, 5.0)


func test_empty_messages_are_logged_without_size() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", false, "request_job", 0))
	equal(world.messages[0].text, "{0}  <-  request_job")


func test_pushes_are_paced_by_a_coin_flip_of_zero_or_one_millisecond() -> void:
	for kind in World.ACTIVITY:
		var world := World.new()
		var previous := 0.0
		var gaps := {}
		for i in 60:
			world.apply(Effects.WorkerMessage.new("w1", false, kind, 10))
			var next: float = world.pacing["w1"]
			gaps[snappedf(next - previous, 1e-6)] = true
			previous = next
		equal(gaps.keys().filter(func(gap): return gap != 0.0 and gap != 0.001), [], kind)
		equal(gaps.size(), 2, "%s uses both gaps" % kind)


func test_worker_messages_are_logged_newest_first_and_capped() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1-abcdef12", false, "log_chunk", 2048))
	world.apply(Effects.WorkerMessage.new("w1-abcdef12", true, "assign_job", 320))
	world.update(World.MESSAGE_GAP)
	equal(world.messages.size(), 2)
	check(world.messages[0].text.contains("assign_job") and world.messages[0].text.contains("->"), "newest outbound first: %s" % world.messages[0].text)
	check(world.messages[1].text.contains("<-") and world.messages[1].text.contains("2.0 kB"), "inbound with size: %s" % world.messages[1].text)
	for i in 40:
		world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 1))
	world.update(40 * World.MESSAGE_GAP)
	equal(world.messages.size(), 3, "a burst of one kind from one worker is one line")
	equal([world.messages[0].count, world.messages[0].bytes], [40, 40], "that counts every message of it")
	for i in 40:
		world.apply(Effects.WorkerMessage.new("w1", i % 2 == 0, "log_chunk", 1))
	world.update(40 * World.MESSAGE_GAP)
	check(world.messages.size() > World.MAX_MESSAGES and world.messages.size() <= 43, "lines that differ are each kept for the log: %d" % world.messages.size())


func test_log_lines_resolve_names_when_they_become_known() -> void:
	var world := World.new()
	for effect in EventParser.parse({"event": "worker.job_dispatched", "content": {"worker_id": "w1-abcdef1234", "evaluation_id": "e1"}}):
		world.apply(effect)
	equal(world.describe(world.headlines[0]), "dispatch   -> worker w1-abcde")
	world.apply(Effects.WorkerMessage.new("w1-abcdef1234", false, "log_chunk", 10))
	world.apply(Effects.Names.new({"w1-abcdef1234": "builder-01"}))
	equal(world.describe(world.headlines[0]), "dispatch   -> builder-01")
	check(world.describe(world.messages[0]).begins_with("builder-01  <-"), world.describe(world.messages[0]))
	for effect in EventParser.parse({"event": "evaluation.queued", "content": {"evaluation_id": "e1", "status": 0, "repository": "https://github.com/wavelens/gobgp.nix"}}):
		world.apply(effect)
	check(world.describe(world.headlines[0]).ends_with("gobgp.nix"), world.describe(world.headlines[0]))


func test_an_event_keeps_the_display_name_of_an_evaluation() -> void:
	var world := World.new()
	world.apply(Effects.Names.new({"e1": "Nightly Build"}))
	world.apply(Effects.EvaluationChanged.new("e1", "queued", "nightly"))
	equal(world.evaluations["e1"].label, "Nightly Build")


func test_listed_caches_appear_before_any_access() -> void:
	var world := World.new()
	world.apply(Effects.CachesListed.new({"c1": "main", "c2": "mirror"}))
	equal(world.caches.keys().size(), 2)
	equal(world.cache_label(world.caches["c2"]), "mirror")
	world.apply(Effects.CacheStored.new("c1"))
	equal(world.caches.size(), 2)


func test_cache_query_pings_every_cache() -> void:
	var world := World.new()
	world.apply(Effects.CacheQueried.new())
	check(fx_of(world, Echo).is_empty(), "no caches, no pings")
	world.apply(Effects.CachesListed.new({"c1": "main", "c2": "mirror"}))
	world.apply(Effects.CacheQueried.new())
	var targets := fx_of(world, Echo).map(func(echo): return echo.target.call())
	equal(targets, [world.caches["c1"].position, world.caches["c2"].position])


func test_completed_build_feeds_no_cache_by_itself() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.CachesListed.new({"c1": "main"}))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed"))
	check(fx_of(world, Comet).is_empty(), "only cache.nar.signed feeds a cache")


func test_dispatched_queued_evaluation_is_fetching() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	equal(world.evaluations["e1"].phase, "fetching")


func test_queued_evaluation_with_job_traffic_is_fetching_on_that_worker() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.WorkerMessage.new("w1", false, "job_update", 10, "eval:e1"))
	equal([world.evaluations["e1"].phase, world.evaluations["e1"].electron.host], ["fetching", "worker:w1"])


func test_evaluating_evaluation_keeps_phase_on_dispatch() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "evaluating"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	equal(world.evaluations["e1"].phase, "evaluating")


func test_exec_dispatch_only_heats_the_worker() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "", 1.0, 2))
	equal([world.evaluations["e1"].phase, world.evaluations["e1"].electron.host], ["queued", World.SERVER])
	equal(world.workers["w1"].heat, 1.0)


func test_building_evaluation_stays_home_on_an_evaluation_dispatch() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	equal(world.evaluations["e1"].electron.host, World.SERVER)


func test_second_shard_dispatch_keeps_the_evaluation_on_its_worker() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	world.apply(Effects.JobDispatched.new("w2", "e1", ""))
	equal(world.evaluations["e1"].electron.host, World.worker_host("w1"))


func test_progress_ends_the_fetching_phase() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "fetching"))
	world.apply(Effects.EvaluationChanged.new("e1", "", "", "", "evaluating"))
	equal(world.evaluations["e1"].phase, "evaluating")


func test_fetch_progress_keeps_the_fetching_phase() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	for update in 2:
		world.apply(Effects.EvaluationChanged.new("e1", "", "", "", "fetching"))
		equal(world.evaluations["e1"].phase, "fetching")


func test_restarted_build_leaves_the_centre_of_its_evaluation_and_a_restarted_failed_one_is_whole_again() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "d1"))
	step(world, 3.0)
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	check(build.absorbed, "absorbed")
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	check(not build.absorbed and build.electron.orbit.radius > 0.0, "orbits again")
	world.apply(Effects.BuildChanged.new("b1", "e1", "failed", "d1"))
	step(world, 3.0)
	check(build.dying and not build.absorbed and build.electron.orbit.radius > 0.0 and build.alpha < 1.0, "fades in its orbit")
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	check(not build.dying and not build.absorbed and build.alpha == 1.0 and build.electron.orbit.radius > 0.0, "orbits whole again")


func test_only_finished_uploads_of_workers_end_the_push_drought() -> void:
	var world := World.new()
	world.update(10.0)
	world.apply(Effects.WorkerMessage.new("w1", true, "nar_push", 10, "build:d1"))
	world.apply(Effects.WorkerMessage.new("w1", false, "upload_chunk", 10))
	equal(world.drought, 10.0)
	world.apply(Effects.WorkerMessage.new("w1", false, "upload_request", 10, "build:d1"))
	equal(world.drought, 10.0)
	world.apply(Effects.WorkerMessage.new("w1", false, "upload_finished", 10))
	equal(world.drought, 0.0)


func test_job_demand_and_request_job_ride_the_wave() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "job_demand", 10))
	world.update(World.MESSAGE_GAP)
	equal(fx_of(world, Shockwave).size(), 1)
	step(world, World.SHOCK_TIME + 0.1)
	world.apply(Effects.WorkerMessage.new("w1", false, "request_job", 10))
	world.update(World.MESSAGE_GAP)
	equal(reflections(world).size(), 1)


func test_long_names_are_cut() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.apply(Effects.Names.new({"e1": "x".repeat(500)}))
	equal(world.evaluations["e1"].label.length(), Bodies.MAX_NAME_LENGTH)


func test_banner_shows_after_ten_minutes_without_nar_push_even_when_busy() -> void:
	var world := World.new()
	world.apply(Effects.JobDispatched.new("w1", "e1", ""))
	world.update(World.PUSH_DROUGHT - 1.0)
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 10))
	equal(world.banner, 0.0)
	world.update(1.0 + World.CALM_FADE)
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 10))
	equal(world.banner, 1.0)
	world.apply(Effects.WorkerMessage.new("w1", false, "nar_push", 10))
	world.update(0.1)
	equal(world.banner, 0.0)


func test_worker_messages_are_paced_per_worker() -> void:
	var world := World.new()
	for i in 3:
		world.apply(Effects.WorkerMessage.new("w1", false, "job_update", 10))
	world.apply(Effects.WorkerMessage.new("w2", false, "job_update", 10))
	equal(world.messages.size(), 2)
	var counted := func() -> int: return world.messages.reduce(func(sum: int, line: Bodies.Headline) -> int: return sum + line.count, 0)
	equal(counted.call(), 2)
	world.update(World.MESSAGE_GAP)
	equal(counted.call(), 3)
	world.update(World.MESSAGE_GAP)
	equal(counted.call(), 4)
	equal(world.messages.size(), 3, "the paced repeats share one newer line of their worker's")


func test_message_backlog_lag_is_bounded() -> void:
	var world := World.new()
	for i in 1000:
		world.apply(Effects.WorkerMessage.new("w1", false, "job_update", 10))
	world.update(World.MESSAGE_LAG)
	equal(world.messages.reduce(func(sum: int, line: Bodies.Headline) -> int: return sum + line.count, 0), 1000, "every message is counted")
	check(world.messages.size() <= World.LOG_KEPT, "in a bounded log")
	check(world.backlog.is_empty(), "backlog drained")


func test_resolved_names_label_evaluations() -> void:
	var world := World.new()
	world.apply(Effects.JobDispatched.new("w1", "e1-abcdef1234", ""))
	equal(world.evaluations["e1-abcdef1234"].label, "e1-abcde")
	world.apply(Effects.Names.new({"e1-abcdef1234": "gobgp.nix"}))
	equal(world.evaluations["e1-abcdef1234"].label, "gobgp.nix")
	world.apply(Effects.Names.new({"e2-abcdef1234": "other"}))
	world.apply(Effects.JobDispatched.new("w1", "e2-abcdef1234", ""))
	equal(world.evaluations["e2-abcdef1234"].label, "other")


func test_a_building_evaluation_shows_an_indicator_instead_of_the_word() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal([evaluation.status_text(), evaluation.animated()], ["queued", false])
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	equal([evaluation.status_text(), evaluation.animated()], ["", true], "no word while building")
	for i in 3:
		evaluation.build_states["b%d" % i] = "building"
	equal(evaluation.status_text(), "", "no count either: every build has its dot")
	check(not evaluation.status_text().contains("building"))
	world.apply(Effects.EvaluationChanged.new("e1", "completed"))
	equal([evaluation.status_text(), evaluation.animated()], ["completed", false])
	var angles := WorldView.spark_angles(0.0, 3, 2.6)
	equal(angles.size(), 3)
	near(angles[1] - angles[0], TAU / 3.0, 1e-5, "spread evenly")
	near(WorldView.spark_angles(1.0, 3, 2.6)[0], 2.6, 1e-5, "and spinning")


func test_operator_lines_join_the_headlines_newest_first_in_their_class_tone() -> void:
	var world := World.new()
	world.apply(Effects.Headline.new("build      %s {0}" % "completed".rpad(10), "good", "b1", "b1-short"))
	world.update(0.5)
	world.note("12-27 1:05AM  [watch]     node-1 drained", "drain", 26, [{"kind": "moon", "id": "node-1"}])
	world.note("12-27 1:06AM  [watch]     build 7 failed", "fail", 26)
	equal(world.headlines.size(), 3)
	equal([world.headlines[0].text, world.headlines[0].tone, world.headlines[0].indent, world.headlines[0].refs], ["12-27 1:06AM  [watch]     build 7 failed", "fail", 26, []], "the newest comes first, like the server's own lines")
	equal(world.headlines[1].refs, [{"kind": "moon", "id": "node-1"}], "the bodies the line names ride along")
	equal(world.headlines[2].indent, 22, "a server headline hangs under its name column")
	equal(world.describe(world.headlines[1]), "12-27 1:05AM  [watch]     node-1 drained", "an operator line is shown as it is")
	equal(Palette.tone("fail"), BodyEffects.TABLE["fail"]["color"], "an event class has the effect table's colour")
	equal(Palette.tone("good"), Palette.TONES["good"])
	equal(Palette.tone("nonsense"), Palette.TONES["info"])
	for index in World.LOG_KEPT + 2:
		world.note("line %d" % index, "info")
	equal(world.headlines.size(), World.LOG_KEPT, "the log keeps its cap")
	equal(world.headlines[0].text, "line %d" % (World.LOG_KEPT + 1))


func test_a_chatty_worker_keeps_at_most_its_share_of_comets_in_flight() -> void:
	var world := World.new()
	for index in World.WORKER_FX * 2:
		world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 100, "job:%d" % index))
	step(world, 0.2)
	equal(fx_of(world, Comet).size(), World.WORKER_FX, "the rest of the burst is thinned away")
	equal(world.comets_of("w1"), World.WORKER_FX)
	world.apply(Effects.WorkerMessage.new("w2", false, "log_chunk", 100))
	step(world, 0.1)
	equal(fx_of(world, Comet).size(), World.WORKER_FX + 1, "another worker has its own share")
	step(world, 3.0, 1.0 / 60)
	check(fx_of(world, Comet).is_empty(), "all landed")
	equal([world.comets_of("w1"), world.comets_of("w2")], [0, 0], "the counts let go with the comets")
	world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 100))
	equal(world.comets_of("w1"), 1)


func test_the_worker_ring_widens_so_neighbours_keep_their_pitch_and_the_evaluations_stay_inside_the_pool_rings() -> void:
	near(World.ring_for(0), World.WORKER_RING)
	near(World.ring_for(1), World.WORKER_RING)
	near(World.ring_for(6), World.WORKER_RING, 1e-6, "six workers fit the base ring")
	var twelve := World.ring_for(12)
	check(twelve > World.WORKER_RING, "twelve widen it: %.1f" % twelve)
	near(2.0 * twelve * sin(PI / 12.0), World.WORKER_PITCH, 1e-6, "to the pitch between neighbours")
	check(World.ring_for(16) > twelve)
	near(World.ring_for(12, World.BARE_PITCH), World.WORKER_RING, 1e-6, "without a fleet (no families to make room for) a dozen workers still fit the base ring")
	var world := World.new()
	for i in 12:
		world.apply(Effects.WorkerMessage.new("w%d" % i, true, "assign_job", 320))
	step(world, 4.0)
	near(world.worker_ring, World.WORKER_RING, 0.05, "a bare world keeps the base ring")
	world.worker_pitch = World.WORKER_PITCH
	step(world, 4.0)
	near(world.worker_ring, twelve, 0.05, "with a fleet the ring eases to the count's radius")
	for worker in world.workers.values():
		near(Vector3(worker.position).length(), twelve, 0.05)
	for i in 8:
		world.apply(queued("e%d" % i))
	step(world, 1.0)
	for evaluation in world.evaluations.values():
		check(evaluation.position.length() < FleetMoons.RING_BASE - 2.0, "an evaluation orbits inside the fleet's pool rings: %.1f" % evaluation.position.length())
		check(evaluation.position.length() > World.SUN_RADIUS + 2.0)


func test_a_build_of_the_initial_state_waits_in_sight_without_a_grace_and_never_raises_the_beacon() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	world.observe_substitutions([])
	check(world.initial_state(), "before the stream ever opened everything is initial state")
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	check(not world.evaluations["e1"].builds["b1"].incoming, "the build shows at once")
	check(world.pending_substitutions["d1"]["initial"], "and waits for a row with no grace")
	world.stream_opened()
	check(world.initial_state(), "the stream opened: still initial until the feed sweeps")
	world.apply(Effects.BuildChanged.new("b2", "e1", "substituted", "d2"))
	world.observe_substitutions([])
	check(world.initial_state(), "swept: still initial through the settle")
	world.apply(Effects.BuildChanged.new("b3", "e1", "substituted", "d3"))
	world.update(World.INITIAL_SETTLE + 0.1)
	check(not world.initial_state(), "settled: what comes now is live")
	world.apply(Effects.BuildChanged.new("b4", "e1", "substituted", "d4"))
	check(world.evaluations["e1"].builds["b4"].incoming and not world.pending_substitutions["d4"]["initial"], "a live build waits hidden with the grace")
	world.update(World.SUBSTITUTION_GRACE + 0.1)
	equal(world.pending_substitutions.keys(), ["d1", "d2", "d3"], "the grace ran out for the live build only")
	equal(world.substitutions, {"unresolved": 1}, "one unresolved streak, the live build's")
	equal(Array(world.substituters.entries[Substituters.UNRESOLVED].recent), ["unresolved feed/d4"])
	world.fx.clear()
	world.observe_substitutions([substitution("d2", "late-1.0", "FlakeHub", "upstream")])
	equal(fx_of(world, Comet).size(), 1, "a row that comes names an initial build and it streaks")
	equal(world.pending_substitutions.keys(), ["d1", "d3"])
	world.update(World.INITIAL_REMEMBERED + 0.1)
	check(world.pending_substitutions.is_empty(), "the rest are forgotten quietly")
	equal(world.substitutions, {"unresolved": 1, "upstream": 1}, "no beacon for them")


func test_a_lagged_stream_opens_the_initial_state_again() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	settled(world)
	check(not world.initial_state())
	world.stream_opened()
	check(world.initial_state(), "a reconnect or a catch-up is initial state again until the next sweep and settle")


func test_a_thousand_substitutions_at_once_fly_a_bounded_sky() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 5.0}))
	world.apply(queued("e1"))
	for i in 1000:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e1", "queued", "d%d" % i))
	for i in 1000:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e1", "substituted", "d%d" % i))
	equal([fx_of(world, Comet).size(), world.streaks], [World.MAX_STREAKS, World.MAX_STREAKS], "no more streaks in flight than the cap")
	var incoming: int = world.evaluations["e1"].builds.values().filter(func(build: Bodies.Build) -> bool: return build.incoming).size()
	equal(incoming, World.MAX_STREAKS, "the rest landed at once")
	equal(int(world.substitutions.values().reduce(func(total: int, count: int) -> int: return total + count, 0)), 1000, "every substitution is counted")
	var most := 0
	for i in 240:
		world.update(1.0 / 60.0)
		most = maxi(most, fx_of(world, Spark).size())
		check(world.fx.size() <= World.MAX_SPARKS + World.MAX_STREAKS + 8, "the effects stay bounded: %d" % world.fx.size())
	check(most > 0 and most <= World.MAX_SPARKS, "sparks fly, never more than the cap: %d" % most)
	equal([world.streaks, world.sparks, fx_of(world, Spark).size()], [0, 0, 0], "and the counters settle with them")


func test_a_burst_past_the_spark_cap_is_cut_to_the_room_left() -> void:
	var world := World.new()
	world.spawn(Spark.burst(Vector3.ZERO, Color.WHITE, World.MAX_SPARKS - 10, 1.0))
	world.spawn(Spark.burst(Vector3.ZERO, Color.WHITE, 50, 1.0))
	equal([world.sparks, fx_of(world, Spark).size()], [World.MAX_SPARKS, World.MAX_SPARKS])
	world.spawn(Spark.burst(Vector3.ZERO, Color.WHITE, 50, 1.0))
	equal(world.fx.size(), World.MAX_SPARKS, "a full sky takes no more")
	world.spawn([Ripple.new(func() -> Vector3: return Vector3.ZERO, Color.WHITE, 1.0, 1.0, 0.05)])
	equal(world.fx.size(), World.MAX_SPARKS + 1, "other effects are not sparks")


func test_a_crowd_of_dots_moves_in_turns_and_still_arrives() -> void:
	var world := World.new()
	world.apply(queued("e1"))
	var count := World.CROWD_STEPPED * 3
	for i in count:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e1", "queued", "d%d" % i))
	var builds: Array = world.evaluations["e1"].builds.values()
	var before: Array = builds.map(func(build: Bodies.Build) -> float: return build.electron.hop)
	world.update(0.1)
	var moved := 0
	for index in builds.size():
		moved += int(builds[index].electron.hop != before[index])
	check(moved > 0 and moved <= World.CROWD_STEPPED + 1, "a step moves a share of the crowd: %d of %d" % [moved, count])
	step(world, 3.0)
	check(builds.all(func(build: Bodies.Build) -> bool: return build.electron.hop >= 1.0), "every dot reaches its orbit, each for the time it waited")
	var small := World.new()
	small.apply(queued("e2"))
	for i in 20:
		small.apply(Effects.BuildChanged.new("s%d" % i, "e2", "queued", "t%d" % i))
	var hops: Array = small.evaluations["e2"].builds.values().map(func(build: Bodies.Build) -> float: return build.electron.hop)
	small.update(0.1)
	check(small.evaluations["e2"].builds.values().all(func(build: Bodies.Build) -> bool: return build.electron.hop > hops[build.index]), "a small evaluation moves every dot every step")



func test_one_comet_a_flow_unless_more_are_asked_for() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 300, "build:d1"))
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	equal([fx_of(world, Comet).size(), world.comets_live, world.escorts()], [1, 1, 0], "a message is one comet, a dispatch none")
	equal(fx_of(world, Comet)[0].trail, Comet.TRAIL_TIME)


func test_a_flow_is_a_staggered_stream_of_comets() -> void:
	var world := World.new()
	world.comets = 4.0
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 300, "build:d1"))
	var flow := fx_of(world, Comet)
	equal([flow.size(), world.comets_live, world.comets_of("w1")], [4, 4, 1], "the comet and its three escorts; the worker's share counts the flow once")
	var waits := flow.map(func(comet: Comet) -> float: return -comet.age)
	waits.sort()
	for index in 4:
		near(waits[index], index * World.STAGGER, 1e-5, "comet %d leaves %d gaps later" % [index, index])
	for comet in flow:
		near(comet.trail, Comet.TRAIL_TIME * World.TRAIL_STRETCH, 1e-5, "a longer trail")
	check(flow[1].size < flow[0].size, "an escort is smaller than the comet it follows")
	world.update(World.STAGGER * 1.5)
	equal(fx_of(world, Comet).filter(func(comet: Comet) -> bool: return comet.age > 0.0).size(), 2, "two have left, two wait")
	for step in 40:
		world.update(0.1)
	equal([fx_of(world, Comet).size(), world.comets_live, world.comets_of("w1")], [0, 0, 0], "all landed and let go")


func test_more_comets_put_streams_on_the_flows_that_had_none() -> void:
	var world := World.new()
	world.comets = 3.0
	world.apply(Effects.JobDispatched.new("w1", "e1", "d1"))
	equal(fx_of(world, Comet).size(), 2, "a dispatch: the server to the worker")
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued", "d1"))
	equal(fx_of(world, Comet).size(), 3, "a build joins the graph: the server to the evaluation")
	world.apply(Effects.BuildChanged.new("b1", "e1", "building", "d1"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "completed", "d1"))
	equal(fx_of(world, Comet).size(), 5, "a build ends well: its dot to the server")
	world.apply(Effects.CacheStored.new("c1"))
	equal(fx_of(world, Comet).size(), 8, "a cache write: three instead of one")


func test_the_comets_in_flight_stay_bounded() -> void:
	var world := World.new()
	world.comets = 16.0
	for index in 400:
		world.apply(Effects.WorkerMessage.new("w%d" % index, true, "assign_job", 300, "build:d%d" % index))
	check(world.comets_live <= World.MAX_COMETS + 400, "escorts stop at the cap: %d" % world.comets_live)
	check(world.comets_live >= World.MAX_COMETS, "and fill it: %d" % world.comets_live)
	equal(fx_of(world, Comet).size(), world.comets_live)
	world.comets = 4.0
	for index in 200:
		world.apply(Effects.BuildChanged.new("b%d" % index, "e1", "queued", "d%d" % index))
	check(world.evaluations["e1"].builds.size() == 200, "every build has its dot")

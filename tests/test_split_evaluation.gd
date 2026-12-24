# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func step(world: World, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		world.update(dt)


func send(world: World, worker: String, outbound: bool, kind: String, job_id: String) -> void:
	world.apply(Effects.WorkerMessage.new(worker, outbound, kind, 10, job_id))
	world.update(0.1)


func split_world() -> World:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued"))
	send(world, "w1", true, "assign_job", "eval:e1")
	send(world, "w2", true, "assign_job", "eval:e1:1")
	send(world, "w3", true, "assign_job", "eval:e1:2")
	return world


func test_shard_index_parses_job_keys() -> void:
	equal(SplitEvaluation.shard_index("eval:e1"), 0)
	equal(SplitEvaluation.shard_index("eval:e1:2"), 2)
	equal(SplitEvaluation.shard_index("build:d1"), -1)


func test_companion_claims_split_the_evaluation_onto_their_workers() -> void:
	var evaluation: Bodies.Evaluation = split_world().evaluations["e1"]
	equal(evaluation.electron.host, World.worker_host("w1"))
	equal(evaluation.shards.keys(), [1, 2])
	equal(evaluation.shards[1].electron.host, World.worker_host("w2"))
	equal(evaluation.shards[2].electron.host, World.worker_host("w3"))


func test_only_the_dispatch_of_the_main_job_moves_the_evaluation() -> void:
	var world := World.new()
	for key in ["eval:e1:1", "continue:j1"]:
		world.apply(Effects.JobDispatched.new("w2", "e1", "", 1.0, 0, key))
		check(world.evaluations.is_empty(), "%s creates no evaluation" % key)
	world.apply(Effects.EvaluationChanged.new("e1", "evaluating"))
	for key in ["eval:e1:1", "continue:j1"]:
		world.apply(Effects.JobDispatched.new("w2", "e1", "", 1.0, 0, key))
		equal(world.evaluations["e1"].electron.host, World.SERVER, key)
	world.apply(Effects.JobDispatched.new("w1", "e1", "", 1.0, 0, "eval:e1"))
	equal(world.evaluations["e1"].electron.host, World.worker_host("w1"))


func shard_comets(world: World) -> Array:
	return world.fx.filter(func(effect): return effect is RingComet)


func ring_angle_gap(at: Vector3, worker: Bodies.Worker) -> float:
	return absf(wrapf(RingComet.angle_of(at) - RingComet.angle_of(worker.position), -PI, PI))


func test_shard_reply_travels_the_worker_ring_from_the_primary_to_the_companion() -> void:
	var world := split_world()
	step(world, 2.0)
	send(world, "w3", true, "eval_shard_reply", "eval:e1:2")
	equal(shard_comets(world).size(), 1)
	var comet: RingComet = shard_comets(world)[0]
	var curve := comet.path()
	near(ring_angle_gap(curve.x, world.workers["w1"]), 0.0)
	near(ring_angle_gap(curve.z, world.workers["w3"]), 0.0)
	var middle := (curve.x + 2.0 * curve.y + curve.z) / 4.0
	near(Vector2(middle.x, middle.z).length(), World.WORKER_RING, 1e-3, "curve midpoint lies on the ring")


func test_a_finished_companion_job_merges_its_piece() -> void:
	var world := split_world()
	send(world, "w2", false, "job_completed", "eval:e1:1")
	step(world, 2.0)
	equal(world.evaluations["e1"].shards.keys(), [2])
	send(world, "w2", false, "log_chunk", "eval:e1:1")
	equal(world.evaluations["e1"].shards.keys(), [2])


func test_a_reassigned_shard_jumps_without_a_duplicate() -> void:
	var world := split_world()
	send(world, "w4", true, "assign_job", "eval:e1:1")
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal(evaluation.shards.keys(), [1, 2])
	equal(evaluation.shards[1].electron.host, World.worker_host("w4"))


func test_late_messages_from_the_previous_worker_leave_a_moved_shard() -> void:
	var world := split_world()
	send(world, "w4", true, "assign_job", "eval:e1:1")
	send(world, "w2", false, "job_failed", "eval:e1:1")
	send(world, "w2", false, "log_chunk", "eval:e1:1")
	var shard: Bodies.Shard = world.evaluations["e1"].shards[1]
	equal(shard.electron.host, World.worker_host("w4"))
	check(not shard.merging, "shard keeps working on the new worker")


func test_an_offline_worker_loses_its_shard() -> void:
	var world := split_world()
	world._remove_offline_worker(world.workers["w2"])
	step(world, 2.0)
	check(not world.workers.has("w2"), "worker removed")
	equal(world.evaluations["e1"].shards.keys(), [2])


func test_leaving_the_worker_phases_merges_every_piece() -> void:
	var world := split_world()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	step(world, 2.0)
	check(world.evaluations["e1"].shards.is_empty(), "all pieces merged")

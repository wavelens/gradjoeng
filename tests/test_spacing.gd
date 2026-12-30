# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## A crowded system stays readable: no two bodies and no two labels overlap with 16 workers,
## 3 caches and 40 jobs, and when a count changes every body eases to its new place.

const FRAME := 1.0 / 60.0
const APPS := ["ci-web-e2e-shard", "ci-portal-k3s-shard", "ci-image-build", "ci-unit-tests", "ci-lint-docs"]
## The most a settled body moves in a frame (world units at 60 frames a second): a worker or a
## cache on its ring, and anything that flies between bodies.
const RING_STEP := 1.0
const FLIGHT_STEP := 2.2


func connect_workers(world: World, count: int) -> void:
	var loads := {}
	for index in count:
		loads["w%02d" % index] = 20.0
	for round in 2:
		world.apply(Effects.WorkersConnected.new(loads))
	for worker in world.workers.values():
		if not worker.connected:
			worker.offline_seconds = World.OFFLINE_VISIBLE_SECONDS - 1.0


func start_jobs(world: World, from: int, to: int, workers: int) -> void:
	for job in range(from, to):
		var evaluation := "e%02d" % job
		var label := "%s-%02d" % [APPS[job % APPS.size()], job / APPS.size() + 1]
		if job % 10 < 7:
			world.apply(Effects.EvaluationChanged.new(evaluation, "building", label))
			world.apply(Effects.ExecJobChanged.new("exec:j%02d" % job, evaluation, "running", label))
			world.apply(Effects.VmChanged.new("w%02d" % (3 + job % maxi(workers - 3, 1)), "vm%02d" % job, "running", "exec:j%02d" % job))
		else:
			world.apply(Effects.EvaluationChanged.new(evaluation, "queued", "tests.x86_64-linux.%s" % label))
			world.apply(Effects.JobDispatched.new("w%02d" % (job % 3), evaluation, "", 0.0, 0))
			world.apply(Effects.EvaluationChanged.new(evaluation, "evaluating"))


func end_jobs(world: World, from: int, to: int) -> void:
	for job in range(from, to):
		world.apply(Effects.EvaluationChanged.new("e%02d" % job, "completed"))
		if world.vms.has("vm%02d" % job):
			world.apply(Effects.VmChanged.new(world.vms["vm%02d" % job].worker_id, "vm%02d" % job, "stopped", "exec:j%02d" % job))


func crowd() -> World:
	var world := World.new()
	connect_workers(world, 16)
	world.apply(Effects.CachesListed.new({"c1": "main-cache", "c2": "staging-cache", "c3": "scratch-cache"}))
	world.substituters.observe("cache.example.org", "", 0.0)
	world.substituters.observe("mirror.example.net", "", 0.0)
	start_jobs(world, 0, 40, 16)
	return world


## Every body with a size of its own: [name, place, radius].
func bodies_of(world: World) -> Array:
	var bodies := []
	for worker in world.workers.values():
		bodies.append(["worker " + worker.id, worker.position, WorldView.WORKER_RADIUS])
	for cache in world.caches.values():
		bodies.append(["cache " + cache.id, cache.position, WorldView.CACHE_RADIUS])
	for entry in world.substituters.ordered():
		bodies.append(["source " + entry.id, entry.position, WorldView.SUBSTITUTER_RADIUS])
	for evaluation in world.evaluations.values():
		bodies.append(["evaluation " + evaluation.id, evaluation.position, WorldView.EVALUATION_RADIUS])
	for moon in world.vms.values():
		bodies.append(["moon " + moon.id, moon.position, WorldView.MOON_RADIUS])
	return bodies


func overlaps(bodies: Array) -> PackedStringArray:
	var found := PackedStringArray()
	for a in bodies.size():
		for b in range(a + 1, bodies.size()):
			var apart: float = Vector3(bodies[a][1]).distance_to(bodies[b][1])
			if apart < bodies[a][2] + bodies[b][2]:
				found.append("%s over %s (%.2f apart)" % [bodies[a][0], bodies[b][0], apart])
	return found


func settle(world: World, seconds: float) -> void:
	for frame in ceili(seconds / 0.05):
		world.update(0.05)


func test_sixteen_workers_three_caches_and_forty_jobs_share_no_place() -> void:
	seed(7)
	var world := crowd()
	equal([world.workers.size(), world.caches.size(), world.evaluations.size(), world.vms.size()], [16, 3, 40, 28])
	for checkpoint in 6:
		settle(world, 4.0)
		var found := overlaps(bodies_of(world))
		check(found.is_empty(), "after %d s: %s" % [(checkpoint + 1) * 4, ", ".join(found.slice(0, 6))])
	var reach := world.worker_ring + VmMoons.orbit_for(3) + WorldView.MOON_RADIUS
	for cache in world.caches.values():
		check(Vector3(cache.position).length() - WorldView.CACHE_RADIUS > reach, "a cache is clear of the workers' ring and their moons: %.1f against %.1f" % [Vector3(cache.position).length(), reach])
		near(Vector3(cache.position).y, 0.0, 1e-4, "in the ring's plane, so no camera tilt lays it over a worker")
	for entry in world.substituters.ordered():
		check(Vector3(entry.position).length() - WorldView.SUBSTITUTER_RADIUS > reach, "a source's stack too")
	var ids := world.workers.keys()
	ids.sort()
	for index in ids.size():
		var apart: float = world.workers[ids[index]].position.distance_to(world.workers[ids[(index + 1) % ids.size()]].position)
		check(apart >= 2.0 * (VmMoons.ORBIT + WorldView.MOON_RADIUS), "neighbouring workers' moons have their own room: %.1f apart" % apart)


## A camera at the resting tilt holding a system of `reach`, as a LabelPool projector on a
## `screen`; [projector, eye].
func lens(reach: float, screen: Vector2) -> Array:
	var distance := CameraRig.fit_distance(reach, 38.0, screen.x / screen.y)
	var eye := Vector3(0.0, sin(CameraRig.PITCH), cos(CameraRig.PITCH)) * distance
	var frame := Transform3D(Basis.IDENTITY, eye).looking_at(Vector3.ZERO, Vector3.UP).affine_inverse()
	var focal := screen.y / 2.0 / tan(deg_to_rad(38.0) / 2.0)
	var projector := func(at: Vector3) -> Vector3:
		var seen: Vector3 = frame * at
		if seen.z >= -0.1:
			return Vector3.ZERO
		return Vector3(screen.x / 2.0 + seen.x * focal / -seen.z, screen.y / 2.0 - seen.y * focal / -seen.z, focal / -seen.z)
	return [projector, eye]


func test_no_two_labels_overlap_in_the_crowd_and_every_worker_and_cache_keeps_its_name() -> void:
	seed(7)
	var world := crowd()
	settle(world, 12.0)
	var view := WorldView.new()
	view._ready()
	var screen := Vector2(1152.0, 720.0)
	var optics := lens(world.band_goal() + WorldView.CACHE_RADIUS, screen)
	view.labels.projector = optics[0]
	view.labels.reference = CameraRig.DISTANCE
	for frame in 3:
		world.update(0.05)
		view.draw(world, optics[1])
	var placed: Dictionary = view.labels.placed()
	var keys := placed.keys()
	var clashes := PackedStringArray()
	for a in keys.size():
		for b in range(a + 1, keys.size()):
			if Rect2(placed[keys[a]]).intersects(placed[keys[b]]):
				clashes.append("%s over %s" % [keys[a], keys[b]])
	check(clashes.is_empty(), "labels overlap: %s" % ", ".join(clashes.slice(0, 6)))
	for worker in world.workers:
		check(placed.has("name:" + worker), "worker %s keeps its name" % worker)
	for cache in world.caches:
		check(placed.has("name:" + cache), "cache %s keeps its name" % cache)
	var asked := view.labels._asked.size()
	check(asked > placed.size(), "the crowd asks for more labels than fit (%d): some give way (%d shown)" % [asked, placed.size()])
	var jobs := keys.filter(func(key: String) -> bool: return key.begins_with("name:vm") or key.begins_with("name:e"))
	check(jobs.size() >= 12, "and a fair share of the jobs still wear a name: %d" % jobs.size())
	view.free()


## The places of everything that settles, by a key: [place, the most it may move in a frame].
func places_of(world: World) -> Dictionary:
	var places := {}
	for worker in world.workers.values():
		places["worker " + worker.id] = [worker.position, RING_STEP]
	for cache in world.caches.values():
		places["cache " + cache.id] = [cache.position, RING_STEP]
	for entry in world.substituters.ordered():
		places["source " + entry.id] = [entry.position, RING_STEP]
	for evaluation in world.evaluations.values():
		places["evaluation " + evaluation.id] = [evaluation.position, FLIGHT_STEP]
	for moon in world.vms.values():
		places["moon " + moon.id] = [moon.position, FLIGHT_STEP]
	return places


## Runs `seconds` frame by frame: the largest move of a frame against its bound (as a message,
## "" when all are within), and whether two workers ever came within a body of one another.
func watch(world: World, seconds: float, label: String) -> void:
	var before := places_of(world)
	var worst := ""
	var worst_over := 0.0
	var closest := INF
	for frame in ceili(seconds / FRAME):
		world.update(FRAME)
		var now := places_of(world)
		for key in now:
			if not before.has(key):
				continue
			var moved: float = Vector3(now[key][0]).distance_to(before[key][0])
			if moved - float(now[key][1]) > worst_over:
				worst_over = moved - float(now[key][1])
				worst = "%s moved %.2f in a frame (%.1f allowed)" % [key, moved, now[key][1]]
		before = now
		var ring := world.workers.values().filter(func(worker: Bodies.Worker) -> bool: return worker.presence >= 1.0)
		for a in ring.size():
			for b in range(a + 1, ring.size()):
				closest = minf(closest, ring[a].position.distance_to(ring[b].position))
	check(worst.is_empty(), "%s: %s" % [label, worst])
	check(closest >= 2.0 * WorldView.WORKER_RADIUS, "%s: two workers came within %.2f of one another" % [label, closest])


func test_the_ring_eases_through_changing_worker_counts_without_a_jump() -> void:
	seed(11)
	var world := World.new()
	world.apply(Effects.CachesListed.new({"c1": "main-cache", "c2": "staging-cache", "c3": "scratch-cache"}))
	connect_workers(world, 4)
	watch(world, 3.0, "4 workers")
	for count in [8, 12, 16]:
		var known := world.workers.keys()
		connect_workers(world, count)
		world.update(FRAME)
		for id in world.workers:
			if not known.has(id):
				near(wrapf(world.workers[id].angle - world.workers[id].target - world.ring_turn, -PI, PI), 0.0, 1e-4, "a new worker appears in its slot, it does not slide round the ring")
				near(world.workers[id].presence, FRAME / Spacing.GROW, 1e-6, "and grows in")
		watch(world, 5.0, "%d workers" % count)
		near(world.worker_ring, world.ring_goal(), 0.05, "the ring settled for %d" % count)
		near(world.band_radius, world.band_goal(), 0.05, "and the cache band with it")
		check(world.workers.values().all(func(worker: Bodies.Worker) -> bool: return worker.presence >= 1.0), "every worker fully there")
	connect_workers(world, 3)
	watch(world, 8.0, "16 -> 3 workers")
	equal(world.workers.size(), 3, "the stopped workers left")
	near(world.worker_ring, world.ring_goal(), 0.05, "the ring closed again")
	check(overlaps(bodies_of(world)).is_empty(), "and nothing overlaps at the end")


func test_jobs_come_and_go_without_moving_anything_in_a_jump() -> void:
	seed(13)
	var world := World.new()
	connect_workers(world, 12)
	world.apply(Effects.CachesListed.new({"c1": "main-cache"}))
	watch(world, 3.0, "no jobs")
	start_jobs(world, 0, 40, 12)
	for moon in world.vms.values():
		near(moon.alpha, 0.0, 1e-6, "a new moon fades in")
	watch(world, 6.0, "0 -> 40 jobs")
	check(overlaps(bodies_of(world)).is_empty(), "40 jobs: %s" % ", ".join(overlaps(bodies_of(world)).slice(0, 6)))
	end_jobs(world, 5, 40)
	watch(world, World.EVAL_LINGER + World.EVAL_FADE + 4.0, "40 -> 5 jobs")
	equal([world.evaluations.size(), world.vms.size()], [5, 5], "the finished jobs left")
	check(overlaps(bodies_of(world)).is_empty(), "5 jobs: %s" % ", ".join(overlaps(bodies_of(world)).slice(0, 6)))


func test_a_crowded_worker_widens_its_moons_orbit_and_the_ring_makes_room() -> void:
	equal(VmMoons.orbit_for(1), VmMoons.ORBIT)
	equal(VmMoons.orbit_for(27), VmMoons.ORBIT, "up to 27 moons fit the resting orbit")
	near(VmMoons.orbit_for(40), 40.0 * VmMoons.PITCH / TAU, 1e-4, "40 guests on one host: the orbit widens")
	var world := World.new()
	connect_workers(world, 12)
	var bare := world.ring_goal()
	for guest in 40:
		world.apply(Effects.VmChanged.new("w00", "vm%02d" % guest, "warm"))
	check(world.pitch_goal() >= 2.0 * (VmMoons.orbit_for(40) + VmMoons.BODY), "the workers' pitch holds the widest orbit twice")
	check(world.ring_goal() > bare, "so the ring widens: %.1f from %.1f" % [world.ring_goal(), bare])
	settle(world, 12.0)
	check(overlaps(bodies_of(world)).is_empty(), "40 moons on one worker: %s" % ", ".join(overlaps(bodies_of(world)).slice(0, 6)))


func test_the_settling_step_is_capped_and_a_ring_turns_the_short_way() -> void:
	near(Spacing.step(0.0, 1.0, 0.1), 0.25, 1e-6, "SETTLE of the way left per second")
	near(Spacing.step(0.0, 1000.0, 0.1), Spacing.MAX_SPEED * 0.1, 1e-6, "never faster than the cap")
	near(Spacing.step(0.0, 1.0, 10.0), 1.0, 1e-6, "never past the goal")
	near(Spacing.turn(0.1, TAU - 0.1, 0.1), 0.1 - 0.2 * 0.25, 1e-6, "the short way round")
	near(Spacing.turn(0.0, 3.0, 0.1), Spacing.MAX_TURN * 0.1, 1e-6, "capped")
	near(Spacing.glide(Vector3.ZERO, Vector3(1000, 0, 0), 0.1).x, Spacing.MAX_SPEED * 0.1, 1e-4)
	near(Spacing.ring_turn(PackedFloat32Array([0.5, 1.5, 2.5]), PackedFloat32Array([0.0, 1.0, 2.0])), 0.5, 1e-5, "the turn that leaves every body where it is")
	near(Spacing.ring_turn(PackedFloat32Array(), PackedFloat32Array()), 0.0)
	equal([Spacing.free_slot([]), Spacing.free_slot([0, 1, 3]), Spacing.free_slot([1])], [0, 2, 0])
	near(Spacing.ring_of(10, 2.0, 1.0), 20.0 / TAU, 1e-6)
	near(Spacing.ring_of(1, 2.0, 7.0), 7.0, 1e-6)


func test_labels_give_way_by_rank_and_long_names_are_cut_by_the_middle() -> void:
	var boxes: Array[Rect2] = [Rect2(0, 0, 100, 10), Rect2(50, 0, 100, 10), Rect2(200, 0, 50, 10), Rect2(210, 5, 50, 10), Rect2(400, 0, 20, 10)]
	equal(Array(LabelPool.declutter(boxes, PackedFloat32Array([1, 3, 2, 2, 0]))), [0, 1, 1, 0, 1], "the higher rank stays; among equals the earlier one")
	equal(Array(LabelPool.declutter(boxes, PackedFloat32Array([1, 3, 2, 2.5, 0]))), [0, 1, 0, 1, 1], "a label that was showing holds its place against an equal")
	var blocked: Array[Rect2] = [Rect2(390, 0, 100, 100)]
	equal(Array(LabelPool.declutter(boxes, PackedFloat32Array([1, 3, 2, 2, 0]), blocked)), [0, 1, 1, 0, 0], "none under a panel")
	equal(LabelPool.brief("ci-portal-k3s-shard-02", 20), "ci-portal-…-shard-02")
	equal(LabelPool.brief("ci-portal-k3s-shard-02", 20).length(), 20)
	equal(LabelPool.brief("short", 20), "short")


func test_a_fleet_tile_grows_in_at_its_slot_and_eases_to_a_new_one() -> void:
	var slot := Rect2(100, 20, 44, 38)
	var born := FleetPanel.settle_tile(null, slot, FRAME)
	equal([born.get_center(), born.size], [slot.get_center(), Vector2.ZERO], "a new host's tile starts as a point in its slot")
	var tile := born
	var widest := 0.0
	for frame in 180:
		var next := FleetPanel.settle_tile(tile, slot, FRAME)
		widest = maxf(widest, next.position.distance_to(tile.position))
		tile = next
	check(tile.position.distance_to(slot.position) < 0.5 and tile.size.distance_to(slot.size) < 0.5, "and is whole within three seconds: %s" % tile)
	var moved := Rect2(600, 80, 30, 38)
	var first := FleetPanel.settle_tile(tile, moved, FRAME)
	check(first.position.distance_to(tile.position) <= FleetPanel.TILE_SPEED * FRAME * 1.5, "a re-laid band moves a tile over, never jumps it: %s" % first.position.distance_to(tile.position))
	check(first.position.x > tile.position.x and first.position.x < moved.position.x, "towards its new slot")


func test_a_host_joining_a_family_moves_its_siblings_over_without_a_jump() -> void:
	var moons := FleetMoons.new()
	var nodes := []
	for index in 6:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	moons.observe(Fleet.parse({"nodes": nodes}), 0.0)
	moons.set_parents({"x86": ["w-a"]})
	var anchors := {"w-a": Vector3(40, 0, 0)}
	var time := 0.0
	for frame in 600:
		time += FRAME
		moons.update(FRAME, anchors)
	for index in range(6, 14):
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	var before := {}
	for name in moons.moons:
		before[name] = moons.moons[name].position
	moons.observe(Fleet.parse({"nodes": nodes}), time)
	var worst := 0.0
	for frame in 300:
		moons.update(FRAME, anchors)
		for name in before:
			worst = maxf(worst, Vector3(moons.moons[name].position).distance_to(before[name]))
			before[name] = moons.moons[name].position
	check(worst < RING_STEP, "6 -> 14 hosts on one worker: the most a sibling moved in a frame was %.2f" % worst)

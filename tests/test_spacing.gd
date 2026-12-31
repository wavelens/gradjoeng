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


## Jobs `from`..`to`: each an evaluation that is building with an exec job on a guest of one of
## the exec workers (the workers after the first three).
func start_jobs(world: World, from: int, to: int, workers: int) -> void:
	for job in range(from, to):
		var evaluation := "e%02d" % job
		var label := "%s-%02d" % [APPS[job % APPS.size()], job / APPS.size() + 1]
		world.apply(Effects.EvaluationChanged.new(evaluation, "building", label, "task-1"))
		world.apply(Effects.ExecJobChanged.new("exec:j%02d" % job, evaluation, "running", label))
		world.apply(Effects.VmChanged.new("w%02d" % (3 + job % maxi(workers - 3, 1)), "vm%02d" % job, "running", "exec:j%02d" % job))


## `count` more evaluations that the first three workers are evaluating.
func start_evaluating(world: World, count: int) -> void:
	for index in count:
		var evaluation := "q%02d" % index
		world.apply(Effects.EvaluationChanged.new(evaluation, "queued", "checks.x86_64-linux.%s-%02d" % [APPS[index % APPS.size()], index], "task-1"))
		world.apply(Effects.JobDispatched.new("w%02d" % (index % 3), evaluation, "", 0.0, 0))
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
	start_evaluating(world, 6)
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
	equal([world.workers.size(), world.caches.size(), world.evaluations.size(), world.vms.size()], [16, 3, 46, 40])
	for checkpoint in 6:
		settle(world, 4.0)
		var found := overlaps(bodies_of(world))
		check(found.is_empty(), "after %d s: %s" % [(checkpoint + 1) * 4, ", ".join(found.slice(0, 6))])
	for heading in [0.0, 1.2, -2.4]:
		var projector: Callable = lens(world.band_goal(), Vector2(1152.0, 720.0), heading)[0]
		var below := []
		for worker in world.workers.values():
			below.append([worker.id, worker.position, WorldView.WORKER_RADIUS])
		for moon in world.vms.values():
			below.append([moon.id, moon.position, WorldView.MOON_RADIUS])
		var above := []
		for cache in world.caches.values():
			above.append([cache.id, cache.position, WorldView.CACHE_RADIUS])
		for entry in world.substituters.ordered():
			above.append([entry.id, entry.position, WorldView.SUBSTITUTER_RADIUS])
		var lowest_above := -INF
		var highest_below := INF
		for body in above:
			var spot: Vector3 = projector.call(body[1])
			lowest_above = maxf(lowest_above, spot.y + body[2] * spot.z)
		for body in below:
			var spot: Vector3 = projector.call(body[1])
			highest_below = minf(highest_below, spot.y - body[2] * spot.z)
		check(lowest_above < highest_below, "seen from %.1f rad round, every cache and source is above every worker and moon on screen (%.0f against %.0f)" % [heading, lowest_above, highest_below])
	for cache in world.caches.values():
		near(Vector3(cache.position).y, world.band_height, 1e-3, "the caches hang above the system")
	var ids := world.workers.keys()
	ids.sort()
	for index in ids.size():
		var apart: float = world.workers[ids[index]].position.distance_to(world.workers[ids[(index + 1) % ids.size()]].position)
		check(apart >= 2.0 * (VmMoons.ORBIT + WorldView.MOON_RADIUS), "neighbouring workers' moons have their own room: %.1f apart" % apart)


## A camera at the resting tilt holding a system of `reach`, as a LabelPool projector on a
## `screen`; [projector, eye].
func lens(reach: float, screen: Vector2, heading: float = 0.0) -> Array:
	var distance := CameraRig.fit_distance(reach, 38.0, screen.x / screen.y)
	var eye := Vector3(sin(heading) * cos(CameraRig.PITCH), sin(CameraRig.PITCH), cos(heading) * cos(CameraRig.PITCH)) * distance
	var frame := Transform3D(Basis.IDENTITY, eye).looking_at(Vector3.ZERO, Vector3.UP).affine_inverse()
	var focal := screen.y / 2.0 / tan(deg_to_rad(38.0) / 2.0)
	var projector := func(at: Vector3) -> Vector3:
		var seen: Vector3 = frame * at
		if seen.z >= -0.1:
			return Vector3.ZERO
		return Vector3(screen.x / 2.0 + seen.x * focal / -seen.z, screen.y / 2.0 - seen.y * focal / -seen.z, focal / -seen.z)
	return [projector, eye]


func test_no_label_lies_on_a_label_a_body_or_the_title_in_the_crowd() -> void:
	seed(7)
	var world := crowd()
	settle(world, 12.0)
	var view := WorldView.new()
	view._ready()
	var screen := Vector2(1152.0, 720.0)
	var optics := lens(world.band_goal() + WorldView.CACHE_RADIUS, screen)
	var projector: Callable = optics[0]
	var eye: Vector3 = optics[1]
	var up := Vector3(0.0, cos(CameraRig.PITCH), -sin(CameraRig.PITCH))
	var title_at: Vector3 = projector.call(up * StarSystem.title_lift(world.band_radius, up, world.band_height, world.band_reach()))
	var title_size: Vector2 = Hud.monospace(true).get_string_size("Gradjöng", HORIZONTAL_ALIGNMENT_LEFT, -1, StarSystem.LABEL_SIZE) * StarSystem.LABEL_PIXEL * title_at.z
	var title := Rect2(Vector2(title_at.x, title_at.y) - title_size / 2.0, title_size)
	view.labels.projector = projector
	view.labels.reference = CameraRig.DISTANCE
	var blocked: Array[Rect2] = [title]
	view.labels.keep_out = blocked
	for frame in 3:
		world.update(0.05)
		view.draw(world, eye)
	var placed: Dictionary = view.labels.placed()
	var owners := {}
	for ask in view.labels._asked:
		owners[ask["key"]] = ask["owner"]
	var keys := placed.keys()
	var clashes := PackedStringArray()
	for a in keys.size():
		for b in range(a + 1, keys.size()):
			if Rect2(placed[keys[a]]).intersects(placed[keys[b]]):
				clashes.append("%s over %s" % [keys[a], keys[b]])
		for disc in view.labels.discs():
			if disc["owner"] != owners[keys[a]] and Rect2(placed[keys[a]]).intersects(disc["box"]):
				clashes.append("%s over the body of %s" % [keys[a], disc["owner"]])  # a worker's own moons too: they keep to the side away from its name
		if Rect2(placed[keys[a]]).intersects(title):
			clashes.append("%s under the title" % keys[a])
	check(clashes.is_empty(), "labels overlap: %s" % ", ".join(clashes.slice(0, 6)))
	equal(view.labels.discs().size(), 16 + 3 + 2 + 46 + 40, "every worker, cache, source, evaluation and moon is a body the labels keep off")
	for key in keys:
		var own := view.labels.discs().filter(func(disc: Dictionary) -> bool: return disc["owner"] == owners[key])
		if own.size() == 1:
			var body: Rect2 = own[0]["box"]
			var core := Rect2(body.get_center() - body.size / 4.0, body.size / 2.0)
			check(not Rect2(placed[key]).intersects(core), "%s lies on its own body" % key)
	for worker in world.workers:
		check(placed.has("name:" + worker), "worker %s keeps its name" % worker)
	for cache in world.caches:
		check(placed.has("name:" + cache), "cache %s keeps its name" % cache)
	var asked := view.labels._asked.size()
	check(asked > placed.size(), "the crowd asks for more labels than fit (%d): some give way (%d shown)" % [asked, placed.size()])
	check(not view.labels.covered(title), "no body of the system is under the sun's name: it stands above the far edge")
	check(title.end.y < projector.call(Vector3(0, 0, -world.band_radius)).y, "above the cache band's far point on screen")
	near(StarSystem.title_lift(0.0, up), World.SUN_RADIUS * StarSystem.LABEL_LIFT, 1e-6, "a bare sun keeps its name just over it")
	near(StarSystem.title_fade(1.0, true, 10.0), StarSystem.TITLE_COVERED, 1e-6, "should a body come under it from another angle, the name steps back")
	near(StarSystem.title_fade(StarSystem.TITLE_COVERED, false, 10.0), 1.0, 1e-6, "and comes back when the space clears")
	view.free()


func test_a_label_keeps_clear_of_its_body_at_any_zoom_and_is_left_out_without_room() -> void:
	var pool := LabelPool.new()
	for distance in [40.0, 82.0, 400.0]:
		pool.eye = Vector3(0, 0, distance)
		pool.begin()
		pool.beside("ci-portal-k3s-shard-02", Vector3.ZERO, 1.0, 1.0, Color.WHITE)
		pool.beside("under", Vector3.ZERO, -1.0, 1.0, Color.WHITE)
		var above: Dictionary = pool._asked[0]
		var height: float = LabelPool.extent(above["text"], above["pixel"]).y
		check(above["at"].y - height / 2.0 >= 1.0 + height * LabelPool.CLEAR * 0.8, "from %s away the label's near edge is clear of the body: %s" % [distance, above["at"].y - height / 2.0])
		check(pool._asked[1]["at"].y < -1.0, "and a label under the body hangs under it")
	pool.begin()
	pool.beside("ci-portal-k3s-shard-02", Vector3.ZERO, 1.0, 1.0, Color.WHITE, 1.0, LabelPool.RANK_JOB, "", "", 2.0)
	equal(pool._asked.size(), 0, "a name wider than its body's room is left out: the body is its glyph")
	pool.beside("ci-portal-k3s-shard-02", Vector3.ZERO, 1.0, 1.0, Color.WHITE, 1.0, LabelPool.RANK_JOB, "", "", 200.0)
	equal(pool._asked.size(), 1, "with room it shows")
	pool.free()


func test_a_crowd_of_evaluations_spreads_over_more_lanes_and_evenly_round_each() -> void:
	seed(5)
	var world := World.new()
	for index in 40:
		world.apply(Effects.EvaluationChanged.new("e%02d" % index, "building", "job-%02d" % index, "task-1"))
	settle(world, 10.0)
	var counts := {}
	for evaluation in world.evaluations.values():
		counts[evaluation.lane] = counts.get(evaluation.lane, 0) + 1
	equal(counts.size(), World.EVAL_LANES, "40 evaluations of one task use every lane, not only their task's")
	check(counts.values().max() <= 8, "none crowded: %s" % str(counts))
	var nearest := INF
	var all := world.evaluations.values()
	for a in all.size():
		for b in range(a + 1, all.size()):
			nearest = minf(nearest, all[a].position.distance_to(all[b].position))
	check(nearest > 2.0 * WorldView.EVALUATION_REACH, "every evaluation has its own room, glow and all: nearest %.2f" % nearest)
	check(World.EVAL_ORBIT + World.EVAL_LANE * (World.EVAL_LANES - 1) < FleetMoons.RING_BASE, "the outermost lane is inside the fleet's pool rings")
	near(World.lane_gap(2), PI, 1e-6, "two of a lane fly opposite one another")
	near(World.lane_gap(7), TAU / 8.0, 1e-6, "seven are never closer than an eighth of the round")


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
	equal(VmMoons.orbit_for(18), VmMoons.ORBIT, "up to 18 moons fit the arc of the resting orbit")
	near(VmMoons.orbit_for(40), 40.0 * VmMoons.PITCH / VmMoons.ARC, 1e-4, "40 guests on one host: the orbit widens")
	for index in 40:
		var turn := VmMoons.NEAR + VmMoons.place_of(index, 40)
		check(absf(wrapf(turn - PI / 2.0, -PI, PI)) > PI / 3.0 - 0.01, "no moon stands on the far side, where its worker's name is: %.2f" % turn)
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


func test_a_label_taking_anothers_place_waits_for_it_to_fade_out() -> void:
	var pool := LabelPool.new()
	pool.projector = func(at: Vector3) -> Vector3: return Vector3(at.x, at.y, 100.0)
	pool.delta = 0.1
	var ranks := [LabelPool.RANK_BODY, LabelPool.RANK_DETAIL]
	var both := 0
	var shown := {"a": 0.0, "b": 0.0}
	for frame in 40:
		if frame == 15:
			ranks.reverse()
		pool.begin()
		pool.show_text("first label", Vector3(100, 100, 0), Color.WHITE, 1.0, ranks[0], "a", "a")
		pool.show_text("second label", Vector3(100.2, 100, 0), Color.WHITE, 1.0, ranks[1], "b", "b")
		pool.commit()
		shown = {"a": pool._shown.get("a", 0.0), "b": pool._shown.get("b", 0.0)}
		both += int(shown["a"] > 0.0 and shown["b"] > 0.0)
		if frame == 14:
			equal([shown["a"], shown["b"]], [1.0, 0.0], "the higher rank shows, the other does not")
	equal(both, 0, "never both on screen, not even while one fades out and the other in")
	equal([shown["a"], shown["b"]], [0.0, 1.0], "and the new holder of the place is whole in the end")
	pool.free()


func test_from_a_rotated_camera_the_moons_and_the_title_still_keep_clear_of_the_names() -> void:
	for heading in [1.2, -2.4]:
		seed(7)
		var world := crowd()
		world.view_heading = heading
		settle(world, 12.0)
		var view := WorldView.new()
		view._ready()
		var screen := Vector2(1152.0, 720.0)
		var optics := lens(world.band_goal() + WorldView.CACHE_RADIUS, screen, heading)
		var projector: Callable = optics[0]
		var up := Vector3(0.0, cos(CameraRig.PITCH), -sin(CameraRig.PITCH)).rotated(Vector3.UP, heading)
		var title_at: Vector3 = projector.call(up * StarSystem.title_lift(world.band_radius, up, world.band_height, world.band_reach()))
		var title_size: Vector2 = Hud.monospace(true).get_string_size("Gradjöng", HORIZONTAL_ALIGNMENT_LEFT, -1, StarSystem.LABEL_SIZE) * StarSystem.LABEL_PIXEL * title_at.z
		var title := Rect2(Vector2(title_at.x, title_at.y) - title_size / 2.0, title_size)
		view.labels.projector = projector
		for frame in 3:
			world.update(0.05)
			view.draw(world, optics[1])
		var placed: Dictionary = view.labels.placed()
		check(not view.labels.covered(title), "from %.1f rad round, no body is under the sun's name" % heading)
		for worker in world.workers:
			check(placed.has("name:" + worker), "from %.1f rad round, worker %s keeps its name" % [heading, worker])
			if not placed.has("name:" + worker):
				continue
			for disc in view.labels.discs():
				if disc["family"] == worker and str(disc["owner"]).begins_with("vm"):
					check(not Rect2(placed["name:" + worker]).intersects(disc["box"]), "from %.1f rad round, a moon of %s is under its name" % [heading, worker])
		view.free()


func test_a_burst_of_events_and_membership_changes_leaves_the_rest_of_the_scene_still() -> void:
	seed(21)
	var world := World.new()
	connect_workers(world, 12)
	world.apply(Effects.CachesListed.new({"c1": "main-cache", "c2": "staging-cache", "c3": "scratch-cache"}))
	start_jobs(world, 0, 20, 12)
	settle(world, 14.0)
	var view := WorldView.new()
	view._ready()
	var optics := lens(world.band_goal() + WorldView.CACHE_RADIUS, Vector2(1152.0, 720.0))
	view.labels.projector = optics[0]
	view.labels.delta = 3.0 * FRAME
	for warm in 60:
		world.update(FRAME)
		view.draw(world, optics[1])
	var flips_before: int = view.labels.flips
	var ring := world.ring_goal()
	var band := world.band_goal()
	var moons := {}
	for id in world.vms:
		moons[id] = world.vms[id].offset
	var lanes := {}
	for id in world.evaluations:
		lanes[id] = world.evaluations[id].offset
	var before := places_of(world)
	var worst := ""
	var worst_over := 0.0
	var jolts := 0
	var flashes := 0.0
	var shaking := false
	var frames := 600
	for frame in frames:
		if frame % 3 == 0:
			var worker := "w%02d" % (frame / 3 % 12)
			world.apply(Effects.WorkerMessage.new(worker, frame % 2 == 0, "log_chunk", 4096))  # 200 events in the ten seconds
		if frame % 30 == 0 and frame < 300:
			start_jobs(world, 20 + frame / 30, 21 + frame / 30, 12)  # 10 jobs come: 20 bodies
		if frame % 30 == 15 and frame >= 300:
			var job := 20 + (frame - 300) / 30
			world.apply(Effects.EvaluationChanged.new("e%02d" % job, "failed"))  # and go again, failing: 20 more changes
			world.apply(Effects.VmChanged.new(world.vms["vm%02d" % job].worker_id, "vm%02d" % job, "stopped", "exec:j%02d" % job))
		world.update(FRAME)
		if frame % 3 == 0:
			view.draw(world, optics[1])
		var now := places_of(world)
		for key in before:
			if not now.has(key):
				continue
			var moved: float = Vector3(now[key][0]).distance_to(before[key][0])
			var allowed := 0.06 if key.begins_with("worker") or key.begins_with("cache") or key.begins_with("source") else 0.2
			if moved - allowed > worst_over:
				worst_over = moved - allowed
				worst = "%s moved %.3f in a frame (%.2f allowed)" % [key, moved, allowed]
		for key in now:
			if before.has(key):
				before[key] = now[key]
		near(world.ring_goal(), ring, 1e-6, "the workers' ring keeps its size through the burst")
		near(world.band_goal(), band, 1e-6, "and the cache band")
		if world.shake > 0.05 and not shaking:
			jolts += 1
		shaking = world.shake > 0.05
		if frame > 120:
			flashes = maxf(flashes, world.core_flash)
	check(worst.is_empty(), "a body that did not change was moved: %s" % worst)
	for id in moons:
		near(world.vms[id].offset, moons[id], 1e-6, "moon %s kept its place while others came and went" % id)
	for id in lanes:
		near(world.evaluations[id].offset, lanes[id], 1e-6, "evaluation %s kept its place in its lane" % id)
	check(jolts <= 1, "ten failures in five seconds shake the camera once, not ten times: %d" % jolts)
	check(world.bustle > World.CALM_RATE, "the stream counts as busy: %.1f events a second" % world.bustle)
	check(flashes < 0.2, "the sun glows steadily under the flood instead of flashing with every message: %.2f" % flashes)
	var flips: int = view.labels.flips - flips_before
	var shown: int = view.labels.placed().size()
	check(flips <= 24 + 3 * 20, "names change hands for the 20 bodies that came and went (a few each), not frame to frame: %d flips with %d shown" % [flips, shown])
	view.free()


func test_a_place_on_a_round_depends_on_the_slot_alone_and_a_size_does_not_flip_at_its_edge() -> void:
	equal([Spacing.spread(0), Spacing.spread(1), Spacing.spread(2), Spacing.spread(3), Spacing.spread(4)], [0.0, 0.5, 0.25, 0.75, 0.125])
	var seen := {}
	for slot in 64:
		check(not seen.has(Spacing.spread(slot)), "every slot its own place")
		seen[Spacing.spread(slot)] = true
	equal([Spacing.centred(0), Spacing.centred(1), Spacing.centred(2), Spacing.centred(3), Spacing.centred(4)], [0, 1, -1, 2, -2])
	equal(Spacing.capacity(1), 18)
	equal(Spacing.capacity(19), 24)
	equal(Spacing.capacity(19, 18), 24, "it grows as soon as it must")
	equal(Spacing.capacity(18, 24), 24, "and does not shrink back at the edge")
	equal(Spacing.capacity(17, 24), 24)
	equal(Spacing.capacity(9, 24), 18, "only once the bodies would fit half the step below")
	equal(Spacing.capacity(300), 300, "past the last step, the count itself")
	for slot in 18:
		check(absf(VmMoons.place_of(slot, 18)) <= VmMoons.ARC / 2.0 + 1e-6, "a moon's place is on the arc")


func test_a_label_holds_the_place_it_won_and_stays_away_once_it_lost_it() -> void:
	var pool := LabelPool.new()
	pool.projector = func(at: Vector3) -> Vector3: return Vector3(at.x, at.y, 100.0)
	pool.delta = 0.1
	for frame in 100:
		var first := LabelPool.RANK_BODY if frame % 2 == 0 else LabelPool.RANK_DETAIL
		var second := LabelPool.RANK_DETAIL if frame % 2 == 0 else LabelPool.RANK_BODY
		pool.begin()
		pool.show_text("first label", Vector3(100, 100, 0), Color.WHITE, 1.0, first, "a", "a")
		pool.show_text("second label", Vector3(100.2, 100, 0), Color.WHITE, 1.0, second, "b", "b")
		pool.commit()
	check(pool.flips <= 2 * ceili(10.0 / LabelPool.HOLD), "two names whose ranks swap every frame change hands once per hold, not every frame: %d flips in 10 s" % pool.flips)
	check(pool.flips >= 2, "but they do change hands")
	pool.free()


func test_a_stream_of_new_evaluations_is_identified_two_at_a_time() -> void:
	var world := World.new()
	for index in 9:
		world.apply(Effects.EvaluationChanged.new("e%d" % index, "queued", "job-%d" % index))
		world.update(0.05)
	var fresh := DetectionOverlay.newest(world.evaluations.values(), world.time, DetectionOverlay.EVALUATIONS_AT_ONCE)
	equal(fresh.map(func(body: Bodies.Evaluation) -> String: return body.id), ["e8", "e7"], "the two newest")
	settle(world, Detection.DURATION + 1.0)
	equal(DetectionOverlay.newest(world.evaluations.values(), world.time, 2), [], "none once they are known")

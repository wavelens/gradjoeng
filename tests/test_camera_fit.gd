# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_fit_distance_holds_a_sphere_in_the_tighter_of_height_and_width() -> void:
	var half := tan(deg_to_rad(38.0) / 2.0)
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.0, 0.2), 10.0 * CameraRig.FIT_MARGIN / (half * 1.6), 1e-4, "a wide window at a low pitch: the disc is flat, the width decides")
	var thick := 1.0 + CameraRig.FIT_THICKNESS
	var tilted := sin(CameraRig.PITCH) + CameraRig.FIT_THICKNESS
	near(CameraRig.fit_distance(10.0, 38.0, 1.6), 10.0 * tilted * CameraRig.FIT_MARGIN / half, 1e-4, "at the resting pitch the tilted disc is tall enough that the height decides")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.0, PI / 2.0), 10.0 * thick * CameraRig.FIT_MARGIN / half, 1e-4, "seen from above the disc is round: the height decides")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25, PI / 2.0), 10.0 * thick * CameraRig.FIT_MARGIN / (half * 0.5), 1e-4, "a band over the bottom quarter leaves half of the lower half (the look point stays in the window's middle)")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25), 10.0 * tilted * CameraRig.FIT_MARGIN / (half * 0.5), 1e-4, "a band over the bottom quarter pushes the camera out at the resting pitch too")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.8), CameraRig.fit_distance(10.0, 38.0, 1.6, CameraRig.CUT_MOST), 1e-4, "a band taller than CUT_MOST shrinks the system no further")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.1, 0.2), CameraRig.fit_distance(10.0, 38.0, 1.6, 0.0, 0.2), 1e-4, "at a low pitch the flat disc's width decides, band or not")
	near(CameraRig.fit_distance(0.0, 38.0, 1.6), CameraRig.DISTANCE_RANGE.x, 1e-6, "never closer than the range")
	near(CameraRig.fit_distance(1e6, 38.0, 1.6), CameraRig.DISTANCE_RANGE.y, 1e-6, "never farther than the range")
	var rig := CameraRig.new()
	near(rig.fit_to(5.0), CameraRig.DISTANCE, 1e-6, "a small system keeps the resting framing")
	var far := rig.fit_to(60.0)
	check(far > CameraRig.DISTANCE, "a wide system slides the camera out: %.1f" % far)
	near(rig.goal_distance, far, 1e-6, "as the goal the follow eases to")
	rig.zoom_to(CameraRig.notch(rig.goal_distance, true))
	check(rig.goal_distance < far, "a wheel notch afterwards still moves it")
	rig.free()


func test_moon_counts_fall_into_doubling_bands() -> void:
	equal([0, 1, 16, 17, 32, 33, 64, 65, 128, 129, 256].map(FleetMoons.count_band), [0, 0, 0, 5, 5, 6, 6, 7, 7, 8, 8])


func test_the_auto_fit_key_follows_the_bands_the_dispatchers_and_the_reach() -> void:
	var moons := FleetMoons.new()
	equal(moons.fit_key(), [0, 0, 0, 0], "no moons")
	var nodes := []
	for index in 8:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	moons.observe(Fleet.parse({"nodes": nodes}), 0.0)
	var at_rest := roundi((FleetMoons.RING_BASE + 1.5) / FleetMoons.EXTENT_STEP)
	equal(moons.fit_key(), [0, 0, 0, at_rest], "on the pool ring: no dispatchers, the ring's reach")
	moons.set_parents({"x86": ["w-a", "w-b"]})
	moons.update(0.05, {"w-a": Vector3(40, 0, 0), "w-b": Vector3(-40, 0, 0)})
	var key := moons.fit_key()
	equal(key.slice(0, 3), [0, 1, 2], "one label, two workers")
	check(key[3] > at_rest, "the reach grew to the workers' orbits: %s" % str(key))
	moons.update(0.05, {"w-a": Vector3(40, 0, 0)})
	equal(moons.fit_key().slice(0, 3), [0, 1, 2], "a worker without a body is still a dispatcher in the key")


func test_the_resting_framing_is_a_gentle_tilt_from_the_front_and_home_eases_back_to_it() -> void:
	var rig := CameraRig.new()
	check(CameraRig.PITCH >= 0.5 and CameraRig.PITCH <= 0.9, "a gentle tilt above the plane, never edge-on: %s" % CameraRig.PITCH)
	check(CameraRig.PITCH > CameraRig.PITCH_RANGE.x and CameraRig.PITCH < CameraRig.PITCH_RANGE.y, "inside the drag's range")
	equal([rig.yaw, rig.pitch, rig.goal_yaw, rig.goal_pitch], [0.0, CameraRig.PITCH, 0.0, CameraRig.PITCH], "at rest from the start")
	check(rig.at_home())
	rig.drag(Vector2(200.0, -60.0))
	check(rig.yaw < 0.0 and rig.pitch < CameraRig.PITCH, "a drag orbits")
	equal([rig.goal_yaw, rig.goal_pitch], [rig.yaw, rig.pitch], "and holds: the goals follow the drag")
	check(not rig.at_home())
	rig.home()
	equal([rig.goal_yaw, rig.goal_pitch], [0.0, CameraRig.PITCH], "home sets the goals back")
	check(rig.at_home())
	check(rig.yaw != 0.0, "the camera itself eases there (follow), it does not jump")
	rig.free()


func test_a_drag_keeps_the_pitch_inside_its_range_and_the_yaw_wrapped() -> void:
	var rig := CameraRig.new()
	rig.drag(Vector2(0.0, 10000.0))
	equal(rig.pitch, CameraRig.PITCH_RANGE.y, "no further than straight down")
	rig.drag(Vector2(0.0, -10000.0))
	equal(rig.pitch, CameraRig.PITCH_RANGE.x)
	rig.drag(Vector2(10000.0, 0.0))
	check(rig.yaw >= -PI and rig.yaw <= PI, "wrapped")
	rig.free()


func test_the_auto_fit_distance_follows_the_resting_pitch() -> void:
	var rig := CameraRig.new()
	rig.drag(Vector2(0.0, -200.0))
	rig.home()
	var fit := rig.fit_to(60.0)
	near(fit, maxf(CameraRig.DISTANCE, CameraRig.fit_distance(60.0, rig.fov, 16.0 / 9.0, 0.0, CameraRig.PITCH)), 1e-4, "fit for the pitch the camera eases to, not the one it is leaving")
	rig.free()


func test_a_crown_or_a_floor_widens_the_frame_round_the_look_point() -> void:
	var half := tan(deg_to_rad(38.0) / 2.0)
	var plain := CameraRig.fit_distance(55.0, 38.0, 1.6)
	near(CameraRig.framed(55.0, 0.0, 38.0, 1.6), plain, 1e-4, "no crown: the plain fit")
	var edge := 55.0 * (sin(CameraRig.PITCH) + CameraRig.FIT_THICKNESS)
	near(CameraRig.framed(55.0, edge * 0.9, 38.0, 1.6, 0.0, CameraRig.PITCH, edge * 0.5), plain, 1e-4, "a crown and a floor inside the disc change nothing")
	near(CameraRig.framed(55.0, 64.0, 38.0, 1.6), 64.0 * CameraRig.FIT_MARGIN / half, 1e-3, "a crown above the disc sets the room on both sides of the look point")
	near(CameraRig.framed(55.0, 64.0, 38.0, 1.6, 0.0, CameraRig.PITCH, 70.0), 70.0 * CameraRig.FIT_MARGIN / half, 1e-3, "a floor deeper than the crown is high does")
	near(CameraRig.framed(55.0, 64.0, 38.0, 1.6, 0.1, CameraRig.PITCH, 60.0), 60.0 * CameraRig.FIT_MARGIN / (half * 0.8), 1e-3, "a band at the bottom takes its height out of the floor's half only")
	near(CameraRig.framed(55.0, 64.0, 38.0, 1.6, 0.1), maxf(64.0 * CameraRig.FIT_MARGIN / half, CameraRig.fit_distance(55.0, 38.0, 1.6, 0.1)), 1e-3, "and never out of the crown's")
	var rig := CameraRig.new()
	near(rig.fit_to(55.0, 0.0, 64.0), maxf(CameraRig.DISTANCE, CameraRig.framed(55.0, 64.0, rig.fov, 16.0 / 9.0) / rig.fit()), 1e-4, "fit_to sets that distance as its goal")
	equal(rig.v_offset, 0.0, "and slides nothing")
	rig.free()


## A window of `size` with a camera rig in it, fitted to a system (`radius`, `crown`, `floor_`
## and a band over the bottom `cut` of the window) and settled; [viewport, rig] (await it).
func framing(size: Vector2i, radius: float, crown: float, floor_: float = 0.0, cut: float = 0.0, anchor: Vector3 = Vector3.ZERO) -> Array:
	var tree: SceneTree = Engine.get_main_loop()
	if not tree.root.is_inside_tree():
		await tree.process_frame  # the first test of a run comes before the tree's first frame
	var viewport := SubViewport.new()
	viewport.size = size
	tree.root.add_child(viewport)
	var rig := CameraRig.new()
	rig.still = true
	viewport.add_child(rig)
	rig.anchor = anchor
	rig.bottom_cut = cut
	rig.fit_to(radius, cut, crown, floor_)
	settle_rig(rig)
	return [viewport, rig]


func settle_rig(rig: CameraRig) -> void:
	for frame in 200:
		rig.follow(0.0, 0.05)
	rig.force_update_transform()


const WINDOWS: Array[Vector2i] = [Vector2i(2000, 1250), Vector2i(1600, 1000), Vector2i(1920, 1080), Vector2i(1152, 720), Vector2i(900, 1400), Vector2i(3440, 1080), Vector2i(800, 600)]


## A world of `workers` workers, `caches` caches and `sources` substituters at rest, and what a
## fit takes from it as main does: [world, radius, crown].
func system_of(workers: int, caches: int, sources: int = 0) -> Array:
	var world := World.new()
	for index in workers:
		world.worker_body("w%03d" % index)
	for index in caches:
		world.apply(Effects.CacheStored.new("c%02d" % index))
	for index in sources:
		world.substituters.observe("source-%d" % index)
	for frame in 400:
		world.update(0.05)
	var radius := World.SUN_RADIUS * 1.6
	for worker in world.workers.values():
		radius = maxf(radius, maxf(Vector3(worker.position).length(), world.ring_goal()) + WorldView.WORKER_RADIUS * 2.5)
	var up := Vector3(0.0, cos(CameraRig.PITCH), -sin(CameraRig.PITCH))
	var banded := not world.caches.is_empty() or not world.substituters.is_empty()
	var crown := StarSystem.title_lift(world.band_goal(), up, world.height_goal(), world.band_reach() if banded else -1.0) + StarSystem.LABEL_SIZE * StarSystem.LABEL_PIXEL
	return [world, radius, crown]


func test_the_home_framing_puts_the_sun_in_the_middle_of_the_window() -> void:
	for bodies in [[2, 0], [2, 3], [8, 3], [10, 2], [16, 3], [48, 6], [128, 12]]:
		var system := system_of(bodies[0], bodies[1])
		var world: World = system[0]
		for size in WINDOWS:
			for cut in [0.0, 0.05, 0.2]:
				var framed: Array = await framing(size, system[1], system[2], 0.0, cut)
				var rig: CameraRig = framed[1]
				var what := "%d workers, %d caches in %dx%d, a band over %.2f" % [bodies[0], bodies[1], size.x, size.y, cut]
				var middle := Vector2(size) / 2.0
				var sun := rig.unproject_position(World.server_position())
				check(sun.distance_to(middle) < 0.5, "%s: the sun is at %s, the middle is %s" % [what, sun, middle])
				if CameraRig.framed(system[1], system[2], rig.fov, Vector2(size).aspect(), cut) >= CameraRig.DISTANCE_RANGE.y:
					framed[0].free()
					continue  # a system too wide for the farthest camera: centred all the same, its rim past the frame
				var window := Rect2(Vector2.ZERO, Vector2(size))
				var title := rig.unproject_position(rig.global_basis.y * system[2])
				check(window.has_point(title), "%s: the top of the sun's name is in the frame: %s" % [what, title])
				var lowest_cache := -INF
				for cache in world.caches.values():
					var seen := rig.unproject_position(cache.position)
					check(window.has_point(seen), "%s: a cache is in the frame: %s" % [what, seen])
					check(seen.y > title.y, "%s: under the sun's name" % what)
					lowest_cache = maxf(lowest_cache, seen.y)
				var highest_worker := INF
				for worker in world.workers.values():
					var seen := rig.unproject_position(worker.position)
					check(window.has_point(seen), "%s: a worker is in the frame: %s" % [what, seen])
					check(seen.y < size.y * (1.0 - cut + 0.01), "%s: above the band (a wide ring's nearest worker may touch its top edge): %s" % [what, seen])
					highest_worker = minf(highest_worker, seen.y)
				check(lowest_cache < highest_worker, "%s: the caches are above every worker on screen (%.0f against %.0f)" % [what, lowest_cache, highest_worker])
				framed[0].free()


func test_the_system_is_framed_as_large_as_its_own_reach_allows() -> void:
	# the cache band hangs just over the far edge, so the frame the sun's name needs is not much
	# taller than the one the workers' disc needs: the system is not a small cluster in the middle
	for bodies in [[2, 3], [8, 3], [10, 2], [16, 3]]:
		var system := system_of(bodies[0], bodies[1])
		var world: World = system[0]
		for size in [Vector2i(2000, 1250), Vector2i(1920, 1080), Vector2i(3440, 1080)]:
			var framed: Array = await framing(size, system[1], system[2])
			var rig: CameraRig = framed[1]
			var edge := world.band_goal()
			var near_edge := rig.unproject_position(Vector3(0.0, 0.0, edge))
			var share: float = (near_edge.y - size.y / 2.0) / (size.y / 2.0)
			check(share > 0.6 and share < 1.0, "%d workers, %d caches in %dx%d: the system's near edge is %.2f of the way from the sun to the window's bottom" % [bodies[0], bodies[1], size.x, size.y, share])
			framed[0].free()


func test_a_wormhole_under_the_system_keeps_the_sun_in_the_middle() -> void:
	for size in WINDOWS:
		var framed: Array = await framing(size, 43.0, 52.0, 70.0, 0.05)
		var rig: CameraRig = framed[1]
		var middle := Vector2(size) / 2.0
		check(rig.unproject_position(Vector3.ZERO).distance_to(middle) < 0.5, "%dx%d: the sun is in the middle with room made below" % [size.x, size.y])
		var mouth := rig.unproject_position(-rig.global_basis.y * 70.0)
		check(mouth.y < size.y * 0.95, "%dx%d: and the wormhole is above the band: %s" % [size.x, size.y, mouth])
		framed[0].free()


func test_a_zoom_and_home_keep_the_look_point_in_the_middle_of_the_window() -> void:
	for size in WINDOWS:
		var anchor := Vector3(3.0, 0.0, -2.0)
		var framed: Array = await framing(size, 43.0, 52.0, 0.0, 0.05, anchor)
		var rig: CameraRig = framed[1]
		var middle := Vector2(size) / 2.0
		var fitted := rig.goal_distance
		for notches in [1, 3, 6, 10, -2, -5]:
			rig.zoom_to(CameraRig.notch(fitted, notches > 0, absf(notches)))
			settle_rig(rig)
			check(rig.unproject_position(anchor).distance_to(middle) < 0.5, "%dx%d, %d notches: the look point has not moved on the screen: %s" % [size.x, size.y, notches, rig.unproject_position(anchor)])
		rig.drag(Vector2(240.0, -80.0))
		settle_rig(rig)
		check(rig.unproject_position(anchor).distance_to(middle) < 0.5, "%dx%d: a drag orbits the look point where it stands" % [size.x, size.y])
		rig.home()
		near(rig.fit_to(43.0, 0.05, 52.0), fitted, 1e-4, "home and a fit give the distance of the first fit")
		settle_rig(rig)
		equal([snappedf(rig.yaw, 1e-4), snappedf(rig.pitch, 1e-4)], [0.0, snappedf(CameraRig.PITCH, 1e-4)], "the resting angle again")
		near(rig.distance, fitted, 1e-3)
		check(rig.unproject_position(anchor).distance_to(middle) < 0.5, "%dx%d: home is the same framing, the look point in the middle" % [size.x, size.y])
		framed[0].free()

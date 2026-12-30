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
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25, PI / 2.0), 10.0 * thick * CameraRig.FIT_MARGIN / (half * 0.75), 1e-4, "a band over the bottom quarter leaves three quarters (the centre lifted over it)")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25), 10.0 * tilted * CameraRig.FIT_MARGIN / (half * 0.75), 1e-4, "a band over the bottom quarter pushes the camera out at the resting pitch too")
	near(CameraRig.fit_distance(10.0, 38.0, 1.6, 0.25, 0.2), CameraRig.fit_distance(10.0, 38.0, 1.6, 0.0, 0.2), 1e-4, "at a low pitch the flat disc's width decides, band or not")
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


func test_a_crown_above_the_system_slides_the_view_up_instead_of_shrinking_the_ring() -> void:
	var plain := CameraRig.crowned(55.0, 0.0, 38.0, 1.6)
	equal(plain, Vector2(CameraRig.fit_distance(55.0, 38.0, 1.6), 0.0), "no crown: the plain fit, the view where it was")
	var edge := 55.0 * (sin(CameraRig.PITCH) + CameraRig.FIT_THICKNESS)
	var crowned := CameraRig.crowned(55.0, 64.0, 38.0, 1.6)
	var below := edge * CameraRig.NEAR_SWELL
	near(crowned.y, (64.0 - below) / 2.0, 1e-4, "the view slides up by half of what the crown adds over the disc's near half")
	var half := tan(deg_to_rad(38.0) / 2.0)
	near(crowned.x, (below + 64.0) / 2.0 * CameraRig.FIT_MARGIN / half, 1e-3, "and the camera backs off only as far as the taller frame needs")
	var centred := 64.0 * CameraRig.FIT_MARGIN / half
	check(crowned.x < centred * 0.95, "well short of a frame widened round the centre for the crown: %.0f against %.0f" % [crowned.x, centred])
	var rig := CameraRig.new()
	rig.fit_to(55.0, 0.0, 64.0)
	near(rig.rise_goal, crowned.y, 1e-4, "fit_to sets the slide as its goal")
	rig.fit_to(55.0)
	near(rig.rise_goal, 0.0, 1e-6, "and takes it back without a crown")
	rig.free()


func test_a_floor_under_the_system_makes_room_below() -> void:
	var edge := 55.0 * (sin(CameraRig.PITCH) + CameraRig.FIT_THICKNESS)
	var crowned := CameraRig.crowned(55.0, 64.0, 38.0, 1.6)
	var floored := CameraRig.crowned(55.0, 64.0, 38.0, 1.6, 0.0, CameraRig.PITCH, 60.0)
	check(floored.x > crowned.x, "the frame is taller with something under the system: %.0f against %.0f" % [floored.x, crowned.x])
	near(floored.y, (64.0 - 60.0) / 2.0, 1e-4, "and the view sits between the crown and the floor")
	equal(CameraRig.crowned(55.0, 64.0, 38.0, 1.6, 0.0, CameraRig.PITCH, edge * 0.5), crowned, "a floor inside the disc changes nothing")


func test_a_zoom_keeps_the_look_point_where_it_stands_on_the_screen() -> void:
	# a small system under a tall crown: the view is slid up by a rise made for the fitted distance
	var frame := CameraRig.crowned(20.0, 60.0, 38.0, 1.6)
	var fitted := frame.x
	var rise := frame.y
	check(rise > 5.0, "the crown slides the view")
	var half := tan(deg_to_rad(38.0) / 2.0)
	var at_fit := CameraRig.slide(rise, fitted, fitted) / (fitted * half)  # the look point's height on the screen, in half-heights below the middle
	near(CameraRig.slide(rise, fitted, fitted), rise, 1e-4, "at the fitted distance the slide is the rise")
	for notches in [1, 3, 6, 10, -2, -5]:
		var distance := CameraRig.notch(fitted, notches > 0, absf(notches))
		var seen := CameraRig.slide(rise, distance, fitted) / (distance * half)
		near(seen, at_fit, 1e-4, "%d notches: the look point has not moved on the screen" % notches)
		check(absf(seen) < 1.0, "and it is on the screen")
	var kept := rise / (CameraRig.notch(fitted, true, 6.0) * half)
	check(absf(kept) > absf(at_fit) * 1.5, "a rise kept as it was pushes the look point away as the camera closes in: %.2f against %.2f" % [kept, at_fit])
	near(CameraRig.slide(3.0, 50.0, 0.0), 3.0, 1e-4, "no fitted distance, no change")

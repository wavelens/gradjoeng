# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_toggle_follows_a_body_and_a_second_click_releases_it() -> void:
	var focus := Focus.new()
	check(not focus.active())
	check(focus.toggle("evaluation", "e1"), "the first click follows")
	check(focus.is_on("evaluation", "e1"))
	check(focus.toggle("worker", "w1"), "another body switches the focus")
	equal(focus.kind, "worker")
	check(not focus.toggle("worker", "w1"), "the same body again releases")
	check(not focus.active())
	focus.toggle("sun", "")
	focus.release()
	equal([focus.kind, focus.id], ["", ""])


func test_centre_eases_to_the_body_and_keeps_following_it() -> void:
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	focus.update(0.1, Vector3(10, 0, 0))
	check(focus.centre.x > 0.0 and focus.centre.x < 10.0, "part of the way after a short step")
	for i in 60:
		focus.update(0.1, Vector3(10, 0, 0))
	near(focus.centre.x, 10.0, 0.01)
	for i in 60:
		focus.update(0.1, Vector3(0, 0, 12))
	near(focus.centre.z, 12.0, 0.01, "the centre follows the body as it orbits")
	focus.release()
	for i in 60:
		focus.update(0.1, Vector3(99, 99, 99))
	near(focus.centre.length(), 0.0, 0.01, "released, the centre returns to the overview and ignores the body")


func test_nearest_picks_the_body_under_the_pointer_and_prefers_the_smaller_one() -> void:
	var spots: Array[Dictionary] = [
		{"kind": "sun", "id": "", "center": Vector2(100, 100), "radius": 40.0},
		{"kind": "build", "id": "e1/b1", "center": Vector2(110, 100), "radius": 4.0},
		{"kind": "worker", "id": "w1", "center": Vector2(300, 100), "radius": 12.0},
	]
	equal(Focus.nearest(spots, Vector2(111, 101))["kind"], "build", "a build over the sun wins")
	equal(Focus.nearest(spots, Vector2(80, 100))["kind"], "sun")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH - 1))["kind"], "worker", "within reach of the edge")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH + 1)), {}, "past the reach")
	equal(Focus.nearest([], Vector2.ZERO), {})
	var line: Array[Dictionary] = [
		{"kind": "ship", "id": "r#1", "center": Vector2(100, 100), "radius": 9.0},
		{"kind": "ship", "id": "r#2", "center": Vector2(110, 100), "radius": 8.5},
	]
	equal(Focus.nearest(line, Vector2(101, 100))["id"], "r#1", "alike in size: the nearer centre wins over the slightly smaller")
	equal(Focus.nearest(line, Vector2(109, 100))["id"], "r#2")
	var gate: Array[Dictionary] = [
		{"kind": "queue", "id": "q", "center": Vector2(200, 200), "radius": 20.0, "box": Rect2(150, 140, 100, 130)},
		{"kind": "ship", "id": "q#1", "center": Vector2(240, 150), "radius": 6.0},
	]
	equal(Focus.nearest(gate, Vector2(155, 265))["kind"], "queue", "a body with a box is hit anywhere in the box, far from its disc")
	equal(Focus.nearest(gate, Vector2(200, 145))["kind"], "queue", "and over its labels")
	equal(Focus.nearest(gate, Vector2(240, 151))["kind"], "ship", "a small body over the box still wins")
	equal(Focus.nearest(gate, Vector2(150 - Focus.REACH - 1, 200)), {}, "past the box's reach: nothing")
	check(Focus.within(gate[0], Vector2(250 + Focus.REACH - 1, 270 + Focus.REACH - 1)), "the box reaches REACH past its edges")


func test_wheel_notches_stay_in_range() -> void:
	near(CameraRig.notch(82.0, true), 82.0 / CameraRig.ZOOM, 1e-6)
	near(CameraRig.notch(82.0, false), 82.0 * CameraRig.ZOOM, 1e-6)
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.x, true), CameraRig.DISTANCE_RANGE.x, "no closer than the floor")
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.y, false), CameraRig.DISTANCE_RANGE.y, "no farther than the ceiling")


func test_the_camera_is_always_locked_on_a_body() -> void:
	var rig := CameraRig.new()
	equal(rig.look_point(), Vector3.ZERO, "nothing followed: the central body")
	rig.anchor = Vector3(5, 0, -3)
	equal(rig.look_point(), rig.anchor, "the followed body's eased centre")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(900, 50)
	rig._unhandled_input(wheel)
	equal(rig.look_point(), Vector3(5, 0, -3), "a wheel notch toward the screen's corner never moves the look point")
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0, 60)
	pan.position = Vector2(10, 700)
	rig._unhandled_input(pan)
	equal(rig.look_point(), Vector3(5, 0, -3), "nor does a trackpad scroll")
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(200, -80)
	rig._unhandled_input(drag)
	equal(rig.look_point(), Vector3(5, 0, -3), "a drag orbits the body, it never pans away from it")
	check(rig.yaw != 0.0 and rig.pitch != CameraRig.PITCH, "the drag turned the camera")
	rig.free()


func test_a_zoom_slides_the_camera_along_its_line_of_sight() -> void:
	var rig := CameraRig.new()
	rig.anchor = Vector3(8, 0, 0)
	var direction := rig.offset(0.0)
	near(direction.length(), 1.0, 1e-6, "a unit direction")
	rig.zoom_to(CameraRig.notch(rig.goal_distance, true))
	equal(rig.offset(0.0), direction, "the direction to the body is the zoom's own line")
	near(rig.goal_distance, CameraRig.DISTANCE / CameraRig.ZOOM, 1e-6)
	equal(rig.look_point(), Vector3(8, 0, 0), "the body stays at the centre of the screen")
	rig.free()


func test_a_vanished_body_hands_the_lock_to_its_parent_or_the_centre() -> void:
	equal(Focus.parent_of("build", "e1/b1"), PackedStringArray(["evaluation", "e1"]), "a build's evaluation")
	equal(Focus.parent_of("evaluation", "e1"), PackedStringArray(["", ""]), "an evaluation's parent is the centre")
	equal(Focus.parent_of("moon", "x86-1"), PackedStringArray(["", ""]))
	equal(Focus.parent_of("worker", "w1"), PackedStringArray(["", ""]))
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	for i in 60:
		focus.update(0.1, Vector3(10, 0, 0))
	focus.fall_back("evaluation", "e1")
	check(focus.is_on("evaluation", "e1") and focus.active(), "locked on the parent now")
	var before := focus.centre
	focus.update(0.016, Vector3(-10, 0, 0))
	check(before.distance_to(focus.centre) < 1.0, "the centre glides over, it does not jump")
	for i in 60:
		focus.update(0.1, Vector3(-10, 0, 0))
	near(focus.centre.x, -10.0, 0.01, "and settles on the parent")
	focus.fall_back("", "")
	check(not focus.active(), "the centre is the fallback of last resort")
	for i in 60:
		focus.update(0.1, Vector3(99, 99, 99))
	near(focus.centre.length(), 0.0, 0.01, "on the central body, whatever is passed for a body")


func test_labels_stay_screen_sized_through_a_zoom() -> void:
	near(LabelPool.scale_for(CameraRig.DISTANCE, CameraRig.DISTANCE), 1.0, 1e-6, "unchanged at the resting distance")
	near(LabelPool.scale_for(CameraRig.DISTANCE / 4.0, CameraRig.DISTANCE), 0.25, 1e-6, "four times closer, a quarter the world size")
	equal(LabelPool.scale_for(0.0, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.x, "never vanishes")
	equal(LabelPool.scale_for(1e9, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.y, "never explodes")


func test_wheel_pan_and_pinch_all_change_the_camera_zoom() -> void:
	var rig := CameraRig.new()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(300, 200)
	rig._unhandled_input(wheel)
	near(rig.goal_distance, CameraRig.DISTANCE / CameraRig.ZOOM, 1e-4, "a wheel notch up zooms in")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.factor = 2.0
	rig._unhandled_input(wheel)
	near(rig.goal_distance, CameraRig.DISTANCE * CameraRig.ZOOM, 1e-4, "a precise wheel step of factor 2 is two notches out")
	var before := rig.goal_distance
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0, -60)
	pan.position = Vector2(300, 200)
	rig._unhandled_input(pan)
	check(rig.goal_distance < before, "a two-finger scroll up zooms in")
	before = rig.goal_distance
	pan.delta = Vector2(0, 60)
	rig._unhandled_input(pan)
	check(rig.goal_distance > before, "and down zooms out")
	before = rig.goal_distance
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.5
	pinch.position = Vector2(300, 200)
	rig._unhandled_input(pinch)
	near(rig.goal_distance, before / 1.5, 1e-4, "a pinch apart zooms in by its factor")
	pinch.factor = 1.0 / 1.5
	rig._unhandled_input(pinch)
	near(rig.goal_distance, before, 1e-4, "a pinch together zooms back out")
	pinch.factor = 0.5
	for i in 200:
		rig._unhandled_input(pinch)
	equal(rig.goal_distance, CameraRig.DISTANCE_RANGE.y, "clamped at the ceiling")
	var released := InputEventMouseButton.new()
	released.button_index = MOUSE_BUTTON_WHEEL_UP
	released.pressed = false
	rig._unhandled_input(released)
	equal(rig.goal_distance, CameraRig.DISTANCE_RANGE.y, "a wheel release is not a notch")
	rig.free()

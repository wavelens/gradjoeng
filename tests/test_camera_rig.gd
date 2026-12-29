# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_wheel_notches_stay_in_range() -> void:
	near(CameraRig.notch(82.0, true), 82.0 / CameraRig.ZOOM, 1e-6)
	near(CameraRig.notch(82.0, false), 82.0 * CameraRig.ZOOM, 1e-6)
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.x, true), CameraRig.DISTANCE_RANGE.x, "no closer than the floor")
	equal(CameraRig.notch(CameraRig.DISTANCE_RANGE.y, false), CameraRig.DISTANCE_RANGE.y, "no farther than the ceiling")


func test_the_camera_is_always_locked_on_a_body() -> void:
	var rig := CameraRig.new()
	equal(rig.look_point(), Vector3.ZERO, "nothing held: the server")
	rig.anchor = Vector3(5, 0, -3)
	equal(rig.look_point(), rig.anchor, "the held body's eased centre")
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


func test_labels_stay_screen_sized_through_a_zoom() -> void:
	near(LabelPool.scale_for(CameraRig.DISTANCE, CameraRig.DISTANCE), 1.0, 1e-6, "unchanged at the resting distance")
	near(LabelPool.scale_for(CameraRig.DISTANCE / 4.0, CameraRig.DISTANCE), 0.25, 1e-6, "four times closer, a quarter the world size")
	equal(LabelPool.scale_for(0.0, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.x, "never vanishes")
	equal(LabelPool.scale_for(1e9, CameraRig.DISTANCE), LabelPool.SCALE_RANGE.y, "never explodes")


func test_a_wider_workers_ring_slides_the_camera_out_by_the_same_share() -> void:
	near(CameraRig.ring_distance(40.0, 40.0), CameraRig.DISTANCE, 1e-6, "the resting ring keeps the resting framing")
	near(CameraRig.ring_distance(20.0, 40.0), CameraRig.DISTANCE, 1e-6, "never closer than it")
	near(CameraRig.ring_distance(60.0, 40.0), CameraRig.DISTANCE * 1.5, 1e-6, "half again as wide a ring: half again as far")
	equal(CameraRig.ring_distance(1e6, 40.0), CameraRig.DISTANCE_RANGE.y, "never farther than the range")
	var rig := CameraRig.new()
	near(rig.fit_ring(40.0, 40.0), CameraRig.DISTANCE, 1e-6)
	var far := rig.fit_ring(60.0, 40.0)
	near(rig.goal_distance, far, 1e-6, "the goal the follow eases to")
	rig.zoom_to(CameraRig.notch(rig.goal_distance, true))
	check(rig.goal_distance < far, "a wheel notch afterwards still moves it")
	rig.free()

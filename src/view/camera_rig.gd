# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CameraRig
extends Camera3D
## Looks at a body from above the worker ring and never at empty space: the camera is locked on
## the held body (the server when none is held), drifts slowly around it, a drag orbits it and
## the wheel, a two-finger scroll or a pinch zooms along the line of sight to it. Nothing
## translates the camera off a body.

const DISTANCE := 82.0
const PITCH := 0.2
const SWAY := 0.22
const SWAY_PERIOD := 150.0
const DRAG := 0.005
const ZOOM := 1.1
## Zoom per pixel of a trackpad pan: 120 px of two-finger scroll is about two wheel notches.
const PAN_ZOOM := 0.0016
const ZOOM_SETTLE := 0.18
const DISTANCE_RANGE := Vector2(6.0, 400.0)
const PITCH_RANGE := Vector2(-0.2, 1.45)
const SHAKE := 0.3
const FIT_WIDTH := 150.0

var yaw := 0.0
var pitch := PITCH
var distance := DISTANCE
var goal_distance := DISTANCE
## What the camera looks at: the focus's centre, eased by the focus toward the held body.
var anchor := Vector3.ZERO
var _time := 0.0


func _init() -> void:
	fov = 38.0
	near = 0.05
	far = 3000.0


func fit() -> float:
	if not is_inside_tree():
		return 1.0
	var size := get_viewport().get_visible_rect().size
	return maxf(1.0, FIT_WIDTH / (size.aspect() * DISTANCE))


## The point the camera looks at: always the locked body's eased centre.
func look_point() -> Vector3:
	return anchor


## The distance that holds a workers' ring of `ring` the way DISTANCE holds the resting ring of
## `resting`: the same framing, scaled with the ring, never closer than DISTANCE, inside the range.
static func ring_distance(ring: float, resting: float) -> float:
	return clampf(DISTANCE * maxf(ring / maxf(resting, 1e-6), 1.0), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## Slides the camera (eased, by follow) to the distance that holds the workers' ring of `ring`
## (ring_distance). A later wheel or pinch moves the goal as ever. The distance set, for a test
## or a log.
func fit_ring(ring: float, resting: float) -> float:
	var goal := ring_distance(ring, resting)
	zoom_to(goal)
	return goal


func follow(shake: float, delta: float) -> void:
	_time += delta
	distance = lerpf(distance, goal_distance, 1.0 - exp(-delta / ZOOM_SETTLE))
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * SHAKE
	var look := look_point()
	position = look + offset(_time) * distance * fit() + jitter
	look_at(look + jitter, Vector3.UP)


## Unit direction from the look point to the camera at time `at`: the yaw (plus the slow sway) and
## the pitch; the camera sits on this line, so a zoom only slides it along the line.
func offset(at: float) -> Vector3:
	var heading := yaw + sin(at * TAU / SWAY_PERIOD) * SWAY
	return Vector3(sin(heading) * cos(pitch), sin(pitch), cos(heading) * cos(pitch))


## The goal distance after `notches` wheel notches (negative = farther), inside the range.
static func notch(goal: float, closer: bool, notches: float = 1.0) -> float:
	return clampf(goal / pow(ZOOM, notches) if closer else goal * pow(ZOOM, notches), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## The goal distance after a trackpad pan of `delta` pixels (two-finger scroll: up zooms in, like
## the wheel) or a pinch by `factor` (greater than 1 = fingers apart = closer).
static func pan_zoom(goal: float, delta: Vector2) -> float:
	return clampf(goal * exp(delta.y * PAN_ZOOM), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


static func magnify_zoom(goal: float, factor: float) -> float:
	return clampf(goal / maxf(factor, 1e-3), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## Sets the goal distance: the camera slides along its line of sight, the locked body stays centred.
func zoom_to(goal: float) -> void:
	goal_distance = goal


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * DRAG
		pitch = clampf(pitch + event.relative.y * DRAG, PITCH_RANGE.x, PITCH_RANGE.y)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_to(notch(goal_distance, true, maxf(event.factor, 0.05)))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_to(notch(goal_distance, false, maxf(event.factor, 0.05)))
	elif event is InputEventPanGesture:
		zoom_to(pan_zoom(goal_distance, event.delta))
	elif event is InputEventMagnifyGesture:
		zoom_to(magnify_zoom(goal_distance, event.factor))

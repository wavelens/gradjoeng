# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CameraRig
extends Camera3D
## Looks at a body from above the worker ring and never at empty space: the camera is locked on
## the focused body (the server when none is followed), drifts slowly around it, a drag orbits it
## and the wheel zooms along the line of sight to it. Nothing translates the camera off a body.

const DISTANCE := 82.0
const PITCH := 0.2
const SWAY := 0.22
const SWAY_PERIOD := 150.0
const DRAG := 0.005
const ZOOM := 1.18
## Zoom per pixel of a trackpad pan: 120 px of two-finger scroll is about one wheel notch.
const PAN_ZOOM := 0.0014
const ZOOM_SETTLE := 0.18
const DISTANCE_RANGE := Vector2(6.0, 400.0)
const PITCH_RANGE := Vector2(-0.2, 1.45)
const SHAKE := 0.3
const FIT_WIDTH := 150.0
## The room an auto-fit leaves around the system (fit_distance), and how thick the system's disc
## counts on screen beyond its foreshortening (the sun, the glyphs, the tilted orbits): a share
## of its radius.
const FIT_MARGIN := 1.12
const FIT_THICKNESS := 0.12

var yaw := 0.0
var pitch := PITCH
var distance := DISTANCE
var goal_distance := DISTANCE
## What the camera looks at: the focus's centre, eased by the focus toward the locked body.
var anchor := Vector3.ZERO
## The share of the window's height a band covers at the bottom (0 to 0.9): the view's centre is
## lifted by half of it (follow), so the look point sits in the middle of what is left.
var bottom_cut := 0.0
## Extra distance while a flight between star systems runs (the camera pulls away and settles).
var lift := 0.0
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


## The distance at which the system's disc of `radius` around the look point fits a view of
## `fov_deg` (vertical) and `aspect` seen from `pitch_` (radians above the disc; the disc is
## foreshortened to its sine, plus FIT_THICKNESS), with FIT_MARGIN of room, when the bottom
## `bottom_cut_` of the window (0 to 0.9) is covered by a band (the view's centre lifted over it,
## see bottom_cut): the tighter of the height and the width, inside DISTANCE_RANGE.
static func fit_distance(radius: float, fov_deg: float, aspect: float, bottom_cut_: float = 0.0, pitch_: float = PITCH) -> float:
	var half := tan(deg_to_rad(fov_deg) / 2.0)
	var usable := 1.0 - clampf(bottom_cut_, 0.0, 0.9)
	var by_height := radius * (sin(absf(pitch_)) + FIT_THICKNESS) * FIT_MARGIN / (half * usable)
	var by_width := radius * FIT_MARGIN / (half * maxf(aspect, 0.1))
	return clampf(maxf(by_height, by_width), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## Slides the camera out (eased, by follow) until the system's disc of `radius` around the look
## point fits the view, never closer than DISTANCE (the resting framing); `bottom_cut` as for
## fit_distance. A later wheel or pinch moves the goal as ever. The distance set, for a test or
## a log.
func fit_to(radius: float, bottom_cut_: float = 0.0) -> float:
	var aspect := get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0
	var goal := maxf(DISTANCE, fit_distance(radius, fov, aspect, bottom_cut_, pitch) / fit())
	zoom_to(goal)
	return goal


func follow(shake: float, delta: float) -> void:
	_time += delta
	distance = lerpf(distance, goal_distance, 1.0 - exp(-delta / ZOOM_SETTLE))
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * SHAKE
	var look := look_point()
	position = look + offset(_time) * (distance + lift) * fit() + jitter
	look_at(look + jitter, Vector3.UP)
	v_offset = -bottom_cut * tan(deg_to_rad(fov) / 2.0) * (distance + lift) * fit()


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

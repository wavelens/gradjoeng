# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CameraRig
extends Camera3D
## Looks at a body from above the worker ring and never at empty space: the camera is locked on
## the focused body (the server when none is followed), drifts slowly around it, a drag orbits it
## and the wheel zooms along the line of sight to it. Nothing translates the camera off a body.
## The resting framing (the start, and home()) looks at the system from the front, PITCH above
## its plane: a gentle tilt that shows the rings as rings, the gates face-on and the links level,
## never edge-on; a drag leaves it and home() eases back to it.
## The look point is the exact middle of the window, always: nothing slides the view off it, so
## the sun rests in the centre of the frame, a zoom closes in on it and a fit makes the same room
## on both sides of it (the larger of what the system needs above and below, left and right).

const DISTANCE := 82.0
## The resting pitch (radians above the system's plane) and the seconds home() takes to ease the
## yaw and the pitch most of the way back.
const PITCH := 0.62
const HOME_SETTLE := 0.5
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
## The most of the window's height a band at the bottom counts for in a fit: under a taller one
## the system keeps the size this much leaves it, its near edge behind the band.
const CUT_MOST := 0.3
const FIT_THICKNESS := 0.12

## Whether a drag is ignored: the tree view is a flat list and has nothing to orbit.
var fixed := false
var yaw := 0.0
var pitch := PITCH
## Where the yaw and the pitch ease to (a drag moves them with the camera; home() sets them back).
var goal_yaw := 0.0
var goal_pitch := PITCH
var distance := DISTANCE
var goal_distance := DISTANCE
## What the camera looks at: the focus's centre, eased by the focus toward the locked body.
var anchor := Vector3.ZERO
## The share of the window's height a band covers at the bottom (0 to CUT_MOST): the look point
## stays in the middle of the window and a fit keeps the system above the band (fit_distance).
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


## The share of the window's half height the system has below the look point when a band covers
## the bottom `bottom_cut_` of the window: the look point is the window's middle, so the band
## takes its height out of the lower half (0.5 - cut of 0.5).
static func room_below(bottom_cut_: float) -> float:
	return 1.0 - 2.0 * clampf(bottom_cut_, 0.0, CUT_MOST)


## The distance at which the system's disc of `radius` around the look point fits a view of
## `fov_deg` (vertical) and `aspect` seen from `pitch_` (radians above the disc; the disc is
## foreshortened to its sine, plus FIT_THICKNESS), with FIT_MARGIN of room, when the bottom
## `bottom_cut_` of the window is covered by a band (room_below: the disc is centred on the
## window's middle, so its near edge is what the band crowds): the tighter of the height and the
## width, inside DISTANCE_RANGE.
static func fit_distance(radius: float, fov_deg: float, aspect: float, bottom_cut_: float = 0.0, pitch_: float = PITCH) -> float:
	var half := tan(deg_to_rad(fov_deg) / 2.0)
	var by_height := radius * (sin(absf(pitch_)) + FIT_THICKNESS) * FIT_MARGIN / (half * room_below(bottom_cut_))
	var by_width := radius * FIT_MARGIN / (half * maxf(aspect, 0.1))
	return clampf(maxf(by_height, by_width), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## Slides the camera out (eased, by follow) until the system's disc of `radius` around the look
## point fits the view, never closer than DISTANCE (the resting framing); `bottom_cut` as for
## fit_distance. A later wheel or pinch moves the goal as ever. The distance set, for a test or
## a log.
## A `crown` is how far above the look point, along the camera's up, the system's highest part
## reaches (a band of caches over it, its name above that), a `floor` how far under it the lowest
## (a wormhole beneath it): the frame holds both with the look point in its middle (framed).
func fit_to(radius: float, bottom_cut_: float = 0.0, crown: float = 0.0, floor_: float = 0.0) -> float:
	var aspect := get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0
	var goal := maxf(DISTANCE, framed(radius, crown, fov, aspect, bottom_cut_, goal_pitch, floor_) / fit())
	zoom_to(goal)
	return goal


## The distance that holds a disc of `radius` with a `crown` above the look point and a `floor`
## under it, the look point in the middle of the window: the farthest of what the disc, the
## crown (against the upper half of the window) and the floor (against the lower half, less a
## band at the bottom) need. The frame is never slid toward the taller side: what reaches
## farther from the look point sets the room on both sides of it.
static func framed(radius: float, crown: float, fov_deg: float, aspect: float, bottom_cut_: float = 0.0, pitch_: float = PITCH, floor_: float = 0.0) -> float:
	var half := tan(deg_to_rad(fov_deg) / 2.0)
	var above := maxf(crown, 0.0) * FIT_MARGIN / half
	var below := maxf(floor_, 0.0) * FIT_MARGIN / (half * room_below(bottom_cut_))
	return clampf(maxf(fit_distance(radius, fov_deg, aspect, bottom_cut_, pitch_), maxf(above, below)), DISTANCE_RANGE.x, DISTANCE_RANGE.y)


## The resting framing again: the yaw back to the front, the pitch back to PITCH (eased by
## follow); the distance is the caller's (fit_to with the system's reach).
func home() -> void:
	goal_yaw = 0.0
	goal_pitch = PITCH


## Whether the camera rests at (or eases to) the resting framing.
func at_home() -> bool:
	return goal_yaw == 0.0 and goal_pitch == PITCH


## While true the slow sway stands (a paused console): the camera moves only as it is told to.
var still := false


func follow(shake: float, delta: float) -> void:
	if not still and not Calm.on:
		_time += delta
	distance = lerpf(distance, goal_distance, 1.0 - exp(-Calm.jump(delta) / ZOOM_SETTLE))  # a still screen: a fit or a zoom is there at once
	var ease := 1.0 - exp(-Calm.jump(delta) / HOME_SETTLE)
	yaw = lerp_angle(yaw, goal_yaw, ease)
	pitch = lerpf(pitch, goal_pitch, ease)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * SHAKE
	var look := look_point()
	position = look + offset(_time) * (distance + lift) * fit() + jitter
	look_at(look + jitter, Vector3.UP)


## Unit direction from the look point to the camera at time `at`: the yaw (plus the slow sway) and
## the pitch; the camera sits on this line, so a zoom only slides it along the line.
func offset(at: float) -> Vector3:
	var heading := yaw + sin(at * TAU / SWAY_PERIOD) * SWAY
	return Vector3(sin(heading) * cos(pitch), sin(pitch), cos(heading) * cos(pitch))


## The heading the scene is seen from now: the yaw with the slow sway.
func heading() -> float:
	return yaw + sin(_time * TAU / SWAY_PERIOD) * SWAY


## A drag of `relative` pixels orbits the camera: the yaw with the pointer's x, the pitch with
## its y (inside PITCH_RANGE); the goals follow, so the drag holds and nothing eases it back.
func drag(relative: Vector2) -> void:
	if fixed:
		return
	yaw = wrapf(yaw - relative.x * DRAG, -PI, PI)
	pitch = clampf(pitch + relative.y * DRAG, PITCH_RANGE.x, PITCH_RANGE.y)
	goal_yaw = yaw
	goal_pitch = pitch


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
		drag(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_to(notch(goal_distance, true, maxf(event.factor, 0.05)))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_to(notch(goal_distance, false, maxf(event.factor, 0.05)))
	elif event is InputEventPanGesture:
		zoom_to(pan_zoom(goal_distance, event.delta))
	elif event is InputEventMagnifyGesture:
		zoom_to(magnify_zoom(goal_distance, event.factor))

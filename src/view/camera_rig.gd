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
const FIT_THICKNESS := 0.12
## How much larger the disc's near half is on screen than its far half (it is closer to the eye):
## the room a frame slid up for a crown keeps below the look point, as a share of the disc's edge.
const NEAR_SWELL := 1.3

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
## The share of the window's height a band covers at the bottom (0 to 0.9): the view's centre is
## lifted by half of it (follow), so the look point sits in the middle of what is left.
var bottom_cut := 0.0
## How far the view is slid up (world units along the camera's up) so a system with a crown sits
## lower in the frame, and where that eases to (fit_to sets it).
var rise := 0.0
var rise_goal := 0.0
## The distance the rise was made for (fit_to's): nearer or farther than that the slide is as
## much less or more, so the look point keeps its place on the screen through a zoom (slide()).
var rise_at := 0.0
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
## With a `crown` (how far above the look point, along the camera's up, the system's highest
## part reaches: a band of caches over it, its name above that), the frame is not widened round
## the centre for it: the view slides up by `rise` so the disc sits lower and the crown near the
## top edge, and the camera only backs off as far as that taller frame needs.
## A `floor` is the same below: how far under the look point the system's lowest part reaches (a
## wormhole beneath it); the frame makes room for it on that side.
func fit_to(radius: float, bottom_cut_: float = 0.0, crown: float = 0.0, floor_: float = 0.0) -> float:
	var aspect := get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0
	var frame := crowned(radius, crown, fov, aspect, bottom_cut_, goal_pitch, floor_)
	rise_goal = frame.y
	var goal := maxf(DISTANCE, frame.x / fit())
	rise_at = goal
	zoom_to(goal)
	return goal


## The frame for a disc of `radius` with a `crown`: Vector2(the distance that fits it, how far the
## view slides up). The disc's own top and bottom are `radius * (sin(pitch) + FIT_THICKNESS)` from
## the look point; a crown above that top makes the frame taller on that side only.
static func crowned(radius: float, crown: float, fov_deg: float, aspect: float, bottom_cut_: float = 0.0, pitch_: float = PITCH, floor_: float = 0.0) -> Vector2:
	var plain := fit_distance(radius, fov_deg, aspect, bottom_cut_, pitch_)
	var edge := radius * (sin(absf(pitch_)) + FIT_THICKNESS)
	if crown <= edge and floor_ <= edge:
		return Vector2(plain, 0.0)
	crown = maxf(crown, edge)
	var half := tan(deg_to_rad(fov_deg) / 2.0)
	var usable := 1.0 - clampf(bottom_cut_, 0.0, 0.9)
	var near := maxf(edge * NEAR_SWELL, floor_)
	var by_height := (near + crown) / 2.0 * FIT_MARGIN / (half * usable)
	return Vector2(clampf(maxf(plain, by_height), DISTANCE_RANGE.x, DISTANCE_RANGE.y), (crown - near) / 2.0)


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
	if not still:
		_time += delta
	distance = lerpf(distance, goal_distance, 1.0 - exp(-delta / ZOOM_SETTLE))
	var ease := 1.0 - exp(-delta / HOME_SETTLE)
	yaw = lerp_angle(yaw, goal_yaw, ease)
	pitch = lerpf(pitch, goal_pitch, ease)
	var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * SHAKE
	var look := look_point()
	position = look + offset(_time) * (distance + lift) * fit() + jitter
	look_at(look + jitter, Vector3.UP)
	rise = lerpf(rise, rise_goal, 1.0 - exp(-delta / ZOOM_SETTLE))
	v_offset = -bottom_cut * tan(deg_to_rad(fov) / 2.0) * (distance + lift) * fit() + slide(rise, distance + lift, rise_at)


## How far the view is slid up at `distance` for a rise made for the distance `fitted`: in
## proportion, so the look point stands at the same height on the screen at every zoom. (A rise
## kept as it was while the camera came closer pushed the look point down the screen, off its
## bottom edge from close; none without a fitted distance.)
static func slide(rise_: float, distance_: float, fitted: float) -> float:
	return rise_ * distance_ / fitted if fitted > 0.0 else rise_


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

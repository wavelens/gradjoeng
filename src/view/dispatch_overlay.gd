# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DispatchOverlay
extends Control
## The plate under the server: the machine the Gradient server runs on, drawn (with a fleet feed
## that carries `dispatch`). At rest it is small: a chip glyph and the instance type, and under
## them a pip per vcpu and the memory as a bar against the largest type it could run on (by the
## root, so a small type still shows). With the camera near the server or the pointer on the plate
## it opens up: the price per hour and the numbers beside the
## pips and the bar. A request for another type shows as pending on both: an arrow to the type
## asked for in amber, the pips and the bar it would add (or give up) as outlines, a turning arc,
## and the plate's edge pulsing; it goes when the request is cancelled or the server runs on
## that type. The drawing is TypePlate's, the one every body's plate is drawn with (the chip in
## the type family's tone and the size class's shape). A click on the plate shows the types it could run on in the list (`t`). The owner hands the
## plate's numbers when the feed answers (`show_plate`) and the server's place every frame
## (`track`). Pure layout: rect_of().

const PENDING := TypePlate.PENDING
const GAP := 7.0
## The server's radius on screen (pixels) from which the plate opens up by itself.
const OPEN_REACH := 64.0
## The lowest the plate stands, as a share of the window's height: a server that fills the
## window keeps its plate in sight, over its own disc.
const LOWEST := 0.8
## Beside the server the plate clears this much of the server's radius (the cost view's ring).
const BESIDE_REACH := 1.45
## Seconds the pointer rests on the plate before its lines show.
const DWELL := 0.3

## The plate's numbers (Dispatch.plate); {} shows nothing.
var plate := {}
## Controls whose rectangle shields the view: no plate under them, no click through them.
var shields: Array[Control] = []
## Whether the plate stands beside the server, right of it, instead of under it: the cost view
## (`$`) puts the server's burn under it and a ring round it.
var beside := false
## How much of the plate's own motion shows (0..1, the console's --screen-fx; 0 with --calm).
var fx := 1.0
var _centre := Vector2.ZERO
var _reach := 0.0
var _alpha := 0.0
var _rect := Rect2()
var _open := false
var _pointer := Vector2(-1.0e6, -1.0e6)
var _hover_since := -1.0
var _clock := 0.0
var _pill := StyleBoxFlat.new()
var _tip := StyleBoxFlat.new()
## Seconds between two drawings of a plate that stands as it was drawn (Refresh): it is drawn at
## once when its place (to half a pixel), its body or what it says changes.
const REDRAW := 0.25
var _refresh := Refresh.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boxes := TypePlate.boxes()
	_pill = boxes[0]
	_tip = boxes[1]


func show_plate(p_plate: Dictionary) -> void:
	plate = p_plate
	queue_redraw()


## The server's place this frame: its centre and radius on screen and how visible it is (0 hides
## the plate: behind the camera, in the tree's rows, another system in flight), the pointer, and
## the frame's seconds.
func track(centre: Vector2, reach: float, alpha: float, pointer: Vector2, delta: float) -> void:
	_clock += delta
	_centre = centre
	_reach = reach
	_alpha = alpha if not plate.is_empty() else 0.0
	_pointer = pointer
	var was := _rect
	_open = _alpha > 0.0 and (reach >= OPEN_REACH or (was.has_point(pointer) and not _covered(pointer)))
	_rect = rect_of(plate, centre, reach, _open, get_viewport_rect().size if is_inside_tree() else Vector2(1152, 720), beside) if _alpha > 0.0 else Rect2()
	if _rect.has_point(pointer) and not _covered(pointer):
		_hover_since = _clock if _hover_since < 0.0 else _hover_since
	else:
		_hover_since = -1.0
	var moving := _alpha > 0.0 and fx > 0.0 and TypePlate.pending(plate)  # a pending plate pulses and turns
	var key := [(_rect.position * 2.0).round(), (_rect.size * 2.0).round(), _open, beside, roundf(_alpha * 255.0), (_centre * 2.0).round(), roundf(_reach * 2.0), plate.hash(),
		_hover_since >= 0.0 and _clock - _hover_since >= DWELL, _covered(_rect.get_center()) if _alpha > 0.0 else false]
	if _refresh.due(key, Time.get_ticks_msec() / 1000.0, REDRAW, moving):
		queue_redraw()


func _covered(point: Vector2) -> bool:
	for shield in shields:
		if shield and shield.visible and shield.get_global_rect().has_point(point):
			return true
	return false


## Whether a click at `point` lands on the plate.
func hit(point: Vector2) -> bool:
	return _alpha > 0.05 and _rect.has_point(point) and not _covered(point)


## Where the plate stands now (no size while it is hidden).
func rect() -> Rect2:
	return _rect


func is_open() -> bool:
	return _open


## The plate's size: two lines at rest (the glyph, the type and the type asked for; the pips and
## the bar), three open (the price, the pips and the bar with their numbers), four open with a
## request.
static func size_of(p_plate: Dictionary, open: bool) -> Vector2:
	return TypePlate.size_of(p_plate, TypePlate.OPEN if open else TypePlate.REST)


## Where the plate stands: under the server, centred on it, GAP below its disc, inside `bounds`
## and never lower than LOWEST of its height (a server too large for that wears it on its disc);
## `p_beside` stands it right of the server instead, level with its centre, clear of a ring
## BESIDE_REACH of its radius wide.
static func rect_of(p_plate: Dictionary, centre: Vector2, reach: float, open: bool, bounds: Vector2, p_beside: bool = false) -> Rect2:
	var box := size_of(p_plate, open)
	if box == Vector2.ZERO:
		return Rect2()
	var at := Vector2(centre.x - box.x / 2.0, minf(centre.y + reach + GAP, bounds.y * LOWEST - box.y))
	if p_beside:
		at = Vector2(centre.x + reach * BESIDE_REACH + GAP, centre.y - box.y / 2.0)
	at.x = clampf(at.x, 2.0, maxf(bounds.x - box.x - 2.0, 2.0))
	at.y = clampf(at.y, 2.0, maxf(bounds.y - box.y - 2.0, 2.0))
	return Rect2(at.round(), box)


static func pips_shown(p_plate: Dictionary) -> int:
	return TypePlate.pips_shown(p_plate)


static func pips_text(p_plate: Dictionary) -> String:
	return TypePlate.pips_text(p_plate)


static func memory_text(p_plate: Dictionary) -> String:
	return TypePlate.memory_text(p_plate)


func _draw() -> void:
	if _alpha <= 0.0 or plate.is_empty() or _rect.size == Vector2.ZERO or _covered(_rect.get_center()):
		return
	var sun := Palette.kind("sun")
	if _reach > 0.0 and not beside and _rect.position.y > _centre.y + _reach + 1.0:
		draw_line(Vector2(_centre.x, _centre.y + _reach + 1.0), Vector2(_centre.x, _rect.position.y), Color(sun, 0.35 * _alpha), 1.0)
	TypePlate.draw(self, _pill, _rect, plate, TypePlate.OPEN if _open else TypePlate.REST, _alpha, _clock, sun, fx)
	if _hover_since >= 0.0 and _clock - _hover_since >= DWELL:
		TypePlate.draw_tip(self, _tip, _rect, plate.get("tip", PackedStringArray()), get_viewport_rect().size)

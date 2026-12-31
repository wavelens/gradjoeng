# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DispatchOverlay
extends Control
## The plate under the server: the machine the Gradient server runs on, drawn (with a fleet feed
## that carries `dispatch`). At rest it is small: a chip glyph and the instance type, and under
## them a pip per vcpu and the memory as a bar against the largest type it could run on (by the
## root, so a small type still shows). With the camera near the server, the pointer on the plate
## or the instance-type panel open it opens up: the price per hour and the numbers beside the
## pips and the bar. A request for another type shows as pending on both: an arrow to the type
## asked for in amber, the pips and the bar it would add (or give up) as outlines, a turning arc,
## and the plate's edge pulsing; it goes when the request is cancelled or the server runs on
## that type. A click on the plate opens the instance-type panel (`t`). The owner hands the
## plate's numbers when the feed answers (`show_plate`) and the server's place every frame
## (`track`). Pure layout: rect_of().

const PANEL := Color(0.03, 0.05, 0.08, 0.8)
const INK := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.5)
const VCPU := Color("7fe7ff")
const MEMORY := Color("c8a2ff")
const PRICE := Color("ffd27f")
const PENDING := Color("ffb347")
const PAD := Vector2(6.0, 4.0)
const ROW := 12.0
const GAP := 7.0
const NAME_SIZE := 9
const SMALL := 8
const CHIP := 8.0
const PIP := Vector2(3.0, 6.0)
const PIP_GAP := 1.5
const BAR := Vector2(34.0, 5.0)
## At rest: the second line's height and the memory bar's width.
const REST_ROW := 8.0
const REST_BAR := 22.0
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
## Whether the instance-type panel shows (the plate stays open beside it).
var panel_open := false
## Whether the plate stands beside the server, right of it, instead of under it: the cost view
## (`$`) puts the server's burn under it and a ring round it.
var beside := false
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


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.bg_color = PANEL
	_pill.set_border_width_all(1)
	_pill.set_corner_radius_all(4)
	_tip.bg_color = HoverBox.FILL
	_tip.border_color = HoverBox.EDGE
	_tip.set_border_width_all(1)
	_tip.set_corner_radius_all(3)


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
	_open = _alpha > 0.0 and (panel_open or reach >= OPEN_REACH or (was.has_point(pointer) and not _covered(pointer)))
	_rect = rect_of(plate, centre, reach, _open, get_viewport_rect().size if is_inside_tree() else Vector2(1152, 720), beside) if _alpha > 0.0 else Rect2()
	if _rect.has_point(pointer) and not _covered(pointer):
		_hover_since = _clock if _hover_since < 0.0 else _hover_since
	else:
		_hover_since = -1.0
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
	if p_plate.is_empty():
		return Vector2.ZERO
	var bold := Hud.monospace(true)
	var font := Hud.monospace()
	var pending := str(p_plate.get("requested", "")) != ""
	var name_width := bold.get_string_size(str(p_plate["short"]), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var asked_width := bold.get_string_size("→ " + str(p_plate.get("requested", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x if pending else 0.0
	var pips := pips_shown(p_plate)
	if not open:
		return Vector2(PAD.x * 2.0 + maxf(CHIP + 5.0 + name_width + (6.0 + asked_width if pending else 0.0), pips * (PIP.x + PIP_GAP) + 4.0 + REST_BAR), PAD.y * 2.0 + ROW + REST_ROW)
	var price_width := font.get_string_size(str(p_plate["price"]), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	var first := CHIP + 5.0 + name_width + 10.0 + price_width
	var second := pips * (PIP.x + PIP_GAP) + 4.0 + font.get_string_size(pips_text(p_plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	var third := BAR.x + 4.0 + font.get_string_size(memory_text(p_plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
	var fourth := asked_width + 8.0 + font.get_string_size(str(p_plate.get("delta", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 14.0 if pending else 0.0
	return Vector2(PAD.x * 2.0 + maxf(maxf(first, second), maxf(third, fourth)), PAD.y * 2.0 + ROW * (4.0 if pending else 3.0))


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


## How many pips the vcpu row draws: the current type's and, with a request, the asked-for
## type's when that is more (the extra ones are outlines).
static func pips_shown(p_plate: Dictionary) -> int:
	var share := maxi(int(p_plate.get("pip_share", 1)), 1)
	return maxi(int(p_plate.get("pips", 0)), ceili(float(p_plate.get("requested_vcpu", 0)) / share))


static func pips_text(p_plate: Dictionary) -> String:
	var asked := int(p_plate.get("requested_vcpu", 0))
	var text := str(int(p_plate.get("vcpu", 0))) if asked <= 0 else "%d→%d" % [int(p_plate.get("vcpu", 0)), asked]
	return text + (" ×%d" % int(p_plate["pip_share"]) if int(p_plate.get("pip_share", 1)) > 1 else "")


static func memory_text(p_plate: Dictionary) -> String:
	var asked := float(p_plate.get("requested_mem_gb", 0.0))
	return Dispatch.memory_text(float(p_plate.get("mem_gb", 0.0))) + ("→" + Dispatch.memory_text(asked) if asked > 0.0 else "")


func _draw() -> void:
	if _alpha <= 0.0 or plate.is_empty() or _rect.size == Vector2.ZERO or _covered(_rect.get_center()):
		return
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	var pending := str(plate.get("requested", "")) != ""
	var sun := Palette.kind("sun")
	var pulse := 0.5 + 0.5 * sin(_clock * 3.2)
	_pill.border_color = Color(PENDING, (0.45 + 0.5 * pulse) * _alpha) if pending else Color(sun, 0.4 * _alpha)
	_pill.bg_color = Color(PANEL, PANEL.a * _alpha)
	draw_style_box(_pill, _rect)
	if _reach > 0.0 and not beside and _rect.position.y > _centre.y + _reach + 1.0:
		draw_line(Vector2(_centre.x, _centre.y + _reach + 1.0), Vector2(_centre.x, _rect.position.y), Color(sun, 0.35 * _alpha), 1.0)
	var at := _rect.position + PAD
	_chip(at + Vector2(0.0, (ROW - CHIP) / 2.0), Color(sun, _alpha))
	var x := at.x + CHIP + 5.0
	var short := str(plate["short"])
	draw_string(bold, Vector2(x, at.y + 9.5), short, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(INK, _alpha))
	x += bold.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	if not _open:
		if pending:
			draw_string(bold, Vector2(x + 6.0, at.y + 9.5), "→ " + str(plate["requested"]), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(PENDING, (0.6 + 0.4 * pulse) * _alpha))
		var rest_end := _draw_pips(Vector2(at.x, at.y + ROW + (REST_ROW - PIP.y) / 2.0 + 1.0), pending, pulse)
		_draw_memory(Rect2(rest_end + 4.0, at.y + ROW + (REST_ROW - 4.0) / 2.0 + 1.0, REST_BAR, 4.0), pending, pulse)
		_draw_tip()
		return
	var price := str(plate["price"])
	draw_string(font, Vector2(_rect.end.x - PAD.x - font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x, at.y + 9.5), price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(PRICE, 0.95 * _alpha))
	var row := at.y + ROW
	var pips_end := _draw_pips(Vector2(at.x, row + (ROW - PIP.y) / 2.0), pending, pulse)
	draw_string(font, Vector2(pips_end + 4.0, row + 9.0), pips_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(VCPU, 0.9 * _alpha))
	row += ROW
	var bar := Rect2(at.x, row + (ROW - BAR.y) / 2.0, BAR.x, BAR.y)
	_draw_memory(bar, pending, pulse)
	draw_string(font, Vector2(bar.end.x + 4.0, row + 9.0), memory_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(MEMORY, 0.9 * _alpha))
	if pending:
		row += ROW
		var asked := "→ " + str(plate["requested"])
		draw_string(bold, Vector2(at.x, row + 9.5), asked, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(PENDING, _alpha))
		var after := at.x + bold.get_string_size(asked, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x + 8.0
		var delta := str(plate.get("delta", ""))
		if delta:
			draw_string(font, Vector2(after, row + 9.5), delta, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(Header.TONES["good"] if plate.get("cheaper", false) else PRICE, 0.9 * _alpha))
		# the request waits: an arc that turns
		var hub := Vector2(_rect.end.x - PAD.x - 4.5, row + ROW / 2.0)
		draw_arc(hub, 3.5, 0.0, TAU, 16, Color(PENDING, 0.25 * _alpha), 1.0, true)
		draw_arc(hub, 3.5, _clock * 2.4, _clock * 2.4 + PI * 0.7, 8, Color(PENDING, _alpha), 1.5, true)
	_draw_tip()


## The vcpu pips from `at` (their top left): one filled per pip the server has and keeps, one in
## amber per pip a request gives up, an outline per pip it adds. Returns where the row ends.
func _draw_pips(at: Vector2, pending: bool, pulse: float) -> float:
	var have := int(plate.get("pips", 0))
	var share := maxi(int(plate.get("pip_share", 1)), 1)
	var want := ceili(float(plate.get("requested_vcpu", 0)) / share) if pending else have
	var shown := pips_shown(plate)
	for index in shown:
		var box := Rect2(at.x + index * (PIP.x + PIP_GAP), at.y, PIP.x, PIP.y)
		if index < have and index < want:
			draw_rect(box, Color(VCPU, 0.9 * _alpha))
		elif index < have:
			draw_rect(box, Color(PENDING, 0.35 * _alpha))
			draw_rect(box.grow(-0.5), Color(PENDING, 0.9 * _alpha), false, 1.0)
		else:
			draw_rect(box.grow(-0.5), Color(PENDING, (0.5 + 0.5 * pulse) * _alpha), false, 1.0)
	return at.x + shown * (PIP.x + PIP_GAP) - PIP_GAP


## The memory bar in `bar`: the server's share filled, and with a request the asked-for type's
## share as an outline.
func _draw_memory(bar: Rect2, pending: bool, pulse: float) -> void:
	draw_rect(bar, Color(1, 1, 1, 0.12 * _alpha))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(plate.get("mem_share", 0.0)), bar.size.y)), Color(MEMORY, 0.9 * _alpha))
	if pending:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(plate.get("requested_mem_share", 0.0)), bar.size.y)).grow(0.5), Color(PENDING, (0.5 + 0.5 * pulse) * _alpha), false, 1.0)


## The chip glyph: a square with a core and two pins a side.
func _chip(at: Vector2, color: Color) -> void:
	var body := Rect2(at + Vector2(1.5, 1.5), Vector2(CHIP - 3.0, CHIP - 3.0))
	draw_rect(body, Color(color, color.a * 0.25))
	draw_rect(body, color, false, 1.0)
	draw_rect(Rect2(at + Vector2(3.5, 3.5), Vector2(CHIP - 7.0, CHIP - 7.0)).grow(0.5), color)
	for pin in [2.5, CHIP - 2.5]:
		draw_line(at + Vector2(pin, 0.0), at + Vector2(pin, 1.5), color, 1.0)
		draw_line(at + Vector2(pin, CHIP - 1.5), at + Vector2(pin, CHIP), color, 1.0)
		draw_line(at + Vector2(0.0, pin), at + Vector2(1.5, pin), color, 1.0)
		draw_line(at + Vector2(CHIP - 1.5, pin), at + Vector2(CHIP, pin), color, 1.0)


## The plate's lines under it once the pointer has rested on it.
func _draw_tip() -> void:
	if _hover_since < 0.0 or _clock - _hover_since < DWELL:
		return
	var lines: PackedStringArray = plate.get("tip", PackedStringArray())
	if lines.is_empty():
		return
	var font := Hud.monospace()
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HoverBox.FONT_SIZE).x)
	var box := Vector2(width + HoverBox.PAD * 2.0, lines.size() * HoverBox.LINE + HoverBox.PAD * 2.0 - 2.0)
	var bounds := get_viewport_rect().size
	var at := Vector2(clampf(_rect.position.x, 2.0, maxf(bounds.x - box.x - 2.0, 2.0)), _rect.end.y + 4.0)
	if at.y + box.y > bounds.y - 2.0:
		at.y = _rect.position.y - 4.0 - box.y
	draw_style_box(_tip, Rect2(at, box))
	for index in lines.size():
		draw_string(font, at + Vector2(HoverBox.PAD, HoverBox.PAD + 8.0 + index * HoverBox.LINE), lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, HoverBox.FONT_SIZE, INK if index == 0 else Color(INK, 0.8))

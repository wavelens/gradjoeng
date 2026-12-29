# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HoverBox
extends Control
## A hover box: a few short lines drawn in a small panel beside the glyph under the pointer (or
## the job tile under the keyboard cursor) on the controls panel, after a short dwell. It sits
## outside the panel, to its left, level with the glyph, inside the window, so it never covers
## the controls; once shown it stays put, and it stays reachable: while the pointer is on the box,
## while the pointer crosses the corridor between the glyph and the box heading for the box, and
## for GRACE seconds after it leaves the glyph, the box or the corridor (see keeps). A click on
## the box copies its lines (a clipboard glyph in its corner says so).

const DWELL := 0.3
## Seconds the box stays after the pointer leaves it, its glyph or the corridor between them.
const GRACE := 0.5
## Pixels around the box that count as on it.
const REACH := 4.0
const FONT_SIZE := 9
const LINE := 12.0
const PAD := 6.0
const GAP := 6.0
const MAX_LINES := 8
const MAX_CHARS := 48
const FILL := Color(0.02, 0.02, 0.06, 0.94)
const EDGE := Color(0.78, 0.74, 1.0, 0.5)

var lines := PackedStringArray()
var clipboard := Callable(DisplayServer, "clipboard_set")
var copied_at := -1.0e9
## The glyph the box was shown for (its global rectangle), when the pointer was last on the box
## or heading for it, and how far the pointer was from the box at the last look.
var anchor := Rect2()
var _kept_at := -1.0e9
var _last_gap := INF


func _init() -> void:
	name = "HoverBox"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	visible = false


## Shows `p_lines` beside `p_anchor` (the glyph's global rectangle), left of `avoid` (the panel's)
## when there is room, inside `bounds` (the window); `now` starts the box's grace.
func show_lines(p_lines: PackedStringArray, p_anchor: Rect2, avoid: Rect2, bounds: Rect2, now: float = CopyButton.now_()) -> void:
	lines = clip(p_lines)
	if lines.is_empty():
		hide_box()
		return
	var box := size_of(lines)
	size = box
	global_position = position_of(box, p_anchor, avoid, bounds)
	anchor = p_anchor
	_kept_at = now
	_last_gap = INF
	visible = true
	queue_redraw()


func hide_box() -> void:
	visible = false
	lines = PackedStringArray()
	anchor = Rect2()
	_kept_at = -1.0e9
	_last_gap = INF


## Whether the shown box stays for the pointer at `pointer` (global) at `now`: it does while the
## pointer is on the box (REACH around it), while the pointer is in the corridor between the glyph
## and the box and getting nearer the box than at the last look (crossing over to it, not resting
## on something else in between), and for GRACE seconds after the last of those or the showing
## (the pointer leaving the glyph for the box). Call it once a frame: it remembers the last look.
func keeps(pointer: Vector2, now: float) -> bool:
	if not visible:
		return false
	var box := get_global_rect().grow(REACH)
	var gap := gap_to(box, pointer)
	var heading := corridor().has_point(pointer) and gap < _last_gap - 0.01
	_last_gap = gap
	if box.has_point(pointer) or heading:
		_kept_at = now
		return true
	return now - _kept_at < GRACE


## The corridor between the glyph and the box: the rectangle spanning both.
func corridor() -> Rect2:
	return get_global_rect().grow(REACH).merge(anchor)


## How far a point is from a rectangle (0 inside).
static func gap_to(rect: Rect2, point: Vector2) -> float:
	return point.distance_to(point.clamp(rect.position, rect.end))


## The box's text, one line each.
func text() -> String:
	return "\n".join(lines)


## Puts the lines on the clipboard; false when the box is empty.
func copy() -> bool:
	if lines.is_empty():
		return false
	clipboard.call(text())
	copied_at = CopyButton.now_()
	queue_redraw()
	return true


func flashing(now: float = CopyButton.now_()) -> bool:
	return now - copied_at < CopyButton.FLASH


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		copy()
		if is_inside_tree():
			accept_event()


## At most MAX_LINES lines of at most MAX_CHARS characters, the empty ones dropped.
static func clip(p_lines: PackedStringArray) -> PackedStringArray:
	var kept := PackedStringArray()
	for line in p_lines:
		var text := str(line).strip_edges()
		if text == "":
			continue
		if text.length() > MAX_CHARS:
			text = text.left(MAX_CHARS - 1) + "…"
		kept.append(text)
		if kept.size() == MAX_LINES:
			break
	return kept


static func size_of(p_lines: PackedStringArray) -> Vector2:
	var width := 0.0
	for index in p_lines.size():
		width = maxf(width, Hud.monospace(index == 0).get_string_size(p_lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	return Vector2(width + 2.0 * PAD + CopyButton.SIZE + 2.0, p_lines.size() * LINE + 2.0 * PAD - 2.0)


## Left of `avoid` when the box fits there, else right of it; level with the anchor's middle; kept
## inside `bounds`.
static func position_of(box: Vector2, anchor: Rect2, avoid: Rect2, bounds: Rect2) -> Vector2:
	var x := avoid.position.x - GAP - box.x
	if x < bounds.position.x:
		x = avoid.end.x + GAP
	x = clampf(x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - box.x))
	var y := anchor.get_center().y - box.y / 2.0
	y = clampf(y, bounds.position.y + 2.0, maxf(bounds.position.y + 2.0, bounds.end.y - box.y - 2.0))
	return Vector2(x, y)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FILL)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	var done := flashing()
	CopyButton.draw_glyph(self, Vector2(size.x - CopyButton.SIZE - 1.0, 1.0), CopyButton.DONE if done else CopyButton.DIM, done)
	var y := PAD + 9.0
	for index in lines.size():
		draw_string(Hud.monospace(index == 0), Vector2(PAD, y), lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, CopyButton.DONE if done and index == 0 else (ControlsPanel.TEXT if index == 0 else ControlsPanel.DIM))
		y += LINE

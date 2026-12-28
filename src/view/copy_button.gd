# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CopyButton
extends Control
## A small drawn clipboard glyph: a click puts a text on the clipboard and the glyph flashes
## green with a check mark for a moment. `text_of` gives the text at the click (so it is always
## the current one), `what` names it for the hover box. The clipboard call is swappable for the
## tests.

signal copied(text: String)

const SIZE := 14.0
const FLASH := 1.2
const DIM := Color(1, 1, 1, 0.45)
const LIT := Color("e6e6f5")
const DONE := Color("3cf082")
const SHEET := Color(0.02, 0.02, 0.06, 0.95)

var what := ""
var text_of := Callable()
var clipboard := Callable(DisplayServer, "clipboard_set")
var hover := false
var down := false
var copied_at := -1.0e9


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: hover = true; queue_redraw())
	mouse_exited.connect(func() -> void: hover = false; down = false; queue_redraw())
	set_process(false)


static func now_() -> float:
	return Time.get_ticks_msec() / 1000.0


## The text now ("" when there is none to copy).
func text() -> String:
	return str(text_of.call()) if text_of.is_valid() else ""


## Puts the text on the clipboard and starts the flash; false when there is none.
func copy() -> bool:
	var value := text()
	if value.is_empty():
		return false
	clipboard.call(value)
	copied_at = now_()
	copied.emit(value)
	set_process(true)
	queue_redraw()
	return true


func flashing(now: float = now_()) -> bool:
	return now - copied_at < FLASH


## The hover box's lines: what a click copies, the text's first line, "copied" while flashing.
func tip() -> PackedStringArray:
	var lines := PackedStringArray(["copy %s" % what if what else "copy"])
	var value := text()
	if value:
		lines.append(value.get_slice("\n", 0))
	if flashing():
		lines.append("copied")
	return lines


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			down = true
		elif down:
			down = false
			copy()
		if is_inside_tree():
			accept_event()
		queue_redraw()


func _process(_delta: float) -> void:
	queue_redraw()
	if not flashing():
		set_process(false)


func _draw() -> void:
	var done := flashing()
	draw_glyph(self, Vector2.ZERO, DONE if done else (LIT if hover or down else DIM), done)


## The clipboard glyph at `at`: two overlapping sheets, a check mark on the front one once copied.
static func draw_glyph(canvas: CanvasItem, at: Vector2, color: Color, done: bool) -> void:
	var back := Rect2(at + Vector2(5.0, 1.0), Vector2(7.0, 9.0))
	var front := Rect2(at + Vector2(2.0, 4.0), Vector2(7.0, 9.0))
	canvas.draw_rect(back, color, false, 1.0)
	canvas.draw_rect(front, SHEET)
	canvas.draw_rect(front, color, false, 1.0)
	if done:
		canvas.draw_polyline(PackedVector2Array([at + Vector2(3.5, 8.5), at + Vector2(5.0, 10.5), at + Vector2(8.0, 6.0)]), color, 1.2)

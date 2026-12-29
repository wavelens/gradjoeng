# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FollowButton
extends Control
## A small drawn follow toggle for a scrolled log: an arrow onto a bar (the view pinned to the
## newest line). Lit in the accent while the log follows its end, dim while the view is held; a
## click flips it (`toggled`). The owner sets `on` as the scrolling changes it.

signal toggled(on: bool)

const SIZE := 14.0
const DIM := Color(1, 1, 1, 0.4)
const LIT := DetectionOverlay.ACCENT
const HOVER := Color("e6e6f5")

var on := true
var hover := false
var down := false


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: hover = true; queue_redraw())
	mouse_exited.connect(func() -> void: hover = false; down = false; queue_redraw())


## Sets the toggle without a click (the owner's scrolling); redraws when it changes.
func set_on(value: bool) -> void:
	if on == value:
		return
	on = value
	queue_redraw()


## The hover box's lines: what the toggle does now.
func tip() -> PackedStringArray:
	if on:
		return PackedStringArray(["following the newest lines", "click (or \\) holds the view; scrolling up holds it too"])
	return PackedStringArray(["holding the view", "click (or \\) follows the newest lines again; so does scrolling to the bottom"])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			down = true
		elif down:
			down = false
			on = not on
			toggled.emit(on)
		if is_inside_tree():
			accept_event()
		queue_redraw()


func _draw() -> void:
	draw_glyph(self, Vector2.ZERO, (HOVER if hover or down else LIT) if on else (HOVER if hover or down else DIM), on)


## The glyph at `at`: an arrow down onto a bar; the arrowhead filled while following.
static func draw_glyph(canvas: CanvasItem, at: Vector2, color: Color, following: bool) -> void:
	canvas.draw_line(at + Vector2(7.0, 1.5), at + Vector2(7.0, 8.0), color, 1.2, true)
	var head := PackedVector2Array([at + Vector2(3.5, 5.5), at + Vector2(7.0, 9.5), at + Vector2(10.5, 5.5)])
	if following:
		canvas.draw_colored_polygon(head, color)
	else:
		canvas.draw_polyline(head, color, 1.2, true)
	canvas.draw_line(at + Vector2(2.5, 12.0), at + Vector2(11.5, 12.0), color, 1.5, true)

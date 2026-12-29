# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SystemArrow
extends Control
## An arrow on the title card: ◀ to the previous star system, ▶ to the next; drawn, lit under
## the pointer, pressed on a click (the keys `,` and `.` do the same).

signal pressed(direction: int)

const SIZE := 14.0
const DIM := Color("8c96be")
const LIT := Color("7fe7ff")

var direction := 1
var hovered := false


func _init(p_direction: int = 1) -> void:
	direction = -1 if p_direction < 0 else 1
	custom_minimum_size = Vector2.ONE * SIZE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "previous system (,)" if direction < 0 else "next system (.)"
	mouse_entered.connect(func() -> void: hovered = true; queue_redraw())
	mouse_exited.connect(func() -> void: hovered = false; queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pressed.emit(direction)
		accept_event()


## The arrow's triangle in a box of `side`, pointing left or right.
static func points(side: float, p_direction: int) -> PackedVector2Array:
	var inset := side * 0.2
	if p_direction < 0:
		return PackedVector2Array([Vector2(side - inset, inset), Vector2(inset, side / 2.0), Vector2(side - inset, side - inset)])
	return PackedVector2Array([Vector2(inset, inset), Vector2(side - inset, side / 2.0), Vector2(inset, side - inset)])


func _draw() -> void:
	draw_colored_polygon(points(SIZE, direction), LIT if hovered else DIM)

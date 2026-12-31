# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SettingsGear
extends Control
## The small gear in the console's chrome, at the top right beside the controls' tab: a click
## opens or closes the settings panel (as `s` does). It is lit while the panel is open and
## wears a dot while a change is not saved.

signal pressed

const SIDE := 20.0
const TEETH := 8
const INK := DetectionOverlay.ACCENT
const UNSAVED := Color("ffd27f")

var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()
var unsaved := false:
	set(value):
		if unsaved != value:
			unsaved = value
			queue_redraw()
var _over := false


func _init() -> void:
	name = "SettingsGear"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SIDE, SIDE)
	size = Vector2(SIDE, SIDE)
	tooltip_text = "settings (s)"
	mouse_entered.connect(func() -> void:
		_over = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_over = false
		queue_redraw())


func _process(_delta: float) -> void:
	var right := get_viewport_rect().size.x
	position = Vector2(right - ControlsPanel.MARGIN - ControlsPanel.TAB_SIZE.x - 6.0 - SIDE, ControlsPanel.MARGIN)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed.emit()
		accept_event()


## A gear's outline round `centre`: TEETH teeth between the radii `inner` and `outer`.
static func outline(centre: Vector2, inner: float, outer: float, teeth: int = TEETH) -> PackedVector2Array:
	var points := PackedVector2Array()
	for tooth in teeth:
		var turn := TAU * tooth / teeth
		var width := TAU / teeth
		for corner in [[-0.28, inner], [-0.18, outer], [0.18, outer], [0.28, inner]]:
			points.append(centre + Vector2.from_angle(turn + corner[0] * width) * corner[1])
	return points


## Draws the gear on `canvas` (the panel's title wears the same one).
static func paint(canvas: CanvasItem, centre: Vector2, radius: float, ink: Color) -> void:
	var points := outline(centre, radius * 0.68, radius)
	points.append(points[0])
	canvas.draw_polyline(points, ink, 1.2, true)
	canvas.draw_arc(centre, radius * 0.3, 0.0, TAU, 16, ink, 1.2, true)


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, Color(0.1, 0.1, 0.2, 0.92) if _over or lit else Color(0.02, 0.02, 0.06, 0.82))
	draw_rect(box, Color(INK, 0.9 if lit else 0.7), false, 1.0)
	paint(self, size / 2.0, SIDE * 0.34, ControlsPanel.TEXT if _over or lit else INK)
	if unsaved:
		draw_circle(Vector2(size.x - 3.5, 3.5), 2.5, UNSAVED)

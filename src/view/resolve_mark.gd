# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ResolveMark
extends Control
## The small mark in the console's chrome, left of the settings gear and the music's button: a click opens or closes
## the resolve view (as `!` does). It is a lifebuoy at rest; with findings it takes the worst
## one's colour and wears their count.

signal pressed

const SIDE := SettingsGear.SIDE
const GAP := 4.0
const INK := DetectionOverlay.ACCENT
const TONES := {0: INK, 1: Color("9aa3b8"), 2: Color("ffd27f"), 3: Color("ff6b6b")}

var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()
var count := 0:
	set(value):
		if count != value:
			count = value
			queue_redraw()
var worst := 0:
	set(value):
		if worst != value:
			worst = value
			queue_redraw()
## What the mark stands left of when that shows (the music's button), else the gear.
var beside: Control
var _over := false


func _init() -> void:
	name = "ResolveMark"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SIDE, SIDE)
	size = Vector2(SIDE, SIDE)
	tooltip_text = "resolve (!)"
	mouse_entered.connect(func() -> void:
		_over = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_over = false
		queue_redraw())


func _process(_delta: float) -> void:
	if beside != null and beside.visible:
		position = Vector2(beside.position.x - GAP - SIDE, beside.position.y)
		return
	var right := get_viewport_rect().size.x
	position = Vector2(right - ControlsPanel.MARGIN - ControlsPanel.TAB_SIZE.x - 6.0 - 2.0 * SIDE - GAP, ControlsPanel.MARGIN)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed.emit()
		accept_event()


## Draws the lifebuoy on `canvas`: a ring cut by four bands (the panel's title wears it too).
static func paint(canvas: CanvasItem, centre: Vector2, radius: float, ink: Color) -> void:
	canvas.draw_arc(centre, radius, 0.0, TAU, 24, ink, 1.2, true)
	canvas.draw_arc(centre, radius * 0.45, 0.0, TAU, 16, ink, 1.2, true)
	for quarter in 4:
		var way := Vector2.from_angle(TAU / 8.0 + quarter * TAU / 4.0)
		canvas.draw_line(centre + way * radius * 0.45, centre + way * radius, ink, 1.2, true)


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var tone: Color = TONES.get(worst, INK)
	draw_rect(box, Color(0.1, 0.1, 0.2, 0.92) if _over or lit else Color(0.02, 0.02, 0.06, 0.82))
	draw_rect(box, Color(tone, 0.9 if lit or worst > 0 else 0.7), false, 1.0)
	if count <= 0:
		paint(self, size / 2.0, SIDE * 0.34, ControlsPanel.TEXT if _over or lit else INK)
		return
	draw_rect(box.grow(-2.0), Color(tone, 0.22))
	var text := str(mini(count, 99))
	var font := Hud.monospace(true)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2((size.x - width) / 2.0, 14.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tone)

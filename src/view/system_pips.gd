# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SystemPips
extends Control
## One pip per star system on the title card, the current one large and lit, each in its link's
## tone (good up, bad down), so a glance says which of how many systems the card shows.

const PITCH := 10.0
const RADIUS := 2.2
const CURRENT_RADIUS := 3.4
const TONES := {"good": Color("5ff2a0"), "bad": Color("ff5d5d"), "dim": Color("8c96be")}

var count := 0
var current := 0
var tones := PackedStringArray()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_pips(p_count: int, p_current: int, p_tones: PackedStringArray) -> void:
	count = p_count
	current = p_current
	tones = p_tones
	custom_minimum_size = Vector2(PITCH * count, CURRENT_RADIUS * 2.0)
	queue_redraw()


## The colour of pip `index`: its tone's, dimmer when it is not the current one.
static func color_of(tone: String, is_current: bool) -> Color:
	var color: Color = TONES.get(tone, TONES["dim"])
	return color if is_current else Color(color, 0.55)


func _draw() -> void:
	for index in count:
		var tone := tones[index] if index < tones.size() else "dim"
		var is_current := index == current
		var center := Vector2(PITCH * index + PITCH / 2.0, size.y / 2.0)
		draw_circle(center, CURRENT_RADIUS if is_current else RADIUS, color_of(tone, is_current))

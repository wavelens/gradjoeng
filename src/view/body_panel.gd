# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BodyPanel
extends PanelContainer
## The picked body's card: a FactCard in a dark box at the right edge under the telemetry readout,
## a picked build's log in an OutputPane under the card, and one dim line of keys under them.
## Hidden while nothing is picked.

const WIDTH := 272.0
const MARGIN := Vector2(24.0, 160.0)
const FILL := Color(0.03, 0.05, 0.08, 0.72)
const EDGE := Color(1, 1, 1, 0.14)
const HINT := "click a body · esc clears"
const HINT_LOG := "click a body · esc clears · [ ] page the log"

var card := FactCard.new()
var output := OutputPane.new()
var hint := Label.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	add_theme_stylebox_override("panel", box(FILL, EDGE))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(card)
	column.add_child(output)
	hint.text = HINT
	hint.add_theme_font_override("font", Hud.monospace())
	hint.add_theme_font_size_override("font_size", 8)
	hint.add_theme_color_override("font_color", FactCard.DIM)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(hint)
	add_child(column)


func _ready() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -(WIDTH + MARGIN.x)
	offset_right = -MARGIN.x
	offset_top = MARGIN.y
	offset_bottom = MARGIN.y
	grow_vertical = Control.GROW_DIRECTION_END


static func box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 4
	return style


## Shows a card ({} hides the panel).
func show_card(p_card: Dictionary) -> void:
	if p_card.is_empty():
		clear()
		return
	card.show_card(p_card)
	card.visible = true
	visible = true


func clear() -> void:
	card.card = {}
	card.visible = false
	clear_output()
	visible = false


func shown() -> bool:
	return visible and not card.card.is_empty()


## A text under the card (a picked build's log): `state_` is live, done or error.
func show_output(caption: String, text: String, state_: String, note: String = "") -> void:
	output.show_text(caption, text, state_, note)
	hint.text = HINT_LOG


## Whether the pane shows: the card of another body under the pointer hides it for the moment.
func set_output_shown(shown: bool) -> void:
	if output.state != "":
		output.visible = shown


func clear_output() -> void:
	output.clear()
	hint.text = HINT


## `[` and `]` page the output pane; true when the key was taken.
func output_key(keycode: int) -> bool:
	match keycode:
		KEY_BRACKETLEFT:
			return output.page(-1)
		KEY_BRACKETRIGHT:
			return output.page(1)
	return false

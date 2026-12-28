# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BodyPanel
extends PanelContainer
## The picked body's card: a FactCard in a dark box at the right edge under the telemetry readout,
## a picked build's log in an OutputPane under the card, and one dim line of keys under them.
## Hidden while nothing is picked. Every drawn cell of the card and every clipboard glyph gets a
## hover box after a short dwell, drawn beside the panel (the owner mounts `hover_box` next to it).

const WIDTH := 272.0
const MARGIN := Vector2(24.0, 160.0)
const FILL := Color(0.03, 0.05, 0.08, 0.72)
const EDGE := Color(1, 1, 1, 0.14)
const HINT := "click a body · esc clears · y copies the id"
const HINT_LOG := "click a body · esc clears · y copies the id · [ ] page the log · \\ follows"

var card := FactCard.new()
var output := OutputPane.new()
var hint := Label.new()
## The hover box beside the glyph under the pointer; what it is on, since when, and the target
## shown last (kept while the pointer is on the box itself, so it can be clicked).
var hover_box := HoverBox.new()
var _hover_key := ""
var _hover_since := 0.0
var _hover_last := {}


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
	visibility_changed.connect(_on_visibility_changed)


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


func _process(_delta: float) -> void:
	if is_inside_tree():
		track_hover(CopyButton.now_(), get_viewport().get_mouse_position())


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


## Whether a point (global) is on the panel or its hover box: no body is picked through them.
func covers(point: Vector2) -> bool:
	return (visible and get_global_rect().has_point(point)) or (hover_box.visible and hover_box.get_global_rect().has_point(point))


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


## `[` and `]` page the output pane, `\` follows its end again or holds the view; true when the
## key was taken.
func output_key(keycode: int) -> bool:
	match keycode:
		KEY_BRACKETLEFT:
			return output.page(-1)
		KEY_BRACKETRIGHT:
			return output.page(1)
		KEY_BACKSLASH:
			return output.toggle_follow()
	return false


## `y`: copies the shown card's id through its clipboard glyph; what it copied, "" for nothing.
func copy_shown() -> String:
	if shown() and card.copy_button.visible and card.copy_button.copy():
		return card.copy_button.what
	return ""


## The panel's copy buttons: the card's, the output pane's.
func copy_buttons() -> Array:
	return [card.copy_button, output.copy_all, output.copy_page]


## Whether `control` and its parents up to the panel are visible (the tree may not be built).
func _shown(control: Control) -> bool:
	var node: Node = control
	while node != null and node != self:
		if node is CanvasItem and not node.visible:
			return false
		node = node.get_parent()
	return visible


## What the hover box would show for the pointer at `mouse` (global; negative = no pointer seen):
## {key, lines, rect} for the copy glyph or the card cell under it; the target shown last while
## the shown box keeps for the pointer (HoverBox.keeps: on the box, crossing to it, or within its
## grace), so the box can be reached and clicked; {} for none.
func hover_target(mouse: Vector2, now: float = CopyButton.now_()) -> Dictionary:
	if not visible:
		return {}
	if mouse.x >= 0.0 and mouse.y >= 0.0 and hover_box.keeps(mouse, now):
		return _hover_last
	for button in copy_buttons():
		if _shown(button) and button.get_global_rect().has_point(mouse):
			return {"key": "copy:%d" % button.get_instance_id(), "lines": button.tip(), "rect": button.get_global_rect()}
	if _shown(output.follow_button) and output.follow_button.get_global_rect().has_point(mouse):
		return {"key": "follow", "lines": output.follow_button.tip(), "rect": output.follow_button.get_global_rect()}
	if card.visible and card.get_global_rect().has_point(mouse):
		var cell: Dictionary = card.cell_at(mouse - card.global_position)
		if not cell.is_empty():
			return {"key": "cell:%s" % cell["key"], "lines": cell["lines"], "rect": Rect2(card.global_position + cell["rect"].position, cell["rect"].size)}
	return {}


## The hover box follows the target: it shows once the pointer has dwelt on one thing for
## HoverBox.DWELL seconds, stays put while the glyph does (it moves only with the glyph), and goes
## once the target changes or is gone and the box no longer keeps for the pointer (HoverBox.keeps).
func track_hover(now: float, mouse: Vector2) -> void:
	var target := hover_target(mouse, now)
	if target.is_empty():
		_hover_key = ""
		hover_box.hide_box()
		return
	if target["key"] != _hover_key:
		_hover_key = target["key"]
		_hover_since = now
		hover_box.hide_box()
		return
	if now - _hover_since >= HoverBox.DWELL:
		if hover_box.visible and target["rect"] == _hover_last.get("rect") and target["lines"] == _hover_last.get("lines"):
			return
		_hover_last = target
		hover_box.show_lines(target["lines"], target["rect"], get_global_rect(), get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1152.0, 648.0)), now)


## Hidden, the panel takes its hover box with it.
func _on_visibility_changed() -> void:
	if not visible:
		hover_box.hide_box()
		_hover_key = ""


## Freed, the panel frees its hover box too, unless the owner that mounted it has it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(hover_box) and not hover_box.is_inside_tree():
		hover_box.free()

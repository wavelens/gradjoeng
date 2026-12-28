# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FactCard
extends Control
## A body's facts drawn rather than written: one caption (the name in the body's colour after a
## tile of it, a few words, a badge at the right), then a row per fact with a short label at the
## left and the value at the right: a bar, pips, tiles (with an accent tick and marks), badges, or
## a dot with a word. The rows come from CardRows; the fact models (BuildFacts, EvaluationFacts,
## WorkerFacts, CacheFacts) build the card.

const ROW := 15.0
const LABEL_WIDTH := 34.0
const VALUE_WIDTH := 58.0
const BAR_HEIGHT := 7.0
const TILE := 8.0
const PIP := 2.5
const GAP := 2.0
const MAX_CELLS := 24
const FONT_SIZE := 9
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const ACCENT := DetectionOverlay.ACCENT
const BACK := Color(1, 1, 1, 0.1)

var card := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visible = false


func show_card(p_card: Dictionary) -> void:
	card = p_card
	custom_minimum_size = Vector2(0.0, height_of(card))
	tooltip_text = str(card.get("tooltip", ""))
	queue_redraw()


## The caption and the rows ({} draws nothing).
static func rows_of(p_card: Dictionary) -> int:
	if p_card.is_empty():
		return 0
	return 1 + p_card.get("rows", []).size()


static func height_of(p_card: Dictionary) -> float:
	return rows_of(p_card) * ROW + 2.0


func _draw() -> void:
	if card.is_empty():
		return
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	var width := size.x
	var y := 0.0
	var caption: Dictionary = card.get("caption", {})
	var color: Color = caption.get("color", TEXT)
	var name := str(caption.get("name", ""))
	draw_rect(Rect2(0.0, y + 3.0, TILE, TILE), color)
	draw_string(bold, Vector2(TILE + 5.0, y + 11.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
	var after := TILE + 5.0 + bold.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
	var badge := str(caption.get("badge", ""))
	var badge_width := _badge_width(badge) if badge else 0.0
	draw_string(font, Vector2(after, y + 11.0), str(caption.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, int(width - after - badge_width - 4.0), FONT_SIZE, DIM)
	if badge:
		_badge(Vector2(width - badge_width, y + 2.0), badge, caption.get("badge_color", ACCENT))
	y += ROW
	for row in card.get("rows", []):
		_label(y, str(row.get("label", "")))
		match str(row.get("kind", "")):
			"bar":
				_bar(y, float(row.get("share", 0.0)), row.get("color", TEXT))
			"pips":
				_pips(y, row.get("items", []))
			"tiles":
				_tiles(y, row.get("items", []), int(row.get("tick", -1)))
			"badges":
				var x := LABEL_WIDTH
				for text in row.get("items", []):
					x += _badge(Vector2(x, y + 2.0), str(text), row.get("tone", TEXT)) + 6.0
			"dot":
				draw_circle(Vector2(LABEL_WIDTH + 4.0, y + 7.0), 3.0, row.get("color", TEXT))
				draw_string(font, Vector2(LABEL_WIDTH + 12.0, y + 11.0), str(row.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, int(width - LABEL_WIDTH - 12.0), FONT_SIZE, TEXT)
		if row.has("value"):
			_value(y, str(row["value"]))
		y += ROW


func _label(y: float, text: String) -> void:
	if text:
		draw_string(Hud.monospace(), Vector2(0.0, y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, int(LABEL_WIDTH), FONT_SIZE, DIM)


func _value(y: float, text: String) -> void:
	draw_string(Hud.monospace(), Vector2(size.x - VALUE_WIDTH, y + 11.0), text, HORIZONTAL_ALIGNMENT_RIGHT, int(VALUE_WIDTH), FONT_SIZE, TEXT)


func _bar(y: float, share: float, color: Color) -> void:
	var left := LABEL_WIDTH
	var width := size.x - VALUE_WIDTH - 6.0 - left
	draw_rect(Rect2(left, y + 3.5, width, BAR_HEIGHT), BACK)
	draw_rect(Rect2(left, y + 3.5, width * clampf(share, 0.0, 1.0), BAR_HEIGHT), color)


func _pips(y: float, items: Array) -> void:
	for index in mini(items.size(), MAX_CELLS):
		var item: Dictionary = items[index]
		var center := Vector2(LABEL_WIDTH + PIP + index * (PIP * 2.0 + GAP), y + 7.0)
		if str(item.get("shape", "dot")) == "square":
			draw_rect(Rect2(center - Vector2(PIP, PIP), Vector2(PIP * 2.0, PIP * 2.0)), item.get("color", TEXT))
		else:
			draw_circle(center, PIP, item.get("color", TEXT))
	if items.size() > MAX_CELLS:
		draw_string(Hud.monospace(), Vector2(LABEL_WIDTH + MAX_CELLS * (PIP * 2.0 + GAP) + 2.0, y + 11.0), "+%d" % (items.size() - MAX_CELLS), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM)


func _tiles(y: float, items: Array, tick: int) -> void:
	for index in mini(items.size(), MAX_CELLS):
		var item: Dictionary = items[index]
		var rect := Rect2(LABEL_WIDTH + index * (TILE + GAP), y + 3.0, TILE, TILE)
		var color: Color = item.get("color", TEXT)
		if item.get("fill", true):
			draw_rect(rect, color)
		else:
			draw_rect(rect, color, false, 1.0)
		if item.get("outline", false):
			draw_rect(rect.grow(1.0), ACCENT, false, 1.0)
		if item.get("mark", false):
			draw_rect(Rect2(rect.position.x, rect.end.y + 1.0, TILE, 1.0), TEXT)
	if tick >= 0:
		var tick_x := LABEL_WIDTH + mini(tick, MAX_CELLS) * (TILE + GAP) - GAP / 2.0
		draw_line(Vector2(tick_x, y + 1.0), Vector2(tick_x, y + 3.0 + TILE + 1.0), ACCENT, 1.0)
	if items.size() > MAX_CELLS:
		draw_string(Hud.monospace(), Vector2(LABEL_WIDTH + MAX_CELLS * (TILE + GAP) + 2.0, y + 11.0), "+%d" % (items.size() - MAX_CELLS), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM)


static func _badge_width(text: String) -> float:
	return Hud.monospace(true).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 8.0


## A small outlined word in a tone; its width.
func _badge(at: Vector2, text: String, tone: Color) -> float:
	var width := _badge_width(text)
	draw_rect(Rect2(at, Vector2(width, 11.0)), Color(tone, 0.18))
	draw_rect(Rect2(at, Vector2(width, 11.0)), Color(tone, 0.8), false, 1.0)
	draw_string(Hud.monospace(true), at + Vector2(4.0, 9.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, tone)
	return width

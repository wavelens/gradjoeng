# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ListRows
extends Control
## The rows of the list as one drawn grid: a header row, then a row per body with its kind's glyph
## in the body's colour, the chip of the instance type it runs on (TypePlate's, in a column of
## its own that is empty for a body without a type) and its cells (kind, name, state, detail) at fixed columns, every cell cut
## to its column with an ellipsis, the cursor row marked and tinted. A click on a row picks it.
## The columns are measured in the font, so the grid stays aligned whatever the glyphs. The grid
## is drawn again only when a row or the cursor changed (the owner may offer the same rows every
## frame), and every cell is cut by character count, so a frame costs no text measuring.

signal picked(index: int)

const ROW_HEIGHT := 15.0
const FONT_SIZE := 10
const ICON_SIZE := 9.0
const ICON_COLUMN := 16.0
## The column of the instance type's chip, after the kind's glyph.
const CHIP_COLUMN := 14.0
## The columns in characters: kind, name, state; the detail takes the rest of the width.
const COLUMNS := [12, 30, 13]
const HEADERS := ["kind", "name", "state", "detail"]
const GAP := 1
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const CURSOR_FILL := Color(1, 1, 1, 0.08)

## {kind, color, chip ({tone, size_class}, {} or absent for none), cells: [kind, name, state, detail]} per row.
var rows: Array[Dictionary] = []
var cursor := -1
## What was drawn last: the rows and the cursor, as one string.
var _signature := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


## True when the rows or the cursor changed (and the grid is drawn again).
func set_rows(p_rows: Array[Dictionary], p_cursor: int) -> bool:
	var signature := signature_of(p_rows, p_cursor)
	if signature == _signature:
		return false
	_signature = signature
	rows = p_rows
	cursor = p_cursor
	custom_minimum_size.y = ROW_HEIGHT * (rows.size() + 1)
	queue_redraw()
	return true


## The rows and the cursor as one string: the same string, the same drawing.
static func signature_of(p_rows: Array[Dictionary], p_cursor: int) -> String:
	var parts := PackedStringArray([str(p_cursor)])
	for row in p_rows:
		parts.append(str(row.get("kind", "")))
		parts.append(str(row.get("color", "")))
		parts.append(str(row.get("chip", {})))
		for cell in row.get("cells", []):
			parts.append(str(cell))
	return "\u001f".join(parts)


## The rows as text, the cursor row marked (what a reader or a test sees).
func texts() -> PackedStringArray:
	var result := PackedStringArray()
	for index in rows.size():
		var cells: Array = rows[index]["cells"]
		var parts := PackedStringArray()
		for column in cells.size():
			parts.append(fit(str(cells[column]), COLUMNS[column]) if column < COLUMNS.size() else str(cells[column]))
		result.append(("▸ " if index == cursor else "  ") + " ".join(parts))
	return result


## The text cut to `width` characters with an ellipsis, padded to the width.
static func fit(text: String, width: int) -> String:
	return cut(text, width).rpad(width)


## The text cut to `width` characters with an ellipsis (nothing fits in less than one).
static func cut(text: String, width: int) -> String:
	if text.length() <= width:
		return text
	return text.left(maxi(width - 1, 0)) + "…" if width > 0 else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index := int(event.position.y / ROW_HEIGHT) - 1
		if index >= 0 and index < rows.size():
			accept_event()
			picked.emit(index)


func _draw() -> void:
	var font := Hud.monospace()
	var advance := font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var columns := PackedFloat32Array([ICON_COLUMN + CHIP_COLUMN])
	for width in COLUMNS:
		columns.append(columns[columns.size() - 1] + (width + GAP) * advance)
	var ascent := font.get_ascent(FONT_SIZE)
	var baseline := (ROW_HEIGHT - font.get_height(FONT_SIZE)) * 0.5 + ascent
	for column in HEADERS.size():
		draw_string(font, Vector2(columns[column], baseline), HEADERS[column], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, DIM)
	for index in rows.size():
		var row := rows[index]
		var top := ROW_HEIGHT * (index + 1)
		var current := index == cursor
		if current:
			draw_rect(Rect2(0.0, top, size.x, ROW_HEIGHT), CURSOR_FILL)
		KindIcon.draw(self, str(row["kind"]), Vector2(ICON_COLUMN * 0.5, top + ROW_HEIGHT * 0.5), ICON_SIZE, row["color"])
		var chip: Dictionary = row.get("chip", {})
		if not chip.is_empty():
			TypePlate.chip(self, Vector2(ICON_COLUMN + 1.0, top + (ROW_HEIGHT - TypePlate.CHIP) * 0.5), chip["tone"], int(chip["size_class"]))
		var cells: Array = row["cells"]
		for column in cells.size():
			var limit := (columns[column + 1] - columns[column]) if column + 1 < columns.size() else size.x - columns[column]
			var text := cut(str(cells[column]), int(floorf(limit / advance)) - GAP)
			var color := DetectionOverlay.ACCENT if current else TEXT
			draw_string(font, Vector2(columns[column], top + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)

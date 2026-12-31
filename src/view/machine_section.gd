# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MachineSection
extends Control
## The list's section on machines, between the filter box and the bodies' rows, drawn as one
## grid in the list's own type. Two parts, each only when the feed says something for it:
## - the dispatch server (the feed's `dispatch`): a head line with the plate the server wears
##   (TypePlate, the one drawing), its vcpus, memory and price per hour, and what is asked for;
##   open, a row per type it could run on at fixed columns (a mark for the current and the
##   asked one, the chip every body of that type wears, the type, vcpus and memory as a bar and
##   a number, the price per hour and the change against the current type), the cursor row
##   tinted as the bodies' rows are, and a line for the request: armed with a `request` button,
##   pending with what, how long ago and by whom and a `cancel` button;
## - a legend of the chips the bodies wear: a cell per type family in sight (its tone, its
##   name, what it is for, how many bodies), a cell per size class in sight (its shape, the
##   sizes it stands for) and a key to a plate's parts.
## Drawn again only when what it shows changed. The owner decides what is open and how many
## rows fit; a press on the head, a row or a button is told to the owner.

signal head_pressed
signal row_pressed(type: String)
signal request_pressed
signal cancel_pressed

const HEAD := 34.0
const COLUMN_HEAD := 12.0
const ROW := ListRows.ROW_HEIGHT
const STATUS := 18.0
const LEGEND_ROW := 14.0
const LEGEND_PAD := 5.0
const LEGEND_LABEL := 46.0
const FAMILY_CELLS := 3
const FONT_SIZE := ListRows.FONT_SIZE
const SMALL := 9
const TINY := 8
const BAR := 34.0
const TEXT := ListRows.TEXT
const DIM := ListRows.DIM
const LIT := Color("7fffb5")
const BAD := Color("ff6b6b")
const ACCENT := DetectionOverlay.ACCENT
const TITLE := "DISPATCH SERVER"
## Where a row's parts start; `price` and `delta` are where those right-aligned numbers end.
const COLUMNS := {"mark": 6.0, "chip": 14.0, "type": 30.0, "vcpu": 138.0, "mem": 214.0, "price": 352.0, "delta": 426.0, "state": 440.0}
const HEADS := [["type", "type"], ["vcpu", "vcpu"], ["mem", "memory"]]
const KEY_WORDS := ["vcpu", "memory", "planned · asked", "per hour"]

## DispatchDesk.facts ({} without a dispatch object) and MachineTypes.legend.
var facts := {}
var legend := {}
var expanded := false
## How many of the types' rows show (a window that holds the cursor).
var limit := 8
var _signature := ""
var _first := 0
var _rows_top := 0.0
var _request_rect := Rect2()
var _cancel_rect := Rect2()
var _pill: StyleBoxFlat = TypePlate.boxes()[0]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visible = false


static func has_legend(p_legend: Dictionary) -> bool:
	return not p_legend.get("families", []).is_empty()


## How many lines the legend takes: the families' (FAMILY_CELLS a line), the shapes' and the key.
static func legend_lines(p_legend: Dictionary) -> int:
	if not has_legend(p_legend):
		return 0
	var cells: int = p_legend["families"].size() + (1 if int(p_legend.get("more", 0)) > 0 else 0)
	return ceili(float(cells) / FAMILY_CELLS) + 2


## The section's height with `shown` rows of types (0 folded).
static func height_of(p_facts: Dictionary, p_legend: Dictionary, p_expanded: bool, shown: int) -> float:
	var height := 0.0
	if not p_facts.is_empty():
		height += HEAD + (COLUMN_HEAD + shown * ROW + STATUS if p_expanded else 0.0)
	if has_legend(p_legend):
		height += legend_lines(p_legend) * LEGEND_ROW + 2.0 * LEGEND_PAD
	return height


## True when what shows changed (and the section is drawn again).
func set_state(p_facts: Dictionary, p_legend: Dictionary, p_expanded: bool, p_limit: int) -> bool:
	var signature := var_to_str([p_facts, p_legend, p_expanded, p_limit])
	if signature == _signature:
		return false
	_signature = signature
	facts = p_facts
	legend = p_legend
	expanded = p_expanded and not facts.is_empty()
	limit = maxi(p_limit, 1)
	visible = not facts.is_empty() or has_legend(legend)
	var count := rows().size()
	var shown := shown_rows()
	_first = clampi(int(facts.get("cursor", 0)) - shown / 2, 0, maxi(count - shown, 0))
	_rows_top = HEAD + COLUMN_HEAD
	custom_minimum_size.y = height_of(facts, legend, expanded, shown)
	_place_buttons()
	queue_redraw()
	return true


func rows() -> Array:
	return facts.get("rows", [])


func shown_rows() -> int:
	return mini(rows().size(), limit) if expanded else 0


func _status_top() -> float:
	return _rows_top + shown_rows() * ROW


## The request line's words and its button: {text, tone, button ("request", "cancel" or "")}.
func status() -> Dictionary:
	if facts.is_empty():
		return {"text": "", "tone": DIM, "button": ""}
	var move := "%s → %s" % [WorkerFacts.short_type(str(facts["from"])), WorkerFacts.short_type(str(facts["asked"]))]
	var change := "  " + str(facts["delta"]) if str(facts["delta"]) else ""
	match str(facts["stage"]):
		DispatchDesk.ARMED:
			return {"text": move + change, "tone": TypePlate.PENDING, "button": "request"}
		DispatchDesk.SENDING:
			return {"text": move + change + "  sending", "tone": DIM, "button": ""}
		DispatchDesk.PENDING:
			var since := "  %s ago" % facts["age"] if str(facts["age"]) else ""
			var by := "  by %s" % facts["by"] if str(facts["by"]) else ""
			return {"text": move + change + since + by, "tone": TypePlate.PENDING, "button": "cancel"}
		DispatchDesk.FAILED:
			return {"text": move + "  not taken", "tone": BAD, "button": ""}
	if facts["locked"]:
		var why := str(facts.get("locked_why", ""))
		return {"text": "locked · " + (why if why else "this feed takes no request"), "tone": DIM, "button": ""}
	return {"text": "a request is a note · nothing is resized from here", "tone": DIM, "button": ""}


func _place_buttons() -> void:
	_request_rect = Rect2()
	_cancel_rect = Rect2()
	if not expanded:
		return
	var button := str(status()["button"])
	var rect := Rect2(maxf(size.x, 300.0) - 84.0, _status_top() + 2.0, 84.0, STATUS - 4.0)
	if button == "request":
		_request_rect = rect
	elif button == "cancel":
		_cancel_rect = rect


## The section as text (what a reader or a test sees): the head, the rows in sight with their
## marks and the cursor, the request line, the legend's lines.
func texts() -> PackedStringArray:
	var result := PackedStringArray()
	if not facts.is_empty():
		var plate: Dictionary = facts["plate"]
		var head := "%s %s %s %s · %s vcpu · %s · %s" % ["▾" if expanded else "▸", TITLE, plate["short"], "→ " + str(plate["requested"]) if str(plate["requested"]) else "=", facts["vcpu"], facts["memory"], facts["price"]]
		result.append(head.replace(" = ", " "))
		for index in range(_first, _first + shown_rows()):
			var row: Dictionary = rows()[index]
			result.append("%s%s %s %s %s %s %s" % ["▸" if index == int(facts["cursor"]) else " ", {"current": "●", "pending": "◆", "armed": "◇", "sending": "◇", "failed": "✕"}.get(row["mark"], " "),
				ListRows.fit(str(row["type"]), 14), ListRows.fit(str(row["vcpu"]), 3), ListRows.fit(str(row["memory"]), 5), ListRows.fit(str(row["price"]), 6), str(row["delta"])])
		if expanded:
			var line := status()
			result.append(str(line["text"]) + (" [%s]" % line["button"] if line["button"] else ""))
	if has_legend(legend):
		var families := PackedStringArray()
		for cell in legend["families"]:
			families.append(("%s %s ×%d" % [cell["family"], cell["word"], cell["count"]]).replace("  ", " "))
		if int(legend.get("more", 0)) > 0:
			families.append("+%d" % legend["more"])
		result.append("family: " + ", ".join(families))
		var shapes := PackedStringArray()
		for cell in legend["shapes"]:
			shapes.append(str(cell["word"]))
		result.append("size: " + ", ".join(shapes))
		result.append("plate: " + ", ".join(KEY_WORDS))
	return result


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_buttons()
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if press(event.position):
			accept_event()


## A press at `point` (the section's own coordinates): true when it was on something.
func press(point: Vector2) -> bool:
	if facts.is_empty() or point.y < 0.0:
		return false
	if point.y < HEAD:
		head_pressed.emit()
		return true
	if not expanded:
		return false
	if _request_rect.has_point(point):
		request_pressed.emit()
		return true
	if _cancel_rect.has_point(point):
		cancel_pressed.emit()
		return true
	var index := int(floorf((point.y - _rows_top) / ROW))
	if point.y >= _rows_top and index < shown_rows():
		row_pressed.emit(str(rows()[_first + index]["type"]))
		return true
	return false


func _draw() -> void:
	var font := Hud.monospace()
	var top := 0.0
	if not facts.is_empty():
		_draw_head(font)
		top = HEAD
		if expanded:
			_draw_rows(font)
			_draw_status(font)
			top = _status_top() + STATUS
	if has_legend(legend):
		_draw_legend(font, top)


func _draw_head(font: Font) -> void:
	var bold := Hud.monospace(true)
	var middle := HEAD / 2.0
	var base := middle + 3.5
	var caret := PackedVector2Array([Vector2(1.0, middle - 3.0), Vector2(7.0, middle - 3.0), Vector2(4.0, middle + 3.0)]) if expanded else PackedVector2Array([Vector2(2.0, middle - 4.0), Vector2(7.0, middle), Vector2(2.0, middle + 4.0)])
	draw_colored_polygon(caret, Color(ACCENT, 0.9))
	draw_string(bold, Vector2(12.0, base), TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, ACCENT)
	var x := 12.0 + bold.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 10.0
	var plate: Dictionary = facts["plate"]
	var plate_size := TypePlate.size_of(plate, TypePlate.REST)
	TypePlate.draw(self, _pill, Rect2(Vector2(x, (HEAD - plate_size.y) / 2.0), plate_size), plate, TypePlate.REST, 1.0, 0.0, ACCENT, 0.0)
	x += plate_size.x + 12.0
	for part in [[str(facts["vcpu"]) + " vcpu", TypePlate.VCPU], [str(facts["memory"]), TypePlate.MEMORY], [str(facts["price"]), TypePlate.PRICE]]:
		draw_string(font, Vector2(x, base), part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, part[1])
		x += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 12.0
	var word := ""
	var tone := DIM
	if str(facts["stage"]) == DispatchDesk.PENDING:
		word = "asked " + str(facts["age"]) if str(facts["age"]) else "asked"
		tone = TypePlate.PENDING
	elif facts["locked"]:
		word = "locked"
	if word:
		var width := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
		if size.x - width - 12.0 > x:
			if tone == TypePlate.PENDING:
				_diamond(Vector2(size.x - width - 8.0, middle), tone)
			draw_string(font, Vector2(size.x - width, base), word, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, tone)


func _diamond(at: Vector2, color: Color, filled: bool = true) -> void:
	var points := PackedVector2Array([at + Vector2(0.0, -3.5), at + Vector2(3.5, 0.0), at + Vector2(0.0, 3.5), at + Vector2(-3.5, 0.0)])
	if filled:
		draw_colored_polygon(points, color)
	else:
		points.append(points[0])
		draw_polyline(points, color, 1.0, true)


func _right(font: Font, text: String, end: float, base: float, font_size: int, color: Color) -> void:
	draw_string(font, Vector2(end - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_rows(font: Font) -> void:
	var head_base := HEAD + 9.0
	for column in HEADS:
		draw_string(font, Vector2(float(COLUMNS[column[0]]), head_base), column[1], HORIZONTAL_ALIGNMENT_LEFT, -1, TINY, DIM)
	_right(font, "$/h", float(COLUMNS["price"]), head_base, TINY, DIM)
	_right(font, "± $/h", float(COLUMNS["delta"]), head_base, TINY, DIM)
	var listed := rows()
	if listed.size() > shown_rows():
		_right(font, "%d–%d of %d" % [_first + 1, _first + shown_rows(), listed.size()], size.x, head_base, TINY, DIM)
	var baseline := (ROW - font.get_height(FONT_SIZE)) * 0.5 + font.get_ascent(FONT_SIZE)
	for line in shown_rows():
		var index := _first + line
		var row: Dictionary = listed[index]
		var top := _rows_top + line * ROW
		var middle := top + ROW / 2.0
		var under := index == int(facts["cursor"])
		var mark := str(row["mark"])
		if under:
			draw_rect(Rect2(0.0, top, size.x, ROW), ListRows.CURSOR_FILL)
			draw_rect(Rect2(0.0, top, 2.0, ROW), ACCENT)
		match mark:
			"current":
				draw_circle(Vector2(float(COLUMNS["mark"]) + 1.0, middle), 3.0, LIT)
			"pending":
				_diamond(Vector2(float(COLUMNS["mark"]) + 1.0, middle), TypePlate.PENDING)
			"armed", "sending":
				_diamond(Vector2(float(COLUMNS["mark"]) + 1.0, middle), TypePlate.PENDING, false)
			"failed":
				draw_string(font, Vector2(float(COLUMNS["mark"]) - 2.0, top + baseline), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, BAD)
		if mark in ["armed", "pending", "sending"]:
			draw_rect(Rect2(0.5, top + 0.5, size.x - 1.0, ROW - 1.0), Color(TypePlate.PENDING, 0.7), false, 1.0)
		TypePlate.chip(self, Vector2(float(COLUMNS["chip"]), middle - TypePlate.CHIP / 2.0), row["tone"], int(row["size_class"]))
		var ink := LIT if row["current"] else (ACCENT if under else TEXT)
		draw_string(font, Vector2(float(COLUMNS["type"]), top + baseline), ListRows.cut(str(row["type"]), 17), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
		for part in [["vcpu", "vcpu_share", "vcpu", TypePlate.VCPU], ["mem", "mem_share", "memory", TypePlate.MEMORY]]:
			var x := float(COLUMNS[part[0]])
			draw_rect(Rect2(x, middle - 2.0, BAR, 4.0), Color(1, 1, 1, 0.1))
			draw_rect(Rect2(x, middle - 2.0, BAR * float(row[part[1]]), 4.0), Color(part[3], 0.9))
			draw_string(font, Vector2(x + BAR + 5.0, top + baseline), str(row[part[2]]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(TEXT, 0.9))
		_right(font, str(row["price"]), float(COLUMNS["price"]), top + baseline, FONT_SIZE, LIT if row["current"] else TypePlate.PRICE)
		if row["current"]:
			draw_string(font, Vector2(float(COLUMNS["state"]), top + baseline), "runs", HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, LIT)
		else:
			var delta := str(row["delta"])
			_right(font, delta if delta else "?", float(COLUMNS["delta"]), top + baseline, FONT_SIZE, DIM if delta.is_empty() else (LIT if row["cheaper"] else (TEXT if delta.begins_with("±") else Header.TONES["warn"])))
			var word: String = {"pending": "asked", "armed": "armed", "sending": "sending", "failed": "not taken"}.get(mark, "")
			if word:
				draw_string(font, Vector2(float(COLUMNS["state"]), top + baseline), word, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, BAD if mark == "failed" else TypePlate.PENDING)


func _draw_status(font: Font) -> void:
	var line := status()
	var top := _status_top()
	var tone: Color = line["tone"]
	var at := 2.0
	if str(facts["stage"]) in [DispatchDesk.ARMED, DispatchDesk.SENDING, DispatchDesk.PENDING]:
		_diamond(Vector2(float(COLUMNS["mark"]) + 1.0, top + STATUS / 2.0), tone, str(facts["stage"]) == DispatchDesk.PENDING)
		at = float(COLUMNS["chip"])
	var button := str(line["button"])
	var room := (_request_rect.position.x if button == "request" else _cancel_rect.position.x if button == "cancel" else size.x) - at - 6.0
	draw_string(font, Vector2(at, top + 12.5), str(line["text"]), HORIZONTAL_ALIGNMENT_LEFT, room, SMALL, tone)
	if button:
		var rect := _request_rect if button == "request" else _cancel_rect
		var color := ACCENT if button == "request" else TypePlate.PENDING
		var words := "⏎ request" if button == "request" else "del cancel"
		draw_rect(rect, Color(color, 0.14))
		draw_rect(rect, Color(color, 0.8), false, 1.0)
		var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
		draw_string(font, Vector2(rect.position.x + (rect.size.x - width) / 2.0, rect.position.y + 10.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, color)


## The legend from `top`: a thin rule, the families' cells, the shapes' cells, the key.
func _draw_legend(font: Font, top: float) -> void:
	draw_line(Vector2(0.0, top + 1.5), Vector2(size.x, top + 1.5), Color(1, 1, 1, 0.1), 1.0)
	var y := top + LEGEND_PAD
	var cells: Array = legend["families"].duplicate()
	if int(legend.get("more", 0)) > 0:
		cells.append({"more": int(legend["more"])})
	var cell_width := (size.x - LEGEND_LABEL) / FAMILY_CELLS
	draw_string(font, Vector2(0.0, y + 10.0), "family", HORIZONTAL_ALIGNMENT_LEFT, -1, TINY, DIM)
	for index in cells.size():
		var cell: Dictionary = cells[index]
		var at := Vector2(LEGEND_LABEL + (index % FAMILY_CELLS) * cell_width, y + (index / FAMILY_CELLS) * LEGEND_ROW)
		if cell.has("more"):
			draw_string(font, at + Vector2(0.0, 10.0), "+%d more" % cell["more"], HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, DIM)
			continue
		TypePlate.chip(self, at + Vector2(0.0, (LEGEND_ROW - TypePlate.CHIP) / 2.0), cell["tone"], 1)
		var name := str(cell["family"])
		draw_string(font, at + Vector2(14.0, 10.5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, cell["tone"])
		var after := at.x + 14.0 + font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 6.0
		var words := ("%s ×%d" % [cell["word"], cell["count"]]).strip_edges()
		draw_string(font, Vector2(after, at.y + 10.5), words, HORIZONTAL_ALIGNMENT_LEFT, at.x + cell_width - after - 4.0, SMALL, DIM)
	y += ceili(float(cells.size()) / FAMILY_CELLS) * LEGEND_ROW
	draw_string(font, Vector2(0.0, y + 10.0), "size", HORIZONTAL_ALIGNMENT_LEFT, -1, TINY, DIM)
	var x := LEGEND_LABEL
	for cell in legend["shapes"]:
		TypePlate.chip(self, Vector2(x, y + (LEGEND_ROW - TypePlate.CHIP) / 2.0), TypePlate.INK, int(cell["size_class"]))
		var words := str(cell["word"])
		draw_string(font, Vector2(x + 14.0, y + 10.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, DIM)
		x += 14.0 + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 16.0
	y += LEGEND_ROW
	draw_string(font, Vector2(0.0, y + 10.0), "plate", HORIZONTAL_ALIGNMENT_LEFT, -1, TINY, DIM)
	x = LEGEND_LABEL
	for index in KEY_WORDS.size():
		var middle := y + LEGEND_ROW / 2.0
		match index:
			0:
				for pip in 3:
					draw_rect(Rect2(x + pip * (TypePlate.PIP.x + TypePlate.PIP_GAP), middle - TypePlate.PIP.y / 2.0, TypePlate.PIP.x, TypePlate.PIP.y), Color(TypePlate.VCPU, 0.9))
			1:
				draw_rect(Rect2(x, middle - 2.0, 13.0, 4.0), Color(1, 1, 1, 0.12))
				draw_rect(Rect2(x, middle - 2.0, 8.0, 4.0), Color(TypePlate.MEMORY, 0.9))
			2:
				draw_string(Hud.monospace(true), Vector2(x + 1.0, y + 10.5), "→", HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, TypePlate.PENDING)
			3:
				draw_string(font, Vector2(x + 3.0, y + 10.5), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, TypePlate.PRICE)
		var words: String = KEY_WORDS[index]
		draw_string(font, Vector2(x + 17.0, y + 10.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, DIM)
		x += 17.0 + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 16.0

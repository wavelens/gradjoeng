# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverConsolePanel
extends Control
## The node planner's console at the top right, under the controls' tab: a block of small
## data screens in two rows of four, each one flat colour with a three-letter label, cutting
## to its next page when a plan lands, one screen after the other, and standing still until
## the next plan (SolverConsole says which page and what is on it). The
## three screens of the quantities a plan trades wear their rings' colours. Nothing eases: a
## page is there or the next one is, a flash is one inverse frame span, and a bound screen is
## amber. In a window too small for the block it is a strip of the eight labels in their
## colours (amber and inverse as the screens would be); with still screens (`--calm`) all
## screens cut at once as a plan lands and nothing flashes.

const MARGIN := 10.0
## A screen's size, the gap between two and the bezel round them.
const SCREEN := Vector2(92.0, 66.0)
const GAP := 3.0
const BEZEL := 5.0
const COLUMNS := 4
## A label's chip in the strip.
const CHIP := Vector2(27.0, 12.0)
## The least scale of the window (its pixels per pixel of the HUD's, which lays out 1152 wide
## however small the window is) at which the block shows: under it the screens' figures are
## too small to read and the block gives way to the strip.
const FULL_SCALE := 0.85
const TEXT := 8
const LABEL := 8
const CARD := 24
const ROW := 9.0
## The strip over a plot that holds its scale's figures.
const SCALE := 8.0
const INK := Color("d0f0f9")
const DARK := Color(0.035, 0.04, 0.06)
const BEZEL_FILL := Color(0.02, 0.02, 0.06, 0.9)
const BEZEL_EDGE := Color(0.78, 0.74, 1.0, 0.35)
const WARN := Color("c9780a")
const WARN_INK := Color("ffb347")
const GOOD_INK := Color("7dffb0")
const BAD_INK := Color("ff7a85")
## The screens' fields: the money's, the time's and the nodes' in their rings' hues (deeper,
## so the pale ink reads on them), the rest in flat colours of their own; the lines on black.
const FIELDS := {"MNY": Color("5f2fc4"), "TIM": Color("0a6f99"), "NOD": Color("ab2376"), "MTH": Color("1a2a78"), "DMD": Color("1c6e3c"), "ACT": Color("96202a"),
	"MSG": Color("06070c"), "TRC": Color("6a1a3c")}

enum {HIDDEN, STRIP, FULL}

## The console of the system in sight and the scene's seconds. On a still screen (Calm.on) a
## plan's pages show at once and nothing flashes.
var console: SolverConsole = null
var clock := 0.0
## Whether the key has the console on (it shows when there is also a plan and room).
var wanted := true
var _mode := HIDDEN
var _screens: Array[Dictionary] = []
var _shown := ""
var _revision := ""


func _init() -> void:
	name = "SolverConsole"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## The block's size and the strip's.
static func full_size() -> Vector2:
	var rows := ceili(float(SolverConsole.LABELS.size()) / COLUMNS)
	return Vector2(COLUMNS * SCREEN.x + (COLUMNS - 1) * GAP + 2.0 * BEZEL, rows * SCREEN.y + (rows - 1) * GAP + 2.0 * BEZEL)


static func strip_size() -> Vector2:
	var count := SolverConsole.LABELS.size()
	return Vector2(count * CHIP.x + (count - 1) * 2.0 + 2.0 * 3.0, CHIP.y + 2.0 * 3.0)


## What shows in a window drawn at `scale` with `room` of its width (the HUD's pixels) free
## between the panels at its sides: the block, the strip where the window or the room is too
## small for the block, or nothing.
static func mode_for(scale: float, room: float, on: bool, known: bool) -> int:
	if not on or not known:
		return HIDDEN
	if scale >= FULL_SCALE and room >= full_size().x + 2.0 * MARGIN:
		return FULL
	return STRIP if room >= strip_size().x + 2.0 * MARGIN else HIDDEN


func mode() -> int:
	return _mode


## Places the console for this frame: under the tab at `top`, its right edge `right_inset`
## from the window's (the controls panel's width when that is open), in a window of `window`
## (the HUD's pixels) drawn at `scale`, with `left_inset` taken at the left.
func place(window: Vector2, scale: float, top: float, right_inset: float, left_inset: float) -> void:
	_mode = mode_for(scale, window.x - right_inset - left_inset, wanted, console != null and console.solver != null)
	visible = _mode != HIDDEN
	if not visible:
		return
	var extent := full_size() if _mode == FULL else strip_size()
	position = Vector2(window.x - right_inset - MARGIN - extent.x, top)
	size = extent
	var revision := "%d|%d" % [console.get_instance_id(), console.revision]
	if revision != _revision:
		_revision = revision
		_screens = console.screens()
	var shown := "%s|%s" % [revision, debug_line()]
	for label in console.flashes:
		shown += "|%s" % console.flashing(label, clock)
	if shown != _shown:
		_shown = shown
		queue_redraw()


## One line for a test or a shot: the mode and each screen's page.
func debug_line() -> String:
	var out := "mode=%d" % _mode
	if console == null:
		return out
	var since := clock - console.landed
	for index in _screens.size():
		var screen := _screens[index]
		out += " %s:%s" % [screen["label"], "-" if screen["pages"].is_empty() else str(SolverConsole.page_at(index, screen["pages"].size(), console.plans, since, Calm.on))]
	return out


func _draw() -> void:
	if console == null or _mode == HIDDEN:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BEZEL_FILL)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), BEZEL_EDGE, false, 1.0)
	var since := clock - console.landed
	for index in _screens.size():
		var screen := _screens[index]
		var label: String = screen["label"]
		var flash := not Calm.on and console.flashing(label, clock)
		var field: Color = DARK if screen["state"] == "dark" else WARN if screen["state"] == "warn" else FIELDS[label]
		var ink := INK
		if flash:
			ink = field
			field = INK
		if _mode == STRIP:
			var chip := Rect2(Vector2(3.0 + index * (CHIP.x + 2.0), 3.0), CHIP)
			draw_rect(chip, field)
			_text(label, chip.position + Vector2(0.0, 9.0), chip.size.x, Color(ink, 0.35 if screen["state"] == "dark" else 1.0), LABEL, true, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var rect := Rect2(Vector2(BEZEL + (index % COLUMNS) * (SCREEN.x + GAP), BEZEL + (index / COLUMNS) * (SCREEN.y + GAP)), SCREEN)
		draw_rect(rect, field)
		if screen["state"] == "dark":
			_text(label, rect.position + Vector2(3.0, ROW), rect.size.x, Color(INK, 0.22), LABEL, true)
			continue
		var pages: Array = screen["pages"]
		var page: Dictionary = pages[SolverConsole.page_at(index, pages.size(), console.plans, since, Calm.on)]
		_page(rect, label, page, ink, field, screen["state"] == "warn" and not flash)


## The ink of a row in `tone` on a screen whose field is amber (`bound`) or not.
static func tone_ink(tone: String, ink: Color, bound: bool) -> Color:
	match tone:
		"warn":
			return Color(0.1, 0.05, 0.0) if bound else WARN_INK
		"bad":
			return BAD_INK
		"good":
			return GOOD_INK
		"dim":
			return Color(ink, 0.55)
	return ink


func _text(text: String, at: Vector2, width: float, color: Color, font_size: int = TEXT, bold: bool = false, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(Hud.monospace(bold), at, text, align, width, font_size, color)


func _page(rect: Rect2, label: String, page: Dictionary, ink: Color, field: Color, bound: bool) -> void:
	var inner := rect.grow(-3.0)
	if page["kind"] == "card":
		_card(rect, label, page, ink)
		return
	_text(label, inner.position + Vector2(0.0, ROW - 2.0), inner.size.x, ink, LABEL, true)
	_text(page["title"], inner.position + Vector2(0.0, ROW - 2.0), inner.size.x, ink, TEXT - 1, false, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(inner.position + Vector2(0.0, ROW + 0.5), inner.position + Vector2(inner.size.x, ROW + 0.5), Color(ink, 0.5), 1.0)
	var body := Rect2(inner.position + Vector2(0.0, ROW + 3.0), inner.size - Vector2(0.0, ROW + 3.0))
	match page["kind"]:
		"bars":
			_bars(body, page, ink, bound)
		"stack":
			_stack(body, page, ink, bound)
		"plot":
			_plot(body, page, ink)
		"table":
			_table(body, page, ink, bound)
		"grid":
			_grid(body, page, ink, bound)
		"scatter":
			_scatter(body, page, ink, bound)
		"lamps":
			_lamps(body, page, ink, field)
		"lines":
			_lines(body, page, ink, bound)


## The label card: the label large, spaced to the screen's width, just under the middle, and
## the screen's one figure small above it, a little to the left.
func _card(rect: Rect2, label: String, page: Dictionary, ink: Color) -> void:
	var font := Hud.monospace(true)
	var glyph := font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, CARD).x
	var step := (rect.size.x - 16.0 - glyph) / maxf(label.length() - 1, 1.0)
	var base := rect.position.y + rect.size.y * 0.5 + CARD * 0.55
	for index in label.length():
		draw_string(font, Vector2(rect.position.x + 8.0 + index * step, base), label[index], HORIZONTAL_ALIGNMENT_LEFT, -1, CARD, ink)
	if not str(page["figure"]).is_empty():
		_text(page["figure"], Vector2(rect.position.x + 5.0, base - CARD - 1.0), rect.size.x - 8.0, ink, TEXT)


static func _row_height(body: Rect2, rows: int) -> float:
	return floorf(minf(body.size.y / maxi(rows, 3), 14.0))


## Rows of a name, a bar and a figure: the bar an outline filled to its share with a stroke
## across it at the mark; broken without a reading.
func _bars(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := _row_height(body, rows.size())
	var figure := 0.0
	for row in rows:
		figure = maxf(figure, Hud.monospace().get_string_size(row["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x)
	for index in rows.size():
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		var color := tone_ink(row["tone"], ink, bound)
		_text(row["name"], Vector2(body.position.x, top + height - 3.0), 18.0, color, TEXT, true)
		_text(row["text"], Vector2(body.position.x, top + height - 3.0), body.size.x, color, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		var track := Rect2(body.position.x + 18.0, top + 2.0, body.size.x - 18.0 - figure - 3.0, height - 5.0)
		_gauge(track, row["share"], row["mark"], color)


func _gauge(track: Rect2, share: float, mark: float, color: Color) -> void:
	if share < 0.0:
		var x := track.position.x
		while x < track.end.x - 2.0:
			draw_line(Vector2(x, track.get_center().y), Vector2(x + 2.0, track.get_center().y), Color(color, 0.6), 1.0)
			x += 5.0
		return
	draw_rect(Rect2(track.position + Vector2(0.5, 0.5), track.size - Vector2.ONE), Color(color, 0.7), false, 1.0)
	draw_rect(Rect2(track.position, Vector2(roundf(track.size.x * clampf(share, 0.0, 1.0)), track.size.y)), color)
	if mark >= 0.0:
		var x := roundf(track.position.x + track.size.x * clampf(mark, 0.0, 1.0)) + 0.5
		draw_line(Vector2(x, track.position.y - 2.0), Vector2(x, track.end.y + 2.0), Color.WHITE, 1.0)


## Rows of a name and a pool's nodes: a cell per node while they fit (kept solid, released an
## amber outline, added green), else the three as lengths of one bar; the count there is last.
func _stack(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := _row_height(body, rows.size())
	var most := 1
	for row in rows:
		most = maxi(most, int(row["keep"]) + int(row["release"]) + int(row["add"]))
	var room := body.size.x - 18.0 - 16.0
	var cell := clampf(floorf(room / most), 0.0, height - 4.0)
	for index in rows.size():
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		_text(row["name"], Vector2(body.position.x, top + height - 3.0), 18.0, ink, TEXT, true)
		_text(row["text"], Vector2(body.position.x, top + height - 3.0), body.size.x, ink, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		var x := body.position.x + 18.0
		var parts := [[int(row["keep"]), ink, true], [int(row["release"]), tone_ink("warn", ink, bound), false], [int(row["add"]), GOOD_INK, true]]
		for part in parts:
			if cell >= 3.0:
				for _node in part[0]:
					var box := Rect2(x, top + 2.0, cell - 1.0, height - 5.0)
					if part[2]:
						draw_rect(box, part[1])
					else:
						draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), part[1], false, 1.0)
					x += cell
			elif part[0] > 0:
				var length := maxf(roundf(room * part[0] / most), 1.0)
				var box := Rect2(x, top + 2.0, length, height - 5.0)
				if part[2]:
					draw_rect(box, part[1])
				else:
					draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), part[1], false, 1.0)
				x += length


## Lines over the plans seen (or steps, for values that hold until the next), from nothing at
## the bottom to the most at the top, with a broken line at the level and the top's figure.
func _plot(body: Rect2, page: Dictionary, ink: Color) -> void:
	var frame := Rect2(body.position + Vector2(0.0, SCALE), body.size - Vector2(0.0, SCALE + 1.0))
	var top := 0.0
	var longest := 2
	for series in page["series"]:
		longest = maxi(longest, series["values"].size())
		for value in series["values"]:
			top = maxf(top, value)
	top = maxf(top, float(page["level"]))
	if top <= 0.0:
		top = 1.0
	draw_line(frame.position, Vector2(frame.position.x, frame.end.y), Color(ink, 0.6), 1.0)
	draw_line(Vector2(frame.position.x, frame.end.y), frame.end, Color(ink, 0.6), 1.0)
	for tick in longest:
		var x := frame.position.x + frame.size.x * tick / (longest - 1)
		draw_line(Vector2(x, frame.end.y), Vector2(x, frame.end.y - 2.0), Color(ink, 0.6), 1.0)
	if float(page["level"]) > 0.0:
		var y := roundf(frame.end.y - frame.size.y * float(page["level"]) / top) + 0.5
		var x := frame.position.x
		while x < frame.end.x:
			draw_line(Vector2(x, y), Vector2(minf(x + 3.0, frame.end.x), y), Color.WHITE, 1.0)
			x += 6.0
	for series in page["series"]:
		var values: Array = series["values"]
		var points := PackedVector2Array()
		for index in values.size():
			var at := Vector2(frame.position.x + frame.size.x * index / (longest - 1), frame.end.y - frame.size.y * float(values[index]) / top)
			if page.get("steps", false) and index > 0:
				points.append(Vector2(at.x, points[points.size() - 1].y))
			points.append(at)
		var color := tone_ink(series["tone"], ink, false)
		if points.size() >= 2:
			draw_polyline(points, color, 1.0)
		if not points.is_empty():
			draw_rect(Rect2(points[points.size() - 1] - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), color)
	draw_line(frame.position, frame.position + Vector2(3.0, 0.0), Color(ink, 0.6), 1.0)
	_text(page["high"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1)
	if page.has("last"):
		_text(page["last"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1, false, HORIZONTAL_ALIGNMENT_RIGHT)


## Columns of figures under a dim head: the first column from the left, the rest to the right,
## each as wide as its widest figure with the room that is left shared out between them; with
## `chips` a square in the type's tone before each row.
func _table(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var head: Array = page["head"]
	var rows: Array = page["rows"]
	var lines := rows.size() + (0 if head.is_empty() else 1)
	var height := minf(floorf(body.size.y / maxi(lines, 4)), 11.0)
	var lead := 7.0 if page.get("chips", false) else 0.0
	var texts := [head] if not head.is_empty() else []
	for row in rows:
		texts.append(row["cells"])
	var rights := column_edges(texts, body.size.x - lead, func(text: String, bold: bool) -> float: return Hud.monospace(bold).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x)
	var y := body.position.y
	if not head.is_empty():
		_cells(head, rights, body.position.x + lead, y + height - 2.0, Color(ink, 0.75))
		y += height
	for row in rows:
		if lead > 0.0:
			var box := Rect2(body.position.x, y + height - 8.0, 5.0, 5.0)
			draw_rect(box, MachineTypes.tone(row.get("type", "")))
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), ink, false, 1.0)
		_cells(row["cells"], rights, body.position.x + lead, y + height - 2.0, tone_ink(row["tone"], ink, bound))
		y += height


## The right edge of every column of `rows` (lists of texts) in `width`: each column as wide
## as its widest text by `measure` (text, bold), the room left over shared out evenly before
## the columns after the first; with no room left the columns keep their order and overlap
## as little as they can.
static func column_edges(rows: Array, width: float, measure: Callable) -> PackedFloat32Array:
	var widths := PackedFloat32Array()
	for row in rows:
		for column in row.size():
			if column >= widths.size():
				widths.append(0.0)
			widths[column] = maxf(widths[column], measure.call(str(row[column]), column == 0))
	var taken := 0.0
	for column_width in widths:
		taken += column_width
	var gap := (width - taken) / maxi(widths.size() - 1, 1)
	var edges := PackedFloat32Array()
	var at := 0.0
	for column in widths.size():
		at += widths[column] + (gap if column > 0 else 0.0)
		edges.append(at)
	return edges


func _cells(cells: Array, rights: PackedFloat32Array, left: float, base: float, color: Color) -> void:
	for column in cells.size():
		if column == 0:
			_text(cells[0], Vector2(left, base), -1.0, color, TEXT, true)
		else:
			var width := Hud.monospace().get_string_size(cells[column], HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x
			_text(cells[column], Vector2(left + rights[column] - width, base), -1.0, color, TEXT)


## A cell per node of the plan: an outline, solid where the node holds work, amber and crossed
## where the plan releases it, green where it was started ahead.
func _grid(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var cells: Array = page["cells"]
	var side := 9.0
	while side > 3.0 and floorf(body.size.x / side) * floorf(body.size.y / side) < cells.size():
		side -= 1.0
	var per_row := maxi(int(floorf(body.size.x / side)), 1)
	for index in cells.size():
		var cell: Dictionary = cells[index]
		var box := Rect2(body.position + Vector2((index % per_row) * side, (index / per_row) * side), Vector2(side - 2.0, side - 2.0))
		if box.end.y > body.end.y + 0.5:
			break
		var color := tone_ink("warn", ink, bound) if cell["state"] == "release" else GOOD_INK if cell["state"] == "ahead" else ink
		if cell["held"]:
			draw_rect(box, color)
		else:
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), color, false, 1.0)
		if cell["state"] == "release":
			draw_line(box.position, box.end, color if not cell["held"] else Color.BLACK, 1.0)


## Spend against seconds: the plan a solid square, the other objective's plan a hollow one, a
## line between the two, and the horizons tried as small crosses (amber for one without a fleet).
func _scatter(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var frame := Rect2(body.position + Vector2(0.0, SCALE), body.size - Vector2(4.0, SCALE + 1.0))
	draw_line(frame.position, Vector2(frame.position.x, frame.end.y), Color(ink, 0.6), 1.0)
	draw_line(Vector2(frame.position.x, frame.end.y), frame.end, Color(ink, 0.6), 1.0)
	var far := maxf(float(page["far"]), 0.001)
	var dear := maxf(float(page["dear"]), 0.001)
	var placed := {}
	for point in page["points"]:
		var at := Vector2(roundf(frame.position.x + (frame.size.x - 3.0) * float(point["x"]) / far), roundf(frame.end.y - (frame.size.y - 3.0) * float(point["y"]) / dear))
		placed[point["kind"]] = at
		match point["kind"]:
			"plan":
				draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), ink)
			"other":
				draw_rect(Rect2(at - Vector2(2.0, 2.0), Vector2(5.0, 5.0)), ink, false, 1.0)
			_:
				var color := ink if point["kind"] == "tried" else tone_ink("warn", ink, bound)
				draw_line(at - Vector2(2.0, 0.0), at + Vector2(3.0, 0.0), color, 1.0)
				draw_line(at - Vector2(0.0, 2.0), at + Vector2(0.0, 3.0), color, 1.0)
	if placed.has("plan") and placed.has("other"):
		draw_line(placed["plan"], placed["other"], Color(ink, 0.5), 1.0)
	_text(page["y"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1)
	_text(page["x"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1, false, HORIZONTAL_ALIGNMENT_RIGHT)


## Rows of a name, a lamp per head (lit: solid; out: an outline) and a figure, under the heads.
func _lamps(body: Rect2, page: Dictionary, ink: Color, _field: Color) -> void:
	var rows: Array = page["rows"]
	var height := minf(floorf(body.size.y / maxi(rows.size() + 1, 4)), 11.0)
	var head: Array = page["head"]
	for index in head.size():
		if index == head.size() - 1:
			_text(head[index], Vector2(body.position.x, body.position.y + height - 2.0), body.size.x, Color(ink, 0.75), TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_text(head[index], Vector2(body.position.x + 20.0 + index * 20.0, body.position.y + height - 2.0), 20.0, Color(ink, 0.75), TEXT)
	for index in rows.size():
		var row: Dictionary = rows[index]
		var top := body.position.y + (index + 1) * height
		_text(row["cells"][0], Vector2(body.position.x, top + height - 2.0), 18.0, ink, TEXT, true)
		for lamp in row["lamps"].size():
			var box := Rect2(body.position.x + 20.0 + lamp * 20.0, top + 2.0, 12.0, height - 4.0)
			if row["lamps"][lamp]:
				draw_rect(box, ink)
			else:
				draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), Color(ink, 0.6), false, 1.0)
		_text(row["cells"][1], Vector2(body.position.x, top + height - 2.0), body.size.x, ink, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)


## The lines as they are, newest first, each wrapped to the screen and in its tone, as many as fit.
func _lines(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var font := Hud.monospace()
	var size_px := TEXT - 1
	var columns := maxi(int(floorf(body.size.x / font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)), 8)
	var y := body.position.y + size_px
	for line in page["lines"]:
		var color := tone_ink(line["tone"] if line["tone"] in ["warn", "bad", "good"] else "", ink, bound)
		var first := true
		for part in fold(str(line["text"]), columns):
			if y > body.end.y + 0.5:
				return
			_text(part, Vector2(body.position.x, y), body.size.x, Color(color, 1.0 if first else 0.8), size_px)
			y += size_px + 1.0
			first = false
		y += 2.0


## `text` in lines of `columns` letters at most, cut at spaces where there are any; runs of
## spaces are one.
static func fold(text: String, columns: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		while word.length() > columns:
			if not line.is_empty():
				lines.append(line)
				line = ""
			lines.append(word.substr(0, columns))
			word = word.substr(columns)
		if line.is_empty():
			line = word
		elif line.length() + 1 + word.length() <= columns:
			line += " " + word
		else:
			lines.append(line)
			line = word
	if not line.is_empty():
		lines.append(line)
	return lines

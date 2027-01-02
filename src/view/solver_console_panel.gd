# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverConsolePanel
extends Control
## The node planner's console at the top right, under the controls' tab: a block of small
## data screens in two rows of four, each one flat colour with a three-letter label. When a
## plan lands every screen cuts to its next page, one screen after the other, builds the page
## in a few hard steps (rows from the top, bars filling, a plot from the left, figures
## counting up), then points at what the plan changed on it: a reticle of hairlines and
## brackets jumps from one changed thing to the next and holds, the thing itself blinking in
## inverse twice, and a small corner mark stays on each. Then the screen stands still until
## the next plan (SolverConsole says which page, what is on it and what changed). The three
## screens of the quantities a plan trades wear their rings' colours. Nothing eases: a page
## is there or the next one is, a flash is one inverse frame span, and a bound screen is
## amber. In a window too small for the block it is a strip of the eight labels in their
## colours (amber and inverse as the screens would be, a label blinking once when its screen
## has a change); on a still screen (`--calm`) the pages show whole at once with the corner
## marks and one reticle, and nothing blinks or steps.

const MARGIN := 10.0
## A screen's size, the gap between two and the bezel round them.
const SCREEN := Vector2(104.0, 74.0)
const GAP := 3.0
const BEZEL := 5.0
const COLUMNS := 4
## A label's chip in the strip.
const CHIP := Vector2(27.0, 12.0)
## The width of the planner's mark at the head of the unlit strip, and what the pointer over
## that strip is told.
const ABSENT_MARK := 14.0
const ABSENT_HINT := "no planner: this system's feed carries no plan"
## The least scale of the window (its pixels per pixel of the HUD's, which lays out 1152 wide
## however small the window is) at which the block shows: under it the screens' figures are
## too small to read and the block gives way to the strip.
const FULL_SCALE := 0.85
const TEXT := 9
const LABEL := 9
const CARD := 27
const ROW := 10.0
## The strip over a plot that holds its scale's figures.
const SCALE := 9.0
## The name column of a row of bars, nodes or lamps.
const NAME := 17.0
## The console's text is the client's face (Iosevka) in its narrow set. Where that set is not
## in use (its files are not there, or `--font-width regular`) the screens still draw their
## text narrowed, glyphs and advances alike, to NARROW of the face's width: the tables are
## laid out for it.
const NARROW := Fonts.NARROW_WIDTH
## A width a test or a shot sets in place of that rule (under 0: the rule).
static var narrow_override := -1.0
static var narrow: float:
	get:
		return narrow_override if narrow_override > 0.0 else 1.0 if Fonts.condensed() else NARROW
## How long the reticle's marks at a screen's edges are on a page of rows and figures.
const EDGE_MARK := 4.0
## The least room between two columns of a table.
const COLUMN_GAP := 6.0
## The room at the left of a line of text on the message screen that is kept free of text: a
## new line's bar stands there, clear of the letters.
const GUTTER := 6.0
## The most the mark of a changed row (a line under its name) is wide.
const MARK_MOST := 16.0
## The grid: the room it leaves at the window's edges, the sheet under it, the columns it may
## have (least, most) and the most its tiles are enlarged.
const GRID_MARGIN := 14.0
const GRID_SHEET := Color(0.01, 0.01, 0.03, 0.93)
const GRID_COLUMNS := [4, 9]
const GRID_ZOOM := 3.0
const INK := Color("d0f0f9")
const DARK := Color(0.035, 0.04, 0.06)
## How strong the ink of the struck-out mark on the unlit strip is, and its labels'.
const ABSENT_INK := 0.55
const ABSENT_LABEL := 0.32
const BEZEL_FILL := Color(0.02, 0.02, 0.06, 0.9)
const BEZEL_EDGE := Color(0.78, 0.74, 1.0, 0.35)
const WARN := Color("c9780a")
const WARN_INK := Color("ffb347")
const GOOD_INK := Color("7dffb0")
const BAD_INK := Color("ff4d5e")
## What stands badly on the performance screen flashes: its red at full strength and at
## BAD_LOW of it by turns, BAD_BEAT seconds each (two flat levels, so the figure is never
## gone); on a still screen it is steady at full strength. `bad_low` is the level of the
## moment, set while that screen is drawn.
const BAD_LOW := 0.5
const BAD_BEAT := 0.3
static var bad_low := false
## The screens' fields: the money's, the time's and the nodes' in their rings' hues (deeper,
## so the pale ink reads on them), the rest in flat colours of their own; the lines on black.
const FIELDS := {"MNY": Color("5f2fc4"), "TIM": Color("0a6f99"), "NOD": Color("ab2376"), "MTH": Color("1a2a78"), "DMD": Color("1c6e3c"), "PRF": Color("0d4f5c"),
	"MSG": Color("06070c"), "TGT": Color("6a1a3c")}

enum {HIDDEN, STRIP, FULL}

## The console of the system in sight and the scene's seconds. On a still screen (Calm.on) a
## plan's pages show at once and nothing flashes.
var console: SolverConsole = null
var clock := 0.0
## Whether the key has the console on (it shows when there is also a plan and room; a system
## whose feed carries no plan shows the unlit strip in its place).
var wanted := true
## Whether what shows is the unlit strip of a system without a plan.
var absent := false
var _mode := HIDDEN
## The window's pixels per pixel of the console's (place): what is drawn in strokes is put on
## the window's own pixels with it (_px, _stroke), so a stroke is crisp at any window size.
var _scale := 1.0
var _screens: Array[Dictionary] = []
var _shown := ""
var _revision := ""
## The screen being drawn: its field, how much of its page is built, the changed thing the
## reticle is on (by its place on the page) and whether it shows in inverse, and where the
## changed things were drawn.
## Where and how large what is drawn now stands (_begin): the block's tiles at their own
## size, the grid's larger.
var _origin := Vector2.ZERO
var _zoom := 1.0
## Whether this panel is the grid (every page of every screen, over the whole window, while
## `open`) instead of the block; and a press of the mouse on either (the block opens the
## grid, the grid closes).
var grid := false
## Seconds between two looks at what the console's screens show now (Refresh): a look makes the
## screens' pages again when the console has anything new and reads every screen's state, which
## is what the console costs in a frame it is not drawn in.
const WATCH := 0.05
## Seconds between two makings of the screens' pages while the console has something new in
## every frame (the target screen follows the scene's reticles step by step): every page of every
## screen is made again each time, the dearest thing the console does. Another console's pages
## are made at once.
const PAGES := 0.15
var _pages := Refresh.new()
var _watch := Refresh.new()
var open := false
signal pressed
var _field := DARK
var _build := 1.0
var _active := ""
var _lit := false
var _spots := {}


func _init() -> void:
	name = "SolverConsole"
	mouse_filter = Control.MOUSE_FILTER_STOP  # a press on the console is the console's, never the view's under it
	visible = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and not absent:
			pressed.emit()  # on the release, so the whole click is the console's: a grid that closed on the press would leave its release to the view under it
		accept_event()


## The block's size and the strip's.
static func full_size() -> Vector2:
	var rows := ceili(float(SolverConsole.LABELS.size()) / COLUMNS)
	return Vector2(COLUMNS * SCREEN.x + (COLUMNS - 1) * GAP + 2.0 * BEZEL, rows * SCREEN.y + (rows - 1) * GAP + 2.0 * BEZEL)


static func strip_size() -> Vector2:
	var count := SolverConsole.LABELS.size()
	return Vector2(count * CHIP.x + (count - 1) * 2.0 + 2.0 * 3.0, CHIP.y + 2.0 * 3.0)


## The strip of a system whose feed carries no plan: the planner's mark struck out, then the
## eight labels unlit.
static func absent_size() -> Vector2:
	return strip_size() + Vector2(ABSENT_MARK + 2.0, 0.0)


## Whether the unlit strip shows: the console is on, there is a system with a feed in sight,
## its feed carries no plan, and there is `room` for the strip.
static func absent_for(room: float, on: bool, system: bool, known: bool) -> bool:
	return on and system and not known and room >= absent_size().x + 2.0 * MARGIN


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
	if not is_equal_approx(scale, _scale):
		_scale = maxf(scale, 0.01)
		_shown = ""
	if grid:
		_mode = FULL if open and wanted and console != null and console.solver != null else HIDDEN
		visible = _mode != HIDDEN
		if not visible:
			return
		position = Vector2.ZERO
		size = window
		if not _watch.due([console.get_instance_id(), _mode, size, _shown == ""], Time.get_ticks_msec() / 1000.0, WATCH):
			return
		var sheet := "%d|%d" % [console.get_instance_id(), console.revision]
		if sheet != _revision and _pages.due(console.get_instance_id(), Time.get_ticks_msec() / 1000.0, PAGES):
			_revision = sheet
			_screens = console.screens()
		var drawn := "%s|%s|%s|%s" % [_revision, window, flashing_low(), debug_line()]
		if drawn != _shown:
			_shown = drawn
			queue_redraw()
		return
	var known := console != null and console.solver != null
	var was_absent := absent
	absent = absent_for(window.x - right_inset - left_inset, wanted, console != null, known)
	if absent != was_absent:
		_shown = ""
		tooltip_text = ABSENT_HINT if absent else ""
	if absent:
		# no plan in this system's feed: the labels stand unlit under the planner's struck-out
		# mark, so a console that is on never just goes missing from one system to the next
		_mode = STRIP
		visible = true
		position = (Vector2(window.x - right_inset - MARGIN - absent_size().x, top) * _scale).round() / _scale
		size = absent_size()
		var unlit := "absent|%s|%s" % [position, size]
		if unlit != _shown:
			_shown = unlit
			_revision = ""
			queue_redraw()
		return
	_mode = mode_for(scale, window.x - right_inset - left_inset, wanted, known)
	if _mode == FULL and right_inset > 0.0:
		_mode = STRIP  # beside an open controls panel the block would stand over the middle of the view
	visible = _mode != HIDDEN
	if not visible:
		return
	var extent := full_size() if _mode == FULL else strip_size()
	position = (Vector2(window.x - right_inset - MARGIN - extent.x, top) * _scale).round() / _scale  # the block starts on a pixel of the window
	size = extent
	# what the block shows moves in steps (a page cuts in, a row is marked, a chip blinks, the
	# target screen follows the scene's reticles): the steps are looked for WATCH apart, and at
	# once for another console, size or place
	if not _watch.due([console.get_instance_id(), _mode, position, size, _shown == ""], Time.get_ticks_msec() / 1000.0, WATCH):
		return
	var revision := "%d|%d" % [console.get_instance_id(), console.revision]
	if revision != _revision and _pages.due(console.get_instance_id(), Time.get_ticks_msec() / 1000.0, PAGES):
		_revision = revision
		_screens = console.screens()
	var shown := "%s|%s" % [_revision, debug_line()]
	for label in console.flashes:
		shown += "|%s" % console.flashing(label, clock)
	shown += "|%s" % flashing_low()
	if shown != _shown:
		_shown = shown
		queue_redraw()


## The seconds since the screen at `index` cut to its page of the newest plan (negative
## before its turn; long past on a still screen).
func local(index: int) -> float:
	return 1.0e6 if Calm.on else clock - console.landed - index * SolverConsole.STAGGER


## What the screen at `index` shows now: {page (-1 without one), build, changed (the changed
## things on the page by their places), pointer (which of them the reticle is on, -1 none),
## lit (whether that one shows in inverse), marked (how many of them wear their corner mark)}.
func state(index: int) -> Dictionary:
	var screen := _screens[index]
	var pages: Array = screen["pages"]
	var none: Array[String] = []
	if pages.is_empty():
		return {"page": -1, "build": 1.0, "changed": none, "pointer": -1, "lit": false, "marked": 0}
	if screen["label"] == "TGT":
		return {"page": pages.size() - 1, "build": 1.0, "changed": none, "pointer": -1, "lit": false, "marked": 0}  # it follows the scene's reticles
	var at := local(index)
	var page := console.page_of(index, screen["label"], pages.size(), clock - console.landed, Calm.on)
	var changed: Array[String] = SolverConsole.highlights(pages[page], console.changed) if at >= 0.0 else none
	var count := mini(changed.size(), SolverConsole.POINTS)
	if Calm.on:
		return {"page": page, "build": 1.0, "changed": changed, "pointer": 0 if count > 0 else -1, "lit": false, "marked": changed.size()}
	var pointer := SolverConsole.pointer_at(at, count)
	var over := at >= SolverConsole.BUILD_STEPS * SolverConsole.BUILD_STEP + count * SolverConsole.POINT_SECS
	return {"page": page, "build": SolverConsole.build_share(at), "changed": changed, "pointer": pointer, "lit": pointer >= 0 and SolverConsole.blink_on(at),
		"marked": changed.size() if over else maxi(pointer, 0)}


## One line for a test or a shot: the mode and each screen's page, with what moves on it
## (`b<quarters built>` while it builds, `><thing>` the reticle's, `*` in inverse).
func debug_line() -> String:
	var out := "mode=%d" % _mode
	if console == null:
		return out
	for index in _screens.size():
		var now := state(index)
		out += " %s:%s" % [_screens[index]["label"], "-" if now["page"] < 0 else str(now["page"])]
		if now["build"] < 1.0:
			out += "b%d" % roundi(now["build"] * SolverConsole.BUILD_STEPS)
		if now["pointer"] >= 0:
			out += ">%s%s" % [now["changed"][now["pointer"]], "*" if now["lit"] else ""]
		elif _mode == STRIP and not now["changed"].is_empty() and _chip_blinks(index):
			out += "*"
		elif now["marked"] > 0:
			out += "+%d" % now["marked"]
	return out


## Whether what stands badly on the performance screen is at its low level at this moment:
## every other BAD_BEAT by the scene's clock; never on a still screen.
func flashing_low() -> bool:
	return not Calm.on and console != null and console.performance_bad and int(floorf(clock / BAD_BEAT)) % 2 == 1


## Whether the strip's label of the screen at `index` is in its one blink.
func _chip_blinks(index: int) -> bool:
	return not Calm.on and local(index) >= 0.0 and local(index) < SolverConsole.BLINK * 2.0


func _draw() -> void:
	if console == null or _mode == HIDDEN:
		return
	if grid:
		_draw_grid()
		return
	if absent:
		_draw_absent()
		return
	draw_rect(Rect2(Vector2.ZERO, size), BEZEL_FILL)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), BEZEL_EDGE, false, 1.0)
	for index in _screens.size():
		var screen := _screens[index]
		var label: String = screen["label"]
		var now := state(index)
		var flash := not Calm.on and console.flashing(label, clock)
		if _mode != STRIP:
			_tile(Rect2(Vector2(BEZEL + (index % COLUMNS) * (SCREEN.x + GAP), BEZEL + (index / COLUMNS) * (SCREEN.y + GAP)), SCREEN), index, now, flash)
			continue
		var field: Color = DARK if screen["state"] == "dark" else WARN if screen["state"] == "warn" else FIELDS[label]
		var ink := INK
		if _mode == STRIP:
			if flash or (not now["changed"].is_empty() and _chip_blinks(index)):
				ink = field
				field = INK
			elif label == "PRF" and console.performance_bad and not flashing_low():
				field = BAD_INK  # the strip's label of the performance screen is red, flashing, while a measure stands badly
			var chip := Rect2(Vector2(3.0 + index * (CHIP.x + 2.0), 3.0), CHIP)
			draw_rect(chip, field)
			_text(label, chip.position + Vector2(0.0, 9.5), chip.size.x, Color(ink, 0.35 if screen["state"] == "dark" else 1.0), LABEL, true, HORIZONTAL_ALIGNMENT_CENTER)
			if not now["changed"].is_empty():
				_mark(Rect2(chip.position + Vector2(3.0, 0.0), chip.size - Vector2(6.0, 2.0)), ink, MARK_MOST)
			continue


## The unlit strip: the planner's hexagon with a stroke through it, then every label dim on
## a dark chip, as a screen without a page is.
func _draw_absent() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BEZEL_FILL)
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), Color(BEZEL_EDGE, BEZEL_EDGE.a * 0.6), false, 1.0)
	var ink := Color(INK, ABSENT_INK)
	var centre := Vector2(3.0 + ABSENT_MARK / 2.0, size.y / 2.0)
	var corners := absent_mark(centre, CHIP.y / 2.0 - 0.5)
	draw_polyline(corners, ink, stroke())
	draw_line(_px(centre + Vector2(-CHIP.y / 2.0 - 0.5, CHIP.y / 2.0)), _px(centre + Vector2(CHIP.y / 2.0 + 0.5, -CHIP.y / 2.0)), ink, stroke())
	var labels := SolverConsole.LABELS
	for index in labels.size():
		var chip := Rect2(Vector2(3.0 + ABSENT_MARK + 2.0 + index * (CHIP.x + 2.0), 3.0), CHIP)
		draw_rect(chip, DARK)
		_text(labels[index], chip.position + Vector2(0.0, 9.5), chip.size.x, Color(INK, ABSENT_LABEL), LABEL, true, HORIZONTAL_ALIGNMENT_CENTER)


## The planner's hexagon round `centre`, flat sides left and right, closed.
static func absent_mark(centre: Vector2, radius: float) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for corner in 7:
		corners.append(centre + Vector2.from_angle(TAU * corner / 6.0 + TAU / 12.0) * radius)
	return corners


## One screen in `rect`: the page and the moment `now` says (state), in inverse while `flash`.
func _tile(rect: Rect2, index: int, now: Dictionary, flash: bool) -> void:
	var screen := _screens[index]
	var label: String = screen["label"]
	var field: Color = DARK if screen["state"] == "dark" else WARN if screen["state"] == "warn" else FIELDS[label]
	var ink := INK
	if flash:
		ink = field
		field = INK
	draw_rect(rect, field)
	if screen["state"] == "dark":
		_text(label, rect.position + Vector2(3.0, ROW), rect.size.x, Color(INK, 0.22), LABEL, true)
		return
	_field = field
	_build = now["build"]
	_active = now["changed"][now["pointer"]] if now["pointer"] >= 0 else ""
	_lit = now["lit"]
	_spots = {}
	bad_low = label == "PRF" and flashing_low()
	_page(rect, label, screen["pages"][now["page"]], ink, field, screen["state"] == "warn" and not flash)
	bad_low = false
	for place_index in mini(now["marked"], now["changed"].size()):
		if _spots.has(now["changed"][place_index]) and not str(now["changed"][place_index]).begins_with("l"):  # a new line's mark is its bar
			_mark(_spots[now["changed"][place_index]], ink, mark_most(now["changed"][place_index]))
	if _spots.has(_active):
		_reticle(rect, _spots[_active], ink, screen["pages"][now["page"]]["kind"] in ["plot", "scatter", "grid"])


## Every page of every screen, in the screens' order: [{screen (its place among the screens),
## page (-1 for a dark screen's one tile)}]: what the grid shows.
func grid_tiles() -> Array[Dictionary]:
	var tiles: Array[Dictionary] = []
	for index in _screens.size():
		var pages: Array = _screens[index]["pages"]
		if pages.is_empty():
			tiles.append({"screen": index, "page": -1})
		for page in pages.size():
			tiles.append({"screen": index, "page": page})
	return tiles


## How `count` tiles stand in `area`: {columns, rows, zoom, origin}: the number of columns
## (GRID_COLUMNS: least to most) at which the tiles are largest, a tile SCREEN and GAP times
## `zoom`, the grid in the middle of `area`; the tiles are never drawn larger than GRID_ZOOM.
static func grid_layout(count: int, area: Rect2) -> Dictionary:
	var best := {"columns": 1, "rows": maxi(count, 1), "zoom": 0.0, "origin": area.position}
	var cell := SCREEN + Vector2(GAP, GAP)
	for columns in range(GRID_COLUMNS[0], GRID_COLUMNS[1] + 1):
		var rows := ceili(float(maxi(count, 1)) / columns)
		var zoom := minf(minf((area.size.x + GAP) / (columns * cell.x), (area.size.y + GAP) / (rows * cell.y)), GRID_ZOOM)
		if zoom > best["zoom"] + 0.001:
			best = {"columns": columns, "rows": rows, "zoom": zoom, "origin": area.position}
	var extent := Vector2(best["columns"] * cell.x - GAP, best["rows"] * cell.y - GAP) * float(best["zoom"])
	best["origin"] = (area.position + (area.size - extent) * 0.5).round()
	return best


## The grid: a dark sheet over the whole window with every page of every screen on it
## (grid_tiles), each drawn whole and larger (grid_layout), live: the same pages the block
## cuts between, with their figures as they are now, the changed things underlined, what
## stands badly flashing as on the block (not on a still screen), the node under the reticle
## following the scene. The page each screen shows on the block at this moment wears a frame.
func _draw_grid() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GRID_SHEET)
	var tiles := grid_tiles()
	var layout := grid_layout(tiles.size(), Rect2(Vector2(GRID_MARGIN, GRID_MARGIN), size - Vector2(GRID_MARGIN, GRID_MARGIN) * 2.0))
	var cell := (SCREEN + Vector2(GAP, GAP)) * float(layout["zoom"])
	for place in tiles.size():
		var tile := tiles[place]
		var index: int = tile["screen"]
		var at: Vector2 = layout["origin"] + Vector2((place % int(layout["columns"])) * cell.x, (place / int(layout["columns"])) * cell.y)
		var showing := state(index)
		var pages: Array = _screens[index]["pages"]
		var none: Array[String] = []
		var changed: Array[String] = SolverConsole.highlights(pages[tile["page"]], console.changed) if tile["page"] >= 0 else none
		_begin(at, layout["zoom"])
		_tile(Rect2(Vector2.ZERO, SCREEN), index, {"page": tile["page"], "build": 1.0, "changed": changed, "pointer": -1, "lit": false, "marked": changed.size()}, false)
		if tile["page"] >= 0 and tile["page"] == showing["page"]:
			draw_rect(Rect2(Vector2(-1.5, -1.5), SCREEN + Vector2(3.0, 3.0)), INK, false, 1.0)
		_begin(Vector2.ZERO, 1.0)


## Sets where and how large what follows is drawn: `origin` in the panel, everything `zoom`
## times its size (strokes and boxes by the canvas, text by its own size: _text).
func _begin(origin: Vector2, zoom: float) -> void:
	_origin = origin
	_zoom = zoom
	draw_set_transform(origin, 0.0, Vector2(zoom, zoom))


## Notes where the thing at `place` of the page was drawn, and answers the colour to draw it
## in: `color`, or, while the reticle is on it and it blinks, the screen's field over a block
## of `color` (the thing in inverse).
func _spot(place: String, box: Rect2, color: Color) -> Color:
	_spots[place] = box
	if place == _active and _lit:
		draw_rect(box.grow(1.0), color)
		return _field
	return color


## Where the mark of a changed thing stands: a line under the thing, a stroke high (`unit`)
## and a stroke's clear below it, as wide as the thing's own bounds (`box`: a figure's
## measured width, a cell's, a point's) whatever they are, so the line under a figure runs
## from its first glyph to its last in any face: an underline of the figure itself, so it
## cannot be taken for a stray mark beside it and lines up with its column. Only a whole
## row's (`most`: mark_most) is cut short: it is drawn under the row's name.
static func mark_box(box: Rect2, unit: float, most: float = INF) -> Rect2:
	return Rect2(Vector2(box.position.x, box.end.y + unit), Vector2(minf(box.size.x, most), unit))


## The most the mark of the thing at `place` of a page is wide: MARK_MOST for a whole row
## (`r<row>`: its bounds are the screen's width), nothing for a thing with bounds of its own.
static func mark_most(place: String) -> float:
	return MARK_MOST if place.begins_with("r") and not place.contains("c") else INF


## The mark of a changed thing (mark_box), in the ink the thing is written in.
func _mark(box: Rect2, color: Color, most: float = INF) -> void:
	draw_rect(mark_drawn(box, most), color)


## The mark under `box` as it is drawn: both its ends put on the window's pixels (_px), where
## the edges of the thing over it fall, so the line is exactly as wide as the thing looks,
## starts where it starts and stands one stroke under it.
func mark_drawn(box: Rect2, most: float = INF) -> Rect2:
	var at := mark_box(box, stroke(), most)
	var from := _px(at.position)
	return Rect2(from, Vector2(_px(at.end).x - from.x, at.size.y))


## The reticle on `box` inside the screen `rect`: a bracket at each of the box's corners and
## hairlines that cross at the box, open round it: across the whole screen under its title
## on a drawing (`full`), and as short marks at the screen's four edges on a page of rows and
## figures, where a line across would strike the figures out.
func _reticle(rect: Rect2, box: Rect2, color: Color, full: bool) -> void:
	var around := box.grow(2.0)
	var middle := Vector2(roundf(box.get_center().x) + 0.5, roundf(box.get_center().y) + 0.5)
	var top := rect.position.y + ROW + 5.0
	var hair := Color(color, 0.75)
	var reach := 1.0e6 if full else EDGE_MARK
	if around.position.x > rect.position.x + 2.0:
		draw_line(Vector2(rect.position.x, middle.y), Vector2(minf(around.position.x - 1.0, rect.position.x + reach), middle.y), hair if full else color, 1.0)
	if around.end.x < rect.end.x - 2.0:
		draw_line(Vector2(maxf(around.end.x + 1.0, rect.end.x - reach), middle.y), Vector2(rect.end.x, middle.y), hair if full else color, 1.0)
	if around.position.y > top + 1.0:
		draw_line(Vector2(middle.x, top), Vector2(middle.x, minf(around.position.y - 1.0, top + reach)), hair if full else color, 1.0)
	if around.end.y < rect.end.y - 2.0:
		draw_line(Vector2(middle.x, maxf(around.end.y + 1.0, rect.end.y - reach)), Vector2(middle.x, rect.end.y), hair if full else color, 1.0)
	_brackets(around, color, clampf(roundf(minf(around.size.x, around.size.y) * 0.35), 2.0, 4.0) * stroke())


## How many of `count` things show while the page is built to its share: at least one.
func _built(count: int) -> int:
	return count if _build >= 1.0 else clampi(ceili(count * _build), mini(count, 1), count)


## The ink of a row in `tone` on a screen whose field is amber (`bound`) or not.
static func tone_ink(tone: String, ink: Color, bound: bool) -> Color:
	match tone:
		"warn":
			return Color(0.1, 0.05, 0.0) if bound else WARN_INK
		"bad":
			return Color(BAD_INK, BAD_LOW) if bad_low else BAD_INK
		"good":
			return GOOD_INK
		"dim":
			return Color(ink, 0.55)
	return ink


## Text in the console's narrow set of the face (NARROW): drawn narrower than the face is cut,
## glyphs and advances alike, in `width` of the screen's own pixels.
func _text(text: String, at: Vector2, width: float, color: Color, font_size: int = TEXT, bold: bool = false, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var drawn := maxi(roundi(font_size * _zoom), 1)  # larger text is set larger, not stretched: it stays sharp
	var fit := font_size * _zoom / drawn
	draw_set_transform(_origin + Vector2(at.x, 0.0) * _zoom, 0.0, Vector2(narrow * fit, fit))
	draw_string(Hud.monospace(heavy(bold, font_size)), Vector2(0.0, at.y * _zoom / fit), text, align, width * _zoom / (narrow * fit) if width > 0.0 else -1.0, drawn, color)
	draw_set_transform(_origin, 0.0, Vector2(_zoom, _zoom))


## How wide `text` is as _text draws it.
static func wide(text: String, font_size: int = TEXT, bold: bool = false) -> float:
	return Hud.monospace(heavy(bold, font_size)).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * narrow


## Whether a text asked for in bold is drawn bold: always in the console's own face; in a face
## of the operator's own only from HEAVY_FROM up (a condensed bold closes up at the screens'
## small sizes: its W reads as two strokes), so the small names are drawn in the regular there.
const HEAVY_FROM := 12
static func heavy(bold: bool, font_size: int) -> bool:
	return bold and (font_size >= HEAVY_FROM or Fonts.face_used() == "iosevka")


## `text` cut to `width` with an ellipsis when it is wider (by `measure`: a text's width);
## nothing when not even a letter and the ellipsis fit.
static func clip(text: String, width: float, measure: Callable) -> String:
	if measure.call(text) <= width + 0.01:
		return text
	var kept := text.length() - 1
	while kept > 0 and measure.call(text.substr(0, kept) + "…") > width:
		kept -= 1
	return text.substr(0, kept) + "…" if kept > 0 else ""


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
			_lamps(body, page, ink)
		"lines":
			_lines(body, page, ink, bound)
		"target":
			_target(body, page, ink, bound)
		"signed":
			_signed(body, page, ink, bound)
		"shares":
			_shares(body, page, ink, bound)


## The label card: the label large, spaced to the screen's width, just under the middle, and
## the screen's one figure small above it, a little to the left.
func _card(rect: Rect2, label: String, page: Dictionary, ink: Color) -> void:
	var glyph := wide("M", CARD, true)
	var step := (rect.size.x - 16.0 - glyph) / maxf(label.length() - 1, 1.0)
	var base := rect.position.y + rect.size.y * 0.5 + CARD * 0.55
	for index in _built(label.length()):
		_text(label[index], Vector2(rect.position.x + 8.0 + index * step, base), -1.0, ink, CARD, true)
	if not str(page["figure"]).is_empty():
		_text(SolverConsole.counted(page["figure"], _build), Vector2(rect.position.x + 5.0, base - CARD - 1.0), rect.size.x - 8.0, tone_ink(page.get("tone", ""), ink, false), TEXT, page.has("tone"))


static func _row_height(body: Rect2, rows: int) -> float:
	return floorf(minf(body.size.y / maxi(rows, 3), 14.0))


## Rows of a name, a bar and a figure: the bar an outline filled to its share with a stroke
## across it at the mark; broken without a reading.
func _bars(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := _row_height(body, rows.size())
	var figure := 0.0
	for row in rows:
		figure = maxf(figure, wide(row["text"]))
	for index in rows.size():
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		var color := _spot("r%d" % index, Rect2(body.position.x, top + 1.0, body.size.x, height - 3.0), tone_ink(row["tone"], ink, bound))
		_text(row["name"], Vector2(body.position.x, top + height - 3.0), NAME, color, TEXT, true)
		_text(SolverConsole.counted(row["text"], _build), Vector2(body.position.x, top + height - 3.0), body.size.x, color, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		var track := Rect2(body.position.x + NAME, top + 2.0, body.size.x - NAME - figure - 3.0, height - 5.0)
		_gauge(track, row["share"] * _build if row["share"] >= 0.0 else -1.0, row["mark"] if _build >= 1.0 else -1.0, color, color == _field)
		if float(row.get("limit", -1.0)) >= 0.0:  # where the measure's limit is on the band: a stroke under and over it
			var at := _px(Vector2(track.position.x + track.size.x * float(row["limit"]), track.position.y - 2.0))
			draw_rect(Rect2(at, Vector2(stroke(), 2.0)), ink)
			draw_rect(Rect2(Vector2(at.x, _px(Vector2(0.0, track.end.y)).y), Vector2(stroke(), 2.0)), ink)


func _gauge(track: Rect2, share: float, mark: float, color: Color, inverse: bool = false) -> void:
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
		draw_line(Vector2(x, track.position.y - 2.0), Vector2(x, track.end.y + 2.0), color if inverse else Color.WHITE, 1.0)


## Rows of a name and a pool's nodes: a cell per node while they fit (kept solid, released an
## amber outline, added green), else the three as lengths of one bar; the count there is last.
func _stack(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := _row_height(body, rows.size())
	var most := 1
	for row in rows:
		most = maxi(most, int(row["keep"]) + int(row["release"]) + int(row["add"]))
	var room := body.size.x - NAME - 16.0
	var cell := clampf(floorf(room / most), 0.0, height - 4.0)
	for index in rows.size():
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		var color := _spot("r%d" % index, Rect2(body.position.x, top + 1.0, body.size.x, height - 3.0), ink)
		var inverse := color != ink
		_text(row["name"], Vector2(body.position.x, top + height - 3.0), NAME, color, TEXT, true)
		_text(row["text"], Vector2(body.position.x, top + height - 3.0), body.size.x, color, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		var x := body.position.x + NAME
		var parts := [[int(row["keep"]), color, true], [int(row["release"]), color if inverse else tone_ink("warn", ink, bound), false], [int(row["add"]), Color("0a7a3c") if inverse else GOOD_INK, true]]
		var left := _built(int(row["keep"]) + int(row["release"]) + int(row["add"]))
		for part in parts:
			var count := mini(part[0], left)
			left -= count
			if cell >= 3.0:
				for _node in count:
					_box(Rect2(x, top + 2.0, cell - 1.0, height - 5.0), part[1], part[2])
					x += cell
			elif count > 0:
				var length := maxf(roundf(room * count / most), 1.0)
				_box(Rect2(x, top + 2.0, length, height - 5.0), part[1], part[2])
				x += length


func _box(box: Rect2, color: Color, solid: bool) -> void:
	if solid:
		draw_rect(box, color)
	else:
		draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), color, false, 1.0)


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
	for tick in _built(longest):
		var x := frame.position.x + frame.size.x * tick / (longest - 1)
		draw_line(Vector2(x, frame.end.y), Vector2(x, frame.end.y - 2.0), Color(ink, 0.6), 1.0)
	if float(page["level"]) > 0.0:
		var y := roundf(frame.end.y - frame.size.y * float(page["level"]) / top) + 0.5
		var x := frame.position.x
		while x < frame.position.x + frame.size.x * _build:
			draw_line(Vector2(x, y), Vector2(minf(x + 3.0, frame.end.x), y), Color.WHITE, 1.0)
			x += 6.0
	var newest := Vector2.ZERO
	for series in page["series"]:
		var values: Array = series["values"]
		var points := PackedVector2Array()
		for index in _built(values.size()):
			var at := Vector2(frame.position.x + frame.size.x * index / (longest - 1), frame.end.y - frame.size.y * float(values[index]) / top)
			if page.get("steps", false) and index > 0:
				points.append(Vector2(at.x, points[points.size() - 1].y))
			points.append(at)
		var color := tone_ink(series["tone"], ink, false)
		if points.size() >= 2:
			draw_polyline(points, color, 1.0)
		if not points.is_empty():
			draw_rect(Rect2(points[points.size() - 1] - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), color)
			newest = points[points.size() - 1]
	if _build >= 1.0:
		var dot := _spot("pt", Rect2(newest - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), ink)
		if dot != ink:
			draw_rect(Rect2(newest - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), dot)
	draw_line(frame.position, frame.position + Vector2(3.0, 0.0), Color(ink, 0.6), 1.0)
	_text(page["high"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1)
	if page.has("last"):
		_text(SolverConsole.counted(page["last"], _build), Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1, false, HORIZONTAL_ALIGNMENT_RIGHT)


## Columns of figures under a dim head: the columns after the first stand at the right, each
## as wide as its widest figure and COLUMN_GAP apart (column_places), the head over the same
## columns; the first column, the names, has the room that is left and a name longer than
## that is cut with an ellipsis, so a name never reaches a figure; with `chips` a square in
## the type's tone before each row.
func _table(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var head: Array = page["head"]
	var rows: Array = page["rows"]
	var lines := rows.size() + (0 if head.is_empty() else 1)
	var height := minf(floorf(body.size.y / maxi(lines, 4)), 11.0)
	var lead := 7.0 if page.get("chips", false) else 0.0
	var texts := [head] if not head.is_empty() else []
	for row in rows:
		texts.append(row["cells"])
	var layout := column_places(texts, body.size.x - lead, func(text: String) -> float: return wide(text), COLUMN_GAP, func(text: String) -> float: return wide(text, TEXT, true))
	var y := body.position.y
	if not head.is_empty():
		_cells(head, layout, body.position.x + lead, y, height, Color(ink, 0.75), -1)
		y += height
	for index in _built(rows.size()):
		var row: Dictionary = rows[index]
		if lead > 0.0:
			var box := Rect2(body.position.x, y + height - 8.0, 5.0, 5.0)
			draw_rect(box, MachineTypes.tone(row.get("type", "")))
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), ink, false, 1.0)
		_cells(row["cells"], layout, body.position.x + lead, y, height, tone_ink(row["tone"], ink, bound), index)
		y += height


## Where the columns of `rows` (lists of texts) stand in `width`: {rights, name}. `rights[c]`
## is the right edge of column c from 1 on: the last at `width`, each one before it `gap` and
## the next column's widest text (by `measure`) further left, so two columns never touch
## whatever their figures; when the names are short the columns spread out evenly instead of
## crowding at the right (the names are measured by `name_measure`, when there is one: they
## are set bold). `name` is the width the first column has: what is left before the
## second column's widest text, less `gap` (0 when the figures alone fill the width).
static func column_places(rows: Array, width: float, measure: Callable, gap: float, name_measure: Callable = Callable()) -> Dictionary:
	var widths := PackedFloat32Array()
	for row in rows:
		for column in row.size():
			if column >= widths.size():
				widths.append(0.0)
			widths[column] = maxf(widths[column], (name_measure if column == 0 and name_measure.is_valid() else measure).call(str(row[column])))
	var rights := PackedFloat32Array()
	rights.resize(widths.size())
	if widths.is_empty():
		return {"rights": rights, "name": width}
	var figures := 0.0
	for column in range(1, widths.size()):
		figures += widths[column] + gap
	var spare := maxf(width - figures - widths[0], 0.0) / maxi(widths.size() - 1, 1)
	var at := width
	for column in range(widths.size() - 1, 0, -1):
		rights[column] = at
		at -= widths[column] + gap + spare
	rights[0] = maxf(width - figures - spare * (widths.size() - 1), 0.0)
	return {"rights": rights, "name": rights[0]}


## A table's row at `top` (`row` its place among the rows, -1 for the head): a figure counts
## up while the page builds and is a thing the reticle may be on.
func _cells(cells: Array, layout: Dictionary, left: float, top: float, height: float, color: Color, row: int) -> void:
	var rights: PackedFloat32Array = layout["rights"]
	var base := top + height - 2.0
	for column in cells.size():
		if column == 0:
			_text(clip(cells[0], layout["name"], func(text: String) -> float: return wide(text, TEXT, true)), Vector2(left, base), -1.0, color, TEXT, true)
			continue
		var text: String = SolverConsole.counted(cells[column], _build) if row >= 0 else str(cells[column])
		var ink := color
		if row >= 0:
			var full := wide(cells[column])
			ink = _spot("r%dc%d" % [row, column], Rect2(left + rights[column] - full, top + 1.0, full, height - 2.0), color)
		_text(text, Vector2(left + rights[column] - wide(text), base), -1.0, ink, TEXT)


## A cell per node of the plan: an outline, solid where the node holds work, amber and crossed
## where the plan releases it, green where it was started ahead.
func _grid(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var cells: Array = page["cells"]
	var side := 11.0
	while side > 4.0 and floorf(body.size.x / side) * floorf(body.size.y / side) < cells.size():
		side -= 1.0
	var per_row := maxi(int(floorf(body.size.x / side)), 1)
	for index in _built(cells.size()):
		var cell: Dictionary = cells[index]
		var box := Rect2(body.position + Vector2(1.0, 1.0) + Vector2((index % per_row) * side, (index / per_row) * side), Vector2(side - 3.0, side - 3.0))
		if box.end.y > body.end.y + 0.5:
			break
		var color := tone_ink("warn", ink, bound) if cell["state"] == "release" else GOOD_INK if cell["state"] == "ahead" else ink
		_spots["g%d" % index] = box
		if "g%d" % index == _active and _lit:
			draw_rect(box.grow(1.5), ink)
			color = _field
		_box(box, color, cell["held"])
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
	var points: Array = page["points"]
	for index in _built(points.size()):
		var point: Dictionary = points[index]
		var at := Vector2(roundf(frame.position.x + (frame.size.x - 3.0) * float(point["x"]) / far), roundf(frame.end.y - (frame.size.y - 3.0) * float(point["y"]) / dear))
		placed[point["kind"]] = at
		_spots["p%d" % index] = Rect2(at - Vector2(3.0, 3.0), Vector2(7.0, 7.0))
		var lit := "p%d" % index == _active and _lit
		match point["kind"]:
			"plan":
				draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), ink)
				if lit:
					draw_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), _field)
			"other":
				draw_rect(Rect2(at - Vector2(2.0, 2.0), Vector2(5.0, 5.0)), ink, false, 1.0)
				if lit:
					draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), ink)
			_:
				var color := ink if point["kind"] == "tried" else tone_ink("warn", ink, bound)
				draw_line(at - Vector2(2.0, 0.0), at + Vector2(3.0, 0.0), color, 1.0)
				draw_line(at - Vector2(0.0, 2.0), at + Vector2(0.0, 3.0), color, 1.0)
	if placed.has("plan") and placed.has("other"):
		draw_line(placed["plan"], placed["other"], Color(ink, 0.5), 1.0)
	_text(page["y"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1)
	_text(page["x"], Vector2(body.position.x, body.position.y + TEXT - 3.0), body.size.x, ink, TEXT - 1, false, HORIZONTAL_ALIGNMENT_RIGHT)


## Rows of a name, a lamp per head (lit: solid; out: an outline) and a figure, under the heads.
func _lamps(body: Rect2, page: Dictionary, ink: Color) -> void:
	var rows: Array = page["rows"]
	var height := minf(floorf(body.size.y / maxi(rows.size() + 1, 4)), 11.0)
	var head: Array = page["head"]
	for index in head.size():
		if index == head.size() - 1:
			_text(head[index], Vector2(body.position.x, body.position.y + height - 2.0), body.size.x, Color(ink, 0.75), TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_text(head[index], Vector2(body.position.x + NAME + 3.0 + index * 22.0, body.position.y + height - 2.0), 22.0, Color(ink, 0.75), TEXT)
	for index in _built(rows.size()):
		var row: Dictionary = rows[index]
		var top := body.position.y + (index + 1) * height
		var color := _spot("r%d" % index, Rect2(body.position.x, top + 1.0, body.size.x, height - 2.0), ink)
		_text(row["cells"][0], Vector2(body.position.x, top + height - 2.0), NAME, color, TEXT, true)
		for lamp in row["lamps"].size():
			_box(Rect2(body.position.x + NAME + 3.0 + lamp * 22.0, top + 2.0, 13.0, height - 4.0), color if row["lamps"][lamp] else Color(color, 0.6), row["lamps"][lamp])
		_text(row["cells"][1], Vector2(body.position.x, top + height - 2.0), body.size.x, color, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)


## Rows of a name and a bar from a middle line: to the right what a pool had too many of (in
## the screen's ink: idle nodes are not a fault by themselves), to the left what it was short
## of (red), with the two counts at the row's ends;
## both of the most any row has.
func _signed(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := _row_height(body, rows.size())
	var most := 1
	for row in rows:
		most = maxi(most, maxi(int(row["over"]), int(row["under"])))
	var figure := wide("000")
	var left := body.position.x + NAME + figure + 2.0
	var right := body.end.x - figure - 2.0
	var middle := _px(Vector2((left + right) * 0.5, 0.0)).x
	var half := (right - left) * 0.5 - 1.0
	draw_rect(Rect2(middle, body.position.y, stroke(), height * rows.size() - 2.0), ink)
	for index in _built(rows.size()):
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		_text(row["name"], Vector2(body.position.x, top + height - 3.0), NAME, ink, TEXT, true)
		var under := int(row["under"])
		var over := int(row["over"])
		if under > 0:
			var length := maxf(roundf(half * under / most * _build), 1.0)
			draw_rect(Rect2(middle - length, top + 2.0, length, height - 5.0), tone_ink("bad", ink, bound))
		if over > 0:
			var length := maxf(roundf(half * over / most * _build), 1.0)
			draw_rect(Rect2(middle + stroke(), top + 2.0, length, height - 5.0), ink)
		_text("%d" % under, Vector2(body.position.x + NAME, top + height - 3.0), figure, tone_ink("bad", ink, bound) if under > 0 else Color(ink, 0.75), TEXT)
		_text("%d" % over, Vector2(body.end.x - figure, top + height - 3.0), figure, ink if over > 0 else Color(ink, 0.75), TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT)


## One bar shared out among the parts by their shares (the first in green, the next two in
## the screen's ink, paler, the last in red, in the page's order), a stroke under it for a solve
## near its time limit (`budget`, a share of the limit), and rows of figures under it.
func _shares(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var parts: Array = page["parts"]
	var total := 0.0
	for part in parts:
		total += float(part["share"])
	var y := body.position.y
	if total > 0.0:
		var x := body.position.x
		var tones := [GOOD_INK, Color(ink, 0.8), Color(ink, 0.45), tone_ink("bad", ink, bound)]
		for index in parts.size():
			var length := roundf(body.size.x * float(parts[index]["share"]) / total * _build)
			if length >= 1.0:
				draw_rect(Rect2(x, y + 1.0, maxf(length - 1.0, 1.0), 7.0), tones[index % tones.size()])
			x += length
		y += 11.0
	# A solve that used a good part of its time limit: that part of the limit as a stroke
	# under the bar, in the tone of how it stands. A solve as it should be has no stroke.
	var budget := float(page.get("budget", -1.0))
	if budget >= 0.0 and total > 0.0:
		var spent := maxf(roundf(body.size.x * budget * _build), 2.0)
		var tone := tone_ink(str(page.get("budget_tone", "")), ink, bound)
		draw_rect(Rect2(body.position.x, y - 2.0, body.size.x, 1.0), Color(tone, 0.35))
		draw_rect(Rect2(body.position.x, y - 3.0, spent, 2.0), tone)
		y += 1.0
	var rows: Array = page["rows"]
	var height := minf(floorf((body.end.y - y) / maxi(rows.size(), 3)), 12.0)
	var layout := column_places(rows.map(func(row: Dictionary) -> Array: return row["cells"]), body.size.x, func(text: String) -> float: return wide(text), COLUMN_GAP, func(text: String) -> float: return wide(text, TEXT, true))
	for index in _built(rows.size()) if not rows.is_empty() else 0:
		_cells(rows[index]["cells"], layout, body.position.x, y + index * height, height, tone_ink(rows[index]["tone"], ink, bound), index)


## The node under each reticle of the scene, a block each, in flat strokes of the screen's one
## ink on whole pixels: a square for the body inside a small reticle that closes on it as the scene's does (wide as it
## arrives, then locked), the body's name, and, once the scene's brackets show it, the plan's
## word for the body (a release in amber, a node started ahead in green); under them the type,
## the pool and the load, with the readout's marks filling as the scene's do (a mark not yet
## read is a dot on the line); and a row of marks for the reticle's round, the body's own one tall.
func _target(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var rows: Array = page["rows"]
	var height := floorf(body.size.y / 2.0)
	for index in mini(rows.size(), 2):
		var row: Dictionary = rows[index]
		var top := body.position.y + index * height
		var tone := tone_ink("warn", ink, bound) if row["word"] == "release" else GOOD_INK if row["word"] == "ahead" else ink
		var unit := stroke()
		var chip := Rect2(_px(Vector2(body.position.x + 3.0, top + 3.0)), Vector2(5.0, 5.0) * unit)
		draw_rect(chip, ink)
		_brackets(chip.grow((2.0 if float(row["lock"]) <= 1.0 else 4.0) * unit), ink, 2.0 * unit)
		var word: String = str(row["word"]).to_upper() if row["decided"] else ""
		var word_width := wide(word, TEXT, true)
		if not word.is_empty():
			_text(word, Vector2(body.end.x - word_width, top + 9.0), -1.0, tone if row["word"] != "keep" else ink, TEXT, true)
		var room := body.size.x - 14.0 - (word_width + COLUMN_GAP if not word.is_empty() else 0.0)
		_text(clip(row["name"], room, func(text: String) -> float: return wide(text, TEXT, true)), Vector2(body.position.x + 14.0, top + 9.0), -1.0, tone if row["decided"] else ink, TEXT, true)
		var pips := SolverShow.READOUT * 3.0
		for pip in SolverShow.READOUT:
			var at := _px(Vector2(body.end.x - pips + pip * 3.0, top + 18.0))
			var tall := (6.0 if pip < int(row["lit"]) else 1.0) * unit
			draw_rect(Rect2(at.x, at.y - tall, 2.0 * unit, tall), ink)
		var facts := ""
		for part in [WorkerFacts.short_type(str(row["type"])), SolverConsole.tag(str(row["pool"])), str(row.get("cpu", "")), str(row.get("jobs", ""))]:
			if not part.is_empty():
				facts += (" " if not facts.is_empty() else "") + part
		_text(clip(facts, body.size.x - pips - COLUMN_GAP, func(text: String) -> float: return wide(text, TEXT - 1)), Vector2(body.position.x, top + 18.0), -1.0, ink, TEXT - 1)
		_round(Rect2(body.position.x, top + 23.0, body.size.x, 4.0), int(row["index"]), int(row["count"]), ink)


## Where the console's own corner is drawn: at its position, or, in a window that sets its
## controls on whole pixels of the canvas (the engine's default), on the whole pixel nearest
## to it. That is a pixel of the canvas, not of the window, so at most scales it is not where
## `position` says, and what is put on the window's pixels has to count from here.
func drawn_at() -> Vector2:
	return snapped_corner(position, is_inside_tree() and get_viewport().gui_snap_controls_to_pixels)


## A control's corner as the engine draws it: `at`, or the whole pixel nearest to it (`snaps`).
static func snapped_corner(at: Vector2, snaps: bool) -> Vector2:
	return (at + Vector2(0.5, 0.5)).floor() if snaps else at


## The whole pixel of the window nearest to `at` (a place inside the console).
func _px(at: Vector2) -> Vector2:
	if not is_equal_approx(_zoom, 1.0):
		return at  # the grid's tiles stand where the canvas scales them
	var corner := drawn_at()
	return ((corner + at) * _scale).round() / _scale - corner


## A stroke's width: a whole number of the window's pixels, one at least, in the console's own.
func stroke() -> float:
	return maxf(roundf(_scale * _zoom), 1.0) / (_scale * _zoom)


## The cells of a reticle's round of `count` bodies in a row `width` wide, as [x, width] each
## in whole strokes of `unit`: the row is shared out evenly with a stroke between two cells,
## so a round of two is two halves and a round of forty is forty short cells; nothing for a
## round of one or none (there is no place in it to show), and one unbroken line (a single
## cell) when the cells would be under two strokes wide.
static func round_cells(count: int, width: float, unit: float) -> Array:
	var cells := []
	if count < 2 or width <= 0.0:
		return cells
	var strokes := int(floorf(width / unit))
	var cell := (strokes + 1) / count - 1
	if cell < 2:
		cells.append([0.0, strokes * unit])
		return cells
	for index in count:
		cells.append([index * (cell + 1) * unit, cell * unit])
	return cells


## The reticle's round as a row in `box`: a cell per body, a stroke high on the row's line, the
## cell of the body the reticle is on solid to the row's height; in a round too long for cells
## the line unbroken and the body's place a solid mark on it.
func _round(box: Rect2, index: int, count: int, ink: Color) -> void:
	var unit := stroke()
	var from := _px(Vector2(box.position.x, box.end.y))
	var cells := round_cells(count, box.size.x, unit)
	var tall := roundf(box.size.y / unit) * unit
	if cells.size() == 1:
		draw_rect(Rect2(from.x, from.y - unit, cells[0][1], unit), ink)
		var at := roundf(clampf(float(index) / maxi(count - 1, 1), 0.0, 1.0) * (cells[0][1] - 3.0 * unit) / unit) * unit
		draw_rect(Rect2(from.x + at, from.y - tall, 3.0 * unit, tall), ink)
		return
	for place in cells.size():
		var high := tall if place == index else unit
		draw_rect(Rect2(from.x + cells[place][0], from.y - high, cells[place][1], high), ink)


## A bracket of `arm` at each corner of `box`: two strokes, on the window's whole pixels, in
## one flat tone.
func _brackets(box: Rect2, color: Color, arm: float) -> void:
	var unit := stroke()
	var from := _px(box.position)
	var to := _px(box.end)
	for x in [from.x, to.x - unit]:
		for y in [from.y, to.y - unit]:
			draw_rect(Rect2(x if x == from.x else x - arm, y, arm + unit, unit), color)
			draw_rect(Rect2(x, y if y == from.y else y - arm, unit, arm + unit), color)


## The lines as they are, newest first, each wrapped to the screen and in its tone, as many as
## fit; a line said since the last plan has a bar in the margin (out for the blinks of its turn).
func _lines(body: Rect2, page: Dictionary, ink: Color, bound: bool) -> void:
	var size_px := MESSAGE_TEXT
	var left := body.position.x + MESSAGE_GUTTER
	var texts := PackedStringArray()
	var lines: Array = page["lines"]
	for line: Dictionary in lines:
		texts.append(str(line["text"]))
	var laid := lay_messages(texts, message_columns(body.size.x), body.size.y, size_px)
	var y := body.position.y + size_px
	for index in _built(laid.size()):
		var line: Dictionary = lines[index]
		var color := tone_ink(line["tone"] if line["tone"] in ["warn", "bad", "good"] else "", ink, bound)
		var from := y - size_px + 1.0
		_lamp(Vector2(body.position.x + 3.0, from + 1.0), str(line["tone"]), color)
		var first := true
		for part: String in laid[index]:
			_text(part, Vector2(left, y), body.end.x - left, Color(color, 1.0 if first else 0.8), size_px)
			y += size_px + 1.0
			first = false
		var bar := Rect2(body.position.x, from, 2.0, maxf(y - size_px - from, 2.0))
		if console.changed.has("MSG/%d" % index):
			_spots["l%d" % index] = bar
			if not ("l%d" % index == _active and _lit):
				draw_rect(bar, Color.WHITE)
		y += MESSAGE_GAP


## A message's state as a flat mark before its words, in its ink: a full square for good news,
## a hollow one for a warning, a crossed one for bad news, a short stroke for plain news.
func _lamp(at: Vector2, tone: String, color: Color) -> void:
	var box := Rect2(_px(at), Vector2(4.0, 4.0))
	match tone:
		"good":
			draw_rect(box, color)
		"warn":
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), color, false, 1.0)
		"bad":
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), color, false, 1.0)
			draw_rect(Rect2(box.position + Vector2(1.0, 1.0), Vector2(2.0, 2.0)), color)
		_:
			draw_rect(Rect2(box.position + Vector2(0.0, 1.0), Vector2(4.0, 2.0)), Color(color, 0.7))


## The message screen's type and room: its text's size, the room left of a message for its
## bar and its state's mark, and the room between two messages.
const MESSAGE_TEXT := TEXT - 1
const MESSAGE_GUTTER := 9.0
const MESSAGE_GAP := 2.0
const CUT := "…"


## The room of a page's body on a screen: what is left of SCREEN inside its edge and under its
## title line.
static func body_size() -> Vector2:
	return SCREEN - Vector2(6.0, 6.0 + ROW + 3.0)


## How many letters a line of a message has room for in a body `width` wide, by the face in use
## (a letter's advance over a long run, as the lines are set).
static func message_columns(width: float = body_size().x) -> int:
	return maxi(int(floorf((width - MESSAGE_GUTTER) / (wide("M".repeat(40), MESSAGE_TEXT) / 40.0) + 0.001)), 8)


## Which of `texts` (newest first) a body `height` high shows, each folded to `columns`: whole
## messages only, in their order, and none after the first that has no room for all of its
## lines, so a message is never drawn in part. The newest alone is the exception when it is
## longer than the whole body: it is shown as far as it goes and ends in CUT, since a screen
## with news and nothing on it would say less.
static func lay_messages(texts: PackedStringArray, columns: int, height: float, size_px: int = MESSAGE_TEXT) -> Array[PackedStringArray]:
	var laid: Array[PackedStringArray] = []
	var step := size_px + 1.0
	var y := float(size_px)
	for text in texts:
		var parts := fold(text, columns)
		if parts.is_empty():
			continue
		if y + (parts.size() - 1) * step > height + 0.5:
			if laid.is_empty():
				var room := maxi(int(floorf((height + 0.5 - y) / step)) + 1, 1)
				parts = parts.slice(0, room)
				parts[room - 1] = parts[room - 1].left(columns - 1) + CUT
				laid.append(parts)
			break
		laid.append(parts)
		y += parts.size() * step + MESSAGE_GAP
	return laid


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

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Hud
extends CanvasLayer

const BANNER_HEADLINE := "Want to see your Nix Flake building?"
const MATRIX := "Matrix: @derdennisop:matrix.org"
const TITLE_COLOR := Color("c8beff")
const SUBTITLE_COLOR := Color("8c96be")
## The header box: its corner, text sizes, backdrop and border.
const HEADER_AT := Vector2(14, 14)
const HEADER_TITLE_SIZE := 14
const HEADER_ROW_SIZE := 11
const HEADER_LEGEND_SIZE := 10
## The feeds' text sizes, the line spacing inside a wrapped line and the feeds' distance from the edges.
const HEADLINE_SIZE := 12
const MESSAGE_SIZE := 10
const FLASH_SIZE := 11
const LINE_SPACING := 0
const FEED_MARGIN := 14.0
## The room the headline feed leaves under the header box (the flashed hint sits there).
const FEED_TOP_GAP := 28.0
const HEADER_FILL := Color(0.02, 0.02, 0.06, 0.62)
const HEADER_EDGE := Color(0.78, 0.74, 1.0, 0.35)
const HEADER_COLUMN_GAP := 14
const BANNER_COLOR := Color("e6dcff")
const HEADLINE_FADE := 20.0
## Fades after which the feed calls the stream quiet, and the alpha of that line.
const QUIET_AFTER := 3.0
const QUIET_ALPHA := 0.3
const LOG_GLOW := Color(1, 1, 1, 0.3)
const MESSAGE_FADE := 6.0
## Seconds a flashed hint (a key that was heard) stays under the header.
const FLASH_SECONDS := 2.5

## Where the node planner's console starts under the window's top: under the controls' tab.
const CONSOLE_TOP := ControlsPanel.MARGIN + ControlsPanel.TAB_SIZE.y + 4.0

const BACKDROP := Color(0, 0, 0, 0.6)

var _headlines: Array[Label] = []
var _messages: Array[Label] = []
var _banner: VBoxContainer
var _header: PanelContainer
var _title: Label
var _title_row: HBoxContainer
var _prev: SystemArrow
var _next: SystemArrow
var _pips: SystemPips
var _slide := CardSlide.new()
var _ghost: PanelContainer
var _last_rows: Array[Dictionary] = []
var _grid: GridContainer
var _row_labels: Array[Label] = []
var _row_values: Array[HBoxContainer] = []
var _legend: Label
var _contact: String
var _detections := DetectionScreen.new()
var _sensor := CanvasLayer.new()
var _feed := VBoxContainer.new()
var _traffic := VBoxContainer.new()
var _fleet: FleetPanel
## Whether the current connection has a fleet feed: without one the band and its tab stay away.
var fleet_available := true
var _controls: ControlsPanel
var _list: CelestialList
var _queue: QueuePanel = null
var _lever: LeverPanel = null
var _console: SolverConsolePanel = null
var _console_grid: SolverConsolePanel = null
var _flash: Label
var _flash_until := 0.0
var _inset := 0.0
var _right_inset := 0.0
var _left_inset := 0.0
## The traffic feed's own right inset: the controls panel's only while the panel's rectangle
## would reach the feed (traffic_inset), else 0, so the feed stays put under a short panel.
var _traffic_inset := 0.0
## The width each feed's visible lines need (natural_width), as of the last draw.
var _wanted := {"feed": 0.0, "traffic": 0.0}
## Whether the tree view is on (the legend says so).
var flat := false
## The feeds fold away while the tree view shows, or at `g` in either view: they slide down past
## the window's edge and fade over FOLD_SECONDS (`fold` runs 0 to 1), a tab at the bottom left
## stands in their place, and `g` or the tab brings them back (over the tree, or into their
## corners). `feeds_folded` is where they are going, `feeds_tab` whether the tab shows at all
## (always with the tree, while folded in the solar system).
signal feeds_requested
const FOLD_SECONDS := 0.45
const FEEDS_TAB_SIZE := Vector2(72.0, 20.0)
## The gap between the tab and the headline feed resting above it.
const FEEDS_TAB_CLEAR := 6.0
const FEEDS_TAB_FOLDED := "▸ g log"
const FEEDS_TAB_OPEN := "▾ g log"
var feeds_folded := false
var feeds_tab := false
var fold := 0.0
var _feeds_tab: Button
## Unfolded over the tree the feeds are a log to read: each on a dark box (LOG_PAD around it), every
## line at full strength (no fading by age, no glow). A box takes at most LOG_SHARE of the room under
## the header (feed_room, traffic_room), the tree keeps the rest, and the tree is laid out against
## where the boxes settle (`_log_top`, their resting top edge as place_feeds sets it, before the
## fold's slide), so its rows reflow once as the boxes unfold rather than every frame they slide.
const LOG_PAD := 6.0
const LOG_SHARE := 0.5
var _log_top := INF
var _feed_back: Panel
var _traffic_back: Panel
## The log scrolls: a box keeps `log_scroll` lines above the newest out of sight below it (0 follows
## the end), by the wheel over the box, PageUp/PageDown, Home (the oldest) and End (the newest
## again), and a scrolled box stays put as lines come; LOG_ROWS rows at most show in a box, the
## world keeps World.LOG_KEPT lines. Hovering the left edge of a line (PEEK_WIDTH from where its
## text starts) peeks its time of day before it.
const LOG_ROWS := 60
const WHEEL_LINES := 3
const PEEK_WIDTH := 24.0
var log_scroll := {"feed": 0, "traffic": 0}
var _log_first := {"feed": null, "traffic": null}
var _log_rows := {"feed": World.MAX_HEADLINES, "traffic": World.MAX_MESSAGES}
## A pointer the tests set in place of the viewport's (x < 0: the viewport's).
var pointer_override := Vector2(-1.0, -1.0)
## While the fleet band is hidden a tab at the bottom centre says `b` brings it back (a click does the
## same); the feeds and the panels sit above it as they do above the band.
signal fleet_requested
## An arrow on the title card pressed: the console goes to the previous (-1) or next (1) star system.
signal system_requested(direction: int)
const FLEET_TAB_SIZE := Vector2(76.0, 20.0)
const FLEET_TAB_TEXT := "▸ b fleet"
var _fleet_tab: Button
## Share of the window the headline feed may use before its lines are cut.
const FEED_SHARE := 0.55
## A feed's width at the least, and the system's screen box (set_system_box) the feeds stay
## outside of, when there is one: a feed narrows to the room between its edge and the box.
const FEED_MIN := 240.0
## Seconds between refills of a feed whose key (_feed_key) has not changed.
const FEED_REFILL := 0.33
## Seconds between two fills of the header's rows and the legend while what they are of stands
## (the system, its feed's state, the control server's answer): their numbers and the clock are
## read, not watched move, and building the rows and laying their labels out is paid per fill.
const HEADER_REFILL := 0.1
## Seconds between two layings-out of the feeds (their rows, widths, texts and places) while
## what they are laid out from stands (_feeds_key) and they are not sliding: a line that comes in
## changes the key and is laid out in its frame.
const FEEDS_REFRESH := 0.25
const SYSTEM_BOX_STEP := 8.0
var _feeds_refresh := Refresh.new()
var _feed_keys := {}
var _feed_filled := {}
var system_box := Rect2()
## The columns a headline's marker glyph and its space take before the text.
const MARKER_WIDTH := 2
const ELLIPSIS := "…"


func _init(banner: bool, dect: String) -> void:
	if banner:
		_banner = VBoxContainer.new()
		_contact = contact_line(dect)
	_feeds_tab = _tab("FeedsTab", FEEDS_TAB_SIZE, func() -> void: feeds_requested.emit())
	_fleet_tab = _tab("FleetTab", FLEET_TAB_SIZE, func() -> void: fleet_requested.emit())
	_fleet_tab.text = FLEET_TAB_TEXT
	_build_feeds()


## The feeds' rows: LOG_ROWS labels each, newest at the bottom (the solar system fills the newest
## World.MAX_HEADLINES / MAX_MESSAGES of them, the log over the tree as many as fit).
func _build_feeds() -> void:
	var feed := _feed
	feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed.add_theme_constant_override("separation", 0)
	for i in LOG_ROWS:
		var line := _label("", HEADLINE_SIZE, Color.WHITE)
		line.add_theme_constant_override("line_spacing", LINE_SPACING)
		feed.add_child(line)
		_headlines.push_front(line)
	var traffic := _traffic
	traffic.grow_vertical = Control.GROW_DIRECTION_BEGIN
	traffic.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	traffic.add_theme_constant_override("separation", 0)
	for i in LOG_ROWS:
		var line := _label("", MESSAGE_SIZE, Color.WHITE)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_theme_color_override("font_shadow_color", LOG_GLOW)
		line.add_theme_constant_override("shadow_outline_size", 7)
		line.add_theme_constant_override("shadow_offset_x", 0)
		line.add_theme_constant_override("shadow_offset_y", 0)
		traffic.add_child(line)
		_messages.push_front(line)


static func contact_line(dect: String) -> String:
	return "%s   Dect: %s" % [MATRIX, dect] if dect else MATRIX


## The title face (bold, letterspaced) for the band and panel titles; the regular face otherwise.
## One narrow family throughout: see Fonts.
static func sans(bold: bool = false) -> Font:
	return Fonts.title() if bold else Fonts.regular()


static func monospace(bold: bool = false) -> Font:
	return Fonts.bold() if bold else Fonts.regular()


func _ready() -> void:
	var sensor := _sensor
	sensor.layer = -1
	sensor.add_child(_detections)
	add_child(sensor)
	_header = PanelContainer.new()
	_header.position = HEADER_AT
	_header.add_theme_stylebox_override("panel", _header_box())
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_sized_by_content(_header)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _label(Header.TITLE, HEADER_TITLE_SIZE, TITLE_COLOR, true)
	_title_row = HBoxContainer.new()
	_title_row.add_theme_constant_override("separation", 6)
	_title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prev = SystemArrow.new(-1)
	_next = SystemArrow.new(1)
	_pips = SystemPips.new()
	for arrow in [_prev, _next]:
		arrow.pressed.connect(func(direction: int) -> void: system_requested.emit(direction))
	for part in [_prev, _title, _next, _pips]:
		_title_row.add_child(part)
	set_systems(PackedStringArray([Header.TITLE]), 0, PackedStringArray(["good"]))
	column.add_child(_title_row)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", HEADER_COLUMN_GAP)
	_grid.add_theme_constant_override("v_separation", 0)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_grid)
	_legend = _label("", HEADER_LEGEND_SIZE, SUBTITLE_COLOR)
	_legend.visible = false
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.custom_minimum_size.x = 280.0
	column.add_child(_legend)
	_header.add_child(column)
	_header.mouse_entered.connect(func() -> void: _legend.visible = true)
	_header.mouse_exited.connect(func() -> void: _legend.visible = false)
	add_child(_header)
	_flash = _label("", FLASH_SIZE, DetectionOverlay.ACCENT, true)
	_flash.visible = false
	_sized_by_content(_flash)
	add_child(_flash)

	sensor.add_child(_feed)
	sensor.add_child(_traffic)
	_feed_back = _log_box(_feed)
	_traffic_back = _log_box(_traffic)

	place_feeds()

	if _banner:
		_build_banner()


## A box on this layer that is its content's size both ways: a control outside a container grows
## to its minimum on its own but never shrinks to it, and a position set while it was large (the
## card's slide, a flashed hint) keeps that size, so each change of the minimum sets the box to it.
static func _sized_by_content(box: Control) -> void:
	box.minimum_size_changed.connect(box.reset_size, CONNECT_DEFERRED)


## The title card's title: the system's (the console's own, or the project its feed names).
func set_title(text: String) -> void:
	if _title and _title.text != text:
		_title.text = text


## The star systems on the title card: the arrows and the pips show only with more than one.
func set_systems(titles: PackedStringArray, current: int, tones: PackedStringArray) -> void:
	if not _title_row:
		return
	var several := titles.size() > 1
	for part in [_prev, _next, _pips]:
		part.visible = several
	_pips.set_pips(titles.size(), current, tones)


## The console switched systems: the card that was slides out the way the arrow points away
## from (a text copy of it) and the card itself comes in from the arrow's side (CardSlide).
func card_slide(direction: int) -> void:
	if not _header:
		return
	if _ghost:
		_ghost.queue_free()
	_ghost = _ghost_card()
	add_child(_ghost)
	_ghost.position = _header.position
	_slide.start(direction)


## A text copy of the card as it is: the title and each row's label and text.
func _ghost_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _header_box())
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_label(_title.text if _title else Header.TITLE, HEADER_TITLE_SIZE, TITLE_COLOR, true))
	for row in _last_rows:
		column.add_child(_label("%s  %s" % [row["label"], Header.join(row["segments"])], HEADER_ROW_SIZE, SUBTITLE_COLOR))
	card.add_child(column)
	return card


func _step_slide(delta: float) -> void:
	if not _slide.running:
		if _ghost:
			_ghost.queue_free()
			_ghost = null
			_header.position.x = HEADER_AT.x
			_header.modulate.a = 1.0
		return
	_slide.step(delta)
	var width := _header.size.x + HEADER_AT.x
	_header.position.x = HEADER_AT.x + _slide.new_offset(width)
	_header.modulate.a = _slide.new_alpha()
	if _ghost:
		_ghost.position.x = HEADER_AT.x + _slide.old_offset(width)
		_ghost.modulate.a = _slide.old_alpha()


## Where the current system's bodies are against their own origin (the galaxy's shift while a
## flight runs), for the overlays that project bodies.
func set_shift(shift: Vector3) -> void:
	_detections.set_shift(shift)


## The screen rectangles the HUD's boxes cover (the header, the feeds, the fleet band, the
## controls panel and its tab, the list, a flashed hint).
func occupied() -> Array[Rect2]:
	return _rects([_header, _feed, _traffic, _fleet, _controls, _list, _queue, _lever, _console, _flash, _feeds_tab, _fleet_tab, _controls.tab if _controls else null])


## The rectangles of the HUD's boxes the view does not show through: occupied() without the
## feeds (the bodies show behind their lines) and the flashed hint.
func solid() -> Array[Rect2]:
	return _rects([_header, _fleet, _controls, _list, _queue, _lever, _console, _feeds_tab, _fleet_tab, _controls.tab if _controls else null])


func _rects(boxes: Array) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for box in boxes:
		if box and box.visible and box.is_inside_tree():
			rects.append(box.get_global_rect())
	return rects


## The room the tree view lays its rows in: from FEED_TOP_GAP under the header box (and under the
## node planner's console when that reaches lower) to FEED_MARGIN
## above the fleet band (or the window's bottom), between the list and the controls panel; with the
## log over the tree, to FEED_MARGIN above the higher box's settled top edge (not its edge of the
## moment while it slides in).
func tree_room() -> Rect2:
	var top := _header_bottom() + FEED_TOP_GAP
	if _console and _console.visible:
		top = maxf(top, _console.position.y + _console.size.y + FEED_MARGIN)  # the rows start under the planner's console
	var width := get_viewport().get_visible_rect().size.x if get_viewport() else 1152.0
	var left := FEED_MARGIN + _left_inset
	var bottom := _window_height() - _inset - FEED_MARGIN
	if log_over_tree() and _log_top < INF:
		bottom = minf(bottom, _log_top - LOG_PAD - FEED_MARGIN)
	for tab in [_feeds_tab, _fleet_tab]:
		if tab and tab.visible:
			bottom = minf(bottom, _window_height() - _inset - FEED_MARGIN - tab.size.y - FEED_MARGIN)  # the rows end above a bottom tab, never under it
	return Rect2(left, top, maxf(width - left - FEED_MARGIN - _right_inset, 1.0), maxf(bottom - top, 1.0))


## The dark box under a feed while the log shows over the tree, right under the feed in the layer.
func _log_box(feed: Control) -> Panel:
	var back := Panel.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_theme_stylebox_override("panel", _header_box())
	back.visible = false
	_sensor.add_child(back)
	_sensor.move_child(back, feed.get_index())
	return back


## The rect of a feed's rows that say something (its empty rows above them take no box); the feed's
## own rect when none does.
static func text_rect(feed: Control) -> Rect2:
	var rect := Rect2()
	var found := false
	for child in feed.get_children():
		if child is Label and child.visible and not child.text.is_empty():
			rect = child.get_global_rect() if not found else rect.merge(child.get_global_rect())
			found = true
	return rect if found else feed.get_global_rect()


## Whether the feeds are the log over the tree (unfolded while the tab shows).
func log_over_tree() -> bool:
	return feeds_tab and not feeds_folded


## A small bottom tab in the panels' style, hidden until it has a place; a click runs `on_pressed`.
func _tab(p_name: String, p_size: Vector2, on_pressed: Callable) -> Button:
	var tab := Button.new()
	tab.name = p_name
	tab.focus_mode = Control.FOCUS_NONE
	tab.custom_minimum_size = p_size
	tab.add_theme_font_override("font", monospace(true))
	tab.add_theme_font_size_override("font_size", 10)
	tab.add_theme_color_override("font_color", DetectionOverlay.ACCENT)
	tab.add_theme_color_override("font_hover_color", ControlsPanel.TEXT)
	tab.add_theme_color_override("font_pressed_color", ControlsPanel.TEXT)
	tab.add_theme_stylebox_override("normal", ControlsPanel._tab_box(Color(0.02, 0.02, 0.06, 0.82)))
	tab.add_theme_stylebox_override("hover", ControlsPanel._tab_box(Color(0.1, 0.1, 0.2, 0.92)))
	tab.add_theme_stylebox_override("pressed", ControlsPanel._tab_box(Color(0.14, 0.14, 0.26, 0.95)))
	tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	tab.visible = false
	tab.pressed.connect(on_pressed)
	add_child(tab)
	return tab


## Whether the fleet band is hidden and its tab stands in for it.
func fleet_tab_shown() -> bool:
	return fleet_available and _fleet != null and not _fleet.visible


## The fleet tab at the bottom centre, in the room the hidden band would take.
func _place_fleet_tab() -> void:
	if _fleet_tab == null:
		return
	_fleet_tab.visible = fleet_tab_shown()
	if not _fleet_tab.visible:
		return
	var width := get_viewport().get_visible_rect().size.x if get_viewport() else 1152.0
	var left := (width - FLEET_TAB_SIZE.x) / 2.0
	_fit(_fleet_tab, Control.PRESET_BOTTOM_LEFT, bottom_offsets(FLEET_TAB_SIZE, -FEED_MARGIN, left, false))


## Puts a screen-space overlay (the moons' hover and click) under the feeds. A `backdrop` overlay
## (the tree view's rows) goes behind the detection pills, so a new body's pill is drawn in front
## of the rows instead of under them.
func attach_overlay(overlay: Control, backdrop: bool = false) -> void:
	_sensor.add_child(overlay)
	_sensor.move_child(overlay, 0 if backdrop else 1)
	if overlay is TreeOverlay:
		_detections.set_rows(overlay)


## Whether the detection pills are drawn in front of `overlay` (a later sibling draws on top).
func detections_over(overlay: Control) -> bool:
	return overlay.get_parent() == _sensor and _detections.get_index() > overlay.get_index()


## Shows the fleet band under the feeds; the feeds move up by its height while it is visible.
func attach_fleet(panel: FleetPanel) -> void:
	_fleet = panel
	_sensor.add_child(panel)
	_sensor.move_child(panel, 1)


## Shows the controls panel at the right edge, on this layer above everything; the traffic feed
## moves left of it.
func attach_controls(panel: ControlsPanel) -> void:
	_controls = panel
	add_child(panel)
	add_child(panel.tab)
	add_child(panel.handle)
	add_child(panel.hover_box)


## A short line under the header box, fading over FLASH_SECONDS: a key that was heard says so.
## While the console is paused: the clock's text as it stood (the header shows it instead of the
## running time) and the real seconds of the frame (the engine's own are zero then; the panels'
## slides still answer a key with it). "" and -1 otherwise.
var frozen_clock := ""
var frame_delta := -1.0


func _frame_delta() -> float:
	return frame_delta if frame_delta >= 0.0 else get_process_delta_time()


func flash(text: String) -> void:
	if _flash == null:
		return
	_flash.text = text
	_flash.position = Vector2(HEADER_AT.x, _header.position.y + _header.size.y + 6.0)
	_flash.visible = true
	_flash.modulate.a = 1.0
	_flash_until = ApiSource.now() + FLASH_SECONDS


func flashing() -> bool:
	return _flash.visible


## Shows the celestial list at the left edge under the header; the headline feed moves right of it.
func attach_list(panel: CelestialList) -> void:
	_list = panel
	add_child(panel)


## Shows the instance-type lever on this layer, standing on the fleet band at the right.
func attach_lever(panel: LeverPanel) -> void:
	_lever = panel
	add_child(panel)


## Shows the node planner's console on this layer, at the top right under the controls' tab.
func attach_console(panel: SolverConsolePanel) -> void:
	_console = panel
	add_child(panel)


## Shows the grid of the node planner's console on this layer, over everything, while it is open.
func attach_console_grid(panel: SolverConsolePanel) -> void:
	_console_grid = panel
	add_child(panel)


## Shows the queue inspector on this layer, standing on the fleet band.
func attach_queue(panel: QueuePanel) -> void:
	_queue = panel
	add_child(panel)


## The bottom feeds' rects, from the current state alone, every frame after the lines are filled:
## a feed's bottom edge sits FEED_MARGIN above the band (or the window's bottom), its top edge its
## own minimum height above that, the headline feed against the list's edge and the traffic feed
## against the controls panel's. A feed shows as many of its newest lines as fit the room above
## it (the headline feed stops FEED_TOP_GAP under the header box, the traffic feed FEED_MARGIN
## under the window's top): the oldest lines are hidden first, the newest always shows. Nothing
## carries over: a height a feed grew to while its lines wrapped beside an open panel is gone
## once they unwrap, so the lines stay on the bottom edge however the panels came and went.
## `feed_heights` and `traffic_heights`: the rows' heights when the caller measured them in this
## frame and has not filled the rows since (empty: they are measured here).
func place_feeds(feed_heights: PackedFloat32Array = PackedFloat32Array(), traffic_heights: PackedFloat32Array = PackedFloat32Array()) -> void:
	var bottom := -FEED_MARGIN - _inset
	_show_rows(_headlines, mini(fit_rows(feed_heights if not feed_heights.is_empty() else _heights(_headlines), feed_room()), _said(_headlines)))
	_show_rows(_messages, mini(fit_rows(traffic_heights if not traffic_heights.is_empty() else _heights(_messages), traffic_room()), _said(_messages)))
	var feed_minimum := _feed.get_combined_minimum_size()
	var traffic_minimum := _traffic.get_combined_minimum_size()
	_fit(_feed, Control.PRESET_BOTTOM_LEFT, bottom_offsets(feed_minimum, bottom, FEED_MARGIN + _left_inset, false))
	_fit(_traffic, Control.PRESET_BOTTOM_RIGHT, bottom_offsets(traffic_minimum, bottom, -FEED_MARGIN - _traffic_inset, true))
	_log_top = INF
	if log_over_tree():
		var edge := _window_height() + bottom
		_log_top = minf(edge - feed_minimum.y - FEEDS_TAB_SIZE.y - FEEDS_TAB_CLEAR, edge - traffic_minimum.y)


## A feed's four offsets about its bottom anchor, for its minimum size: `bottom` is its bottom edge
## (above the anchor when negative), `side` its left edge, or its right edge when `from_right`.
static func bottom_offsets(minimum: Vector2, bottom: float, side: float, from_right: bool) -> Dictionary:
	return {"top": bottom - minimum.y, "bottom": bottom, "left": side - minimum.x if from_right else side, "right": side if from_right else side + minimum.x}


## Where the feeds go: folded away (the tree view) or in place; and whether the tab shows.
func set_feeds(folded: bool, tab: bool) -> void:
	feeds_folded = folded
	feeds_tab = tab
	log_scroll = {"feed": 0, "traffic": 0}
	for line in _messages:
		line.add_theme_constant_override("shadow_outline_size", 0 if log_over_tree() else 7)


## The feeds slide down past the window's edge and fade as `fold` rises toward where they are
## going; folded away they are hidden (the room is the tree's) and the tab, in the headline
## feed's corner, says what `g` does.
func _fold_feeds(delta: float) -> void:
	fold = move_toward(fold, 1.0 if feeds_folded else 0.0, delta / FOLD_SECONDS)
	var eased := smoothstep(0.0, 1.0, fold)
	for feed: Control in [_feed, _traffic]:
		feed.visible = eased < 1.0
		feed.modulate.a = 1.0 - eased
		if eased > 0.0:
			feed.position.y += eased * (feed.size.y + FEED_MARGIN + _inset)
	if feeds_tab and eased < 1.0:
		_feed.position.y -= (FEEDS_TAB_SIZE.y + FEEDS_TAB_CLEAR) * (1.0 - eased)  # the headline feed sits above the tab
	if _feeds_tab == null:
		return
	_feeds_tab.visible = feeds_tab or eased > 0.0
	_feeds_tab.modulate.a = eased if not feeds_tab else 1.0
	_feeds_tab.text = FEEDS_TAB_FOLDED if feeds_folded else FEEDS_TAB_OPEN
	_fit(_feeds_tab, Control.PRESET_BOTTOM_LEFT, bottom_offsets(FEEDS_TAB_SIZE, -FEED_MARGIN - _inset, FEED_MARGIN + _left_inset, false))
	for pair in [[_feed, _feed_back], [_traffic, _traffic_back]]:
		var back: Panel = pair[1]
		if back == null:
			continue
		var feed: Control = pair[0]
		back.visible = feeds_tab and feed.visible
		if back.visible:
			var rect := text_rect(feed).grow(LOG_PAD)
			back.position = rect.position
			back.size = rect.size
			back.modulate.a = feed.modulate.a


## The height the headline feed may take: from FEED_TOP_GAP under the header box to its bottom edge;
## as a box over the tree, LOG_SHARE of that.
func feed_room() -> float:
	var room := _window_height() - _inset - FEED_MARGIN - _header_bottom() - FEED_TOP_GAP
	return room * LOG_SHARE if log_over_tree() else room


## The height the traffic feed may take: from FEED_MARGIN under the window's top to its bottom edge;
## as a box over the tree, the headline box's share, so the tree keeps its room on both sides.
func traffic_room() -> float:
	if log_over_tree():
		return feed_room()
	return _window_height() - _inset - 2.0 * FEED_MARGIN


func _header_bottom() -> float:
	return _header.position.y + _header.size.y if _header else HEADER_AT.y


func _window_height() -> float:
	return get_viewport().get_visible_rect().size.y if get_viewport() else 648.0


## How many of a feed's rows, newest first, fit in `room`: the newest always, then older ones while
## they fit.
static func fit_rows(heights: PackedFloat32Array, room: float, separation: float = 0.0) -> int:
	var count := 0
	var used := 0.0
	for height in heights:
		var next: float = used + height + (separation if count > 0 else 0.0)
		if count > 0 and next > room:
			break
		used = next
		count += 1
	return count


static func _heights(labels: Array[Label]) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	for label in labels:
		heights.append(label.get_combined_minimum_size().y)
	return heights


## How many rows, newest first, say something (the ones past the lines are empty).
static func _said(labels: Array[Label]) -> int:
	var count := 0
	for label in labels:
		if label.text.is_empty():
			break
		count += 1
	return count


static func _show_rows(labels: Array[Label], count: int) -> void:
	for index in labels.size():
		var shown := index < count
		if labels[index].visible != shown:
			labels[index].visible = shown


static func _fit(control: Control, preset: Control.LayoutPreset, offsets: Dictionary) -> void:
	if control.anchor_top != 1.0 or control.anchor_bottom != 1.0:
		control.set_anchors_preset(preset)
	if control.offset_top != offsets["top"]:
		control.offset_top = offsets["top"]
	if control.offset_bottom != offsets["bottom"]:
		control.offset_bottom = offsets["bottom"]
	if control.offset_left != offsets["left"]:
		control.offset_left = offsets["left"]
	if control.offset_right != offsets["right"]:
		control.offset_right = offsets["right"]


func _build_banner() -> void:
	_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner.alignment = BoxContainer.ALIGNMENT_END
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", _backdrop())
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	for line in [_label(BANNER_HEADLINE, 40, BANNER_COLOR, true), _label(_contact, 20, SUBTITLE_COLOR)]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lines.add_child(line)
	panel.add_child(lines)
	_banner.add_child(panel)
	var spacer := Control.new()
	var fit_spacer := func() -> void: spacer.custom_minimum_size.y = 0.05 * get_window().size.y
	get_window().size_changed.connect(fit_spacer)
	fit_spacer.call()
	_banner.add_child(spacer)
	add_child(_banner)


func draw(world: World, transmission: Transmission, camera: Camera3D, fleet: Fleet = null, control: Dictionary = {}, feed_state: String = FeedGate.LIVE, controls_shown: bool = true) -> void:
	_detections.track(world, camera)
	set_title(world.title)
	var real := Time.get_ticks_msec() / 1000.0
	if _feed_due("header", [world.get_instance_id(), fleet.get_instance_id() if fleet else 0, feed_state, flat, controls_shown, frozen_clock, control.hash(), transmission.paused, transmission.connected], real, HEADER_REFILL):
		_last_rows = Header.rows(frozen_clock if frozen_clock else Time.get_time_string_from_system(), fleet, world, transmission, control, feed_state)
		_fill_rows(_last_rows)
		var legend := Header.legend(world, flat, feed_state in [FeedGate.WAITING, FeedGate.LIVE], controls_shown)
		if _legend.text != legend:
			_legend.text = legend
	_step_slide(_frame_delta())
	var bottom := _fleet.height() if _fleet and _fleet.visible else (FLEET_TAB_SIZE.y + FEED_MARGIN if fleet_tab_shown() else 0.0)
	_inset = bottom
	_place_fleet_tab()
	_right_inset = _controls.size.x + ControlsPanel.MARGIN if _controls and _controls.visible else 0.0
	_left_inset = _list.size.x + CelestialList.MARGIN if _list and _list.visible else 0.0
	_traffic_inset = traffic_inset(_controls.get_rect() if _controls and _controls.visible else Rect2(), _window_height() - bottom - FEED_MARGIN - _traffic.get_combined_minimum_size().y, _right_inset)
	if _controls:
		_controls.set_inset(bottom)
	if _list:
		_list.set_inset(bottom)
	if _queue:
		_queue.set_inset(bottom)
	if _lever:
		_lever.set_inset(bottom)
	_detections.set_shields(_rects([_console]))
	if _console_grid:
		_console_grid.place(Vector2(_window_width(), _window_height()), get_window().size.x / _window_width() if get_window() else 1.0, 0.0, 0.0, 0.0)
		_console_grid.move_to_front()
	if _console:
		_console.place(Vector2(_window_width(), _window_height()), get_window().size.x / _window_width() if get_window() else 1.0, CONSOLE_TOP, _right_inset, maxf(_left_inset, _header.size.x + HEADER_AT.x if _header else 0.0))
	if _flash.visible:
		var left := _flash_until - ApiSource.now()
		_flash.modulate.a = clampf(left / FLASH_SECONDS * 2.0, 0.0, 1.0)
		_flash.visible = left > 0.0
	var folding := not is_equal_approx(fold, 1.0 if feeds_folded else 0.0)
	if _feeds_refresh.due(_feeds_key(world), real, FEEDS_REFRESH, folding):
		var log := log_over_tree()
		var clock := ApiSource.now() - world.time if log else -1.0
		var feed_heights := _heights(_headlines)
		var traffic_heights := _heights(_messages)
		var feed_rows := mini(fit_rows(feed_heights, feed_room()), LOG_ROWS if log else World.MAX_HEADLINES)
		var traffic_rows := mini(fit_rows(traffic_heights, traffic_room()), LOG_ROWS if log else World.MAX_MESSAGES)
		var feed_offset := log_offset("feed", world.headlines, feed_rows) if log else 0
		var traffic_offset := log_offset("traffic", world.messages, traffic_rows) if log else 0
		if _feed_due("feed width", _lines_key(world, world.headlines, feed_rows, feed_offset), real):
			_wanted["feed"] = natural_width(_headlines, world.headlines, feed_rows, feed_offset, world.describe, true)
		if _feed_due("traffic width", _lines_key(world, world.messages, traffic_rows, traffic_offset), real):
			_wanted["traffic"] = natural_width(_messages, world.messages, traffic_rows, traffic_offset, world.describe, false)
		if _feed_due("feed", _feed_key(_headlines, world.headlines, feed_rows, feed_offset, feed_width(), log), real):
			_fill(_headlines, world.headlines, world.time, HEADLINE_FADE, Palette.tone, world.describe, feed_width(), true, log, feed_offset, clock, false, feed_rows)
			_show_quiet(world)
			feed_heights = PackedFloat32Array()
		if _feed_due("traffic", _feed_key(_messages, world.messages, traffic_rows, traffic_offset, traffic_width(), log), real):
			_fill(_messages, world.messages, world.time, MESSAGE_FADE, Palette.message, world.describe, traffic_width(), false, log, traffic_offset, clock, true, traffic_rows)
			traffic_heights = PackedFloat32Array()
		place_feeds(feed_heights, traffic_heights)
		_fold_feeds(_frame_delta())
	if _banner:
		_banner.visible = world.banner > 0.0
		_banner.modulate.a = world.banner


## One grid row (a label, then one label per value segment) per header row, reused across frames;
## rows beyond this frame's are hidden, and the tones come from Header.TONES.
func _fill_rows(rows: Array[Dictionary]) -> void:
	while _row_labels.size() < rows.size():
		var label := _label("", HEADER_ROW_SIZE, SUBTITLE_COLOR)
		var values := HBoxContainer.new()
		values.add_theme_constant_override("separation", 0)
		values.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grid.add_child(label)
		_grid.add_child(values)
		_row_labels.append(label)
		_row_values.append(values)
	for index in _row_labels.size():
		var label := _row_labels[index]
		var values := _row_values[index]
		if index >= rows.size():
			label.visible = false
			values.visible = false
			continue
		label.visible = true
		values.visible = true
		var entry: Dictionary = rows[index]
		if label.text != entry["label"]:
			label.text = entry["label"]
		_fill_segments(values, entry["segments"])


## A segment is a glyph (hidden when the segment has none) and its text, side by side.
func _fill_segments(box: HBoxContainer, segments: Array[Dictionary]) -> void:
	while box.get_child_count() < segments.size() * 2:
		box.add_child(GlyphSegment.new())
		box.add_child(_label("", HEADER_ROW_SIZE, Color.WHITE))
	for index in box.get_child_count() >> 1:
		var glyph: GlyphSegment = box.get_child(index * 2)
		var label: Label = box.get_child(index * 2 + 1)
		if index >= segments.size():
			glyph.visible = false
			label.visible = false
			continue
		var part: Dictionary = segments[index]
		var shape: Dictionary = part.get("glyph", {})
		glyph.show_glyph(shape)
		glyph.visible = not shape.is_empty()
		label.visible = true
		if label.text != part["text"]:
			label.text = part["text"]
		var tone: Color = Header.TONES.get(part["tone"], Header.TONES["text"])
		if label.get_theme_color("font_color") != tone:
			label.add_theme_color_override("font_color", tone)


## The width the headline feed has before a line wraps: its share of the window, less the panels
## at its side, and never over the system's box except for the width its lines need (see
## feed_widths).
func feed_width() -> float:
	return feed_widths(_window_width(), _left_inset, _right_inset, Rect2() if log_over_tree() else system_box, _wanted["feed"], _wanted["traffic"])["feed"]


## The traffic feed's width, by the same rule from the right, against the controls panel only
## while the panel reaches it (_traffic_inset).
func traffic_width() -> float:
	return feed_widths(_window_width(), _left_inset, _traffic_inset, Rect2() if log_over_tree() else system_box, _wanted["feed"], _wanted["traffic"])["traffic"]


## The traffic feed's right inset for a controls panel at `controls` (an empty rect for none):
## the panel's `right_inset` only when the panel's bottom edge, with a margin, reaches below
## `feed_top` (the feed's top edge, where it sits unshifted), so the two rectangles would meet;
## else 0, and the feed keeps its place at the window's edge under the panel.
static func traffic_inset(controls: Rect2, feed_top: float, right_inset: float) -> float:
	if controls.size.y <= 0.0 or controls.end.y + FEED_MARGIN <= feed_top:
		return 0.0
	return right_inset


## The width the `rows` lines a feed shows (from `offset`) need to show whole: the widest of
## their texts (each with its tone's marker when `markers`), measured in the labels' font; 0
## without labels or lines.
func natural_width(labels: Array[Label], lines: Array[Bodies.Headline], rows: int, offset: int, describe: Callable, markers: bool) -> float:
	if labels.is_empty() or lines.is_empty():
		return 0.0
	var font := labels[0].get_theme_font("font")
	var size := labels[0].get_theme_font_size("font_size")
	var widest := 0.0
	for row in rows:
		var at := row + offset
		if at >= lines.size():
			break
		var text: String = describe.call(lines[at])
		if markers:
			text = Palette.marker(lines[at].tone) + " " + text
		widest = maxf(widest, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest


func _window_width() -> float:
	return get_viewport().get_visible_rect().size.x if get_viewport() else 1152.0


## The feeds' widths: each its FEED_SHARE of the window between the panels, less FEED_MARGIN,
## cut to the room between its own edge (past its panel) and the system's box when the box is
## there, but never below the width its own lines need (`wanted_feed`, `wanted_traffic`: a line
## is cut with an ellipsis only when the share itself is short of it, not for the box), and
## never under FEED_MIN. {feed, traffic}.
static func feed_widths(window: float, left_inset: float, right_inset: float, box: Rect2, wanted_feed: float = 0.0, wanted_traffic: float = 0.0) -> Dictionary:
	var share := maxf(FEED_MIN, (window - left_inset - right_inset) * FEED_SHARE - FEED_MARGIN)
	var feed := share
	var traffic := share
	if box.size.x > 0.0:
		feed = minf(feed, maxf(box.position.x - FEED_MARGIN - left_inset - FEED_MARGIN, wanted_feed))
		traffic = minf(traffic, maxf(window - right_inset - FEED_MARGIN - box.end.x - FEED_MARGIN, wanted_traffic))
	return {"feed": maxf(FEED_MIN, feed), "traffic": maxf(FEED_MIN, traffic)}


## Where the system's bodies are on screen (their bounding box; an empty rect for none): the
## feeds keep outside it.
func set_system_box(box: Rect2) -> void:
	system_box = box


## The height the fleet band (or its tab) takes at the window's bottom, as of the last draw.
func band_inset() -> float:
	return _inset


## The feed's labels, one per line, newest first. With a width each line is cut to one line of
## it with an ellipsis, except the line under the pointer, which shows its whole text wrapped under
## its text column. With `markers` each line is led by its tone's glyph (Palette.marker).
## `offset` lines above the newest are skipped (the log scrolled back), `limit` rows at most are
## filled (-1: every label), with a `clock` (unix time less the world's) the row under the pointer
## shows its time of day when the pointer is at its left edge (`right`: the text is right-aligned,
## its left edge is where the text starts).
func _fill(labels: Array[Label], lines: Array[Bodies.Headline], now: float, fade_time: float, color_of: Callable, describe: Callable, width: float = 0.0, markers: bool = false, plain: bool = false, offset: int = 0, clock: float = -1.0, right: bool = false, limit: int = -1) -> void:
	var measure := Callable()
	if (width > 0.0 or clock >= 0.0) and not labels.is_empty():
		var font := labels[0].get_theme_font("font")
		var size := labels[0].get_theme_font_size("font_size")
		measure = func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var hovered := _hovered_row(labels) if width > 0.0 or clock >= 0.0 else -1
	var shown := labels.size() if limit < 0 else mini(limit, labels.size())
	for row in labels.size():
		var label := labels[row]
		var at := row + offset
		if row >= shown or at >= lines.size():
			label.text = ""
			continue
		var line := lines[at]
		var text: String = describe.call(line)
		var indent := line.indent
		if markers:
			text = Palette.marker(line.tone) + " " + text
			indent += MARKER_WIDTH
		if clock >= 0.0 and row == hovered and _peeking(label, text, measure, right):
			var when := stamp(clock + line.born) + " "
			text = when + text
			indent += when.length()
		if width > 0.0:
			text = TextWrap.join(TextWrap.wrap(text, width, indent, measure)) if row == hovered else fit_line(text, width, measure)
		label.text = text
		var fade := 1.0 if plain else maxf(1.0 - Calm.beat(now - line.born) / fade_time, 0.15) * (1.0 - row * 0.05)
		label.modulate = Color(color_of.call(line.tone), fade)


## What a feed's text depends on: its lines (how many, the newest), the rows shown, the scroll,
## the width, whether it is the log, and the row under the pointer with the pointer itself (the
## hovered row wraps, and peeks at its clock by where the pointer is).
func _feed_key(labels: Array[Label], lines: Array[Bodies.Headline], rows: int, offset: int, width: float, plain: bool) -> Array:
	var hovered := _hovered_row(labels)
	return [lines.size(), lines[0].born if not lines.is_empty() else 0.0, rows, offset, width, plain, hovered, _pointer() if hovered >= 0 else Vector2.ZERO]


## What the two feeds' rows, texts and places are of, as far as it is cheap to tell: whose lines
## and how many, the newest of each, the window, the room the panels leave, the scroll, the fold,
## the pointer (the row under it wraps) and the system's box on screen to SYSTEM_BOX_STEP pixels
## (the bodies drift by fractions of a pixel a frame; the feeds' widths follow in steps). What
## the key does not hold (a fade, a name learnt late) is caught FEEDS_REFRESH apart.
func _feeds_key(world: World) -> Array:
	return [world.get_instance_id(), world.headlines.size(), world.headlines[0].born if not world.headlines.is_empty() else 0.0,
		world.messages.size(), world.messages[0].born if not world.messages.is_empty() else 0.0,
		Vector2(_window_width(), _window_height()), _inset, _left_inset, _right_inset, _traffic_inset, _header_bottom(),
		feeds_folded, feeds_tab, log_scroll.get("feed", 0), log_scroll.get("traffic", 0), _pointer(),
		(system_box.position / SYSTEM_BOX_STEP).round(), (system_box.size / SYSTEM_BOX_STEP).round()]


## What the width a feed's lines need depends on: whose lines they are, how many and the newest,
## the rows shown and the scroll (a name learnt later changes a line's text: FEED_REFILL apart
## the width is measured again whatever the key).
func _lines_key(world: World, lines: Array[Bodies.Headline], rows: int, offset: int) -> Array:
	return [world.get_instance_id(), lines.size(), lines[0].born if not lines.is_empty() else 0.0, rows, offset]


## Whether a feed's labels are refilled this frame: when its key changed, and FEED_REFILL apart
## otherwise (the fades and a peeked clock drift that little between fills). Filling lays the
## labels' text out again, the costly part of a frame at fleet scale.
func _feed_due(which: String, key: Array, real: float, every: float = FEED_REFILL) -> bool:
	if _feed_keys.get(which) == key and real - float(_feed_filled.get(which, -INF)) < every:
		return false
	_feed_keys[which] = key
	_feed_filled[which] = real
	return true


## The pointer: the viewport's, or the one a test set.
func _pointer() -> Vector2:
	if pointer_override.x >= 0.0:
		return pointer_override
	var viewport := get_viewport()
	return viewport.get_mouse_position() if viewport else Vector2(-1.0, -1.0)


## Whether the pointer is at a line's left edge: within PEEK_WIDTH of where its text starts (the
## label's left, or the text's own start when it is right-aligned).
func _peeking(label: Label, text: String, measure: Callable, right: bool) -> bool:
	var rect := label.get_global_rect()
	var start := rect.end.x - minf(measure.call(text), rect.size.x) if right else rect.position.x
	var x := _pointer().x
	return x >= start - PEEK_WIDTH * 0.5 and x <= start + PEEK_WIDTH


## A time of day with seconds, local: `19:21:05`.
static func stamp(unix: float) -> String:
	var local := int(unix) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var parts := Time.get_time_dict_from_unix_time(local)
	return "%02d:%02d:%02d" % [int(parts["hour"]), int(parts["minute"]), int(parts["second"])]


## The log box under a point: "feed", "traffic" or "" (none there, or no log over the tree).
func log_box_at(point: Vector2) -> String:
	if not log_over_tree():
		return ""
	for pair in [["feed", _feed_back], ["traffic", _traffic_back]]:
		var back: Panel = pair[1]
		if back and back.visible and back.get_global_rect().has_point(point):
			return pair[0]
	return ""


## The wheel over a log box: `lines` up (older) when positive; true when a box took it.
func scroll_log(point: Vector2, lines: int) -> bool:
	var which := log_box_at(point)
	if which.is_empty():
		return false
	scroll_log_by(which, lines)
	return true


func scroll_log_by(which: String, lines: int) -> void:
	log_scroll[which] = maxi(int(log_scroll[which]) + lines, 0)


## PageUp/PageDown page the log box under the pointer, Home shows its oldest lines, End follows
## the newest again; true when a box took the key.
func log_key(keycode: int, point: Vector2) -> bool:
	var which := log_box_at(point)
	if which.is_empty():
		return false
	match keycode:
		KEY_PAGEUP:
			scroll_log_by(which, maxi(int(_log_rows[which]) - 1, 1))
		KEY_PAGEDOWN:
			scroll_log_by(which, -maxi(int(_log_rows[which]) - 1, 1))
		KEY_HOME:
			log_scroll[which] = World.LOG_KEPT
		KEY_END:
			log_scroll[which] = 0
		_:
			return false
	return true


## A box's offset this frame: clamped to its lines less the rows shown and, scrolled back, moved
## along by the lines that came since the last frame, so the box stays put while it is read.
func log_offset(which: String, lines: Array, rows: int) -> int:
	var first: Variant = _log_first.get(which)
	if int(log_scroll[which]) > 0 and first != null:
		var came := lines.find(first)
		if came > 0:
			log_scroll[which] = int(log_scroll[which]) + came
	_log_first[which] = lines[0] if not lines.is_empty() else null
	log_scroll[which] = clampi(int(log_scroll[which]), 0, maxi(lines.size() - rows, 0))
	_log_rows[which] = rows
	return log_scroll[which]


## The feed row under the pointer, -1 when none.
func _hovered_row(labels: Array[Label]) -> int:
	var mouse := _pointer()
	if mouse.x < 0.0:
		return -1
	for row in labels.size():
		var label := labels[row]
		if label.visible and not label.text.is_empty() and label.get_global_rect().has_point(mouse):
			return row
	return -1


## The text on one line: cut with an ellipsis where it would pass `width`. The cut is estimated
## from the text's measured length and nudged, so a long line costs a few measurements, not one
## per character.
static func fit_line(text: String, width: float, measure: Callable = TextWrap.length) -> String:
	var full: float = measure.call(text)
	if width <= 0.0 or full <= width:
		return text
	var kept := clampi(int(text.length() * width / full), 0, text.length() - 1)
	while kept > 0 and measure.call(text.left(kept) + ELLIPSIS) > width:
		kept -= 1
	while kept < text.length() - 1 and measure.call(text.left(kept + 1) + ELLIPSIS) <= width:
		kept += 1
	return text.left(kept).rstrip(" ") + ELLIPSIS


## The bottom line of the feed says so when no headline has come yet or every one has long faded,
## so a quiet stream never looks like a missing feed.
func _show_quiet(world: World) -> void:
	if _headlines.is_empty() or int(log_scroll["feed"]) > 0:
		return
	var label := _headlines[0]
	if world.headlines.is_empty():
		label.text = "no headlines yet"
	elif world.time - world.headlines[0].born > HEADLINE_FADE * QUIET_AFTER:
		label.text = "quiet for " + quiet_text(world.time - world.headlines[0].born)
	else:
		return
	label.modulate = Color(1, 1, 1, QUIET_ALPHA)


static func quiet_text(seconds: float) -> String:
	var whole := int(seconds)
	if whole < 60:
		return "%ds" % whole
	if whole < 3600:
		return "%dm" % (whole / 60)
	return "%dh%02dm" % [whole / 3600, (whole % 3600) / 60]


func _header_box() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = HEADER_FILL
	style.border_color = HEADER_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 10
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 7
	return style


func _backdrop() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = BACKDROP
	style.set_content_margin_all(24)
	return style


func _label(text: String, size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", monospace(bold))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ControlsPanel
extends PanelContainer
## The controls panel at the right edge: the ARMED badge, the selection, each control
## group's live lines and a plain button per control (its dashboard key first) with the fired
## control's outcome under it, the jobs on the
## selected node, the confirm box while an arm is pending (the server's confirm text, the exact
## command the fire runs, the countdown, a reason line when the control takes one, FIRE and CANCEL),
## the output pane (a highlighted build's log as it grows, or the whole answer of the control fired
## last; `[` and `]` page it), the notice and the server's trouble; the key hints sit under the title. The panel is as tall as its content, at most the window's
## height above the fleet band; taller content scrolls (the wheel, PageUp/PageDown, Home/End),
## and the confirm box of an arm or the outcome of a fire scrolls into view by itself. Every
## line wraps at the panel's width, a button clips its caption (the whole text in its tooltip),
## and an outcome shows at most OUTCOME_LINES lines (the whole text is in the feed). Plain and
## operator-grade: no motion in the action path. The desk decides; this only draws it and emits
## the requests.

signal requested(path: String, body: Dictionary)
## The panel opened or closed (by its key or its tab).
signal toggled(open: bool)
## Esc pressed inside the reason line: the owner closes the topmost thing (the confirm box).
signal escaped
## A job row clicked: the job's facts (JobFacts.of), after the server was asked to select it.
signal job_picked(job: Dictionary)
## The operator let go of the handle: the panel's width now (for the owner to remember).
signal width_changed(width: float)
## A click on one of the server card's type badges: the owner opens the instance-type panel on it.
signal server_type_picked(type: String)

## The panel's width to start with; the operator drags its left edge between MIN_WIDTH and
## MAX_SHARE of the window (the owner remembers the result).
const WIDTH := 296.0
const MIN_WIDTH := 220.0
const MAX_SHARE := 0.6
## The drag handle's width, centred on the panel's left edge.
const HANDLE := 8.0
const MARGIN := 10.0
## The tab at the panel's edge: always drawn, it names the keys and opens or closes the panel.
const TAB_SIZE := Vector2(150.0, 20.0)
const TAB_CLOSED := "◂ c controls · l list"
const TAB_OPEN := "▸ c close"
const TAB_VIEW_ONLY := "◂ l list"
## Whether the panel is offered at all (not with `--view-only`): its key and its tab open it.
var offered := true:
	set(value):
		offered = value
		if not offered:
			visible = false
		_layout_tab()
const TITLE := "CONTROLS"
const JOB_ROWS := 6
## Lines an outcome shows under its control before an ellipsis (the whole text is in the feed).
const OUTCOME_LINES := 3
## The groups drawn as a card in place of their lines (see _group_card_of).
const CARD_GROUPS := ["heal", "autovon"]
## Pixels a page key leaves of the previous page.
const PAGE_OVERLAP := 20.0
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const FILL := Color(0.02, 0.02, 0.06, 0.78)
const EDGE := Color(0.78, 0.74, 1.0, 0.35)
const CONFIRM_FILL := Color(0.16, 0.05, 0.05, 0.9)
const TONES := {"armed": Color("ff5d5d"), "dim": Color(1, 1, 1, 0.45), "warn": Color("ffd27f"), "error": Color("ff5d5d")}
## The reason line's own prompt, when the control names none.
const REASON_PLACEHOLDER := "reason (optional, goes in the drain)"
const FOOTER := "c closes · a ARMED · key arms, again fires · esc · pgup/pgdn · [ ] output · \\ follows · a click or ↑↓⏎ picks a job · y copies the id"

var desk := ControlDesk.new()
## Whether a control server was named on the command line; the panel opens either way and says so.
var configured := true
var _inset := 0.0
## The panel's height: its content's, at most the window's above the band (see _fit).
var _height := 10000.0
var _scroll := ScrollContainer.new()
var _column := VBoxContainer.new()
## What scrolls into view when it appears: the confirm box of an arm, the outcome of a fire.
var _reveal: Control = null
var _reveal_token := ""
var _reveal_frames := 0
## The tab: a sibling of the panel on the HUD (a child would hide with it), placed by _layout_tab().
var tab: Button
## The handle on the panel's left edge, a sibling too (the panel container would lay a child out):
## dragging it widens or narrows the panel, see _on_handle_input.
var handle: Control
## The panel's width now: WIDTH, or where the handle was dragged (the owner may set a remembered one).
var width := WIDTH
## The pointer's x and the width when the handle was pressed; x below 0 while nothing drags.
var _drag_from := Vector2(-1.0, 0.0)
var _title_row := HBoxContainer.new()
var _badges: Array[Label] = []
var _cluster := Label.new()
## What is highlighted and its read-only facts; the groups below are that kind's.
var highlight_label := Label.new()
var facts_label := Label.new()
## A body's facts drawn (FactCard) in place of the fact lines, when main hands the panel its numbers: a
## slurm node's (HostFacts) or a Gradient worker's (WorkerFacts).
var card := FactCard.new()
var card_kind := ""
var card_data := {}
## The merge queue an evaluation stands in, drawn under its card (QueueFacts.card with its entry outlined).
var queue_card := FactCard.new()
var _groups := VBoxContainer.new()
var _group_titles: Array[Label] = []
var _group_lines: Array[Label] = []
## A group drawn as a card in place of its lines, by group id: the HEAL group's (HealFacts).
var group_cards := {}
var action_buttons := {}
## The outcome line under each control's button, by control id (shown for the one fired last).
var outcome_labels := {}
var _action_ids: Array[String] = []
var _jobs_title := Label.new()
var _jobs := VBoxContainer.new()
var job_tiles: Array[JobTile] = []
## The keyboard's cursor among the tiles (-1: none).
var job_cursor := -1
## The node the tiles belong to (the cursor leaves with it).
var _jobs_node := ""
## The owner's lookup of the build a job builds: its facts -> the view's "<evaluation>/<build>", "" for none.
var build_of := Callable()
## The hover box beside the glyph under the pointer (or the tile under the keyboard cursor); the
## owner mounts it beside the panel. What it is on and since when.
var hover_box := HoverBox.new()
var _hover_key := ""
var _hover_since := 0.0
## Where the pointer was last seen (the motion events, as the GUI's own hit-testing sees them).
var _pointer := Vector2(-1.0, -1.0)
## The hover target shown last, kept while the box keeps for the pointer (on the box, crossing to
## it, or within its grace), so the box can be reached and clicked.
var _hover_last := {}
## The server's selected job, when it is on the highlighted node.
var job_card := FactCard.new()
## The fleet feed's jobs by id (what each builds now, its activity, its log size).
var fleet_jobs := {}
## The whole text of one thing: a highlighted build's log, the fired control's answer.
var output := OutputPane.new()
var confirm_box := PanelContainer.new()
var confirm_label := Label.new()
var runs_label := Label.new()
## The confirm box's copy button for the command the control runs.
var runs_copy := CopyButton.new()
var _runs := ""
var countdown_label := Label.new()
var reason_edit := LineEdit.new()
## The instance type picked on a worker card, and the arm its text box was filled for.
var picked_type := ""
var _prefilled := ""
const INSTANCE_CONTROL := "set_instance_type"
var fire_button: Button
var cancel_button: Button
var notice_label := Label.new()
var status_label := Label.new()


func _init() -> void:
	name = "ControlsPanel"
	add_theme_stylebox_override("panel", _box(FILL, EDGE))
	custom_minimum_size = Vector2(width, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	_build_tab()
	_build_handle()
	visibility_changed.connect(_on_visibility_changed)
	var scroll := _scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := _column
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	scroll.add_child(column)
	_title_row.add_child(_label(TITLE, 11, DetectionOverlay.ACCENT, true))
	for _i in 4:
		var badge := _label("", 10, TEXT, true)
		badge.visible = false
		_badges.append(badge)
		_title_row.add_child(badge)
	column.add_child(_title_row)
	var hints := _label(FOOTER, 9, DIM)
	hints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hints)
	_style(_cluster, 9, DIM)
	_cluster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style(highlight_label, 10, DetectionOverlay.ACCENT, true)
	highlight_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style(facts_label, 9, DIM)
	facts_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_cluster)
	column.add_child(highlight_label)
	column.add_child(facts_label)
	column.add_child(card)
	card.cell_clicked.connect(_on_card_cell)
	column.add_child(queue_card)
	_groups.add_theme_constant_override("separation", 3)
	column.add_child(_groups)
	column.add_child(output)
	_style(_jobs_title, 9, DIM)
	_jobs_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_jobs_title)
	_jobs.add_theme_constant_override("separation", 3)
	column.add_child(_jobs)
	column.add_child(job_card)
	_build_confirm_box()
	column.add_child(confirm_box)
	_style(notice_label, 10, TEXT)
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(notice_label)
	_style(status_label, 9, TONES["error"])
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.max_lines_visible = 2
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(status_label)


## The rectangle at the right edge, anchored to the viewport's top right; set again once in the
## tree, since anchors applied before a parent exists measure a zero-sized parent.
func _ready() -> void:
	_layout()


func _layout() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	custom_minimum_size.x = width
	offset_left = -width - MARGIN
	offset_right = -MARGIN
	offset_top = MARGIN
	offset_bottom = MARGIN + _height
	_layout_handle()


## The width the panel may have in a window `window_width` wide: MIN_WIDTH up to MAX_SHARE of it.
static func clamp_width(wanted: float, window_width: float) -> float:
	return clampf(wanted, MIN_WIDTH, maxf(MIN_WIDTH, window_width * MAX_SHARE))


## Gives the panel this width (held within the window) and lays it, its tab and its handle again;
## the lines wrap at the new width on the next draw.
func set_width(wanted: float) -> void:
	var window := get_viewport_rect().size.x if is_inside_tree() else 1152.0
	width = clamp_width(wanted, window)
	_layout()
	_layout_tab()
	_fit()


## The fleet band's height: the panel stops above it.
func set_inset(bottom: float) -> void:
	_inset = bottom
	_fit()


## The panel's height for its content: the content's own, at most the window's above the band
## and the margins.
static func fit_height(content: float, window: float, inset: float) -> float:
	return clampf(content, 0.0, maxf(0.0, window - inset - 2.0 * MARGIN))


## The scroll position that keeps the content in view: never past its end.
static func scroll_clamp(target: float, content: float, visible: float) -> float:
	return clampf(target, 0.0, maxf(0.0, content - visible))


## Sizes the panel to its content (measured as laid out last frame) and the window.
func _fit() -> void:
	if not is_inside_tree():
		return
	var content := _column.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y
	var height := fit_height(content, get_viewport_rect().size.y, _inset)
	if absf(height - _height) > 0.5:
		_height = height
		offset_bottom = offset_top + height
		_layout_handle()


func content_height() -> float:
	return _column.get_combined_minimum_size().y


func scroll_to(target: float) -> void:
	_scroll.scroll_vertical = int(scroll_clamp(target, content_height(), _scroll.size.y))


## PageUp and PageDown scroll the panel a page, Home and End to its ends; true when the key was
## taken.
func scroll_key(keycode: int) -> bool:
	var page := maxf(_scroll.size.y - PAGE_OVERLAP, PAGE_OVERLAP)
	match keycode:
		KEY_PAGEUP:
			scroll_to(_scroll.scroll_vertical - page)
		KEY_PAGEDOWN:
			scroll_to(_scroll.scroll_vertical + page)
		KEY_HOME:
			scroll_to(0.0)
		KEY_END:
			scroll_to(content_height())
		_:
			return false
	return true


## `[` and `]` page the output pane while it shows, `\` flips its follow toggle; true when the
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


## The output pane shows a whole text: a build's log so far (live, done or failed) or the answer of
## the fired control; the note joins the line count.
func show_output(caption: String, text: String, state: String, note: String = "", source: Dictionary = {}) -> void:
	output.show_text(caption, text, state, note, source)


## A window of a text lands in the output pane (a log's from the bridge, an answer's from the
## server); the pane asks for more through `output.chunk_wanted` as the view nears an edge.
func show_window(caption: String, source: Dictionary, document: Dictionary, state: String, note: String = "") -> void:
	output.show_window(caption, source, document, state, note)


func clear_output() -> void:
	output.clear()


## The fleet feed's jobs, for the job rows and the job card.
func set_fleet_jobs(jobs: Array) -> void:
	fleet_jobs = {}
	for job in jobs:
		if job is Fleet.Job:
			fleet_jobs[job.id] = job


## Esc inside the reason line goes to the owner's universal Esc (it cancels the arm).
func _on_reason_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		reason_edit.accept_event()
		escaped.emit()


## Opens or closes the panel (the key `c`, the tab); the tab follows.
func toggle() -> void:
	if not offered:
		return
	visible = not visible
	toggled.emit(visible)


## Hidden, the panel lets go of the keyboard focus (the reason line), so the keys reach the view
## again; the tab moves to the edge the panel now has.
func _on_visibility_changed() -> void:
	hover_box.hide_box()
	_hover_key = ""
	if not visible and is_inside_tree():
		get_viewport().gui_release_focus()
	_layout_tab()
	_layout_handle()


## The tab: at the window's right edge while the panel is closed, at the panel's left edge (its
## handle) while open; the text names the keys. Readable at a laptop's DPI, small otherwise.
func _build_tab() -> void:
	tab = Button.new()
	tab.name = "ControlsTab"
	tab.focus_mode = Control.FOCUS_NONE
	tab.custom_minimum_size = TAB_SIZE
	tab.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tab.add_theme_font_override("font", Hud.monospace(true))
	tab.add_theme_font_size_override("font_size", 10)
	tab.add_theme_color_override("font_color", DetectionOverlay.ACCENT)
	tab.add_theme_color_override("font_hover_color", TEXT)
	tab.add_theme_color_override("font_pressed_color", TEXT)
	tab.add_theme_stylebox_override("normal", _tab_box(Color(0.02, 0.02, 0.06, 0.82)))
	tab.add_theme_stylebox_override("hover", _tab_box(Color(0.1, 0.1, 0.2, 0.92)))
	tab.add_theme_stylebox_override("pressed", _tab_box(Color(0.14, 0.14, 0.26, 0.95)))
	tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	tab.pressed.connect(toggle)
	_layout_tab()


func _layout_tab() -> void:
	if tab == null:
		return
	tab.text = TAB_OPEN if visible else TAB_CLOSED if offered else TAB_VIEW_ONLY
	tab.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tab.offset_top = MARGIN
	tab.offset_bottom = MARGIN + TAB_SIZE.y
	tab.offset_right = (offset_left - 2.0) if visible else -MARGIN
	tab.offset_left = tab.offset_right - TAB_SIZE.x


## The handle: a thin strip over the panel's left edge under the tab, the resize cursor on it, a
## faint line drawn down its middle.
func _build_handle() -> void:
	handle = Control.new()
	handle.name = "ControlsHandle"
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	handle.gui_input.connect(_on_handle_input)
	handle.draw.connect(_draw_handle)
	_layout_handle()


func _layout_handle() -> void:
	if handle == null:
		return
	handle.visible = visible
	handle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	handle.offset_left = offset_left - HANDLE / 2.0
	handle.offset_right = offset_left + HANDLE / 2.0
	handle.offset_top = MARGIN + TAB_SIZE.y + 4.0
	handle.offset_bottom = offset_bottom


func _draw_handle() -> void:
	var lit := _drag_from.x >= 0.0
	handle.draw_rect(Rect2(HANDLE / 2.0 - 1.0, 0.0, 2.0, handle.size.y), Color(DetectionOverlay.ACCENT, 0.8 if lit else 0.3))


## A press on the handle starts a drag and the width follows the pointer (the panel hangs from the
## window's right edge, so a pull to the left widens it); the release tells the owner the width.
func _on_handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_from = Vector2(event.global_position.x, width)
		elif _drag_from.x >= 0.0:
			_drag_from.x = -1.0
			width_changed.emit(width)
		handle.queue_redraw()
		handle.accept_event()
	elif event is InputEventMouseMotion and _drag_from.x >= 0.0:
		set_width(_drag_from.y + (_drag_from.x - event.global_position.x))
		handle.accept_event()


static func _tab_box(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(DetectionOverlay.ACCENT, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style


## A key while the panel shows: consumed when the desk handles it (its request goes out).
func key_press(key: String, now: float) -> bool:
	if not desk.handles(key):
		return false
	send(desk.press(key, now))
	return true


func send(request: Dictionary) -> void:
	if not request.is_empty():
		requested.emit(request["path"], request["body"])


## Once a frame while visible: everything on the panel follows the desk.
func refresh(now: float, failing_for: float = 0.0) -> void:
	desk.tick(now)
	var controls := desk.controls
	_show_badges(desk.badges(now))
	_cluster.text = controls.cluster if controls.cluster else "" if desk.quiet(configured) else "waiting for the control server"
	_cluster.visible = _cluster.text != ""
	var card_ := card_shown()
	highlight_label.text = desk.header_text()
	highlight_label.visible = not card_
	var facts := desk.facts()
	facts_label.text = "\n".join(facts)
	facts_label.visible = not facts.is_empty() and not card_
	card.visible = card_
	if card_:
		var shown_card := _card_of(controls)
		if not shown_card.is_empty():
			shown_card["copy"] = copy_of(card_kind, card_data)
		card.show_card(shown_card)
	var extra := _extra_card_of() if card_ else {}
	queue_card.visible = not extra.is_empty()
	if queue_card.visible:
		queue_card.show_card(extra)
	_show_groups(desk.groups(), now)
	_show_jobs(controls, desk.shows_node_jobs())
	_show_confirm(now)
	var notice := desk.notice_text(now)
	notice_label.text = notice
	notice_label.visible = notice != ""
	notice_label.add_theme_color_override("font_color", TONES["error"] if desk.notice_error else TEXT)
	var status := desk.status_text(failing_for, configured)
	status_label.text = status
	status_label.tooltip_text = status
	status_label.add_theme_color_override("font_color", TONES["dim"] if desk.quiet(configured) else TONES["error"])
	status_label.visible = status != ""
	_fit()
	_reveal_new(now)
	_track_hover(now, _pointer)


## The pointer's place, from its motion events.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position


## What the hover box would show for the pointer at `mouse` (global; negative = no pointer seen):
## {key, lines, rect} for the job tile or the card cell under it, else for the tile under the
## keyboard cursor; the target shown last while the shown box keeps for the pointer
## (HoverBox.keeps); {} for none.
func hover_target(mouse: Vector2, now: float = CopyButton.now_()) -> Dictionary:
	if not visible:
		return {}
	if mouse.x >= 0.0 and mouse.y >= 0.0 and hover_box.keeps(mouse, now):
		return _hover_last
	for button in copy_buttons() + [output.follow_button]:
		if _shown(button) and button.get_global_rect().has_point(mouse):
			return {"key": "button:%d" % button.get_instance_id(), "lines": button.tip(), "rect": button.get_global_rect()}
	for tile in job_tiles:
		if tile.visible and tile.get_global_rect().has_point(mouse):
			return {"key": "tile:%s" % tile.facts.get("id", ""), "lines": tile.tip, "rect": tile.get_global_rect()}
	for card_ in [card, queue_card, job_card] + group_cards.values():
		if card_.visible and card_.get_global_rect().has_point(mouse):
			var cell: Dictionary = card_.cell_at(mouse - card_.global_position)
			if not cell.is_empty():
				return {"key": "%s:%s" % [card_.get_instance_id(), cell["key"]], "lines": cell["lines"], "rect": Rect2(card_.global_position + cell["rect"].position, cell["rect"].size)}
	if job_cursor >= 0 and job_cursor < job_tiles.size() and job_tiles[job_cursor].visible:
		var tile := job_tiles[job_cursor]
		return {"key": "cursor:%s" % tile.facts.get("id", ""), "lines": tile.tip, "rect": tile.get_global_rect()}
	return {}


## The hover box follows the target: it shows once the pointer has dwelt on one thing for
## HoverBox.DWELL seconds (the keyboard cursor counts as dwelling), stays put while the glyph does
## (it moves only with the glyph), and goes once the target changes or is gone and the box no
## longer keeps for the pointer (HoverBox.keeps: on the box, crossing to it, or its grace).
func _track_hover(now: float, mouse: Vector2) -> void:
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


## A body's numbers for its card ("", {} for a body without one): the card shows while the highlighted
## body is that one.
func show_card(kind: String, data: Dictionary) -> void:
	card_kind = kind
	card_data = data


func card_shown() -> bool:
	if card_kind == "" or card_data.is_empty() or desk.highlight["kind"] != card_kind:
		return false
	return str(card_data.get("id", card_data.get("name", ""))) == str(desk.highlight["id"])


## The panel's copy buttons: the cards', the output pane's, the confirm box's.
func copy_buttons() -> Array:
	var buttons := [card.copy_button, queue_card.copy_button, job_card.copy_button, output.copy_all, output.copy_page, runs_copy]
	for group_card in group_cards.values():
		buttons.append(group_card.copy_button)
	return buttons


## Whether `control` and its parents up to the panel are visible (the tree may not be built).
func _shown(control: Control) -> bool:
	var node: Node = control
	while node != null and node != self:
		if node is CanvasItem and not node.visible:
			return false
		node = node.get_parent()
	return visible


## What a card's copy button takes for a body of `kind` ({} for a body with nothing to copy):
## the build's id, the evaluation's, the exec job's, the worker's, the host's name, the cache's,
## the source's, the server's link, the slurm job's id with its whole name.
static func copy_of(kind: String, data: Dictionary) -> Dictionary:
	match kind:
		"build":
			return {"what": "the build's id", "text": str(data.get("build_id", ""))}
		"evaluation":
			return {"what": "the evaluation's id", "text": str(data.get("id", ""))}
		"exec":
			return {"what": "the exec job's id", "text": str(data.get("id", "")).trim_prefix("exec:")}
		"worker":
			return {"what": "the worker's id", "text": str(data.get("id", data.get("name", "")))}
		"moon":
			return {"what": "the host's name", "text": str(data.get("name", ""))}
		"cache":
			return {"what": "the cache's name", "text": str(data.get("name", ""))}
		"beacon":
			return {"what": "the source's name", "text": str(data.get("name", ""))}
		"sun":
			return {"what": "the server's link", "text": str(data.get("link", ""))}
		"job":
			return {"what": "the job's id and name", "text": ("%s %s" % [data.get("id", ""), data.get("name", "")]).strip_edges()}
		"queue":
			return {"what": "the repository", "text": str(data.get("repo", ""))}
	return {}


## `y`: copies the shown card's id (the highlighted body's, else the selected job's); what it
## copied, "" for nothing.
func copy_shown() -> String:
	for card_ in [card, queue_card, job_card]:
		if card_.visible and card_.copy_button.visible and card_.copy_button.copy():
			return card_.copy_button.what
	return ""


## The card for the highlighted body, SELECTED when the server holds that body.
func _card_of(controls: Controls) -> Dictionary:
	var id: String = desk.highlight["id"]
	match card_kind:
		"moon":
			return HostFacts.card(card_data, controls.inspection_of(id), controls.selected_node == id)
		"worker":
			return WorkerFacts.card(card_data, controls.selected_kind == "worker" and controls.selected_id == id, controls.selected_node, picked_type)
		"sun":
			return ServerFacts.card(card_data)
		"exec":
			return ExecFacts.card(card_data, controls.selected_kind == "exec" and controls.selected_id == id, HealFacts.verdict_of(controls.heal, "exec", [id]))
		"cache":
			return CacheFacts.card(card_data)
		"evaluation":
			return EvaluationFacts.card(card_data, controls.selected_kind == "evaluation" and controls.selected_id == id)
		"build":
			return BuildFacts.card(card_data, controls.selected_kind == "build" and controls.selected_id == id,
				HealFacts.verdict_of(controls.heal, "build", [card_data.get("derivation_build", ""), card_data.get("build_id", "")]))
		"beacon":
			return BeaconFacts.card(card_data)
		"queue":
			var selected := controls.selected_kind == "queue" and controls.selected_id == id
			var picked := desk.pick_number(id)
			return QueueFacts.card(card_data, selected, controls.autovon, picked if picked > 0 else (controls.selected_pr if selected else 0))
	return {}


## A second card under the body's: the merge queue an evaluation stands in, its entry outlined
## ({} for every other body).
func _extra_card_of() -> Dictionary:
	if card_kind == "evaluation":
		var link: Dictionary = card_data.get("queue", {})
		if not link.is_empty():
			return QueueFacts.card(link.get("queue", {}), false, {}, int(link.get("entry", {}).get("number", 0)))
	return {}


## A group's drawn card ({} for one with none, or none to draw: its lines show then): the HEAL
## group's is the healer's numbers from the snapshot.
func _group_card_of(group: Controls.Group) -> Dictionary:
	if group.id == "heal":
		return HealFacts.card(desk.controls.heal)
	if group.id == "autovon":
		return AutovonFacts.card(desk.controls.autovon)
	return {}


## A click on a cell of the body's card: on a merge queue's lane (its first row) the tile's entry
## is picked and the server asked to hold it (ControlDesk.pick_entry); on a worker's pool tile
## the host is picked as the server's node (the node controls' target); on a worker's type
## badge the instance type is picked for the instance-type control (its text box takes it); on
## the server's type badge the owner is told (it opens the instance-type panel on that type).
func _on_card_cell(key: String, now: float = -1.0) -> void:
	var parts := key.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return
	var row := int(parts[0])
	var index := int(parts[1])
	match card_kind:
		"queue":
			var entries: Array = card_data.get("entries", [])
			if row != 0 or index < 0 or index >= entries.size():
				return
			send(desk.pick_entry(str(card_data.get("id", "")), str(card_data.get("label", card_data.get("id", ""))), entries[index]))
		"sun":
			var sun_rows: Array = card.card.get("rows", [])
			if row >= 0 and row < sun_rows.size() and str(sun_rows[row].get("label", "")) == "type":
				var types: Array = sun_rows[row].get("values", [])
				if index >= 0 and index < types.size():
					server_type_picked.emit(str(types[index]))
		"worker":
			var rows: Array = card.card.get("rows", [])
			if row < 0 or row >= rows.size():
				return
			match str(rows[row].get("label", "")):
				"pool":
					var names: PackedStringArray = card_data.get("pool_names", PackedStringArray())
					if index >= 0 and index < names.size():
						send(desk.select_node(names[index]))
				"type":
					var values: Array = rows[row].get("values", rows[row].get("items", []))
					if index >= 0 and index < values.size():
						pick_type(str(values[index]), ApiSource.now() if now < 0.0 else now)


## The instance type picked on the worker card ("" for none): the instance-type control's text
## box takes it when its arm opens, and at once while one is open.
func pick_type(type: String, now: float) -> void:
	picked_type = "" if picked_type == type else type
	var open := desk.open_pending(now)
	if open != null and open.id == INSTANCE_CONTROL and open.reason:
		reason_edit.text = picked_type
		desk.reason = picked_type


## When an arm's confirm box or a fire's outcome appears, it scrolls into view (two frames on,
## once the layout holds it); the operator's own scrolling is left alone otherwise.
func _reveal_new(now: float) -> void:
	var open := desk.open_pending(now)
	var token := ""
	var target: Control = null
	if open != null:
		token = "arm:%s" % open.id
		target = confirm_box
	elif not desk.fired.is_empty() and outcome_labels.has(desk.fired["id"]):
		token = "fire:%s:%s:%s" % [desk.fired["id"], desk.fired["at"], desk.fired["done"]]
		target = outcome_labels[desk.fired["id"]]
	if token != _reveal_token:
		_reveal_token = token
		_reveal = target
		_reveal_frames = 2 if target != null else 0
	if _reveal != null and _reveal_frames > 0:
		_reveal_frames -= 1
		if _reveal_frames == 0 and is_inside_tree() and _reveal.is_visible_in_tree():
			_scroll.ensure_control_visible(_reveal)


func badge_texts() -> PackedStringArray:
	var texts := PackedStringArray()
	for badge in _badges:
		if badge.visible:
			texts.append(badge.text)
	return texts


func button_captions() -> PackedStringArray:
	var captions := PackedStringArray()
	for id in _action_ids:
		captions.append(action_buttons[id].text)
	return captions


func _show_badges(badges: Array[Dictionary]) -> void:
	for index in _badges.size():
		var shown := index < badges.size()
		_badges[index].visible = shown
		if shown:
			_badges[index].text = badges[index]["text"]
			_badges[index].add_theme_color_override("font_color", TONES.get(badges[index]["tone"], TEXT))


## The shown groups (the highlighted kind's) with their titles, live lines and buttons: rebuilt
## when the set of controls changes, updated otherwise.
func _show_groups(groups: Array[Controls.Group], now: float) -> void:
	var ids: Array[String] = []
	var actions: Array[Controls.Action] = []
	for group in groups:
		for action in group.actions:
			ids.append(action.id)
			actions.append(action)
	if ids != _action_ids or groups.size() != _group_titles.size():
		_rebuild_groups(groups)
	for index in groups.size():
		var group := groups[index]
		_group_titles[index].text = group.title
		_group_lines[index].text = "\n".join(group.lines)
		var drawn := false
		if group_cards.has(group.id):
			var group_card: FactCard = group_cards[group.id]
			group_card.show_card(_group_card_of(group))
			drawn = not group_card.card.is_empty()
			group_card.visible = drawn
		_group_lines[index].visible = not group.lines.is_empty() and not card_shown() and not drawn
	var open := desk.open_pending(now)
	for action in actions:
		var button: Button = action_buttons[action.id]
		var armed := open != null and open.id == action.id
		button.text = "%s  FIRE %s (%.0f s)" % [action.key, action.label, ceilf(open.left(now))] if armed else action.caption()
		button.disabled = not desk.usable(action) and not armed
		button.tooltip_text = desk.usable_hint(action)
		var fill := Color(TONES["armed"], 0.35) if armed else (Color(TONES["error"], 0.16) if action.elevated else Color(1, 1, 1, 0.06))
		var edge := Color(TONES["armed"], 0.9) if armed else (Color(TONES["error"], 0.7) if action.elevated else Color(1, 1, 1, 0.18))
		button.add_theme_stylebox_override("normal", _box(fill, edge))
		var outcome: Label = outcome_labels[action.id]
		var outcome_text := desk.outcome_text(action.id, now)
		outcome.text = "↳ %s" % outcome_text if outcome_text else ""
		outcome.visible = outcome_text != ""
		outcome.add_theme_color_override("font_color", TONES["error"] if desk.outcome_error(action.id) else TEXT)


func _rebuild_groups(groups: Array[Controls.Group]) -> void:
	for child in _groups.get_children():
		_groups.remove_child(child)
		child.free()
	_group_titles.clear()
	_group_lines.clear()
	group_cards.clear()
	action_buttons.clear()
	outcome_labels.clear()
	_action_ids.clear()
	for group in groups:
		var title := _label(group.title, 9, DetectionOverlay.ACCENT, true)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_group_titles.append(title)
		_groups.add_child(title)
		var lines := _label("", 9, DIM)
		lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_group_lines.append(lines)
		_groups.add_child(lines)
		if group.id in CARD_GROUPS:
			var group_card := FactCard.new()
			group_card.visible = false
			group_cards[group.id] = group_card
			_groups.add_child(group_card)
		for action in group.actions:
			var button := _button(action.caption(), 10)
			button.pressed.connect(func() -> void: send(desk.activate(action.id, ApiSource.now())))
			action_buttons[action.id] = button
			_action_ids.append(action.id)
			_groups.add_child(button)
			var outcome := _label("", 9, TEXT)
			outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			outcome.max_lines_visible = OUTCOME_LINES
			outcome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			outcome.visible = false
			outcome_labels[action.id] = outcome
			_groups.add_child(outcome)


## The jobs on the highlighted host: a drawn tile each (JobTile: the state's glyph in its colour,
## the job's id, state and elapsed time, an elapsed bar against the longest job in sight, a build
## pip when the view knows the build the job builds, the whole name wrapped with what the job
## builds or does). A click, or Up/Down and Enter, selects the job on the server and hands the job
## to the owner (`job_picked`: it follows the build the job builds when the view knows it). The
## server's selected job is outlined and gets a card under the tiles. Shown while the panel is on a
## fleet host.
func _show_jobs(controls: Controls, shown_kind: bool) -> void:
	var jobs: Array[Dictionary] = []
	var node: String = desk.highlight["id"] if shown_kind else ""
	if node:
		jobs = controls.jobs_on(node)
	if node != _jobs_node:
		_jobs_node = node
		job_cursor = -1
	_jobs_title.text = "jobs on %s" % node
	_jobs_title.visible = controls.known() and shown_kind and not card_shown()
	while job_tiles.size() < mini(jobs.size(), JOB_ROWS):
		var tile := JobTile.new()
		tile.pressed.connect(_pick_job.bind(job_tiles.size()))
		job_tiles.append(tile)
		_jobs.add_child(tile)
	var shown_jobs: Array[Dictionary] = []
	for index in mini(jobs.size(), JOB_ROWS):
		shown_jobs.append(JobFacts.of(jobs[index], fleet_jobs.get(jobs[index]["id"])))
	var horizon := JobFacts.horizon(shown_jobs, fleet_jobs)
	if job_cursor >= shown_jobs.size():
		job_cursor = -1
	var picked := {}
	for index in job_tiles.size():
		var shown := index < shown_jobs.size()
		job_tiles[index].visible = shown
		if shown:
			var facts := shown_jobs[index]
			var selected: bool = facts["id"] == controls.selected_job
			var build := str(build_of.call(facts)) if build_of.is_valid() else ""
			job_tiles[index].show_job(facts, selected, index == job_cursor, JobFacts.elapsed_of(facts) / horizon, build)
			if selected:
				picked = facts
	job_card.visible = not picked.is_empty() and controls.known() and shown_kind
	if job_card.visible:
		var picked_card := JobFacts.card(picked, true)
		picked_card["copy"] = copy_of("job", picked)
		job_card.show_card(picked_card)


## A tile clicked (or entered from the keyboard): the server is asked to select the job and the
## owner gets the job's facts.
func _pick_job(index: int) -> void:
	if index < 0 or index >= job_tiles.size() or not job_tiles[index].visible:
		return
	job_cursor = index
	var facts: Dictionary = job_tiles[index].facts
	send(desk.select_job(str(facts.get("id", ""))))
	job_picked.emit(facts)


## The keyboard among the job tiles while they show: Up/Down and Tab move the cursor (wrapping),
## Enter picks the tile under it (the first when none is). True when the key was taken.
func job_key(keycode: int) -> bool:
	var count := 0
	for tile in job_tiles:
		if tile.visible:
			count += 1
	if count == 0:
		return false
	match keycode:
		KEY_DOWN, KEY_TAB:
			job_cursor = (job_cursor + 1) % count
		KEY_UP:
			job_cursor = (job_cursor - 1 + count) % count if job_cursor >= 0 else count - 1
		KEY_ENTER, KEY_KP_ENTER:
			_pick_job(maxi(job_cursor, 0))
			return true
		_:
			return false
	for index in job_tiles.size():
		job_tiles[index].cursor = index == job_cursor
		job_tiles[index].queue_redraw()
	return true


func _build_confirm_box() -> void:
	confirm_box.add_theme_stylebox_override("panel", _box(CONFIRM_FILL, TONES["armed"]))
	confirm_box.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	confirm_box.add_child(column)
	var confirm_title := _label("CONFIRM", 10, TONES["armed"], true)
	confirm_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(confirm_title)
	_style(confirm_label, 10, TEXT)
	confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(confirm_label)
	_style(runs_label, 9, TONES["warn"])
	runs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	runs_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var runs_row := HBoxContainer.new()
	runs_row.add_theme_constant_override("separation", 4)
	runs_row.add_child(runs_label)
	runs_copy.what = "the command"
	runs_copy.text_of = func() -> String: return _runs
	runs_copy.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	runs_row.add_child(runs_copy)
	column.add_child(runs_row)
	_style(countdown_label, 10, TEXT, true)
	countdown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(countdown_label)
	reason_edit.placeholder_text = REASON_PLACEHOLDER
	reason_edit.add_theme_font_override("font", Hud.monospace())
	reason_edit.add_theme_font_size_override("font_size", 10)
	reason_edit.text_changed.connect(func(text: String) -> void: desk.reason = text)
	reason_edit.text_submitted.connect(func(_text: String) -> void: send(desk.fire(ApiSource.now())))
	reason_edit.gui_input.connect(_on_reason_input)
	column.add_child(reason_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	fire_button = _button("FIRE", 11)
	fire_button.add_theme_stylebox_override("normal", _box(Color(TONES["armed"], 0.5), TONES["armed"]))
	fire_button.pressed.connect(func() -> void: send(desk.fire(ApiSource.now())))
	cancel_button = _button("CANCEL (esc)", 11)
	cancel_button.pressed.connect(func() -> void: desk.cancel(ApiSource.now()))
	row.add_child(fire_button)
	row.add_child(cancel_button)
	column.add_child(row)


func _show_confirm(now: float) -> void:
	var open := desk.open_pending(now)
	confirm_box.visible = open != null
	if open == null:
		if reason_edit.text != "":
			reason_edit.text = ""
		return
	var token := "%s:%f" % [open.id, open.since]
	if token != _prefilled and open.id == INSTANCE_CONTROL and open.reason and picked_type and reason_edit.text == "":
		reason_edit.text = picked_type
		desk.reason = picked_type
	_prefilled = token
	confirm_label.text = open.confirm
	runs_label.text = "runs: %s" % open.runs if open.runs else "runs: (the server named no command)"
	_runs = open.runs
	runs_copy.visible = open.runs != ""
	countdown_label.text = ControlDesk.countdown_text(open, now)
	reason_edit.visible = open.reason
	reason_edit.placeholder_text = open.prompt if open.prompt else REASON_PLACEHOLDER
	fire_button.disabled = desk.awaiting != ""
	fire_button.text = "FIRE"


static func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


static func _label(text: String, size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	_style(label, size, color, bold)
	return label


static func _style(label: Label, size: int, color: Color, bold: bool = false) -> void:
	label.add_theme_font_override("font", Hud.monospace(bold))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _button(text: String, size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", Hud.monospace())
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	button.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.18)))
	button.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.4)))
	button.add_theme_stylebox_override("pressed", _box(Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.6)))
	button.add_theme_stylebox_override("disabled", _box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.08)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SettingsPanel
extends Control
## The settings panel (`s`, or the gear): every option of the command line, drawn from
## OptionTable's rows, on four tabs (the clusters, the look, the console, the source). A row is
## the option's name, a mark for where its value comes from (the built-in value, the settings
## file, the command line, a change not saved) and its control by kind: a switch, chips (the
## skies as swatches), a stepper with its track, a line of text, a path with a mark for whether
## the file is there and a button for the file picker. A change is on the console at once;
## `save` keeps what stands for the next start, `revert` goes back to the file's values with
## this run's command line over them, `defaults` to the built-in values.
##
## The clusters are a list at the left (a lamp for how each stands) with the picked one's
## options beside it: add, remove, move up and down, open its connections again. A token or a
## key is never here: the rows are the paths of their files, and the mark beside a path says
## only whether a file is there.
##
## Keys: tab or 1-4 the tabs, up and down the rows, left and right change a value, enter edits a
## text (enter again takes it, esc leaves it as it was), `p` picks a file, ctrl+s saves, ctrl+z
## reverts, ctrl+0 the defaults; on the clusters page up and down pick the cluster, `n` adds
## one, delete removes it, ctrl+up and down move it, `t` opens its connections again. Esc or `s`
## closes. While it is closed the panel takes no key, click or wheel; open, it takes the keys
## and what the pointer does inside it, and the view keeps the rest.

const WIDTH := 800.0
const HEIGHT := 486.0
const TOP := 56.0
const PAD := 12.0
const ROW := 22.0
const SKY_ROW := 48.0
const LABEL := 92.0
const LIST := 190.0
const GAP := 16.0
const HEAD := 42.0
const FOOT := 66.0
const BACK := Color(0.02, 0.03, 0.06, 0.94)
const EDGE := Color(1, 1, 1, 0.16)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.5)
const ACCENT := DetectionOverlay.ACCENT
const STEEL := Color("9aa3b8")
const LIT := Color("7fffb5")
const WARN := Color("ffd27f")
const BAD := Color("ff6b6b")
const ORIGINS := {SettingsDesk.BUILT_IN: "built in", SettingsDesk.SAVED: "saved", SettingsDesk.COMMAND_LINE: "from the command line", SettingsDesk.EDITED: "changed, not saved"}
const LAMPS := {"up": LIT, "down": WARN, "refused": BAD, "fault": BAD, "waiting": STEEL, "blank": DIM, "feeds": LIT}
const STATES := {"up": "up", "down": "no signal", "refused": "token refused", "fault": "not shown", "waiting": "waiting", "blank": "empty", "feeds": "the replay's feeds"}
const HINTS := "s close · tab page · ↑↓ row · ←→ change · ⏎ edit · p pick file · ctrl+s save · ctrl+z revert · ctrl+0 defaults"
const CLUSTER_HINTS := "pgup pgdn cluster · n add · del remove · ctrl+↑↓ move · t open again"
const NOTICE_SECONDS := 4.0
const SAMPLE := "Aa Bb 0O 1lI {} [] => 0123456789"

var desk: SettingsDesk
var live: Node
var tab := "clusters"
var cursor := 0
## The cluster whose options show.
var picked := 0
var _hits: Array[Dictionary] = []
var _fields := {}
var _edit: LineEdit
var _editing := {}
var _dialog: FileDialog
var _notice := ""
var _notice_tone := DIM
var _notice_until := 0.0


func _init(p_desk: SettingsDesk = null, p_live: Node = null) -> void:
	desk = p_desk if p_desk else SettingsDesk.start(PackedStringArray([OptionTable.NO_SAVED]), "")
	live = p_live
	name = "SettingsPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_edit = LineEdit.new()
	_edit.visible = false
	_edit.add_theme_font_override("font", Hud.monospace())
	_edit.add_theme_font_size_override("font_size", 10)
	_edit.add_theme_color_override("font_color", TEXT)
	_edit.add_theme_color_override("caret_color", ACCENT)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.12, 1.0)
	box.border_color = ACCENT
	box.set_border_width_all(1)
	box.content_margin_left = 4
	box.content_margin_right = 4
	for state in ["normal", "focus"]:
		_edit.add_theme_stylebox_override(state, box)
	_edit.text_submitted.connect(func(_text: String) -> void: _commit())
	_edit.focus_exited.connect(_commit)
	add_child(_edit)


## Opens the panel (on `p_tab` when given).
func open(p_tab: String = "") -> void:
	if p_tab in OptionTable.TABS:
		tab = p_tab
		cursor = 0
	visible = true
	_place()
	queue_redraw()


func close() -> void:
	_cancel()
	visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()


## Esc: an edit is left as it was, else the panel closes.
func escape() -> void:
	if _edit.visible:
		_cancel()
	else:
		close()


func _place() -> void:
	if not is_inside_tree():
		size = Vector2(WIDTH, HEIGHT)
		return
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * PAD), minf(HEIGHT, screen.y - TOP - PAD))
	position = Vector2(floorf((screen.x - size.x) / 2.0), TOP)


func _process(_delta: float) -> void:
	if not visible:
		return
	_place()
	queue_redraw()


## The picked cluster and the row under the cursor are ones that are there (the list may have
## changed under the panel).
func _settle() -> void:
	picked = clampi(picked, 0, maxi(desk.clusters.size() - 1, 0))
	cursor = clampi(cursor, 0, maxi(rows().size() - 1, 0))


## The rows of the tab shown (the picked cluster's on the clusters tab: none without a cluster).
func rows() -> Array[Dictionary]:
	if tab == "clusters" and desk.clusters.is_empty():
		return []
	return OptionTable.of_tab(tab)


func now(entry: Dictionary) -> Variant:
	if entry["scope"] == OptionTable.CLUSTER:
		return desk.clusters[picked][entry["key"]]
	return desk.value(entry["key"])


func origin(entry: Dictionary) -> String:
	if entry["scope"] == OptionTable.CLUSTER:
		return desk.cluster_origin(picked, entry["key"])
	return desk.origin(entry["key"])


## Sets a row's value; a value that cannot be taken is said and changes nothing.
func put(entry: Dictionary, wanted: Variant) -> void:
	if OptionTable.coerce(entry, wanted) == null:
		say("%s: “%s” cannot be taken" % [entry["label"], str(wanted)], BAD)
		return
	if entry["scope"] == OptionTable.CLUSTER:
		desk.put_cluster(picked, entry["key"], wanted)
	else:
		desk.put(entry["key"], wanted)


## Left or right on a row: a switch turns, a choice goes to its neighbour, a number takes a
## step, a text with suggestions goes through them.
func step(entry: Dictionary, by: int) -> void:
	var value: Variant = now(entry)
	match entry["kind"]:
		OptionTable.BOOL:
			put(entry, not value)
		OptionTable.CHOICE:
			var choices: Array = entry["choices"]
			put(entry, choices[posmod(choices.find(value) + by, choices.size())])
		OptionTable.NUMBER, OptionTable.WHOLE:
			put(entry, snappedf(float(value) + by * float(entry["step"]), float(entry["step"])))
		_:
			var suggest: Array = entry.get("suggest", [])
			if not suggest.is_empty():
				put(entry, suggest[posmod(suggest.find(value) + by, suggest.size())])


## Enter on a row: a switch turns, a choice goes on, anything else is edited as text.
func activate(entry: Dictionary) -> void:
	match entry["kind"]:
		OptionTable.BOOL, OptionTable.CHOICE:
			step(entry, 1)
		_:
			begin_edit(entry)


func begin_edit(entry: Dictionary) -> void:
	if not _fields.has(entry["key"]):
		return
	_cancel()
	var rect: Rect2 = _fields[entry["key"]]
	_editing = entry
	_edit.position = rect.position
	_edit.size = rect.size
	_edit.text = OptionTable.word(entry, now(entry))
	_edit.placeholder_text = str(entry.get("hint", ""))
	_edit.visible = true
	_edit.grab_focus()
	_edit.select_all()


## The edit's text is taken (enter, or the edit left by a click elsewhere).
func _commit() -> void:
	if not _edit.visible or _editing.is_empty():
		return
	var entry := _editing
	var text := _edit.text
	_editing = {}
	_edit.visible = false
	if text.strip_edges() != OptionTable.word(entry, now(entry)):
		put(entry, text)
	if is_inside_tree():
		get_viewport().gui_release_focus()


func _cancel() -> void:
	_editing = {}
	_edit.visible = false
	if is_inside_tree() and _edit.has_focus():
		get_viewport().gui_release_focus()


func editing() -> bool:
	return _edit.visible


## A line in the panel's foot for NOTICE_SECONDS.
func say(text: String, tone: Color = DIM) -> void:
	_notice = text
	_notice_tone = tone
	_notice_until = Time.get_ticks_msec() / 1000.0 + NOTICE_SECONDS


func save() -> void:
	if not desk.enabled:
		say("the settings file is off for this run (%s)" % OptionTable.NO_SAVED, WARN)
	elif desk.save():
		say("saved: %s" % ProjectSettings.globalize_path(desk.path), LIT)
	else:
		say("cannot write %s" % ProjectSettings.globalize_path(desk.path), BAD)


func revert() -> void:
	_cancel()
	desk.revert()
	say("back to the saved settings", STEEL)


func reset() -> void:
	_cancel()
	desk.reset()
	say("built-in values (the clusters stay) · not saved until you save", STEEL)


func add_cluster() -> void:
	picked = desk.add_cluster()
	tab = "clusters"
	cursor = 0


func remove_cluster() -> void:
	_cancel()
	desk.remove_cluster(picked)


func pick_file(entry: Dictionary) -> void:
	if not entry["kind"] in [OptionTable.FILE, OptionTable.DIRECTORY] or not is_inside_tree():
		return
	_cancel()
	if _dialog == null:
		_dialog = FileDialog.new()
		_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_dialog.use_native_dialog = true
		_dialog.file_selected.connect(_on_picked)
		_dialog.dir_selected.connect(_on_picked)
		add_child(_dialog)
	_dialog.set_meta(&"entry", entry)
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR if entry["kind"] == OptionTable.DIRECTORY else FileDialog.FILE_MODE_OPEN_FILE
	_dialog.title = str(entry["label"])
	var value := str(now(entry))
	var from := value if entry["kind"] == OptionTable.DIRECTORY else value.get_base_dir()
	_dialog.current_dir = from if from != "" and DirAccess.dir_exists_absolute(from) else OS.get_environment("HOME")
	_dialog.popup_centered(Vector2i(720, 460))


func _on_picked(path: String) -> void:
	put(_dialog.get_meta(&"entry"), path)


## Whether the file or directory of a path row is there: "none" for no path, "there", "missing".
## Only its presence is asked: nothing is opened.
static func presence(entry: Dictionary, path: String) -> String:
	if path.is_empty():
		return "none"
	var whole := Cli.resolve_file_path(path)
	var there := DirAccess.dir_exists_absolute(whole) if entry["kind"] == OptionTable.DIRECTORY else FileAccess.file_exists(whole)
	return "there" if there else "missing"


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled()
	if event.echo and not event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return
	key(event.keycode, event.ctrl_pressed or event.meta_pressed, event.shift_pressed)


## A key while the panel shows.
func key(keycode: int, ctrl: bool = false, shift: bool = false) -> void:
	if keycode == KEY_ESCAPE:
		escape()
		return
	if editing():
		if keycode in [KEY_UP, KEY_DOWN, KEY_TAB]:
			_commit()
		else:
			return
	_settle()
	var listed := rows()
	var entry: Dictionary = listed[cursor] if cursor < listed.size() else {}
	var on_clusters := tab == "clusters"
	match keycode:
		KEY_S:
			if ctrl:
				save()
			else:
				close()
		KEY_Z:
			if ctrl:
				revert()
		KEY_0, KEY_KP_0:
			if ctrl:
				reset()
		KEY_TAB:
			_turn_tab(-1 if shift else 1)
		KEY_1, KEY_2, KEY_3, KEY_4:
			tab = OptionTable.TABS[keycode - KEY_1]
			cursor = 0
		KEY_UP:
			if ctrl and on_clusters:
				picked = desk.move_cluster(picked, -1)
			else:
				cursor = maxi(cursor - 1, 0)
		KEY_DOWN:
			if ctrl and on_clusters:
				picked = desk.move_cluster(picked, 1)
			else:
				cursor = mini(cursor + 1, maxi(listed.size() - 1, 0))
		KEY_LEFT:
			if not entry.is_empty():
				step(entry, -1)
		KEY_RIGHT:
			if not entry.is_empty():
				step(entry, 1)
		KEY_ENTER, KEY_KP_ENTER:
			if not entry.is_empty():
				activate(entry)
			elif on_clusters:
				add_cluster()
		KEY_P:
			if not entry.is_empty():
				pick_file(entry)
		KEY_PAGEUP:
			if on_clusters:
				picked = maxi(picked - 1, 0)
		KEY_PAGEDOWN:
			if on_clusters:
				picked = mini(picked + 1, maxi(desk.clusters.size() - 1, 0))
		KEY_N, KEY_INSERT:
			if on_clusters:
				add_cluster()
		KEY_DELETE:
			if on_clusters and not desk.clusters.is_empty():
				remove_cluster()
		KEY_T:
			if on_clusters:
				desk.turn_cluster(picked)


func _turn_tab(by: int) -> void:
	tab = OptionTable.TABS[posmod(OptionTable.TABS.find(tab) + by, OptionTable.TABS.size())]
	cursor = 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			click(event.position)
		accept_event()


## A click at `point` (the panel's own coordinates): what is drawn there answers.
func click(point: Vector2) -> void:
	if editing():
		_commit()
	for index in range(_hits.size() - 1, -1, -1):
		if _hits[index]["rect"].has_point(point):
			_hits[index]["act"].call()
			return


func _hit(rect: Rect2, act: Callable) -> void:
	_hits.append({"rect": rect, "act": act})


func _draw() -> void:
	_settle()
	_hits.clear()
	_fields.clear()
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	_draw_head(font, bold)
	var body := Rect2(PAD, HEAD, size.x - 2.0 * PAD, size.y - HEAD - FOOT)
	match tab:
		"clusters":
			_draw_clusters(body, font, bold)
		"source":
			_draw_modes(Rect2(body.position, Vector2(body.size.x, 30.0)), font, bold)
			_draw_rows(rows(), Rect2(body.position + Vector2(0.0, 40.0), body.size - Vector2(0.0, 40.0)), 2, font)
			if desk.replay_fault() != "":
				draw_string(font, Vector2(body.position.x, body.end.y - 4.0), "replay not shown: %s" % desk.replay_fault(), HORIZONTAL_ALIGNMENT_LEFT, body.size.x, 9, BAD)
		_:
			_draw_rows(rows(), body, 2, font)
			if tab == "look":
				_draw_sample(body, font, bold)
	_draw_foot(font)


func _draw_head(font: Font, bold: Font) -> void:
	SettingsGear.paint(self, Vector2(PAD + 8.0, 20.0), 8.0, ACCENT)
	draw_string(Hud.sans(true), Vector2(PAD + 24.0, 24.5), "SETTINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	var x := PAD + 120.0
	for index in OptionTable.TABS.size():
		var page: String = OptionTable.TABS[index]
		var text := "%d %s" % [index + 1, page]
		var width := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 16.0
		var rect := Rect2(x, 10.0, width, 20.0)
		var active := page == tab
		draw_rect(rect, Color(ACCENT, 0.26 if active else 0.06))
		draw_rect(rect, Color(ACCENT, 0.9 if active else 0.3), false, 1.0)
		draw_string(bold if active else font, rect.position + Vector2(8.0, 14.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 1.0 if active else 0.65))
		_hit(rect, func() -> void:
			tab = page
			cursor = 0)
		x += width + 4.0
	var tone := STEEL if not desk.enabled else (WARN if desk.dirty() else LIT)
	var word := "file off" if not desk.enabled else ("not saved" if desk.dirty() else "saved")
	var width := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
	var chip := Rect2(size.x - PAD - width, 12.0, width, 16.0)
	draw_rect(chip, Color(tone, 0.08))
	draw_rect(chip, Color(tone, 0.45), false, 1.0)
	draw_circle(chip.position + Vector2(9.0, 8.0), 3.0, tone)
	draw_string(font, chip.position + Vector2(17.0, 11.5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(tone, 0.95))
	draw_line(Vector2(PAD, HEAD - 6.0), Vector2(size.x - PAD, HEAD - 6.0), EDGE, 1.0)


func _draw_foot(font: Font) -> void:
	var top := size.y - FOOT
	draw_line(Vector2(PAD, top + 2.0), Vector2(size.x - PAD, top + 2.0), EDGE, 1.0)
	var x := PAD
	for button in [["save", LIT, save, desk.enabled and desk.unsaved()], ["revert", STEEL, revert, desk.dirty()], ["defaults", STEEL, reset, true]]:
		var text: String = button[0]
		var tone: Color = button[1]
		var strong: bool = button[3]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 20.0
		var rect := Rect2(x, top + 9.0, width, 20.0)
		draw_rect(rect, Color(tone, 0.2 if strong else 0.04))
		draw_rect(rect, Color(tone, 0.9 if strong else 0.3), false, 1.0)
		draw_string(font, rect.position + Vector2(10.0, 14.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(tone if strong else DIM, 1.0 if strong else 0.6))
		_hit(rect, button[2])
		x += width + 6.0
	x += 10.0
	if Time.get_ticks_msec() / 1000.0 < _notice_until:
		draw_string(font, Vector2(x, top + 23.0), _notice, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - PAD, 9, _notice_tone)
	else:
		var listed := rows()
		if cursor < listed.size():
			var entry := listed[cursor]
			var from := origin(entry)
			draw_string(font, Vector2(x, top + 23.0), "%s · %s" % [entry["flag"] if entry["flag"] != "" else entry["label"], ORIGINS[from]], HORIZONTAL_ALIGNMENT_LEFT, size.x - x - PAD, 9, _origin_tone(from))
	var legend := PAD
	for from: String in ORIGINS:
		_draw_origin(Vector2(legend + 4.0, top + 43.5), from)
		draw_string(font, Vector2(legend + 12.0, top + 47.0), ORIGINS[from], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(_origin_tone(from), 0.8))
		legend += font.get_string_size(ORIGINS[from], HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 26.0
	if desk.enabled:
		draw_string(font, Vector2(legend + 6.0, top + 47.0), ProjectSettings.globalize_path(desk.path), HORIZONTAL_ALIGNMENT_RIGHT, size.x - legend - PAD - 6.0, 8, Color(DIM, 0.35))
	draw_string(font, Vector2(PAD, top + 60.0), HINTS if tab != "clusters" else HINTS.get_slice(" · p pick", 0) + " · " + CLUSTER_HINTS, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 8, Color(ACCENT, 0.8))


static func _origin_tone(from: String) -> Color:
	match from:
		SettingsDesk.COMMAND_LINE:
			return ACCENT
		SettingsDesk.EDITED:
			return WARN
		SettingsDesk.SAVED:
			return STEEL
	return DIM


## The mark for where a value comes from: a ring (built in), a disc (saved), a pointer (the
## command line), a diamond (changed, not saved).
func _draw_origin(at: Vector2, from: String) -> void:
	var tone := _origin_tone(from)
	match from:
		SettingsDesk.COMMAND_LINE:
			draw_colored_polygon(PackedVector2Array([at + Vector2(-3.0, -3.5), at + Vector2(3.5, 0.0), at + Vector2(-3.0, 3.5)]), tone)
		SettingsDesk.EDITED:
			draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -3.5), at + Vector2(3.5, 0.0), at + Vector2(0.0, 3.5), at + Vector2(-3.5, 0.0)]), tone)
		SettingsDesk.SAVED:
			draw_circle(at, 2.6, tone)
		_:
			draw_arc(at, 2.4, 0.0, TAU, 12, Color(tone, 0.5), 1.0, true)


## The rows in `columns` columns inside `room`, each column filled from the top.
func _draw_rows(listed: Array[Dictionary], room: Rect2, columns: int, font: Font) -> void:
	var width := (room.size.x - GAP * (columns - 1)) / columns
	var column := 0
	var y := room.position.y
	for index in listed.size():
		var entry := listed[index]
		var height := SKY_ROW if entry["key"] == "sky" else ROW
		if (y + height > room.end.y + 0.5 or (entry.get("break", false) and index > 0)) and column < columns - 1:
			column += 1
			y = room.position.y
		_draw_row(entry, index, Rect2(room.position.x + column * (width + GAP), y, width, height), font)
		y += height


func _draw_row(entry: Dictionary, index: int, rect: Rect2, font: Font) -> void:
	var from := origin(entry)
	var value: Variant = now(entry)
	if index == cursor:
		draw_rect(Rect2(rect.position + Vector2(0.0, 1.0), rect.size - Vector2(0.0, 2.0)), Color(ACCENT, 0.12))
		draw_rect(Rect2(rect.position + Vector2(0.0, 1.0), Vector2(2.0, rect.size.y - 2.0)), ACCENT)
	_hit(rect, func() -> void: cursor = index)
	var middle := rect.position.y + ROW / 2.0
	_draw_origin(Vector2(rect.position.x + 9.0, middle), from)
	draw_string(font, Vector2(rect.position.x + 17.0, middle + 3.5), str(entry["label"]), HORIZONTAL_ALIGNMENT_LEFT, LABEL - 18.0, 10, ACCENT if from == SettingsDesk.COMMAND_LINE else Color(TEXT, 0.85))
	var control := Rect2(rect.position.x + LABEL, rect.position.y + 3.0, rect.size.x - LABEL - 4.0, rect.size.y - 6.0)
	match entry["kind"]:
		OptionTable.BOOL:
			_draw_switch(entry, index, control, bool(value))
		OptionTable.CHOICE:
			if entry["key"] == "sky":
				_draw_skies(entry, index, control, str(value), font)
			else:
				_draw_chips(entry, index, control, str(value), font)
		OptionTable.NUMBER, OptionTable.WHOLE:
			_draw_stepper(entry, index, control, float(value), font)
		_:
			_draw_field(entry, index, control, str(value), font)


func _draw_switch(entry: Dictionary, index: int, control: Rect2, on: bool) -> void:
	var track := Rect2(control.position.x, control.position.y + 1.0, 30.0, control.size.y - 2.0)
	draw_rect(track, Color(LIT, 0.22) if on else Color(1, 1, 1, 0.07))
	draw_rect(track, Color(LIT, 0.9) if on else Color(1, 1, 1, 0.3), false, 1.0)
	var knob := Rect2(track.position.x + (track.size.x - 13.0 if on else 2.0), track.position.y + 2.0, 11.0, track.size.y - 4.0)
	draw_rect(knob, LIT if on else STEEL)
	_hit(track.grow(3.0), func() -> void:
		cursor = index
		step(entry, 1))


func _draw_chips(entry: Dictionary, index: int, control: Rect2, value: String, font: Font) -> void:
	var x := control.position.x
	for choice: String in entry["choices"]:
		var width := font.get_string_size(choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 12.0
		var rect := Rect2(x, control.position.y, width, control.size.y)
		var active := choice == value
		draw_rect(rect, Color(ACCENT, 0.26 if active else 0.05))
		draw_rect(rect, Color(ACCENT, 0.9 if active else 0.25), false, 1.0)
		draw_string(font, rect.position + Vector2(6.0, 11.5), choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(TEXT, 1.0 if active else 0.6))
		_hit(rect, func() -> void:
			cursor = index
			put(entry, choice))
		x += width + 4.0


## A sky's swatch: its base, its nebulae's two tones as a streak, its stars; the classic sky is
## black with white stars, the plain one a single colour.
func _draw_skies(entry: Dictionary, index: int, control: Rect2, value: String, font: Font) -> void:
	var choices: Array = entry["choices"]
	var pitch := minf(control.size.x / choices.size(), 30.0)
	for at in choices.size():
		var choice: String = choices[at]
		var look := SkyLook.new()
		look.put("", choice)
		var colors := look.palette()
		var rect := Rect2(control.position.x + at * pitch, control.position.y, pitch - 4.0, 28.0)
		var base: Color = Color("05050a") if look.kind() == 1 else (Color(SkyLook.PLAIN_COLOR) if look.kind() == 2 else colors["base"])
		draw_rect(rect, base)
		if look.kind() == 0:
			draw_line(rect.position + Vector2(2.0, rect.size.y - 5.0), rect.position + Vector2(rect.size.x - 2.0, 9.0), Color(colors["accent"], 0.9), 5.0)
			draw_line(rect.position + Vector2(2.0, rect.size.y - 9.0), rect.position + Vector2(rect.size.x - 6.0, 6.0), Color(colors["edge"], 0.8), 1.5)
		if look.kind() != 2:
			for star in [Vector2(0.2, 0.25), Vector2(0.7, 0.2), Vector2(0.45, 0.6), Vector2(0.85, 0.75), Vector2(0.15, 0.8)]:
				draw_rect(Rect2(rect.position + star * rect.size, Vector2(1.5, 1.5)), Color(colors["star"] if look.kind() == 0 else Color.WHITE, 0.9))
		var active := choice == value
		draw_rect(rect, ACCENT if active else Color(1, 1, 1, 0.25), false, 2.0 if active else 1.0)
		draw_string(font, Vector2(rect.position.x - 2.0, rect.end.y + 10.0), choice, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 4.0, 7, Color(TEXT, 1.0 if active else 0.55))
		_hit(Rect2(rect.position, Vector2(pitch, 40.0)), func() -> void:
			cursor = index
			put(entry, choice))


func _draw_stepper(entry: Dictionary, index: int, control: Rect2, value: float, font: Font) -> void:
	var low := float(entry["low"])
	var high := float(entry["high"])
	var side := control.size.y
	var less := Rect2(control.position, Vector2(side, side))
	var track := Rect2(control.position.x + side + 4.0, control.position.y + side / 2.0 - 3.0, minf(control.size.x - 2.0 * side - 56.0, 150.0), 6.0)
	var more := Rect2(track.end.x + 4.0, control.position.y, side, side)
	for button in [[less, -1], [more, 1]]:
		var rect: Rect2 = button[0]
		var by: int = button[1]
		draw_rect(rect, Color(ACCENT, 0.06))
		draw_rect(rect, Color(ACCENT, 0.35), false, 1.0)
		var centre := rect.get_center()
		draw_line(centre - Vector2(3.5, 0.0), centre + Vector2(3.5, 0.0), ACCENT, 1.4)
		if by > 0:
			draw_line(centre - Vector2(0.0, 3.5), centre + Vector2(0.0, 3.5), ACCENT, 1.4)
		_hit(rect, func() -> void:
			cursor = index
			step(entry, by))
	var share := clampf((value - low) / maxf(high - low, 0.0001), 0.0, 1.0)
	draw_rect(track, Color(1, 1, 1, 0.09))
	draw_rect(Rect2(track.position, Vector2(track.size.x * share, track.size.y)), Color(ACCENT, 0.85))
	if low < 0.0:
		var zero := track.position.x + track.size.x * (-low / (high - low))
		draw_line(Vector2(zero, track.position.y - 2.0), Vector2(zero, track.end.y + 2.0), Color(1, 1, 1, 0.4), 1.0)
	draw_rect(Rect2(track.position.x + track.size.x * share - 1.5, track.position.y - 3.0, 3.0, track.size.y + 6.0), TEXT)
	_hit(track.grow_individual(0.0, 6.0, 0.0, 6.0), func() -> void:
		cursor = index
		put(entry, snappedf(low + (high - low) * clampf((get_local_mouse_position().x - track.position.x) / track.size.x, 0.0, 1.0), float(entry["step"]))))
	var number := Rect2(more.end.x + 6.0, control.position.y, control.end.x - more.end.x - 6.0, control.size.y)
	_fields[entry["key"]] = number
	draw_string(font, number.position + Vector2(0.0, 11.5), OptionTable.word(entry, value), HORIZONTAL_ALIGNMENT_LEFT, number.size.x, 10, TEXT)
	_hit(number, func() -> void:
		cursor = index
		begin_edit(entry))


func _draw_field(entry: Dictionary, index: int, control: Rect2, value: String, font: Font) -> void:
	var path: bool = entry["kind"] in [OptionTable.FILE, OptionTable.DIRECTORY]
	var suggest: Array = entry.get("suggest", [])
	var field := Rect2(control.position, Vector2(control.size.x - (40.0 if path else (18.0 if entry["kind"] == OptionTable.COLOR else 0.0)), control.size.y))
	if not suggest.is_empty():
		field.size.x = 78.0
		var x := field.end.x + 6.0
		for choice: String in suggest:
			var width := font.get_string_size(choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 8.0
			var chip := Rect2(x, control.position.y, width, control.size.y)
			if chip.end.x > control.end.x:
				break
			draw_rect(chip, Color(ACCENT, 0.26 if choice == value else 0.05))
			draw_rect(chip, Color(ACCENT, 0.9 if choice == value else 0.25), false, 1.0)
			draw_string(font, chip.position + Vector2(4.0, 11.0), choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(TEXT, 1.0 if choice == value else 0.6))
			_hit(chip, func() -> void:
				cursor = index
				put(entry, choice))
			x += width + 3.0
	_fields[entry["key"]] = field
	draw_rect(field, Color(1, 1, 1, 0.05))
	draw_rect(field, Color(1, 1, 1, 0.22), false, 1.0)
	if value.is_empty():
		draw_string(font, field.position + Vector2(5.0, 11.5), str(entry.get("hint", "—")), HORIZONTAL_ALIGNMENT_LEFT, field.size.x - 8.0, 9, Color(DIM, 0.3))
	else:
		draw_string(font, field.position + Vector2(5.0, 11.5), tail(value, font, 10, field.size.x - 10.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, TEXT)
	_hit(field, func() -> void:
		cursor = index
		begin_edit(entry))
	if entry["kind"] == OptionTable.COLOR:
		var swatch := Rect2(field.end.x + 4.0, control.position.y, 14.0, control.size.y)
		if value.is_empty():
			draw_rect(swatch, Color(1, 1, 1, 0.3), false, 1.0)
		else:
			draw_rect(swatch, Color(value))
	if not path:
		return
	var mark := Vector2(field.end.x + 10.0, control.get_center().y)
	match presence(entry, value):
		"there":
			draw_polyline(PackedVector2Array([mark + Vector2(-4.0, 0.0), mark + Vector2(-1.0, 3.0), mark + Vector2(4.0, -3.5)]), LIT, 1.6, true)
		"missing":
			draw_line(mark + Vector2(-3.5, -3.5), mark + Vector2(3.5, 3.5), BAD, 1.6, true)
			draw_line(mark + Vector2(-3.5, 3.5), mark + Vector2(3.5, -3.5), BAD, 1.6, true)
		_:
			draw_arc(mark, 3.0, 0.0, TAU, 12, Color(DIM, 0.35), 1.0, true)
	var folder := Rect2(field.end.x + 22.0, control.position.y, 18.0, control.size.y)
	draw_rect(folder, Color(ACCENT, 0.06))
	draw_rect(folder, Color(ACCENT, 0.35), false, 1.0)
	var corner := folder.position + Vector2(4.0, 4.0)
	draw_polyline(PackedVector2Array([corner + Vector2(0.0, 1.5), corner + Vector2(0.0, 8.0), corner + Vector2(10.0, 8.0), corner + Vector2(10.0, 1.5), corner + Vector2(5.0, 1.5), corner + Vector2(3.5, 0.0), corner + Vector2(0.0, 0.0), corner + Vector2(0.0, 1.5)]), ACCENT, 1.0, true)
	_hit(folder, func() -> void:
		cursor = index
		pick_file(entry))


## The end of `text` that fits `width` (a path's file name matters more than its start).
static func tail(text: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size("…" + cut, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		cut = cut.substr(maxi(cut.length() / 8, 1))
	return "…" + cut


## The look tab's sample of the face in use, under the rows.
func _draw_sample(body: Rect2, font: Font, bold: Font) -> void:
	var base := body.end.y - 6.0
	draw_string(font, Vector2(body.position.x, base), "%s · %s" % [Fonts.face_used(), Fonts.width], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
	draw_string(font, Vector2(body.position.x + 110.0, base), SAMPLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	draw_string(bold, Vector2(body.position.x + 400.0, base), SAMPLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


## What the console shows, as three tiles: the clusters, the built-in scene, a replay. A click
## on the clusters' tile turns the other two off, one on the demo's turns the demo on.
func _draw_modes(room: Rect2, font: Font, bold: Font) -> void:
	var shown := desk.mode()
	var x := room.position.x
	for tile in [[SettingsDesk.CLUSTERS, "clusters", "%d" % desk.clusters.size()], [SettingsDesk.DEMO, "demo", "built-in scene"], [SettingsDesk.REPLAY, "replay", "a recorded file"]]:
		var kind: String = tile[0]
		var active := shown == kind
		var rect := Rect2(x, room.position.y, 150.0, room.size.y)
		draw_rect(rect, Color(LIT if active else ACCENT, 0.16 if active else 0.04))
		draw_rect(rect, Color(LIT if active else ACCENT, 0.9 if active else 0.25), false, 1.0)
		draw_circle(rect.position + Vector2(12.0, rect.size.y / 2.0), 4.0, LIT if active else Color(1, 1, 1, 0.18))
		draw_string(bold, rect.position + Vector2(24.0, 13.0), tile[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 1.0 if active else 0.6))
		draw_string(font, rect.position + Vector2(24.0, 24.0), tile[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
		_hit(rect, func() -> void:
			if kind == SettingsDesk.CLUSTERS:
				desk.put("demo", false)
				desk.put("file", "")
			elif kind == SettingsDesk.DEMO:
				desk.put("demo", true)
			else:
				desk.put("demo", false)
				cursor = rows().find(OptionTable.row("file")))
		x += 156.0
	if shown == SettingsDesk.NONE:
		draw_string(font, Vector2(x + 8.0, room.position.y + 18.0), "nothing to show yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, WARN)


func _draw_clusters(body: Rect2, font: Font, bold: Font) -> void:
	var dormant := desk.mode() in [SettingsDesk.DEMO, SettingsDesk.REPLAY]
	var y := body.position.y
	for index in desk.clusters.size():
		if y + 26.0 > body.end.y - 30.0:
			draw_string(font, Vector2(body.position.x + 6.0, y + 12.0), "+%d more" % (desk.clusters.size() - index), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
			break
		var cluster := desk.clusters[index]
		var rect := Rect2(body.position.x, y, LIST, 24.0)
		var active := index == picked
		draw_rect(rect, Color(ACCENT, 0.16 if active else 0.04))
		draw_rect(rect, Color(ACCENT, 0.9 if active else 0.2), false, 1.0)
		draw_string(bold, rect.position + Vector2(6.0, 16.0), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 0.7))
		_draw_lamp(rect.position + Vector2(24.0, 12.0), _state(cluster), dormant)
		draw_string(font, rect.position + Vector2(34.0, 16.0), title_of(cluster), HORIZONTAL_ALIGNMENT_LEFT, LIST - 40.0, 10, Color(TEXT, 1.0 if active else 0.7))
		_hit(rect, func() -> void:
			picked = index
			cursor = 0)
		y += 28.0
	var add := Rect2(body.position.x, minf(y + 2.0, body.end.y - 24.0), LIST, 22.0)
	draw_rect(add, Color(LIT, 0.06))
	draw_rect(add, Color(LIT, 0.5), false, 1.0)
	draw_line(add.position + Vector2(10.0, 11.0), add.position + Vector2(18.0, 11.0), LIT, 1.4)
	draw_line(add.position + Vector2(14.0, 7.0), add.position + Vector2(14.0, 15.0), LIT, 1.4)
	draw_string(font, add.position + Vector2(26.0, 15.0), "add a cluster", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LIT)
	_hit(add, add_cluster)
	var detail := Rect2(body.position.x + LIST + GAP, body.position.y, body.size.x - LIST - GAP, body.size.y)
	if desk.clusters.is_empty():
		draw_string(bold, detail.position + Vector2(0.0, 18.0), "no cluster yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
		draw_string(font, detail.position + Vector2(0.0, 36.0), "add one: its server, and the file that holds its token", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
		var demo := Rect2(detail.position + Vector2(0.0, 52.0), Vector2(170.0, 24.0))
		draw_rect(demo, Color(ACCENT, 0.08))
		draw_rect(demo, Color(ACCENT, 0.6), false, 1.0)
		draw_colored_polygon(PackedVector2Array([demo.position + Vector2(10.0, 7.0), demo.position + Vector2(18.0, 12.0), demo.position + Vector2(10.0, 17.0)]), ACCENT)
		draw_string(font, demo.position + Vector2(26.0, 16.0), "or show the built-in scene", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ACCENT)
		_hit(demo, func() -> void: desk.put("demo", true))
		return
	var cluster := desk.clusters[picked]
	var state := _state(cluster)
	_draw_lamp(detail.position + Vector2(6.0, 10.0), state, dormant)
	var word: String = STATES[state] if not dormant or state in ["blank", "fault", "feeds"] else "not shown: the %s is" % desk.mode()
	draw_string(bold, detail.position + Vector2(16.0, 14.0), "%d  %s" % [picked + 1, title_of(cluster)], HORIZONTAL_ALIGNMENT_LEFT, detail.size.x - 250.0, 11, TEXT)
	draw_string(font, detail.position + Vector2(detail.size.x - 232.0, 14.0), word, HORIZONTAL_ALIGNMENT_RIGHT, 130.0, 9, LAMPS[state] if not dormant or state in ["fault", "feeds"] else STEEL)
	var x := detail.end.x - 94.0
	for action in ["up", "down", "turn", "remove"]:
		var rect := Rect2(x, detail.position.y, 20.0, 20.0)
		var tone := BAD if action == "remove" else ACCENT
		draw_rect(rect, Color(tone, 0.06))
		draw_rect(rect, Color(tone, 0.4), false, 1.0)
		var centre := rect.get_center()
		match action:
			"up":
				draw_colored_polygon(PackedVector2Array([centre + Vector2(-4.5, 3.0), centre + Vector2(0.0, -4.0), centre + Vector2(4.5, 3.0)]), tone)
			"down":
				draw_colored_polygon(PackedVector2Array([centre + Vector2(-4.5, -3.0), centre + Vector2(0.0, 4.0), centre + Vector2(4.5, -3.0)]), tone)
			"turn":
				draw_arc(centre, 4.5, -PI * 0.2, PI * 1.45, 14, tone, 1.3, true)
				draw_colored_polygon(PackedVector2Array([centre + Vector2(1.5, -7.0), centre + Vector2(6.5, -4.5), centre + Vector2(1.5, -1.5)]), tone)
			"remove":
				draw_line(centre + Vector2(-4.0, -4.0), centre + Vector2(4.0, 4.0), tone, 1.5, true)
				draw_line(centre + Vector2(-4.0, 4.0), centre + Vector2(4.0, -4.0), tone, 1.5, true)
		_hit(rect, act.bind(action))
		x += 24.0
	var listed := rows()
	_draw_rows(listed, Rect2(detail.position + Vector2(0.0, 28.0), Vector2(detail.size.x, listed.size() * ROW)), 1, font)
	var under := detail.position.y + 28.0 + listed.size() * ROW + 14.0
	if str(cluster["token"]) != "":
		_draw_origin(Vector2(detail.position.x + 9.0, under - 3.5), SettingsDesk.COMMAND_LINE)
		draw_string(font, Vector2(detail.position.x + 17.0, under), "token typed on the command line: used for this run, never saved or shown", HORIZONTAL_ALIGNMENT_LEFT, detail.size.x - 20.0, 9, ACCENT)
		under += 14.0
	var fault := desk.cluster_fault(cluster)
	if fault != "":
		draw_string(font, Vector2(detail.position.x + 17.0, under), fault, HORIZONTAL_ALIGNMENT_LEFT, detail.size.x - 20.0, 9, BAD)


## One of the picked cluster's buttons: up, down, turn (its connections open again), remove.
func act(action: String) -> void:
	match action:
		"up":
			picked = desk.move_cluster(picked, -1)
		"down":
			picked = desk.move_cluster(picked, 1)
		"turn":
			desk.turn_cluster(picked)
		"remove":
			remove_cluster()


func _state(cluster: Dictionary) -> String:
	if live != null and live.has_method("state_of"):
		return live.state_of(cluster)
	if SettingsDesk.is_blank(cluster):
		return "blank"
	return "fault" if desk.cluster_fault(cluster) != "" else "waiting"


func _draw_lamp(at: Vector2, state: String, dormant: bool) -> void:
	var tone: Color = LAMPS[state]
	if state == "blank" or (dormant and not state in ["fault", "feeds"]):
		draw_arc(at, 3.5, 0.0, TAU, 14, Color(STEEL, 0.7), 1.2, true)
	else:
		draw_circle(at, 4.0, tone)


## A cluster's name in the list: its server's host and port, or what it still lacks.
static func title_of(cluster: Dictionary) -> String:
	var url := str(cluster["url"])
	if url != "":
		return url.trim_prefix("https://").trim_prefix("http://").get_slice("/", 0)
	return "new cluster" if SettingsDesk.is_blank(cluster) else "no server"

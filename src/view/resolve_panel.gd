# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ResolvePanel
extends Control
## The resolve view (`!`, or the lifebuoy in the chrome): what is wrong right now and what can
## be done about it. At the left the findings, the worst first, each a row with its kind's
## glyph, two words, the body it is about and how long it has stood. Beside them the picked
## finding's evidence, a bar and a number a row, and the levers that answer it. Beneath, every
## lever there is in three columns: the ones that only look, the ones with a way back, the ones
## without. A lever wears a mark for who may pull it (a lock: nobody; one figure: the person
## at the console; a figure and a spark: an assistant too, on that person's word) and, while
## it cannot be pulled, a chip that says what it needs.
##
## Enter (or a click) pulls the lever under the cursor. One that only looks is asked at once and
## its answer shown. One that changes anything opens a sheet: a reason is typed, the server
## previews what it will do (its own words, what is lost, the way back, when it ends by
## itself), and only then is it confirmed: by a press, by enter held, or by typing the
## target's name, as the lever asks. The last page is the log: what stands now (each with
## its way back and the time it has left), what was pulled and by whom, and what is live with
## whether a rollback is registered for it.
##
## Between them stands the page of the node planner's inputs (SolverInputsPage), and in the
## head, on every page, the planner's switch: acting or advisory, one click from either.
##
## Keys: tab or 1-3 the pages, up and down pick a finding, left and right one of its levers,
## enter pulls it, esc leaves a sheet, esc or `!` closes. While it is closed the panel takes
## no key, click or wheel.

const WIDTH := 860.0
const HEIGHT := 500.0
const TOP := 56.0
const PAD := 12.0
const HEAD := 42.0
const FOOT := 22.0
const LIST := 268.0
const ITEM := 38.0
const EVIDENCE := 20.0
const SHELF := 190.0
const LEVER := 17.0
const BACK := SettingsPanel.BACK
const EDGE := SettingsPanel.EDGE
const TEXT := SettingsPanel.TEXT
const DIM := SettingsPanel.DIM
const ACCENT := SettingsPanel.ACCENT
const STEEL := SettingsPanel.STEEL
const LIT := SettingsPanel.LIT
const WARN := SettingsPanel.WARN
const BAD := SettingsPanel.BAD
const SEVERITY := {Findings.NOTE: STEEL, Findings.WARN: WARN, Findings.BAD: BAD}
const GROUP_TONES := {ResolveLevers.READ: STEEL, ResolveLevers.REVERSIBLE: WARN, ResolveLevers.DESTRUCTIVE: BAD}
const GROUP_WORDS := {ResolveLevers.READ: "LOOK", ResolveLevers.REVERSIBLE: "WITH A WAY BACK", ResolveLevers.DESTRUCTIVE: "NO WAY BACK"}
const TONES := {"": ACCENT, "warn": WARN, "bad": BAD, "good": LIT}
const HINTS := "! close · tab page · ↑↓ finding · ←→ lever · ⏎ pull"
const SHEET_HINTS := "esc back · ⏎ preview, then confirm · ctrl+←→ on · pgup pgdn value · ctrl+pgup pgdn minutes"
const TABS := ["findings", "inputs", "log"]
const INPUT_HINTS := "! close · tab page · ↑↓ input · ←→ change · ⌫ default · ⏎ reason, held ⏎ apply · ctrl+z undo mine · c clear · k advisory"
const SHEET := Vector2(580.0, 292.0)
const OUTCOMES := {"ok": LIT, "dry-run": WARN, "failed": BAD, "refused": BAD}

## A request for the control server: ResolveDesk's paths.
signal requested(path: String, body: Dictionary)

var findings := Findings.new()
var levers := ResolveLevers.new()
## Who sits here: {view_only, operator, key}.
var seat := {}
## The picked finding's id and which of its levers the cursor is on.
var picked := ""
var cursor := 0
## The feed's word for the head: its state and the cluster's name.
var feed_state := ""
var title := ""
var tab := "findings"
var desk := ResolveDesk.new()
var page := SolverInputsPage.new()
## The body the console has picked, for a lever pulled off the shelf: {kind, id, name}.
var focus := {}
## The bodies a lever may be pulled on, by kind ({kind: [{kind, id, name}]}): the sheet's choice.
var candidates := {}
## The server's log (newest first), what stands now and what is live.
var audit: Array = []
var standing: Array = []
var changes: Array = []
var _hits: Array[Dictionary] = []
var _edit: LineEdit
var _edit_for := ""
var _notice := ""
var _notice_until := 0.0
var _enter_fresh := false
var _mouse_hold := false


func _init() -> void:
	name = "ResolvePanel"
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
	_edit.text_changed.connect(_on_typed)
	_edit.text_submitted.connect(func(_text: String) -> void: enter())
	_edit.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			escape()
			_edit.accept_event())
	add_child(_edit)


func open() -> void:
	visible = true
	_place()
	queue_redraw()


func close() -> void:
	desk.cancel()
	_edit.visible = false
	visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()


## Esc: a sheet is left, else a step of the inputs' apply is taken back, else the panel closes.
func escape() -> void:
	if not desk.active() and tab == "inputs" and page.escape():
		if is_inside_tree():
			get_viewport().gui_release_focus()
		return
	if desk.active():
		desk.cancel()
		_edit.visible = false
		if is_inside_tree():
			get_viewport().gui_release_focus()
	else:
		close()


func say(text: String) -> void:
	_notice = text
	_notice_until = Time.get_ticks_msec() / 1000.0 + 4.0


func _send(request: Dictionary) -> void:
	if not request.is_empty():
		requested.emit(str(request["path"]), request["body"])


func _on_typed(text: String) -> void:
	if _edit_for == "reason":
		desk.set_reason(text)
	elif _edit_for == "typed":
		desk.typed = text


## What `lever` would act on: the shown finding's target when it is of the lever's kind, else
## the body the console has picked when that is; {} when neither is.
func target_of(lever: ResolveLevers.Lever) -> Dictionary:
	if lever.needs.is_empty():
		return {"kind": "", "id": "", "name": ""}
	var finding := shown()
	if finding != null and str(finding.target.get("kind", "")) == lever.needs:
		return finding.target
	if str(focus.get("kind", "")) == lever.needs:
		return focus
	var listed: Array = candidates.get(lever.needs, [])
	return listed[0] if not listed.is_empty() else {}


## The bodies the sheet offers for its lever: the candidates of its kind, the target among them.
func choices() -> Array:
	if desk.lever == null or desk.undo or desk.lever.needs.is_empty():
		return []
	var listed: Array = candidates.get(desk.lever.needs, []).duplicate()
	if not listed.any(func(row: Dictionary) -> bool: return row.get("id", "") == desk.target.get("id", "")):
		listed.push_front(desk.target)
	return listed


## Moves the sheet's lever to the next (or the one before) of its choices.
func turn_target(by: int) -> void:
	var listed := choices()
	if listed.size() < 2 or not desk.stage in [ResolveDesk.REASON, ResolveDesk.READY]:
		return
	var at := 0
	for index in listed.size():
		if listed[index].get("id", "") == desk.target.get("id", ""):
			at = index
	desk.retarget(listed[posmod(at + by, listed.size())])


## Pulls `lever` (on `on` when given): a read is asked at once, a change opens its sheet.
func pull(lever: ResolveLevers.Lever, on: Dictionary = {}, undo: bool = false) -> void:
	var why := levers.blocked(lever, seat)
	if not why.is_empty():
		say("%s: %s" % [lever.label, why])
		return
	var target := on if not on.is_empty() else target_of(lever)
	if target.is_empty():
		say("%s: pick a %s first" % [lever.label, lever.needs.replace("_", " ")])
		return
	_send(desk.begin(lever, target, str(seat.get("operator", "")), undo))
	_edit.text = ""
	_edit_for = ""


## Enter: the lever under the cursor is pulled; in a sheet the reason goes for its preview,
## and a preview is confirmed where a press does that.
func enter() -> void:
	if not desk.active() and tab == "inputs":
		page.enter(_edit.text)
		if page.phase == SolverInputsPage.ARMED and is_inside_tree():
			get_viewport().gui_release_focus()
		_enter_fresh = false
		return
	match desk.stage:
		ResolveDesk.IDLE:
			var listed := offered()
			if tab == "findings" and cursor < listed.size():
				pull(listed[cursor])
		ResolveDesk.REASON:
			desk.set_reason(_edit.text if _edit_for == "reason" else desk.reason)
			_send(desk.ask_preview())
		ResolveDesk.READY:
			_send(desk.press())
		ResolveDesk.DONE:
			escape()


## The server's answer to a request of the desk's.
func answer(path: String, ok: bool, body: Dictionary) -> void:
	if page.awaits(path):
		_send(page.answer(path, ok, body, str(seat.get("operator", ""))))
		return
	desk.answer(path, ok, body, ApiSource.now())
	if desk.stage == ResolveDesk.READY:
		_edit.text = ""
		_enter_fresh = false


func _place() -> void:
	if not is_inside_tree():
		size = Vector2(WIDTH, HEIGHT)
		return
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * PAD), minf(HEIGHT, screen.y - TOP - PAD))
	position = Vector2(floorf((screen.x - size.x) / 2.0), TOP)


func _process(delta: float) -> void:
	if not visible:
		return
	_place()
	desk.tick(ApiSource.now())
	if desk.stage == ResolveDesk.READY and desk.confirm() == ResolveLevers.HOLD:
		if (_enter_fresh and Input.is_key_pressed(KEY_ENTER)) or _mouse_hold:
			_send(desk.hold(delta))
		else:
			_enter_fresh = false
			desk.release()
	elif not desk.active() and tab == "inputs" and page.phase == SolverInputsPage.ARMED:
		if (_enter_fresh and Input.is_key_pressed(KEY_ENTER)) or _mouse_hold:
			_send(page.hold(delta, str(seat.get("operator", ""))))
		else:
			_enter_fresh = false
			page.release()
	else:
		_mouse_hold = false
	if not desk.active() and tab == "inputs":
		_send(page.due(Time.get_ticks_msec() / 1000.0))
	queue_redraw()


## The planner's switch: from acting to advisory, or back.
func switch_planner() -> void:
	var lever := levers.by_id(SolverInputs.KILL)
	var acting := page.inputs.acting()
	if acting < 0.0:
		say("planner: needs its inputs on the control server")
	else:
		pull(lever, {}, acting == 0.0)


## The finding the detail shows: the picked one while it stands, else the worst.
func shown() -> Findings.Finding:
	var finding := findings.by_id(picked)
	if finding == null and not findings.listed.is_empty():
		finding = findings.listed[0]
	return finding


## The levers of the shown finding, as the catalogue has them.
func offered() -> Array[ResolveLevers.Lever]:
	var listed: Array[ResolveLevers.Lever] = []
	var finding := shown()
	if finding != null:
		for id in finding.levers:
			var lever := levers.by_id(id)
			if lever != null:
				listed.append(lever)
	return listed


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled()
	if event.echo and not event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return
	key(event.keycode, event.unicode, event.ctrl_pressed or event.meta_pressed)


## A key while the panel shows.
func key(keycode: int, unicode: int = 0, ctrl: bool = false) -> void:
	if keycode == KEY_ESCAPE or (unicode == 33 and not desk.active()):
		escape()
		return
	if desk.active():
		match keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if desk.stage == ResolveDesk.READY and desk.confirm() == ResolveLevers.HOLD:
					_enter_fresh = true
				else:
					enter()
			KEY_LEFT, KEY_RIGHT:
				if ctrl:
					turn_target(-1 if keycode == KEY_LEFT else 1)
			KEY_PAGEUP, KEY_PAGEDOWN:
				var by := 1 if keycode == KEY_PAGEUP else -1
				if ctrl and desk.has_minutes():
					desk.step_minutes(by)
				elif desk.has_value():
					desk.step_value(by)
		return
	if keycode == KEY_K:
		switch_planner()
		return
	if tab == "inputs":
		if keycode in [KEY_ENTER, KEY_KP_ENTER]:
			if page.phase == SolverInputsPage.ARMED:
				_enter_fresh = true
			else:
				enter()
			return
		if page.key(keycode, ctrl, str(seat.get("operator", ""))):
			return
	match keycode:
		KEY_TAB:
			tab = TABS[posmod(TABS.find(tab) + 1, TABS.size())]
		KEY_1, KEY_2, KEY_3:
			if keycode - KEY_1 < TABS.size():
				tab = TABS[keycode - KEY_1]
		KEY_ENTER, KEY_KP_ENTER:
			enter()
		KEY_UP, KEY_DOWN:
			_step(-1 if keycode == KEY_UP else 1)
		KEY_LEFT, KEY_RIGHT:
			var count := offered().size()
			if count > 0:
				cursor = posmod(cursor + (-1 if keycode == KEY_LEFT else 1), count)


func _step(by: int) -> void:
	var listed := findings.listed
	if listed.is_empty():
		return
	var finding := shown()
	var at := maxi(listed.find(finding), 0)
	picked = listed[clampi(at + by, 0, listed.size() - 1)].id
	cursor = 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				click(event.position)
			else:
				_mouse_hold = false
		accept_event()


## A click at `point` (the panel's own coordinates): what is drawn there answers.
func click(point: Vector2) -> void:
	for index in range(_hits.size() - 1, -1, -1):
		if _hits[index]["rect"].has_point(point):
			_hits[index]["act"].call()
			return


func _hit(rect: Rect2, act: Callable) -> void:
	_hits.append({"rect": rect, "act": act})


func _draw() -> void:
	_hits.clear()
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	_draw_head(font, bold)
	var body := Rect2(PAD, HEAD, size.x - 2.0 * PAD, size.y - HEAD - FOOT)
	var page_edit := false
	if tab == "log":
		_draw_log(body, font, bold)
	elif tab == "inputs":
		page_edit = page.draw(self, body, font, bold)
	else:
		var shelf := minf(SHELF, body.size.y * 0.42)
		var upper := Rect2(body.position, Vector2(body.size.x, body.size.y - shelf - 6.0))
		_draw_list(Rect2(upper.position, Vector2(LIST, upper.size.y)), font, bold)
		_draw_detail(Rect2(upper.position.x + LIST + 14.0, upper.position.y, upper.size.x - LIST - 14.0, upper.size.y), font, bold)
		draw_line(Vector2(PAD, upper.end.y + 3.0), Vector2(size.x - PAD, upper.end.y + 3.0), EDGE, 1.0)
		_draw_shelf(Rect2(body.position.x, upper.end.y + 8.0, body.size.x, shelf - 2.0), font, bold)
	var noticed := Time.get_ticks_msec() / 1000.0 < _notice_until
	draw_string(font, Vector2(PAD, size.y - 8.0), _notice if noticed else (SHEET_HINTS if desk.active() else (INPUT_HINTS if tab == "inputs" else HINTS)), HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 8, Color(WARN if noticed else ACCENT, 0.9 if noticed else 0.8))
	var wanted := "inputs" if page_edit else ""
	if desk.active():
		_hits.clear()  # nothing under the sheet answers
		wanted = _draw_sheet(font, bold)
	if wanted != _edit_for:
		_edit_for = wanted
		_edit.text = desk.reason if wanted == "reason" else (page.reason if wanted == "inputs" else "")
	_edit.visible = wanted != ""
	if _edit.visible and is_inside_tree() and not _edit.has_focus():
		_edit.grab_focus()
		_edit.caret_column = _edit.text.length()


func _draw_head(font: Font, bold: Font) -> void:
	var worst: Color = SEVERITY.get(findings.worst(), ACCENT)
	ResolveMark.paint(self, Vector2(PAD + 8.0, 20.0), 8.0, worst)
	draw_string(Hud.sans(true), Vector2(PAD + 24.0, 24.5), "RESOLVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	var x := PAD + 104.0
	for index in TABS.size():
		var page: String = TABS[index]
		var text := "%d %s" % [index + 1, page]
		var width := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 16.0
		var rect := Rect2(x, 10.0, width, 20.0)
		var active := page == tab
		draw_rect(rect, Color(ACCENT, 0.26 if active else 0.06))
		draw_rect(rect, Color(ACCENT, 0.9 if active else 0.3), false, 1.0)
		draw_string(bold if active else font, rect.position + Vector2(8.0, 14.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 1.0 if active else 0.65))
		_hit(rect, func() -> void: tab = page)
		x += width + 4.0
	x += 6.0
	var acting := page.inputs.acting()
	var planner_word := "planner" if acting < 0.0 else ("ACTING" if acting == 1.0 else "ADVISORY")
	var planner: Color = STEEL if acting < 0.0 else (LIT if acting == 1.0 else WARN)
	var plate := Rect2(x, 10.0, 40.0 + font.get_string_size(planner_word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x, 20.0)
	draw_rect(plate, Color(planner, 0.1))
	draw_rect(plate, Color(planner, 0.8 if acting >= 0.0 else 0.3), false, 1.0)
	var track := Rect2(plate.position + Vector2(5.0, 5.0), Vector2(22.0, 10.0))
	draw_rect(track, Color(planner, 0.2))
	draw_rect(track, Color(planner, 0.9), false, 1.0)
	draw_rect(Rect2(track.position.x + (track.size.x - 9.0 if acting == 1.0 else 2.0), track.position.y + 2.0, 7.0, 6.0), planner)
	draw_string(bold if acting >= 0.0 else font, plate.position + Vector2(33.0, 14.0), planner_word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(planner, 1.0 if acting >= 0.0 else 0.6))
	_hit(plate, switch_planner)
	x = plate.end.x + 8.0
	for severity in [Findings.BAD, Findings.WARN, Findings.NOTE]:
		var count := findings.listed.filter(func(finding: Findings.Finding) -> bool: return finding.severity == severity).size()
		var tone: Color = SEVERITY[severity]
		var chip := Rect2(x, 12.0, 34.0, 16.0)
		draw_rect(chip, Color(tone, 0.16 if count > 0 else 0.04))
		draw_rect(chip, Color(tone, 0.8 if count > 0 else 0.25), false, 1.0)
		draw_rect(Rect2(chip.position + Vector2(5.0, 5.0), Vector2(6.0, 6.0)), Color(tone, 1.0 if count > 0 else 0.35))
		draw_string(bold, chip.position + Vector2(16.0, 12.0), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(tone, 1.0 if count > 0 else 0.4))
		x += 38.0
	var right := size.x - PAD
	for chip in [[feed_state, LIT if feed_state == FeedGate.LIVE else WARN], [levers.mode if levers.known else "no control", (WARN if levers.mode == "dry-run" else LIT) if levers.known else STEEL], [title, ACCENT]]:
		var word: String = chip[0]
		if word.is_empty():
			continue
		var tone: Color = chip[1]
		var width := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
		var rect := Rect2(right - width, 12.0, width, 16.0)
		draw_rect(rect, Color(tone, 0.08))
		draw_rect(rect, Color(tone, 0.45), false, 1.0)
		draw_circle(rect.position + Vector2(9.0, 8.0), 3.0, tone)
		draw_string(font, rect.position + Vector2(17.0, 11.5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(tone, 0.95))
		right -= width + 6.0
	draw_line(Vector2(PAD, HEAD - 6.0), Vector2(size.x - PAD, HEAD - 6.0), EDGE, 1.0)


func _draw_list(room: Rect2, font: Font, bold: Font) -> void:
	var listed := findings.listed
	if listed.is_empty():
		var centre := room.get_center() - Vector2(0.0, 8.0)
		draw_arc(centre, 22.0, 0.0, TAU, 40, Color(LIT, 0.8), 1.6, true)
		draw_polyline(PackedVector2Array([centre + Vector2(-9.0, 1.0), centre + Vector2(-3.0, 8.0), centre + Vector2(10.0, -8.0)]), LIT, 2.0, true)
		draw_string(font, Vector2(room.position.x, centre.y + 42.0), "all clear", HORIZONTAL_ALIGNMENT_CENTER, room.size.x, 10, Color(LIT, 0.9))
		return
	var now := ApiSource.now()
	var current := shown()
	var fits := int(room.size.y / ITEM)
	var first := clampi(listed.find(current) - fits + 1, 0, maxi(listed.size() - fits, 0))
	for index in range(first, mini(listed.size(), first + fits)):
		var finding := listed[index]
		var rect := Rect2(room.position.x, room.position.y + (index - first) * ITEM, room.size.x, ITEM - 3.0)
		var tone: Color = SEVERITY[finding.severity]
		var active := finding == current
		draw_rect(rect, Color(tone, 0.16 if active else 0.05))
		draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), tone)
		if active:
			draw_rect(rect, Color(tone, 0.7), false, 1.0)
		paint_kind(self, finding.kind, rect.position + Vector2(20.0, rect.size.y / 2.0), 8.0, tone)
		draw_string(bold, rect.position + Vector2(38.0, 14.0), finding.title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 84.0, 11, TEXT)
		draw_string(font, rect.position + Vector2(38.0, 27.0), finding.subject, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 84.0, 9, Color(TEXT, 0.6))
		draw_string(font, rect.position + Vector2(rect.size.x - 44.0, 14.0), SlurmQueue.age_text(finding.age(now)), HORIZONTAL_ALIGNMENT_RIGHT, 38.0, 10, Color(tone, 0.95))
		var share := -1.0
		for row in finding.evidence:
			if float(row["share"]) >= 0.0:
				share = float(row["share"])
				break
		if share >= 0.0:
			var track := Rect2(rect.end.x - 44.0, rect.position.y + 22.0, 38.0, 4.0)
			draw_rect(track, Color(1, 1, 1, 0.09))
			draw_rect(Rect2(track.position, Vector2(track.size.x * share, track.size.y)), Color(tone, 0.85))
		_hit(rect, func() -> void:
			picked = finding.id
			cursor = 0)
	if listed.size() > fits:
		draw_string(font, Vector2(room.position.x, room.end.y - 1.0), "%d of %d" % [mini(first + fits, listed.size()), listed.size()], HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 8, DIM)


func _draw_detail(room: Rect2, font: Font, bold: Font) -> void:
	var finding := shown()
	if finding == null:
		return
	var tone: Color = SEVERITY[finding.severity]
	paint_kind(self, finding.kind, room.position + Vector2(10.0, 12.0), 9.0, tone)
	draw_string(Hud.sans(true), room.position + Vector2(28.0, 16.0), finding.title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tone)
	var after := Hud.sans(true).get_string_size(finding.title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 38.0
	draw_string(font, room.position + Vector2(after, 16.0), finding.subject, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - after - 50.0, 10, TEXT)
	draw_string(font, room.position + Vector2(room.size.x - 60.0, 16.0), SlurmQueue.age_text(finding.age(ApiSource.now())), HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 10, Color(tone, 0.9))
	var y := room.position.y + 30.0
	var listed := offered()
	var levers_top := room.end.y - 30.0
	for row in finding.evidence:
		if y + EVIDENCE > levers_top - 4.0:
			break
		var colour: Color = TONES.get(str(row["tone"]), ACCENT)
		draw_string(font, Vector2(room.position.x, y + 13.0), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, 104.0, 10, Color(TEXT, 0.7))
		var text_at := room.position.x + 112.0
		if float(row["share"]) >= 0.0:
			var track := Rect2(room.position.x + 112.0, y + 6.0, 150.0, 7.0)
			draw_rect(track, Color(1, 1, 1, 0.09))
			draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(float(row["share"]), 0.0, 1.0), track.size.y)), Color(colour, 0.85))
			text_at = track.end.x + 10.0
		draw_string(bold, Vector2(text_at, y + 13.0), str(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, room.end.x - text_at, 10, colour if str(row["tone"]) != "" else TEXT)
		y += EVIDENCE
	var x := room.position.x
	cursor = clampi(cursor, 0, maxi(listed.size() - 1, 0))
	for index in listed.size():
		var lever := listed[index]
		var width := _lever_width(lever, font)
		if x + width > room.end.x:
			break
		_draw_lever(lever, Rect2(x, levers_top, width, 24.0), font, index == cursor, true)
		var at := index
		_hit(Rect2(x, levers_top, width, 24.0), func() -> void:
			cursor = at
			pull(lever))
		x += width + 6.0


## What a lever's chip says: why it cannot be pulled, unless that is what the whole shelf says.
func _why(lever: ResolveLevers.Lever) -> String:
	var why := levers.blocked(lever, seat)
	return "" if why == common() else why


## The one reason no lever can be pulled ("" when each has its own): no control server.
func common() -> String:
	return "" if levers.known else "needs: %s" % (ResolveLevers.NO_LEVERS if levers.reachable else ResolveLevers.NO_SERVER)


func _lever_width(lever: ResolveLevers.Lever, font: Font) -> float:
	var why := _why(lever)
	return 28.0 + font.get_string_size(lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + (font.get_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 14.0 if why != "" else 6.0)


## A lever as a button: its level's mark, its label, and while it cannot be pulled a chip
## with what it needs.
func _draw_lever(lever: ResolveLevers.Lever, rect: Rect2, font: Font, active: bool, framed: bool) -> void:
	var tone: Color = GROUP_TONES[lever.group]
	var why := levers.blocked(lever, seat)
	var ready := why.is_empty()
	if framed:
		draw_rect(rect, Color(tone, (0.2 if ready else 0.05) + (0.08 if active else 0.0)))
		draw_rect(rect, Color(tone, 0.9 if ready else 0.3), false, 2.0 if active else 1.0)
	var middle := rect.position.y + rect.size.y / 2.0
	paint_level(self, lever, Vector2(rect.position.x + 11.0, middle), Color(tone, 1.0 if ready else 0.55))
	draw_string(font, Vector2(rect.position.x + 22.0, middle + 3.5), lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 1.0 if ready else 0.5))
	why = _why(lever)
	if not why.is_empty():
		var at := rect.position.x + 26.0 + font.get_string_size(lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var room := rect.end.x - at - 2.0
		if room > 24.0:
			draw_string(font, Vector2(at + 4.0, middle + 3.0), why, HORIZONTAL_ALIGNMENT_LEFT, room - 4.0, 8, Color(STEEL, 0.9))


## Every lever, a column a group.
func _draw_shelf(room: Rect2, font: Font, bold: Font) -> void:
	var wanted := {}
	for lever in offered():
		wanted[lever.id] = true
	var widths := [0.3, 0.36, 0.34]
	if common() != "":
		var width := font.get_string_size(common(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
		var chip := Rect2(room.end.x - width, room.position.y - 2.0, width, 15.0)
		draw_rect(chip, Color(STEEL, 0.08))
		draw_rect(chip, Color(STEEL, 0.45), false, 1.0)
		paint_level(self, levers.levers[-1], chip.position + Vector2(9.0, 7.5), STEEL)
		draw_string(font, chip.position + Vector2(18.0, 11.0), common(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(STEEL, 0.95))
	var x := room.position.x
	for at in ResolveLevers.GROUPS.size():
		var group: String = ResolveLevers.GROUPS[at]
		var width: float = room.size.x * widths[at]
		var tone: Color = GROUP_TONES[group]
		draw_rect(Rect2(x, room.position.y + 1.0, 3.0, 9.0), tone)
		draw_string(bold, Vector2(x + 8.0, room.position.y + 9.5), GROUP_WORDS[group], HORIZONTAL_ALIGNMENT_LEFT, width - 12.0, 9, Color(tone, 0.95))
		var listed := levers.of_group(group)
		var rows := maxi(int((room.size.y - 14.0) / LEVER), 1)
		var columns := int(ceil(float(listed.size()) / rows))
		var pitch := (width - 8.0) / maxi(columns, 1)
		for index in listed.size():
			var lever := listed[index]
			var rect := Rect2(x + (index / rows) * pitch, room.position.y + 14.0 + (index % rows) * LEVER, pitch - 6.0, LEVER - 1.0)
			if wanted.has(lever.id):
				draw_rect(rect, Color(tone, 0.14))
				draw_rect(Rect2(rect.position, Vector2(2.0, rect.size.y)), tone)
			_draw_lever(lever, rect, font, false, false)
			_hit(rect, func() -> void: pull(lever))
		x += width


static func clock(at: float) -> String:
	var time := Time.get_time_dict_from_unix_time(int(at) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%d:%02d" % [time["hour"], time["minute"]]


func _button(rect: Rect2, text: String, tone: Color, strong: bool, font: Font, act: Callable) -> void:
	draw_rect(rect, Color(tone, 0.2 if strong else 0.05))
	draw_rect(rect, Color(tone, 0.9 if strong else 0.35), false, 1.0)
	draw_string(font, rect.position + Vector2(0.0, rect.size.y / 2.0 + 3.5), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, Color(tone if strong else DIM, 1.0 if strong else 0.7))
	_hit(rect, act)


func _stepper(at: Vector2, label: String, text: String, share: float, font: Font, step: Callable) -> void:
	draw_string(font, at + Vector2(0.0, 12.0), label, HORIZONTAL_ALIGNMENT_LEFT, 70.0, 10, Color(TEXT, 0.7))
	var less := Rect2(at.x + 72.0, at.y, 16.0, 16.0)
	var track := Rect2(less.end.x + 4.0, at.y + 5.0, 110.0, 6.0)
	var more := Rect2(track.end.x + 4.0, at.y, 16.0, 16.0)
	for button in [[less, -1], [more, 1]]:
		var rect: Rect2 = button[0]
		var by: int = button[1]
		draw_rect(rect, Color(ACCENT, 0.06))
		draw_rect(rect, Color(ACCENT, 0.35), false, 1.0)
		var centre := rect.get_center()
		draw_line(centre - Vector2(3.5, 0.0), centre + Vector2(3.5, 0.0), ACCENT, 1.4)
		if by > 0:
			draw_line(centre - Vector2(0.0, 3.5), centre + Vector2(0.0, 3.5), ACCENT, 1.4)
		_hit(rect, func() -> void: step.call(by))
	draw_rect(track, Color(1, 1, 1, 0.09))
	draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(share, 0.0, 1.0), track.size.y)), Color(ACCENT, 0.85))
	draw_string(Hud.monospace(true), Vector2(more.end.x + 8.0, at.y + 12.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, TEXT)


## The sheet of the pull under way; returns which text the line edit holds now ("reason",
## "typed" or "" for none).
func _draw_sheet(font: Font, bold: Font) -> String:
	var lever := desk.lever
	var tone: Color = GROUP_TONES[lever.group]
	var room := Rect2(floorf((size.x - minf(SHEET.x, size.x - 24.0)) / 2.0), floorf(maxf((size.y - SHEET.y) / 2.0, 8.0)), minf(SHEET.x, size.x - 24.0), minf(SHEET.y, size.y - 16.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, 0.6))
	draw_rect(room, Color(0.03, 0.04, 0.09, 1.0))
	draw_rect(room, Color(tone, 0.9), false, 1.0)
	draw_rect(Rect2(room.position, Vector2(room.size.x, 3.0)), tone)
	_hit(room, func() -> void: pass)
	var left := room.position.x + 14.0
	var width := room.size.x - 28.0
	paint_level(self, lever, Vector2(left + 6.0, room.position.y + 20.0), tone)
	var name := lever.label.to_upper() + ("  ·  " + lever.undo.to_upper() if desk.undo else "")
	draw_string(Hud.sans(true), Vector2(left + 20.0, room.position.y + 24.5), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tone)
	var after := Hud.sans(true).get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 32.0
	draw_string(bold, Vector2(left + after, room.position.y + 24.5), str(desk.target.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, width - after - 110.0, 11, TEXT)
	var word: String = GROUP_WORDS[lever.group].to_lower() if not desk.undo else "the way back"
	draw_string(font, Vector2(left, room.position.y + 24.0), word, HORIZONTAL_ALIGNMENT_RIGHT, width, 9, Color(tone, 0.85))
	draw_line(Vector2(left, room.position.y + 34.0), Vector2(left + width, room.position.y + 34.0), EDGE, 1.0)
	var y := room.position.y + 44.0
	var wanted := ""
	if not lever.changes() or desk.stage == ResolveDesk.DONE:
		_draw_result(Rect2(left, y, width, room.end.y - y - 40.0), font, bold)
	else:
		draw_string(font, Vector2(left, y + 13.0), "reason", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 10, Color(TEXT, 0.7))
		var field := Rect2(left + 72.0, y, width - 72.0, 20.0)
		if desk.stage == ResolveDesk.REASON:
			wanted = "reason"
			_edit.position = field.position
			_edit.size = field.size
		else:
			draw_rect(field, Color(1, 1, 1, 0.04))
			draw_string(font, field.position + Vector2(5.0, 13.5), desk.reason, HORIZONTAL_ALIGNMENT_LEFT, field.size.x - 10.0, 10, TEXT)
		y += 26.0
		var listed := choices()
		if listed.size() > 1:
			draw_string(font, Vector2(left, y + 11.0), "on", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 10, Color(TEXT, 0.7))
			var chip_x := left + 72.0
			for row: Dictionary in listed:
				var text := str(row.get("name", row.get("id", "")))
				var chip := Rect2(chip_x, y, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 12.0, 16.0)
				if chip.end.x > left + width:
					draw_string(font, Vector2(chip_x, y + 11.0), "+%d" % (listed.size() - listed.find(row)), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
					break
				var active: bool = row.get("id", "") == desk.target.get("id", "")
				draw_rect(chip, Color(ACCENT, 0.26 if active else 0.05))
				draw_rect(chip, Color(ACCENT, 0.9 if active else 0.25), false, 1.0)
				draw_string(font, chip.position + Vector2(6.0, 11.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(TEXT, 1.0 if active else 0.6))
				_hit(chip, func() -> void: desk.retarget(row))
				chip_x = chip.end.x + 4.0
			y += 22.0
		draw_string(font, Vector2(left, y + 10.0), "by", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 10, Color(TEXT, 0.7))
		draw_string(bold, Vector2(left + 72.0, y + 10.0), desk.by if desk.by else "—", HORIZONTAL_ALIGNMENT_LEFT, 200.0, 10, TEXT if desk.by else BAD)
		y += 18.0
		var column := left
		if desk.has_value():
			var low := float(lever.bounds.get("low", 0))
			var high := float(lever.bounds.get("high", 1))
			_stepper(Vector2(column, y), "nodes", str(desk.value), (desk.value - low) / maxf(high - low, 1.0), font, desk.step_value)
			column += 270.0
		if desk.has_minutes():
			_stepper(Vector2(column, y), "minutes", "%dm" % desk.minutes, float(desk.minutes) / maxf(float(lever.bounds.get("minutes_most", 60)), 1.0), font, desk.step_minutes)
		if desk.has_value() or desk.has_minutes():
			y += 24.0
		draw_line(Vector2(left, y + 2.0), Vector2(left + width, y + 2.0), EDGE, 1.0)
		y += 10.0
		match desk.stage:
			ResolveDesk.REASON:
				draw_string(font, Vector2(left, y + 12.0), desk.error if desk.error else "⏎ preview: nothing is done yet", HORIZONTAL_ALIGNMENT_LEFT, width, 10, BAD if desk.error else Color(TEXT, 0.55))
			ResolveDesk.PREVIEWING, ResolveDesk.APPLYING:
				var turn := Time.get_ticks_msec() / 1000.0 * 5.0
				draw_arc(Vector2(left + 8.0, y + 8.0), 6.0, turn, turn + 4.0, 12, tone, 1.6, true)
				draw_string(font, Vector2(left + 22.0, y + 12.0), "asking" if desk.stage == ResolveDesk.PREVIEWING else "sent", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 0.7))
			ResolveDesk.READY:
				wanted = _draw_preview(Rect2(left, y, width, room.end.y - y - 12.0), font, bold, tone)
	var foot := room.end.y - 30.0
	if desk.stage == ResolveDesk.DONE or not lever.changes():
		_button(Rect2(room.end.x - 84.0, foot, 70.0, 20.0), "close", STEEL, true, font, escape)
		var back: Variant = desk.result.get("undo")
		if back is Dictionary and not back.is_empty() and bool(desk.result.get("ok", false)):
			var again := lever
			var on := desk.target
			_button(Rect2(room.end.x - 84.0 - 126.0, foot, 120.0, 20.0), "↶ %s" % str(back.get("word", "undo")), WARN, true, font, func() -> void: pull(again, on, true))
	elif desk.stage == ResolveDesk.REASON:
		_button(Rect2(room.end.x - 84.0, foot, 70.0, 20.0), "preview", tone, not desk.reason.is_empty() or not _edit.text.strip_edges().is_empty(), font, enter)
		_button(Rect2(room.end.x - 84.0 - 76.0, foot, 70.0, 20.0), "cancel", STEEL, false, font, escape)
	return wanted


## What the server said it will do, and the confirmation it wants.
func _draw_preview(room: Rect2, font: Font, bold: Font, tone: Color) -> String:
	var preview := desk.preview
	var y := room.position.y
	var will: Array = preview["will"] if preview.get("will") is Array else []
	for line in will.slice(0, 4):
		draw_rect(Rect2(room.position.x + 2.0, y + 5.0, 5.0, 5.0), tone)
		draw_string(bold, Vector2(room.position.x + 14.0, y + 12.0), str(line), HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 14.0, 11, TEXT)
		y += 17.0
	if str(preview.get("runs", "")) != "":
		draw_string(font, Vector2(room.position.x + 14.0, y + 11.0), "$ " + str(preview["runs"]), HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 14.0, 9, Color(STEEL, 0.9))
		y += 16.0
	y += 4.0
	var x := room.position.x
	var chips := []
	if int(preview.get("loses", 0)) > 0:
		chips.append(["loses %d" % int(preview["loses"]), BAD])
	if levers.mode == "dry-run":
		chips.append(["dry run: nothing changes", WARN])
	if str(preview.get("undo", "")) != "":
		chips.append(["↶ %s" % preview["undo"], LIT])
	elif desk.lever.group == ResolveLevers.DESTRUCTIVE:
		chips.append(["no way back", BAD])
	if float(preview.get("ends_in", 0.0)) > 0.0:
		chips.append(["ends by itself in %s" % SlurmQueue.age_text(float(preview["ends_in"])), LIT])
	if float(preview.get("cost_per_hour", 0.0)) > 0.0:
		chips.append(["+$%.2f/h" % float(preview["cost_per_hour"]), WARN])
	for chip in chips:
		var text: String = chip[0]
		var colour: Color = chip[1]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 14.0
		draw_rect(Rect2(x, y, width, 16.0), Color(colour, 0.1))
		draw_rect(Rect2(x, y, width, 16.0), Color(colour, 0.6), false, 1.0)
		draw_string(font, Vector2(x + 7.0, y + 11.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, colour)
		x += width + 6.0
	var bar := Rect2(room.position.x, room.end.y - 24.0, room.size.x, 22.0)
	var left := desk.preview_left(ApiSource.now())
	draw_string(font, Vector2(room.position.x, bar.position.y - 6.0), "preview good for %ds" % int(left), HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 8, Color(DIM, 0.8))
	match desk.confirm():
		ResolveLevers.HOLD:
			var share := clampf(desk.held / ResolveLevers.HOLD_SECONDS, 0.0, 1.0)
			draw_rect(bar, Color(tone, 0.08))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(tone, 0.55))
			draw_rect(bar, Color(tone, 0.9), false, 1.0)
			draw_string(bold, bar.position + Vector2(0.0, 15.0), "hold ⏎ to confirm", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 10, TEXT)
			_hit(bar, func() -> void: _mouse_hold = true)
		ResolveLevers.TYPE:
			var phrase := desk.phrase()
			draw_string(font, Vector2(bar.position.x, bar.position.y + 15.0), "type", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 0.7))
			draw_string(bold, Vector2(bar.position.x + 34.0, bar.position.y + 15.0), phrase, HORIZONTAL_ALIGNMENT_LEFT, 180.0, 10, tone)
			var field := Rect2(bar.position.x + 222.0, bar.position.y + 1.0, bar.size.x - 222.0 - 84.0, 20.0)
			_edit.position = field.position
			_edit.size = field.size
			_button(Rect2(bar.end.x - 76.0, bar.position.y + 1.0, 76.0, 20.0), "confirm", tone, desk.typed == phrase, font, enter)
			if desk.error:
				draw_string(font, Vector2(room.position.x, bar.position.y - 6.0), desk.error, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 120.0, 9, BAD)
			return "typed"
		_:
			_button(bar, "⏎ confirm", tone, true, font, enter)
	return ""


## A read's answer, or what a pull came to: a mark and the server's lines.
func _draw_result(room: Rect2, font: Font, _bold: Font) -> void:
	if desk.stage == ResolveDesk.READING:
		var turn := Time.get_ticks_msec() / 1000.0 * 5.0
		draw_arc(room.position + Vector2(8.0, 10.0), 6.0, turn, turn + 4.0, 12, STEEL, 1.6, true)
		return
	var good := bool(desk.result.get("ok", false))
	var tone := LIT if good else BAD
	var outcome := str(desk.result.get("outcome", ""))
	if outcome == "dry-run":
		tone = WARN
	var y := room.position.y
	if desk.lever.changes() or not good:
		var centre := Vector2(room.position.x + 9.0, y + 9.0)
		draw_arc(centre, 8.0, 0.0, TAU, 24, tone, 1.5, true)
		if good:
			draw_polyline(PackedVector2Array([centre + Vector2(-4.0, 0.0), centre + Vector2(-1.0, 3.5), centre + Vector2(4.5, -3.5)]), tone, 1.6, true)
		else:
			draw_line(centre - Vector2(3.5, 3.5), centre + Vector2(3.5, 3.5), tone, 1.6, true)
			draw_line(centre + Vector2(-3.5, 3.5), centre + Vector2(3.5, -3.5), tone, 1.6, true)
		draw_string(Hud.monospace(true), Vector2(room.position.x + 26.0, y + 13.0), desk.error if not good else (outcome if outcome else "done"), HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 26.0, 11, tone)
		y += 26.0
	var lines: Array = desk.result["lines"] if desk.result.get("lines") is Array else []
	for index in lines.size():
		if y + 15.0 > room.end.y:
			break
		var text := str(lines[index])
		var cut := text.find("  ·  ")
		if cut > 0:
			draw_string(Hud.monospace(true), Vector2(room.position.x, y + 11.0), text.left(cut), HORIZONTAL_ALIGNMENT_LEFT, 150.0, 10, TEXT)
			var rest := text.substr(cut + 5)
			var wrapped := font.get_multiline_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 160.0, 10, 3)
			draw_multiline_string(font, Vector2(room.position.x + 160.0, y + 11.0), rest, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 160.0, 10, 3, Color(WARN, 0.95) if "error" in rest.to_lower() or "fail" in rest.to_lower() else Color(TEXT, 0.8))
			y += maxf(wrapped.y, 14.0) + 3.0
		else:
			draw_string(font if index > 0 else Hud.monospace(true), Vector2(room.position.x, y + 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, room.size.x, 10, TEXT if index == 0 else Color(TEXT, 0.8))
			y += 16.0


## The log page: what stands, what was pulled, what is live.
func _draw_log(room: Rect2, font: Font, bold: Font) -> void:
	var now := ApiSource.now()
	var y := room.position.y
	var split := room.size.x * 0.6
	draw_string(bold, Vector2(room.position.x, y + 10.0), "STANDING", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(WARN, 0.95))
	y += 16.0
	if standing.is_empty():
		draw_string(font, Vector2(room.position.x, y + 10.0), "nothing held", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
		y += 18.0
	for row in standing.slice(0, 3):
		if not row is Dictionary:
			continue
		var lever := levers.by_id(str(row.get("lever", "")))
		var target: Dictionary = row["target"] if row.get("target") is Dictionary else {}
		var rect := Rect2(room.position.x, y, split - 12.0, 20.0)
		draw_rect(rect, Color(WARN, 0.08))
		draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), WARN)
		draw_string(font, rect.position + Vector2(10.0, 14.0), "%s  %s" % [lever.label if lever else str(row.get("lever", "")), str(target.get("name", ""))], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 220.0, 10, TEXT)
		var until := float(row.get("until", 0.0))
		if until > 0.0:
			var track := Rect2(rect.end.x - 200.0, y + 8.0, 70.0, 4.0)
			draw_rect(track, Color(1, 1, 1, 0.09))
			draw_rect(Rect2(track.position, Vector2(track.size.x * clampf((until - now) / 3600.0, 0.0, 1.0), 4.0)), WARN)
			draw_string(font, Vector2(track.end.x + 6.0, y + 14.0), SlurmQueue.age_text(maxf(until - now, 0.0)), HORIZONTAL_ALIGNMENT_LEFT, 40.0, 9, WARN)
		if lever != null:
			_button(Rect2(rect.end.x - 76.0, y + 1.0, 74.0, 18.0), "↶ %s" % lever.undo, WARN, true, font, func() -> void: pull(lever, target, true))
		y += 23.0
	y += 4.0
	draw_string(bold, Vector2(room.position.x, y + 10.0), "PULLED", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ACCENT, 0.95))
	y += 16.0
	if audit.is_empty():
		draw_string(font, Vector2(room.position.x, y + 10.0), "no lever pulled yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	for row in audit:
		if y + 30.0 > room.end.y or not row is Dictionary:
			break
		var tone: Color = OUTCOMES.get(str(row.get("outcome", "")), STEEL)
		draw_rect(Rect2(room.position.x, y + 2.0, 3.0, 24.0), tone)
		draw_string(font, Vector2(room.position.x + 8.0, y + 11.0), clock(float(row.get("at", 0.0))), HORIZONTAL_ALIGNMENT_LEFT, 40.0, 9, DIM)
		draw_string(bold, Vector2(room.position.x + 48.0, y + 11.0), str(row.get("lever", "")), HORIZONTAL_ALIGNMENT_LEFT, 170.0, 10, TEXT)
		draw_string(font, Vector2(room.position.x + 224.0, y + 11.0), str(row.get("target", "")), HORIZONTAL_ALIGNMENT_LEFT, split - 224.0 - 90.0, 10, Color(TEXT, 0.8))
		draw_string(font, Vector2(room.position.x + split - 92.0, y + 11.0), str(row.get("outcome", "")), HORIZONTAL_ALIGNMENT_RIGHT, 78.0, 9, tone)
		draw_string(font, Vector2(room.position.x + 48.0, y + 23.0), "%s · %s" % [str(row.get("by", "")) if str(row.get("by", "")) != "" else "—", str(row.get("reason", ""))], HORIZONTAL_ALIGNMENT_LEFT, split - 62.0, 9, Color(TEXT, 0.5))
		y += 29.0
	var x := room.position.x + split + 6.0
	var width := room.size.x - split - 6.0
	y = room.position.y
	draw_line(Vector2(x - 8.0, y), Vector2(x - 8.0, room.end.y), EDGE, 1.0)
	draw_string(bold, Vector2(x, y + 10.0), "LIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(LIT, 0.95))
	y += 16.0
	var roll := levers.by_id("rollback-live-change")
	if changes.is_empty():
		draw_string(font, Vector2(x, y + 10.0), "no change listed", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	for row in changes:
		if y + 46.0 > room.end.y or not row is Dictionary:
			break
		var rollback: Dictionary = row["rollback"] if row.get("rollback") is Dictionary else {}
		var registered := bool(rollback.get("registered", false))
		draw_rect(Rect2(x, y, width, 42.0), Color(1, 1, 1, 0.03))
		draw_string(bold, Vector2(x + 8.0, y + 13.0), str(row.get("what", row.get("id", ""))), HORIZONTAL_ALIGNMENT_LEFT, width - 16.0, 10, TEXT)
		draw_string(font, Vector2(x + 8.0, y + 25.0), "%s ago · %s" % [SlurmQueue.age_text(maxf(now - float(row.get("at", now)), 0.0)), str(row.get("by", ""))], HORIZONTAL_ALIGNMENT_LEFT, width - 16.0, 9, Color(TEXT, 0.5))
		if registered and roll != null:
			var change := {"kind": "change", "id": str(row.get("id", "")), "name": str(row.get("id", ""))}
			var proved := float(rollback.get("proved_at", 0.0)) > 0.0
			draw_string(font, Vector2(x + 8.0, y + 37.0), "rollback proved %s ago" % SlurmQueue.age_text(maxf(now - float(rollback.get("proved_at", now)), 0.0)) if proved else "rollback registered, not proved", HORIZONTAL_ALIGNMENT_LEFT, width - 110.0, 9, Color(LIT if proved else WARN, 0.85))
			_button(Rect2(x + width - 96.0, y + 22.0, 90.0, 18.0), "↶ roll back", BAD, levers.blocked(roll, seat).is_empty(), font, func() -> void: pull(roll, change))
		else:
			draw_string(font, Vector2(x + 8.0, y + 37.0), "no rollback registered", HORIZONTAL_ALIGNMENT_LEFT, width - 16.0, 9, Color(STEEL, 0.9))
		y += 46.0


## The mark for who may pull a lever: an eye for one that only looks; a lock for one that is
## off; a figure for the person at the console; a figure with a spark for an assistant too.
static func paint_level(canvas: CanvasItem, lever: ResolveLevers.Lever, at: Vector2, ink: Color) -> void:
	if not lever.changes():
		canvas.draw_arc(at + Vector2(0.0, 3.2), 6.0, PI * 1.22, PI * 1.78, 8, ink, 1.1, true)
		canvas.draw_arc(at - Vector2(0.0, 3.2), 6.0, PI * 0.22, PI * 0.78, 8, ink, 1.1, true)
		canvas.draw_circle(at, 1.5, ink)
		return
	if lever.level == ResolveLevers.OFF:
		canvas.draw_rect(Rect2(at + Vector2(-3.5, -0.5), Vector2(7.0, 5.0)), ink, false, 1.1)
		canvas.draw_arc(at + Vector2(0.0, -0.5), 2.4, PI, TAU, 8, ink, 1.1, true)
		return
	var shift := Vector2(-1.5, 0.0) if lever.level == ResolveLevers.SHARED else Vector2.ZERO
	canvas.draw_circle(at + shift + Vector2(0.0, -2.6), 1.8, ink)
	canvas.draw_arc(at + shift + Vector2(0.0, 4.6), 3.6, PI * 1.08, PI * 1.92, 8, ink, 1.3, true)
	if lever.level == ResolveLevers.SHARED:
		var spark := at + Vector2(4.2, -2.6)
		canvas.draw_colored_polygon(PackedVector2Array([spark + Vector2(0.0, -2.4), spark + Vector2(1.9, 0.0), spark + Vector2(0.0, 2.4), spark + Vector2(-1.9, 0.0)]), ink)


## A finding's kind as a glyph of a few strokes.
static func paint_kind(canvas: CanvasItem, kind: String, at: Vector2, r: float, ink: Color) -> void:
	match kind:
		Findings.FEED:  # a pulse that breaks off
			canvas.draw_polyline(PackedVector2Array([at + Vector2(-r, 0.0), at + Vector2(-r * 0.5, 0.0), at + Vector2(-r * 0.2, -r * 0.8), at + Vector2(r * 0.1, r * 0.6), at + Vector2(r * 0.3, 0.0)]), ink, 1.4, true)
			canvas.draw_line(at + Vector2(r * 0.65, 0.0), at + Vector2(r, 0.0), Color(ink, 0.45), 1.4)
		Findings.ORPHANS:  # an orbit with nothing in its middle
			for dash in 6:
				canvas.draw_arc(at, r * 0.85, dash * TAU / 6.0, dash * TAU / 6.0 + TAU / 10.0, 5, ink, 1.4, true)
			canvas.draw_circle(at + Vector2.from_angle(-0.6) * r * 0.85, 2.0, ink)
		Findings.PODS:  # a box that did not open
			canvas.draw_rect(Rect2(at - Vector2(r, r) * 0.75, Vector2(r, r) * 1.5), ink, false, 1.3)
			canvas.draw_line(at - Vector2(r, r) * 0.35, at + Vector2(r, r) * 0.35, ink, 1.3, true)
			canvas.draw_line(at + Vector2(-r, r) * 0.35, at + Vector2(r, -r) * 0.35, ink, 1.3, true)
		Findings.SHORTAGE:  # nodes, and the ones that are not there
			for column in 3:
				var box := Rect2(at.x - r + column * r * 0.72, at.y - r * 0.7, r * 0.52, r * 1.4)
				if column < 2:
					canvas.draw_rect(box, ink)
				else:
					canvas.draw_rect(box, ink, false, 1.1)
		Findings.STORE:  # a tank near its brim
			canvas.draw_rect(Rect2(at - Vector2(r * 0.7, r * 0.85), Vector2(r * 1.4, r * 1.7)), ink, false, 1.2)
			canvas.draw_rect(Rect2(at - Vector2(r * 0.7, r * 0.45), Vector2(r * 1.4, r * 1.3)), Color(ink, 0.75))
		Findings.HEALER:  # an open switch
			canvas.draw_circle(at + Vector2(-r * 0.8, r * 0.3), 1.7, ink)
			canvas.draw_circle(at + Vector2(r * 0.8, r * 0.3), 1.7, ink)
			canvas.draw_line(at + Vector2(-r * 0.8, r * 0.3), at + Vector2(r * 0.5, -r * 0.7), ink, 1.4, true)
		Findings.HOSTS:  # a host struck out
			canvas.draw_rect(Rect2(at - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), ink, false, 1.2)
			canvas.draw_line(at + Vector2(-r, r) * 0.9, at + Vector2(r, -r) * 0.9, ink, 1.3, true)
		_:  # a warning's triangle
			canvas.draw_polyline(PackedVector2Array([at + Vector2(0.0, -r * 0.85), at + Vector2(r * 0.9, r * 0.75), at + Vector2(-r * 0.9, r * 0.75), at + Vector2(0.0, -r * 0.85)]), ink, 1.3, true)
			canvas.draw_line(at + Vector2(0.0, -r * 0.25), at + Vector2(0.0, r * 0.3), ink, 1.3)

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CelestialList
extends PanelContainer
## The list of every selectable body, at the left edge under the header: a search box, a grid with
## a row per body (its kind's glyph in its colour, kind, name, state, detail) and a cursor, the
## builds behind the filter. Keyboard first:
## typing filters, up/down (j/k outside the box) move, Enter selects (the camera locks on the body),
## Tab leaves the box, Esc closes; a click on a row selects it too. The model decides what is
## listed; this draws it and emits the choice.
## Between the box and the rows stands the section on machines (MachineSection): the machine
## the server runs on, when the feed says, and a legend of the chips the bodies wear. The
## server's line unfolds into the types it could run on when the keys go there (`t`, Up from
## the first row, or a click on the line): the same keys move there, Enter arms a type and
## Enter again asks the owner to send the request, Del asks to cancel a pending one, Down past
## the last type (or typing a filter) goes back to the bodies. The rows share the height the
## window leaves: the bodies keep BODY_ROWS at the least, the types TYPE_ROWS at the most.
## A body that runs on a machine wears its type's chip before its kind in its row, the chip its
## plate wears and the legend explains; typing a type, a family or its word keeps those rows.

signal selected(kind: String, id: String, name: String)
signal closed
## Esc pressed inside the filter box: the owner closes the topmost panel (this one, usually).
signal escaped
## Enter on the armed type (or a press on its button): the owner sends the request for it.
signal dispatch_requested(type: String)
## Del on a pending request (or a press on its button): the owner sends the cancellation.
signal dispatch_cancelled
## Something the dispatch rows have to say (a feed that takes no request).
signal dispatch_noted(text: String)

const WIDTH := 560.0
const MARGIN := 10.0
## Below the header box.
const TOP := 180.0
const ROWS := 26
## The least rows the bodies keep, and the types of the dispatch server (the most, the least).
const BODY_ROWS := 4
const TYPE_ROWS := 8
const TYPE_ROWS_LEAST := 1
const BODIES := "bodies"
const DISPATCH := "dispatch"
## Seconds between two listings while nothing the operator did asks for one sooner.
const REFRESH_EVERY := 0.5
const TITLE := "LIST"
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const FILL := Color(0.02, 0.02, 0.06, 0.94)
const EDGE := Color(0.78, 0.74, 1.0, 0.35)
const PLACEHOLDER := "type to filter (words, kind:moon) · esc closes"
const HINT := "↑↓ j k move · enter selects · / filters · esc closes"
const HINT_TYPES := HINT + " · t server type"
const HINT_DISPATCH := "↑↓ j k move · ⏎ arm, ⏎ request · del cancels · esc back · t closes"

var model := Celestials.new()
var listing := Celestials.Listing.new()
## The fleet feed's merge queues (Fleet.Queue), listed as bodies; the owner sets them on each feed.
var queues: Array = []
var search: LineEdit
var count_label: Label
var note_label: Label
var rows := ListRows.new()
var machines := MachineSection.new()
var hint_label: Label
## The dispatch server's desk (the owner's; null without one) and the bodies' plates
## (MachineTypes.rows) the legend is made from; the owner sets them.
var desk: DispatchDesk = null
var plates: Array = []
## Where the keys go: the bodies' rows or the dispatch server's types.
var zone := BODIES
var _body_rows := ROWS
var _inset := 0.0
var _first := 0
## A listing is due: the operator typed, moved or opened the list (else only every REFRESH_EVERY).
var _dirty := true
var _refreshed_at := -1.0e9


func _init() -> void:
	name = "CelestialList"
	add_theme_stylebox_override("panel", ControlsPanel._box(FILL, EDGE))
	custom_minimum_size = Vector2(WIDTH, 0.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.add_child(ControlsPanel._label(TITLE, 11, DetectionOverlay.ACCENT, true))
	count_label = ControlsPanel._label("", 9, DIM)
	title_row.add_child(count_label)
	column.add_child(title_row)
	hint_label = ControlsPanel._label(HINT, 9, DIM)
	hint_label.clip_text = true
	column.add_child(hint_label)
	search = LineEdit.new()
	search.placeholder_text = PLACEHOLDER
	search.add_theme_font_override("font", Hud.monospace())
	search.add_theme_font_size_override("font_size", 10)
	search.text_changed.connect(set_query)
	search.gui_input.connect(_on_search_input)
	column.add_child(search)
	machines.head_pressed.connect(func() -> void: _set_zone(BODIES if zone == DISPATCH else DISPATCH))
	machines.row_pressed.connect(_on_type_pressed)
	machines.request_pressed.connect(func() -> void: _act(desk.enter() if desk and desk.stage == DispatchDesk.ARMED and desk.point(desk.asked) else ""))
	machines.cancel_pressed.connect(func() -> void: _act(desk.cancel() if desk else ""))
	column.add_child(machines)
	rows.picked.connect(func(index: int) -> void: _pick(_first + index))
	column.add_child(rows)
	note_label = ControlsPanel._label("", 9, DIM)
	note_label.visible = false
	column.add_child(note_label)


func _ready() -> void:
	_layout()


func _layout() -> void:
	set_anchors_preset(Control.PRESET_LEFT_WIDE)
	offset_left = MARGIN
	offset_right = MARGIN + WIDTH
	offset_top = TOP
	offset_bottom = -_inset - MARGIN


## The fleet band's height: the list stops above it.
func set_inset(bottom: float) -> void:
	_inset = bottom
	offset_bottom = -bottom - MARGIN


func open() -> void:
	visible = true
	zone = BODIES
	_dirty = true
	if is_inside_tree():
		search.grab_focus()


func has_dispatch() -> bool:
	return desk != null and desk.dispatch.known


## Opens the list with the keys on the dispatch server's types (`t`), on `type` when one is
## named (armed when it can be asked for): false, and nothing opens, without such a machine.
func open_dispatch(type: String = "") -> bool:
	if not has_dispatch():
		return false
	visible = true
	_set_zone(DISPATCH)
	if is_inside_tree():
		search.release_focus()
	if type and desk.point(type) and desk.open():
		desk.back()
		desk.enter()
	return true


func _set_zone(to: String) -> void:
	zone = to if to == BODIES or has_dispatch() else BODIES
	_dirty = true


func _on_type_pressed(type: String) -> void:
	if desk == null or not desk.point(type):
		return
	_set_zone(DISPATCH)
	if desk.stage != DispatchDesk.ARMED or desk.asked != type:
		_act(desk.enter())


## What the desk asked for goes to the owner.
func _act(ask: String) -> void:
	_dirty = true
	match ask:
		DispatchDesk.ASK_REQUEST:
			dispatch_requested.emit(desk.asked)
		DispatchDesk.ASK_CANCEL:
			dispatch_cancelled.emit()
		DispatchDesk.ASK_LOCKED:
			dispatch_noted.emit("locked: " + desk.dispatch.locked_why if desk.dispatch.locked_why else "this feed takes no request for another type")


func close() -> void:
	if not visible:
		return
	visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func set_query(text: String) -> void:
	model.query = text
	model.cursor = 0
	if text:
		zone = BODIES
	_dirty = true
	if search.text != text:
		search.text = text


## Whether a listing is due at `now`: right after the operator typed, moved or opened the list,
## else once every REFRESH_EVERY seconds (listing every body each frame costs a frame's worth).
func due(now: float) -> bool:
	return _dirty or now - _refreshed_at >= REFRESH_EVERY


## The rows for the query, the cursor's window of ROWS rows; the owner calls it when due.
func refresh(world: World, moons: FleetMoons, now: float = -1.0) -> void:
	_dirty = false
	if now >= 0.0:
		_refreshed_at = now
	listing = Celestials.list(world, moons, model.query, queues, machines_of())
	var count := listing.rows.size()
	model.clamp_cursor(count)
	_refresh_machines()
	count_label.text = "%d listed" % count + (" · %d builds behind the filter" % listing.builds_total if listing.builds_total else "")
	_first = clampi(model.cursor - _body_rows / 2, 0, maxi(count - _body_rows, 0))
	var shown: Array[Dictionary] = []
	for at in range(_first, mini(_first + _body_rows, count)):
		var entry := listing.rows[at]
		shown.append({"kind": entry.kind, "color": entry.color, "chip": entry.chip(), "cells": [entry.label, Celestials.short_name(entry.kind, entry.name), entry.state, entry.detail]})
	rows.set_rows(shown, model.cursor - _first if zone == BODIES else -1)
	var notes := PackedStringArray()
	if listing.hidden_builds > 0:
		notes.append("%d more builds: narrow the filter" % listing.hidden_builds)
	elif model.query.is_empty():
		notes.append("builds appear once you type a filter")
	note_label.text = "\n".join(notes)
	note_label.visible = not notes.is_empty()


## The instance type of every body that runs on a machine the feed names (Celestials.list's
## `machines`): the bodies' plates and the server's own machine.
func machines_of() -> Dictionary:
	var result := {}
	for row in plates:
		var type := str(row["plate"].get("type", ""))
		if type and row["kind"] in ["worker", "moon"]:
			result[Celestials.machine_key(row["kind"], row["id"])] = {"type": type, "vcpu": row["plate"].get("vcpu", 0)}
	if has_dispatch():
		result[Celestials.machine_key("sun", "")] = {"type": desk.dispatch.instance_type, "vcpu": desk.dispatch.vcpu}
	return result


## The section on machines for this refresh, and how the rows share the height: the server's
## machine from the desk, the legend from the bodies' plates and the server's own type (and,
## while its types show, theirs).
func _refresh_machines() -> void:
	var facts := desk.facts(Time.get_unix_time_from_system()) if has_dispatch() else {}
	if facts.is_empty():
		zone = BODIES
	var open_ := zone == DISPATCH
	var types := []
	for row in plates:
		types.append({"type": row["plate"].get("type", ""), "vcpu": row["plate"].get("vcpu", 0)})
	if not facts.is_empty():
		types.append({"type": desk.dispatch.instance_type, "vcpu": desk.dispatch.vcpu})
		for option in desk.dispatch.options if open_ else []:
			if option["type"] != desk.dispatch.instance_type:
				types.append({"type": option["type"], "vcpu": option["vcpu"]})
	var legend := MachineTypes.legend(types)
	var options: int = facts.get("rows", []).size()
	var share := fit(room() - MachineSection.height_of(facts, legend, open_, 0), options, open_)
	_body_rows = share[0]
	machines.set_state(facts, legend, open_, share[1])
	var hint := HINT_DISPATCH if open_ else (HINT_TYPES if not facts.is_empty() else HINT)
	if hint_label.text != hint:
		hint_label.text = hint


## The height the rows of bodies and of types have between them: the window's under the
## header and over the band, less everything else in the panel (boundless outside a window).
func room() -> float:
	if not is_inside_tree():
		return INF
	var fixed := get_combined_minimum_size().y - rows.custom_minimum_size.y - machines.custom_minimum_size.y
	return get_viewport_rect().size.y - TOP - _inset - MARGIN - fixed


## How `height` is shared: [rows of bodies, rows of types]. The bodies have a heading row and
## ROWS at the most; with the types open (`options` of them) those take TYPE_ROWS at the most,
## and give way down to TYPE_ROWS_LEAST before the bodies have fewer than BODY_ROWS.
static func fit(height: float, options: int, open_: bool) -> Array[int]:
	var lines := ROWS + TYPE_ROWS + 1 if is_inf(height) else int(floorf(height / ListRows.ROW_HEIGHT))
	var types := mini(options, TYPE_ROWS) if open_ else 0
	var bodies := lines - 1 - types
	if bodies < BODY_ROWS:
		types = maxi(types - (BODY_ROWS - bodies), mini(types, TYPE_ROWS_LEAST))
		bodies = lines - 1 - types
	return [clampi(bodies, BODY_ROWS, ROWS), types]


func current() -> Celestials.Entry:
	return listing.rows[model.cursor] if model.cursor < listing.rows.size() else null


## Enter, or a click on a row: the camera locks on the body.
func select_current() -> void:
	var entry := current()
	if entry:
		selected.emit(entry.kind, entry.id, entry.name)


## A key outside the search box (and the navigation keys inside it): true when taken.
func key(keycode: int) -> bool:
	var count := listing.rows.size()
	if keycode == KEY_T:
		if not has_dispatch():
			return false
		if zone == DISPATCH:
			close()
		else:
			_set_zone(DISPATCH)
		return true
	if zone == DISPATCH and has_dispatch():
		return _dispatch_key(keycode)
	match keycode:
		KEY_UP, KEY_K:
			if model.cursor == 0 and has_dispatch() and model.query.is_empty():
				_set_zone(DISPATCH)
			model.move(-1, count)
		KEY_DOWN, KEY_J:
			model.move(1, count)
		KEY_PAGEUP:
			model.move(-_body_rows, count)
		KEY_PAGEDOWN:
			model.move(_body_rows, count)
		KEY_HOME:
			model.cursor = 0
		KEY_END:
			model.cursor = maxi(count - 1, 0)
		KEY_ENTER, KEY_KP_ENTER:
			select_current()
		KEY_ESCAPE:
			close()
		KEY_SLASH:
			if is_inside_tree():
				search.grab_focus()
		_:
			return false
	_dirty = true
	return true


## A key while the keys are on the dispatch server's types: true when taken.
func _dispatch_key(keycode: int) -> bool:
	var last := desk.dispatch.options.size() - 1
	match keycode:
		KEY_UP, KEY_K:
			desk.move(-1)
		KEY_DOWN, KEY_J:
			if desk.cursor() >= last:
				zone = BODIES
				model.cursor = 0
			else:
				desk.move(1)
		KEY_PAGEUP:
			desk.move(-TYPE_ROWS)
		KEY_PAGEDOWN:
			desk.move(TYPE_ROWS)
		KEY_HOME:
			desk.move(-last)
		KEY_END:
			desk.move(last)
		KEY_ENTER, KEY_KP_ENTER:
			_act(desk.enter())
		KEY_DELETE:
			_act(desk.cancel())
		KEY_ESCAPE:
			if not escape():
				close()
		KEY_SLASH:
			zone = BODIES
			if is_inside_tree():
				search.grab_focus()
		_:
			return false
	_dirty = true
	return true


## Esc before the list closes: an armed type is let go; false when there was none.
func escape() -> bool:
	if zone == DISPATCH and desk and desk.back():
		_dirty = true
		return true
	return false


## Inside the box, typing filters; the navigation keys go to the list and Tab hands the keys back
## to the view (so j/k move and the panels' keys work) without closing the list.
func _on_search_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE:
			search.accept_event()
			escaped.emit()
		KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN, KEY_ENTER, KEY_KP_ENTER:
			key(event.keycode)
			search.accept_event()
		KEY_DELETE:
			if zone == DISPATCH and search.text.is_empty():
				key(event.keycode)
				search.accept_event()
		KEY_TAB:
			search.release_focus()
			search.accept_event()


func _pick(at: int) -> void:
	if at < listing.rows.size():
		zone = BODIES
		model.cursor = at
		_dirty = true
		select_current()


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

signal selected(kind: String, id: String, name: String)
signal closed
## Esc pressed inside the filter box: the owner closes the topmost panel (this one, usually).
signal escaped

const WIDTH := 560.0
const MARGIN := 10.0
## Below the header box.
const TOP := 180.0
const ROWS := 26
## Seconds between two listings while nothing the operator did asks for one sooner.
const REFRESH_EVERY := 0.5
const TITLE := "LIST"
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const FILL := Color(0.02, 0.02, 0.06, 0.82)
const EDGE := Color(0.78, 0.74, 1.0, 0.35)
const PLACEHOLDER := "type to filter (words, kind:moon) · esc closes"
const HINT := "↑↓ j k move · enter selects · / filters · esc closes"

var model := Celestials.new()
var listing := Celestials.Listing.new()
## The fleet feed's merge queues (Fleet.Queue), listed as bodies; the owner sets them on each feed.
var queues: Array = []
var search: LineEdit
var count_label: Label
var note_label: Label
var rows := ListRows.new()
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
	var hint := ControlsPanel._label(HINT, 9, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	search = LineEdit.new()
	search.placeholder_text = PLACEHOLDER
	search.add_theme_font_override("font", Hud.monospace())
	search.add_theme_font_size_override("font_size", 10)
	search.text_changed.connect(set_query)
	search.gui_input.connect(_on_search_input)
	column.add_child(search)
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
	_dirty = true
	if is_inside_tree():
		search.grab_focus()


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
	listing = Celestials.list(world, moons, model.query, queues)
	var count := listing.rows.size()
	model.clamp_cursor(count)
	count_label.text = "%d listed" % count + (" · %d builds behind the filter" % listing.builds_total if listing.builds_total else "")
	_first = clampi(model.cursor - ROWS / 2, 0, maxi(count - ROWS, 0))
	var shown: Array[Dictionary] = []
	for at in range(_first, mini(_first + ROWS, count)):
		var entry := listing.rows[at]
		shown.append({"kind": entry.kind, "color": entry.color, "cells": [entry.label, Celestials.short_name(entry.kind, entry.name), entry.state, entry.detail]})
	rows.set_rows(shown, model.cursor - _first)
	var notes := PackedStringArray()
	if listing.hidden_builds > 0:
		notes.append("%d more builds: narrow the filter" % listing.hidden_builds)
	elif model.query.is_empty():
		notes.append("builds appear once you type a filter")
	note_label.text = "\n".join(notes)
	note_label.visible = not notes.is_empty()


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
	match keycode:
		KEY_UP, KEY_K:
			model.move(-1, count)
		KEY_DOWN, KEY_J:
			model.move(1, count)
		KEY_PAGEUP:
			model.move(-ROWS, count)
		KEY_PAGEDOWN:
			model.move(ROWS, count)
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
		KEY_TAB:
			search.release_focus()
			search.accept_event()


func _pick(at: int) -> void:
	if at < listing.rows.size():
		model.cursor = at
		_dirty = true
		select_current()


# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name JobTile
extends Control
## A slurm job as a drawn, clickable tile on the controls panel: a framed box (lit under the
## pointer, deeper while the button is down, outlined in the accent while the server holds the
## job, a thin inner frame under the keyboard cursor) with the state's glyph in its colour, the
## job's id, state and elapsed time, an elapsed bar against the panel's horizon, a build pip when
## the view knows the build the job builds (a click follows it), and the whole name wrapped with
## what the job builds or does under it; `tip` holds the lines its hover box shows. `pressed`
## fires on a click (the keyboard's enter calls press()).

signal pressed

const PAD := 6.0
const ROW := 14.0
const BAR_HEIGHT := 5.0
const GLYPH := 10.0
const FONT_SIZE := 9
const VALUE_WIDTH := 60.0
## The width the wrapped text is laid out at: the panel's width less its margins, the scrollbar
## and the tile's padding.
const TEXT_WIDTH := 250.0
const BACK := Color(1, 1, 1, 0.1)
const INK := Color(0.02, 0.02, 0.06, 0.9)

var facts := {}
var selected := false
var cursor := false
var share := 0.0
var build := ""
var tip := PackedStringArray()
var hover := false
var down := false
var _name := TextParagraph.new()
var _doing := TextParagraph.new()
var _laid := PackedStringArray(["", ""])


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	hover = true
	queue_redraw()


func _on_mouse_exited() -> void:
	hover = false
	down = false
	queue_redraw()


## The tile's job: its facts (JobFacts.of), whether the server holds it, whether the keyboard
## cursor is on it, its elapsed share of the horizon, the view's build it builds ("" for none).
func show_job(p_facts: Dictionary, p_selected: bool, p_cursor: bool, p_share: float, p_build: String) -> void:
	facts = p_facts
	selected = p_selected
	cursor = p_cursor
	share = clampf(p_share, 0.0, 1.0)
	build = p_build
	var name := str(facts.get("name", ""))
	var doing := JobFacts.doing_text(facts)
	if name != _laid[0] or doing != _laid[1]:
		_lay(_name, name)
		_lay(_doing, doing)
		_laid = PackedStringArray([name, doing])
	custom_minimum_size = Vector2(0.0, height())
	tip = JobFacts.tip_lines(facts, build)
	queue_redraw()


static func _lay(paragraph: TextParagraph, text: String) -> void:
	paragraph.clear()
	paragraph.width = TEXT_WIDTH
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	if text:
		paragraph.add_string(text, Hud.monospace(), FONT_SIZE)


## The tile's height: the title row, the bar, the wrapped name and the wrapped doing line.
func height() -> float:
	var text := _name.get_size().y if _laid[0] else 0.0
	if _laid[1]:
		text += _doing.get_size().y
	return PAD + ROW + BAR_HEIGHT + 3.0 + text + PAD


## The keyboard's click.
func press() -> void:
	pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			down = true
			queue_redraw()
		elif down:
			down = false
			queue_redraw()
			pressed.emit()


func _draw() -> void:
	var state := str(facts.get("state", ""))
	var color := JobFacts.state_color(state)
	var box := Rect2(Vector2.ZERO, size)
	var fill := Color(1, 1, 1, 0.22 if down else (0.14 if hover else 0.07))
	var edge := Color(1, 1, 1, 0.6 if down else (0.4 if hover else 0.22))
	if selected:
		fill = Color(DetectionOverlay.ACCENT, 0.3 if down else (0.22 if hover else 0.14))
		edge = DetectionOverlay.ACCENT
	draw_rect(box, fill)
	draw_rect(box, edge, false, 1.0)
	if cursor:
		draw_rect(box.grow(-2.0), Color(ControlsPanel.TEXT, 0.75), false, 1.0)
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	var y := PAD
	draw_rect(Rect2(PAD, y + 2.0, GLYPH, GLYPH), color)
	draw_string(bold, Vector2(PAD + 2.0, y + 10.0), JobFacts.glyph(state), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)
	var x := PAD + GLYPH + 5.0
	var title := "job %s" % facts.get("id", "")
	draw_string(bold, Vector2(x, y + 11.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ControlsPanel.TEXT)
	x += bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
	draw_string(font, Vector2(x, y + 11.0), state, HORIZONTAL_ALIGNMENT_LEFT, int(size.x - x - VALUE_WIDTH - PAD), FONT_SIZE, color)
	draw_string(font, Vector2(size.x - PAD - VALUE_WIDTH, y + 11.0), str(facts.get("elapsed", "")), HORIZONTAL_ALIGNMENT_RIGHT, int(VALUE_WIDTH), FONT_SIZE, ControlsPanel.TEXT)
	y += ROW
	var bar_width := size.x - 2.0 * PAD - (12.0 if build else 0.0)
	draw_rect(Rect2(PAD, y, bar_width, BAR_HEIGHT), BACK)
	draw_rect(Rect2(PAD, y, bar_width * share, BAR_HEIGHT), color)
	if build:
		draw_circle(Vector2(size.x - PAD - 4.0, y + BAR_HEIGHT / 2.0), 3.5, Palette.state("building"))
	y += BAR_HEIGHT + 3.0
	if _laid[0]:
		_name.draw(get_canvas_item(), Vector2(PAD, y), ControlsPanel.TEXT)
		y += _name.get_size().y
	if _laid[1]:
		_doing.draw(get_canvas_item(), Vector2(PAD, y), ControlsPanel.DIM)

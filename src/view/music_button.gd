# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MusicButton
extends Control
## The small music button in the console's chrome, at the top right, left of the settings'
## gear and the controls' tab: a note, three level bars
## and, past a thin line, the mark of the next track, all drawn flat in the chrome's ink. A
## click on the note or the bars plays or holds the music (`toggled`), a click on the mark (or
## the right button anywhere on it) goes to the next track (`skipped`), the wheel over it turns
## the volume (`turned`, in notches), shown as the line along its bottom edge. The bars step
## while the music plays (standing, at uneven heights, on a still screen and while the console
## is paused), lie flat while it is held, and the note is struck through while it is muted.
## With a picture beside the music (Playlist.cover) the pointer over the button shows it under
## the button, small, in a flat frame. Only the button's own rectangle takes the pointer:
## everything beside it, the picture too, lets it through to the view.

signal toggled
signal skipped
signal turned(notches: int)

const SIZE := Vector2(46.0, 20.0)
const GAP := 6.0
## The room of the settings' gear, between the button and the tab.
const SLOT := 20.0
## Where the next track's mark begins.
const SPLIT := 31.0
const INK := DetectionOverlay.ACCENT
const FILL := Color(0.02, 0.02, 0.06, 0.82)
const FILL_OVER := Color(0.1, 0.1, 0.2, 0.92)
const BARS := 3
const BAR_FLAT := 2.0
const BAR_TALL := 10.0
## The seconds one step of the bars lasts.
const TICK := 0.18
## The picture's side on screen and the frame's room round it.
const COVER_SIDE := 96.0
const COVER_PAD := 3.0

## The control the button stands beside (the controls' tab): it keeps to its left as it moves.
var beside: Control = null
var playing := false
var muted := false
var level := 0.0
var track := 0
var tracks := 0
## The picture shown under the button while the pointer is on it; null for none.
var cover: Texture2D = null:
	set(value):
		cover = value
		_frame.queue_redraw()
var _over := false
var _step := 0
var _frame := Control.new()


func _init() -> void:
	name = "MusicButton"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = SIZE
	size = SIZE
	_frame.name = "Cover"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.z_index = 1
	_frame.visible = false
	_frame.draw.connect(_draw_cover)
	add_child(_frame)
	mouse_entered.connect(func() -> void: _hover(true))
	mouse_exited.connect(func() -> void: _hover(false))


## What the button shows, from the music's state.
func show_state(p_playing: bool, p_muted: bool, p_level: float, p_track: int, p_tracks: int) -> void:
	playing = p_playing
	muted = p_muted
	level = clampf(p_level, 0.0, 1.0)
	track = p_track
	tracks = p_tracks
	queue_redraw()


func _hover(over: bool) -> void:
	_over = over
	_frame.visible = over and cover != null
	queue_redraw()


## The picture's rectangle under the button, its right edge on the button's: {frame, picture}.
## The picture keeps its shape inside a square of COVER_SIDE.
static func cover_box(picture: Vector2) -> Dictionary:
	var longest := maxf(maxf(picture.x, picture.y), 1.0)
	var shown := picture * COVER_SIDE / longest
	var frame := Rect2(SIZE.x - shown.x - 2.0 * COVER_PAD, SIZE.y + 4.0, shown.x + 2.0 * COVER_PAD, shown.y + 2.0 * COVER_PAD)
	return {"frame": frame, "picture": Rect2(frame.position + Vector2(COVER_PAD, COVER_PAD), shown)}


func _draw_cover() -> void:
	if cover == null:
		return
	var box := cover_box(cover.get_size())
	_frame.draw_rect(box["frame"], Color(0.02, 0.02, 0.06, 0.94))
	_frame.draw_texture_rect(cover, box["picture"], false)
	_frame.draw_rect(box["frame"], Color(INK, 0.7), false, 1.0)


func _get_tooltip(_at: Vector2) -> String:
	if cover != null:
		return ""
	return "music: track %d of %d · click or z plays or holds · right click or n: next · wheel: volume" % [track + 1, tracks]


## Where the button stands for a tab at `tab`: left of it, past the gear's room.
static func place(tab: Rect2) -> Vector2:
	return Vector2(tab.position.x - GAP - SLOT - GAP - SIZE.x, tab.position.y)


## The step the bars are at, at `now` seconds: it stands on a still screen and while the
## console is paused.
static func step_at(now: float, still: bool, held: int) -> int:
	return held if still else int(now / TICK)


## The height of bar `bar` at `step`: flat while the music is held, else one of a few heights,
## never the same run twice in a row.
static func bar_height(bar: int, step: int, p_playing: bool) -> float:
	if not p_playing:
		return BAR_FLAT
	var mixed := hash(Vector2i(bar, step))
	return lerpf(3.0, BAR_TALL, float(posmod(mixed, 8)) / 7.0)


func _process(_delta: float) -> void:
	if beside != null:
		position = place(beside.get_rect())
	if _over and not Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		_hover(false)  # the pointer left under something that opened over the button
	if not visible or not playing:
		return
	var step := step_at(Time.get_ticks_msec() / 1000.0, Calm.on or Engine.time_scale == 0.0, _step)
	if step != _step:
		_step = step
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	if event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.position.x >= SPLIT:
					skipped.emit()
				else:
					toggled.emit()
			MOUSE_BUTTON_RIGHT:
				skipped.emit()
			MOUSE_BUTTON_WHEEL_UP:
				turned.emit(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				turned.emit(-1)
	if is_inside_tree():
		accept_event()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	draw_rect(box, FILL_OVER if _over else FILL)
	draw_rect(box, Color(INK, 0.7), false, 1.0)
	var ink: Color = ControlsPanel.TEXT if _over else INK
	paint(self, Vector2.ZERO, ink, playing, muted, _step)
	draw_line(Vector2(SPLIT - 2.5, 4.0), Vector2(SPLIT - 2.5, 14.0), Color(INK, 0.35), 1.0)
	paint_next(self, Vector2(SPLIT + 1.0, 0.0), ink)
	draw_line(Vector2(3.0, 17.5), Vector2(SIZE.x - 3.0, 17.5), Color(INK, 0.25), 1.0)
	if level > 0.0:
		draw_line(Vector2(3.0, 17.5), Vector2(lerpf(3.0, SIZE.x - 3.0, level), 17.5), ink, 1.0)


## The note and the bars at `at`, flat: a head, a stem and a flag, three bars beside them, and
## a stroke through the note while the music is muted.
static func paint(canvas: CanvasItem, at: Vector2, ink: Color, p_playing: bool, p_muted: bool, step: int) -> void:
	var dim := Color(ink, ink.a * (1.0 if p_playing and not p_muted else 0.6))
	var head := PackedVector2Array()
	for corner in 10:
		var turn := TAU * corner / 10.0
		head.append(at + Vector2(6.6, 12.6) + Vector2(cos(turn) * 2.5, sin(turn) * 1.9).rotated(-0.35))
	canvas.draw_colored_polygon(head, dim)
	canvas.draw_line(at + Vector2(8.6, 12.4), at + Vector2(8.6, 3.6), dim, 1.2, true)
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(8.6, 3.0), at + Vector2(12.2, 5.6), at + Vector2(12.2, 7.4), at + Vector2(8.6, 5.4)]), dim)
	for bar in BARS:
		var tall := bar_height(bar, step, p_playing)
		canvas.draw_rect(Rect2(at + Vector2(15.5 + bar * 4.0, 14.5 - tall), Vector2(3.0, tall)), dim)
	if p_muted:
		canvas.draw_line(at + Vector2(3.0, 15.0), at + Vector2(13.5, 3.0), Color(0.02, 0.02, 0.06), 3.0, true)
		canvas.draw_line(at + Vector2(3.0, 15.0), at + Vector2(13.5, 3.0), ink, 1.2, true)


## The next track's mark at `at`: an arrowhead against a bar.
static func paint_next(canvas: CanvasItem, at: Vector2, ink: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(1.5, 5.5), at + Vector2(7.5, 9.0), at + Vector2(1.5, 12.5)]), ink)
	canvas.draw_line(at + Vector2(9.2, 5.5), at + Vector2(9.2, 12.5), ink, 1.4)

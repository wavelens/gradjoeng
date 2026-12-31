# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name StartupScreen
extends Control
## The startup screen: the logo (three hexagon rings round a sun) with its rings clicking round,
## and under it a flat strip with a row a system: its name and a mark a feed (hollow with a
## travelling bar while it connects, a green tick once its data is in, a red cross and the
## reason when it cannot be reached). It covers the console from the first frame, fades when
## every feed has had data, and goes at a click or Escape. As `--splash` it is all there is: the
## logo and one short line, asking nothing of any server.

const BACK := Color("080810")
const INK := Color("d0f0f9")
const RING_INKS := [Color("7446e0"), Color("1490c4"), Color("cc2f8a")]
const SUN := Color("e63c28")
const CORE := Color("ffbe5a")
const GOOD := Color("7dffb0")
const BAD := Color("ff4d5e")
## The logo's measures, in units of its drawing (the icon's, 1024 across): a ring's radius, its
## stroke, its first corner's angle in degrees, and the corners that carry a selection dot.
const RING_RADII := [372.0, 252.0, 166.0]
const RING_STROKES := [56.0, 52.0, 48.0]
const RING_STARTS := [30.0, 0.0, 30.0]
const RING_DOTS := [[5], [2], []]
const DOT := 34.0
const SUN_RADIUS := 74.0
## The share of the window's shorter side the logo's outer ring spans.
const LOGO_SHARE := 0.36
## The strip is drawn no smaller than this share of its size in a window 1080 high.
const SMALLEST := 0.75
const HOLD := 0.35
const FADE := 0.5
const LANE_NAMES := {"api": "API", "fleet": "FLT"}

var model := Startup.new()
## The one line of `--splash` ("" for none).
var note := ""
## As `--splash`: no feed is waited for and the screen never goes by itself.
var only := false
var _now := 0.0
var _done_at := -1.0
var _probes: Array[Callable] = []


## The screen over everything `host` shows, waiting for the feeds of `systems`.
static func cover(host: Node, systems: Array) -> StartupScreen:
	var layer := CanvasLayer.new()
	layer.layer = 120
	layer.name = "Startup"
	var screen := StartupScreen.new()
	for star: StarSystem in systems:
		screen.watch(star)
	layer.add_child(screen)
	host.add_child(layer)
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Waits for the feeds `star` was opened with: its API (the stream up and a first answer of the
## polls) and its fleet feed (a first document; a probed feed the server does not have is none).
func watch(star: StarSystem) -> void:
	var title := star.world.title
	if star.stream != null and star.metrics != null:
		var lane := model.add(title, "api")
		var seen := {"stream": false, "answer": false}
		star.stream.connection_changed.connect(func(connected: bool) -> void:
			if connected:
				seen["stream"] = true)
		star.metrics.effects_ready.connect(func(_effects: Array) -> void: seen["answer"] = true)
		_probes.append(func() -> void:
			if lane.state == Startup.OK:
				return
			if seen["stream"] and seen["answer"]:
				model.set_state(lane, Startup.OK)
			elif star.refused:
				model.set_state(lane, Startup.FAILED, star.refused)
			elif star.metrics.failure():
				model.set_state(lane, Startup.FAILED, star.metrics.failure())
			else:
				model.set_state(lane, Startup.CONNECTING))
	if star.fleet_poll != null:
		var lane := model.add(title, "fleet")
		star.fleet_poll.fleet_ready.connect(func(_fleet: Fleet) -> void: model.set_state(lane, Startup.OK))
		star.fleet_poll.feed_absent.connect(func(_reason: String) -> void: model.drop(lane))
		_probes.append(func() -> void:
			if lane.state == Startup.OK:
				return
			if star.fleet_poll.failure():
				model.set_state(lane, Startup.FAILED, star.fleet_poll.failure())
			else:
				model.set_state(lane, Startup.CONNECTING))


func _process(delta: float) -> void:
	_now += delta
	for probe in _probes:
		probe.call()
	if not only and _done_at < 0.0 and model.done():
		_done_at = _now
	if _done_at >= 0.0:
		var gone := (_now - _done_at - HOLD) / Calm.jump(FADE) if not Calm.on else 1.0
		modulate.a = 1.0 - clampf(gone, 0.0, 1.0)
		if gone >= 1.0:
			_leave()
			return
	queue_redraw()


func _input(event: InputEvent) -> void:
	if only or _done_at >= 0.0:
		return
	var escape: bool = event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
	var click: bool = event is InputEventMouseButton and event.pressed
	if escape or click:
		_done_at = _now - HOLD
		get_viewport().set_input_as_handled()


func _leave() -> void:
	var layer := get_parent()
	if layer is CanvasLayer:
		layer.queue_free()
	else:
		queue_free()


func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var rows := model.systems()
	var unit := maxf(minf(size.x, size.y) / 1080.0, SMALLEST)
	var row := 34.0 * unit
	var strip := rows.size() * row + (row if note else 0.0)
	var radius := minf(size.x, size.y) * LOGO_SHARE * 0.5
	var middle := Vector2(size.x * 0.5, (size.y - strip - row) * 0.5)
	_logo(middle, radius / RING_RADII[0])
	var top := middle.y + radius * 1.16 + row
	if note:
		_line(note.to_upper(), Vector2(size.x * 0.5, top), 20.0 * unit, INK, true)
		top += row
	for index in rows.size():
		_row(rows[index], Vector2(size.x * 0.5, top + index * row), unit)


## The logo about `middle`, `scale` of the window's pixels to a unit of its drawing.
func _logo(middle: Vector2, scale: float) -> void:
	for ring in Startup.RINGS:
		var turn := deg_to_rad(RING_STARTS[ring]) + Startup.angle_at(ring, _now)
		var corners := PackedVector2Array()
		for corner in 7:
			corners.append(middle + Vector2.from_angle(turn + corner * TAU / 6.0) * RING_RADII[ring] * scale)
		var stroke: float = RING_STROKES[ring] * scale
		draw_polyline(corners, RING_INKS[ring], stroke, true)
		for corner in 6:
			draw_circle(corners[corner], stroke * 0.5, RING_INKS[ring], true, -1.0, true)
		for corner in 6:
			if corner in RING_DOTS[ring]:
				draw_circle(corners[corner], (DOT + 14.0) * scale, BACK, true, -1.0, true)
				draw_circle(corners[corner], DOT * scale, INK, true, -1.0, true)
			else:
				draw_circle(corners[corner], stroke * 0.34, BACK, true, -1.0, true)
	draw_circle(middle, SUN_RADIUS * scale, SUN, true, -1.0, true)
	draw_circle(middle, SUN_RADIUS * 0.56 * scale, CORE, true, -1.0, true)


## A system's row, centred on `at`: its name, then a mark and a short name a lane, then the
## reason of the first lane that failed.
func _row(system: String, at: Vector2, unit: float) -> void:
	var lanes := model.lanes_of(system)
	var text := 17.0 * unit
	var box := 18.0 * unit
	var font := Hud.monospace(true)
	var name_wide := font.get_string_size(system, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text), 1)).x
	var lane_wide := box + 6.0 * unit + font.get_string_size("API", HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text), 1)).x + 18.0 * unit
	var reason := ""
	for lane in lanes:
		if lane.state == Startup.FAILED and reason.is_empty():
			reason = lane.reason
	var x := at.x - (name_wide + 22.0 * unit + lanes.size() * lane_wide) * 0.5
	draw_string(font, Vector2(x, at.y + text * 0.36), system, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text), 1), INK)
	x += name_wide + 22.0 * unit
	for lane in lanes:
		_mark(lane.state, Rect2(x, at.y - box * 0.5, box, box), unit)
		var ink := BAD if lane.state == Startup.FAILED else Color(INK, 1.0 if lane.state == Startup.OK else 0.55)
		draw_string(font, Vector2(x + box + 6.0 * unit, at.y + text * 0.36), LANE_NAMES.get(lane.kind, lane.kind), HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text), 1), ink)
		x += lane_wide
	if reason:
		draw_string(Hud.monospace(), Vector2(x, at.y + text * 0.36), reason, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text * 0.9), 1), BAD)


## A lane's mark in `box`: connecting is a hollow box with a bar stepping across it a beat, in
## is a green box with a tick, failed a red box with a cross.
func _mark(state: int, box: Rect2, unit: float) -> void:
	var line := maxf(2.0 * unit, 1.5)
	if state == Startup.CONNECTING:
		draw_rect(box.grow(-line * 0.5), Color(INK, 0.55), false, line)
		var step := posmod(int(Calm.beat(_now) / Startup.BEAT), 3)
		var bar := box.grow(-line * 2.0)
		draw_rect(Rect2(bar.position.x + step * bar.size.x / 3.0, bar.position.y, bar.size.x / 3.0, bar.size.y), INK)
		return
	draw_rect(box, GOOD if state == Startup.OK else BAD)
	var inner := box.grow(-box.size.x * 0.24)
	if state == Startup.OK:
		draw_polyline(PackedVector2Array([inner.position + Vector2(0.0, inner.size.y * 0.55), inner.position + Vector2(inner.size.x * 0.38, inner.size.y), inner.position + Vector2(inner.size.x, 0.0)]), BACK, line * 1.4, true)
	else:
		draw_line(inner.position, inner.end, BACK, line * 1.4, true)
		draw_line(inner.position + Vector2(inner.size.x, 0.0), inner.position + Vector2(0.0, inner.size.y), BACK, line * 1.4, true)


func _line(text: String, at: Vector2, text_size: float, ink: Color, bold: bool) -> void:
	var font := Hud.monospace(bold)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text_size), 1)).x
	draw_string(font, Vector2(at.x - wide * 0.5, at.y + text_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(text_size), 1), ink)

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RingNumbers
extends Control
## The numbers of the node planner's rings, drawn on the screen and not in the scene, so they
## keep one readable size whatever the zoom and no streak of the scene runs over them: each
## number on a small dark plate edged and written in its ring's tone. A plate is pinned to
## its own place on its ring: it stands a short stub out from that place, on the line from
## the sun's middle through it as the screen shows it, so it is plainly that place's number
## and goes round, tips and spins with the ring; a thin leader in the ring's tone joins the
## two. The three values the plan chose (one a ring) always show; the corners' numbers come
## in from near, where the rings are large enough to carry them, pinned the same way. A plate
## that would stand on another plate, on the sun, on the server's plate or on a panel moves
## further out along its own line, never to another place; a corner's number that still
## meets something is left out. Nothing here moves by itself: a plate is where its ring's
## place and the camera put it, so with the rings at rest the plates are still.

## How far out from its place a chosen value's plate stands (to its nearest edge), the steps
## it moves further out by when its place is taken and how many, how far out a corner's
## number stands, and the rings' reach on the screen from which the corners' numbers show.
const STUB := 16.0
const OUT_STEP := 10.0
const OUT_STEPS := 12
const CORNER_OUT := 12.0
const NEAR := 120.0
const CHOSEN_SIZE := 11
const CORNER_SIZE := 10
const PAD := Vector2(4.0, 2.0)
const PLATE := Color(0.02, 0.02, 0.06, 0.88)

var _plates: Array[Dictionary] = []
var _sun := Vector2.ZERO
var _reach := 0.0
var _shown := ""


func _init() -> void:
	name = "RingNumbers"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The plates for this frame: `callouts` are the rings' numbers with their places on the
## screen ({ring, kind (`chosen`, `corner`), at, text, tone}), `sun` the sun's middle there,
## `reach` how far the outermost ring reaches from it, `avoid` the boxes no plate may stand on.
func track(callouts: Array[Dictionary], sun: Vector2, reach: float, avoid: Array[Rect2], window: Vector2) -> void:
	_plates = layout(callouts, sun, reach, avoid, window, func(text: String, bold: bool, text_size: int) -> Vector2: return Hud.monospace(bold).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size))
	_sun = sun
	_reach = reach
	var shown := str(_plates) + str(sun) + str(reach)
	if shown != _shown:
		_shown = shown
		queue_redraw()


func plates() -> Array[Dictionary]:
	return _plates


## Where each number's plate stands: [{ring, kind, at, text, tone, box, size}]. The chosen
## values first: each on the line from `sun` through its own place `at`, its nearest edge STUB
## beyond that place; one that meets a box of `avoid`, an earlier plate or the window's edge
## moves OUT_STEP further out along the same line until it is free (it is placed at the
## last step in any case). Then, where the rings' `reach` is NEAR or more, the corners'
## numbers, each CORNER_OUT beyond its corner on its own line, and left out where it would
## meet anything. `measure(text, bold, size)` is a text's size.
static func layout(callouts: Array[Dictionary], sun: Vector2, reach: float, avoid: Array[Rect2], window: Vector2, measure: Callable) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	var taken: Array[Rect2] = avoid.duplicate()
	for callout in callouts:
		if callout["kind"] != "chosen":
			continue
		var extent: Vector2 = measure.call(callout["text"], true, CHOSEN_SIZE) + 2.0 * PAD
		var box := Rect2()
		for step in OUT_STEPS:
			box = pinned(sun, callout["at"], STUB + step * OUT_STEP, extent)
			if clear_of(box, taken, window):
				break
		taken.append(box)
		placed.append(_plate(callout, box, CHOSEN_SIZE))
	if reach < NEAR:
		return placed
	for callout in callouts:
		if callout["kind"] != "corner" or str(callout["text"]).is_empty():
			continue
		var extent: Vector2 = measure.call(callout["text"], false, CORNER_SIZE) + 2.0 * PAD
		var box := pinned(sun, callout["at"], CORNER_OUT, extent)
		if clear_of(box, taken, window):
			taken.append(box)
			placed.append(_plate(callout, box, CORNER_SIZE))
	return placed


## A box of `extent` on the line from `sun` through `at`, its nearest point `out` beyond `at`
## (to the right of a place that is the sun's middle itself).
static func pinned(sun: Vector2, at: Vector2, out: float, extent: Vector2) -> Rect2:
	var way := (at - sun).normalized() if not at.is_equal_approx(sun) else Vector2.RIGHT
	var half := extent * 0.5
	var depth := absf(way.x) * half.x + absf(way.y) * half.y
	return Rect2(at + way * (out + depth) - half, extent)


static func _plate(callout: Dictionary, box: Rect2, text_size: int) -> Dictionary:
	return {"ring": callout["ring"], "kind": callout["kind"], "at": callout["at"], "text": callout["text"], "tone": callout["tone"], "box": Rect2(box.position.round(), box.size.round()), "size": text_size}


## Whether `box` is inside the window and meets none of `taken` (a pixel's room between).
static func clear_of(box: Rect2, taken: Array[Rect2], window: Vector2) -> bool:
	if box.position.x < 2.0 or box.position.y < 2.0 or box.end.x > window.x - 2.0 or box.end.y > window.y - 2.0:
		return false
	for other in taken:
		if box.grow(1.0).intersects(other):
			return false
	return true


func _draw() -> void:
	for plate in _plates:
		var box: Rect2 = plate["box"]
		var tone: Color = plate["tone"]
		var from: Vector2 = plate["at"]
		if plate["kind"] == "chosen":  # the value's own place on its ring wears a small square in the tone
			draw_rect(Rect2(from - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(0.0, 0.0, 0.0, 0.7))
			draw_rect(Rect2(from - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), tone)
		var to := Vector2(clampf(from.x, box.position.x, box.end.x), clampf(from.y, box.position.y, box.end.y))
		if from.distance_to(to) > 2.0:
			draw_line(from, to, Color(0.0, 0.0, 0.0, 0.7), 3.0)
			draw_line(from, to, tone, 1.0)
		draw_rect(box, PLATE)
		if plate["kind"] == "chosen":
			draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), tone, false, 1.0)
		var bold: bool = plate["kind"] == "chosen"
		var font := Hud.monospace(bold)
		draw_string(font, box.position + Vector2(PAD.x, PAD.y + font.get_ascent(plate["size"])), plate["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, plate["size"], tone if bold else Color(tone, 0.9))

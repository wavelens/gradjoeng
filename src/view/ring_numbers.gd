# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RingNumbers
extends Control
## The numbers of the node planner's rings, drawn on the screen and not in the scene, so they
## keep one readable size whatever the zoom and no streak of the scene runs over them: each
## number on a small dark plate edged and written in its ring's tone, with a thin leader in that
## tone: a chosen value's straight out from the rings' edge (its own place on its ring wears
## a small square in the tone), a corner's from the corner. The three values the plan chose (one a ring) always
## show, each in a sector of its own on a clear radius outside the rings and the sun's glow:
## the money's to the left, the time's to the upper right, the nodes' to the lower right, so
## they never stand on each other, on the sun, on the plate under it or on the pill over it;
## a plate that would still meet something moves round within its sector, then further out.
## The corners' numbers come in from near, where the rings are large enough to carry them,
## each just outside its corner, and a corner's number that would meet another plate is left
## out. Nothing here moves by itself: a plate is where its ring's point and the camera put it.

## The least radius of the chosen values' plates from the sun's middle, how far past the
## rings' reach they stand, and the reach from which the corners' numbers show.
const CLEAR := 84.0
const PAST := 34.0
const NEAR := 120.0
## The sectors of the chosen values, a ring each (SolverShow.MONEY, TIME, NODES): the angle on
## the screen (0 to the right, a quarter turn down), and how far a plate may move round from
## it, in steps, before it moves out instead.
const SECTORS := [PI, -0.36, 0.36]
const SWING := 0.2
const SWINGS := 2
const OUT_STEP := 18.0
## How far outside its corner a corner's number stands, the text sizes and the plate's padding.
const CORNER_OUT := 15.0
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
## values first, each on its sector's ray from the sun at the clear radius (CLEAR at least,
## PAST beyond the rings' `reach`), its near edge there; one that meets a box of `avoid`, an
## earlier plate or the window's edge moves round its sector in steps of SWING either way,
## then OUT_STEP further out and round again; it is always placed. Then, from NEAR on, the
## corners' numbers, each CORNER_OUT outside its corner on the line from the sun, and left
## out where it would meet anything. `measure(text, bold, size)` is a text's size.
static func layout(callouts: Array[Dictionary], sun: Vector2, reach: float, avoid: Array[Rect2], window: Vector2, measure: Callable) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	var taken: Array[Rect2] = avoid.duplicate()
	for callout in callouts:
		if callout["kind"] != "chosen":
			continue
		var extent: Vector2 = measure.call(callout["text"], true, CHOSEN_SIZE) + 2.0 * PAD
		var box := Rect2()
		var found := false
		for ring_out in 4:
			var radius := maxf(CLEAR, reach + PAST) + ring_out * OUT_STEP
			for swing in 2 * SWINGS + 1:
				var turn := (swing + 1) / 2 * SWING * (1.0 if swing % 2 == 1 else -1.0)
				box = box_at(sun, float(SECTORS[int(callout["ring"]) % SECTORS.size()]) + turn, radius, extent)
				if clear_of(box, taken, window):
					found = true
					break
			if found:
				break
		taken.append(box)
		placed.append(_plate(callout, box, CHOSEN_SIZE))
	if reach < NEAR:
		return placed
	for callout in callouts:
		if callout["kind"] != "corner" or str(callout["text"]).is_empty():
			continue
		var extent: Vector2 = measure.call(callout["text"], false, CORNER_SIZE) + 2.0 * PAD
		var away: Vector2 = (callout["at"] - sun).normalized() if callout["at"] != sun else Vector2.RIGHT
		var box := Rect2(callout["at"] + away * (CORNER_OUT + extent.length() * 0.5) - extent * 0.5, extent)
		if clear_of(box, taken, window):
			taken.append(box)
			placed.append(_plate(callout, box, CORNER_SIZE))
	return placed


static func _plate(callout: Dictionary, box: Rect2, text_size: int) -> Dictionary:
	return {"ring": callout["ring"], "kind": callout["kind"], "at": callout["at"], "text": callout["text"], "tone": callout["tone"], "box": Rect2(box.position.round(), box.size.round()), "size": text_size}


## A box of `extent` on the ray at `angle` from `sun`, its nearest point `radius` from it.
static func box_at(sun: Vector2, angle: float, radius: float, extent: Vector2) -> Rect2:
	var way := Vector2(cos(angle), sin(angle))
	var half := extent * 0.5
	var depth := absf(way.x) * half.x + absf(way.y) * half.y
	return Rect2(sun + way * (radius + depth) - half, extent)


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
		if plate["kind"] == "chosen":  # a short leader straight out from the rings' edge, never across the sun; the value's own place on its ring wears the square
			draw_rect(Rect2(from - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(0.0, 0.0, 0.0, 0.7))
			draw_rect(Rect2(from - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), tone)
			from = _sun + (box.get_center() - _sun).normalized() * (_reach + 4.0)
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

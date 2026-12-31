# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TypePlates
extends Control
## The plates of the bodies that run on a machine (the workers, the fleet's hosts, a
## federation's nodes): the instance type each runs on, drawn as the server's plate is
## (TypePlate), as large as the body's size on screen allows:
## - from afar nothing, then the chip alone (its tone the type family's, its shape the size
##   class's, so a ring of hosts of one type reads as one);
## - nearer the chip and the type in a pill, then the pips and the memory bar under them;
## - near the body, on the body under the pointer and on the picked one the whole plate: the
##   price and the numbers, and its hover lines once the pointer rests on the plate itself.
## A plate stands under its body (under the body's name when that stands there) and gives way
## in a crowd: one that would stand on a name, a panel, another body or another plate takes the
## next smaller size until it fits or goes; the picked body's and the pointed one's are placed
## first and keep their size. What the node planner decides for a body is amber on its plate at
## every size (TypePlate). With the cost view (`money`) the plates stand right of their bodies,
## clear of the cost tags under them, wear the tone of their price and say the price per hour.
## The owner hands the bodies' places every frame (`track`). Pure layout: arrange().

const NONE := -1
## The body's radius on screen (pixels) from which a plate shows as GLYPH, BADGE, REST and
## OPEN, by the body's kind.
const REACH := {"worker": [2.5, 5.0, 13.0, 40.0], "moon": [2.6, 5.5, 11.0, 30.0], "federation": [2.5, 5.0, 13.0, 40.0]}
## Who is placed first in a crowd, by kind.
const KIND_RANK := {"worker": 0, "federation": 1, "moon": 2}
const GAP := 4.0
## A plated body's disc as the box other plates keep clear of: this share of its radius, from
## this many pixels.
const DISC := 0.8
const DISC_FROM := 4.0
## The side of a cell of the grids the boxes on screen are kept in (pixels).
const CELL := 64.0
## Where a plate keeps the sizes it was measured at.
const SIZES := "sizes_"
## The crowd is arranged once in this many frames (a new body or one gone arranges at once).
const EVERY := 3
## Where a body's hover box opens from the pointer, and the room it is given.
const HOVER_AT := Vector2(10.0, 10.0)
const HOVER_ROOM := Vector2(300.0, 70.0)
## How far off its body (in radii) the picked body's plate may stand when there is no room at it.
const FURTHER := 2.4
const GLYPH_GAP := 1.0
## How far the pointer may be off a body's disc and still point at it.
const POINT := 3.0
## Seconds the pointer rests on a plate before its lines show, and a plate's fade per second.
const DWELL := 0.3
const FADE := 6.0

## How much of the plates' own motion shows (0..1, the console's --screen-fx; 0 with --calm).
var fx := 1.0
## Whether the cost view shows: the plates are price tags too and stand beside their bodies.
var money := false
var _plates: Array[Dictionary] = []
## key -> {rect, level, plate, alpha, seen}.
var _shown := {}
var _hover := ""
## The last arrangement, the frames so far and how many bodies it was made for.
var _last: Array[Dictionary] = []
var _frame := 0
var _count := -1
var _hover_since := -1.0
var _clock := 0.0
var _pill := StyleBoxFlat.new()
var _tip := StyleBoxFlat.new()
## Seconds between two drawings of plates that stand as they were drawn (Refresh).
const REDRAW := 0.25
var _refresh := Refresh.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boxes := TypePlate.boxes()
	_pill = boxes[0]
	_tip = boxes[1]


static func key_of(kind: String, id: String) -> String:
	return "%s:%s" % [kind, id]


## The size a body's plate would like: NONE below the kind's first reach, OPEN for the picked
## body and the pointed one.
static func level_of(kind: String, reach: float, forced: bool = false) -> int:
	if forced:
		return TypePlate.OPEN
	var steps: Array = REACH.get(kind, REACH["worker"])
	var level := NONE
	for index in steps.size():
		if reach >= float(steps[index]):
			level = index
	return level


## The sides of its body a plate may stand on: under it, right of it, left of it, over it.
const UNDER := 0
const RIGHT := 1
const LEFT := 2
const OVER := 3


## Where a plate of `box` stands for a body at `centre` of `reach` pixels: on `side` of it
## (under it and over it centred, beside it level with it), inside `bounds`.
static func place(box: Vector2, centre: Vector2, reach: float, level: int, bounds: Vector2, side: int = UNDER) -> Rect2:
	var gap := GLYPH_GAP if level <= TypePlate.GLYPH else GAP
	var at := Vector2(centre.x - box.x / 2.0, centre.y + reach + gap)
	match side:
		RIGHT:
			at = Vector2(centre.x + reach + gap, centre.y - box.y / 2.0)
		LEFT:
			at = Vector2(centre.x - reach - gap - box.x, centre.y - box.y / 2.0)
		OVER:
			at = Vector2(centre.x - box.x / 2.0, centre.y - reach - gap - box.y)
	at.x = clampf(at.x, 2.0, maxf(bounds.x - box.x - 2.0, 2.0))
	at.y = clampf(at.y, 2.0, maxf(bounds.y - box.y - 2.0, 2.0))
	return Rect2(at.round(), box)


## The plates of a frame: [{key, rect, level, hovered, on_plate (the pointer is on the plate itself), centre}] for `spots` ([{key, kind, plate, centre,
## reach, picked, name: the box of the body's own name or none, last: where its plate stood}]),
## clear of `hard` (panels, the server's plate: never stood on), of `soft` (names and other
## bodies) and of each other. A plate stands under its body (right of it with the cost view,
## `p_money`), under the body's own name when that is in the way. One that finds no room there
## takes the next smaller size until it fits, or goes. The picked body's and the pointed one's
## are placed first and keep their size: they look for room on the other sides of the body,
## and stand on a name or another body before they shrink.
static func arrange(spots: Array[Dictionary], hard: Array[Rect2], soft: Array[Rect2], pointer: Vector2, bounds: Vector2, p_money: bool = false) -> Array[Dictionary]:
	# who is placed first: the picked and the pointed, then the larger plates, then by kind; the
	# feed's own order within each (no sort: the order holds from frame to frame)
	var turns := {}
	for spot in spots:
		var centre: Vector2 = spot["centre"]
		var reach := float(spot["reach"])
		var last: Rect2 = spot.get("last", Rect2())
		var on_plate := last.has_area() and last.has_point(pointer)
		var hovered := on_plate or centre.distance_to(pointer) <= reach + POINT
		var forced := hovered or bool(spot.get("picked", false))
		var level := level_of(str(spot["kind"]), reach, forced)
		if level == NONE:
			continue
		var turn: int = (0 if forced else 100) + (TypePlate.OPEN - level) * 10 + int(KIND_RANK.get(spot["kind"], 9))
		if not turns.has(turn):
			turns[turn] = []
		turns[turn].append({"spot": spot, "level": level, "hovered": hovered, "forced": forced, "on_plate": on_plate})
	var order := turns.keys()
	order.sort()
	var asks: Array[Dictionary] = []
	for turn in order:
		asks.append_array(turns[turn])
	var placed: Array[Dictionary] = []
	# what a plate keeps clear of, in grids: the panels and the plates placed so far; the names
	# and the bodies, the plated bodies' own discs among them (a disc too small to tell is none)
	var firm := {}
	for rect in hard:
		_note(firm, rect)
	var crowd := {}
	for rect in soft:
		_note(crowd, rect)
	for spot in spots:
		var reach := float(spot["reach"]) * DISC
		if reach >= DISC_FROM:
			_note(crowd, Rect2(spot["centre"] - Vector2(reach, reach), Vector2(reach, reach) * 2.0))
	var nothing := {}
	# under and right of the pointer a pointed body's own hover box opens: its plate looks elsewhere first
	var hover_box := Rect2(pointer + HOVER_AT, HOVER_ROOM)
	var first := RIGHT if p_money else UNDER
	for ask in asks:
		var spot: Dictionary = ask["spot"]
		var own: Rect2 = spot.get("name", Rect2())
		var found := Rect2()
		var level: int = ask["level"]
		if ask["forced"]:
			# its size kept: any side clear of everything, then any side clear of the panels and the plates
			# (and, when its body is hemmed in, a little way off it)
			for strict in [true, false]:
				for stretch in [1.0, FURTHER]:
					for side in [first, UNDER, RIGHT, LEFT, OVER]:
						if not found.has_area():
							var rect := _stand(spot, level, bounds, side, own, p_money, stretch)
							var in_hover: bool = strict and ask["hovered"] and not ask["on_plate"] and rect.intersects(hover_box)
							if not in_hover and not _blocked(rect, firm, crowd if strict else nothing, own, spot["centre"]):
								found = rect
		if found.has_area():
			placed.append({"key": spot["key"], "rect": found, "level": level, "hovered": ask["hovered"], "on_plate": ask["on_plate"], "centre": spot["centre"]})
			_note(firm, found.grow(1.0))
			ask["done"] = true
	# the others: every body first keeps the room of its chip, so that in a crowd each wears a
	# mark before any wears a larger one; then each takes the largest size that still fits
	for ask in asks:
		if ask.get("done", false):
			continue
		var spot: Dictionary = ask["spot"]
		var own: Rect2 = spot.get("name", Rect2())
		var chip := _stand(spot, TypePlate.GLYPH, bounds, first, own, p_money)
		if _blocked(chip, firm, nothing if ask["forced"] else crowd, own, spot["centre"]):
			ask["done"] = true
			continue
		ask["chip"] = chip
		_note(firm, chip)
	for ask in asks:
		if ask.get("done", false):
			continue
		var spot: Dictionary = ask["spot"]
		var own: Rect2 = spot.get("name", Rect2())
		var found: Rect2 = ask["chip"]
		var level: int = ask["level"]
		while level > TypePlate.GLYPH:
			var rect := _stand(spot, level, bounds, first, own, p_money)
			if not _blocked(rect, firm, nothing if ask["forced"] else crowd, own, spot["centre"], found):
				found = rect
				break
			level -= 1
		placed.append({"key": spot["key"], "rect": found, "level": level, "hovered": ask["hovered"], "on_plate": ask["on_plate"], "centre": spot["centre"]})
		if level > TypePlate.GLYPH:
			_note(firm, found.grow(1.0))
	return placed


## A spot's plate at `level` on `side` of its body, under the body's own name when it would
## stand on it.
static func _stand(spot: Dictionary, level: int, bounds: Vector2, side: int, own: Rect2, p_money: bool, stretch: float = 1.0) -> Rect2:
	var plate: Dictionary = spot["plate"]
	var kept := level * 2 + int(p_money)
	if not plate.has(SIZES):
		plate[SIZES] = {}  # kept on the plate itself: it is measured once for as long as it is shown
	var measured: Dictionary = plate[SIZES]
	if not measured.has(kept):
		measured[kept] = TypePlate.size_of(plate, level, p_money)
	var rect := place(measured[kept], spot["centre"], float(spot["reach"]) * stretch, level, bounds, side)
	if own.has_area() and rect.grow(1.0).intersects(own):
		rect.position.y = minf(own.end.y + 1.0, maxf(bounds.y - rect.size.y - 2.0, 2.0))
	return rect


## Notes a box in a grid (cell -> the boxes that touch it), so a plate is tried against the
## boxes near it and not against every box on screen.
static func _note(grid: Dictionary, rect: Rect2) -> void:
	for x in range(floori(rect.position.x / CELL), floori(rect.end.x / CELL) + 1):
		for y in range(floori(rect.position.y / CELL), floori(rect.end.y / CELL) + 1):
			var cell := Vector2i(x, y)
			if not grid.has(cell):
				grid[cell] = []
			grid[cell].append(rect)


## Whether a plate in `rect` would stand on a box of `firm` (but for `chip`, the room its own
## body's chip keeps), or on one of `crowd` that is neither its body's own name nor its body's
## own disc (a box its body's centre is in).
static func _blocked(rect: Rect2, firm: Dictionary, crowd: Dictionary, own: Rect2, centre: Vector2, chip: Rect2 = Rect2()) -> bool:
	for x in range(floori(rect.position.x / CELL), floori(rect.end.x / CELL) + 1):
		for y in range(floori(rect.position.y / CELL), floori(rect.end.y / CELL) + 1):
			var cell := Vector2i(x, y)
			for other in firm.get(cell, []):
				if other.intersects(rect) and other != chip:
					return true
			for other in crowd.get(cell, []):
				if other.intersects(rect) and other != own and not other.has_point(centre):
					return true
	return false


## The frame: the bodies' plates and places (`spots`, as arrange takes them but for `last`),
## what they keep clear of, the pointer, the bodies' visibility (0 hides them all) and the
## frame's seconds.
func track(spots: Array[Dictionary], hard: Array[Rect2], soft: Array[Rect2], pointer: Vector2, alpha: float, delta: float) -> void:
	_clock += delta
	var bounds := get_viewport_rect().size if is_inside_tree() else Vector2(1152, 720)
	for spot in spots:
		var was: Dictionary = _shown.get(spot["key"], {})
		spot["last"] = was.get("rect", Rect2()) if float(was.get("alpha", 0.0)) > 0.5 else Rect2()
	var seen := {}
	var hover := ""
	var plates := {}
	for spot in spots:
		plates[spot["key"]] = spot
	# the crowd is sorted out every few frames; between, a plate goes with its body
	var fresh := _frame % EVERY == 0 or spots.size() != _count or alpha <= 0.0
	_frame += 1
	_count = spots.size()
	if fresh:
		_last = arrange(spots, hard, soft, pointer, bounds, money) if alpha > 0.0 else ([] as Array[Dictionary])
	for entry in _last:
		var key: String = entry["key"]
		if not plates.has(key):
			continue
		var spot: Dictionary = plates[key]
		var shown: Dictionary = _shown.get(key, {"alpha": 0.0})
		var rect: Rect2 = entry["rect"]
		if not fresh:
			rect.position += (spot["centre"] - entry["centre"]).round()
		shown["rect"] = rect
		shown["level"] = entry["level"]
		shown["plate"] = spot["plate"]
		shown["centre"] = spot["centre"]
		shown["reach"] = spot["reach"]
		shown["alpha"] = minf(float(shown["alpha"]) + delta * FADE, 1.0)
		shown["sight"] = alpha * float(spot.get("alpha", 1.0))
		_shown[key] = shown
		seen[key] = true
		if entry["on_plate"] and hover.is_empty():
			hover = key
	for key in _shown.keys():
		if not seen.has(key):
			_shown[key]["alpha"] = float(_shown[key]["alpha"]) - delta * FADE
			if float(_shown[key]["alpha"]) <= 0.0 or alpha <= 0.0:
				_shown.erase(key)
	if hover != _hover:
		_hover = hover
		_hover_since = _clock if hover else -1.0
	if _refresh.due(_drawn_key(), Time.get_ticks_msec() / 1000.0, REDRAW, _moving()):
		queue_redraw()


## What the plates are drawn from, to half a pixel: a plate goes with its body, and a body
## drifts by a fraction of a pixel in most frames, which draws the same picture.
func _drawn_key() -> Array:
	var key: Array = [money, _hover, _hover_since >= 0.0 and _clock - _hover_since >= DWELL]
	for name in _shown:
		var shown: Dictionary = _shown[name]
		var rect: Rect2 = shown["rect"]
		var centre: Vector2 = shown["centre"]
		key.append_array([name, (rect.position * 2.0).round(), (rect.size * 2.0).round(), shown["level"], roundf(float(shown["alpha"]) * float(shown.get("sight", 1.0)) * 255.0),
			(centre * 2.0).round(), roundf(float(shown["reach"]) * 2.0), shown["plate"].hash()])
	return key


## Whether a plate moves by itself: one whose body waits for another machine pulses and turns
## (not on a still screen).
func _moving() -> bool:
	if fx <= 0.0:
		return false
	for name in _shown:
		if TypePlate.pending(_shown[name]["plate"]):
			return true
	return false


## The plates in sight now: key -> {rect, level, plate, alpha}.
func shown() -> Dictionary:
	return _shown


## The body whose plate is under `point`: {kind, id}, {} for none.
func body_at(point: Vector2) -> Dictionary:
	for key in _shown:
		if float(_shown[key]["alpha"]) > 0.5 and int(_shown[key]["level"]) > TypePlate.GLYPH and _shown[key]["rect"].has_point(point):
			return {"kind": str(key).get_slice(":", 0), "id": str(key).substr(str(key).find(":") + 1)}
	return {}


func _draw() -> void:
	for key in _shown:
		if key != _hover:
			_plate(_shown[key])
	if _shown.has(_hover):
		var shown: Dictionary = _shown[_hover]
		_plate(shown)
		if _hover_since >= 0.0 and _clock - _hover_since >= DWELL and int(shown["level"]) == TypePlate.OPEN:
			TypePlate.draw_tip(self, _tip, shown["rect"], shown["plate"].get("tip", PackedStringArray()), get_viewport_rect().size)


func _plate(shown: Dictionary) -> void:
	var plate: Dictionary = shown["plate"]
	var alpha := float(shown["alpha"]) * float(shown.get("sight", 1.0))
	var rect: Rect2 = shown["rect"]
	var tone: Color = plate.get("tone", TypePlate.INK)
	if int(shown["level"]) >= TypePlate.REST and not money:
		# a short leader from the body to its plate, as the server's has
		var centre: Vector2 = shown["centre"]
		var from := centre.y + float(shown["reach"]) + 1.0
		if rect.position.y > from + 1.0 and absf(rect.get_center().x - centre.x) < rect.size.x / 2.0:
			draw_line(Vector2(centre.x, from), Vector2(centre.x, rect.position.y), Color(tone, 0.3 * alpha), 1.0)
	TypePlate.draw(self, _pill, rect, plate, int(shown["level"]), alpha, _clock, tone, fx, money)

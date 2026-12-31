# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TypePlate
extends RefCounted
## How a machine's plate is drawn, for the server (DispatchOverlay) and for every other body
## that runs on a machine (TypePlates): one drawing at four sizes.
## - GLYPH: the chip alone, in its type family's tone and its size class's shape (a larger chip
##   with more pins for a larger type, a solid one for bare metal), so bodies of one type read
##   alike from afar; a ring in amber round it when the plan decides something for the body.
## - BADGE: the chip and the type in a pill.
## - REST: under them a pip per vcpu and the memory as a bar.
## - OPEN: the price per hour and the numbers beside the pips and the bar, and a line for the
##   type the body is on its way to.
## A plate carries only what its numbers say: no pips without a vcpu count, no bar without a
## memory size, no price without one. What is pending is amber: an arrow to the type asked for
## (the server's request, the plan's replacement) or to RELEASED for a node that only leaves,
## the pips and the memory it gives up or gains as outlines. The plate's numbers are
## Dispatch.plate's or MachineTypes.plate's. With the cost view (`money`) a plate is a price tag
## too: the chip and the edge take the tone of the price (`price_tone`, the cost view's scale),
## the price per hour stands beside the type at every size but the glyph, and what is pending
## says what it changes per hour beside its arrow. Pure but for the drawing.

const GLYPH := 0
const BADGE := 1
const REST := 2
const OPEN := 3

const PANEL := Color(0.03, 0.05, 0.08, 0.8)
const INK := Color("e6e6f5")
const VCPU := Color("7fe7ff")
const MEMORY := Color("c8a2ff")
const PRICE := Color("ffd27f")
const PENDING := Color("ffb347")
const PAD := Vector2(6.0, 4.0)
const BADGE_PAD := Vector2(4.0, 1.0)
const ROW := 12.0
const NAME_SIZE := 9
const SMALL := 8
## The room the chip glyph has, and its side per size class.
const CHIP := 10.0
const CHIP_SIDES := [6.0, 7.0, 8.0, 9.0, 10.0]
const CHIP_PINS := [1, 2, 2, 3, 3]
const GLYPH_BOX := 14.0
const PIP := Vector2(3.0, 6.0)
const PIP_GAP := 1.5
const BAR := Vector2(34.0, 5.0)
## At rest: the second line's height and the memory bar's width.
const REST_ROW := 8.0
const REST_BAR := 22.0


static func pending(plate: Dictionary) -> bool:
	return str(plate.get("requested", "")) != ""


static func has_pips(plate: Dictionary) -> bool:
	return int(plate.get("pips", 0)) > 0


static func has_memory(plate: Dictionary) -> bool:
	return float(plate.get("mem_gb", 0.0)) > 0.0


## The plate's size at a level.
static func size_of(plate: Dictionary, level: int, money: bool = false) -> Vector2:
	if plate.is_empty():
		return Vector2.ZERO
	if level <= GLYPH:
		return Vector2(GLYPH_BOX, GLYPH_BOX)
	var bold := Hud.monospace(true)
	var font := Hud.monospace()
	var asked := pending(plate)
	var name_width := bold.get_string_size(str(plate["short"]), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var asked_width := bold.get_string_size("→ " + str(plate.get("requested", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x if asked else 0.0
	var price := str(plate.get("price", ""))
	var price_width := 10.0 + font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x if price else 0.0
	var delta := str(plate.get("delta", ""))
	var delta_width := 5.0 + font.get_string_size(delta, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x if delta else 0.0
	var first := CHIP + 3.0 + name_width + (6.0 + asked_width + (delta_width if money else 0.0) if asked else 0.0) + (price_width if money else 0.0)
	if level == BADGE:
		return Vector2(BADGE_PAD.x * 2.0 + first, BADGE_PAD.y * 2.0 + ROW)
	var pips := pips_shown(plate)
	var pips_width := pips * (PIP.x + PIP_GAP)
	if level == REST:
		var second := pips_width + (4.0 if pips > 0 and has_memory(plate) else 0.0) + (REST_BAR if has_memory(plate) else 0.0)
		return Vector2(PAD.x * 2.0 + maxf(first, second), PAD.y * 2.0 + ROW + (REST_ROW if second > 0.0 else 0.0))
	var top := CHIP + 3.0 + name_width + price_width
	var second := pips_width + 4.0 + font.get_string_size(pips_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x if pips > 0 else 0.0
	var third := BAR.x + 4.0 + font.get_string_size(memory_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x if has_memory(plate) else 0.0
	var fourth := asked_width + 8.0 + font.get_string_size(delta, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x + 14.0 if asked else 0.0
	var rows := 1 + (1 if pips > 0 else 0) + (1 if has_memory(plate) else 0) + (1 if asked else 0)
	return Vector2(PAD.x * 2.0 + maxf(maxf(top, second), maxf(third, fourth)), PAD.y * 2.0 + ROW * rows)


## How many pips the vcpu row draws: the current type's and, on the way to a larger type, that
## type's (the extra ones are outlines).
static func pips_shown(plate: Dictionary) -> int:
	var share := maxi(int(plate.get("pip_share", 1)), 1)
	return maxi(int(plate.get("pips", 0)), ceili(float(plate.get("requested_vcpu", 0)) / share))


static func pips_text(plate: Dictionary) -> String:
	var asked := int(plate.get("requested_vcpu", 0))
	var text := str(int(plate.get("vcpu", 0))) if asked <= 0 else "%d→%d" % [int(plate.get("vcpu", 0)), asked]
	return text + (" ×%d" % int(plate["pip_share"]) if int(plate.get("pip_share", 1)) > 1 else "")


static func memory_text(plate: Dictionary) -> String:
	var asked := float(plate.get("requested_mem_gb", 0.0))
	return Dispatch.memory_text(float(plate.get("mem_gb", 0.0))) + ("→" + Dispatch.memory_text(asked) if asked > 0.0 else "")


## Draws the plate in `rect` (size_of's, at `level`) on `canvas`: `edge` is the pill's border
## at rest, `clock` moves what is pending, and `fx` (0..1, the console's --screen-fx) says how
## much of that motion there is: with 0 nothing on the plate moves.
static func draw(canvas: CanvasItem, pill: StyleBoxFlat, rect: Rect2, plate: Dictionary, level: int, alpha: float, clock: float, edge: Color, fx: float = 1.0, money: bool = false) -> void:
	if plate.is_empty() or alpha <= 0.0:
		return
	var asked := pending(plate)
	var pulse := lerpf(1.0, 0.5 + 0.5 * sin(clock * 3.2), clampf(fx, 0.0, 1.0))
	var tone: Color = plate.get("price_tone", plate.get("tone", edge)) if money else plate.get("tone", edge)
	if money and plate.has("price_tone"):
		edge = tone
	var size_class := int(plate.get("size_class", 2))
	if level <= GLYPH:
		var corner := rect.position + (rect.size - Vector2(CHIP, CHIP)) / 2.0
		chip(canvas, corner, Color(tone, alpha), size_class)
		if asked:
			canvas.draw_arc(rect.get_center(), GLYPH_BOX / 2.0, 0.0, TAU, 20, Color(PENDING, (0.45 + 0.5 * pulse) * alpha), 1.0, true)
		return
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	pill.border_color = Color(PENDING, (0.45 + 0.5 * pulse) * alpha) if asked else Color(edge, 0.4 * alpha)
	pill.bg_color = Color(PANEL, PANEL.a * alpha)
	canvas.draw_style_box(pill, rect)
	var at := rect.position + (BADGE_PAD if level == BADGE else PAD)
	chip(canvas, at + Vector2(0.0, (ROW - CHIP) / 2.0), Color(tone, alpha), size_class)
	var x := at.x + CHIP + 3.0
	var short := str(plate["short"])
	canvas.draw_string(bold, Vector2(x, at.y + 9.5), short, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(INK, alpha))
	x += bold.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var price := str(plate.get("price", ""))
	if level != OPEN:
		if asked:
			var words := "→ " + str(plate["requested"])
			canvas.draw_string(bold, Vector2(x + 6.0, at.y + 9.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(PENDING, (0.6 + 0.4 * pulse) * alpha))
			x += 6.0 + bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
			var change := str(plate.get("delta", ""))
			if money and change:
				canvas.draw_string(font, Vector2(x + 5.0, at.y + 9.5), change, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(Header.TONES["good"] if plate.get("cheaper", false) else PRICE, 0.9 * alpha))
		if money and price:
			canvas.draw_string(font, Vector2(rect.end.x - (BADGE_PAD.x if level == BADGE else PAD.x) - font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x, at.y + 9.5), price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(PRICE, 0.95 * alpha))
		if level == BADGE:
			return
		var rest_end := _pips(canvas, plate, Vector2(at.x, at.y + ROW + (REST_ROW - PIP.y) / 2.0 + 1.0), pulse, alpha)
		if has_memory(plate):
			_memory(canvas, plate, Rect2(rest_end + (4.0 if has_pips(plate) else 0.0), at.y + ROW + (REST_ROW - 4.0) / 2.0 + 1.0, REST_BAR, 4.0), pulse, alpha)
		return
	if price:
		canvas.draw_string(font, Vector2(rect.end.x - PAD.x - font.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x, at.y + 9.5), price, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(PRICE, 0.95 * alpha))
	var row := at.y
	if pips_shown(plate) > 0:
		row += ROW
		var pips_end := _pips(canvas, plate, Vector2(at.x, row + (ROW - PIP.y) / 2.0), pulse, alpha)
		canvas.draw_string(font, Vector2(pips_end + 4.0, row + 9.0), pips_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(VCPU, 0.9 * alpha))
	if has_memory(plate):
		row += ROW
		var bar := Rect2(at.x, row + (ROW - BAR.y) / 2.0, BAR.x, BAR.y)
		_memory(canvas, plate, bar, pulse, alpha)
		canvas.draw_string(font, Vector2(bar.end.x + 4.0, row + 9.0), memory_text(plate), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(MEMORY, 0.9 * alpha))
	if asked:
		row += ROW
		var words := "→ " + str(plate["requested"])
		canvas.draw_string(bold, Vector2(at.x, row + 9.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, Color(PENDING, alpha))
		var after := at.x + bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x + 8.0
		var delta := str(plate.get("delta", ""))
		if delta:
			canvas.draw_string(font, Vector2(after, row + 9.5), delta, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(Header.TONES["good"] if plate.get("cheaper", false) else PRICE, 0.9 * alpha))
		# it waits: an arc that turns
		var hub := Vector2(rect.end.x - PAD.x - 4.5, row + ROW / 2.0)
		var turn := clock * 2.4 if fx > 0.0 else -PI * 0.5
		canvas.draw_arc(hub, 3.5, 0.0, TAU, 16, Color(PENDING, 0.25 * alpha), 1.0, true)
		canvas.draw_arc(hub, 3.5, turn, turn + PI * 0.7, 8, Color(PENDING, alpha), 1.5, true)


## The vcpu pips from `at` (their top left): one filled per pip the body has and keeps, one in
## amber per pip it gives up, an outline per pip it gains. Returns where the row ends.
static func _pips(canvas: CanvasItem, plate: Dictionary, at: Vector2, pulse: float, alpha: float) -> float:
	var have := int(plate.get("pips", 0))
	var share := maxi(int(plate.get("pip_share", 1)), 1)
	var known := int(plate.get("requested_vcpu", 0)) > 0 or bool(plate.get("release", false))
	var want := ceili(float(plate.get("requested_vcpu", 0)) / share) if pending(plate) and known else have
	var shown := pips_shown(plate)
	for index in shown:
		var box := Rect2(at.x + index * (PIP.x + PIP_GAP), at.y, PIP.x, PIP.y)
		if index < have and index < want:
			canvas.draw_rect(box, Color(VCPU, 0.9 * alpha))
		elif index < have:
			canvas.draw_rect(box, Color(PENDING, 0.35 * alpha))
			canvas.draw_rect(box.grow(-0.5), Color(PENDING, 0.9 * alpha), false, 1.0)
		else:
			canvas.draw_rect(box.grow(-0.5), Color(PENDING, (0.5 + 0.5 * pulse) * alpha), false, 1.0)
	return at.x + maxf(shown * (PIP.x + PIP_GAP) - PIP_GAP, 0.0)


## The memory bar in `bar`: the body's share filled (in amber when it gives it all up), and the
## share of the type it is on its way to as an outline.
static func _memory(canvas: CanvasItem, plate: Dictionary, bar: Rect2, pulse: float, alpha: float) -> void:
	var leaves := pending(plate) and bool(plate.get("release", false)) and float(plate.get("requested_mem_gb", 0.0)) <= 0.0
	canvas.draw_rect(bar, Color(1, 1, 1, 0.12 * alpha))
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(plate.get("mem_share", 0.0)), bar.size.y)), Color(PENDING, 0.45 * alpha) if leaves else Color(MEMORY, 0.9 * alpha))
	if pending(plate) and float(plate.get("requested_mem_share", 0.0)) > 0.0:
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(plate.get("requested_mem_share", 0.0)), bar.size.y)).grow(0.5), Color(PENDING, (0.5 + 0.5 * pulse) * alpha), false, 1.0)


## The chip glyph in the CHIP room at `at`: a square with a core and pins on every side; its
## side and its pins grow with the size class, and bare metal (the last class) is solid.
static func chip(canvas: CanvasItem, at: Vector2, color: Color, size_class: int = 2) -> void:
	var index := clampi(size_class, 0, CHIP_SIDES.size() - 1)
	var side: float = CHIP_SIDES[index]
	var from := at + Vector2(CHIP - side, CHIP - side) / 2.0
	var body := Rect2(from + Vector2(1.5, 1.5), Vector2(side - 3.0, side - 3.0))
	var solid := index == CHIP_SIDES.size() - 1
	canvas.draw_rect(body, Color(color, color.a * (0.7 if solid else 0.25)))
	canvas.draw_rect(body, color, false, 1.0)
	var core := maxf(side - 6.0, 1.0)
	if not solid:
		canvas.draw_rect(Rect2(from + Vector2(side - core, side - core) / 2.0, Vector2(core, core)), color)
	var pins: int = CHIP_PINS[index]
	for pin_index in pins:
		var pin := snappedf((pin_index + 1) * side / (pins + 1), 0.5)
		canvas.draw_line(from + Vector2(pin, 0.0), from + Vector2(pin, 1.5), color, 1.0)
		canvas.draw_line(from + Vector2(pin, side - 1.5), from + Vector2(pin, side), color, 1.0)
		canvas.draw_line(from + Vector2(0.0, pin), from + Vector2(1.5, pin), color, 1.0)
		canvas.draw_line(from + Vector2(side - 1.5, pin), from + Vector2(side, pin), color, 1.0)


## The plate's hover lines under `rect` (over it when there is no room), inside `bounds`.
static func draw_tip(canvas: CanvasItem, tip: StyleBoxFlat, rect: Rect2, lines: PackedStringArray, bounds: Vector2) -> void:
	if lines.is_empty():
		return
	var font := Hud.monospace()
	var width := 0.0
	for line in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HoverBox.FONT_SIZE).x)
	var box := Vector2(width + HoverBox.PAD * 2.0, lines.size() * HoverBox.LINE + HoverBox.PAD * 2.0 - 2.0)
	var at := Vector2(clampf(rect.position.x, 2.0, maxf(bounds.x - box.x - 2.0, 2.0)), rect.end.y + 4.0)
	if at.y + box.y > bounds.y - 2.0:
		at.y = rect.position.y - 4.0 - box.y
	canvas.draw_style_box(tip, Rect2(at, box))
	for index in lines.size():
		canvas.draw_string(font, at + Vector2(HoverBox.PAD, HoverBox.PAD + 8.0 + index * HoverBox.LINE), lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, HoverBox.FONT_SIZE, INK if index == 0 else Color(INK, 0.8))


## The pill and the hover box every plate is drawn with.
static func boxes() -> Array[StyleBoxFlat]:
	var pill := StyleBoxFlat.new()
	pill.bg_color = PANEL
	pill.set_border_width_all(1)
	pill.set_corner_radius_all(4)
	var tip := StyleBoxFlat.new()
	tip.bg_color = HoverBox.FILL
	tip.border_color = HoverBox.EDGE
	tip.set_border_width_all(1)
	tip.set_corner_radius_all(3)
	return [pill, tip]

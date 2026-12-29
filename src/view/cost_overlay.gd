# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CostOverlay
extends Control
## The cost view (`$`): every body wears what it costs as a small tag (the number, and under it a
## bar as long as its price per hour against the dearest body's), the picked body's tag is larger
## and adds its second line, and the server wears the whole burn: a ring around it split by
## kind, the burn per hour, the day so far and a chip per kind. A body with nothing known wears
## nothing. The numbers are estimates on the feed's prices (the basis is named under the server's).
## The owner hands the tags once in a while (`show_tags`) and the bodies' places every frame
## (`track`).

const PANEL := Color(0.03, 0.05, 0.08, 0.78)
const INK := Color(1, 1, 1)
const MONEY := Color("ffe08a")
const PAD := Vector2(5.0, 3.0)
const SIZE := 8
const PICKED_SIZE := 12
const DETAIL_SIZE := 7
const BAR := 2.0
const RING_WIDTH := 5.0
const RING_GAP := 0.04
const RING_REACH := 1.32
const RING_MIN := 18.0
const RING_MAX := 260.0
const CHIP := 6.0
## In the tree view the tags stand in a column, each on its body's row: where the column starts
## and how wide the bar under a number is.
const TREE_COLUMN := 540.0
const TREE_BAR := 44.0

## The tags: {kind, id, amount, detail, rate, picked, kinds, basis, drop} each.
var tags: Array[Dictionary] = []
## Controls whose rectangle shields the view (the controls panel, the list) and the fleet band
## (anything with `covers(point)`): no tag under or over them.
var shields: Array[Control] = []
var band: Control = null
## Whether the bodies stand in the tree's rows (the tags then stand in a column beside them).
var tree := false
var _placed: Array[Dictionary] = []
var _pill := StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.bg_color = PANEL
	_pill.border_color = Color(MONEY, 0.35)
	_pill.set_border_width_all(1)
	_pill.set_corner_radius_all(4)
	visible = false


func show_tags(rows: Array[Dictionary]) -> void:
	tags = rows


## A frame: where each tag's body is on screen (`place_of`: kind, id -> {at: Vector3, radius} or
## {}), seen through `camera`.
func track(camera: Camera3D, shift: Vector3, place_of: Callable) -> void:
	var had := not _placed.is_empty()
	_placed.clear()
	if visible and camera != null:
		for tag in tags:
			var place: Dictionary = place_of.call(tag["kind"], tag["id"])
			if place.is_empty():
				continue
			var at: Vector3 = place["at"] + shift
			if camera.is_position_behind(at):
				continue
			var centre := camera.unproject_position(at)
			if _covered(centre):
				continue
			var reach := centre.distance_to(camera.unproject_position(at + camera.global_basis.x * float(place["radius"])))
			_placed.append({"tag": tag, "centre": centre, "reach": reach, "alpha": float(place.get("alpha", 1.0))})
	if had or not _placed.is_empty():
		queue_redraw()


func _covered(point: Vector2) -> bool:
	for shield in shields:
		if shield.visible and shield.get_global_rect().has_point(point):
			return true
	return band != null and band.covers(point)


## The tags placed this frame: {tag, centre, reach, alpha} each.
func placed() -> Array[Dictionary]:
	return _placed


## The bar's share for a rate against the dearest of the tags that are not the server's.
static func share_of(rate: float, rows: Array[Dictionary]) -> float:
	var most := 0.0
	for row in rows:
		if row["kind"] != "sun":
			most = maxf(most, float(row.get("rate", 0.0)))
	return clampf(rate / most, 0.0, 1.0) if most > 0.0 and rate > 0.0 else 0.0


func _draw() -> void:
	var font := Hud.monospace()
	if tree:
		for entry in _placed:
			_row(entry, font)
		return
	for entry in _placed:
		if entry["tag"]["kind"] == "sun":
			_server(entry, font)
	for entry in _placed:
		if entry["tag"]["kind"] != "sun" and not entry["tag"].get("picked", false):
			_tag(entry, font)
	for entry in _placed:
		if entry["tag"]["kind"] != "sun" and entry["tag"].get("picked", false):
			_tag(entry, font)


func _tag(entry: Dictionary, font: Font) -> void:
	var tag: Dictionary = entry["tag"]
	var alpha: float = entry["alpha"]
	if alpha <= 0.0:
		return
	var picked: bool = tag.get("picked", false)
	var size := PICKED_SIZE if picked else SIZE
	var amount := str(tag["amount"])
	var detail := str(tag.get("detail", "")) if picked else ""
	var width := font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if detail:
		width = maxf(width, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x)
	var height := font.get_height(size) + BAR + 2.0 + (font.get_height(DETAIL_SIZE) if detail else 0.0)
	var box := Vector2(width + PAD.x * 2.0, height + PAD.y * 2.0)
	var top: Vector2 = entry["centre"] + Vector2(-box.x / 2.0, float(entry["reach"]) + float(tag.get("drop", 12.0)))
	var screen := get_viewport_rect().size
	top = Vector2(clampf(top.x, 4.0, maxf(4.0, screen.x - box.x - 4.0)), clampf(top.y, 4.0, maxf(4.0, screen.y - box.y - 4.0)))
	_pill.bg_color = Color(PANEL, PANEL.a * alpha)
	_pill.border_color = Color(MONEY, (0.8 if picked else 0.3) * alpha)
	draw_style_box(_pill, Rect2(top, box))
	var text_at := top + PAD + Vector2(0.0, font.get_ascent(size))
	draw_string(font, text_at, amount, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(MONEY, alpha))
	var bar_y := top.y + PAD.y + font.get_height(size) + 1.0
	var share := share_of(float(tag.get("rate", 0.0)), tags)
	draw_rect(Rect2(top.x + PAD.x, bar_y, width, BAR), Color(INK, 0.12 * alpha))
	if share > 0.0:
		draw_rect(Rect2(top.x + PAD.x, bar_y, maxf(width * share, 1.0), BAR), Color(MONEY, 0.9 * alpha))
	if detail:
		draw_string(font, Vector2(top.x + PAD.x, bar_y + BAR + 2.0 + font.get_ascent(DETAIL_SIZE)), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.75 * alpha))


## A tag in the tree view: on its body's row, in the column: the number, its bar, and for the
## server and the picked body the second line beside it.
func _row(entry: Dictionary, font: Font) -> void:
	var tag: Dictionary = entry["tag"]
	var alpha: float = entry["alpha"]
	if alpha <= 0.0:
		return
	var server: bool = tag["kind"] == "sun"
	var picked: bool = tag.get("picked", false)
	var amount := str(tag["amount"])
	var detail := str(tag.get("detail", "")) if server or picked else ""
	if server:
		detail += " · estimate · %s" % str(tag.get("basis", "list price"))
	var amount_width := maxf(font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x, TREE_BAR)
	var detail_width := font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x + 8.0 if detail else 0.0
	var box := Vector2(amount_width + detail_width + PAD.x * 2.0, font.get_height(SIZE) + BAR + 1.0 + PAD.y)
	var top := Vector2(TREE_COLUMN, float(entry["centre"].y) - box.y / 2.0)
	_pill.bg_color = Color(PANEL, PANEL.a * alpha)
	_pill.border_color = Color(MONEY, (0.8 if picked else 0.0) * alpha)
	draw_style_box(_pill, Rect2(top, box))
	var base := top.y + PAD.y / 2.0 + font.get_ascent(SIZE)
	draw_string(font, Vector2(top.x + PAD.x, base), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(MONEY, alpha))
	var bar_y := top.y + PAD.y / 2.0 + font.get_height(SIZE)
	var share := 1.0 if server else share_of(float(tag.get("rate", 0.0)), tags)
	draw_rect(Rect2(top.x + PAD.x, bar_y, TREE_BAR, BAR), Color(INK, 0.12 * alpha))
	if server:
		var x := top.x + PAD.x
		for part in tag.get("kinds", []):
			var width := TREE_BAR * float(part["share"])
			draw_rect(Rect2(x, bar_y, width, BAR), Color(part["color"], alpha))
			x += width
	elif share > 0.0:
		draw_rect(Rect2(top.x + PAD.x, bar_y, maxf(TREE_BAR * share, 1.0), BAR), Color(MONEY, 0.9 * alpha))
	if detail:
		draw_string(font, Vector2(top.x + PAD.x + amount_width + 8.0, base), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.75 * alpha))


func _server(entry: Dictionary, font: Font) -> void:
	var tag: Dictionary = entry["tag"]
	var centre: Vector2 = entry["centre"]
	var radius := clampf(float(entry["reach"]) * RING_REACH, RING_MIN, RING_MAX)
	var kinds: Array = tag.get("kinds", [])
	var from := -PI / 2.0
	for part in kinds:
		var sweep := TAU * float(part["share"])
		var gap := minf(RING_GAP, sweep * 0.25) if kinds.size() > 1 else 0.0
		draw_arc(centre, radius, from + gap / 2.0, from + sweep - gap / 2.0, maxi(8, int(48.0 * float(part["share"])) + 2), Color(part["color"], 0.95), RING_WIDTH, true)
		from += sweep
	var title := str(tag["amount"])
	var detail := str(tag.get("detail", ""))
	var basis := "estimate · %s" % str(tag.get("basis", "list price"))
	var chips_width := 0.0
	var chips: Array = []
	for part in kinds:
		var text := "%s %s" % [part["kind"], Cost.per_hour(float(part["rate"]))]
		var width := CHIP + 3.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x
		chips.append({"text": text, "width": width, "color": part["color"]})
		chips_width += width + 8.0
	chips_width = maxf(chips_width - 8.0, 0.0)
	var width := maxf(maxf(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, PICKED_SIZE + 2).x, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x),
		maxf(chips_width, font.get_string_size(basis, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x))
	var line := font.get_height(SIZE) + 2.0
	var box := Vector2(width + PAD.x * 2.0, font.get_height(PICKED_SIZE + 2) + line * 3.0 + PAD.y * 2.0)
	var screen := get_viewport_rect().size
	var top := centre + Vector2(-box.x / 2.0, radius + 10.0)
	top = Vector2(clampf(top.x, 4.0, maxf(4.0, screen.x - box.x - 4.0)), clampf(top.y, 4.0, maxf(4.0, screen.y - box.y - 4.0)))
	_pill.bg_color = PANEL
	_pill.border_color = Color(MONEY, 0.6)
	draw_style_box(_pill, Rect2(top, box))
	var y := top.y + PAD.y + font.get_ascent(PICKED_SIZE + 2)
	draw_string(font, Vector2(top.x + PAD.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, PICKED_SIZE + 2, MONEY)
	y += font.get_descent(PICKED_SIZE + 2) + 2.0 + font.get_ascent(SIZE)
	draw_string(font, Vector2(top.x + PAD.x, y), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(INK, 0.9))
	y += line
	var x := top.x + PAD.x
	for chip in chips:
		draw_rect(Rect2(x, y - CHIP, CHIP, CHIP), chip["color"])
		draw_string(font, Vector2(x + CHIP + 3.0, y), chip["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.8))
		x += float(chip["width"]) + 8.0
	y += line
	draw_string(font, Vector2(top.x + PAD.x, y), basis, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.5))

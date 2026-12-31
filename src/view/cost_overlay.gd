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
## The owner hands the tags whenever the fleet changed and once in a while between (`show_tags`)
## and the bodies' places every frame (`track`). A number never jumps to a new one: it counts
## there (CostEase), its bar and the server's arcs sliding with it, tinted while under way
## (RISING, FALLING), and the server shows a pip per running machine of each kind, so a host
## that starts or stops is seen coming or going. A tag never stands on the server's box. The
## server's box also tells the burn by instance type (how many machines of each and what they
## cost, each line with the chip the type's bodies wear on their plates), and a body whose
## plate already says its price wears no tag for it (`plated`).

const PANEL := Color(0.03, 0.05, 0.08, 0.78)
const INK := Color(1, 1, 1)
const MONEY := Color("ffe08a")
## The tint of a number while it counts up or down.
const RISING := Color("ff9a6a")
const FALLING := Color("8af0a8")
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
## The server's machine pips: the size of one, the room between two, the most one kind shows (a
## larger crowd shows this many and its count beside them).
const PIP := Vector2(3.0, 6.0)
const PIP_GAP := 1.5
const PIP_MOST := 12
## In the tree view the tags stand in a column, each on its body's row: where the column starts
## and how wide the bar under a number is.
## The most instance types the server's box tells its burn by (the rest in one line).
const TYPE_ROWS := 5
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
## The bodies whose plate says their price this frame (TypePlates, `kind:id` -> price per hour):
## such a body's tag gives way when it would only say that price again, so a body wears one
## mark; a tag that says something else (a dispatcher's partition, the picked body's detail)
## stays.
var plated := {}
## The numbers as they show now, on their way to the tags' own.
var ease := CostEase.new()
var _most := 0.0
## Where the server's box was drawn this frame (no size without one): a tag that would stand on
## it gives way, unless it is the picked body's.
var _server_box := Rect2()
var _placed: Array[Dictionary] = []
## Where the tags were drawn (the server's box aside) when the view was last drawn.
var _boxes: Array[Rect2] = []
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
	ease.observe(rows)


## The shown numbers start over on the tags' own (the view opened, or shows another system).
func settle() -> void:
	ease = CostEase.new()


func _process(delta: float) -> void:
	if visible:
		ease.step(delta)


## The number a tag shows now: its value on the way to the tag's own, in the tag's unit (a tag
## without a value shows its text as it is).
func amount_of(tag: Dictionary) -> String:
	if not tag.has("value"):
		return str(tag.get("amount", ""))
	var text := CostFacts.amount_text(ease.value_of(tag["kind"], tag["id"], float(tag["value"])), str(tag.get("unit", "")))
	return text if text else str(tag.get("amount", ""))


## The colour of a tag's number: the money's, tinted while it counts up or down.
func ink_of(tag: Dictionary) -> Color:
	match ease.trend_of(tag["kind"], tag["id"]):
		1:
			return RISING
		-1:
			return FALLING
	return MONEY


## The room a tag's number takes: the wider of the number shown and the one it is going to, so
## the pill does not breathe while the number counts.
func _amount_width(tag: Dictionary, font: Font, size_: int) -> float:
	return maxf(font.get_string_size(amount_of(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x, font.get_string_size(str(tag.get("amount", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x)


## The bar's share of a tag as it shows now, against the dearest shown (`_most`, once a frame).
func _share(tag: Dictionary) -> float:
	var rate := ease.rate_of(tag["kind"], tag["id"], float(tag.get("rate", 0.0)))
	return share(rate, _most)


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


## Where the server's box stood when the view was last drawn (no size while it shows none).
func server_box() -> Rect2:
	return _server_box if visible else Rect2()


## Where the bodies' tags stood when the view was last drawn (none while it does not show):
## the plates keep clear of them.
func tag_boxes() -> Array[Rect2]:
	return _boxes if visible else ([] as Array[Rect2])


## The tags placed this frame: {tag, centre, reach, alpha} each.
func placed() -> Array[Dictionary]:
	return _placed


## The bar's share for a rate against the dearest of the tags that are not the server's.
static func share_of(rate: float, rows: Array[Dictionary]) -> float:
	var most := 0.0
	for row in rows:
		if row["kind"] != "sun":
			most = maxf(most, float(row.get("rate", 0.0)))
	return share(rate, most)


## Whether a tag would only say again what its body's plate says: not picked, a price per
## hour, and the price the plate carries.
static func repeats(tag: Dictionary, p_plated: Dictionary) -> bool:
	var key := "%s:%s" % [tag["kind"], tag["id"]]
	return not tag.get("picked", false) and str(tag.get("unit", "")) == "/h" and p_plated.has(key) and absf(float(tag.get("rate", 0.0)) - float(p_plated[key])) < 0.005


static func share(rate: float, most: float) -> float:
	return clampf(rate / most, 0.0, 1.0) if most > 0.0 and rate > 0.0 else 0.0


func _draw() -> void:
	var font := Hud.monospace()
	_most = 0.0
	_server_box = Rect2()
	_boxes.clear()
	for tag in tags:
		if tag["kind"] != "sun":
			_most = maxf(_most, ease.rate_of(tag["kind"], tag["id"], float(tag.get("rate", 0.0))))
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
	if repeats(tag, plated):
		return
	var size := PICKED_SIZE if picked else SIZE
	var amount := amount_of(tag)
	var detail := str(tag.get("detail", "")) if picked else ""
	var width := _amount_width(tag, font, size)
	if detail:
		width = maxf(width, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x)
	var height := font.get_height(size) + BAR + 2.0 + (font.get_height(DETAIL_SIZE) if detail else 0.0)
	var box := Vector2(width + PAD.x * 2.0, height + PAD.y * 2.0)
	var top: Vector2 = entry["centre"] + Vector2(-box.x / 2.0, float(entry["reach"]) + float(tag.get("drop", 12.0)))
	var screen := get_viewport_rect().size
	top = Vector2(clampf(top.x, 4.0, maxf(4.0, screen.x - box.x - 4.0)), clampf(top.y, 4.0, maxf(4.0, screen.y - box.y - 4.0)))
	if not picked and _server_box.has_area() and _server_box.intersects(Rect2(top, box)):
		return
	_pill.bg_color = Color(PANEL, PANEL.a * alpha)
	_pill.border_color = Color(MONEY, (0.8 if picked else 0.3) * alpha)
	_boxes.append(Rect2(top, box))
	draw_style_box(_pill, Rect2(top, box))
	var text_at := top + PAD + Vector2(0.0, font.get_ascent(size))
	draw_string(font, text_at, amount, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(ink_of(tag), alpha))
	var bar_y := top.y + PAD.y + font.get_height(size) + 1.0
	var share := _share(tag)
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
	var amount := amount_of(tag)
	var detail := str(tag.get("detail", "")) if server or picked else ""
	if server:
		detail += " · estimate · %s" % str(tag.get("basis", "list price"))
	var amount_width := maxf(_amount_width(tag, font, SIZE), TREE_BAR)
	var detail_width := font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x + 8.0 if detail else 0.0
	var box := Vector2(amount_width + detail_width + PAD.x * 2.0, font.get_height(SIZE) + BAR + 1.0 + PAD.y)
	var top := Vector2(TREE_COLUMN, float(entry["centre"].y) - box.y / 2.0)
	_pill.bg_color = Color(PANEL, PANEL.a * alpha)
	_pill.border_color = Color(MONEY, (0.8 if picked else 0.0) * alpha)
	draw_style_box(_pill, Rect2(top, box))
	var base := top.y + PAD.y / 2.0 + font.get_ascent(SIZE)
	draw_string(font, Vector2(top.x + PAD.x, base), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(ink_of(tag), alpha))
	var bar_y := top.y + PAD.y / 2.0 + font.get_height(SIZE)
	var share := 1.0 if server else _share(tag)
	draw_rect(Rect2(top.x + PAD.x, bar_y, TREE_BAR, BAR), Color(INK, 0.12 * alpha))
	if server:
		var x := top.x + PAD.x
		for part in ease.parts_of("sun", tag["id"], Cost.KINDS + ["storage"]):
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
	var kinds: Array = ease.parts_of("sun", tag["id"], Cost.KINDS + ["storage"])
	var from := -PI / 2.0
	for part in kinds:
		var sweep := TAU * float(part["share"])
		var gap := minf(RING_GAP, sweep * 0.25) if kinds.size() > 1 else 0.0
		draw_arc(centre, radius, from + gap / 2.0, from + sweep - gap / 2.0, maxi(8, int(48.0 * float(part["share"])) + 2), Color(part["color"], 0.95), RING_WIDTH, true)
		from += sweep
	var title := amount_of(tag)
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
	var title_width := _amount_width(tag, font, PICKED_SIZE + 2)
	var width := maxf(maxf(title_width + 12.0, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x),
		maxf(maxf(chips_width, pips_width(kinds, font)), font.get_string_size(basis, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x))
	var line := font.get_height(SIZE) + 2.0
	var types := type_rows(tag.get("types", []), float(tag.get("dearest", 0.0)))
	for row in types:
		width = maxf(width, TypePlate.CHIP + 4.0 + font.get_string_size(str(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x + 10.0 + font.get_string_size(str(row["amount"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x)
	var box := Vector2(width + PAD.x * 2.0, font.get_height(PICKED_SIZE + 2) + line * (4.0 + types.size()) + PAD.y * 2.0)
	var screen := get_viewport_rect().size
	var top := centre + Vector2(-box.x / 2.0, radius + 10.0)
	top = Vector2(clampf(top.x, 4.0, maxf(4.0, screen.x - box.x - 4.0)), clampf(top.y, 4.0, maxf(4.0, screen.y - box.y - 4.0)))
	_pill.bg_color = PANEL
	_pill.border_color = Color(MONEY, 0.6)
	draw_style_box(_pill, Rect2(top, box))
	_server_box = Rect2(top, box)
	var y := top.y + PAD.y + font.get_ascent(PICKED_SIZE + 2)
	draw_string(font, Vector2(top.x + PAD.x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, PICKED_SIZE + 2, ink_of(tag))
	var trend := ease.trend_of("sun", tag["id"])
	if trend != 0:
		# an arrowhead beside the burn while it moves: up while it rises, down while it falls
		var tip := Vector2(top.x + PAD.x + title_width + 7.0, y - 5.0)
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0.0, -4.0 * trend), tip + Vector2(-4.0, 3.0 * trend), tip + Vector2(4.0, 3.0 * trend)]), ink_of(tag))
	y += font.get_descent(PICKED_SIZE + 2) + 2.0 + font.get_ascent(SIZE)
	draw_string(font, Vector2(top.x + PAD.x, y), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(INK, 0.9))
	y += line
	var x := top.x + PAD.x
	for chip in chips:
		draw_rect(Rect2(x, y - CHIP, CHIP, CHIP), chip["color"])
		draw_string(font, Vector2(x + CHIP + 3.0, y), chip["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.8))
		x += float(chip["width"]) + 8.0
	y += line
	x = top.x + PAD.x
	for part in kinds:
		for run in pips_of(float(part["count"])):
			if run.has("more"):
				draw_string(font, Vector2(x, y), str(run["more"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(part["color"], 0.9))
				x += font.get_string_size(str(run["more"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x
			else:
				draw_rect(Rect2(x, y - PIP.y, PIP.x, PIP.y), Color(part["color"], float(run["alpha"])))
				x += PIP.x + PIP_GAP
		if float(part["count"]) > 0.0:
			x += 5.0
	# the burn by instance type: the chip the bodies' plates wear, how many machines, what they cost
	for row in types:
		y += line
		if row["type"]:
			TypePlate.chip(self, Vector2(top.x + PAD.x, y - TypePlate.CHIP + 1.0), row["tone"], int(row["size_class"]))
		draw_string(font, Vector2(top.x + PAD.x + TypePlate.CHIP + 4.0, y), str(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.85))
		var amount := str(row["amount"])
		draw_string(font, Vector2(top.x + box.x - PAD.x - font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x, y), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(MONEY, 0.9))
	y += line
	draw_string(font, Vector2(top.x + PAD.x, y), basis, HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE, Color(INK, 0.5))


## The server's burn by instance type as the lines of its box (the tag's `types`, Cost.by_type):
## [{type, text (`12 × c8i.2xl`), amount, tone, size_class}], TYPE_ROWS at most, the rest of the
## types in one last line without a chip. The tone is the price's, as on the plates.
static func type_rows(types: Array, dearest: float = 0.0) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var most := dearest
	for row in types:
		most = maxf(most, float(row["each"]))
	var rest := 0.0
	var rest_count := 0
	for index in types.size():
		var row: Dictionary = types[index]
		if index >= TYPE_ROWS - 1 and types.size() > TYPE_ROWS:
			rest += float(row["rate"])
			rest_count += int(row["count"])
			continue
		rows.append({"type": row["type"], "text": "%d × %s" % [row["count"], WorkerFacts.short_type(str(row["type"]))], "amount": Cost.per_hour(float(row["rate"])),
			"tone": MachineTypes.price_tone(float(row["each"]) / most if most > 0.0 else 0.0), "size_class": MachineTypes.size_class(str(row["type"]))})
	if rest_count > 0:
		rows.append({"type": "", "text": "%d × other types" % rest_count, "amount": Cost.per_hour(rest), "tone": MONEY, "size_class": 0})
	return rows


## A kind's machines as pips: one {alpha} per machine, the one coming or going fainter (the count
## eases, so its last pip fades in or out), PIP_MOST at most and then {more: the count}.
static func pips_of(count: float) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	if count <= 0.0:
		return runs
	var whole := int(floorf(count + 0.0001))
	for index in mini(whole, PIP_MOST):
		runs.append({"alpha": 0.95})
	var rest := count - float(whole)
	if whole < PIP_MOST and rest > 0.02:
		runs.append({"alpha": 0.95 * rest})
	if whole > PIP_MOST:
		runs.append({"more": "%d" % roundi(count)})
	return runs


## The room the pips of the server's kinds take in a row.
static func pips_width(kinds: Array, font: Font) -> float:
	var width := 0.0
	for part in kinds:
		for run in pips_of(float(part["count"])):
			width += font.get_string_size(str(run["more"]), HORIZONTAL_ALIGNMENT_LEFT, -1, DETAIL_SIZE).x if run.has("more") else PIP.x + PIP_GAP
		if float(part["count"]) > 0.0:
			width += 5.0
	return width

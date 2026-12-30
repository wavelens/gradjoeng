# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TreeOverlay
extends Control
## The tree view's lines and labels in screen space over the bodies (which glide into the rows
## themselves): an elbow from each parent down to its children, drawn in every column the
## children are in (where the parent is in an earlier column its rail comes down from the top,
## so the nesting of every row shows), and beside each body one line in
## the plain monospace face, the name in the body's colour and the facts after it in grey, cut
## with an ellipsis at the column's edge. Everything fades with the tree's blend. It takes no
## mouse of its own, but it knows which row's glyph or label is under a point (row_at), so the
## owner can treat a click or a hover on a label as one on the body.

const FONT_PX := 10
const TEXT := Color("d2d6e0")
const DIM := Color("8c92a6")
const EDGE := Color(0.62, 0.66, 0.78, 0.5)
const EDGE_GAP := 2.0
const ELLIPSIS := "…"
## An activity link's line: its width and its strength; its dashes march (LinkDashes).
const LINK_WIDTH := 1.5
const LINK_TONE := 0.7

var rows: Array[Dictionary] = []
var edges: Array[Dictionary] = []
## The lit activity links (TreeLayout.link_lines): a dashed line from the evaluation's row to
## the node's, its dashes marched by `phase` (periods, LinkDashes.phase of the time shown).
var links: Array[Dictionary] = []
var phase := 0.0
var dropped := 0
var top := 0.0
var alpha := 0.0
var pitch := TreeLayout.PITCH_MAX
var _by_key := {}


func _init() -> void:
	name = "TreeOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The tree as TreeLayout.place laid it out, at `p_alpha` (0 hides the overlay).
func show_tree(placed: Dictionary, p_alpha: float) -> void:
	rows = placed.get("rows", [] as Array[Dictionary])
	edges = placed.get("edges", [] as Array[Dictionary])
	dropped = int(placed.get("dropped", 0))
	pitch = float(placed.get("pitch", TreeLayout.PITCH_MAX))
	top = float(placed.get("top", 0.0))
	alpha = p_alpha
	_by_key.clear()
	for row in rows:
		_by_key[row["key"]] = row
	visible = alpha > 0.0
	queue_redraw()


## The lit activity links to draw (show_tree redraws), their dashes marched to `time`.
func show_links(p_links: Array[Dictionary], time: float = 0.0) -> void:
	links = p_links
	phase = LinkDashes.phase(time)


## The rails of the elbows, one per parent and column, "parent|column" -> {x, from, to}: at the
## parent's body (its eased slot) when the parent is in the column, from under it; else at the x
## the layout gave the edge, from `top_` (continuing from the parent's column); down to the
## lowest child in the column. Pairs whose bodies are not in `slots` are left out.
static func rails_of(pairs: Array[Dictionary], slots: Dictionary, radii: Dictionary, top_: float) -> Dictionary:
	var rails := {}
	for pair in pairs:
		if not (slots.has(pair["parent"]) and slots.has(pair["child"])):
			continue
		var key := "%s|%d" % [pair["parent"], int(pair.get("column", 0))]
		var child_y := (slots[pair["child"]] as Vector2).y
		if rails.has(key):
			rails[key]["to"] = maxf(float(rails[key]["to"]), child_y)
			continue
		var parent: Vector2 = slots[pair["parent"]]
		if pair.get("local", true):
			rails[key] = {"x": parent.x, "from": parent.y + float(radii.get(pair["parent"], 0.0)) + EDGE_GAP, "to": child_y}
		else:
			rails[key] = {"x": float(pair["x"]), "from": top_, "to": child_y}
	return rails


func _draw() -> void:
	if alpha <= 0.0:
		return
	var slots := TreeLayout.slots
	var edge := Color(EDGE, EDGE.a * alpha)
	var radii := {}
	for key in _by_key:
		radii[key] = float(_by_key[key]["radius"])
	var rails := rails_of(edges, slots, radii, top)
	for key in rails:
		var rail: Dictionary = rails[key]
		draw_line(Vector2(rail["x"], rail["from"]), Vector2(rail["x"], rail["to"]), edge, 1.0, true)
	for pair in edges:
		if not (slots.has(pair["parent"]) and slots.has(pair["child"])):
			continue
		var child: Vector2 = slots[pair["child"]]
		var rail_x: float = (slots[pair["parent"]] as Vector2).x if pair.get("local", true) else float(pair["x"])
		draw_line(Vector2(rail_x, child.y), Vector2(child.x - float(_by_key[pair["child"]]["radius"]) - EDGE_GAP, child.y), edge, 1.0, true)
	for link in links:
		if not (slots.has(link["from"]) and slots.has(link["to"])):
			continue
		var tone := Color(link["color"], LINK_TONE * alpha * float(link.get("alpha", 1.0)))
		var from: Vector2 = slots[link["from"]]
		var to: Vector2 = slots[link["to"]]
		var span := to - from
		var length := span.length()
		if length > 0.0:
			var along := span / length
			var ring := float(_by_key.get(link["to"], {}).get("radius", TreeLayout.PIXELS.get("moon", 4.0))) * WorldView.ACTIVITY_REACH
			var dashes := LinkDashes.segments(length, LinkDashes.period_for(ring), phase)
			for index in range(0, dashes.size(), 2):
				draw_line(from + along * dashes[index], from + along * dashes[index + 1], tone, LINK_WIDTH, true)
		draw_circle(from, 2.5, tone)
		draw_circle(to, 2.5, tone)
	var font := Fonts.regular()
	var glyph := maxf(font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x, 1.0)
	var lift := (font.get_ascent(FONT_PX) - font.get_descent(FONT_PX)) / 2.0
	var last := Vector2.ZERO
	for row in rows:
		if not slots.has(row["key"]):
			continue
		var slot: Vector2 = slots[row["key"]]
		var at := Vector2(slot.x + float(row["radius"]) + TreeLayout.LABEL_GAP, slot.y + lift)
		last = at
		var name := str(row["name"])
		var facts := str(row["facts"])
		var room := floori(float(row["room"]) / glyph)
		var text := fit(name, facts, room)
		var color: Color = row["color"]
		draw_string(font, at, text["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(color.lightened(0.2), alpha))
		var after: float = glyph * (text["name"].length() + 2)
		if row.has("badge"):
			# a pull request's place in its merge queue: a small filled badge in the queue's colour
			var badge: Dictionary = row["badge"]
			var width := glyph * (str(badge["text"]).length() + 1)
			draw_rect(Rect2(at.x + after - glyph * 0.5, at.y - FONT_PX + 2.0, width, FONT_PX), Color(badge["color"], alpha * 0.9))
			draw_string(font, at + Vector2(after, 0.0), str(badge["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(0, 0, 0, alpha))
			after += width + glyph
		if text["facts"]:
			draw_string(font, at + Vector2(after, 0.0), text["facts"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(TEXT, alpha * 0.85))
	if dropped > 0 and not rows.is_empty():
		draw_string(font, last + Vector2(0.0, FONT_PX + 4.0), "+%d more" % dropped, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, Color(DIM, alpha))


## The row whose glyph or label (the name and the facts as drawn) is under `point` while the
## overlay shows: {key, kind, id, name, ...} as TreeLayout.rows made it, with its `slot` (the
## glyph's place) and its `right` (where its text ends) so a box shown for it can keep off its
## label; {} for none. A point on the row's line past the end of its text is on nothing.
func row_at(point: Vector2) -> Dictionary:
	if alpha <= 0.0:
		return {}
	var slots := TreeLayout.slots
	var glyph := maxf(Fonts.regular().get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x, 1.0)
	for row in rows:
		if not slots.has(row["key"]):
			continue
		var slot: Vector2 = slots[row["key"]]
		if absf(point.y - slot.y) > pitch / 2.0:
			continue
		var radius := float(row["radius"])
		var text := fit(str(row["name"]), str(row["facts"]), floori(float(row["room"]) / glyph))
		var length: int = text["name"].length() + (2 + text["facts"].length() if text["facts"] else 0)
		var right := slot.x + radius + TreeLayout.LABEL_GAP + glyph * length
		if point.x >= slot.x - radius - 2.0 and point.x <= right:
			var found := row.duplicate()
			found["slot"] = slot
			found["right"] = right
			return found
	return {}


## Where the text of `column` ends between the heights `from` and `to`: the right edge of the
## longest row drawn there (0 without rows), so a box beside those rows is off their text.
func column_right(column: int, from: float = -INF, to: float = INF) -> float:
	var slots := TreeLayout.slots
	var glyph := maxf(Fonts.regular().get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x, 1.0)
	var right := 0.0
	for row in rows:
		if int(row.get("column", 0)) != column or not slots.has(row["key"]):
			continue
		if slots[row["key"]].y < from - pitch or slots[row["key"]].y > to + pitch:
			continue
		var text := fit(str(row["name"]), str(row["facts"]), floori(float(row["room"]) / glyph))
		var length: int = text["name"].length() + (2 + text["facts"].length() if text["facts"] else 0)
		right = maxf(right, slots[row["key"]].x + float(row["radius"]) + TreeLayout.LABEL_GAP + glyph * length)
	return right


## Where `column` starts: the left edge of its rails (INF when the tree has no such column).
func column_left(column: int) -> float:
	var slots := TreeLayout.slots
	var left := INF
	for row in rows:
		if int(row.get("column", 0)) == column and slots.has(row["key"]):
			left = minf(left, slots[row["key"]].x - float(row["radius"]) - float(row["depth"]) * TreeLayout.INDENT - TreeLayout.LEFT)
	return left


## The column of the row at `point` (-1 for none), by the rows' lines alone.
func column_at(point: Vector2) -> int:
	var slots := TreeLayout.slots
	var best := -1
	var nearest := INF
	for row in rows:
		if not slots.has(row["key"]):
			continue
		var apart: float = Vector2(slots[row["key"]]).distance_to(point)
		if apart < nearest:
			nearest = apart
			best = int(row.get("column", 0))
	return best if nearest <= maxf(pitch, 24.0) else -1


## The name and the facts cut to `room` glyphs: the facts give way first (cut with an ellipsis,
## dropped when fewer than four glyphs would remain), then the name.
static func fit(name: String, facts: String, room: int) -> Dictionary:
	if room <= 0:
		return {"name": "", "facts": ""}
	if name.length() > room:
		return {"name": _cut(name, room), "facts": ""}
	var left := room - name.length() - 2
	if facts.is_empty() or left < 4:
		return {"name": name, "facts": ""}
	return {"name": name, "facts": _cut(facts, left)}


static func _cut(text: String, room: int) -> String:
	if text.length() <= room:
		return text
	return text.left(maxi(room - 1, 0)).rstrip(" ·") + ELLIPSIS

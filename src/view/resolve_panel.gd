# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ResolvePanel
extends Control
## The resolve view (`!`, or the lifebuoy in the chrome): what is wrong right now and what can
## be done about it. At the left the findings, the worst first, each a row with its kind's
## glyph, two words, the body it is about and how long it has stood. Beside them the picked
## finding's evidence, a bar and a number a row, and the levers that answer it. Beneath, every
## lever there is in three columns: the ones that only look, the ones with a way back, the ones
## without. A lever wears a mark for who may pull it (a lock: nobody; one figure: the person
## at the console; a figure and a spark: an assistant too, on that person's word) and, while
## it cannot be pulled, a chip that says what it needs.
##
## Keys: up and down pick a finding, left and right one of its levers, esc or `!` closes.
## While it is closed the panel takes no key, click or wheel.

const WIDTH := 860.0
const HEIGHT := 500.0
const TOP := 56.0
const PAD := 12.0
const HEAD := 42.0
const FOOT := 22.0
const LIST := 268.0
const ITEM := 38.0
const EVIDENCE := 20.0
const SHELF := 190.0
const LEVER := 17.0
const BACK := SettingsPanel.BACK
const EDGE := SettingsPanel.EDGE
const TEXT := SettingsPanel.TEXT
const DIM := SettingsPanel.DIM
const ACCENT := SettingsPanel.ACCENT
const STEEL := SettingsPanel.STEEL
const LIT := SettingsPanel.LIT
const WARN := SettingsPanel.WARN
const BAD := SettingsPanel.BAD
const SEVERITY := {Findings.NOTE: STEEL, Findings.WARN: WARN, Findings.BAD: BAD}
const GROUP_TONES := {ResolveLevers.READ: STEEL, ResolveLevers.REVERSIBLE: WARN, ResolveLevers.DESTRUCTIVE: BAD}
const GROUP_WORDS := {ResolveLevers.READ: "LOOK", ResolveLevers.REVERSIBLE: "WITH A WAY BACK", ResolveLevers.DESTRUCTIVE: "NO WAY BACK"}
const TONES := {"": ACCENT, "warn": WARN, "bad": BAD, "good": LIT}
const HINTS := "! close · ↑↓ finding · ←→ lever"

var findings := Findings.new()
var levers := ResolveLevers.new()
## Who sits here: {view_only, operator, key}.
var seat := {}
## The picked finding's id and which of its levers the cursor is on.
var picked := ""
var cursor := 0
## The feed's word for the head: its state and the cluster's name.
var feed_state := ""
var title := ""
var _hits: Array[Dictionary] = []


func _init() -> void:
	name = "ResolvePanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	visible = true
	_place()
	queue_redraw()


func close() -> void:
	visible = false


func escape() -> void:
	close()


func _place() -> void:
	if not is_inside_tree():
		size = Vector2(WIDTH, HEIGHT)
		return
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * PAD), minf(HEIGHT, screen.y - TOP - PAD))
	position = Vector2(floorf((screen.x - size.x) / 2.0), TOP)


func _process(_delta: float) -> void:
	if not visible:
		return
	_place()
	queue_redraw()


## The finding the detail shows: the picked one while it stands, else the worst.
func shown() -> Findings.Finding:
	var finding := findings.by_id(picked)
	if finding == null and not findings.listed.is_empty():
		finding = findings.listed[0]
	return finding


## The levers of the shown finding, as the catalogue has them.
func offered() -> Array[ResolveLevers.Lever]:
	var listed: Array[ResolveLevers.Lever] = []
	var finding := shown()
	if finding != null:
		for id in finding.levers:
			var lever := levers.by_id(id)
			if lever != null:
				listed.append(lever)
	return listed


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled()
	if event.echo and not event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return
	key(event.keycode, event.unicode)


## A key while the panel shows.
func key(keycode: int, unicode: int = 0) -> void:
	if keycode == KEY_ESCAPE or unicode == 33:
		escape()
		return
	match keycode:
		KEY_UP, KEY_DOWN:
			_step(-1 if keycode == KEY_UP else 1)
		KEY_LEFT, KEY_RIGHT:
			var count := offered().size()
			if count > 0:
				cursor = posmod(cursor + (-1 if keycode == KEY_LEFT else 1), count)


func _step(by: int) -> void:
	var listed := findings.listed
	if listed.is_empty():
		return
	var finding := shown()
	var at := maxi(listed.find(finding), 0)
	picked = listed[clampi(at + by, 0, listed.size() - 1)].id
	cursor = 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			click(event.position)
		accept_event()


## A click at `point` (the panel's own coordinates): what is drawn there answers.
func click(point: Vector2) -> void:
	for index in range(_hits.size() - 1, -1, -1):
		if _hits[index]["rect"].has_point(point):
			_hits[index]["act"].call()
			return


func _hit(rect: Rect2, act: Callable) -> void:
	_hits.append({"rect": rect, "act": act})


func _draw() -> void:
	_hits.clear()
	var font := Hud.monospace()
	var bold := Hud.monospace(true)
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	_draw_head(font, bold)
	var body := Rect2(PAD, HEAD, size.x - 2.0 * PAD, size.y - HEAD - FOOT)
	var shelf := minf(SHELF, body.size.y * 0.42)
	var upper := Rect2(body.position, Vector2(body.size.x, body.size.y - shelf - 6.0))
	_draw_list(Rect2(upper.position, Vector2(LIST, upper.size.y)), font, bold)
	_draw_detail(Rect2(upper.position.x + LIST + 14.0, upper.position.y, upper.size.x - LIST - 14.0, upper.size.y), font, bold)
	draw_line(Vector2(PAD, upper.end.y + 3.0), Vector2(size.x - PAD, upper.end.y + 3.0), EDGE, 1.0)
	_draw_shelf(Rect2(body.position.x, upper.end.y + 8.0, body.size.x, shelf - 2.0), font, bold)
	draw_string(font, Vector2(PAD, size.y - 8.0), HINTS, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 8, Color(ACCENT, 0.8))


func _draw_head(font: Font, bold: Font) -> void:
	var worst: Color = SEVERITY.get(findings.worst(), ACCENT)
	ResolveMark.paint(self, Vector2(PAD + 8.0, 20.0), 8.0, worst)
	draw_string(Hud.sans(true), Vector2(PAD + 24.0, 24.5), "RESOLVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	var x := PAD + 112.0
	for severity in [Findings.BAD, Findings.WARN, Findings.NOTE]:
		var count := findings.listed.filter(func(finding: Findings.Finding) -> bool: return finding.severity == severity).size()
		var tone: Color = SEVERITY[severity]
		var chip := Rect2(x, 12.0, 34.0, 16.0)
		draw_rect(chip, Color(tone, 0.16 if count > 0 else 0.04))
		draw_rect(chip, Color(tone, 0.8 if count > 0 else 0.25), false, 1.0)
		draw_rect(Rect2(chip.position + Vector2(5.0, 5.0), Vector2(6.0, 6.0)), Color(tone, 1.0 if count > 0 else 0.35))
		draw_string(bold, chip.position + Vector2(16.0, 12.0), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(tone, 1.0 if count > 0 else 0.4))
		x += 38.0
	var right := size.x - PAD
	for chip in [[feed_state, LIT if feed_state == FeedGate.LIVE else WARN], [levers.mode if levers.known else "no control", (WARN if levers.mode == "dry-run" else LIT) if levers.known else STEEL], [title, ACCENT]]:
		var word: String = chip[0]
		if word.is_empty():
			continue
		var tone: Color = chip[1]
		var width := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
		var rect := Rect2(right - width, 12.0, width, 16.0)
		draw_rect(rect, Color(tone, 0.08))
		draw_rect(rect, Color(tone, 0.45), false, 1.0)
		draw_circle(rect.position + Vector2(9.0, 8.0), 3.0, tone)
		draw_string(font, rect.position + Vector2(17.0, 11.5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(tone, 0.95))
		right -= width + 6.0
	draw_line(Vector2(PAD, HEAD - 6.0), Vector2(size.x - PAD, HEAD - 6.0), EDGE, 1.0)


func _draw_list(room: Rect2, font: Font, bold: Font) -> void:
	var listed := findings.listed
	if listed.is_empty():
		var centre := room.get_center() - Vector2(0.0, 8.0)
		draw_arc(centre, 22.0, 0.0, TAU, 40, Color(LIT, 0.8), 1.6, true)
		draw_polyline(PackedVector2Array([centre + Vector2(-9.0, 1.0), centre + Vector2(-3.0, 8.0), centre + Vector2(10.0, -8.0)]), LIT, 2.0, true)
		draw_string(font, Vector2(room.position.x, centre.y + 42.0), "all clear", HORIZONTAL_ALIGNMENT_CENTER, room.size.x, 10, Color(LIT, 0.9))
		return
	var now := ApiSource.now()
	var current := shown()
	var fits := int(room.size.y / ITEM)
	var first := clampi(listed.find(current) - fits + 1, 0, maxi(listed.size() - fits, 0))
	for index in range(first, mini(listed.size(), first + fits)):
		var finding := listed[index]
		var rect := Rect2(room.position.x, room.position.y + (index - first) * ITEM, room.size.x, ITEM - 3.0)
		var tone: Color = SEVERITY[finding.severity]
		var active := finding == current
		draw_rect(rect, Color(tone, 0.16 if active else 0.05))
		draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), tone)
		if active:
			draw_rect(rect, Color(tone, 0.7), false, 1.0)
		paint_kind(self, finding.kind, rect.position + Vector2(20.0, rect.size.y / 2.0), 8.0, tone)
		draw_string(bold, rect.position + Vector2(38.0, 14.0), finding.title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 84.0, 11, TEXT)
		draw_string(font, rect.position + Vector2(38.0, 27.0), finding.subject, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 84.0, 9, Color(TEXT, 0.6))
		draw_string(font, rect.position + Vector2(rect.size.x - 44.0, 14.0), SlurmQueue.age_text(finding.age(now)), HORIZONTAL_ALIGNMENT_RIGHT, 38.0, 10, Color(tone, 0.95))
		var share := -1.0
		for row in finding.evidence:
			if float(row["share"]) >= 0.0:
				share = float(row["share"])
				break
		if share >= 0.0:
			var track := Rect2(rect.end.x - 44.0, rect.position.y + 22.0, 38.0, 4.0)
			draw_rect(track, Color(1, 1, 1, 0.09))
			draw_rect(Rect2(track.position, Vector2(track.size.x * share, track.size.y)), Color(tone, 0.85))
		_hit(rect, func() -> void:
			picked = finding.id
			cursor = 0)
	if listed.size() > fits:
		draw_string(font, Vector2(room.position.x, room.end.y - 1.0), "%d of %d" % [mini(first + fits, listed.size()), listed.size()], HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 8, DIM)


func _draw_detail(room: Rect2, font: Font, bold: Font) -> void:
	var finding := shown()
	if finding == null:
		return
	var tone: Color = SEVERITY[finding.severity]
	paint_kind(self, finding.kind, room.position + Vector2(10.0, 12.0), 9.0, tone)
	draw_string(Hud.sans(true), room.position + Vector2(28.0, 16.0), finding.title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tone)
	var after := Hud.sans(true).get_string_size(finding.title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 38.0
	draw_string(font, room.position + Vector2(after, 16.0), finding.subject, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - after - 50.0, 10, TEXT)
	draw_string(font, room.position + Vector2(room.size.x - 60.0, 16.0), SlurmQueue.age_text(finding.age(ApiSource.now())), HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 10, Color(tone, 0.9))
	var y := room.position.y + 30.0
	var listed := offered()
	var levers_top := room.end.y - 30.0
	for row in finding.evidence:
		if y + EVIDENCE > levers_top - 4.0:
			break
		var colour: Color = TONES.get(str(row["tone"]), ACCENT)
		draw_string(font, Vector2(room.position.x, y + 13.0), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, 104.0, 10, Color(TEXT, 0.7))
		var text_at := room.position.x + 112.0
		if float(row["share"]) >= 0.0:
			var track := Rect2(room.position.x + 112.0, y + 6.0, 150.0, 7.0)
			draw_rect(track, Color(1, 1, 1, 0.09))
			draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(float(row["share"]), 0.0, 1.0), track.size.y)), Color(colour, 0.85))
			text_at = track.end.x + 10.0
		draw_string(bold, Vector2(text_at, y + 13.0), str(row["text"]), HORIZONTAL_ALIGNMENT_LEFT, room.end.x - text_at, 10, colour if str(row["tone"]) != "" else TEXT)
		y += EVIDENCE
	var x := room.position.x
	cursor = clampi(cursor, 0, maxi(listed.size() - 1, 0))
	for index in listed.size():
		var lever := listed[index]
		var width := _lever_width(lever, font)
		if x + width > room.end.x:
			break
		_draw_lever(lever, Rect2(x, levers_top, width, 24.0), font, index == cursor, true)
		var at := index
		_hit(Rect2(x, levers_top, width, 24.0), func() -> void: cursor = at)
		x += width + 6.0


## What a lever's chip says: why it cannot be pulled, unless that is what the whole shelf says.
func _why(lever: ResolveLevers.Lever) -> String:
	var why := levers.blocked(lever, seat)
	return "" if why == common() else why


## The one reason no lever can be pulled ("" when each has its own): no control server.
func common() -> String:
	return "" if levers.known else "needs: %s" % ResolveLevers.NO_SERVER


func _lever_width(lever: ResolveLevers.Lever, font: Font) -> float:
	var why := _why(lever)
	return 28.0 + font.get_string_size(lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + (font.get_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 14.0 if why != "" else 6.0)


## A lever as a button: its level's mark, its label, and while it cannot be pulled a chip
## with what it needs.
func _draw_lever(lever: ResolveLevers.Lever, rect: Rect2, font: Font, active: bool, framed: bool) -> void:
	var tone: Color = GROUP_TONES[lever.group]
	var why := levers.blocked(lever, seat)
	var ready := why.is_empty()
	if framed:
		draw_rect(rect, Color(tone, (0.2 if ready else 0.05) + (0.08 if active else 0.0)))
		draw_rect(rect, Color(tone, 0.9 if ready else 0.3), false, 2.0 if active else 1.0)
	var middle := rect.position.y + rect.size.y / 2.0
	paint_level(self, lever, Vector2(rect.position.x + 11.0, middle), Color(tone, 1.0 if ready else 0.55))
	draw_string(font, Vector2(rect.position.x + 22.0, middle + 3.5), lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, 1.0 if ready else 0.5))
	why = _why(lever)
	if not why.is_empty():
		var at := rect.position.x + 26.0 + font.get_string_size(lever.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var room := rect.end.x - at - 2.0
		if room > 24.0:
			draw_string(font, Vector2(at + 4.0, middle + 3.0), why, HORIZONTAL_ALIGNMENT_LEFT, room - 4.0, 8, Color(STEEL, 0.9))


## Every lever, a column a group.
func _draw_shelf(room: Rect2, font: Font, bold: Font) -> void:
	var wanted := {}
	for lever in offered():
		wanted[lever.id] = true
	var widths := [0.3, 0.36, 0.34]
	if common() != "":
		var width := font.get_string_size(common(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
		var chip := Rect2(room.end.x - width, room.position.y - 2.0, width, 15.0)
		draw_rect(chip, Color(STEEL, 0.08))
		draw_rect(chip, Color(STEEL, 0.45), false, 1.0)
		paint_level(self, levers.levers[-1], chip.position + Vector2(9.0, 7.5), STEEL)
		draw_string(font, chip.position + Vector2(18.0, 11.0), common(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(STEEL, 0.95))
	var x := room.position.x
	for at in ResolveLevers.GROUPS.size():
		var group: String = ResolveLevers.GROUPS[at]
		var width: float = room.size.x * widths[at]
		var tone: Color = GROUP_TONES[group]
		draw_rect(Rect2(x, room.position.y + 1.0, 3.0, 9.0), tone)
		draw_string(bold, Vector2(x + 8.0, room.position.y + 9.5), GROUP_WORDS[group], HORIZONTAL_ALIGNMENT_LEFT, width - 12.0, 9, Color(tone, 0.95))
		var listed := levers.of_group(group)
		var rows := maxi(int((room.size.y - 14.0) / LEVER), 1)
		var columns := int(ceil(float(listed.size()) / rows))
		var pitch := (width - 8.0) / maxi(columns, 1)
		for index in listed.size():
			var lever := listed[index]
			var rect := Rect2(x + (index / rows) * pitch, room.position.y + 14.0 + (index % rows) * LEVER, pitch - 6.0, LEVER - 1.0)
			if wanted.has(lever.id):
				draw_rect(rect, Color(tone, 0.14))
				draw_rect(Rect2(rect.position, Vector2(2.0, rect.size.y)), tone)
			_draw_lever(lever, rect, font, false, false)
		x += width


## The mark for who may pull a lever: an eye for one that only looks; a lock for one that is
## off; a figure for the person at the console; a figure with a spark for an assistant too.
static func paint_level(canvas: CanvasItem, lever: ResolveLevers.Lever, at: Vector2, ink: Color) -> void:
	if not lever.changes():
		canvas.draw_arc(at + Vector2(0.0, 3.2), 6.0, PI * 1.22, PI * 1.78, 8, ink, 1.1, true)
		canvas.draw_arc(at - Vector2(0.0, 3.2), 6.0, PI * 0.22, PI * 0.78, 8, ink, 1.1, true)
		canvas.draw_circle(at, 1.5, ink)
		return
	if lever.level == ResolveLevers.OFF:
		canvas.draw_rect(Rect2(at + Vector2(-3.5, -0.5), Vector2(7.0, 5.0)), ink, false, 1.1)
		canvas.draw_arc(at + Vector2(0.0, -0.5), 2.4, PI, TAU, 8, ink, 1.1, true)
		return
	var shift := Vector2(-1.5, 0.0) if lever.level == ResolveLevers.SHARED else Vector2.ZERO
	canvas.draw_circle(at + shift + Vector2(0.0, -2.6), 1.8, ink)
	canvas.draw_arc(at + shift + Vector2(0.0, 4.6), 3.6, PI * 1.08, PI * 1.92, 8, ink, 1.3, true)
	if lever.level == ResolveLevers.SHARED:
		var spark := at + Vector2(4.2, -2.6)
		canvas.draw_colored_polygon(PackedVector2Array([spark + Vector2(0.0, -2.4), spark + Vector2(1.9, 0.0), spark + Vector2(0.0, 2.4), spark + Vector2(-1.9, 0.0)]), ink)


## A finding's kind as a glyph of a few strokes.
static func paint_kind(canvas: CanvasItem, kind: String, at: Vector2, r: float, ink: Color) -> void:
	match kind:
		Findings.FEED:  # a pulse that breaks off
			canvas.draw_polyline(PackedVector2Array([at + Vector2(-r, 0.0), at + Vector2(-r * 0.5, 0.0), at + Vector2(-r * 0.2, -r * 0.8), at + Vector2(r * 0.1, r * 0.6), at + Vector2(r * 0.3, 0.0)]), ink, 1.4, true)
			canvas.draw_line(at + Vector2(r * 0.65, 0.0), at + Vector2(r, 0.0), Color(ink, 0.45), 1.4)
		Findings.ORPHANS:  # an orbit with nothing in its middle
			for dash in 6:
				canvas.draw_arc(at, r * 0.85, dash * TAU / 6.0, dash * TAU / 6.0 + TAU / 10.0, 5, ink, 1.4, true)
			canvas.draw_circle(at + Vector2.from_angle(-0.6) * r * 0.85, 2.0, ink)
		Findings.PODS:  # a box that did not open
			canvas.draw_rect(Rect2(at - Vector2(r, r) * 0.75, Vector2(r, r) * 1.5), ink, false, 1.3)
			canvas.draw_line(at - Vector2(r, r) * 0.35, at + Vector2(r, r) * 0.35, ink, 1.3, true)
			canvas.draw_line(at + Vector2(-r, r) * 0.35, at + Vector2(r, -r) * 0.35, ink, 1.3, true)
		Findings.SHORTAGE:  # nodes, and the ones that are not there
			for column in 3:
				var box := Rect2(at.x - r + column * r * 0.72, at.y - r * 0.7, r * 0.52, r * 1.4)
				if column < 2:
					canvas.draw_rect(box, ink)
				else:
					canvas.draw_rect(box, ink, false, 1.1)
		Findings.STORE:  # a tank near its brim
			canvas.draw_rect(Rect2(at - Vector2(r * 0.7, r * 0.85), Vector2(r * 1.4, r * 1.7)), ink, false, 1.2)
			canvas.draw_rect(Rect2(at - Vector2(r * 0.7, r * 0.45), Vector2(r * 1.4, r * 1.3)), Color(ink, 0.75))
		Findings.HEALER:  # an open switch
			canvas.draw_circle(at + Vector2(-r * 0.8, r * 0.3), 1.7, ink)
			canvas.draw_circle(at + Vector2(r * 0.8, r * 0.3), 1.7, ink)
			canvas.draw_line(at + Vector2(-r * 0.8, r * 0.3), at + Vector2(r * 0.5, -r * 0.7), ink, 1.4, true)
		Findings.HOSTS:  # a host struck out
			canvas.draw_rect(Rect2(at - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), ink, false, 1.2)
			canvas.draw_line(at + Vector2(-r, r) * 0.9, at + Vector2(r, -r) * 0.9, ink, 1.3, true)
		_:  # a warning's triangle
			canvas.draw_polyline(PackedVector2Array([at + Vector2(0.0, -r * 0.85), at + Vector2(r * 0.9, r * 0.75), at + Vector2(-r * 0.9, r * 0.75), at + Vector2(0.0, -r * 0.85)]), ink, 1.3, true)
			canvas.draw_line(at + Vector2(0.0, -r * 0.25), at + Vector2(0.0, r * 0.3), ink, 1.3)

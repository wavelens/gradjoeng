# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueuePanel
extends Control
## The queue inspector (`w`, or a click on the band's queue strip): the fleet's job queue over
## the band, drawn rather than written. At the top a strip of keys, then a chart per partition
## (running under pending over the last minutes, the counts, the longest wait), then the keys
## that filter and sort, each drawn as what it is: its key cap, what it cycles (`p` partition,
## `s` state, `o` sort, `r` the reason jobs are pending for) and its values as chips with their
## counts, the one in force lit; a click on a chip picks it. Then the jobs as rows of one
## height, grouped by partition and state: a stripe in the partition's colour, the state's
## glyph, the name whole where it fits (cut by its middle only when it does not), a bar for how
## long it has waited or run, why it is pending as a chip in the reason's own colour, the cpus
## and the memory it asks for as bars, and its node. A group's heading is a pip per job.
## Up/Down (or j/k) move, PageUp/PageDown page, Enter or a click opens the row's card (the name
## as the scheduler holds it, wrapped, and its facts) in front of the list, Esc closes the card
## and then the panel. Rows ease to their lines as jobs come and go (RowSlide); nothing reflows.

signal closed

const WIDTH := 980.0
const HEIGHT := 440.0
const MARGIN := 10.0
const PAD := 10.0
const HINT := 14.0
const CHART := Vector2(150.0, 34.0)
const CHART_ROW := 52.0
const CHIPS := 20.0
const ROW := 18.0
const BAR := 110.0
## The cpu and memory bars of a row, and what fills them (a job asking for this much or more).
const ASK_BAR := 40.0
const CPUS_FULL := 64.0
const MEMORY_FULL := 256.0 * 1024.0
## The most pips a group's heading shows for its jobs (a pip each, the rest as a number).
const HEAD_PIPS := 48
const BACK := Color(0.02, 0.03, 0.06, 0.94)
const EDGE := Color(1, 1, 1, 0.16)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.5)
const ACCENT := DetectionOverlay.ACCENT
const CARD_WIDTH := 380.0
const HINTS := "w close · ↑↓ move · ⏎ card · esc back"
## The filter and sort keys with what each does: [key, the filter it cycles ("" for the sort), its label].
const KEYS := [["p", "partition", "partition"], ["s", "state", "state"], ["o", "", "sort"], ["r", "reason", "pending because"]]
const REASON_COLORS: Array[Color] = [Color("ffd27f"), Color("ff9a7a"), Color("c8a2ff"), Color("7fe7ff"), Color("f0ff7a"), Color("ff7ab8")]

var fleet: Fleet = null
var queue: SlurmQueue = null
var moons: FleetMoons = null
var filter := {"partition": SlurmQueue.ANY, "state": SlurmQueue.ANY, "reason": SlurmQueue.ANY}
var sort := SlurmQueue.SORTS[0]
## The chosen job's id ("" for none) and whether its card shows.
var cursor := ""
var card_open := false
var slide := RowSlide.new(ROW)
var _inset := 0.0
var _listing: Array[Dictionary] = []
var _chips: Array[Dictionary] = []
var _rows_rect := Rect2()
var _delta := 0.016
## The cursor moved: the next frame scrolls it into sight (once the rows' window is laid out).
var _follow := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func toggle() -> void:
	visible = not visible
	card_open = false
	if not visible:
		closed.emit()


## The band's height: the panel stands on it.
func set_inset(bottom: float) -> void:
	_inset = bottom


func _process(delta: float) -> void:
	if not visible:
		return
	_delta = delta
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * MARGIN), minf(HEIGHT, screen.y - _inset - 2.0 * MARGIN - 150.0))
	position = Vector2((screen.x - size.x) / 2.0, screen.y - _inset - MARGIN - size.y)
	queue_redraw()


## The rows as they are listed now (headings and jobs), from the fleet and the filter.
func listing() -> Array[Dictionary]:
	return SlurmQueue.listing(SlurmQueue.rows(fleet.jobs if fleet else [], filter, sort))


## The job rows' ids in order (the headings left out).
func job_ids() -> Array:
	return listing().filter(func(row: Dictionary) -> bool: return not row["heading"]).map(func(row: Dictionary) -> String: return row["job"].id)


## Moves the cursor by `step` jobs (it starts at the first), keeping it in sight.
func move(step: int) -> void:
	var ids := job_ids()
	if ids.is_empty():
		cursor = ""
		return
	var at := ids.find(cursor)
	cursor = ids[clampi((at if at >= 0 else (-1 if step > 0 else ids.size())) + step, 0, ids.size() - 1)]
	_follow = true


func _reveal() -> void:
	var rows := listing()
	for index in rows.size():
		if not rows[index]["heading"] and rows[index]["job"].id == cursor:
			if index > 0 and rows[index - 1]["heading"]:
				slide.reveal(index - 1, rows.size(), maxf(_rows_rect.size.y, ROW))  # the first job of a group brings its heading into sight
			slide.reveal(index, rows.size(), maxf(_rows_rect.size.y, ROW))


## A filter takes its next value (SlurmQueue.cycle over the values the jobs have).
func cycle(which: String) -> void:
	var facets := SlurmQueue.facets(fleet.jobs if fleet else [])
	var values: Array = facets[which].keys()
	if which == "partition":
		values = Array(SlurmQueue.ordered(values))
	elif which == "state":
		values = SlurmQueue.STATES.filter(func(state: String) -> bool: return facets["state"].has(state))
	else:
		values.sort()
	filter[which] = SlurmQueue.cycle(filter[which], values)
	slide.goal = 0.0


func next_sort() -> void:
	sort = SlurmQueue.SORTS[(SlurmQueue.SORTS.find(sort) + 1) % SlurmQueue.SORTS.size()]


## A key while the panel shows: true when taken. Esc closes the card first, then the panel.
func key(keycode: int) -> bool:
	match keycode:
		KEY_UP, KEY_K:
			move(-1)
		KEY_DOWN, KEY_J:
			move(1)
		KEY_PAGEUP:
			move(-int(_rows_rect.size.y / ROW))
		KEY_PAGEDOWN:
			move(int(_rows_rect.size.y / ROW))
		KEY_ENTER, KEY_KP_ENTER:
			card_open = cursor != "" and not card_open
		KEY_P:
			cycle("partition")
		KEY_S:
			cycle("state")
		KEY_R:
			cycle("reason")
		KEY_O:
			next_sort()
		_:
			return false
	return true


## Esc: the card closes if it is open (true), else nothing here (the owner closes the panel).
func escape() -> bool:
	if card_open:
		card_open = false
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			slide.wheel(-3.0, _listing.size(), _rows_rect.size.y)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			slide.wheel(3.0, _listing.size(), _rows_rect.size.y)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			click(event.position)
		accept_event()


## A click at `point` (the panel's own coordinates): a chip picks its filter value, a row takes
## the cursor and opens its card (a click on the chosen row closes it).
func click(point: Vector2) -> void:
	for chip in _chips:
		if Rect2(chip["rect"]).has_point(point):
			if chip["which"] == "sort":
				next_sort()
			else:
				filter[chip["which"]] = SlurmQueue.ANY if filter[chip["which"]] == chip["value"] else chip["value"]
				slide.goal = 0.0
			return
	if not _rows_rect.has_point(point):
		card_open = false
		return
	var line := slide.line_at(point.y - _rows_rect.position.y)
	if line < 0 or line >= _listing.size() or _listing[line]["heading"]:
		return
	var id: String = _listing[line]["job"].id
	card_open = not (card_open and cursor == id)
	cursor = id


func _color_of(partition: String) -> Color:
	var index := queue.partitions.find(partition) if queue else 0
	return FleetPanel.pool_color_of(partition, index, moons)


func _draw() -> void:
	if fleet == null:
		return
	var font := Hud.monospace()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	draw_string(font, Vector2(PAD, PAD + 8.0), HINTS, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 9, Color(ACCENT, 0.85))
	var y := PAD + HINT + 4.0
	_draw_charts(y, font)
	y += CHART_ROW
	y = _draw_keys(y, font) + 4.0
	_rows_rect = Rect2(PAD, y, size.x - 2.0 * PAD, size.y - y - PAD)
	_listing = listing()
	if cursor and not job_ids().has(cursor):
		cursor = ""  # the chosen job left the queue: its card goes with it
		card_open = false
	if _follow or card_open:
		_follow = false
		_reveal()  # the chosen row stays in sight while its card shows, whatever joins the queue above it
	_draw_rows(font)
	if card_open and cursor:
		_draw_card(font)


## A chart per partition: running (the partition's colour) under pending (the wait's colour)
## over the history, the counts now as two short bars with their numbers, the longest wait.
func _draw_charts(y: float, font: Font) -> void:
	if queue == null:
		return
	var x := PAD
	var peak := float(queue.peak())
	var depth := SlurmQueue.depth_of(fleet.jobs)
	for partition in queue.partitions:
		if x + CHART.x > size.x - PAD:
			break
		var color := _color_of(partition)
		draw_string(Hud.sans(true), Vector2(x, y + 8.0), partition.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)
		var now: Array = depth.get(partition, [0, 0])
		var oldest := SlurmQueue.oldest_wait(fleet.jobs, partition)
		draw_string(font, Vector2(x + 34.0, y + 8.0), "%d" % now[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, SlurmQueue.wait_color(oldest))
		draw_string(font, Vector2(x + 58.0, y + 8.0), "%d" % now[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)
		if oldest > 0.0:
			draw_string(font, Vector2(x + 82.0, y + 8.0), "▲" + SlurmQueue.age_text(oldest), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, SlurmQueue.wait_color(oldest))
		var box := Rect2(x, y + 12.0, CHART.x - 12.0, CHART.y)
		draw_rect(box, Color(1, 1, 1, 0.05))
		for area in depth_areas(queue.series(partition), peak, box):
			draw_colored_polygon(area["points"], Color(color if area["state"] == "running" else SlurmQueue.wait_color(oldest), 0.75))
		x += CHART.x


## The two filled areas of a depth chart inside `box`: [{state: "running", points}, {state:
## "pending", points}], the pending stacked on the running, the newest sample at the right
## edge; empty with fewer than two samples.
static func depth_areas(series: Array, peak: float, box: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if series.size() < 2:
		return result
	var step := box.size.x / (SlurmQueue.HISTORY - 1)
	var left := box.end.x - step * (series.size() - 1)
	var floor_line := PackedVector2Array()
	var running := PackedVector2Array()
	var pending := PackedVector2Array()
	for index in series.size():
		var x := left + step * index
		var run_y := box.end.y - box.size.y * float(series[index][1]) / maxf(peak, 1.0)
		floor_line.append(Vector2(x, box.end.y))
		running.append(Vector2(x, run_y))
		pending.append(Vector2(x, run_y - box.size.y * float(series[index][0]) / maxf(peak, 1.0)))
	for band in [["running", floor_line, running], ["pending", running, pending]]:
		var points := PackedVector2Array(band[1])
		var top: PackedVector2Array = band[2]
		var thick := false
		for index in range(top.size() - 1, -1, -1):
			points.append(top[index])
			thick = thick or top[index].y < band[1][index].y - 0.01
		if thick:
			result.append({"state": band[0], "points": points})
	return result


## The keys that filter and sort, each drawn as what it is: a key cap (`p`), what it cycles
## (`partition`), and its values as chips with how many jobs each has, the one in force lit
## (`all` when the filter is off). A click on a chip picks that value. Two lines: partition,
## state and sort, then the reasons jobs are pending for. Returns where the lines end.
func _draw_keys(y: float, font: Font) -> float:
	_chips.clear()
	var facets := SlurmQueue.facets(fleet.jobs)
	var x := PAD
	for key in KEYS:
		var which: String = key[1]
		if which == "reason":
			x = PAD
			y += CHIPS
		x = _key_cap(Vector2(x, y), key[0], key[2], font)
		if which.is_empty():
			x = _chip(Vector2(x, y), sort, ACCENT, true, "sort", sort, font) + 14.0
			continue
		var values: Array = facets[which].keys()
		if which == "partition":
			values = Array(SlurmQueue.ordered(values))
		elif which == "state":
			values = SlurmQueue.STATES.filter(func(state: String) -> bool: return facets["state"].has(state))
		else:
			values.sort()
		x = _chip(Vector2(x, y), "all", TEXT, filter[which] == SlurmQueue.ANY, which, SlurmQueue.ANY, font)
		for value in values:
			var text := "%s %d" % [SlurmQueue.reason_chip(value) if which == "reason" else str(value), facets[which][value]]
			var color := _color_of(value) if which == "partition" else (reason_color(value) if which == "reason" else (SlurmQueue.WAITING if value == "pending" else TEXT))
			x = _chip(Vector2(x, y), text, color, filter[which] == value, which, value, font)
		x += 14.0
	return y + CHIPS


## A key's cap and what it does (`[p] partition`): where its chips start.
func _key_cap(at: Vector2, key: String, label: String, font: Font) -> float:
	var cap := Rect2(at.x, at.y, 14.0, CHIPS - 4.0)
	draw_rect(cap, Color(ACCENT, 0.2))
	draw_rect(cap, Color(ACCENT, 0.9), false, 1.0)
	draw_string(font, at + Vector2(4.0, 11.5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ACCENT)
	draw_string(font, at + Vector2(19.0, 11.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	return at.x + 19.0 + font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 8.0


## A reason's own colour (the same reason, the same colour, on its chip and on every row).
static func reason_color(reason: String) -> Color:
	return REASON_COLORS[absi(hash(reason)) % REASON_COLORS.size()] if reason else SlurmQueue.WAITING


func _chip(at: Vector2, text: String, color: Color, active: bool, which: String, value: String, font: Font) -> float:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
	var rect := Rect2(at.x, at.y, width, CHIPS - 4.0)
	if rect.end.x > size.x - PAD:
		return at.x
	draw_rect(rect, Color(color, 0.32 if active else 0.06))
	draw_rect(rect, Color(color, 1.0 if active else 0.3), false, 2.0 if active else 1.0)
	draw_string(font, at + Vector2(5.0, 11.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color, 1.0 if active else 0.7))
	_chips.append({"rect": rect, "which": which, "value": value})
	return rect.end.x + 4.0


func _key_of(row: Dictionary) -> String:
	return "h:%s:%s" % [row["partition"], row["state"]] if row["heading"] else "j:" + row["job"].id


func _draw_rows(font: Font) -> void:
	var keys := _listing.map(_key_of)
	var by_key := {}
	for index in _listing.size():
		by_key[keys[index]] = _listing[index]
	var longest_wait := SlurmQueue.oldest_wait(fleet.jobs)
	var longest_run := 1.0
	for job in fleet.jobs:
		if job.state == "running":
			longest_run = maxf(longest_run, job.elapsed_s)
	if _listing.is_empty():
		draw_string(font, _rows_rect.position + Vector2(0.0, 14.0), "no jobs in the queue" if fleet.jobs.is_empty() else "no job passes the filter", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	for place in slide.settle(keys, _delta):
		var y: float = _rows_rect.position.y + float(place["y"])
		if y < _rows_rect.position.y - 0.5 or y + ROW > _rows_rect.end.y + 0.5 or not by_key.has(place["key"]):
			continue
		var row: Dictionary = by_key[place["key"]]
		if row["heading"]:
			_draw_heading(row, y, float(place["alpha"]), font)
		else:
			_draw_job(row["job"], y, float(place["alpha"]), longest_wait, longest_run, font)
	var total := _listing.size() * ROW
	if total > _rows_rect.size.y:
		var share := _rows_rect.size.y / total
		draw_rect(Rect2(size.x - 5.0, _rows_rect.position.y + slide.scroll / total * _rows_rect.size.y, 2.0, _rows_rect.size.y * share), Color(1, 1, 1, 0.3))


## A group's heading: the partition's tile, the state's glyph and word, a pip per job (HEAD_PIPS
## at most, then the number) and the cpus the group asks for.
func _draw_heading(row: Dictionary, y: float, alpha: float, font: Font) -> void:
	var color := _color_of(row["partition"])
	var left := _rows_rect.position.x
	draw_rect(Rect2(left, y + 2.0, _rows_rect.size.x - 8.0, ROW - 4.0), Color(color, 0.1 * alpha))
	draw_rect(Rect2(left, y + 2.0, 4.0, ROW - 4.0), Color(color, alpha))
	draw_string(Hud.sans(true), Vector2(left + 10.0, y + 12.5), str(row["partition"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color, alpha))
	var pending: bool = row["state"] == "pending"
	var state_color := SlurmQueue.WAITING if pending else color
	_state_glyph(Vector2(left + 58.0, y + ROW / 2.0), pending, state_color, alpha)
	draw_string(font, Vector2(left + 68.0, y + 12.5), str(row["state"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(state_color, alpha))
	var pips := mini(int(row["count"]), HEAD_PIPS)
	for pip in pips:
		draw_rect(Rect2(left + 124.0 + pip * 5.0, y + 6.0, 3.5, ROW - 12.0), Color(state_color, 0.85 * alpha))
	draw_string(font, Vector2(left + 124.0 + pips * 5.0 + 6.0, y + 12.5), str(row["count"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(state_color, alpha))
	if int(row["cpus"]) > 0:
		draw_string(font, Vector2(left + _rows_rect.size.x - 100.0, y + 12.5), "%d cpus" % row["cpus"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(DIM, DIM.a * alpha))


## A job's state as a glyph: a ring while it is pending, a filled dot while it runs.
func _state_glyph(centre: Vector2, pending: bool, color: Color, alpha: float) -> void:
	if pending:
		draw_arc(centre, 3.5, 0.0, TAU, 16, Color(color, alpha), 1.5, true)
	else:
		draw_circle(centre, 3.5, Color(color, alpha))


## Where a job row's parts start (pixels from the rows' left) and how wide its name may be: the
## fixed parts (the wait bar and its age, the reason, the cpu and memory bars, the node) stand
## at the right, and the name has all the rest, so a long name shows whole wherever it fits.
static func columns(width: float) -> Dictionary:
	var name_at := 22.0
	var fixed := BAR + 34.0 + 46.0 + 2.0 * (ASK_BAR + 30.0) + 70.0
	var bar_at := maxf(name_at + 160.0, width - 8.0 - fixed)
	return {"name": name_at, "name_width": bar_at - name_at - 8.0, "bar": bar_at, "age": bar_at + BAR + 4.0, "reason": bar_at + BAR + 34.0, "cpus": bar_at + BAR + 80.0,
		"memory": bar_at + BAR + 80.0 + ASK_BAR + 30.0, "node": bar_at + BAR + 80.0 + 2.0 * (ASK_BAR + 30.0)}


## A job's name as its row shows it: what it builds, without the scheduler's prefix, the store
## hash and the `.drv` (Fleet.short_name); the card has the name as the scheduler holds it.
static func shown_name(name: String) -> String:
	var short := Fleet.short_name(name)
	return short if short else name


## A job's name for a column `width` wide: whole when it fits, else cut by its middle (the start
## and the end stay); the card has it whole.
static func name_in(name: String, width: float, font: Font, font_size: int) -> String:
	if font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return name
	var glyph := maxf(font.get_string_size("M", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, 1.0)
	return LabelPool.brief(name, maxi(int(width / glyph), 8))


## A job's row: a stripe in its partition's colour, its state's glyph, its name (whole where it
## fits), a bar for how long it has waited or run with the age, why it is pending as a chip in
## the reason's colour, the cpus and the memory it asks for as bars with their numbers, its node.
func _draw_job(job: Fleet.Job, y: float, alpha: float, longest_wait: float, longest_run: float, font: Font) -> void:
	var left := _rows_rect.position.x
	var at := columns(_rows_rect.size.x)
	var pending := job.state == "pending"
	var pool := _color_of(job.partition)
	var color := SlurmQueue.wait_color(job.wait_s) if pending else pool
	if job.id == cursor:
		draw_rect(Rect2(left, y + 1.0, _rows_rect.size.x - 8.0, ROW - 2.0), Color(ACCENT, 0.14 * alpha))
		draw_rect(Rect2(left, y + 1.0, _rows_rect.size.x - 8.0, ROW - 2.0), Color(ACCENT, 0.6 * alpha), false, 1.0)
	draw_rect(Rect2(left, y + 2.0, 3.0, ROW - 4.0), Color(pool, 0.9 * alpha))
	_state_glyph(Vector2(left + 12.0, y + ROW / 2.0), pending, color, alpha)
	draw_string(font, Vector2(left + at["name"], y + 12.5), name_in(shown_name(job.name), at["name_width"], font, 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(TEXT, alpha))
	var bar := Rect2(left + at["bar"], y + 5.0, BAR, ROW - 10.0)
	draw_rect(bar, Color(1, 1, 1, 0.07 * alpha))
	draw_rect(Rect2(bar.position, Vector2(BAR * SlurmQueue.bar_of(job, longest_wait, longest_run), bar.size.y)), Color(color, 0.85 * alpha))
	draw_string(font, Vector2(left + at["age"], y + 12.5), SlurmQueue.age_text(job.wait_s if pending else job.elapsed_s), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color, alpha))
	if pending and job.reason:
		var chip := SlurmQueue.reason_chip(job.reason)
		var tone := reason_color(job.reason)
		var chip_rect := Rect2(left + at["reason"], y + 3.0, font.get_string_size(chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 6.0, ROW - 6.0)
		draw_rect(chip_rect, Color(tone, 0.2 * alpha))
		draw_string(font, chip_rect.position + Vector2(3.0, 9.0), chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(tone, alpha))
	for part in [["cpus", float(job.cpus) / CPUS_FULL, str(job.cpus) if job.cpus > 0 else "", Color("7fe7ff")], ["memory", float(job.mem_mb) / MEMORY_FULL, SlurmQueue.memory_text(job.mem_mb), Color("c8a2ff")]]:
		var x: float = left + float(at[part[0]])
		draw_rect(Rect2(x, y + 6.0, ASK_BAR, ROW - 12.0), Color(1, 1, 1, 0.07 * alpha))
		draw_rect(Rect2(x, y + 6.0, ASK_BAR * clampf(sqrt(float(part[1])), 0.0, 1.0), ROW - 12.0), Color(part[3], 0.85 * alpha))
		draw_string(font, Vector2(x + ASK_BAR + 3.0, y + 12.5), str(part[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(DIM, DIM.a * alpha))
	if job.node:
		draw_string(font, Vector2(left + at["node"], y + 12.5), job.node, HORIZONTAL_ALIGNMENT_LEFT, _rows_rect.size.x - at["node"] - 10.0, 9, Color(pool, 0.9 * alpha))


## Where the card of the row at `row_y` stands: right of the panel when the screen has the room,
## else left of it, level with its row; else inside the panel's right edge under its row.
static func card_place(row_y: float, card: Vector2, panel: Rect2, screen: Vector2) -> Rect2:
	var x := panel.end.x + 6.0
	if x + card.x > screen.x - 4.0:
		x = panel.position.x - card.x - 6.0
	var y := clampf(panel.position.y + row_y - 8.0, 4.0, maxf(screen.y - card.y - 4.0, 4.0))
	if x < 4.0:
		# no room beside the panel: inside its right edge, under its row (over it when the screen
		# ends first), so the chosen row itself stays in sight
		x = panel.end.x - card.x - 12.0
		y = panel.position.y + row_y + ROW + 2.0
		if y + card.y > screen.y - 4.0:
			y = panel.position.y + row_y - card.y - 2.0
		y = maxf(y, 4.0)
	return Rect2(Vector2(x, y), card)


func _draw_card(font: Font) -> void:
	var job: Fleet.Job = null
	var line := -1
	for index in _listing.size():
		if not _listing[index]["heading"] and _listing[index]["job"].id == cursor:
			job = _listing[index]["job"]
			line = index
	if job == null:
		return
	var lines := SlurmQueue.card(job)
	var names := TextWrap.wrap(job.name, CARD_WIDTH - 2.0 * PAD, 0, func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var card := Vector2(CARD_WIDTH, PAD * 2.0 + names.size() * 14.0 + 6.0 + lines.size() * 13.0)
	var place := card_place(_rows_rect.position.y + line * ROW - slide.scroll, card, Rect2(position, size), get_viewport_rect().size)
	var rect := Rect2(place.position - position, card)
	draw_rect(rect, Color(0.03, 0.05, 0.09, 0.98))
	draw_rect(rect, Color(ACCENT, 0.7), false, 1.0)
	var y := rect.position.y + PAD + 9.0
	for name in names:
		draw_string(font, Vector2(rect.position.x + PAD, y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
		y += 14.0
	y += 6.0
	for entry in lines:
		draw_string(font, Vector2(rect.position.x + PAD, y), entry["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
		draw_string(font, Vector2(rect.position.x + PAD + 62.0, y), entry["value"], HORIZONTAL_ALIGNMENT_LEFT, CARD_WIDTH - 2.0 * PAD - 62.0, 9, TEXT)
		y += 13.0

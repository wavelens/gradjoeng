# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetPanel
extends Control
## Band along the bottom: a strip, and under it (the details) one tile per fleet host, a row per
## architecture (wrapping onto more rows once the tiles would get narrower than TILE_MIN_WIDTH,
## so every host keeps a readable name). A tile is the flat twin of the host's moon in the view:
## the same activity ring (the moon's own shares, arcs clockwise from the top in the ring's order
## and colours, two-pixel seams, drawn at the palette's strength on the 2D canvas, which no
## tonemapper touches), inside it the thin ring in the pool's colour and the moon itself as a
## disc in the pool's colour, lit as the moon is lit, its terminator at the moon's phase, dark
## when drained and cracked when down, the burst of a state change or a landed substitution
## washing over the ring, a mote per running job, the name beneath and the landed count at the
## corner. Hovering a tile is hovering the moon (its links light, its ring carries its labels, the
## tooltip lists its arcs), a click selects the host as a click on its moon does, the selected
## tile wears the moons' selection marker and a tile at the far end of a lit link its mark. The
## strip carries a badge per pool, the fleet's ring unrolled into a bar (the hosts' shares summed
## over their CPUs), the running and pending jobs, the start/finish meter with a sparkline, the
## ring's legend when the window has room, and a heartbeat dot for the feed.

signal host_selected(name: String)
## The strip's toggle was clicked: the band moves on as `b` would (details, then the strip again).
signal cycle_requested
## A click on the header's queue strip: the owner opens the queue inspector.
signal queue_requested

const MARGIN := Vector2(14, 8)
const HEADER := 20.0
const ROW_LABEL := 52.0
## A tile: the moon's sprite fills its height, the ring's outer edge a pixel inside.
const TILE := Vector2(44, 38)
## The narrowest tile that still carries its host's name; below it (down to TILE_FLOOR, when the
## rows would pass MAX_ROWS otherwise) the name is read by hovering.
const TILE_MIN_WIDTH := 40.0
const TILE_FLOOR := 20.0
const MAX_ROWS := 3
const GAP := 5.0
## The fastest a tile moves or grows while the band re-lays itself (pixels per second).
const TILE_SPEED := 900.0
const NAME_SIZE := 9
const ROW_HEIGHT := TILE.y + NAME_SIZE + 8.0
const PUCK := 3.5
const BADGE := 8.0
const STALE_AFTER := 3.0
const BLINK := 0.6
const SPARK := Vector2(60, 10)
## A partition's depth chart on the header's queue strip.
const QUEUE_CHART := Vector2(44, 11)
## The strip's bar: the fleet's ring unrolled, left to right as the ring runs clockwise.
const BAR_SIZE := Vector2(96, 7)
const TITLE := "SLURM FLEET"
const BACKDROP := Color(0, 0, 0, 0.55)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)
const STALE := Color("ff5d5d")
## The feed's own staleness: a calm tone, not the red of a feed that answers nothing.
const CALM := Color(0.95, 0.85, 0.6, 0.85)
const TOOLTIP := Color(0.05, 0.05, 0.1, 0.92)
const TOOLTIP_SIZE := 10
## The ring as the ring shader draws it, in shares of the sprite's radius: the moon's disc, the
## thin pool ring, the activity band, the motes' orbit and the mark of a lit link (the view's
## 1.15 of the ring); the seam between two arcs in screen pixels (the shader's SEAM_PIXELS) and
## the share of the arc's colour the seam keeps (the shader's floor).
const DISC := 0.5
const POOL_RING := Vector2(0.56, 0.605)
const BAND := Vector2(0.70, 0.95)
const MOTES_AT := 0.85
const MARK_AT := 1.15
const SEAM_PIXELS := 2.0
const SEAM_FLOOR := 0.35
## The moon shader's dark soil (a drained host) and the crack's red (a down host).
const DARK_SOIL := Color(0.05, 0.05, 0.07)
const CRACK := Color(0.9, 0.18, 0.22)
## A ring label's pill (RingLabelOverlay's) and its padding.
const PILL_PAD := Vector2(5.0, 2.0)
## Rows a list in a tooltip shows before its "+N more" tail, the rows a whole tooltip may have, and
## the columns a single row may run before it wraps: a hover is a bounded panel, never one long line.
const LIST_ROWS := 12
const TOOLTIP_ROWS := 20
const WRAP_COLUMNS := 56

var _fleet := Fleet.new()
var _activity := FleetActivity.new()
var _interval := 5.0
var _outage := 0.0
var _tiles: Array[Dictionary] = []
## Where each host's tile is drawn now (eased to its slot), the hosts drawn this frame, and the
## seconds since the last frame.
var _eased := {}
var _seen := {}
var _delta := 0.016
## Fitted tile names by name and width (_name_text).
var _names := {}
const NAME_CACHE := 1024
var _pucks: Array[Dictionary] = []
var _tooltip: Array[Dictionary] = []
var _tooltip_at := Vector2.ZERO
## Whether the host tiles show under the strip; by default the band is the one-line strip alone.
var details := false
var _toggle_rect := Rect2()
## The queue's history (the owner's, SlurmQueue) and where the header's queue strip is.
var queue: SlurmQueue = null
var _queue_rect := Rect2()
## The system's merge queues (their colours); the header shows a glyph per queue.
var merge_queues: MergeQueues = null
var _strip_rect := Rect2()
## The moons the tiles twin (the owner sets them each frame): a tile reads its host's moon for the
## ring's shares, its light, its burst, its phase and its landed count, and the moons' selection;
## without them a tile derives what it can from the host alone.
var moons: FleetMoons = null
## The activity links and the world (the owner sets them): the tiles at the far end of a lit link
## wear its mark, and a hovered tile's tooltip lists the evaluations the host builds for.
var links: BuildLinks = null
var world: World = null
## Whether the view is flat (the tree): the tiles mute their colours as the bodies do.
var flat := false
## The host whose tile is under the pointer ("" when none): the moon's hover, for the owner.
var _hover := ""
## The ring labels of the hovered tile (RingLabels: the same arcs, texts and placing as the
## moons' labels), fading with the hover.
var _labels := RingLabels.new()
## Seconds between two drawings of the strip while nothing on it moves (Refresh).
const STRIP_REFRESH := 0.1
var _refresh := Refresh.new()


func _init(interval: float) -> void:
	_interval = interval


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_fleet(fleet: Fleet) -> void:
	_fleet = fleet
	_fleet.received = ApiSource.now()
	_activity.observe(fleet, _fleet.received)
	queue_redraw()


## Seconds the feed has failed to answer; 0 clears it.
func show_outage(seconds: float) -> void:
	_outage = seconds


func fleet() -> Fleet:
	return _fleet


func activity() -> FleetActivity:
	return _activity


## Band height in pixels; the HUD lifts its bottom feeds by this much. The strip alone until the
## details are open; then a row per architecture, more where its tiles wrap.
func height() -> float:
	return height_for(rows_of(_fleet, _width()) if details else 0)


func _width() -> float:
	return get_viewport_rect().size.x if is_inside_tree() else 1152.0


## The strip's badges: one per pool present, in the band's row order, {pool, count, color}, the
## colour the pool's ring colour (the moons' when they are known).
static func pool_badges(fleet: Fleet, moons: FleetMoons = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var groups := fleet.groups()
	for index in groups.size():
		var pool := FleetMoons.pool_label(groups[index]["arch"])
		result.append({"pool": pool, "count": groups[index]["hosts"].size(), "color": pool_color_of(pool, index, moons)})
	return result


## A pool's colour: the moons' for the pool when they know it, else by its place among the rows.
static func pool_color_of(pool: String, index: int, moons: FleetMoons = null) -> Color:
	if moons != null and moons.pools.has(pool):
		return FleetMoons.pool_color(pool, moons.pools.find(pool))
	return FleetMoons.pool_color(pool, index)


static func meter_short(started: int, finished: int) -> String:
	return "+%d −%d" % [started, finished]


## The strip's toggle names the key and what it does next: the host tiles, then hiding the band.
static func toggle_text(open: bool) -> String:
	return "▾ b strip" if open else "▸ b details"


## Whether the feed is answering on time with something to show (then the strip shows the dot alone).
func healthy(now: float) -> bool:
	return _outage <= 0.0 and _fleet.error.is_empty() and not _fleet.stale and not stale() and now - _fleet.received >= 0.0


## The strip's hover: the counts in words, the fleet's ring as its arcs with their shares (a
## swatch each), the meter, the feed's age.
func strip_tooltip(now: float) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": _fleet.summary(), "dim": false}]
	for arc in FleetMoons.activity_legend(fleet_shares(_fleet, moons)):
		lines.append({"text": "%s %d%%" % [arc["word"], roundi(arc["share"] * 100.0)], "dim": false, "color": arc["color"]})
	lines.append({"text": meter_text(_activity.started_per_minute(now), _activity.finished_per_minute(now), _fleet.running_jobs().size()), "dim": true})
	lines.append({"text": age_text(), "dim": true})
	return lines


static func height_for(rows: int) -> float:
	return MARGIN.y * 2.0 + HEADER + rows * ROW_HEIGHT


static func tile_width(available: float, columns: int) -> float:
	if columns < 1:
		return TILE.x
	return clampf((available + GAP) / columns - GAP, TILE_FLOOR, TILE.x)


## The tiles per row for `count` hosts in `available` pixels: all on one row while each keeps
## TILE_MIN_WIDTH, else as many rows as that takes, the hosts spread evenly over them; past
## MAX_ROWS the tiles narrow (to TILE_FLOOR at the least, nameless) so the band keeps its height
## and the view its room.
static func columns_for(available: float, count: int) -> int:
	if count < 1:
		return 0
	var most := maxi(1, floori((available + GAP) / (TILE_MIN_WIDTH + GAP)))
	if count <= most:
		return count
	var rows := ceili(float(count) / most)
	if rows > MAX_ROWS:
		var tight := maxi(1, floori((available + GAP) / (TILE_FLOOR + GAP)))
		rows = maxi(MAX_ROWS, ceili(float(count) / tight))
	return ceili(float(count) / rows)


static func rows_for(available: float, count: int) -> int:
	var columns := columns_for(available, count)
	return ceili(float(count) / columns) if columns > 0 else 0


## The rows every architecture's tiles take together in a band `width` wide.
static func rows_of(fleet: Fleet, width: float) -> int:
	var rows := 0
	for group in fleet.groups():
		rows += maxi(1, rows_for(width - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
	return rows


## The legend of the activity rings: a swatch and a word per state in the ring's order (down and
## failed share a colour, so one swatch).
static func legend() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for state in FleetMoons.ACTIVITY_ORDER:
		if state == "failed":
			continue
		result.append({"state": state, "word": state, "color": FleetMoons.ACTIVITY_COLORS[state]})
	return result


## The ring's arcs for a host's shares, as the ring shader draws them from their bytes
## (FleetMoons.pack_activity): [{state, from, to, color}] in the ring's order, `from` and `to`
## as turns clockwise from the top (0..1), the colours the ring's; shares that quantise to
## nothing give one idle arc, as the shader draws one.
static func ring_arcs(shares: PackedFloat32Array) -> Array[Dictionary]:
	var states := FleetMoons.ACTIVITY_ORDER
	var bytes := FleetMoons.pack_activity(shares, 0.0)
	var total := 0
	for index in states.size():
		total += bytes[index]
	var result: Array[Dictionary] = []
	if total <= 0:
		result.append({"state": "idle", "from": 0.0, "to": 1.0, "color": FleetMoons.ACTIVITY_COLORS["idle"]})
		return result
	var cumulative := 0
	for index in states.size():
		if bytes[index] <= 0:
			continue
		var state: String = states[index]
		result.append({"state": state, "from": float(cumulative) / total, "to": float(cumulative + bytes[index]) / total, "color": FleetMoons.ACTIVITY_COLORS[state]})
		cumulative += bytes[index]
	return result


## What a tile shows of its host: read from the host's moon when the view has one (the object the
## ring shader's row is packed from, so the tile's arcs are the moon's), and derived from the
## host as the moon would derive them otherwise: {shares, lit, flash, landed, phase, dark, cracked}.
static func tile_facts(host: Fleet.Host, jobs: Array, moon: FleetMoons.Moon = null) -> Dictionary:
	if moon != null:
		return {"shares": moon.shares, "lit": moon.lit, "flash": moon.flash, "landed": moon.landed, "phase": moon.phase, "dark": moon.dark, "cracked": moon.cracked}
	var building := host.building_kind == "live" and not host.building.is_empty()
	return {"shares": FleetMoons.activity_shares(host, jobs), "lit": 1.0 if building or not jobs.is_empty() else FleetMoons.IDLE_LIT,
		"flash": 0.0, "landed": 0, "phase": FleetMoons.phase_of(host), "dark": host.state == "drain", "cracked": host.state == "down"}


## The host's moon (null without the moons, or before the moon exists).
func moon_of(host: Fleet.Host) -> FleetMoons.Moon:
	return moons.moons.get(host.name) if moons != null else null


## A tile's colour: its moon's pool colour, else the pool's by its row.
func tile_color(host: Fleet.Host) -> Color:
	var moon := moon_of(host)
	if moon != null:
		return moons.color_of(moon)
	var pool := FleetMoons.pool_label(host.arch)
	var groups := _fleet.groups()
	for index in groups.size():
		if FleetMoons.pool_label(groups[index]["arch"]) == pool:
			return pool_color_of(pool, index, moons)
	return pool_color_of(pool, 0, moons)


## The fleet's ring: every host's shares (its moon's, else derived from the host) summed over its
## CPUs (a host without a count weighs one), normalised to 1; empty without a host.
static func fleet_shares(fleet: Fleet, moons: FleetMoons = null) -> PackedFloat32Array:
	var sum := PackedFloat32Array()
	sum.resize(FleetMoons.ACTIVITY_ORDER.size())
	sum.fill(0.0)
	var weights := 0.0
	for host in fleet.hosts:
		var moon: FleetMoons.Moon = moons.moons.get(host.name) if moons != null else null
		var shares: PackedFloat32Array = moon.shares if moon != null and not moon.shares.is_empty() else FleetMoons.activity_shares(host, fleet.jobs_on(host))
		var weight := float(maxi(host.cpus_total, 1))
		for index in mini(shares.size(), sum.size()):
			sum[index] += shares[index] * weight
		weights += weight
	if weights <= 0.0:
		return PackedFloat32Array()
	for index in sum.size():
		sum[index] /= weights
	return sum


## The lit part of a disc of radius `r` at `phase` (0 dark, 1 full), around the origin: the moon
## shader's terminator (`sqrt(1 - y²) · cos(phase · π)`, a sphere lit from the right) from the
## top down, then the right limb back up; empty while nothing is lit.
static func terminator_polygon(phase: float, r: float, steps: int = 12) -> PackedVector2Array:
	var points := PackedVector2Array()
	if phase <= 0.001:
		return points
	var k := cos(clampf(phase, 0.0, 1.0) * PI)
	for step in steps + 1:
		var y := -1.0 + 2.0 * step / steps
		points.append(Vector2(sqrt(maxf(1.0 - y * y, 0.0)) * k, y) * r)
	for step in steps + 1:
		var y := 1.0 - 2.0 * step / steps
		points.append(Vector2(sqrt(maxf(1.0 - y * y, 0.0)), y) * r)
	return points


static func fit_text(text: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var kept := text
	while kept.length() > 1 and font.get_string_size(kept + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		kept = kept.left(kept.length() - 1)
	return kept + "…"


static func meter_text(started: int, finished: int, running: int) -> String:
	return "+%d/-%d per min · %d running" % [started, finished, running]


## Points of a sparkline over the trail, left to right, scaled into a box of the given size.
static func sparkline(trail: PackedInt32Array, size: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	if trail.size() < 2:
		return points
	var top := 1
	for value in trail:
		top = maxi(top, value)
	for index in trail.size():
		points.append(Vector2(size.x * index / (trail.size() - 1), size.y - size.y * trail[index] / top))
	return points


func stale() -> bool:
	return _fleet.received == 0.0 or ApiSource.now() - _fleet.received > STALE_AFTER * _interval


func age_text() -> String:
	if _outage > 0.0:
		return "reconnecting %ds" % int(_outage)
	if _fleet.received == 0.0:
		return "waiting for feed"
	var age := int(ApiSource.now() - _fleet.received)
	return "stale %ds" % age if stale() else "polled %ds ago" % age


## The status at the header's right: the feed's age, or `reconnecting` while it answers nothing,
## `feed error` while it answers with nothing to show, `fleet stale Ns` (calm) while the feed itself
## says its snapshot is old, `stale` while its answers stop coming.
func status_line(now: float) -> Dictionary:
	var status := age_text()
	var color := DIM
	var dot := TelemetryPanel.NOMINAL
	if _outage > 0.0:
		color = STALE
		dot = TelemetryPanel.DEGRADED
	elif _fleet.error:
		status = "feed error: " + _fleet.error.left(60)
		color = STALE
		dot = TelemetryPanel.DEGRADED
	elif _fleet.stale:
		status = FleetHealth.marker(_fleet)
		color = CALM
		dot = DIM
	elif stale():
		color = STALE
		dot = DIM
	elif now - _fleet.received < BLINK and not Calm.on:
		dot = Color.WHITE.lerp(TelemetryPanel.NOMINAL, (now - _fleet.received) / BLINK)
	return {"text": status, "color": color, "dot": dot}


func _process(delta: float) -> void:
	if not visible:
		return
	var mouse := get_viewport().get_mouse_position()
	_hover = host_at(mouse) if not _toggle_rect.has_point(mouse) else ""
	_labels.focus(focused(), delta)
	_delta = delta
	var tooltip := _tooltip_under(mouse)
	if tooltip != _tooltip:
		_tooltip = tooltip
		_tooltip_at = mouse
	if _refresh.due(_strip_key(), Time.get_ticks_msec() / 1000.0, STRIP_REFRESH, _moving(ApiSource.now())):
		queue_redraw()


## What the strip alone is drawn from, as far as it is cheap to tell: the fleet and when it came,
## the window, the band's height, the view's mode and the trouble's seconds. The rest (the
## meter, the charts, the ring's bar easing with the moons) is caught STRIP_REFRESH apart.
func _strip_key() -> Array:
	return [_fleet.get_instance_id(), _fleet.received, get_viewport_rect().size, flat, details, int(_outage), queue.get_instance_id() if queue else 0, moons.get_instance_id() if moons else 0]


## Whether something on the band moves by itself or under the pointer, so that it is drawn in
## every frame: the tiles while they show (their pucks pulse, their glows ease, the ring labels
## fade), a tooltip, the pointer over the strip, and the heartbeat's blink after a poll.
func _moving(now: float) -> bool:
	if details or not _tooltip.is_empty() or _hover != "":
		return true
	if _strip_rect.has_point(get_viewport().get_mouse_position()):
		return true
	return now - _fleet.received < BLINK and not Calm.on


## The host whose tile is under the pointer ("" when none, or while the tiles are hidden): the
## owner makes it the hovered moon, so its links light and its ring carries its labels.
func hovered_host() -> String:
	return _hover


## The tiles whose rings carry their labels: the hovered one (a tile is a few pixels across, so
## the pills of a selected tile's arcs would cover its neighbours for as long as it stays
## selected; the selected tile wears the marker instead, and its moon in the view carries the
## labels).
func focused() -> Array:
	return [_hover] if _hover else []


## Tooltip lines of a job puck: the job, then what it builds when the feed knows, or else what it
## does, every list one item per row.
static func job_tooltip(job: Fleet.Job) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s · %s%s" % [Fleet.short_name(job.name), job.node, Fleet.elapsed_text(job.elapsed_s), " · " + job.user if job.user else ""], "dim": false}]
	if job.building_kind != "live" and job.activity:
		lines.append_array(activity_lines(job.activity, job.activity_kind))
	if job.building_kind == "":
		return bounded(lines)
	if job.building.is_empty():
		if not job.activity:
			lines.append({"text": "no build running" + (" · log %s" % size_text(job.log_bytes) if job.log_bytes > 0 else ""), "dim": true})
		return bounded(lines)
	lines.append_array(build_lines(job.building, job.building_more, "building now:" if job.building_kind == "live" else "last started:"))
	return bounded(lines)


static func build_lines(names: PackedStringArray, more: int, heading: String) -> Array[Dictionary]:
	return list_lines(heading, names, more)


## A heading row, then one row per item up to LIST_ROWS, then "+N more" for the rest (the items
## folded here plus `more`, the ones the feed already left out).
static func list_lines(heading: String, items: PackedStringArray, more: int = 0) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": heading, "dim": true}]
	var shown := mini(items.size(), LIST_ROWS)
	for index in shown:
		lines.append({"text": items[index], "dim": false})
	var rest := items.size() - shown + more
	if rest > 0:
		lines.append({"text": "+%d more" % rest, "dim": true})
	return lines


## The feed's activity line as rows: `copying in: a, b, c (+8) · 2 derivations` becomes the heading,
## one item per row, `+8 more` and the suffix as its own dim row. A text without items (`waiting for
## its output · …`, an error) stays one row, wrapped when long.
static func activity_lines(activity: String, kind: String = "") -> Array[Dictionary]:
	var colon := activity.find(": ")
	if kind == "error" or colon < 0:
		return wrapped([{"text": activity, "dim": false}])
	var heading := activity.substr(0, colon + 1)
	var rest := activity.substr(colon + 2)
	var suffix := ""
	var dot := rest.find(" · ")
	if dot >= 0:
		suffix = rest.substr(dot + 3)
		rest = rest.substr(0, dot)
	var more := 0
	var folded := RegEx.create_from_string("\\s*\\(\\+(\\d+)\\)$").search(rest)
	if folded:
		more = int(folded.get_string(1))
		rest = rest.substr(0, folded.get_start())
	var items := PackedStringArray()
	for item in rest.split(", ", false):
		items.append(item.strip_edges())
	var lines := list_lines(heading, items, more)
	if suffix:
		lines.append({"text": suffix, "dim": true})
	return lines


## Rows longer than WRAP_COLUMNS break at spaces into several rows of the same tone.
static func wrapped(lines: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for line in lines:
		var text: String = line["text"]
		while text.length() > WRAP_COLUMNS:
			var cut := text.rfind(" ", WRAP_COLUMNS)
			if cut <= 0:
				cut = WRAP_COLUMNS
			result.append({"text": text.substr(0, cut).strip_edges(), "dim": line["dim"]})
			text = text.substr(cut).strip_edges()
		result.append({"text": text, "dim": line["dim"]})
	return result


## At most TOOLTIP_ROWS rows: the tail folds into one "+N more" row.
static func bounded(lines: Array[Dictionary]) -> Array[Dictionary]:
	if lines.size() <= TOOLTIP_ROWS:
		return lines
	var kept := lines.slice(0, TOOLTIP_ROWS - 1)
	kept.append({"text": "+%d more" % (lines.size() - kept.size()), "dim": true})
	return kept


## The room the swatches of a tooltip's lines take (0 without one).
static func swatch_width(lines: Array[Dictionary]) -> float:
	for line in lines:
		if line.has("color"):
			return BADGE + 5.0
	return 0.0


static func size_text(bytes: int) -> String:
	if bytes < 1000:
		return "%d B" % bytes
	if bytes < 1000000:
		return "%d kB" % (bytes / 1000)
	return "%.1f MB" % (bytes / 1000000.0)


func _tooltip_under(mouse: Vector2) -> Array[Dictionary]:
	if _strip_rect.has_point(mouse) and not _toggle_rect.has_point(mouse) and not _fleet.hosts.is_empty():
		return strip_tooltip(ApiSource.now())
	for puck in _pucks:
		if mouse.distance_to(puck["center"]) <= PUCK + 3.0:
			return job_tooltip(puck["job"])
	for tile in _tiles:
		if tile["rect"].has_point(mouse):
			var host: Fleet.Host = tile["host"]
			var jobs := _fleet.jobs_on(host)
			var lines := host_tooltip(host, jobs.size(), tile_facts(host, jobs, moon_of(host))["shares"])
			if links != null and world != null:
				for line in Celestials.link_facts(world, links, "moon", host.name):
					lines.append({"text": line, "dim": false, "color": Palette.state("building")})
			return lines
	return []


## Tooltip lines of a host tile: the host, its ring's arcs (a swatch, the state and its share
## each, `ring` the shares when given), what it does when nothing builds, then what it builds or
## built last.
static func host_tooltip(host: Fleet.Host, jobs: int, ring: PackedFloat32Array = PackedFloat32Array()) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s · %d/%d cpus · %d jobs" % [host.name, host.state, host.cpus_alloc, host.cpus_total, jobs], "dim": false}]
	for arc in FleetMoons.activity_legend(ring):
		lines.append({"text": "%s %d%%" % [arc["word"], roundi(arc["share"] * 100.0)], "dim": false, "color": arc["color"]})
	if host.building_kind != "live" and host.activity:
		lines.append_array(activity_lines(host.activity, host.activity_kind))
	if host.building.is_empty():
		return bounded(lines)
	lines.append_array(build_lines(host.building, host.building_more, "building now:" if host.building_kind == "live" else "built last:"))
	return bounded(lines)


func _draw() -> void:
	_tiles.clear()
	for name in _eased.keys():
		if not _seen.has(name):
			_eased.erase(name)
	_seen.clear()
	_pucks.clear()
	var now := ApiSource.now()
	var size := get_viewport_rect().size
	var top := size.y - height()
	draw_rect(Rect2(0, top, size.x, height()), BACKDROP)
	_draw_header(top, size.x, now)
	if details:
		var y := top + MARGIN.y + HEADER
		for group in _fleet.groups():
			_draw_row(group, y, size.x, now)
			y += ROW_HEIGHT * maxi(1, rows_for(size.x - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
		_draw_ring_labels(size)
	if _tooltip:
		_draw_tooltip()


## The strip: the title, a badge per pool (a disc in the pool's colour and its host count), the
## fleet's ring as a bar, the running jobs as a puck and the pending ones as a hollow dot with
## their counts, the jobs started and finished per minute with the sparkline of the running
## count; at the right the details toggle and the heartbeat dot, with the feed's trouble in words
## only while there is some. A fleet without a node says so in words.
func _draw_header(top: float, width: float, now: float) -> void:
	var baseline := top + MARGIN.y + 11.0
	_strip_rect = Rect2(0.0, top, width, MARGIN.y + HEADER)
	var title := TITLE + (" // " + _fleet.label.to_upper() if _fleet.label else "")
	draw_string(Hud.sans(true), Vector2(MARGIN.x, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(DetectionOverlay.ACCENT, 0.95))
	var x := MARGIN.x + Hud.sans(true).get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	if _fleet.hosts.is_empty():
		draw_string(Hud.monospace(), Vector2(x, baseline), _fleet.summary(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
		x += Hud.monospace().get_string_size(_fleet.summary(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 18.0
	else:
		x = _draw_badges(x, baseline)
	var meter := meter_short(_activity.started_per_minute(now), _activity.finished_per_minute(now))
	draw_string(Hud.monospace(), Vector2(x, baseline), meter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Palette.PROGRESS)
	x += Hud.monospace().get_string_size(meter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0
	var points := sparkline(_activity.trail, SPARK)
	if points.size() >= 2:
		var origin := Vector2(x, baseline - SPARK.y)
		for index in points.size():
			points[index] += origin
		draw_polyline(points, Color(Palette.PROGRESS, 0.8), 1.0, true)
	x = _draw_queue(x + SPARK.x + 14.0, top, baseline) - SPARK.x
	var right := width - MARGIN.x
	var toggle := toggle_text(details)
	var toggle_width := Hud.monospace().get_string_size(toggle, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_toggle_rect = Rect2(right - toggle_width - 6.0, top + MARGIN.y - 2.0, toggle_width + 12.0, HEADER)
	draw_string(Hud.monospace(), Vector2(right - toggle_width, baseline), toggle, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(DetectionOverlay.ACCENT, 0.9))
	right -= toggle_width + 22.0
	var line := status_line(now)
	var dot: Color = line["dot"]
	draw_circle(Vector2(right - 4.0, baseline - 4.0), 3.0 + (1.5 if now - _fleet.received < BLINK and not stale() and not Calm.on else 0.0), dot)
	if not healthy(now):
		draw_string(Hud.monospace(), Vector2(right - 14.0 - 500.0, baseline), line["text"], HORIZONTAL_ALIGNMENT_RIGHT, 500.0, 10, line["color"])
	elif details:
		_draw_legend(x + SPARK.x + 24.0, right - 14.0, baseline)


## The queue at a glance, from `x` on the header's line: per partition a small chart of its
## depth over the last minutes (running in the pool's colour under pending in the wait's), how
## many wait now and, when any does, how long the oldest has (`▲12m`, turning red with the wait).
## The strip is a button: a click opens the queue inspector. Returns where it ends.
func _draw_queue(x: float, top: float, baseline: float) -> float:
	_queue_rect = Rect2()
	if queue == null or queue.partitions.is_empty():
		return x
	var start := x
	var peak := float(queue.peak())
	var depth := SlurmQueue.depth_of(_fleet.jobs)
	for partition in queue.partitions:
		var color := pool_color_of(partition, queue.partitions.find(partition), moons)
		var oldest := SlurmQueue.oldest_wait(_fleet.jobs, partition)
		var box := Rect2(x, baseline - QUEUE_CHART.y, QUEUE_CHART.x, QUEUE_CHART.y)
		draw_rect(box, Color(1, 1, 1, 0.06))
		for area in QueuePanel.depth_areas(queue.series(partition), peak, box):
			draw_colored_polygon(area["points"], Color(_tint(color) if area["state"] == "running" else SlurmQueue.wait_color(oldest), 0.85))
		x += QUEUE_CHART.x + 4.0
		var waiting: int = depth.get(partition, [0, 0])[0]
		var text := queue_text(waiting, oldest)
		draw_string(Hud.monospace(), Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, SlurmQueue.wait_color(oldest) if waiting > 0 else DIM)
		x += Hud.monospace().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 10.0
	_queue_rect = Rect2(start - 2.0, top + MARGIN.y - 2.0, x - start, HEADER)
	return _draw_merge_legend(x + 6.0, baseline)


## A glyph per merge queue, in its colour: a ring (the wormhole's mouth, filled while the
## wormhole serves that queue) and how many pull requests wait in it.
func _draw_merge_legend(x: float, baseline: float) -> float:
	if merge_queues == null:
		return x
	for queue in _fleet.queues:
		var color: Color = merge_queues.colors.get(queue.repo, DIM)
		var centre := Vector2(x + 5.0, baseline - 4.0)
		draw_arc(centre, 4.5, 0.0, TAU, 20, _tint(color), 1.5, true)
		if merge_queues.serving and merge_queues.serving.repo == queue.repo:
			draw_circle(centre, 3.0, _tint(color))
		var count := str(maxi(queue.total, queue.entries.size()))
		draw_string(Hud.monospace(), Vector2(x + 13.0, baseline), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _tint(color))
		x += 13.0 + Hud.monospace().get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 10.0
	return x


## A partition's waiting jobs on the strip: the count, and the oldest's wait when any waits.
static func queue_text(waiting: int, oldest: float) -> String:
	return "%d ▲%s" % [waiting, SlurmQueue.age_text(oldest)] if waiting > 0 else "0"


## The ring legend between `left` and `right` on the baseline, right-aligned, only when it fits.
func _draw_legend(left: float, right: float, baseline: float) -> void:
	var font := Hud.monospace()
	var entries := legend()
	var width := 0.0
	for entry in entries:
		width += BADGE + 4.0 + font.get_string_size(entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
	if right - left < width:
		return
	var x := right - width
	for entry in entries:
		draw_rect(Rect2(x, baseline - 8.0, BADGE, BADGE), _tint(entry["color"]))
		x += BADGE + 4.0
		draw_string(font, Vector2(x, baseline), entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
		x += font.get_string_size(entry["word"], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0


## The badges from x along the baseline (the pools, the fleet's bar, the jobs); the x after them.
func _draw_badges(x: float, baseline: float) -> float:
	var font := Hud.monospace()
	for badge in pool_badges(_fleet, moons):
		draw_circle(Vector2(x + BADGE * 0.5, baseline - 4.5), BADGE * 0.5, _tint(badge["color"]))
		x += BADGE + 4.0
		var count := str(badge["count"])
		draw_string(font, Vector2(x, baseline), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
		x += font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	_draw_bar(Rect2(x, baseline - 8.5, BAR_SIZE.x, BAR_SIZE.y), ring_arcs(fleet_shares(_fleet, moons)))
	x += BAR_SIZE.x + 12.0
	draw_circle(Vector2(x + PUCK, baseline - 4.5), PUCK, Palette.PROGRESS)
	x += PUCK * 2.0 + 4.0
	var running := str(_fleet.running_jobs().size())
	draw_string(font, Vector2(x, baseline), running, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
	x += font.get_string_size(running, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	var pending := _fleet.pending_jobs()
	if pending > 0:
		draw_arc(Vector2(x + PUCK, baseline - 4.5), PUCK, 0.0, TAU, 24, DIM, 1.0)
		x += PUCK * 2.0 + 4.0
		var waiting := str(pending)
		draw_string(font, Vector2(x, baseline), waiting, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
		x += font.get_string_size(waiting, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10.0
	return x + 8.0


## The fleet's ring unrolled: a segment per arc, left to right in the ring's order, as wide as its
## share, with the ring's seams between neighbours (SEAM_PIXELS of the colour at SEAM_FLOOR).
func _draw_bar(rect: Rect2, arcs: Array[Dictionary]) -> void:
	for index in arcs.size():
		var arc: Dictionary = arcs[index]
		var left: float = rect.position.x + rect.size.x * arc["from"]
		var right: float = rect.position.x + rect.size.x * arc["to"]
		var color := _tint(arc["color"])
		if arcs.size() <= 1:
			draw_rect(Rect2(left, rect.position.y, right - left, rect.size.y), color)
			continue
		draw_rect(Rect2(left, rect.position.y, right - left, rect.size.y), Palette.shade(color, SEAM_FLOOR))
		var inner_left := left + (SEAM_PIXELS * 0.5 if index > 0 else 0.0)
		var inner_right := right - (SEAM_PIXELS * 0.5 if index < arcs.size() - 1 else 0.0)
		if inner_right > inner_left:
			draw_rect(Rect2(inner_left, rect.position.y, inner_right - inner_left, rect.size.y), color)


func _draw_row(group: Dictionary, y: float, width: float, now: float) -> void:
	var hosts: Array = group["hosts"]
	var arch: String = group["arch"]
	draw_string(Hud.monospace(), Vector2(MARGIN.x, y + TILE.y / 2.0 + 4.0), arch if arch else "?", HORIZONTAL_ALIGNMENT_LEFT, ROW_LABEL - 8.0, 10, DIM)
	for tile in row_tiles(hosts, width, y):
		var host: Fleet.Host = tile["host"]
		_eased[host.name] = settle_tile(_eased.get(host.name), tile["rect"], _delta)
		_seen[host.name] = true
		_draw_tile(host, _eased[host.name], now)


## A tile on its way to `slot`: a tile seen for the first time (`from` null) grows in at its slot
## from a point, a known one eases over (Spacing), so a host coming or going never jumps its
## neighbours across the band.
static func settle_tile(from: Variant, slot: Rect2, dt: float) -> Rect2:
	if not from is Rect2:
		return Rect2(slot.get_center(), Vector2.ZERO)
	var at := Vector2(Spacing.step(from.position.x, slot.position.x, dt, TILE_SPEED), Spacing.step(from.position.y, slot.position.y, dt, TILE_SPEED))
	var size := Vector2(Spacing.step(from.size.x, slot.size.x, dt, TILE_SPEED), Spacing.step(from.size.y, slot.size.y, dt, TILE_SPEED))
	return Rect2(at, size)


## The host tiles of a fleet in a band `width` wide whose top edge is at `top`: {rect, host} in the
## band's own (viewport) coordinates, the same rects `_draw` paints, row by row.
static func tiles_of(fleet: Fleet, width: float, top: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var y := top + MARGIN.y + HEADER
	for group in fleet.groups():
		result.append_array(row_tiles(group["hosts"], width, y))
		y += ROW_HEIGHT * maxi(1, rows_for(width - MARGIN.x - ROW_LABEL - MARGIN.x, group["hosts"].size()))
	return result


## An architecture's tiles, a host each, left to right after the row label, wrapping onto the
## next row (ROW_HEIGHT down) once a row holds columns_for() of them.
static func row_tiles(hosts: Array, width: float, y: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var left := MARGIN.x + ROW_LABEL
	var columns := columns_for(width - left - MARGIN.x, hosts.size())
	var tile_w := tile_width(width - left - MARGIN.x, columns)
	for index in hosts.size():
		var row := index / columns if columns > 0 else 0
		var column := index % columns if columns > 0 else 0
		result.append({"rect": Rect2(left + column * (tile_w + GAP), y + row * ROW_HEIGHT, tile_w, TILE.y), "host": hosts[index]})
	return result


## The host whose tile holds `point` ("" when none).
static func host_in(tiles: Array[Dictionary], point: Vector2) -> String:
	for tile in tiles:
		if tile["rect"].has_point(point):
			return tile["host"].name
	return ""


func host_at(point: Vector2) -> String:
	if not details:
		return ""
	var size := get_viewport_rect().size
	return host_in(tiles_of(_fleet, size.x, size.y - height()), point)


## Whether a point lies on the band.
func covers(point: Vector2) -> bool:
	return visible and point.y >= get_viewport_rect().size.y - height()


## A click on the strip's toggle does what `b` does next (the details, then hiding the band); a click
## on a host tile selects it as a click on its moon does: the camera follows the moon and the
## controls take the host.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _toggle_rect.has_point(event.position):
		get_viewport().set_input_as_handled()
		cycle_requested.emit()
		queue_redraw()
		return
	if _queue_rect.has_point(event.position):
		get_viewport().set_input_as_handled()
		queue_requested.emit()
		return
	var name := host_at(event.position)
	if name:
		get_viewport().set_input_as_handled()
		host_selected.emit(name)


## A colour as the view shows it: muted in the flat view (WorldView.tint).
func _tint(color: Color) -> Color:
	return Palette.muted(color) if flat else color


## The ring's sprite radius in a tile: the tile's shorter side, a pixel inside.
static func tile_radius(rect: Rect2) -> float:
	return minf(rect.size.x, rect.size.y) * 0.5 - 1.0


## A host's tile, the moon's twin: the disc, the pool ring, the activity ring, the burst, the
## motes, the mark of a lit link, the selection marker, the landed count and the name.
func _draw_tile(host: Fleet.Host, rect: Rect2, now: float) -> void:
	var jobs := _fleet.jobs_on(host)
	var moon := moon_of(host)
	var facts := tile_facts(host, jobs, moon)
	var color := tile_color(host)
	var dim := FleetHealth.DIM if FleetHealth.old(_fleet) else 1.0
	var alpha: float = (moon.alpha if moon != null else 1.0) * dim
	var centre := rect.get_center()
	var radius := tile_radius(rect)
	var hovered := host.name == _hover
	var selected := moons != null and moons.selected == host.name
	var lit: float = facts["lit"]
	var shade := Palette.shade(color, 0.35 + 0.65 * lit)
	_draw_disc(centre, radius * DISC, shade, color, facts, alpha, now)
	draw_arc(centre, radius * (POOL_RING.x + POOL_RING.y) * 0.5, 0.0, TAU, 32, Color(_tint(color), 0.8 * alpha), maxf(radius * (POOL_RING.y - POOL_RING.x), 1.0), true)
	_draw_ring(centre, radius, ring_arcs(facts["shares"]), alpha)
	var flash: float = facts["flash"] if moon != null else _activity.host_pulse(host.name, now)
	if flash > 0.0:
		draw_arc(centre, radius * 0.75, 0.0, TAU, 48, Color(_tint(color), flash * 0.8 * alpha), radius * 0.5, true)
	var motes := mini(jobs.size(), FleetMoons.MAX_MOTES)
	for index in motes:
		var a := Calm.beat(now) * FleetMoons.MOTE_RATE + index * TAU / motes
		var at := centre + Vector2(cos(a), sin(a)) * radius * MOTES_AT
		draw_circle(at, PUCK * clampf(radius / (TILE.y * 0.5), 0.5, 1.0), Color(Palette.PROGRESS, alpha))
		_pucks.append({"center": at, "job": jobs[index]})
	if links != null and links.marked_nodes().has(host.name):
		draw_arc(centre, radius * MARK_AT, 0.0, TAU, 48, Color(_tint(color), 0.9 * alpha), 1.5, true)
	if selected:
		_draw_marker(centre, radius * DISC, now)
	var font := Hud.monospace()
	if facts["landed"] > 0:
		draw_string(font, Vector2(rect.position.x, rect.position.y + NAME_SIZE), "↓%d" % facts["landed"], HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x, NAME_SIZE, Color(TEXT, 0.85 * alpha))
	if rect.size.x >= TILE_MIN_WIDTH or hovered or selected:
		var label := Color(_tint(color) if lit > FleetMoons.BUSY_LIT else WorldView.LABEL, alpha * (1.0 if hovered or selected else 0.45 + 0.55 * lit))
		draw_string(font, Vector2(rect.position.x, rect.end.y + NAME_SIZE + 3.0), _name_text(host.name, rect.size.x), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, NAME_SIZE, label)
	_tiles.append({"rect": rect, "host": host})


## The moon's disc: the shade of its pool colour, the lit side right of the terminator at its
## phase, nearly black when dark (drained), with a red crack that pulses when cracked (down).
func _draw_disc(centre: Vector2, r: float, shade: Color, color: Color, facts: Dictionary, alpha: float, now: float) -> void:
	var dark: bool = facts["dark"]
	draw_circle(centre, r, Color(_tint(DARK_SOIL if dark else shade), alpha))
	if not dark:
		var polygon := terminator_polygon(facts["phase"], r)
		if polygon.size() >= 3:
			for index in polygon.size():
				polygon[index] += centre
			draw_colored_polygon(polygon, Color(_tint(shade.lerp(color, 0.45)), alpha))
	if facts["cracked"]:
		var crack := PackedVector2Array([centre + Vector2(-0.6, -0.5) * r, centre + Vector2(-0.1, 0.0) * r, centre + Vector2(0.2, -0.2) * r, centre + Vector2(0.6, 0.55) * r])
		draw_polyline(crack, Color(CRACK, (0.6 + 0.4 * sin(Calm.beat(now) * 3.0)) * alpha), 1.5, true)


## The activity ring: each arc at the palette's strength in the band between BAND.x and BAND.y
## of the radius, clockwise from the top; a seam SEAM_PIXELS wide between two arcs where the
## colour drops to SEAM_FLOOR of itself (the shader's seam), none on a ring of one arc.
func _draw_ring(centre: Vector2, radius: float, arcs: Array[Dictionary], alpha: float) -> void:
	var mid := radius * (BAND.x + BAND.y) * 0.5
	var width := maxf(radius * (BAND.y - BAND.x), 1.5)
	var seam := SEAM_PIXELS * 0.5 / maxf(mid, 1.0)
	for arc in arcs:
		var from: float = -PI * 0.5 + arc["from"] * TAU
		var to: float = -PI * 0.5 + arc["to"] * TAU
		var color := Color(_tint(arc["color"]), alpha)
		if arc.get("state", "") == "drain":
			# draining is hatched, as on the moons' rings: dashes along the arc
			var dash := TAU / FleetMoons.HATCH
			var at := from
			while at < to:
				draw_arc(centre, mid, at, minf(at + dash * 0.5, to), 4, color, width, true)
				at += dash
			continue
		if arcs.size() <= 1:
			draw_arc(centre, mid, from, to, 64, color, width, true)
			continue
		var points := maxi(6, ceili((to - from) * mid / 3.0))
		draw_arc(centre, mid, from, to, points, Palette.shade(color, SEAM_FLOOR), width, true)
		if to - seam > from + seam:
			draw_arc(centre, mid, from + seam, to - seam, points, color, width, true)


## The moons' selection marker (EffectsOverlay.selection_shapes, around the moon's radius) on the
## selected tile.
func _draw_marker(centre: Vector2, moon_radius: float, now: float) -> void:
	for shape in EffectsOverlay.selection_shapes(moon_radius, now):
		var color := Color(EffectsOverlay.SELECTION, float(shape["alpha"]))
		match shape["kind"]:
			"glow":
				draw_circle(centre, float(shape["radius"]), color)
			"ring":
				draw_arc(centre, float(shape["radius"]), 0.0, TAU, 64, color, 1.0)
			"arc":
				draw_arc(centre, float(shape["radius"]), float(shape["from"]), float(shape["to"]), 16, color, 2.0)


## The ring labels of the hovered tile, as the moons carry them (RingLabels: a pill per arc with the state's word and its share as a count over the host's
## CPUs, placed around the ring at the arc's midpoint with a leader), kept inside the window.
func _draw_ring_labels(size: Vector2) -> void:
	if not _labels.any():
		return
	var font := Hud.monospace()
	for name in _labels.shown():
		var tile := _tile_named(name)
		if tile.is_empty():
			continue
		var host: Fleet.Host = tile["host"]
		var rect: Rect2 = tile["rect"]
		var radius := tile_radius(rect) * BAND.y
		if not RingLabels.shown_at(radius):
			continue
		var moon := moon_of(host)
		var alpha := _labels.alpha_of(name) * (moon.alpha if moon != null else 1.0)
		if alpha <= 0.0:
			continue
		var arcs := RingLabels.arcs_of(tile_facts(host, _fleet.jobs_on(host), moon)["shares"], host.cpus_total)
		var text_size := RingLabels.text_size(radius)
		var sizes := PackedVector2Array()
		for arc in arcs:
			sizes.append(font.get_string_size(arc["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, text_size) + PILL_PAD * 2.0)
		var centre := rect.get_center()
		var placed := RingLabels.place(arcs, radius, sizes, text_size * RingLabels.GAP)
		for index in arcs.size():
			var pill: Rect2 = placed[index]["rect"]
			pill.position += centre
			pill.position.x = clampf(pill.position.x, 2.0, size.x - pill.size.x - 2.0)
			pill.position.y = clampf(pill.position.y, 2.0, size.y - pill.size.y - 2.0)
			var color: Color = arcs[index]["color"]
			draw_line(centre + placed[index]["anchor"], centre + placed[index]["leader"], Color(color, alpha * 0.9), 1.5, true)
			draw_rect(pill, Color(TOOLTIP, TOOLTIP.a * alpha))
			draw_rect(pill, Color(color, alpha * 0.55), false, 1.0)
			draw_string(font, pill.position + Vector2(PILL_PAD.x, PILL_PAD.y + font.get_ascent(roundi(text_size))), arcs[index]["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(text_size), Color(color, alpha))


func _tile_named(name: String) -> Dictionary:
	for tile in _tiles:
		if tile["host"].name == name:
			return tile
	return {}


## A host's name fitted to its tile, measured once per name and tile width (the band draws every
## tile every frame).
func _name_text(name: String, width: float) -> String:
	var key := "%s|%d" % [name, int(width)]
	if not _names.has(key):
		if _names.size() >= NAME_CACHE:
			_names.clear()
		_names[key] = fit_text(name, Hud.monospace(), NAME_SIZE, width)
	return _names[key]


func _draw_tooltip() -> void:
	var font := Hud.monospace()
	var row := font.get_height(TOOLTIP_SIZE) + 2.0
	var width := 0.0
	for line in _tooltip:
		width = maxf(width, font.get_string_size(line["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, TOOLTIP_SIZE).x)
	var text_size := Vector2(width + swatch_width(_tooltip), row * _tooltip.size())
	var box := Rect2(_tooltip_at + Vector2(12.0, -text_size.y - 18.0), text_size + Vector2(14.0, 8.0))
	box.position.x = minf(box.position.x, get_viewport_rect().size.x - box.size.x - 4.0)
	box.position.y = maxf(box.position.y, 4.0)
	draw_rect(box, TOOLTIP)
	draw_rect(box, Color(DetectionOverlay.ACCENT, 0.6), false, 1.0)
	draw_tooltip_lines(self, font, box, row, _tooltip)


## The lines of a tooltip in its box: a line with a `color` carries a swatch of it before its text.
static func draw_tooltip_lines(canvas: CanvasItem, font: Font, box: Rect2, row: float, lines: Array[Dictionary]) -> void:
	for index in lines.size():
		var line: Dictionary = lines[index]
		var at := box.position + Vector2(7.0, row * (index + 1) - 1.0)
		if line.has("color"):
			canvas.draw_rect(Rect2(at.x, at.y - 8.0, BADGE, BADGE), line["color"])
			at.x += BADGE + 5.0
		canvas.draw_string(font, at, line["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, TOOLTIP_SIZE, DIM if line["dim"] else TEXT)

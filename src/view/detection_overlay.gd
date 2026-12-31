# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DetectionOverlay
extends Control
## Screen-space tracking reticles the camera draws around newly discovered bodies.

const ACCENT := Color("7fe7ff")
const INK := Color(1, 1, 1)
const PANEL := Color(0.03, 0.05, 0.08, 0.55)
const LEADER := Vector2(26, -26)
const PILL_WIDTH := 172.0
const PILL_HEIGHT := 42.0
const STREAMS := 4
const COLUMN_ROWS := 4
const PILL_PADDING := 10.0
const FACT_SIZES: PackedInt32Array = [7, 6]
const FACT_DELAY := 0.15
## The pill is PILL_WIDTH wide unless its name needs more; it grows with the name up to PILL_SHARE
## of the screen's width (never over PILL_MAX), past which the name wraps (NAME_PITCH a line).
const PILL_MAX := 380.0
const PILL_SHARE := 0.45
const KIND_SIZE := 7
const KIND_GAP := 12.0
const NAME_SIZE := 10
const NAME_PITCH := 12.0
## The room a pill keeps to the screen's edges.
const MARGIN := 16.0
## The room between two pills.
const PILL_GAP := 6.0
## Over the tree: a reticle's half size (pixels), the pills shown at once, the gap a pill keeps
## to its column's text.
const TREE_RETICLE := 9.0
## The evaluations identified at once (the newest), and up to how many reticles on screen a new
## body still sweeps the whole screen with its crosshair (more than that and the sweeps would
## never stop).
const EVALUATIONS_AT_ONCE := 2
const SWEEPS_UP_TO := 1
const TREE_PILLS := 3
const TREE_GUTTER := 14.0

var _targets: Array[Dictionary] = []
var _pill := StyleBoxFlat.new()
## Where this frame's pills are, so the next one is laid clear of them.
var _homes: Array[Rect2] = []
## Rectangles a pill keeps clear of as of another pill (a panel that stands in the view).
var shields: Array[Rect2] = []
## The tree view's rows (set by the HUD): over the tree a reticle is the size of its row's glyph,
## the full-screen sweep, the stray fragments and the side column stay off the list, a pill sits
## in the gutter right of its row's column (off every row's text), and past TREE_PILLS new
## bodies at once the rest are counted on one line (`+3 more`) instead of covering the list.
var rows: TreeOverlay = null
var _tree_pills := 0
var _tree_more := 0
var _tree_last := Rect2()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.bg_color = PANEL
	_pill.border_color = Color(INK, 0.18)
	_pill.set_border_width_all(1)
	_pill.set_corner_radius_all(10)
	_pill.anti_aliasing = true


func track(world: World, camera: Camera3D) -> void:
	var had := not _targets.is_empty()
	_targets.clear()
	for worker in world.workers.values():
		var radius: float = WorldView.worker_radius(worker) * (1.0 if worker.is_proxy_worker else worker.attach_amount)
		_add(camera, world, worker, radius, "PROXY" if worker.is_proxy_worker else "WORKER", world.whole_name(worker.id, world.worker_label(worker)))
	for evaluation in newest(world.evaluations.values(), world.time, EVALUATIONS_AT_ONCE):
		_add(camera, world, evaluation, WorldView.EVALUATION_RADIUS, "EVALUATION", world.whole_name(evaluation.id, evaluation.label))
	for cache in world.caches.values():
		_add(camera, world, cache, WorldView.CACHE_RADIUS, "CACHE", world.whole_name(cache.id, world.cache_label(cache)))
	if had or not _targets.is_empty() or _tree_more > 0:
		queue_redraw()  # a reticle moves in every frame; with none, and none before, the canvas stands empty


## Where the system's bodies are against their own origin (the galaxy's shift while a flight runs).
var shift := Vector3.ZERO


## A body (a worker, an evaluation or a cache) the camera still identifies gets a reticle, with
## what the model knows about it for the pill (DetectionFacts).
func _add(camera: Camera3D, world: World, body: Variant, radius: float, kind: String, name: String) -> void:
	var age: float = world.time - body.born
	if not Detection.active(age):
		return
	if Calm.on:
		age = Detection.STILL_AGE  # a still screen: the pill is there, whole, for its time
	var at: Vector3 = body.position + shift
	if camera.is_position_behind(at):
		return
	var center := camera.unproject_position(at)
	var edge := camera.unproject_position(at + camera.global_basis.x * radius)
	_targets.append({"center": center, "radius": reticle_radius(maxf(center.distance_to(edge) * 1.8, 12.0), TreeLayout.eased()), "age": age, "kind": kind, "name": name, "seed": hash(name),
		"state": DetectionFacts.state_of(world, body), "tone": DetectionFacts.tone_of(body, INK), "facts": DetectionFacts.facts(world, body)})


func tracking() -> bool:
	return not _targets.is_empty()


func glitches() -> Array[Vector4]:
	var result: Array[Vector4] = []
	for target in _targets:
		var strength := Detection.distortion(target.age, target.seed)
		if strength > 0.0:
			result.append(Vector4(target.center.x, target.center.y, target.radius, strength))
	return result


func _draw() -> void:
	_homes.clear()
	_homes.append_array(shields)
	_tree_pills = 0
	_tree_more = 0
	_tree_last = Rect2()
	for target in _targets:
		_reticle(target)
	if _tree_more > 0 and _tree_last.has_area():
		var text := more_text(_tree_more)
		var tag := Rect2(_tree_last.position.x, _tree_last.end.y + 3.0, Hud.monospace().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 2.0 * PILL_PADDING, 14.0)
		draw_rect(tag, Color(PANEL, backdrop(TreeLayout.blend)))
		draw_string(Hud.monospace(), Vector2(tag.position.x + PILL_PADDING, tag.position.y + 10.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ACCENT, 0.9))


## The bodies among `bodies` still being identified at `now`, the `limit` newest of them: in a
## stream of new evaluations the screen holds a couple of reticles, not one for each.
static func newest(bodies: Array, now: float, limit: int) -> Array:
	var fresh := bodies.filter(func(body: Variant) -> bool: return Detection.active(now - body.born))
	fresh.sort_custom(func(a: Variant, b: Variant) -> bool: return a.born > b.born)
	return fresh.slice(0, limit)


## Whether the pills are laid over the tree's rows now.
func _over_tree() -> bool:
	return rows != null and TreeLayout.blend > 0.5


## The line under the last pill for the new bodies that got none.
static func more_text(count: int) -> String:
	return "+%d more" % count


## Where a pill of `width` starts beside a tree column: TREE_GUTTER right of the column's text
## (`text_end`), but pulled left to end before the next column (`next_left`, INF for none) when
## the gutter is narrower than the pill (it then covers the tail of its own column's facts, never
## the next column's names), and never left of its own row's glyph (`glyph_right`).
static func gutter_x(glyph_right: float, text_end: float, next_left: float, width: float) -> float:
	var x := maxf(text_end, glyph_right) + TREE_GUTTER
	if next_left < INF:
		x = minf(x, next_left - width - PILL_GAP)
	return maxf(x, glyph_right + TREE_GUTTER)


## A reticle's radius: the body's on screen, or the row glyph's over the tree (`tree` 0..1).
static func reticle_radius(projected: float, tree: float) -> float:
	return lerpf(projected, minf(projected, TREE_RETICLE), clampf(tree, 0.0, 1.0))


func _reticle(target: Dictionary) -> void:
	var age: float = target.age
	var center: Vector2 = target.center
	var leaving := Detection.beat(age, "exit")
	var fade := 1.0 - leaving
	var snap := _back(Detection.beat(age, "snap"))
	var half: float = target.radius * lerpf(2.6, 1.0, snap) * (1.0 - _expo(leaving))
	var flash := 1.0 - Detection.beat(age, "flash")
	var blink := Detection.beat(age, "blink")
	var blinking := blink > 0.0 and blink < 1.0 and int(blink * 4.0) % 2 == 1

	if not blinking and half > 1.0:
		var box := Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)
		draw_rect(box, Color(INK, (0.75 + 0.25 * flash) * fade), false, 1.0)
		if flash > 0.0:
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var tip: Vector2 = center + corner * half
				draw_line(tip, tip - Vector2(corner.x * 8.0, 0), Color(ACCENT, flash), 2.0)
				draw_line(tip, tip - Vector2(0, corner.y * 8.0), Color(ACCENT, flash), 2.0)
	draw_line(center - Vector2(3, 0), center + Vector2(3, 0), Color(INK, 0.8 * fade), 1.0)
	draw_line(center - Vector2(0, 3), center + Vector2(0, 3), Color(INK, 0.8 * fade), 1.0)

	var listed := _over_tree()
	var sweep := Detection.beat(age, "sweep")
	if sweep > 0.0 and sweep < 1.0 and not listed and _targets.size() <= SWEEPS_UP_TO:
		var screen := get_viewport_rect().size
		var sweep_color := Color(ACCENT, 0.5 * (1.0 - sweep))
		draw_line(Vector2(0, center.y), Vector2(screen.x, center.y), sweep_color, 1.0)
		draw_line(Vector2(center.x, 0), Vector2(center.x, screen.y), sweep_color, 1.0)

	var rail := Detection.beat(age, "rail")
	if rail > 0.0 and half > 1.0:
		var start := center + Vector2(-half, -half - 4.0)
		draw_line(start, start + Vector2(half * 2.0 * _expo(rail), 0), Color(ACCENT, 0.9 * fade), 1.0)

	if not listed:
		_fragments(target, center, target.radius, fade)
	var leader := Detection.beat(age, "leader")
	if leader <= 0.0:
		return
	if listed and _tree_pills >= TREE_PILLS:
		_tree_more += 1
		return
	var screen_size := get_viewport_rect().size
	var plan := layout(target.kind, target.state, target.name, target.facts, screen_size.x)
	var full: Vector2 = plan["size"]
	var side := -1.0 if center.x + half + LEADER.x + full.x > screen_size.x - MARGIN else 1.0
	var anchor := center + Vector2(side, -1.0) * half
	var elbow_at := anchor + LEADER * Vector2(side, 1.0)
	if listed:
		side = 1.0
		anchor = center + Vector2(half, 0.0)
		var column := rows.column_at(center)
		var span := TREE_PILLS * (full.y + PILL_GAP)
		var text_end := rows.column_right(column, center.y - full.y, center.y + span)
		elbow_at = Vector2(gutter_x(anchor.x, text_end, rows.column_left(column + 1), full.x), center.y)
	var home := clear_of(place(elbow_at, side, full, screen_size), _homes, screen_size)
	_homes.append(home)
	if listed:
		_tree_pills += 1
		_tree_last = home
	var elbow := Vector2(home.position.x if side > 0.0 else home.end.x, home.get_center().y)
	draw_line(anchor, anchor.lerp(elbow, _expo(leader)), Color(INK, 0.5 * fade), 1.0)
	var width := full.x * _expo(Detection.beat(age, "pill")) * (1.0 - _expo(leaving))
	if width < 12.0:
		return
	var rect := Rect2(Vector2(home.position.x if side > 0.0 else home.end.x - width, home.position.y), Vector2(width, full.y))
	var style := _pill.duplicate()
	style.bg_color = Color(PANEL, backdrop(TreeLayout.blend) * fade)
	style.border_color = Color(INK, 0.18 * fade)
	draw_style_box(style, rect)
	var text_left := rect.position.x + PILL_PADDING
	var room := width - PILL_PADDING * 2.0
	var kind := Detection.beat(age, "kind")
	if kind >= 1.0 or (kind > 0.0 and int(age * 60.0) % 2 == 0):
		draw_string(Hud.sans(true), Vector2(text_left, rect.position.y + 12.0), target.kind, HORIZONTAL_ALIGNMENT_LEFT, room, KIND_SIZE, Color(ACCENT, fade))
	if kind >= 1.0 and target.state:
		draw_string(Hud.sans(), Vector2(text_left, rect.position.y + 12.0), target.state, HORIZONTAL_ALIGNMENT_RIGHT, room, KIND_SIZE, Color(target.tone, 0.7 * fade))
	var solved := Detection.solving(age) >= 1.0
	var names: PackedStringArray = plan["name"]
	for row in names.size():
		draw_string(Hud.monospace(), Vector2(text_left, rect.position.y + 25.0 + row * NAME_PITCH), Detection.decoded(names[row], age, target.seed + row * 7), HORIZONTAL_ALIGNMENT_LEFT, room, plan["name_size"], Color(INK if solved else ACCENT, 0.95 * fade))
	if plan["facts"]:
		draw_string(Hud.monospace(), Vector2(text_left, rect.position.y + 36.0 + (names.size() - 1) * NAME_PITCH), Detection.decoded(plan["facts"], age - FACT_DELAY, target.seed + 1), HORIZONTAL_ALIGNMENT_LEFT, room, plan["facts_size"], Color(INK, 0.8 * fade))
	var column_x := rect.end.x + 6.0 if side > 0.0 else rect.position.x - 38.0
	for row in (0 if listed else COLUMN_ROWS):
		var line := Detection.stream(target.seed * 31 + row, age, 8, Detection.IDENTIFY + row * 0.04)
		draw_string(Hud.monospace(), Vector2(column_x, rect.position.y + 8.0 + row * 8.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 6, Color(ACCENT, 0.45))


## What a pill holds and how large it is: {size, name (the name's lines), name_size, facts,
## facts_size}. The name is never cut: the pill widens for it, from PILL_WIDTH up to its share of
## the screen, and past that the name wraps onto more lines (at spaces, a word wider than a line
## across lines). The kind and the state word always fit, and the pill widens for the facts line
## too; only that line gives way (whole facts leave from its end) when the widest pill is too
## narrow for it.
static func layout(kind: String, state: String, name: String, facts: PackedStringArray, screen_width: float) -> Dictionary:
	var most := maxf(PILL_WIDTH, minf(PILL_MAX, screen_width * PILL_SHARE)) - PILL_PADDING * 2.0
	var mono := Hud.monospace()
	var head := Hud.sans(true).get_string_size(kind, HORIZONTAL_ALIGNMENT_LEFT, -1, KIND_SIZE).x
	if state:
		head += KIND_GAP + Hud.sans().get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, KIND_SIZE).x
	var lines := wrapped(name, mono, NAME_SIZE, most)
	var room := maxf(PILL_WIDTH - PILL_PADDING * 2.0, head)
	for line in lines:
		room = maxf(room, mono.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x)
	room = maxf(room, _wide(DetectionFacts.JOIN.join(facts), mono, FACT_SIZES[0]))
	room = ceilf(minf(maxf(room, head), maxf(most, head)))
	var facts_size := DetectionFacts.size_for(facts, mono, FACT_SIZES, room)
	return {"size": Vector2(room + PILL_PADDING * 2.0, PILL_HEIGHT + (lines.size() - 1) * NAME_PITCH), "name": lines, "name_size": NAME_SIZE,
		"facts": DetectionFacts.fit(facts, mono, facts_size, room), "facts_size": facts_size}


## The text on as many lines as `width` asks for, every character kept: lines break at spaces
## (the space leaves), and a word wider than a line runs on across lines.
static func wrapped(text: String, font: Font, size: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		var joined := word if line.is_empty() else "%s %s" % [line, word]
		if _wide(joined, font, size) <= width:
			line = joined
			continue
		if not line.is_empty():
			lines.append(line)
		line = word
		while _wide(line, font, size) > width and line.length() > 1:
			var cut := line.length() - 1
			while cut > 1 and _wide(line.left(cut), font, size) > width:
				cut -= 1
			lines.append(line.left(cut))
			line = line.substr(cut)
	lines.append(line)
	return lines


static func _wide(text: String, font: Font, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Where a pill of `size` sits: beside the leader's end (to its right when `side` is 1, to its
## left when -1), centred on it, moved as little as it takes to stay MARGIN inside the screen.
static func place(elbow: Vector2, side: float, size: Vector2, screen: Vector2) -> Rect2:
	var left := elbow.x if side > 0.0 else elbow.x - size.x
	left = clampf(left, MARGIN, maxf(MARGIN, screen.x - MARGIN - size.x))
	var top := clampf(elbow.y - size.y / 2.0, MARGIN, maxf(MARGIN, screen.y - MARGIN - size.y))
	return Rect2(Vector2(left, top), size)


## A pill's place clear of the pills already laid this frame (`taken`): where it is when none is
## in the way, else moved down past them (PILL_GAP between), or up when the screen's bottom is
## in the way, so several bodies appearing side by side never stack their pills on one another.
static func clear_of(home: Rect2, taken: Array[Rect2], screen: Vector2) -> Rect2:
	for direction in [1.0, -1.0]:
		var moved := home
		var free := false
		for attempt in taken.size() + 1:
			var hit := Rect2()
			for other in taken:
				if moved.grow(PILL_GAP / 2.0).intersects(other.grow(PILL_GAP / 2.0)):
					hit = other
					break
			if not hit.has_area():
				free = true
				break
			moved.position.y = hit.end.y + PILL_GAP if direction > 0.0 else hit.position.y - PILL_GAP - moved.size.y
		if free and moved.position.y >= MARGIN and moved.end.y <= screen.y - MARGIN:
			return moved
	return home


## How solid a pill's backdrop is: PANEL's own strength over the solar system, opaque over the
## tree's rows (`tree` is the tree's blend, 0..1), so a row's text never shows through a pill.
static func backdrop(tree: float) -> float:
	return lerpf(PANEL.a, 0.97, clampf(tree, 0.0, 1.0))


static func _expo(t: float) -> float:
	return 1.0 if t >= 1.0 else 1.0 - pow(2.0, -10.0 * t)


static func _back(t: float) -> float:
	var overshoot := 1.70158
	return 1.0 + (overshoot + 1.0) * pow(t - 1.0, 3.0) + overshoot * pow(t - 1.0, 2.0)


func _fragments(target: Dictionary, center: Vector2, radius: float, fade: float) -> void:
	var rng := RandomNumberGenerator.new()
	for k in STREAMS:
		rng.seed = hash([target.seed, k])
		var direction := Vector2.from_angle(rng.randf() * TAU)
		var spot := center + direction * radius * rng.randf_range(1.5, 2.4)
		var length := rng.randi_range(8, 18)
		var text := Detection.stream(target.seed + k, target.age, length, 0.1 + rng.randf() * 0.25)
		var align := HORIZONTAL_ALIGNMENT_LEFT if direction.x >= 0.0 else HORIZONTAL_ALIGNMENT_RIGHT
		var box := 110.0
		var origin := spot if direction.x >= 0.0 else spot - Vector2(box, 0)
		draw_string(Hud.monospace(), origin, text, align, box, 7, Color(ACCENT if k % 2 == 0 else INK, 0.55))

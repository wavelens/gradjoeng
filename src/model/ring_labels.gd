# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RingLabels
extends RefCounted
## The labels on a focused moon's activity ring: one per arc the ring draws, the state's short
## word and the arc's share as a count over the host's slots (`building 3/8`: the shares
## apportioned over the CPUs, largest remainder first), or as a percentage when the slots are not
## known or the arc rounds to none, in the arc's colour, anchored at the arc's angular midpoint
## (as the ring shader quantises the shares) just outside the ring with a leader to the arc. The
## labels are placed clockwise from the top, each stacked one step outward while it would overlap
## one placed before it (the labels of neighbouring thin arcs). They show for the moons in focus
## (hovered, selected, highlighted), fading in and out with the links' timing (BuildLinks), never
## for the rest, and not while the ring is only a few pixels across. Pure: RingLabelOverlay
## projects and draws.

const FADE_IN := BuildLinks.FADE_IN
const FADE_OUT := BuildLinks.FADE_OUT
## The ring's outer radius in pixels under which no label shows.
const MIN_RING_PIXELS := 6.0
## The text follows the ring's radius in pixels (TEXT_PER_PIXEL of it), inside TEXT_RANGE.
const TEXT_PER_PIXEL := 0.3
const TEXT_RANGE := Vector2(10.0, 15.0)
## The gap between the ring and a label and between stacked labels, in text sizes.
const GAP := 0.5
## How far outward a label may stack.
const MAX_LEVEL := 4

## The moons in focus or fading out: name -> alpha (0..1).
var alphas := {}
var _arcs := {}


## The first word of a state's activity word: `running (nothing reported)` -> `running`.
static func short_word(state: String) -> String:
	return str(FleetMoons.ACTIVITY_WORDS.get(state, state)).get_slice(" ", 0)


## The shares as counts over `slots` that sum to `slots`: each its floor of the exact count, the
## rest going to the largest remainders first (the earlier state on a tie); all zero without slots.
static func apportion(shares: PackedFloat32Array, slots: int) -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(shares.size())
	counts.fill(0)
	var total := 0.0
	for share in shares:
		total += maxf(share, 0.0)
	if slots <= 0 or total <= 0.0:
		return counts
	var remainders := PackedFloat32Array()
	remainders.resize(shares.size())
	var given := 0
	for index in shares.size():
		var exact := maxf(shares[index], 0.0) / total * slots
		counts[index] = floori(exact + 1e-6)
		remainders[index] = exact - counts[index]
		given += counts[index]
	while given < slots:
		var best := -1
		for index in shares.size():
			if shares[index] > 0.0 and remainders[index] >= 0.0 and (best < 0 or remainders[index] > remainders[best]):
				best = index
		if best < 0:
			break
		counts[best] += 1
		remainders[best] = -1.0
		given += 1
	return counts


## A label's text: the word and the count over the slots (`building 3/8`), else the share as a
## percentage (never 0%: an arc drawn is at least 1%).
static func text_of(word: String, share: float, count: int, slots: int) -> String:
	if slots > 0 and count > 0:
		return "%s %d/%d" % [word, count, slots]
	return "%s %d%%" % [word, maxi(1, roundi(share * 100.0))]


## The ring's arcs for a host's shares (FleetMoons.ACTIVITY_ORDER) and its slots (its CPUs, 0
## when unknown), in ring order: [{state, word, text, mid, share, count, color}], `mid` the arc's
## angular midpoint as a turn clockwise from the top (0..1) from the shares as the ring shader
## quantises them (FleetMoons.pack_activity: bytes). An arc too thin for a byte is not drawn and
## gets no label; shares that quantise to nothing draw one idle ring, labelled idle.
static func arcs_of(shares: PackedFloat32Array, slots: int) -> Array[Dictionary]:
	var states := FleetMoons.ACTIVITY_ORDER
	var bytes := FleetMoons.pack_activity(shares, 0.0)
	var total := 0
	for index in states.size():
		total += bytes[index]
	var quantised := shares
	if total <= 0:
		quantised = PackedFloat32Array()
		quantised.resize(states.size())
		quantised.fill(0.0)
		quantised[states.find("idle")] = 1.0
		bytes = FleetMoons.pack_activity(quantised, 0.0)
		total = 255
	var counts := apportion(quantised, slots)
	var result: Array[Dictionary] = []
	var cumulative := 0
	for index in states.size():
		var byte := bytes[index]
		if byte <= 0:
			continue
		var state: String = states[index]
		var word := short_word(state)
		var share: float = quantised[index] if index < quantised.size() else 0.0
		result.append({
			"state": state, "word": word, "text": text_of(word, share, counts[index], slots),
			"mid": (cumulative + byte * 0.5) / total, "share": share, "count": counts[index],
			"color": FleetMoons.ACTIVITY_COLORS[state],
		})
		cumulative += byte
	return result


## Where a turn of the ring (clockwise from the top) points on screen (y down).
static func direction(turn: float) -> Vector2:
	return Vector2(sin(turn * TAU), -cos(turn * TAU))


## The text size for a ring of `radius` pixels, and whether a ring that size carries labels.
static func text_size(radius: float) -> float:
	return clampf(radius * TEXT_PER_PIXEL, TEXT_RANGE.x, TEXT_RANGE.y)


static func shown_at(radius: float) -> bool:
	return radius >= MIN_RING_PIXELS


## Where the labels of `arcs` sit around a ring of `radius` pixels, label `index` being
## `sizes[index]` pixels: [{anchor, leader, rect, level}] against the ring's centre. `anchor` is
## the ring's edge at the arc's midpoint, `leader` the far end of the leader line `gap` beyond it,
## `rect` the label's box touching the leader's end from outside, `level` how many steps (a label
## height and a gap) outward the label was stacked to clear the ones placed before it, MAX_LEVEL
## at most.
static func place(arcs: Array[Dictionary], radius: float, sizes: PackedVector2Array, gap: float) -> Array[Dictionary]:
	var placed: Array[Dictionary] = []
	for index in arcs.size():
		var dir := direction(arcs[index]["mid"])
		var size: Vector2 = sizes[index] if index < sizes.size() else Vector2.ZERO
		var level := 0
		var entry := _entry(dir, radius, size, gap, level)
		while level < MAX_LEVEL and _collides(entry["rect"], placed, gap):
			level += 1
			entry = _entry(dir, radius, size, gap, level)
		placed.append(entry)
	return placed


static func _entry(dir: Vector2, radius: float, size: Vector2, gap: float, level: int) -> Dictionary:
	var leader := dir * (radius + gap + level * (size.y + gap))
	var centre := leader + dir * (size.x * 0.5 * absf(dir.x) + size.y * 0.5 * absf(dir.y))
	return {"anchor": dir * radius, "leader": leader, "rect": Rect2(centre - size * 0.5, size), "level": level}


static func _collides(rect: Rect2, placed: Array[Dictionary], gap: float) -> bool:
	var grown := rect.grow(gap * 0.5)
	for other in placed:
		if grown.intersects(other["rect"]):
			return true
	return false


## A frame: the moons named fade in, every other fades out and is forgotten once dark.
func focus(names: Array, dt: float) -> void:
	for name in names:
		if str(name) and not alphas.has(str(name)):
			alphas[str(name)] = 0.0
	for name in alphas.keys():
		if names.has(name):
			alphas[name] = move_toward(alphas[name], 1.0, dt / FADE_IN)
		else:
			alphas[name] = move_toward(alphas[name], 0.0, dt / FADE_OUT)
			if alphas[name] <= 0.0:
				alphas.erase(name)
				_arcs.erase(name)


func alpha_of(name: String) -> float:
	return float(alphas.get(name, 0.0))


## Whether any moon's labels show (in focus or fading out).
func any() -> bool:
	return not alphas.is_empty()


## The moons whose labels show, by name.
func shown() -> Array:
	var names := alphas.keys()
	names.sort()
	return names


## The arcs of a moon's ring (arcs_of its shares over its host's CPUs), kept until they change.
func arcs_for(moon: FleetMoons.Moon) -> Array[Dictionary]:
	var slots: int = moon.host.cpus_total if moon.host else 0
	var cached: Dictionary = _arcs.get(moon.name, {})
	if cached.is_empty() or cached["shares"] != moon.shares or cached["slots"] != slots:
		cached = {"shares": moon.shares.duplicate(), "slots": slots, "arcs": arcs_of(moon.shares, slots)}
		_arcs[moon.name] = cached
	return cached["arcs"]

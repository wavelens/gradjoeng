# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LabelPool
extends Node3D
## Reuses billboard labels across frames; labels not shown in a frame are hidden. No two labels
## are shown over one another: each frame the labels are laid on the screen (their boxes through
## the camera), and where two would overlap, or a label would cover another body (a shield) or a
## panel of the HUD (keep_out), the one of lower rank gives way and fades out (FADE); it comes
## back when there is room (it waits for a label fading out in its place, so two are never seen
## over one another even mid-fade). A label that was showing keeps its place against an equal (STICKY),
## so crowded names do not flicker as their bodies drift.

const FONT_SIZE := 48
const PIXEL_SIZE := 0.011
## A label's size follows its distance from the eye, so text stays screen-sized through zooms:
## the factor is 1 at the rig's resting distance and stays inside this range.
const SCALE_RANGE := Vector2(0.12, 8.0)

## Ranks: what gives way last. The bodies of the system first, then what flies between them.
const RANK_BODY := 3
## A pull request's place in its merge queue: it outranks every name when room is short.
const RANK_TAG := 4
const RANK_EVALUATION := 2
const RANK_JOB := 1
const RANK_DETAIL := 0
## What a label that was showing last frame adds to its rank against the others.
const STICKY := 0.5
## Seconds a label takes to fade in or out when it gains or loses its place.
const FADE := 0.35
## Seconds a label keeps the place it won, and stays away once it lost it, whatever drifts by:
## in a crowd names change hands at most this often instead of flickering frame to frame.
const HOLD := 1.5
## What a label inside its hold adds to its rank (it outranks every newcomer).
const HELD := 10.0
## The room kept around a label's box (pixels).
const GAP := 8.0
## The room between a label and its own body, in label heights.
const CLEAR := 0.35

var eye := Vector3.ZERO
var reference := CameraRig.DISTANCE
## The labels' brightness (1 as drawn, less while the system is dimmed).
var dim := 1.0
## The seconds since the last frame (the fades' clock); the owner sets it.
var delta := 0.016
## The HUD's boxes no label is drawn under (screen rectangles); the owner sets them.
var keep_out: Array[Rect2] = []
## Where a point of the world is on screen: Vector3(x, y, pixels per world unit there), z <= 0
## when it is behind the eye. Unset, the viewport's camera answers (no camera: no decluttering).
var projector := Callable()
var _labels: Array[Label3D] = []
var _used := 0
var _asked: Array[Dictionary] = []
var _shields: Array[Dictionary] = []
## How visible each label is (0..1) by its key, eased towards shown or hidden.
var _shown := {}
var _placed := {}
## When each label last won or lost its place (by key, on the pool's own clock), and whether it
## holds one now.
var _clock := 0.0
var _turned := {}
var _holds := {}
## How many labels changed hands (won or lost a place) since the pool was made.
var flips := 0
var _discs: Array[Dictionary] = []
## How many frames one sorting of the crowd stands for (who shows, who gives way, the boxes
## placed() and discs() give): 1 sorts in every frame. The running console sorts every few
## frames: the fades take a third of a second and a place is held for longer, so the screen
## shows no difference, and projecting and sorting every label is the dearest part of a frame's
## labels. A label that is new, or a different number of them, is sorted in its own frame.
var sort_every := 1
## How often the crowd was sorted since the pool was made.
var sorts := 0
var _since_sorted := 0
var _sorted_count := -1
## The labels that wait for one fading out in their place, as of the last sorting.
var _waits := {}
## The sizes of the texts measured so far, in the font they were measured in (a name is measured
## several times in every frame and seldom changes); emptied when the font changes or it grows
## past MEASURED_MOST texts.
## The steps a label's strength (its colour's alpha) is drawn in.
const SHADES := 255.0
const MEASURED_MOST := 4096
static var _measured := {}
static var _measured_font: Font


## The pixel-size factor for a label `distance` away from the eye.
static func scale_for(distance: float, reference_distance: float) -> float:
	return clampf(distance / maxf(reference_distance, 1e-3), SCALE_RANGE.x, SCALE_RANGE.y)


## A name cut to `limit` characters by its middle: the start and the end (a shard's number, a
## host's letter) stay, an ellipsis between; a short name as it is.
static func brief(text: String, limit: int) -> String:
	if text.length() <= limit or limit < 5:
		return text
	var tail := (limit - 1) / 2
	return text.left(limit - 1 - tail) + "…" + text.right(tail)


## Which of the boxes are shown: taken by rank (highest first, earlier first among equals), a box
## is shown unless it overlaps one already shown or a `blocked` box. Returns a byte per box.
static func declutter(boxes: Array[Rect2], ranks: PackedFloat32Array, blocked: Array[Rect2] = [], gap: float = GAP) -> PackedByteArray:
	var order := range(boxes.size())
	order.sort_custom(func(a: int, b: int) -> bool: return ranks[a] > ranks[b] if ranks[a] != ranks[b] else a < b)
	var kept := PackedByteArray()
	kept.resize(boxes.size())
	var taken: Array[Rect2] = []
	for index in order:
		var box := boxes[index].grow(gap / 2.0)
		var free := true
		for other in blocked:
			if box.intersects(other):
				free = false
				break
		if free:
			for other in taken:
				if box.intersects(other):
					free = false
					break
		if free:
			kept[index] = 1
			taken.append(box)
	return kept


func begin() -> void:
	_used = 0
	_asked.clear()
	_shields.clear()


## A body of `radius` at `at` that no other body's label is drawn over; its own labels name it
## as their `owner`. A satellite names the body it orbits as its `family`: that body's name is
## not taken away when one of its own satellites drifts under it (from far away a name is wider
## than the orbit it stands in).
func shield(owner: String, at: Vector3, radius: float, family: String = "") -> void:
	_shields.append({"owner": owner, "at": at, "radius": radius, "family": family})


## A label for this frame. `rank` decides who gives way in a crowd, `owner` names the body it
## belongs to (its shield does not block it), and `key` tells the label from others over frames
## (its text and owner when unset).
func show_text(text: String, at: Vector3, color: Color, scale_factor: float = 1.0, rank: int = RANK_BODY, owner: String = "", key: String = "") -> void:
	if text.is_empty():
		return
	_asked.append({"text": text, "at": at, "color": color, "pixel": PIXEL_SIZE * scale_factor * scale_for(at.distance_to(eye), reference), "rank": rank, "owner": owner, "key": key if key else "%s|%s|%d" % [owner, text, rank]})


## A label beside its body: `side` 1 above it, -1 under it, its near edge CLEAR of a body of
## `radius` whatever the zoom (a label keeps its size on screen while its body shrinks with the
## distance, so a fixed lift would lay the text on the body from afar). A label wider than
## `room` (world units, the free room its body has) is not shown at all: the body is its own
## glyph there and its card has the name.
func beside(text: String, body: Vector3, side: float, radius: float, color: Color, scale_factor: float = 1.0, rank: int = RANK_BODY, owner: String = "", key: String = "", room: float = INF) -> Vector3:
	if text.is_empty():
		return body
	var size := extent(text, PIXEL_SIZE * scale_factor * scale_for(body.distance_to(eye), reference))
	if size.x > room:
		return body
	var at := body + Vector3.UP * side * (radius + size.y * (0.5 + CLEAR))
	show_text(text, at, color, scale_factor, rank, owner, key)
	return at


## Whether the label of `key` holds a place (or is on its way in or out): what is drawn behind a
## label, a tag's chip, shows only then.
func strength(key: String) -> float:
	return float(_shown.get(key, 1.0 if not (projector.is_valid() or (is_inside_tree() and get_viewport().get_camera_3d() != null)) else 0.0))


## A label's height in the world at `at` for a text of `scale_factor` (its chip's size).
func height_at(at: Vector3, scale_factor: float) -> float:
	return FONT_SIZE * PIXEL_SIZE * scale_factor * scale_for(at.distance_to(eye), reference)


## Whether a body (a shield) lies under `box` on screen this frame (after commit).
func covered(box: Rect2) -> bool:
	for disc in _discs:
		if box.intersects(disc["box"]):
			return true
	return false


## The bodies' boxes on screen this frame (after commit): [{owner, box}].
func discs() -> Array[Dictionary]:
	return _discs


## The size of a label's text in the world (its billboard's width and height).
static func extent(text: String, pixel: float) -> Vector2:
	var font := Hud.monospace()
	if font != _measured_font or _measured.size() > MEASURED_MOST:
		_measured_font = font
		_measured.clear()
	var size: Variant = _measured.get(text)
	if size == null:
		size = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
		_measured[text] = size
	return size * pixel


func _project(at: Vector3) -> Vector3:
	if projector.is_valid():
		return projector.call(at)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return Vector3.ZERO
	var world_at := global_transform * at
	if camera.is_position_behind(world_at):
		return Vector3.ZERO
	var centre := camera.unproject_position(world_at)
	return Vector3(centre.x, centre.y, centre.distance_to(camera.unproject_position(world_at + camera.global_basis.x)))


## The labels that hold a place this frame (after commit): their boxes on screen by their keys.
func placed() -> Dictionary:
	return _placed


func commit() -> void:
	var sighted := projector.is_valid() or (is_inside_tree() and get_viewport().get_camera_3d() != null)
	if _stands(sighted):
		# who shows and who gives way stands from the last sorting: the labels move with their
		# bodies and go on fading, and the crowd is sorted again in a frame or two
		_since_sorted += 1
		_clock += delta
		for ask in _asked:
			ask["on"] = _holds[ask["key"]]
		_settle(sighted)
		return
	_since_sorted = 1
	_sorted_count = _asked.size()
	sorts += 1
	var rects: Array[Rect2] = []
	var ranks := PackedFloat32Array()
	var placed: Array[int] = []
	var discs: Array[Dictionary] = []
	_discs = discs
	if sighted:
		for body in _shields:
			var spot := _project(body["at"])
			if spot.z > 0.0:
				var reach: float = body["radius"] * spot.z
				discs.append({"owner": body["owner"], "family": body["family"], "box": Rect2(spot.x - reach, spot.y - reach, 2.0 * reach, 2.0 * reach)})
	for index in _asked.size():
		var ask: Dictionary = _asked[index]
		ask["on"] = not sighted
		if not sighted:
			continue
		var spot := _project(ask["at"])
		if spot.z <= 0.0:
			continue
		var size := extent(ask["text"], ask["pixel"]) * spot.z
		var box := Rect2(spot.x - size.x / 2.0, spot.y - size.y / 2.0, size.x, size.y)
		ask["box"] = box
		var free := true
		for disc in discs:
			if disc["owner"] != ask["owner"] and disc["family"] != ask["owner"] and box.intersects(disc["box"]):
				free = false
				break
		if not free:
			continue
		var held: bool = _clock - float(_turned.get(ask["key"], -INF)) < HOLD
		if held and not _holds.get(ask["key"], false):
			continue  # it lost its place a moment ago: it stays away for its hold
		rects.append(box)
		ranks.append(ask["rank"] + (HELD if held else STICKY if _holds.get(ask["key"], false) else 0.0))
		placed.append(index)
	var kept := declutter(rects, ranks, keep_out)
	_placed = {}
	for index in placed.size():
		if kept[index]:
			_asked[placed[index]]["on"] = true
			_placed[_asked[placed[index]]["key"]] = rects[index]
	_clock += delta
	var holds := {}
	for ask in _asked:
		if holds.has(ask["key"]):
			continue
		holds[ask["key"]] = ask["on"]
		if sighted and _holds.has(ask["key"]) and _holds[ask["key"]] != ask["on"]:
			_turned[ask["key"]] = _clock
			flips += 1
		elif sighted and not _holds.has(ask["key"]) and ask["on"]:
			_turned[ask["key"]] = _clock
	for key in _turned.keys():
		if not holds.has(key):
			_turned.erase(key)
	_holds = holds
	var leaving: Array[Rect2] = []
	for ask in _asked:
		if not ask["on"] and ask.has("box") and _shown.get(ask["key"], 0.0) > 0.0:
			leaving.append(Rect2(ask["box"]).grow(GAP / 2.0))
	_waits = {}
	if not leaving.is_empty():
		var first := {}
		for ask in _asked:
			if first.has(ask["key"]):
				continue
			first[ask["key"]] = true
			if ask["on"] and ask.has("box") and _shown.get(ask["key"], 0.0 if sighted else 1.0) < 1.0:
				for box in leaving:
					if box.intersects(ask["box"]):
						_waits[ask["key"]] = true  # the label that gives way fades out first: two are never seen over one another, not even mid-fade
						break
	_settle(sighted)


## Whether the last sorting of the crowd stands for this frame too: `sort_every` frames have not
## passed, the same number of labels is asked for and each of them was there when it was sorted.
func _stands(sighted: bool) -> bool:
	if sort_every <= 1 or not sighted or _since_sorted >= sort_every or _asked.size() != _sorted_count:
		return false
	for ask in _asked:
		if not _holds.has(ask["key"]):
			return false
	return true


## Every label asked for eases towards shown or hidden (a label that waits for one fading out in
## its place stays as it is) and is put where its body is now.
func _settle(sighted: bool) -> void:
	var seen := {}
	_used = 0
	for ask in _asked:
		var key: String = ask["key"]
		if seen.has(key):
			continue
		var was: float = _shown.get(key, 0.0 if sighted else 1.0)
		var goal := 1.0 if ask["on"] else 0.0
		if ask["on"] and was < 1.0 and _waits.has(key):
			goal = was
		var now := move_toward(was, goal, delta / FADE)
		seen[key] = now
		if now <= 0.0:
			continue
		_put(ask, now)
	_shown = seen
	for i in range(_used, _labels.size()):
		_labels[i].visible = false


func _put(ask: Dictionary, strength: float) -> void:
	if _used == _labels.size():
		_labels.append(_create())
	var label := _labels[_used]
	var color: Color = ask["color"]
	label.text = ask["text"]
	label.position = ask["at"]
	# a label builds its mesh again for every new colour, and a body's light eases and breathes in
	# every frame: its label's strength goes in SHADES steps, as fine as the screen's own
	var alpha := roundf(color.a * strength * SHADES) / SHADES
	label.modulate = Color(color.r * dim, color.g * dim, color.b * dim, alpha)
	label.outline_modulate = Color(0, 0, 0, alpha)
	# the size on screen is the node's scale, not the label's pixel size: a new pixel size makes
	# the label build its mesh again, and the size follows the eye's distance in every frame
	label.scale = Vector3.ONE * (float(ask["pixel"]) / PIXEL_SIZE)
	label.visible = true
	_used += 1


## A world unit per pixel of a pooled label's text as it is drawn: its own pixel size (one for
## every label) by its scale.
static func pixel_of(label: Label3D) -> float:
	return label.pixel_size * label.scale.x


func _create() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = Hud.monospace()
	label.font_size = FONT_SIZE
	label.pixel_size = PIXEL_SIZE
	label.outline_size = 12
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label

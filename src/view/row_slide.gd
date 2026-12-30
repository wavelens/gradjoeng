# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RowSlide
extends RefCounted
## Rows of one fixed height in a window that scrolls: every row eases to its line (Spacing), a
## new row fades in at its line and a row that left fades out where it was, and the scroll eases
## to keep a chosen row in sight. The list never reflows: a row's height does not depend on what
## it says. Pure but for the places it keeps.

## The fastest a row or the scroll moves (pixels per second).
const SPEED := 1400.0
## Seconds a row takes to fade in or out.
const FADE := 0.25

var pitch := 18.0
## The scroll now and where it eases to (pixels from the first row's top).
var scroll := 0.0
var goal := 0.0
## key -> {y (pixels from the first row's top, eased), alpha, line (its goal line, -1 once gone)}.
var places := {}
var _order: Array = []


func _init(p_pitch: float = 18.0) -> void:
	pitch = p_pitch


## A frame: `keys` are the rows in order (line 0 first). Returns the rows to draw, {key, y,
## alpha, gone}, the ones that left last while they fade.
func settle(keys: Array, dt: float) -> Array[Dictionary]:
	var lines := {}
	for index in keys.size():
		lines[keys[index]] = index
	var moved := reordered(_order, keys)
	_order = keys.duplicate()
	for key in lines:
		if places.has(key):
			var place: Dictionary = places[key]
			if moved.has(key):
				place["y"] = lines[key] * pitch  # it changed places with other rows: it fades in at its new line instead of sliding through them
				place["alpha"] = 0.0
			place["y"] = Spacing.step(place["y"], lines[key] * pitch, dt, SPEED)
			place["alpha"] = move_toward(place["alpha"], 1.0, dt / FADE)
			place["line"] = lines[key]
		else:
			places[key] = {"y": lines[key] * pitch, "alpha": 0.0, "line": lines[key]}
	for key in places.keys():
		if lines.has(key):
			continue
		places[key]["line"] = -1
		places[key]["alpha"] = move_toward(places[key]["alpha"], 0.0, dt / FADE)
		if places[key]["alpha"] <= 0.0:
			places.erase(key)
	scroll = Spacing.step(scroll, goal, dt, SPEED)
	var result: Array[Dictionary] = []
	for key in places:
		result.append({"key": key, "y": places[key]["y"] - scroll, "alpha": places[key]["alpha"], "gone": places[key]["line"] < 0})
	return result


## The rows that changed places with rows that stayed: of the keys in both `before` and `after`,
## those not on the longest run that kept its order (so when one row jumps past ten, the one
## row is "moved", not the ten). Rows that only shifted because others came or went are not moved.
static func reordered(before: Array, after: Array) -> Dictionary:
	var rank := {}
	for index in before.size():
		rank[before[index]] = index
	var kept := after.filter(func(key: Variant) -> bool: return rank.has(key))
	var tails: Array[int] = []
	var tail_index: Array[int] = []
	var previous: Array[int] = []
	for index in kept.size():
		var value: int = rank[kept[index]]
		var at := tails.bsearch(value)
		if at == tails.size():
			tails.append(value)
			tail_index.append(index)
		else:
			tails[at] = value
			tail_index[at] = index
		previous.append(tail_index[at - 1] if at > 0 else -1)
	var steady := {}
	var walk := tail_index[tail_index.size() - 1] if not tail_index.is_empty() else -1
	while walk >= 0:
		steady[kept[walk]] = true
		walk = previous[walk]
	var moved := {}
	for key in kept:
		if not steady.has(key):
			moved[key] = true
	return moved


## The scroll goal that keeps `line` inside a window `height` tall holding `count` rows (the
## nearest scroll that shows it whole), never past the list's ends.
func reveal(line: int, count: int, height: float) -> void:
	var top := line * pitch
	if top < goal:
		goal = top
	elif top + pitch > goal + height:
		goal = top + pitch - height
	goal = snapped_goal(goal, count, height)


## A scroll goal on a whole line, inside the list's ends: the window's first row is flush with
## its top, never a part of a row.
func snapped_goal(wanted: float, count: int, height: float) -> float:
	var last := ceilf(maxf(count * pitch - height, 0.0) / pitch) * pitch
	return clampf(ceilf(wanted / pitch - 0.001) * pitch, 0.0, last)


## Scrolls by `rows` lines (negative up), inside the list's ends.
func wheel(rows: float, count: int, height: float) -> void:
	goal = snapped_goal(goal + rows * pitch, count, height)


## The line under a point `y` pixels below the window's top (it may be past the last row).
func line_at(y: float) -> int:
	return floori((y + scroll) / pitch)

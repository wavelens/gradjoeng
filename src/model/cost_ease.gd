# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CostEase
extends RefCounted
## The cost view's numbers in motion. The tags are made again from the live fleet whenever it
## changes; what is shown eases to them (SETTLE of the way left per second), so a number counts
## up or down and a bar or an arc slides when a machine starts or stops, and nothing jumps. A
## body first seen starts on its number (opening the view counts nothing up from zero), a body
## gone is forgotten, and a part of the server's split that left shrinks away before it is
## dropped. While a number is under way it has a trend (+1 rising, -1 falling). Pure.

## The share of the way left that a number covers per second.
const SETTLE := 3.0
## A number this close to its goal (as a share of the larger of the two) is there.
const NEAR := 0.002
## A part of the split with less than this (of its unit) left has left.
const GONE := 0.0005

## Key (`kind/id`) -> {value, rate, to_value, to_rate, parts: {kind: {rate, count, to_rate, to_count, color}}}.
var shown := {}


static func key_of(kind: String, id: String) -> String:
	return "%s/%s" % [kind, id]


## The tags as they are now: each one's `value` and `rate`, and for the server its `kinds`
## ({kind, rate, count, color} each), are where the shown numbers go.
func observe(rows: Array[Dictionary]) -> void:
	var seen := {}
	for row in rows:
		var key := key_of(str(row.get("kind", "")), str(row.get("id", "")))
		seen[key] = true
		var value := float(row.get("value", 0.0))
		var rate := float(row.get("rate", 0.0))
		var first := not shown.has(key)
		if first:
			shown[key] = {"value": value, "rate": rate, "parts": {}}
		var entry: Dictionary = shown[key]
		entry["to_value"] = value
		entry["to_rate"] = rate
		var parts: Dictionary = entry["parts"]
		for name in parts:
			parts[name]["to_rate"] = 0.0
			parts[name]["to_count"] = 0.0
		for part in row.get("kinds", []):
			var name := str(part["kind"])
			if not parts.has(name):
				parts[name] = {"rate": float(part["rate"]) if first else 0.0, "count": float(part.get("count", 0)) if first else 0.0}
			parts[name]["to_rate"] = float(part["rate"])
			parts[name]["to_count"] = float(part.get("count", 0))
			parts[name]["color"] = part.get("color", Color.WHITE)
	for key in shown.keys():
		if not seen.has(key):
			shown.erase(key)


## A frame: every shown number a step nearer its goal. True while any is still under way.
func step(dt: float) -> bool:
	var moving := false
	var share := clampf(Calm.jump(dt) * SETTLE, 0.0, 1.0)
	for key in shown:
		var entry: Dictionary = shown[key]
		for field in ["value", "rate"]:
			entry[field] = _towards(float(entry[field]), float(entry["to_" + field]), share)
			moving = moving or entry[field] != entry["to_" + field]
		var parts: Dictionary = entry["parts"]
		for name in parts.keys():
			var part: Dictionary = parts[name]
			for field in ["rate", "count"]:
				part[field] = _towards(float(part[field]), float(part["to_" + field]), share)
				moving = moving or part[field] != part["to_" + field]
			if part["to_rate"] <= 0.0 and part["to_count"] <= 0.0 and part["rate"] < GONE and part["count"] < GONE:
				parts.erase(name)
	return moving


static func _towards(from: float, to: float, share: float) -> float:
	var next := from + (to - from) * share
	return to if absf(to - next) <= maxf(maxf(absf(to), absf(from)) * NEAR, 1e-6) else next


## The number a body shows now (`otherwise` for a body never observed).
func value_of(kind: String, id: String, otherwise: float = 0.0) -> float:
	var entry: Dictionary = shown.get(key_of(kind, id), {})
	return float(entry.get("value", otherwise))


func rate_of(kind: String, id: String, otherwise: float = 0.0) -> float:
	var entry: Dictionary = shown.get(key_of(kind, id), {})
	return float(entry.get("rate", otherwise))


## Which way a body's number is under way: +1 rising, -1 falling, 0 at rest.
func trend_of(kind: String, id: String) -> int:
	var entry: Dictionary = shown.get(key_of(kind, id), {})
	if entry.is_empty():
		return 0
	var gap := float(entry["to_value"]) - float(entry["value"])
	return 1 if gap > 0.0 else (-1 if gap < 0.0 else 0)


## The server's split as it shows now, in the order of `order`: [{kind, rate, share, count, color}],
## the shares of the shown rates (they sum to 1 while anything shows).
func parts_of(kind: String, id: String, order: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var parts: Dictionary = shown.get(key_of(kind, id), {}).get("parts", {})
	var total := 0.0
	for name in parts:
		total += float(parts[name]["rate"])
	for name in order:
		if parts.has(name) and (float(parts[name]["rate"]) > 0.0 or float(parts[name]["count"]) > 0.0):
			result.append({"kind": name, "rate": float(parts[name]["rate"]), "share": float(parts[name]["rate"]) / total if total > 0.0 else 0.0,
				"count": float(parts[name]["count"]), "color": parts[name].get("color", Color.WHITE)})
	return result

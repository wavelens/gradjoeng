# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SelectionOverlay
extends Control
## The marker on the highlighted body (the one under the pointer, else the held one), drawn in
## screen space every frame: a ring of four turning ticks, a breathing inner ring and a soft
## glow, so the eye finds the body the card is about. It takes no mouse.

const COLOR := Color("7fe7ff")
## The ring turns this many radians a second; its glow breathes at this rate.
const TURN := 0.9
const BREATH := 2.4
const TICKS := 4

## {center, radius, now} for the highlighted body, {} for none.
var selection := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The highlighted body located on screen as {center, radius}; {} when nothing is highlighted.
func show_selection(spot: Dictionary, now: float) -> void:
	if spot.is_empty():
		if not selection.is_empty():
			selection = {}
			queue_redraw()
		return
	selection = {"center": spot["center"], "radius": maxf(float(spot["radius"]), 6.0), "now": now}
	queue_redraw()


## The marker's shapes for a radius, at a time: [{kind: arc|ring|glow, from, to, radius, alpha}];
## pure, so a test can pin the motion.
static func shapes(radius: float, now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ring := maxf(radius * 1.6, 10.0)
	var breath := 0.5 + 0.5 * sin(now * BREATH)
	result.append({"kind": "glow", "radius": ring * 1.15, "alpha": 0.05 + 0.05 * breath})
	result.append({"kind": "ring", "radius": ring * (0.86 + 0.05 * breath), "alpha": 0.35 + 0.25 * breath})
	var angle := fmod(now * TURN, TAU)
	for tick in TICKS:
		var from := angle + tick * TAU / TICKS
		result.append({"kind": "arc", "from": from, "to": from + TAU / TICKS * 0.55, "radius": ring, "alpha": 0.95})
	return result


func _draw() -> void:
	if selection.is_empty():
		return
	var center: Vector2 = selection["center"]
	for shape in shapes(float(selection["radius"]), float(selection["now"])):
		var color := Color(COLOR, float(shape["alpha"]))
		match shape["kind"]:
			"glow":
				draw_circle(center, float(shape["radius"]), color)
			"ring":
				draw_arc(center, float(shape["radius"]), 0.0, TAU, 64, color, 1.0)
			"arc":
				draw_arc(center, float(shape["radius"]), float(shape["from"]), float(shape["to"]), 16, color, 2.0)

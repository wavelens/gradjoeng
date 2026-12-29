# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name KindIcon
extends RefCounted
## A small drawn glyph per kind of body, in the body's colour, for the list and the panels: the
## server a sun with rays, a worker a ring with a body on it, a slurm node a crescent moon, an
## evaluation a body with its orbit, a cache a stack, a substituter a beacon, a build a dot, an
## exec job a lit guest (a square with a dot), a merge queue a warp gate (a ring between two
## capped pylons). Drawn with the canvas primitives, no font, no image.

const ARC_STEPS := 18


## Draws the kind's glyph centred at `centre`, `size` wide.
static func draw(canvas: CanvasItem, kind: String, centre: Vector2, size: float, color: Color) -> void:
	var r := size * 0.5
	match kind:
		"sun":
			canvas.draw_circle(centre, r * 0.55, color)
			for index in 8:
				var a := index * TAU / 8.0
				canvas.draw_line(centre + Vector2.from_angle(a) * r * 0.72, centre + Vector2.from_angle(a) * r, color, 1.0, true)
		"worker":
			canvas.draw_arc(centre, r * 0.82, 0.0, TAU, 24, Color(color, 0.7), 1.0, true)
			canvas.draw_circle(centre + Vector2(0.0, -r * 0.82), r * 0.3, color)
		"moon":
			canvas.draw_colored_polygon(crescent(centre, r * 0.9), color)
		"evaluation":
			canvas.draw_circle(centre, r * 0.42, color)
			canvas.draw_polyline(ellipse(centre, r, r * 0.4, -0.45), Color(color, 0.7), 1.0, true)
		"cache":
			for row in 3:
				var top := centre.y - r * 0.85 + row * r * 0.62
				canvas.draw_rect(Rect2(centre.x - r * 0.8, top, r * 1.6, r * 0.42), Color(color, 0.55 + 0.2 * row))
		"beacon":
			var tip := centre + Vector2(0.0, -r * 0.2)
			canvas.draw_colored_polygon(PackedVector2Array([tip, centre + Vector2(-r * 0.7, r * 0.95), centre + Vector2(r * 0.7, r * 0.95)]), color)
			canvas.draw_arc(tip, r * 0.75, -PI * 0.8, -PI * 0.2, 10, Color(color, 0.8), 1.0, true)
		"build":
			canvas.draw_circle(centre, r * 0.38, color)
		"exec":
			canvas.draw_rect(Rect2(centre - Vector2.ONE * r * 0.7, Vector2.ONE * r * 1.4), Color(color, 0.8), false, 1.0)
			canvas.draw_circle(centre, r * 0.3, color)
		"queue":
			for side in [-1.0, 1.0]:
				canvas.draw_line(centre + Vector2(side * r * 0.9, -r * 0.8), centre + Vector2(side * r * 0.9, r * 0.9), color, 1.0, true)
				canvas.draw_circle(centre + Vector2(side * r * 0.9, -r * 0.85), r * 0.16, color)
			canvas.draw_arc(centre, r * 0.55, 0.0, TAU, 24, Color(color, 0.85), 1.0, true)
			canvas.draw_circle(centre, r * 0.22, Color(color, 0.6))
		"ship":
			canvas.draw_colored_polygon(PackedVector2Array([centre + Vector2(r * 0.95, 0.0), centre + Vector2(-r * 0.7, -r * 0.6), centre + Vector2(-r * 0.35, 0.0), centre + Vector2(-r * 0.7, r * 0.6)]), color)
		_:
			canvas.draw_rect(Rect2(centre - Vector2.ONE * r * 0.4, Vector2.ONE * r * 0.8), Color(color, 0.7), false, 1.0)


## A crescent: the disc of radius `r` less a disc of the same radius half a radius to the right.
static func crescent(centre: Vector2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var outer_from := acos(0.25)
	for index in ARC_STEPS + 1:
		var a := lerpf(outer_from, TAU - outer_from, float(index) / ARC_STEPS)
		points.append(centre + Vector2(cos(a), sin(a)) * r)
	var inner := centre + Vector2(r * 0.5, 0.0)
	var inner_from := acos(-0.25)
	for index in ARC_STEPS + 1:
		var a := lerpf(TAU - inner_from, inner_from, float(index) / ARC_STEPS)
		points.append(inner + Vector2(cos(a), sin(a)) * r)
	return points


static func ellipse(centre: Vector2, rx: float, ry: float, tilt: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in 25:
		var a := index * TAU / 24.0
		points.append(centre + Vector2(cos(a) * rx, sin(a) * ry).rotated(tilt))
	return points

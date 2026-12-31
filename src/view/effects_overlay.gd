# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EffectsOverlay
extends Control
## Draws the events' effects over their bodies in screen space, one drawing per effect name
## (BodyEffects.TABLE): a dim that shrinks, a bloom with a ring, fading ripples, an orbiting
## flare, a red flash that shakes, a pulse, a comet pass, a soft ping. It takes no mouse: the
## body under an effect keeps its hover and click.

## {effect, color, progress, center, radius} per effect drawn this frame.
var shapes: Array[Dictionary] = []
## The selection marker: {center, radius, now} for the highlighted body, {} for none.
var selection := {}

const SELECTION := Color("7fe7ff")
## The marker's ring turns this many radians a second; its glow breathes at this rate.
const SELECTION_TURN := 0.9
const SELECTION_BREATH := 2.4
const SELECTION_TICKS := 4


func _init() -> void:
	name = "EffectsOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The effects playing now, located on screen by `locate(kind, id) -> {center, radius}` ({} off
## screen or gone); the overlay redraws.
func show_effects(effects: BodyEffects, locate: Callable, now: float) -> void:
	var had := not shapes.is_empty()
	shapes.clear()
	for playing in effects.playing:
		var spot: Dictionary = locate.call(playing.kind, playing.id)
		if spot.is_empty():
			continue
		# a still screen: an effect is a ring that stands on its body for as long as it would play
		shapes.append({"effect": "" if Calm.on else playing.effect, "color": playing.color, "progress": 0.0 if Calm.on else playing.progress(now),
			"center": spot["center"], "radius": maxf(float(spot["radius"]), 6.0), "seed": float(playing.started)})
	if had or not shapes.is_empty():
		queue_redraw()  # an effect moves in every frame; with none, and none before, what is drawn stands


## The highlighted body (the one under the pointer, the list's row or the followed one), located on
## screen as {center, radius}; {} when nothing is picked. Drawn every frame: a ring of four turning
## ticks, a breathing inner ring and a soft glow, so the eye finds the selection.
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
static func selection_shapes(radius: float, now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ring := maxf(radius * 1.6, 10.0)
	now = Calm.beat(now)
	var breath := 0.5 + 0.5 * sin(now * SELECTION_BREATH)
	result.append({"kind": "glow", "radius": ring * 1.15, "alpha": 0.05 + 0.05 * breath})
	result.append({"kind": "ring", "radius": ring * (0.86 + 0.05 * breath), "alpha": 0.35 + 0.25 * breath})
	var angle := fmod(now * SELECTION_TURN, TAU)
	for tick in SELECTION_TICKS:
		var from := angle + tick * TAU / SELECTION_TICKS
		result.append({"kind": "arc", "from": from, "to": from + TAU / SELECTION_TICKS * 0.55, "radius": ring, "alpha": 0.95})
	return result


func _draw_selection() -> void:
	if selection.is_empty():
		return
	var c: Vector2 = selection["center"]
	for shape in selection_shapes(float(selection["radius"]), float(selection["now"])):
		var color := Color(SELECTION, float(shape["alpha"]))
		match shape["kind"]:
			"glow":
				draw_circle(c, float(shape["radius"]), color)
			"ring":
				draw_arc(c, float(shape["radius"]), 0.0, TAU, 64, color, 1.0)
			"arc":
				draw_arc(c, float(shape["radius"]), float(shape["from"]), float(shape["to"]), 16, color, 2.0)


func _draw() -> void:
	_draw_selection()
	for shape in shapes:
		var p: float = shape["progress"]
		var c: Vector2 = shape["center"]
		var r: float = shape["radius"]
		var color: Color = shape["color"]
		var seed: float = shape["seed"]
		match shape["effect"]:
			"dim_shrink":
				draw_circle(c, r * (1.7 - 0.9 * p), Color(0.0, 0.0, 0.02, 0.55 * (1.0 - p)))
				draw_arc(c, r * (2.2 - 1.4 * p), 0.0, TAU, 48, Color(color, 0.8 * (1.0 - p)), 1.5)
			"bloom_ring":
				draw_circle(c, r * (1.0 + 0.8 * p), Color(color, 0.35 * (1.0 - p)))
				draw_arc(c, r * (1.0 + 3.5 * p), 0.0, TAU, 64, Color(color, 1.0 - p), 2.5)
			"fade_ripple":
				draw_circle(c, r, Color(color, 0.25 * (1.0 - p)))
				for wave in 3:
					var q := fmod(p * 1.5 + wave / 3.0, 1.0)
					draw_arc(c, r * (1.0 + 4.0 * q), 0.0, TAU, 64, Color(color, (1.0 - q) * (1.0 - p) * 0.9), 1.5)
			"orbit_flare":
				var angle := p * TAU * 2.0 + seed
				var orbit := r * 1.9
				draw_arc(c, orbit, angle - 1.1, angle, 24, Color(color, 0.9 * (1.0 - p * 0.5)), 3.0)
				draw_arc(c, orbit, 0.0, TAU, 64, Color(color, 0.18 * (1.0 - p)), 1.0)
				draw_circle(c + Vector2.from_angle(angle) * orbit, 3.5, Color(1.0, 1.0, 0.9, 1.0 - p * 0.5))
			"flash_shake":
				var jitter := Vector2(sin(p * 97.0 + seed), cos(p * 71.0)) * 4.0 * (1.0 - p)
				var flash := 0.5 if sin(p * TAU * 4.0) > 0.0 else 0.2
				draw_circle(c + jitter, r * 1.3, Color(color, flash * (1.0 - p)))
				draw_arc(c + jitter, r * 1.9, 0.0, TAU, 48, Color(color, 0.9 * (1.0 - p)), 2.0)
			"pulse":
				var beat := 1.0 + 0.5 * absf(sin(p * TAU * 2.0))
				draw_circle(c, r * beat, Color(color, 0.22 * (1.0 - p)))
				draw_arc(c, r * beat * 1.3, 0.0, TAU, 48, Color(color, 0.9 * (1.0 - p)), 2.0)
			"comet":
				var direction := Vector2(1.0, -0.35).normalized()
				var span := r * 5.0 + 60.0
				var head := c + direction * (-span + 2.0 * span * p)
				for step in 8:
					var tail := head - direction * (step * 7.0)
					draw_circle(tail, 3.0 - step * 0.3, Color(color, (1.0 - step / 8.0) * 0.8 * (1.0 - absf(p - 0.5) * 1.6)))
				draw_arc(c, r * 1.4, 0.0, TAU, 48, Color(color, 0.5 * (1.0 - p)), 1.0)
			_:
				var fade := (1.0 - p) * (1.0 - p)
				draw_arc(c, r * (1.0 + 4.0 * p), 0.0, TAU, 48, Color(color, fade), 1.5)
				draw_circle(c, r * 0.6, Color(color, 0.3 * fade))

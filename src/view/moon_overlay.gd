# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MoonOverlay
extends Control
## Screen-space hover and click for the fleet moons and the substituters' beacons: a tooltip under
## the pointer with what the band's tiles and pucks show (for a beacon: its source and what came
## from it), a click on a moon selects the host.

signal host_selected(name: String)

## The fleet band (anything with `covers(point)`): a click on it is its own, never a moon's.
var band: Control = null

## Controls whose rectangle shields the view (the controls panel): a click or hover there picks no moon.
var shields: Array[Control] = []
## What the pointer is over since the last track: {kind: moon|beacon, id}, {} when nothing.
var hover := {}

const HIT := 7.0
const TOOLTIP := Color(0.05, 0.05, 0.1, 0.92)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.55)

var _spots: Array[Dictionary] = []
var _tooltip: Array[Dictionary] = []
var _tooltip_at := Vector2.ZERO
var _fleet := Fleet.new()
## The activity links and the world, for the evaluations a hovered moon builds for (the owner sets them).
var links: BuildLinks = null
var world: World = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Where the system's bodies are against their own origin (the galaxy's shift while a flight runs).
var shift := Vector3.ZERO


## Projects every moon, mote and beacon into the viewport; called once per frame after the view drew them.
func track(moons: FleetMoons, fleet: Fleet, camera: Camera3D, substituters: Substituters = null) -> void:
	_fleet = fleet
	_spots.clear()
	if not visible:
		hover = {}
		return
	if substituters:
		for entry in substituters.ordered():
			if not camera.is_position_behind(entry.position + shift):
				_spots.append({"center": camera.unproject_position(entry.position + shift), "radius": HIT * 1.5, "moon": null, "job": null, "source": entry})
	if moons == null:
		return
	for moon in moons.moons.values():
		if moon.alpha <= 0.0 or moon.host == null or camera.is_position_behind(moon.position + shift):
			continue
		var center := camera.unproject_position(moon.position + shift)
		var edge := camera.unproject_position(moon.position + shift + camera.global_basis.x * moon.size)
		_spots.append({"center": center, "radius": maxf(center.distance_to(edge), HIT), "moon": moon, "job": null})
		if moon.jobs <= 0 or not moons.labelled(moon):
			continue
		var jobs := fleet.jobs_on(moon.host)
		var motes := FleetMoons.motes(moon, moons.time)
		for index in mini(motes.size(), jobs.size()):
			if not camera.is_position_behind(motes[index] + shift):
				_spots.append({"center": camera.unproject_position(motes[index] + shift), "radius": HIT, "moon": moon, "job": jobs[index]})
	var mouse := get_viewport().get_mouse_position()
	var tooltip := tooltip_under(mouse)
	var changed := tooltip != _tooltip
	if changed:
		_tooltip = tooltip
		_tooltip_at = mouse
	if changed or not _tooltip.is_empty():
		queue_redraw()  # only the tooltip is drawn here: without one, and none before, nothing changes


## The spot under a point: the nearest mote within reach wins over the moon it circles.
func spot_under(point: Vector2) -> Dictionary:
	return nearest_spot(_spots, point)


static func nearest_spot(spots: Array[Dictionary], point: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for spot in spots:
		var distance := point.distance_to(spot["center"])
		if distance > spot["radius"] + 3.0:
			continue
		var mote := spot["job"] != null
		var best_mote: bool = not best.is_empty() and best["job"] != null
		if best.is_empty() or (mote and not best_mote) or (mote == best_mote and distance < best_distance):
			best = spot
			best_distance = distance
	return best


func tooltip_under(point: Vector2) -> Array[Dictionary]:
	var spot := spot_under(point) if not shielded(point) else {}
	hover = {}
	if spot.is_empty():
		return []
	if spot["job"] != null:
		hover = {"kind": "moon", "id": spot["moon"].name}
		return FleetPanel.job_tooltip(spot["job"])
	if spot.get("source") != null:
		hover = {"kind": "beacon", "id": spot["source"].id}
		return Substituters.tooltip(spot["source"])
	var moon: FleetMoons.Moon = spot["moon"]
	hover = {"kind": "moon", "id": moon.name}
	var lines := FleetPanel.host_tooltip(moon.host, _fleet.jobs_on(moon.host).size(), moon.shares)
	for line in Celestials.link_facts(world, links, "moon", moon.name) if links else PackedStringArray():
		lines.append({"text": line, "dim": false, "color": Palette.state("building")})
	return lines


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if shielded(event.position) or (band != null and band.covers(event.position)):
		return
	var spot := spot_under(event.position)
	if not spot.is_empty() and spot["moon"] != null:
		get_viewport().set_input_as_handled()
		host_selected.emit(spot["moon"].name)


func shielded(point: Vector2) -> bool:
	for shield in shields:
		if shield.visible and shield.get_global_rect().has_point(point):
			return true
	return false


func _draw() -> void:
	if _tooltip.is_empty():
		return
	var font := Hud.monospace()
	var row := font.get_height(FleetPanel.TOOLTIP_SIZE) + 2.0
	var width := 0.0
	for line in _tooltip:
		width = maxf(width, font.get_string_size(line["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FleetPanel.TOOLTIP_SIZE).x)
	var text_size := Vector2(width + FleetPanel.swatch_width(_tooltip), row * _tooltip.size())
	var box := Rect2(_tooltip_at + Vector2(14.0, 14.0), text_size + Vector2(14.0, 8.0))
	box.position.x = minf(box.position.x, get_viewport_rect().size.x - box.size.x - 4.0)
	box.position.y = minf(box.position.y, get_viewport_rect().size.y - box.size.y - 4.0)
	draw_rect(box, TOOLTIP)
	draw_rect(box, Color(DetectionOverlay.ACCENT, 0.6), false, 1.0)
	FleetPanel.draw_tooltip_lines(self, font, box, row, _tooltip)

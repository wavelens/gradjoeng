# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RingLabelOverlay
extends Control
## Screen-space labels on the activity rings of the moons in focus (RingLabels): per arc a dark
## pill with the state's word and its share in the arc's colour and a leader from the arc, placed
## against the ring as the camera projects it, so they read at any camera angle and in the tree
## view too, the text sized with the ring inside a readable range, fading with the focus. Nothing
## is drawn while no moon is in focus or fading out, while the ring is only a few pixels across,
## under a panel that shields the view or over the band. The owner tracks it once per frame after
## the view drew the moons.

const PILL := MoonOverlay.TOOLTIP
const PAD := Vector2(5.0, 2.0)
const LEADER_WIDTH := 1.5

var labels := RingLabels.new()
## Controls whose rectangle shields the view (the controls panel, the list): no label under them.
var shields: Array[Control] = []
## The fleet band (anything with `covers(point)`): no label over it.
var band: Control = null
## Where the system's bodies are against their own origin (the galaxy's shift while a flight runs).
var shift := Vector3.ZERO
var _entries: Array[Dictionary] = []
var _pill := StyleBoxFlat.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.set_corner_radius_all(4)
	_pill.set_border_width_all(1)


## A frame: the moons named are in focus (RingLabels.focus), and every moon whose labels show
## gets them placed against its ring on screen.
func track(moons: FleetMoons, camera: Camera3D, names: Array, dt: float) -> void:
	labels.focus(names, dt)
	var had := not _entries.is_empty()
	_entries.clear()
	if moons != null and camera != null and visible and labels.any():
		var font := Hud.monospace()
		for name in labels.shown():
			var moon: FleetMoons.Moon = moons.moons.get(name)
			if moon != null:
				_place(moon, camera, font)
	if had or not _entries.is_empty():
		queue_redraw()


## The labels placed this frame: [{text, color, alpha, size, from, to, rect}] in screen pixels.
func entries() -> Array[Dictionary]:
	return _entries


func _place(moon: FleetMoons.Moon, camera: Camera3D, font: Font) -> void:
	if moon.alpha <= 0.0:
		return
	var at: Vector3 = moon.position + shift
	if camera.is_position_behind(at):
		return
	var centre := camera.unproject_position(at)
	var reach := WorldView.moon_ring_radius(moon) * WorldView.ACTIVITY_OUTER
	var radius := centre.distance_to(camera.unproject_position(at + camera.global_basis.x * reach))
	if not RingLabels.shown_at(radius):
		return
	var alpha := labels.alpha_of(moon.name) * moon.alpha * TreeLayout.alpha("moon", moon.name)
	if alpha <= 0.0:
		return
	var arcs := labels.arcs_for(moon)
	var size := RingLabels.text_size(radius)
	var sizes := PackedVector2Array()
	for arc in arcs:
		sizes.append(font.get_string_size(arc["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size) + PAD * 2.0)
	var placed := RingLabels.place(arcs, radius, sizes, size * RingLabels.GAP)
	for index in arcs.size():
		var rect: Rect2 = placed[index]["rect"]
		rect.position += centre
		if _covered(rect):
			continue
		_entries.append({
			"text": arcs[index]["text"], "color": arcs[index]["color"], "alpha": alpha, "size": size,
			"from": centre + placed[index]["anchor"], "to": centre + placed[index]["leader"], "rect": rect,
		})


func _covered(rect: Rect2) -> bool:
	for shield in shields:
		if shield.visible and shield.get_global_rect().intersects(rect):
			return true
	return band != null and band.covers(Vector2(rect.position.x, rect.end.y))


func _draw() -> void:
	if _entries.is_empty():
		return
	var font := Hud.monospace()
	for entry in _entries:
		draw_line(entry["from"], entry["to"], Color(entry["color"], entry["alpha"] * 0.9), LEADER_WIDTH, true)
	for entry in _entries:
		var color: Color = entry["color"]
		var alpha: float = entry["alpha"]
		var rect: Rect2 = entry["rect"]
		var size: int = roundi(entry["size"])
		_pill.bg_color = Color(PILL, PILL.a * alpha)
		_pill.border_color = Color(color, alpha * 0.55)
		draw_style_box(_pill, rect)
		draw_string(font, rect.position + Vector2(PAD.x, PAD.y + font.get_ascent(size)), entry["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(color, alpha))

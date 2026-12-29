# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LabelPool
extends Node3D
## Reuses billboard labels across frames; labels not shown in a frame are hidden.

const FONT_SIZE := 48
const PIXEL_SIZE := 0.011
## A label's size follows its distance from the eye, so text stays screen-sized through zooms:
## the factor is 1 at the rig's resting distance and stays inside this range.
const SCALE_RANGE := Vector2(0.12, 8.0)

var eye := Vector3.ZERO
var reference := CameraRig.DISTANCE
## The labels' brightness (1 as drawn, less while the system is dimmed).
var dim := 1.0
var _labels: Array[Label3D] = []
var _used := 0


## The pixel-size factor for a label `distance` away from the eye.
static func scale_for(distance: float, reference_distance: float) -> float:
	return clampf(distance / maxf(reference_distance, 1e-3), SCALE_RANGE.x, SCALE_RANGE.y)


func begin() -> void:
	_used = 0


func show_text(text: String, at: Vector3, color: Color, scale_factor: float = 1.0) -> void:
	if _used == _labels.size():
		_labels.append(_create())
	var label := _labels[_used]
	label.text = text
	label.position = at
	label.modulate = Color(color.r * dim, color.g * dim, color.b * dim, color.a)
	label.outline_modulate = Color(0, 0, 0, color.a)
	label.pixel_size = PIXEL_SIZE * scale_factor * scale_for(at.distance_to(eye), reference)
	label.visible = true
	_used += 1


func commit() -> void:
	for i in range(_used, _labels.size()):
		_labels[i].visible = false


func _create() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = Hud.monospace()
	label.font_size = FONT_SIZE
	label.outline_size = 12
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label

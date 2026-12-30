# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WormholeView
extends MeshInstance3D
## The wormhole's mouth: a flat quad beneath the system, facing up at it, drawn by the wormhole
## shader. Hidden while the wormhole is dormant.

const SHADER := preload("res://src/shaders/wormhole.gdshader")


func _init() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	material_override = ShaderMaterial.new()
	material_override.shader = SHADER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## Places the mouth at `at`, `radius` wide when fully open, `bloom` (0..1) of the way open in
## `tint`, at `time` on the scene's clock and for its `exposure`.
func place(at: Vector3, radius: float, bloom: float, tint: Color, time: float, exposure: float) -> void:
	visible = bloom > 0.0
	if not visible:
		return
	position = at
	scale = Vector3.ONE * radius * SPREAD
	material_override.set_shader_parameter("bloom", bloom)
	material_override.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	material_override.set_shader_parameter("clock", time)
	material_override.set_shader_parameter("exposure", exposure)


## The quad's half-width against the mouth's radius (the petals reach past the rim).
const SPREAD := 1.15

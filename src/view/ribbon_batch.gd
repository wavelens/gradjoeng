# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name RibbonBatch
extends SpriteBatch
## Camera-facing segments (trails, links, dashes) as instances; the shader turns each into a quad facing the eye.


func _init(shader: Shader) -> void:
	super(shader, SpriteBatch.strip(1))


func trail(points: PackedVector3Array, color: Color, width: float, first: int = 0) -> void:
	var segments := points.size() - 1 - first
	for i in segments:
		var fade_from := float(i) / segments
		var fade_to := float(i + 1) / segments
		segment(points[first + i], points[first + i + 1], Color(color, color.a * fade_from), Color(color, color.a * fade_to), width * maxf(fade_from, 0.2), width * maxf(fade_to, 0.2), Vector2(fade_from, fade_to))


## A segment from `p_from` to `p_to`: its colours and widths at each end (the width in the
## shader's units: world units for most, screen pixels for the activity lanes), `along` the
## shader's UV.x at each end, `flag` a number the shader may read (model[3].y: the activity lane
## shader draws a segment flagged 1 solid, the rest dashed).
func segment(p_from: Vector3, p_to: Vector3, color_from: Color, color_to: Color, width_from: float, width_to: float = -1.0, along: Vector2 = Vector2(0, 1), flag: float = 0.0) -> void:
	var i := _count * STRIDE
	if i + STRIDE > _buffer.size():
		_buffer.resize(maxi(64, (_count + 1) * 2) * STRIDE)
	_count += 1
	_buffer[i] = p_from.x + offset.x
	_buffer[i + 1] = p_to.x + offset.x
	_buffer[i + 2] = width_from
	_buffer[i + 3] = along.y
	_buffer[i + 4] = p_from.y + offset.y
	_buffer[i + 5] = p_to.y + offset.y
	_buffer[i + 6] = width_from if width_to < 0.0 else width_to
	_buffer[i + 7] = flag
	_buffer[i + 8] = p_from.z + offset.z
	_buffer[i + 9] = p_to.z + offset.z
	_buffer[i + 10] = along.x
	_buffer[i + 11] = 0.0
	_buffer[i + 12] = color_from.r * dim
	_buffer[i + 13] = color_from.g * dim
	_buffer[i + 14] = color_from.b * dim
	_buffer[i + 15] = color_from.a
	_buffer[i + 16] = color_to.r
	_buffer[i + 17] = color_to.g
	_buffer[i + 18] = color_to.b
	_buffer[i + 19] = color_to.a


func dashed(from: Vector3, to: Vector3, color: Color, width: float, dash: float, gap: float) -> void:
	var length := from.distance_to(to)
	var start := 0.0
	while start < length:
		segment(from.lerp(to, start / length), from.lerp(to, minf(start + dash, length) / length), color, color, width)
		start += dash + gap

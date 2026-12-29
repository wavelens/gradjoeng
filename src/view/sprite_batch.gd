# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SpriteBatch
extends MultiMeshInstance3D
## Camera-facing instances (quads, or ribbon strips bent by the shader) drawn in one call; rebuilt every frame from a flat instance buffer.
## The instance data packs points and plain numbers into the instance matrix (a ribbon's two ends in
## the basis columns, its dash phase in the origin column; a comet's whole path in the basis), which
## a parent's translation would corrupt (it moves only the origin column), so the batch is top-level
## and draws in the world's space: `offset` (the view's place in the world, set_offset) is added to
## every point as it is written, and the culling bounds move with it.

const STRIDE := 20
const WORLD_BOUNDS := AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))

var _buffer := PackedFloat32Array()
## Where the batch's view sits in the world, added to every point written (see above).
var offset := Vector3.ZERO
var _count := 0


func _init(shader: Shader, mesh: Mesh = null) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	if mesh == null:
		mesh = QuadMesh.new()
		mesh.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	material_override = material
	top_level = true
	custom_aabb = WORLD_BOUNDS
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Moves the batch's points (and its culling bounds) to a view at `at` in the world.
func set_offset(at: Vector3) -> void:
	offset = at
	custom_aabb = AABB(WORLD_BOUNDS.position + at, WORLD_BOUNDS.size)


## `points` (a basis whose columns are points, as a comet's path) moved by `by`.
static func shifted_points(points: Basis, by: Vector3) -> Basis:
	return Basis(points.x + by, points.y + by, points.z + by)


static func strip(segments: int) -> ArrayMesh:
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in segments + 1:
		uvs.append_array([Vector2(float(i) / segments, 0.0), Vector2(float(i) / segments, 1.0)])
		if i < segments:
			indices.append_array([2 * i, 2 * i + 1, 2 * i + 3, 2 * i, 2 * i + 3, 2 * i + 2])
	var vertices := PackedVector3Array()
	vertices.resize(uvs.size())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The batch's brightness (1 as drawn, less while the system is dimmed).
var dim := 1.0


func begin() -> void:
	_count = 0


func add(p_at: Vector3, radius: float, color: Color, custom: Color = Color(0, 0, 0, 0)) -> void:
	var at := p_at + offset
	var i := _reserve()
	var size := radius * 2.0
	_buffer[i] = size
	_buffer[i + 1] = 0.0
	_buffer[i + 2] = 0.0
	_buffer[i + 3] = at.x
	_buffer[i + 4] = 0.0
	_buffer[i + 5] = size
	_buffer[i + 6] = 0.0
	_buffer[i + 7] = at.y
	_buffer[i + 8] = 0.0
	_buffer[i + 9] = 0.0
	_buffer[i + 10] = size
	_buffer[i + 11] = at.z
	_tint(i, color, custom)


## An instance with a frame (`basis`: vectors) at the point `origin`.
func add_frame(basis: Basis, origin: Vector3, color: Color, custom: Color = Color(0, 0, 0, 0)) -> void:
	_write(basis, origin + offset, color, custom)


## An instance whose matrix carries points (`path`: a basis whose columns are points, as a comet's)
## and plain numbers (`facts`, in the origin column, as a comet's tail, progress and size).
func add_path(path: Basis, facts: Vector3, color: Color, custom: Color = Color(0, 0, 0, 0)) -> void:
	_write(shifted_points(path, offset), facts, color, custom)


func _write(basis: Basis, origin: Vector3, color: Color, custom: Color) -> void:
	var i := _reserve()
	for row in 3:
		_buffer[i + row * 4] = basis.x[row]
		_buffer[i + row * 4 + 1] = basis.y[row]
		_buffer[i + row * 4 + 2] = basis.z[row]
		_buffer[i + row * 4 + 3] = origin[row]
	_tint(i, color, custom)


func _reserve() -> int:
	if (_count + 1) * STRIDE > _buffer.size():
		_buffer.resize(maxi(64, (_count + 1) * 2) * STRIDE)
	_count += 1
	return (_count - 1) * STRIDE


func _tint(i: int, color: Color, custom: Color) -> void:
	_buffer[i + 12] = color.r * dim
	_buffer[i + 13] = color.g * dim
	_buffer[i + 14] = color.b * dim
	_buffer[i + 15] = color.a
	_buffer[i + 16] = custom.r
	_buffer[i + 17] = custom.g
	_buffer[i + 18] = custom.b
	_buffer[i + 19] = custom.a


func mirror(source: SpriteBatch) -> void:
	_buffer = source._buffer
	_count = source._count
	commit()


func commit() -> void:
	var capacity := _buffer.size() / STRIDE
	if multimesh.instance_count != capacity:
		multimesh.instance_count = capacity
	if capacity > 0:
		multimesh.buffer = _buffer
	multimesh.visible_instance_count = _count

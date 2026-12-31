# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ActivityBatch
extends SpriteBatch
## The moons' activity rings: ring sprites in one call (SpriteBatch) whose arcs the ring shader
## reads from `facts`, a texture with a row of bytes per ring (FleetMoons.pack_activity: the ten
## shares, then the flash), the ring's row being its instance index. Bytes in a texture arrive
## exact on every renderer; the instance custom data does not (the Compatibility renderer keeps
## it as half floats, which hold eleven bits), so the shares do not travel there.

## A row of facts: ROW_TEXELS texels of four bytes.
const ROW_TEXELS := 4
const ROW_BYTES := ROW_TEXELS * 4

## The rings' facts, as the shader reads them (the material's `facts`).
var facts: ImageTexture
var _image: Image
var _rows_data := PackedByteArray()
var _rows := 0
## The facts as the texture last took them.
var _sent := PackedByteArray()


func begin() -> void:
	super.begin()
	_rows = 0


## A ring at `at`: its sprite radius, the pool's colour (alpha the moon's) and the row of facts
## the ring shader reads (FleetMoons.pack_activity, ROW_BYTES long).
func add_ring(at: Vector3, radius: float, color: Color, row: PackedByteArray) -> void:
	add(at, radius, color)
	var start := _rows * ROW_BYTES
	if _rows_data.size() < start + ROW_BYTES:
		_rows_data.resize(maxi(64, (_rows + 1) * 2) * ROW_BYTES)
	for i in mini(row.size(), ROW_BYTES):
		_rows_data[start + i] = row[i]
	for i in range(row.size(), ROW_BYTES):
		_rows_data[start + i] = 0
	_rows += 1


## How many rings the batch holds since begin.
func rings() -> int:
	return _rows


## The facts of ring `index`, as the shader reads them.
func row_of(index: int) -> PackedByteArray:
	return _rows_data.slice(index * ROW_BYTES, (index + 1) * ROW_BYTES)


func commit() -> void:
	super.commit()
	if _rows == 0:
		return
	var height := _rows_data.size() / ROW_BYTES
	if _image == null or _image.get_height() != height:
		_image = Image.create_from_data(ROW_TEXELS, height, false, Image.FORMAT_RGBA8, _rows_data)
		facts = ImageTexture.create_from_image(_image)
		material_override.set_shader_parameter("facts", facts)
	elif _rows_data != _sent:
		_image.set_data(ROW_TEXELS, height, false, Image.FORMAT_RGBA8, _rows_data)
		facts.update(_image)
	else:
		return  # the rings' facts are as the texture has them: nothing to upload
	_sent = _rows_data.duplicate()

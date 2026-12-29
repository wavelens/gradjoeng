# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CacheStack
extends Node3D
## A binary cache (a substituter) as a stack of platters on a spindle, in the band beside the
## instance's satellites: the same layer, a different shape, so the two kinds tell apart at a
## glance the way the list's glyphs do (a stack beside a bus with wings and a dish). The platters
## wear the source's own colour, the whole stack turns slowly, and the top platter lights as a
## substitution leaves the cache, the light sinking down the stack as it fades.

const DISCS := 3
const DISC_RADIUS := 0.42
const DISC_HEIGHT := 0.1
const DISC_GAP := 0.1
const SPINDLE := Color("8a8f98")
const SPIN := 0.35
const SIZE := 2.2
## The platters' glow at rest and when a substitution has just left.
const GLOW_REST := 0.12
const GLOW_LIT := 2.4

var _discs: Array[StandardMaterial3D] = []


func _init() -> void:
	var spindle := CylinderMesh.new()
	spindle.top_radius = 0.05
	spindle.bottom_radius = 0.05
	spindle.height = DISCS * (DISC_HEIGHT + DISC_GAP) + 0.12
	_part("Spindle", spindle, _metal(SPINDLE, 0.8, 0.5), Vector3.ZERO)
	for index in DISCS:
		var disc := CylinderMesh.new()
		disc.top_radius = DISC_RADIUS
		disc.bottom_radius = DISC_RADIUS
		disc.height = DISC_HEIGHT
		var material := _metal(Color.WHITE, 0.6, 0.35)
		material.emission_enabled = true
		_discs.append(material)
		_part("Disc%d" % index, disc, material, Vector3(0, (index - (DISCS - 1) / 2.0) * (DISC_HEIGHT + DISC_GAP), 0))


## How bright a platter glows: the top one carries the flash, the ones beneath a share of it that
## shrinks with the distance from the top, all a little lit at rest.
static func lit(disc: int, flash: float) -> float:
	var share := float(disc + 1) / DISCS
	return GLOW_REST + GLOW_LIT * flash * share * share


func place(at: Vector3, time: float, flash: float, tint: Color, size: float = SIZE) -> void:
	transform = Transform3D(Basis(Vector3.UP, time * SPIN).scaled(Vector3.ONE * size), at)
	for index in _discs.size():
		var material := _discs[index]
		material.albedo_color = Color(tint, 1.0)
		material.emission = Color(tint, 1.0)
		material.emission_energy_multiplier = lit(index, flash)


func _part(part_name: String, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	add_child(instance)
	return instance


static func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

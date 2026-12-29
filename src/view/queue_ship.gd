# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueShip
extends Node3D
## A queued pull request as a small ship (QueueShip; QueueBodies.Ship is its model): a hull with
## a nose cone, a rounded tail and a canopy blister, twin nacelles on struts with an engine at
## each tail and a third behind the hull, all cylinders, capsules, cones and spheres (no slab),
## opaque and depth-sorted as one body. The ship points along its own -Z: the view
## turns it nose-first at the gate's hub (ship_basis), level with the orbital plane, no roll.
## The hull wears the entry's state colour as a darkened metal lit by the scene (the sun, the
## gate's lamps), with only a faint self-light (EMISSION_REST; a flash lifts it), so it shades
## like a body and never blooms; the canopy glows a little; the engines glow at rest and flare
## with `thrust` (the ship's speed over THRUST_SPEED, see thrust_of) while the ship eases forward
## or warps, when the view also draws a wake behind them. In the flat view nothing glows.

## Hull (a cylinder with a rounded tail), nose cone, canopy, nacelles, struts and engines in
## the ship's own units. The cone's base is the hull's radius and sits on the cylinder's front
## face, so hull and nose meet on one circle; the tail cap is a sphere half inside the
## cylinder's back face; the canopy is a blister sunk into the hull; the engines are spheres
## half inside the nacelles' tails. Every part is opaque and writes depth (see place: only a
## fading ship turns transparent, and keeps writing depth), so the parts sort against each
## other like one body.
const HULL_RADIUS := 0.2
const HULL_LENGTH := 1.1
const NOSE_LENGTH := 0.6
const CANOPY_RADIUS := 0.1
const CANOPY_AT := Vector3(0.0, 0.14, -0.2)
const NACELLE_RADIUS := 0.065
const NACELLE_LENGTH := 0.6
const NACELLE_X := 0.34
const NACELLE_Z := 0.18
const NACELLE_Y := -0.05
const STRUT_RADIUS := 0.025
const ENGINE_RADIUS := 0.07
const TAIL_ENGINE_RADIUS := 0.1
## The hull's length from nose tip to tail engine, in its own units (the view's wake starts past it).
const LENGTH := HULL_LENGTH + NOSE_LENGTH + TAIL_ENGINE_RADIUS
## Emission energies (the scene's tonemap exposure multiplies them: EMISSION_REST stays well
## under the glow's threshold so the sun and the gate's lamps shade the hull, the engines glow
## at rest and bloom under thrust).
const EMISSION_REST := 0.03
const EMISSION_FLASH := 0.2
const CANOPY_LIGHT := 0.05
const ENGINE_REST := 0.12
const ENGINE_THRUST := 1.2
## The speed (world units a second) at which the engines reach full thrust.
const THRUST_SPEED := 4.0
const DARKEN := 0.45

var _hull: StandardMaterial3D
var _canopy: StandardMaterial3D
var _engines: StandardMaterial3D
var flat := false


func _init() -> void:
	_hull = _metal(0.5, 0.45)
	_canopy = _metal(0.9, 0.1)
	_engines = _metal(0.0, 0.6)
	var hull := CylinderMesh.new()
	hull.top_radius = HULL_RADIUS
	hull.bottom_radius = HULL_RADIUS
	hull.height = HULL_LENGTH
	hull.radial_segments = 20
	_part("Hull", hull, _hull, Vector3.ZERO, PI / 2.0)
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = HULL_RADIUS
	nose.height = NOSE_LENGTH
	nose.radial_segments = 20
	_part("Nose", nose, _hull, Vector3(0.0, 0.0, -(HULL_LENGTH + NOSE_LENGTH) / 2.0), -PI / 2.0)
	var tail := SphereMesh.new()
	tail.radius = HULL_RADIUS
	tail.height = HULL_RADIUS * 2.0
	tail.radial_segments = 20
	_part("Tail", tail, _hull, Vector3(0.0, 0.0, HULL_LENGTH / 2.0), 0.0)
	var canopy := SphereMesh.new()
	canopy.radius = CANOPY_RADIUS
	canopy.height = CANOPY_RADIUS * 2.0
	_part("Canopy", canopy, _canopy, CANOPY_AT, 0.0)
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		var nacelle := CapsuleMesh.new()
		nacelle.radius = NACELLE_RADIUS
		nacelle.height = NACELLE_LENGTH
		_part("Nacelle" + tag, nacelle, _hull, Vector3(side * NACELLE_X, NACELLE_Y, NACELLE_Z), PI / 2.0)
		var strut := CylinderMesh.new()
		strut.top_radius = STRUT_RADIUS
		strut.bottom_radius = STRUT_RADIUS
		strut.height = NACELLE_X - HULL_RADIUS * 0.4
		strut.radial_segments = 6
		var strut_node := _part("Strut" + tag, strut, _hull, Vector3(side * (NACELLE_X + HULL_RADIUS * 0.4) / 2.0, NACELLE_Y, NACELLE_Z), 0.0)
		strut_node.rotation.z = PI / 2.0
		var engine := SphereMesh.new()
		engine.radius = ENGINE_RADIUS
		engine.height = ENGINE_RADIUS * 2.0
		_part("Engine" + tag, engine, _engines, Vector3(side * NACELLE_X, NACELLE_Y, NACELLE_Z + NACELLE_LENGTH / 2.0), 0.0)
	var tail_engine := SphereMesh.new()
	tail_engine.radius = TAIL_ENGINE_RADIUS
	tail_engine.height = TAIL_ENGINE_RADIUS * 2.0
	_part("EngineTail", tail_engine, _engines, Vector3(0.0, 0.0, HULL_LENGTH / 2.0 + HULL_RADIUS * 0.9), 0.0)


## The ship's frame: nose (-Z) along `forward` (the way to the hub, or through it), level with
## the plane (up stays up: no roll, no pitch), `size` times its own units.
static func ship_basis(forward: Vector3, size: float = 1.0) -> Basis:
	var level := Vector3(forward.x, 0.0, forward.z)
	if level.length() < 1e-4:
		level = Vector3.FORWARD
	return Basis.looking_at(level.normalized(), Vector3.UP).scaled(Vector3.ONE * size)


## How hard the engines work for a ship moving at `speed`: 0 at rest, 1 from THRUST_SPEED up.
static func thrust_of(speed: float) -> float:
	return clampf(speed / THRUST_SPEED, 0.0, 1.0)


## The ship at `at` facing `forward`, `size` times its units, in its entry's `color` (the
## state's), `alpha` visible, lifted by `flash`, its engines at `thrust`.
func place(at: Vector3, forward: Vector3, size: float, color: Color, alpha: float, flash: float, thrust: float) -> void:
	transform = Transform3D(ship_basis(forward, size), at)
	visible = alpha > 0.01
	for material in [_hull, _canopy, _engines]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
	_hull.albedo_color = Color(color.darkened(DARKEN), alpha)
	_hull.emission = Color(color, 1.0)
	_hull.emission_energy_multiplier = 0.0 if flat else EMISSION_REST + EMISSION_FLASH * flash
	_canopy.albedo_color = Color(color.darkened(0.6), alpha)
	_canopy.emission = Color(color.lightened(0.5), 1.0)
	_canopy.emission_energy_multiplier = 0.0 if flat else CANOPY_LIGHT
	_engines.albedo_color = Color(color.lightened(0.3), alpha)
	_engines.emission = Color(color.lightened(0.4), 1.0)
	_engines.emission_energy_multiplier = 0.0 if flat else ENGINE_REST + ENGINE_THRUST * thrust + flash * 0.3


func set_flat(on: bool) -> void:
	flat = on


func _part(part_name: String, mesh: Mesh, material: Material, offset: Vector3, tilt: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	instance.rotation.x = tilt
	add_child(instance)
	return instance


static func _metal(metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.metallic = metallic
	material.roughness = roughness
	material.emission_enabled = true
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	return material

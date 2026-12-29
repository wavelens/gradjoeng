# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The pull request ship (QueueShip): its shape, its frame and its lights.


static func _meshes(node: Node) -> Dictionary:
	var found := {}
	for child in node.get_children():
		if child is MeshInstance3D:
			found[child.name] = child
		found.merge(_meshes(child))
	return found


func test_the_ship_is_a_hull_with_a_nose_a_canopy_twin_nacelles_and_three_engines_and_no_slab() -> void:
	var ship := QueueShip.new()
	var parts := _meshes(ship)
	for name in ["Hull", "Nose", "Tail", "Canopy", "NacelleL", "NacelleR", "StrutL", "StrutR", "EngineL", "EngineR", "EngineTail"]:
		check(parts.has(name), "has a %s" % name)
	for name in parts:
		check(not parts[name].mesh is BoxMesh, "%s is no box" % name)
	var nose: MeshInstance3D = parts["Nose"]
	var tail: MeshInstance3D = parts["EngineTail"]
	check(nose.position.z < 0.0 and tail.position.z > 0.0, "the nose points along -Z, the engines trail behind")
	check(nose.mesh.top_radius == 0.0, "the nose comes to a point")
	check(is_equal_approx(parts["NacelleL"].position.x, -parts["NacelleR"].position.x), "the nacelles sit either side")
	check(parts["Canopy"].position.y > 0.0, "the canopy rides on top")
	var hull: MeshInstance3D = parts["Hull"]
	check(hull.mesh is CylinderMesh and is_equal_approx(nose.mesh.bottom_radius, hull.mesh.top_radius), "the cone's base is the hull's radius")
	near(nose.position.z + nose.mesh.height / 2.0, hull.position.z - hull.mesh.height / 2.0, 1e-6, "and sits on the hull's front face: one circle, no lip")
	near(parts["Tail"].position.z, hull.position.z + hull.mesh.height / 2.0, 1e-6, "the tail cap rounds the back face")
	check(parts["Canopy"].position.y < QueueShip.HULL_RADIUS, "the canopy is sunk into the hull, a blister")
	for name in parts:
		var material: StandardMaterial3D = parts[name].material_override
		equal([material.transparency, material.depth_draw_mode], [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.DEPTH_DRAW_ALWAYS], "%s is opaque and writes depth" % name)
	ship.place(Vector3.ZERO, Vector3.FORWARD, 1.0, Color.WHITE, 0.5, 0.0, 0.0)
	equal([ship._hull.transparency, ship._hull.depth_draw_mode], [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.DEPTH_DRAW_ALWAYS], "a fading ship turns transparent and still writes depth")
	ship.place(Vector3.ZERO, Vector3.FORWARD, 1.0, Color.WHITE, 1.0, 0.0, 0.0)
	equal(ship._hull.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "opaque again when whole")
	ship.free()


func test_the_frame_points_the_nose_along_the_way_level_with_the_plane() -> void:
	var basis := QueueShip.ship_basis(Vector3(0.0, 0.0, 1.0), 3.0)
	check((basis * Vector3.FORWARD).normalized().is_equal_approx(Vector3(0.0, 0.0, 1.0)), "-Z goes the way asked")
	check(basis.y.normalized().is_equal_approx(Vector3.UP), "up stays up: no roll")
	near(basis.x.length(), 3.0, 1e-5, "scaled")
	var tilted := QueueShip.ship_basis(Vector3(1.0, 0.8, 0.0))
	check(is_zero_approx((tilted * Vector3.FORWARD).y), "a climbing way is levelled")
	check((QueueShip.ship_basis(Vector3.ZERO) * Vector3.FORWARD).is_equal_approx(Vector3.FORWARD), "no way: straight ahead")


func test_thrust_follows_the_speed() -> void:
	equal([QueueShip.thrust_of(0.0), QueueShip.thrust_of(QueueShip.THRUST_SPEED / 2.0), QueueShip.thrust_of(QueueShip.THRUST_SPEED * 3.0)], [0.0, 0.5, 1.0])


func test_the_hull_shades_the_engines_flare_and_the_flat_view_glows_not_at_all() -> void:
	var ship := QueueShip.new()
	var color := Color("ffd27f")
	ship.place(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 0.0, -1.0), 3.0, color, 1.0, 0.0, 0.0)
	equal(ship.position, Vector3(1.0, 2.0, 3.0))
	check(ship.visible)
	var hull: StandardMaterial3D = ship._hull
	var engines: StandardMaterial3D = ship._engines
	check(hull.albedo_color.r < color.r, "the hull is the state colour darkened, lit by the scene")
	near(hull.emission_energy_multiplier, QueueShip.EMISSION_REST, 1e-6, "a faint self-light at rest")
	check(QueueShip.EMISSION_REST * WorldView.SHOW_EXPOSURE < 1.1, "under the glow's threshold after the show's exposure")
	near(engines.emission_energy_multiplier, QueueShip.ENGINE_REST, 1e-6)
	ship.place(Vector3.ZERO, Vector3.FORWARD, 3.0, color, 1.0, 0.0, 1.0)
	near(engines.emission_energy_multiplier, QueueShip.ENGINE_REST + QueueShip.ENGINE_THRUST, 1e-6, "full thrust flares the engines")
	ship.place(Vector3.ZERO, Vector3.FORWARD, 3.0, color, 0.0, 0.0, 0.0)
	check(not ship.visible, "gone when faded")
	ship.set_flat(true)
	ship.place(Vector3.ZERO, Vector3.FORWARD, 3.0, color, 1.0, 1.0, 1.0)
	equal([hull.emission_energy_multiplier, engines.emission_energy_multiplier], [0.0, 0.0], "nothing glows in the flat view")
	ship.free()

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func _origin_of(batch: SpriteBatch, index: int) -> Vector3:
	var i := index * SpriteBatch.STRIDE
	return Vector3(batch._buffer[i + 3], batch._buffer[i + 7], batch._buffer[i + 11])


func _column_of(batch: SpriteBatch, index: int, column: int) -> Vector3:
	var i := index * SpriteBatch.STRIDE
	return Vector3(batch._buffer[i + column], batch._buffer[i + 4 + column], batch._buffer[i + 8 + column])


func test_a_batch_draws_in_the_world_at_its_views_place_so_a_parents_move_never_tears_its_points() -> void:
	var batch := SpriteBatch.new(preload("res://src/shaders/glow.gdshader"))
	check(batch.top_level, "the batch ignores its parent's transform (it would move only the origin column)")
	batch.begin()
	batch.add(Vector3(1, 2, 3), 0.5, Color.WHITE)
	equal(_origin_of(batch, 0), Vector3(1, 2, 3), "at the origin a point is as given")
	batch.set_offset(Vector3(240, 0, 0))
	equal(batch.custom_aabb.position, SpriteBatch.WORLD_BOUNDS.position + Vector3(240, 0, 0), "the culling bounds move with the view")
	batch.begin()
	batch.add(Vector3(1, 2, 3), 0.5, Color.WHITE)
	batch.add_frame(Basis.from_scale(Vector3(4, 1, 4)), Vector3(5, 0, 5), Color.WHITE)
	batch.add_path(Basis(Vector3.ZERO, Vector3(10, 5, 0), Vector3(20, 0, 0)), Vector3(0.3, 0.5, 0.1), Color.WHITE)
	equal(_origin_of(batch, 0), Vector3(241, 2, 3), "a point moves to the view's place")
	equal([_origin_of(batch, 1), _column_of(batch, 1, 0)], [Vector3(245, 0, 5), Vector3(4, 0, 0)], "a frame's anchor moves, its vectors do not")
	equal([_column_of(batch, 2, 0), _column_of(batch, 2, 1), _column_of(batch, 2, 2), _origin_of(batch, 2)], [Vector3(240, 0, 0), Vector3(250, 5, 0), Vector3(260, 0, 0), Vector3(0.3, 0.5, 0.1)], "a path's points move, its numbers do not")
	batch.free()


func test_a_ribbons_two_ends_move_with_the_view_and_its_dash_phase_does_not() -> void:
	var ribbons := RibbonBatch.new(preload("res://src/shaders/ribbon.gdshader"))
	ribbons.set_offset(Vector3(0, 0, -480))
	ribbons.begin()
	ribbons.segment(Vector3(1, 0, 0), Vector3(2, 0, 0), Color.WHITE, Color.WHITE, 0.1, 0.2, Vector2(0.25, 0.75))
	equal([_column_of(ribbons, 0, 0), _column_of(ribbons, 0, 1)], [Vector3(1, 0, -480), Vector3(2, 0, -480)], "both ends")
	for pair in [[2, 0.1], [6, 0.2], [10, 0.25], [3, 0.75]]:
		near(ribbons._buffer[pair[0]], pair[1], 1e-6, "the widths and the phase as given")
	ribbons.free()


func test_a_view_hands_its_place_to_every_batch_and_a_system_hands_the_view_its_own() -> void:
	var view := WorldView.new()
	view.set_origin(Vector3(240, 0, 0))
	for batch in [view.glows, view.activity, view.bodies, view.ribbons, view.links, view.comets, view.comet_heads, view.orbits, view.prominences]:
		equal(batch.offset, Vector3(240, 0, 0))
	view.free()
	var galaxy := Node3D.new()
	galaxy.position = Vector3(-240, 0, 0)
	var star := StarSystem.new(2)
	galaxy.add_child(star)
	(Engine.get_main_loop() as SceneTree).root.add_child(galaxy)
	star.draw(Vector3(0, 10, 80), false)
	equal(star.view.ribbons.offset, StarSystem.offset_of(2) + galaxy.position, "the system's place in the galaxy, as the galaxy's flight has moved it")
	galaxy.get_parent().remove_child(galaxy)
	galaxy.free()

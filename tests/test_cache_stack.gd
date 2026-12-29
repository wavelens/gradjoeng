# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_a_cache_stack_is_platters_on_a_spindle_standing_upright_in_the_band() -> void:
	var stack := CacheStack.new()
	var at := Bodies.band_slot(0, 1, false)
	stack.place(at, 2.0, 0.0, Color("ff9ee0"))
	equal(stack.position, at)
	check(stack.basis.y.normalized().is_equal_approx(Vector3.UP), "upright, not turned to the sun like a satellite")
	var names := stack.get_children().map(func(part: Node) -> String: return part.name)
	equal(names.filter(func(part_name: String) -> bool: return part_name.begins_with("Disc")).size(), CacheStack.DISCS, "three platters")
	check("Spindle" in names, "on a spindle")
	check(names.filter(func(part_name: String) -> bool: return part_name.begins_with("Panel") or part_name == "Dish").is_empty(), "no wings or dish: not the satellite's shape")
	var satellite := Satellite.new()
	var satellite_names := satellite.get_children().map(func(part: Node) -> String: return part.name)
	check(satellite_names.filter(func(part_name: String) -> bool: return part_name.begins_with("Disc")).is_empty(), "and the satellite has no platters")
	satellite.free()
	stack.place(at, 3.0, 0.0, Color("ff9ee0"))
	check(not stack.basis.x.is_equal_approx(Basis(Vector3.UP, 2.0 * CacheStack.SPIN).scaled(Vector3.ONE * CacheStack.SIZE).x), "it turns with time")
	stack.free()


func test_the_top_platter_lights_as_a_substitution_leaves_and_the_light_sinks_with_the_fade() -> void:
	var top := CacheStack.DISCS - 1
	check(CacheStack.lit(top, 1.0) > CacheStack.lit(top, 0.0) * 5.0, "a streak lights the top platter")
	check(CacheStack.lit(top, 1.0) > CacheStack.lit(0, 1.0), "brighter than the bottom one")
	near(CacheStack.lit(0, 0.0), CacheStack.GLOW_REST, 1e-6, "a little lit at rest")
	var stack := CacheStack.new()
	stack.place(Vector3.ZERO, 0.0, 1.0, Color("7fffb5"))
	var lit: StandardMaterial3D = stack.get_node("Disc%d" % top).material_override
	equal(lit.emission, Color("7fffb5"), "in the source's own colour")
	near(lit.emission_energy_multiplier, CacheStack.lit(top, 1.0), 1e-6)
	stack.free()

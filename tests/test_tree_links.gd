# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}, {"name": "x86-2", "arch": "x86_64"}], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "node": "x86-2", "evaluations": [{"id": "e1", "build": "b1", "name": "thing"}]}]})


func test_the_lit_bodies_are_the_hovered_and_the_held_and_a_stale_selection_lights_nothing() -> void:
	equal(Focus.lit("", "", "", ""), {"evaluations": [], "nodes": []})
	equal(Focus.lit("x86-2", "", "", ""), {"evaluations": [], "nodes": ["x86-2"]}, "the moon under the pointer")
	equal(Focus.lit("", "x86-2", "", ""), {"evaluations": [], "nodes": ["x86-2"]}, "its row in the tree")
	equal(Focus.lit("x86-2", "x86-2", "", "moon:x86-2"), {"evaluations": [], "nodes": ["x86-2"]}, "once")
	equal(Focus.lit("", "", "", "moon:x86-0"), {"evaluations": [], "nodes": ["x86-0"]}, "the held moon")
	equal(Focus.lit("", "", "e2", "evaluation:e1"), {"evaluations": ["e2", "e1"], "nodes": []}, "the hovered and the held evaluation")
	equal(Focus.lit("", "", "", "worker:w1"), {"evaluations": [], "nodes": []}, "a held worker lights no link")


func test_a_link_lit_in_the_solar_system_draws_no_line_in_the_tree_until_a_row_is_hovered() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet(), 0.0)
	var links := BuildLinks.new()
	links.observe(fleet(), {"e1": true}, 0.0)
	links.update(BuildLinks.FADE_IN)
	var held := Focus.lit("", "", "", "moon:x86-2")
	links.light(held["evaluations"], held["nodes"])
	equal(TreeLayout.link_lines(links, moons).size(), 1, "the host followed in the solar system lights its link")
	var released := Focus.lit("", "", "", "")
	links.light(released["evaluations"], released["nodes"])
	equal(TreeLayout.link_lines(links, moons), [], "the focus released (the host may still be the controls' selection): the tree draws no line")
	var hovered := Focus.lit("", "x86-2", "", "")
	links.light(hovered["evaluations"], hovered["nodes"])
	equal(TreeLayout.link_lines(links, moons).size(), 1, "the row under the pointer: its line")
	var left := Focus.lit("", "", "", "")
	links.light(left["evaluations"], left["nodes"])
	equal(TreeLayout.link_lines(links, moons), [], "the pointer gone: the line with it")


func test_a_second_click_on_the_followed_moon_releases_the_focus_and_the_selection_together() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.systems.append(StarSystem.new(0))
	main.system.fleet_moons = FleetMoons.new()
	main.fleet_moons.observe(fleet(), 0.0)
	main._click_body("moon", "x86-2")
	equal([main.focus.kind, main.focus.id, main.selected_host], ["moon", "x86-2", "x86-2"], "a click follows the moon and selects its host")
	main._update_highlight_key_for_test()
	equal(main._focus_lit()["nodes"], ["x86-2"], "its links are lit")
	main._click_body("moon", "x86-2")
	equal([main.focus.active(), main.selected_host], [false, ""], "a second click releases both")
	main._update_highlight_key_for_test()
	equal(main._focus_lit()["nodes"], [], "and nothing stays lit")
	main.free()


func test_the_tree_ring_fits_its_row_and_its_glyph_sits_under_it() -> void:
	equal(TreeLayout.RING_REACH, WorldView.ACTIVITY_REACH, "the same reach as in the solar system")
	TreeLayout.pitch = TreeLayout.PITCH_MAX
	near(TreeLayout.ring_pixels(TreeLayout.MOON_PIXELS.y), TreeLayout.RING_SHARE * TreeLayout.PITCH_MAX, 1e-6, "the biggest moon's ring is capped by the pitch")
	near(TreeLayout.ring_pixels(2.0), 4.0, 1e-6, "a small one keeps its reach")
	TreeLayout.pitch = TreeLayout.PITCH_MIN
	var ring := TreeLayout.ring_pixels(TreeLayout.MOON_PIXELS.y)
	check(2.0 * ring < TreeLayout.PITCH_MIN, "two rows apart by the tightest pitch: their rings never touch")
	check(TreeLayout.glyph_pixels(TreeLayout.MOON_PIXELS.y) <= ring * TreeLayout.RING_CLEAR, "the glyph sits inside the ring's band")
	check(TreeLayout.glyph_pixels(2.0) == 2.0, "a small glyph is untouched")
	TreeLayout.clear()
	equal(TreeLayout.pitch, TreeLayout.PITCH_MAX, "clear resets the pitch")
	var moon := FleetMoons.Moon.new()
	moon.size = FleetMoons.SIZE_MAX
	moon.scale = 1.0
	TreeLayout.blend = 1.0
	TreeLayout.unit = 1.0
	TreeLayout.pitch = TreeLayout.PITCH_MIN
	near(WorldView.moon_ring_radius(moon), TreeLayout.RING_SHARE * TreeLayout.PITCH_MIN, 1e-4, "in the tree the view draws the ring at the capped size")
	check(WorldView.moon_radius(moon) <= WorldView.moon_ring_radius(moon) * TreeLayout.RING_CLEAR + 1e-6, "and the moon inside it")
	TreeLayout.blend = 0.0
	TreeLayout.clear()
	near(WorldView.moon_ring_radius(moon), FleetMoons.SIZE_MAX * WorldView.ACTIVITY_REACH, 1e-6, "in the solar system the ring keeps its reach")

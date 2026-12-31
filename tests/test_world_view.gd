# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_planet_seed_is_stable_per_worker_and_in_unit_range() -> void:
	var seeds := ["w1", "w2", "w3"].map(WorldView.planet_seed)
	equal(WorldView.planet_seed("w1"), seeds[0])
	check(seeds.all(func(s: float): return s >= 0.0 and s < 1.0), "unit range")
	check(seeds[0] != seeds[1] and seeds[1] != seeds[2], "distinct worlds")


func test_reconnecting_link_strikes_like_a_halogen_lamp() -> void:
	var samples := range(85).map(func(i): return WorldView.flicker(i / 100.0))
	check(samples.has(0.0), "dark gaps while striking")
	check(samples.any(func(level): return level > 1.0), "bright strikes")
	for progress in [0.85, 0.9, 1.0]:
		equal(WorldView.flicker(progress), 1.0, "steady at %s" % progress)
	equal(WorldView.flicker(0.3), WorldView.flicker(0.3), "same strike pattern every time")


func test_a_fleet_moon_wears_an_activity_ring_and_solid_motes_and_no_glow() -> void:
	var moon := FleetMoons.Moon.new()
	moon.name = "host-a"
	moon.pool = "x86"
	moon.ring = 1
	moon.lit = 1.0
	moon.jobs = 12
	moon.flash = 0.5
	moon.shares = PackedFloat32Array([0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0])
	var facts := WorldView.activity_of(moon)
	equal(facts, FleetMoons.pack_activity(moon.shares, 0.5), "the shares and the flash, packed as the ring shader's row of bytes")
	var view := WorldView.new()
	view._ready()
	check(view.activity.get_parent() == view and view.activity.visible, "the ring batch is the view's")
	check(view.activity is ActivityBatch, "a batch that carries the rings' facts")
	var world := World.new()
	view.draw(world, Vector3(0, 0, 80))
	var glows_alone: int = view.glows._count
	var bodies_alone: int = view.bodies._count
	var moons := FleetMoons.new()
	moons.pools = ["x86"] as Array[String]
	moon.alpha = 1.0
	moon.jobs = 2
	moons.moons[moon.name] = moon
	moons.selected = moon.name
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.activity._count, 1, "one ring for the moon")
	equal(view.activity.multimesh.visible_instance_count, 1, "and it is committed to the mesh")
	equal(view.activity.rings(), 1)
	equal(view.activity.row_of(0), facts, "the ring's row of facts is the moon's shares and flash")
	var material: ShaderMaterial = view.activity.material_override
	equal(material.get_shader_parameter("facts"), view.activity.facts, "the facts texture is the ring shader's")
	equal(view.activity.facts.get_width(), ActivityBatch.ROW_TEXELS)
	check(view.activity.facts.get_height() >= 1, "a row per ring at least")
	equal(Array(view.activity.facts.get_image().get_data().slice(0, FleetMoons.ROW_BYTES)), Array(facts), "row 0 of the texture holds the moon's facts")
	equal(view.glows._count, glows_alone, "no glow for the moon, its motes or its selection")
	equal(view.bodies._count, bodies_alone + 2, "a solid mote per running job")
	view.free()


func test_the_activity_ring_undoes_the_show_environment_exposure_and_keeps_its_colours_flat() -> void:
	var view := WorldView.new()
	view._ready()
	var material: ShaderMaterial = view.activity.material_override
	near(view._show_environment.tonemap_exposure, WorldView.SHOW_EXPOSURE, 1e-5, "the show environment's exposure is the view's constant")
	near(material.get_shader_parameter("exposure"), WorldView.SHOW_EXPOSURE, 1e-5, "the ring divides by it, so its arcs reach the tonemapper at the palette's strength")
	equal(material.get_shader_parameter("flatness"), 0.0)
	view.set_flat(true)
	equal(material.get_shader_parameter("exposure"), 1.0, "the flat view's environment has no exposure")
	equal(material.get_shader_parameter("flatness"), 1.0)
	view.set_flat(false)
	near(material.get_shader_parameter("exposure"), WorldView.SHOW_EXPOSURE, 1e-5)
	view.free()


func test_the_rings_facts_keep_a_row_per_moon_and_grow_with_the_fleet() -> void:
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	var moons := FleetMoons.new()
	moons.pools = ["x86"] as Array[String]
	var count := 70
	for index in count:
		var moon := FleetMoons.Moon.new()
		moon.name = "host-%d" % index
		moon.pool = "x86"
		moon.alpha = 1.0
		moon.shares = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
		moon.shares[index % 10] = 0.5
		moon.flash = float(index) / count
		moons.moons[moon.name] = moon
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.activity.rings(), count, "a ring per moon")
	check(view.activity.facts.get_height() >= count, "the facts texture has a row for each")
	var data := view.activity.facts.get_image().get_data()
	var drawn := 0
	for moon in moons.moons.values():
		var row := data.slice(drawn * FleetMoons.ROW_BYTES, (drawn + 1) * FleetMoons.ROW_BYTES)
		equal(row, FleetMoons.pack_activity(moon.shares, moon.flash), "row %d is %s's" % [drawn, moon.name])
		drawn += 1
	var texture := view.activity.facts
	view.draw(world, Vector3(0, 0, 80), moons)
	check(view.activity.facts == texture, "the same texture is updated while the fleet keeps its size")
	moons.moons.clear()
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.activity.rings(), 0, "no moons, no rings")
	view.free()


func test_a_source_folded_into_a_cache_body_leaves_no_stack_behind() -> void:
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	world.substituters.observe("a.example", "upstream", 0.0)
	world.substituters.observe("b.example", "upstream", 0.0)
	view.draw(world, Vector3(0, 0, 80))
	equal(view.stacks.keys(), ["a.example", "b.example"], "a stack per source")
	check(view.stacks["a.example"].visible and view.stacks["b.example"].visible, "both stacks shown")
	world.substituters.fold("b.example", "c1")
	view.draw(world, Vector3(0, 0, 80))
	equal([view.stacks["a.example"].visible, view.stacks["b.example"].visible], [true, false], "the folded source's stack leaves the view with its label")
	world.substituters.observe("c.example", "upstream", 1.0)
	view.draw(world, Vector3(0, 0, 80))
	equal([view.stacks["a.example"].visible, view.stacks["b.example"].visible, view.stacks["c.example"].visible], [true, false, true])
	view.free()


func test_an_activity_link_is_a_ribbon_with_packets_lit_links_mark_their_ends_and_the_tree_has_none() -> void:
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(0.1)
	var fleet := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}, {"name": "x86-1", "arch": "x86_64"}], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "node": "x86-0", "evaluations": [{"id": "e1", "build": "b1", "name": "a"}]},
		{"id": "2", "name": "Nix Build - b.drv", "state": "running", "node": "x86-1", "evaluations": [{"id": "e1", "build": "b2", "name": "b", "shared": true}]},
		{"id": "3", "name": "Nix Build - c.drv", "state": "running", "node": "x86-9", "evaluations": [{"id": "e1", "build": "b3", "name": "c"}]}]})
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	moons.update(0.05)
	view.draw(world, Vector3(0, 0, 80), moons)
	var ribbons_alone: int = view.ribbons._count
	var links_alone: int = view.links._count
	var lanes_alone: int = view.activity_lanes._count
	var links := BuildLinks.new()
	links.observe(fleet, world.evaluations, 0.0)
	for i in 40:
		links.update(0.05)
	view.build_links = links
	world.time = 0.3
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.activity_lanes._count, lanes_alone + 4, "a guide and a dashed lane per link whose node the view has (the third job's node is no moon)")
	equal(view.ribbons._count, ribbons_alone, "nothing of a link in the ribbons batch (its shader adds and blooms)")
	equal(view.links._count, links_alone, "the server's own links keep their batch")
	var moon: FleetMoons.Moon = moons.moons["x86-0"]
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	var periods: float = evaluation.position.distance_to(moon.position) / LinkDashes.period_for(WorldView.moon_radius(moon) * WorldView.ACTIVITY_REACH)
	var guide := lanes_alone * SpriteBatch.STRIDE
	var lane := (lanes_alone + 1) * SpriteBatch.STRIDE
	equal([view.activity_lanes._buffer[guide + 7], view.activity_lanes._buffer[lane + 7]], [1.0, 0.0], "the guide is flagged solid, the lane dashed")
	near(view.activity_lanes._buffer[lane + 3], periods, 1e-3, "the lane counts its dash periods along it, from the evaluation")
	near(view.activity_lanes._buffer[lane + 10], 0.0, 1e-6)
	equal([view.activity_lanes._buffer[lane + 2], view.activity_lanes._buffer[lane + 6]], [WorldView.ACTIVITY_DASH_PIXELS, WorldView.ACTIVITY_DASH_PIXELS], "the dashes are a few screen pixels wide, whatever the moon's size")
	near(view.activity_lanes._buffer[guide + 2], WorldView.ACTIVITY_DASH_PIXELS * WorldView.ACTIVITY_GUIDE_WIDTH, 1e-6, "the guide thinner")
	check(view.activity_lanes._buffer[lane + 15] <= 1.0, "the lane's alpha at rest is under one")
	near(view.activity_lanes.material_override.get_shader_parameter("offset"), LinkDashes.phase(0.3), 1e-6, "the dashes march with the world's time")
	equal(view.activity_lanes.material_override.get_shader_parameter("fill"), LinkDashes.FILL)
	equal(view.activity_lanes.material_override.get_shader_parameter("exposure"), WorldView.SHOW_EXPOSURE, "the lane undoes the show's exposure, as the ring does")
	view.set_flat(true)
	equal(view.activity_lanes.material_override.get_shader_parameter("exposure"), 1.0, "none in the tree")
	view.set_flat(false)
	links.light(["e1"], [])
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.ribbons._count, ribbons_alone + 2 * WorldView.MARK_SEGMENTS, "lit: a mark around each node at the far end")
	near(view.activity_lanes._buffer[lane + 2], WorldView.ACTIVITY_LIT_PIXELS, 1e-5, "a lit lane is wider, still in pixels")
	links.light([], ["x86-0"])
	view.draw(world, Vector3(0, 0, 80), moons)
	equal(view.ribbons._count, ribbons_alone + WorldView.MARK_SEGMENTS, "a lit node marks the evaluation once")
	TreeLayout.blend = 1.0
	view.draw(world, Vector3(0, 0, 80), moons)
	equal([view.links._count, view.activity_lanes._count], [0, 0], "in the tree the lanes are empty")
	TreeLayout.blend = 0.0
	TreeLayout.clear()
	view.free()


func test_a_switch_between_the_views_clears_the_other_views_lines_at_once() -> void:
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(0.1)
	var fleet := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "node": "x86-0", "evaluations": [{"id": "e1", "build": "b1", "name": "a"}]}]})
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	moons.update(0.05)
	var links := BuildLinks.new()
	links.observe(fleet, world.evaluations, 0.0)
	links.update(0.1)
	links.light(["e1"], [])
	view.build_links = links
	view.draw(world, Vector3(0, 0, 80), moons)
	check(view.ribbons._count > 0 and view.activity_lanes._count > 0, "lines in the solar system (the lanes, and the lit link's mark in the ribbons)")
	view.set_flat(true)
	equal([view.ribbons._count, view.activity_lanes._count, view.links._count], [0, 0, 0], "the switch empties the line batches at once")
	equal([view.ribbons.multimesh.visible_instance_count, view.activity_lanes.multimesh.visible_instance_count, view.links.multimesh.visible_instance_count], [0, 0, 0], "and the meshes show none")
	equal([view.ribbons.visible, view.links.visible, view.activity_lanes.visible], [false, false, false], "hidden in the tree")
	view.draw(world, Vector3(0, 0, 80), moons)
	equal([view.ribbons._count, view.activity_lanes._count, view.links._count], [0, 0, 0], "the tree's frames draw none, even before the blend has moved")
	view.set_flat(false)
	view.draw(world, Vector3(0, 0, 80), moons)
	check(view.activity_lanes._count > 0 and view.links.visible, "back in the solar system the lines return on the next frame")
	view.free()


func test_the_trees_sun_is_a_screen_aligned_disc_not_the_sphere() -> void:
	var view := WorldView.new()
	var root: Node = Engine.get_main_loop().root
	root.add_child(view)
	var world := World.new()
	view.draw(world, Vector3(0, 0, 80))
	check(view.sun.visible, "the solar system shows the sun's sphere")
	var spheres_only: int = view.bodies._count
	view.set_flat(true)
	view.draw(world, Vector3(0, 0, 80))
	check(not view.sun.visible, "the tree hides the sphere: off the camera's axis it would project as a shifted ellipse")
	equal(view.bodies._count, spheres_only + 1, "and draws the sun as one disc of the bodies batch (a billboard in the view plane, a true circle anywhere on screen)")
	view.set_flat(false)
	view.draw(world, Vector3(0, 0, 80))
	check(view.sun.visible, "and back")
	root.remove_child(view)
	view.free()


## The lines the view draws of the planner for `document` (a feed) on a system of three workers
## and the feed's hosts as moons, some frames in.
func _planner_lines(document: Dictionary) -> int:
	var fleet := Fleet.parse(document)
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 10.0, "w2": 20.0, "w3": 30.0}))
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	var show := SolverShow.new()
	show.observe(fleet.solver, 0.0, fleet.hosts)
	for frame in 80:
		world.update(0.1)
		moons.update(0.1)
		show.update(0.1, world.time)
	var spots := {}
	for mark in show.host_marks.values():
		if not spots.has(mark.pool):
			spots[mark.pool] = []
		spots[mark.pool].append(moons.moons[mark.host].position)
	show.place_hosts(spots, world.worker_ring, World.server_position(), 0.1)
	var view := WorldView.new()
	view._ready()
	view.solver = show
	view.draw(world, Vector3(0, 60, 120), moons)
	var lines: int = view.ribbons._count
	view.free()
	return lines


func test_the_planner_shows_on_the_hosts_of_its_pools_and_only_a_resize_adds_marks() -> void:
	var suite: Script = load("res://tests/test_solver.gd")
	var without: Dictionary = suite.pool_feed()
	without["solver"].erase("pools")
	var plain := _planner_lines(without)
	var kept := _planner_lines(suite.pool_feed())
	var shrunk := _planner_lines(suite.pool_feed(2, 0))
	var grown := _planner_lines(suite.pool_feed(0, 2))
	check(kept > plain, "a reticle and its connections on a host of a pool (%d lines against %d)" % [kept, plain])
	check(shrunk > kept, "the hosts a release would take wear its marks (%d against %d)" % [shrunk, kept])
	check(grown > kept, "the nodes a pool adds stand beside its hosts (%d against %d)" % [grown, kept])


## A view of the planner for `document` (a feed) on a system of three workers and the feed's
## hosts as moons on their pools' rings, some frames in, the hosts' reticle on `host` since
## `since` seconds; the screen's effects at `screen_fx` (under 0: never told). The lines drawn.
func _host_lines(document: Dictionary, host: String, since: float = 0.01, screen_fx: float = -1.0) -> int:
	var fleet := Fleet.parse(document)
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w1": 10.0, "w2": 20.0, "w3": 30.0}))
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	var show := SolverShow.new()
	show.observe(fleet.solver, 0.0, fleet.hosts)
	for frame in 80:
		world.update(0.1)
		moons.update(0.1)
		show.update(0.1, world.time)
	show.host_scan_id = SolverShow.HOST + host
	show.host_scanned = world.time - since
	var view := WorldView.new()
	view.with_environment = false
	view.solver = show
	view.eye = Vector3(0, 60, 120)
	view._screen_fx = screen_fx
	view.ribbons.begin()
	view.glows.begin()
	view._solver_hosts(world, moons)
	var lines: int = view.ribbons._count
	view.free()
	return lines


func test_the_hosts_of_a_ring_are_a_lattice_like_the_workers_and_the_one_under_the_reticle_has_its_connections() -> void:
	var suite: Script = load("res://tests/test_solver.gd")
	var feed: Dictionary = suite.pool_feed()
	var nowhere := _host_lines(feed, "none", 0.01, 0.0)
	equal(nowhere, 0, "a still screen and no host under the reticle: nothing of the planner on the hosts of a pool it keeps")
	var on_x86 := _host_lines(feed, "x86-2", 0.01, 0.0)
	equal(on_x86, 8 + 1 + 4, "the brackets, the line to the sun and four to its neighbours on the ring: what a worker under the reticle has")
	var on_arm := _host_lines(feed, "arm-0", 0.01, 0.0)
	equal(on_arm, 8 + 1, "two hosts on a ring: the line between them would cross what they stand round, so the sun's only (as with two workers)")
	var rest := _host_lines(feed, "none")
	equal(rest, 6 * 2, "at rest every host of a ring of six is joined to its neighbour and to the one after; a ring of two is not joined")
	equal(_host_lines(feed, "x86-2") - rest, on_x86, "the lattice stays as the reticle comes and goes")
	equal(_host_lines(feed, "none", 0.01, Transmission.SCREEN_FX), rest, "the lattice is whole at the screen's usual effects")
	check(_host_lines(feed, "x86-2", SolverShow.LOCK + 0.05, 0.0) > on_x86, "once it locks: the scan line and the readout, as on a worker")


func test_the_mesh_reaches_as_far_round_a_ring_as_it_has_nodes_and_the_hosts_lattice_follows_the_screens_effects() -> void:
	equal(WorldView.mesh_steps(0), [])
	equal(WorldView.mesh_steps(2), [], "two nodes: no line through what they stand round")
	equal(WorldView.mesh_steps(3), [1])
	equal(WorldView.mesh_steps(4), [1])
	equal(WorldView.mesh_steps(5), [1, 2])
	equal(WorldView.mesh_steps(36), [1, 2])
	near(WorldView.host_mesh(0.0), 0.0, 1e-6, "--calm: no lattice at rest")
	near(WorldView.host_mesh(Transmission.SCREEN_FX * 0.5), 0.5)
	near(WorldView.host_mesh(Transmission.SCREEN_FX), 1.0)
	near(WorldView.host_mesh(1.0), 1.0, 1e-6, "never more than the workers'")
	near(WorldView.host_mesh(-1.0), 1.0, 1e-6, "a view never told: the usual")

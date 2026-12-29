# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func shares(by_state: Dictionary) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(FleetMoons.ACTIVITY_ORDER.size())
	result.fill(0.0)
	for state in by_state:
		result[FleetMoons.ACTIVITY_ORDER.find(state)] = by_state[state]
	return result


func texts(arcs: Array[Dictionary]) -> Array:
	return arcs.map(func(arc: Dictionary) -> String: return arc["text"])


func moon(name: String, by_state: Dictionary, cpus: int) -> FleetMoons.Moon:
	var result := FleetMoons.Moon.new()
	result.name = name
	result.alpha = 1.0
	result.size = 1.0
	result.shares = shares(by_state)
	result.host = Fleet.Host.new()
	result.host.name = name
	result.host.cpus_total = cpus
	return result


func test_every_state_has_a_one_word_label() -> void:
	for state in FleetMoons.ACTIVITY_ORDER:
		var word := RingLabels.short_word(state)
		check(not word.is_empty() and not " " in word, "%s -> %s" % [state, word])
	equal(RingLabels.short_word("running"), "running")
	equal(RingLabels.short_word("fetching"), "fetching")
	equal(RingLabels.short_word("waiting"), "waiting")
	equal(RingLabels.short_word("copying"), "copying")
	equal(RingLabels.short_word("drain"), "draining")


func test_the_counts_sum_to_the_slots_largest_remainder_first() -> void:
	equal(Array(RingLabels.apportion(PackedFloat32Array([0.375, 0.125, 0.5]), 8)), [3, 1, 4])
	equal(Array(RingLabels.apportion(PackedFloat32Array([1.0 / 3, 1.0 / 3, 1.0 / 3]), 8)), [3, 3, 2], "the thirds of 8: the earlier states take the rest")
	equal(Array(RingLabels.apportion(PackedFloat32Array([0.7, 0.3]), 1)), [1, 0], "one slot goes to the larger share")
	equal(Array(RingLabels.apportion(PackedFloat32Array([0.5, 0.5]), 0)), [0, 0], "no slots, no counts")
	equal(Array(RingLabels.apportion(PackedFloat32Array([0.0, 0.0]), 4)), [0, 0], "no shares, no counts")
	var counts := RingLabels.apportion(PackedFloat32Array([0.01, 0.02, 0.97]), 64)
	equal(counts[0] + counts[1] + counts[2], 64)


func test_one_label_per_drawn_arc_with_the_word_and_the_count_over_the_slots() -> void:
	var arcs := RingLabels.arcs_of(shares({"building": 0.375, "running": 0.125, "idle": 0.5}), 8)
	equal(texts(arcs), ["building 3/8", "running 1/8", "idle 4/8"])
	equal(arcs.map(func(arc: Dictionary) -> String: return arc["state"]), ["building", "running", "idle"], "in ring order")
	equal(arcs[0]["color"], FleetMoons.ACTIVITY_COLORS["building"])
	equal(arcs[2]["color"], FleetMoons.ACTIVITY_COLORS["idle"])
	equal(RingLabels.arcs_of(shares({"down": 1.0}), 16).size(), 1, "a down host wears one arc")
	equal(texts(RingLabels.arcs_of(shares({"down": 1.0}), 16)), ["down 16/16"])
	var six := RingLabels.arcs_of(shares({"building": 0.3, "running": 0.2, "fetching": 0.2, "copying": 0.1, "uploading": 0.1, "waiting": 0.1}), 10)
	equal(texts(six), ["building 3/10", "running 2/10", "fetching 2/10", "copying 1/10", "uploading 1/10", "waiting 1/10"])


func test_percentages_without_slots_or_when_the_count_rounds_to_none() -> void:
	equal(texts(RingLabels.arcs_of(shares({"building": 0.375, "idle": 0.625}), 0)), ["building 38%", "idle 63%"], "no CPU count: the share")
	equal(texts(RingLabels.arcs_of(shares({"fetching": 0.01, "idle": 0.99}), 8)), ["fetching 1%", "idle 8/8"], "an arc too thin for a slot keeps its percentage")
	equal(RingLabels.text_of("fetching", 0.003, 0, 8), "fetching 1%", "never 0%: the arc is drawn")


func test_no_shares_label_one_idle_ring_and_an_arc_too_thin_for_a_byte_has_no_label() -> void:
	equal(texts(RingLabels.arcs_of(shares({}), 4)), ["idle 4/4"], "the shader draws an idle ring for no shares")
	equal(texts(RingLabels.arcs_of(PackedFloat32Array(), 0)), ["idle 100%"], "no shares at all")
	equal(texts(RingLabels.arcs_of(shares({"building": 0.001, "idle": 0.999}), 8)), ["idle 8/8"], "below half a byte the arc is not drawn")


func test_anchors_sit_at_the_arc_midpoints_clockwise_from_the_top() -> void:
	var arcs := RingLabels.arcs_of(shares({"building": 0.5, "idle": 0.5}), 8)
	near(arcs[0]["mid"], 0.25, 0.005, "building fills the right half: its middle points right")
	near(arcs[1]["mid"], 0.75, 0.005, "idle fills the left half")
	var three := RingLabels.arcs_of(shares({"building": 0.25, "running": 0.25, "idle": 0.5}), 8)
	near(three[0]["mid"], 0.125, 0.005)
	near(three[1]["mid"], 0.375, 0.005)
	near(three[2]["mid"], 0.75, 0.005)
	check(RingLabels.direction(0.0).is_equal_approx(Vector2(0, -1)), "the top of the ring is up the screen")
	check(RingLabels.direction(0.25).is_equal_approx(Vector2(1, 0)), "a quarter turn clockwise points right")
	check(RingLabels.direction(0.5).is_equal_approx(Vector2(0, 1)), "half a turn points down")
	var placed := RingLabels.place(arcs, 30.0, PackedVector2Array([Vector2(60, 14), Vector2(40, 14)]), 5.0)
	check(Vector2(placed[0]["anchor"]).is_equal_approx(Vector2(30, 0)), "the building label's leader starts on the ring's right edge")
	check(Vector2(placed[0]["leader"]).is_equal_approx(Vector2(35, 0)), "and ends a gap outside it")
	var rect: Rect2 = placed[0]["rect"]
	near(rect.position.x, 35.0, 1e-3, "the pill starts where the leader ends")
	near(rect.get_center().y, 0.0, 1e-3, "centred on the leader")
	equal([placed[0]["level"], placed[1]["level"]], [0, 0], "two wide arcs: nothing stacks")
	check(Rect2(placed[1]["rect"]).end.x <= -30.0, "the idle label sits left of the ring")


func test_neighbouring_thin_arcs_stack_their_labels_outward() -> void:
	var arcs := RingLabels.arcs_of(shares({"fetching": 0.02, "copying": 0.02, "idle": 0.96}), 64)
	equal(arcs.size(), 3)
	var sizes := PackedVector2Array([Vector2(70, 14), Vector2(66, 14), Vector2(50, 14)])
	var placed := RingLabels.place(arcs, 30.0, sizes, 5.0)
	equal(placed[0]["level"], 0, "the first thin arc's label sits beside the ring")
	equal(placed[1]["level"], 1, "its neighbour's label steps outward")
	equal(placed[2]["level"], 0, "the wide idle arc's label is clear of both")
	check(not Rect2(placed[0]["rect"]).intersects(placed[1]["rect"]), "the two thin arcs' labels do not overlap")
	check(not Rect2(placed[2]["rect"]).intersects(placed[0]["rect"]) and not Rect2(placed[2]["rect"]).intersects(placed[1]["rect"]))
	check(Vector2(placed[1]["leader"]).length() > Vector2(placed[0]["leader"]).length(), "the stacked label's leader is longer")
	var far := RingLabels.place(arcs, 3000.0, sizes, 5.0)
	equal([far[0]["level"], far[1]["level"]], [0, 0], "around a huge ring the thin arcs' midpoints are far enough apart")


func test_labels_fade_with_the_focus_and_unfocused_moons_have_none() -> void:
	var labels := RingLabels.new()
	equal(labels.any(), false)
	labels.focus(["x86-1"], 0.1)
	near(labels.alpha_of("x86-1"), 0.1 / RingLabels.FADE_IN, 1e-4, "fading in at the links' pace")
	equal(labels.alpha_of("x86-2"), 0.0, "an unfocused moon has no labels")
	labels.focus(["x86-1"], RingLabels.FADE_IN)
	equal(labels.alpha_of("x86-1"), 1.0)
	labels.focus(["x86-2"], 0.3)
	near(labels.alpha_of("x86-1"), 1.0 - 0.3 / RingLabels.FADE_OUT, 1e-4, "the focus moved: the old labels fade out at the links' pace")
	near(labels.alpha_of("x86-2"), 0.3 / RingLabels.FADE_IN, 1e-4)
	equal(labels.shown(), ["x86-1", "x86-2"])
	labels.focus([], RingLabels.FADE_OUT)
	equal([labels.any(), labels.shown()], [false, []], "dark, forgotten")


func test_the_arcs_of_a_moon_are_kept_until_its_shares_or_slots_change() -> void:
	var labels := RingLabels.new()
	var one := moon("x86-1", {"building": 0.5, "idle": 0.5}, 8)
	var arcs := labels.arcs_for(one)
	equal(texts(arcs), ["building 4/8", "idle 4/8"])
	check(labels.arcs_for(one) == arcs and labels.arcs_for(one).is_same_typed(arcs), "the same set while nothing changed")
	one.shares = shares({"building": 0.25, "idle": 0.75})
	equal(texts(labels.arcs_for(one)), ["building 2/8", "idle 6/8"], "new shares, new labels")
	one.host.cpus_total = 0
	equal(texts(labels.arcs_for(one)), ["building 25%", "idle 75%"], "the slots gone, percentages")
	one.host = null
	equal(texts(labels.arcs_for(one)), ["building 25%", "idle 75%"], "no host, no slots")


func test_hidden_below_the_pixel_threshold_and_the_text_is_clamped() -> void:
	equal(RingLabels.shown_at(RingLabels.MIN_RING_PIXELS - 0.5), false)
	equal(RingLabels.shown_at(RingLabels.MIN_RING_PIXELS), true)
	equal(RingLabels.text_size(8.0), RingLabels.TEXT_RANGE.x, "a small ring keeps readable text")
	equal(RingLabels.text_size(40.0), 12.0, "the text follows the ring")
	equal(RingLabels.text_size(400.0), RingLabels.TEXT_RANGE.y, "and stops growing")


func test_the_overlay_places_labels_against_the_projected_ring_and_nothing_unfocused() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 0, 20)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	var overlay := RingLabelOverlay.new()
	root.add_child(overlay)
	var moons := FleetMoons.new()
	var one := moon("x86-1", {"building": 0.5, "idle": 0.5}, 8)
	moons.moons[one.name] = one
	var two := moon("x86-2", {"idle": 1.0}, 8)
	two.position = Vector3(6, 0, 0)
	moons.moons[two.name] = two
	overlay.track(moons, camera, [], 1.0)
	equal(overlay.entries().size(), 0, "nothing drawn while no moon is in focus")
	overlay.track(moons, camera, ["x86-1"], 1.0)
	var entries := overlay.entries()
	equal(entries.size(), 2, "one label per arc of the focused moon, none for the other")
	equal(entries.map(func(entry: Dictionary) -> String: return entry["text"]), ["building 4/8", "idle 4/8"])
	var centre := camera.unproject_position(Vector3.ZERO)
	var building: Dictionary = entries[0]
	check(Rect2(building["rect"]).position.x > centre.x, "the building label sits right of the ring")
	near(Vector2(building["from"]).y, centre.y, 1e-3, "its leader starts level with the centre")
	check(Vector2(building["from"]).x > centre.x and Vector2(building["to"]).x > Vector2(building["from"]).x, "and runs outward")
	check(Rect2(entries[1]["rect"]).end.x < centre.x, "the idle label sits left of it")
	equal(building["alpha"], 1.0)
	equal(building["color"], FleetMoons.ACTIVITY_COLORS["building"])
	overlay.track(moons, camera, ["x86-1"], 1.0)
	equal(overlay.entries().size(), 2, "the same again next frame")
	camera.position = Vector3(0, 0, 4000)
	overlay.track(moons, camera, ["x86-1"], 1.0)
	equal(overlay.entries().size(), 0, "from far away the ring is a few pixels: no labels")
	camera.position = Vector3(0, 0, 20)
	overlay.track(moons, camera, [], RingLabels.FADE_OUT * 2.0)
	equal(overlay.entries().size(), 0, "the focus gone, nothing is drawn")
	root.remove_child(overlay)
	root.remove_child(camera)
	overlay.free()
	camera.free()


func test_the_focused_moons_are_the_hovered_and_the_held_never_a_selection_the_focus_left() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.systems.append(StarSystem.new(0))
	main.system.fleet_moons = FleetMoons.new()
	equal(main._focused_moons(), [], "nothing in focus")
	main.fleet_moons.hovered = "x86-1"
	equal(main._focused_moons(), ["x86-1"], "the hovered moon")
	main._hovered_row_moon = "x86-1"
	main.selected_host = "x86-2"
	equal(main._focused_moons(), ["x86-1"], "the hovered once; a selection the focus has left is not in focus")
	main._highlight_picked = true
	main._highlight_key = "moon:x86-3"
	equal(main._focused_moons(), ["x86-1", "x86-3"], "the hovered and the held")
	main._highlight_key = "evaluation:e1"
	equal(main._focused_moons(), ["x86-1"], "a held evaluation focuses no moon")
	main._highlight_picked = false
	main._highlight_key = "moon:x86-3"
	equal(main._focused_moons(), ["x86-1"], "the server's own highlight is not a pick")
	main.free()

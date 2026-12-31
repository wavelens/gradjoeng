# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## What a frame costs when little changes: a panel is drawn again when what it shows changed or
## while it moves, and a few times a second otherwise; the labels' crowd is sorted every few
## frames; a label's size and strength do not make it build its mesh again in every frame; and
## the frames a second have a cap (`--max-fps`).


func test_a_panel_is_drawn_on_a_change_while_it_moves_and_a_few_times_a_second_otherwise() -> void:
	var refresh := Refresh.new()
	check(refresh.due([1, "a"], 10.0, 0.25), "the first ask draws")
	check(not refresh.due([1, "a"], 10.01, 0.25), "the same key a frame later waits")
	check(not refresh.due([1, "a"], 10.24, 0.25), "and still within the interval")
	check(refresh.due([1, "a"], 10.26, 0.25), "the interval passed: drawn for what the key does not hold")
	check(not refresh.due([1, "a"], 10.27, 0.25), "and the interval starts again")
	check(refresh.due([2, "a"], 10.28, 0.25), "a change draws at once")
	check(refresh.due([2, "a"], 10.29, 0.25, true), "what moves is drawn in every frame")
	check(refresh.due([2, "a"], 10.30, 0.25, true))
	check(not refresh.due([2, "a"], 10.31, 0.25), "and waits again once it stands")
	check(refresh.due("2", 10.32, 0.25), "a key of another kind is another key")
	equal([refresh.drawn, refresh.asked], [6, 10], "it counts both")
	refresh.reset()
	check(refresh.due("2", 10.33, 0.25), "after a reset the next ask draws")


func test_the_frames_a_second_are_capped_at_sixty_unless_told() -> void:
	equal(Cli.parse(["--demo"]).max_fps, 60, "sixty unless told")
	equal(FramePace.DEFAULT, 60)
	equal(Cli.parse(["--demo", "--max-fps", "144"]).max_fps, 144)
	equal(Cli.parse(["--demo", "--max-fps", "0"]).max_fps, 0, "0 is no cap")
	equal(Cli.parse(["--demo", "--max-fps", "0"]).error, "")
	for value in ["-1", "361", "fast", "59.5"]:
		check(Cli.parse(["--demo", "--max-fps", value]).error != "", "--max-fps %s" % value)
	check(Cli.parse(["--demo", "--max-fps"]).error != "", "--max-fps without a number")
	check("--max-fps" in Cli.USAGE, "the usage names it")


func test_the_cap_is_a_setting_like_every_other() -> void:
	var entry := OptionTable.by_flag("--max-fps")
	equal(entry.get("key"), "max_fps")
	equal(entry.get("default"), FramePace.DEFAULT)
	equal(entry.get("tab"), "console", "on the console's tab of the panel")
	check(SettingsLive.new().has_method("apply_" + str(entry.get("apply"))), "a change is put on the running console")
	equal(OptionTable.coerce(entry, "75"), 75)
	equal(OptionTable.coerce(entry, 9999), FramePace.MOST, "held to its range")
	equal(Array(OptionTable.arguments({"max_fps": 30}, [])), ["--max-fps", "30"], "written to a command line when it is not the default")
	equal(Array(OptionTable.arguments({"max_fps": FramePace.DEFAULT}, [])), [], "and left out when it is")
	var given := OptionTable.scan(PackedStringArray(["--demo", "--max-fps", "120"]))
	equal(given["options"].get("max_fps"), 120, "read from one")


func test_a_minimized_window_is_drawn_a_few_times_a_second() -> void:
	equal(FramePace.cap(60), 60)
	equal(FramePace.cap(0), 0, "no cap when none is asked for")
	equal(FramePace.cap(-5), 0)
	equal(FramePace.cap(100000), FramePace.MOST)
	equal(FramePace.cap(60, true), FramePace.HIDDEN, "nothing shows: a few frames a second")
	equal(FramePace.cap(0, true), FramePace.HIDDEN, "whatever the cap")
	equal(FramePace.cap(2, true), 2, "never more than what was asked")


## A projector that sees every point: the screen is the world's x and y, 10 pixels a unit.
func plain() -> Callable:
	return func(at: Vector3) -> Vector3: return Vector3(at.x * 10.0, at.y * 10.0, 10.0)


func test_a_label_keeps_its_pixel_size_and_takes_its_size_on_screen_from_its_scale() -> void:
	var pool := LabelPool.new()
	pool.projector = plain()
	pool.reference = 80.0
	var sizes := []
	for distance in [80.0, 40.0, 160.0]:
		pool.eye = Vector3(0.0, 0.0, distance)
		pool.begin()
		pool.show_text("alpha", Vector3.ZERO, Color.WHITE, 1.0, LabelPool.RANK_BODY, "a")
		pool.commit()
		var label := pool._labels[0]
		near(label.pixel_size, LabelPool.PIXEL_SIZE, 1e-7, "the pixel size is one for every label: a new one builds the label's mesh again")
		near(LabelPool.pixel_of(label), LabelPool.PIXEL_SIZE * LabelPool.scale_for(distance, 80.0), 1e-6, "its size follows the eye's distance")
		sizes.append(label.scale.x)
	near(sizes[1], 0.5, 1e-6, "half as far: half the size in the world, the same on screen")
	near(sizes[2], 2.0, 1e-6)
	pool.free()


func test_a_labels_strength_goes_in_steps_so_a_drift_does_not_build_it_again() -> void:
	var pool := LabelPool.new()
	pool.projector = plain()
	pool.delta = 10.0  # faded in at once
	var seen := {}
	for step in 200:
		pool.begin()
		pool.show_text("alpha", Vector3.ZERO, Color(1.0, 1.0, 1.0, 0.5 + step * 0.00001), 1.0, LabelPool.RANK_BODY, "a")
		pool.commit()
		seen[pool._labels[0].modulate.a] = true
		near(pool._labels[0].modulate.a * LabelPool.SHADES, roundf(pool._labels[0].modulate.a * LabelPool.SHADES), 1e-3, "on a step")
		equal(pool._labels[0].outline_modulate.a, pool._labels[0].modulate.a, "the outline with it")
	check(seen.size() <= 2, "a drift of a five-hundredth over 200 frames is one or two colours, not 200: %d" % seen.size())
	near(pool._labels[0].modulate.a, 0.5, 0.5 / LabelPool.SHADES + 1e-6, "and the colour is within half a step of the one asked for")
	pool.free()


func test_the_labels_crowd_is_sorted_every_few_frames_and_at_once_for_a_new_label() -> void:
	var pool := LabelPool.new()
	pool.projector = plain()
	pool.sort_every = 3
	pool.delta = 0.016
	var frame := func(names: Array, shift: float) -> void:
		pool.begin()
		for index in names.size():
			pool.show_text(names[index], Vector3(index * 40.0 + shift, 0.0, 0.0), Color.WHITE, 1.0, LabelPool.RANK_BODY, names[index])
		pool.commit()
	for step in 6:
		frame.call(["one", "two"], step * 0.1)
	equal(pool.sorts, 2, "six frames of the same labels: sorted twice")
	near(pool._labels[0].position.x, 0.5, 1e-5, "a label goes with its body in every frame all the same")
	check(pool._labels[0].visible and pool._labels[1].visible)
	check(pool._labels[0].modulate.a > 5.0 * 0.016 / LabelPool.FADE, "and fades in every frame: %s" % pool._labels[0].modulate.a)
	frame.call(["one", "two", "three"], 0.6)
	equal(pool.sorts, 3, "a new label is sorted in its own frame")
	frame.call(["one", "three"], 0.7)
	equal(pool.sorts, 4, "and so is one label fewer")
	frame.call(["one", "four"], 0.8)
	equal(pool.sorts, 5, "and another in its place")
	pool.sort_every = 1
	for step in 3:
		frame.call(["one", "four"], 0.9)
	equal(pool.sorts, 8, "sorted in every frame unless told (the tests' pools, a pool on its own)")
	pool.free()


func test_two_labels_over_one_another_still_give_way_between_two_sortings() -> void:
	var pool := LabelPool.new()
	pool.projector = plain()
	pool.sort_every = 3
	pool.delta = 0.1
	for step in 9:
		pool.begin()
		pool.show_text("the body", Vector3.ZERO, Color.WHITE, 1.0, LabelPool.RANK_BODY, "a", "first")
		pool.show_text("a detail", Vector3(0.1, 0.0, 0.0), Color.WHITE, 1.0, LabelPool.RANK_DETAIL, "b", "second")
		pool.commit()
		check(pool.strength("second") <= 0.0, "the lower rank never shows under the higher (frame %d)" % step)
	near(pool.strength("first"), 1.0, 1e-6, "and the higher is there, whole")
	equal(pool.placed().size(), 1)
	pool.free()


func test_an_empty_batch_is_not_handed_over_again() -> void:
	var batch := SpriteBatch.new(WorldView.GLOW_SHADER)
	batch.begin()
	batch.commit()
	equal(batch._committed, 0, "the first commit is made, empty or not")
	var handed := batch.multimesh.buffer.size()
	batch.begin()
	batch.commit()
	equal(batch.multimesh.buffer.size(), handed, "empty again: nothing to do")
	batch.begin()
	batch.add(Vector3(1.0, 2.0, 3.0), 0.5, Color.WHITE)
	batch.commit()
	equal(batch.multimesh.visible_instance_count, 1, "an instance shows")
	equal([batch._buffer[3], batch._buffer[7], batch._buffer[11], batch._buffer[0]], [1.0, 2.0, 3.0, 1.0], "written where the shader reads it: the place and the size")
	batch.begin()
	batch.commit()
	equal(batch.multimesh.visible_instance_count, 0, "and is gone with the next empty commit")
	batch.free()


func test_a_ribbons_segment_is_written_as_it_was() -> void:
	var batch := RibbonBatch.new(WorldView.RIBBON_SHADER)
	batch.set_offset(Vector3(10.0, 0.0, 0.0))
	batch.dim = 0.5
	batch.begin()
	batch.segment(Vector3(1.0, 2.0, 3.0), Vector3(4.0, 5.0, 6.0), Color(1.0, 0.5, 0.25, 0.8), Color(0.1, 0.2, 0.3, 0.4), 0.2, 0.3, Vector2(0.25, 0.75), 1.0)
	var expected := [11.0, 14.0, 0.2, 0.75, 2.0, 5.0, 0.3, 1.0, 3.0, 6.0, 0.25, 0.0, 0.5, 0.25, 0.125, 0.8, 0.1, 0.2, 0.3, 0.4]
	for index in expected.size():
		near(batch._buffer[index], expected[index], 1e-6, "float %d of the instance" % index)
	batch.segment(Vector3.ZERO, Vector3.ONE, Color.WHITE, Color.WHITE, 0.2)
	near(batch._buffer[SpriteBatch.STRIDE + 6], 0.2, 1e-6, "one width for both ends unless told")
	equal(batch._count, 2)
	batch.free()


func test_the_feeds_are_laid_out_again_when_a_line_comes_or_the_room_changes() -> void:
	var hud := Hud.new(false, "")
	var world := World.new()
	var key := hud._feeds_key(world)
	equal(hud._feeds_key(world), key, "nothing changed: the same key")
	world.headlines.push_front(Bodies.Headline.new("a line", "info", 1.0))
	check(hud._feeds_key(world) != key, "a headline came")
	key = hud._feeds_key(world)
	world.messages.push_front(Bodies.Headline.new("a message", "info", 2.0))
	check(hud._feeds_key(world) != key, "a message came")
	key = hud._feeds_key(world)
	hud._right_inset = 300.0
	check(hud._feeds_key(world) != key, "a panel opened beside them")
	key = hud._feeds_key(world)
	hud.pointer_override = Vector2(20.0, 400.0)
	check(hud._feeds_key(world) != key, "the pointer moved (the row under it wraps)")
	key = hud._feeds_key(world)
	hud.set_system_box(Rect2(400.0, 200.0, 300.0, 300.0))
	check(hud._feeds_key(world) != key, "the system's box moved")
	key = hud._feeds_key(world)
	hud.set_system_box(Rect2(400.4, 200.3, 300.2, 300.1))
	equal(hud._feeds_key(world), key, "a drift of a fraction of a pixel is the same layout")
	equal(hud._lines_key(world, world.headlines, 10, 0), hud._lines_key(world, world.headlines, 10, 0))
	check(hud._lines_key(world, world.headlines, 10, 0) != hud._lines_key(world, world.headlines, 9, 0), "another number of rows is measured again")
	check(Hud.FEEDS_REFRESH <= 0.5 and Hud.HEADER_REFILL <= 0.2, "a few times a second at the least for what the keys do not hold")
	hud.free()


func test_the_view_is_in_hand_when_the_camera_moves_more_than_it_sways() -> void:
	var main: GDScript = load("res://src/main.gd")
	var eye := Vector3(0.0, 40.0, 70.0)
	var sway: float = CameraRig.SWAY * TAU / CameraRig.SWAY_PERIOD / 60.0 * CameraRig.DISTANCE  # the most the slow sway moves the eye in a frame
	check(not main.view_in_hand(eye + Vector3(sway, 0.0, 0.0), eye, CameraRig.DISTANCE), "the sway alone is rest: %.4f a frame" % sway)
	check(not main.view_in_hand(eye, eye, CameraRig.DISTANCE))
	check(main.view_in_hand(eye + Vector3(1.0, 0.0, 0.0), eye, CameraRig.DISTANCE), "a drag is not")
	check(main.view_in_hand(eye * 1.01, eye, CameraRig.DISTANCE), "nor a zoom")
	check(main.TYPES_EVERY >= 2, "at rest the plates are placed every few frames")

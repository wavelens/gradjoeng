# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test-flat-toggle.cfg"


func test_toggling_the_tree_view_keeps_the_camera_and_the_selection_and_is_remembered() -> void:
	Settings.forget(PATH)
	var main: Node3D = load("res://src/main.gd").new()
	main.settings_path = PATH
	main.rig = CameraRig.new()
	main.view = WorldView.new()
	main.hud = Hud.new(false, "")
	main.rig.distance = 33.0
	main.rig.goal_distance = 31.0
	main.focus.toggle("worker", "w1")
	equal(main.flat, false)
	main._set_flat(true)
	equal(main.flat, true)
	equal(main.view.flat, true, "the view went flat")
	equal(TreeLayout.blend, 0.0, "the bodies glide over the next frames, not at the toggle")
	equal([main.hud.feeds_folded, main.hud.feeds_tab], [true, true], "the feeds fold away, the tab shows")
	main._toggle_feeds()
	equal([main.hud.feeds_folded, main.hud.feeds_tab, main._feeds_open], [false, true, true], "g: the feeds over the tree")
	main._toggle_feeds()
	equal([main.hud.feeds_folded, main._feeds_open], [true, false], "g again folds them")
	equal([main.focus.kind, main.focus.id], ["worker", "w1"], "the selection is untouched")
	equal([main.rig.distance, main.rig.goal_distance], [33.0, 31.0], "the camera is untouched")
	equal(Settings.load_flat(false, PATH), true, "remembered")
	main.tree_overlay.show_links([{"from": "evaluation:e1", "to": "moon:x86-0", "color": Color.WHITE, "alpha": 1.0}] as Array[Dictionary], 0.0)
	main._set_flat(false)
	equal([main.flat, main.view.flat], [false, false])
	equal(main.tree_overlay.links, [], "the tree's link lines go with the switch")
	equal([main.hud.feeds_folded, main.hud.feeds_tab, main._feeds_open], [false, false, true], "the feeds return with the solar system")
	main._toggle_feeds()
	equal([main.hud.feeds_folded, main.hud.feeds_tab, main._feeds_open], [true, true, false], "g in the solar system folds the feeds away, the tab stands in")
	main._toggle_feeds()
	equal([main.hud.feeds_folded, main.hud.feeds_tab, main._feeds_open], [false, false, true], "g again brings them back, the tab goes")
	equal([main.focus.kind, main.focus.id], ["worker", "w1"], "the selection is still untouched")
	equal(Settings.load_flat(true, PATH), false, "remembered off")
	main._set_flat(true, false)
	equal(Settings.load_flat(true, PATH), false, "the start-up call does not write the settings")
	Settings.forget(PATH)
	main.view.free()
	main.rig.free()
	main.hud.free()
	main.tree_overlay.free()
	main.free()


func test_the_selection_marker_always_shows_in_the_tree_view() -> void:
	var main_script := load("res://src/main.gd")
	equal(main_script.marker_shown(false, false, false), false, "the bare solar system stays clean")
	equal(main_script.marker_shown(true, false, false), true, "the controls panel shows it")
	equal(main_script.marker_shown(false, true, false), true, "the list shows it")
	equal(main_script.marker_shown(false, false, true), true, "the tree view always marks the pick")


func test_the_tree_view_is_not_turned_by_a_drag_and_the_solar_view_is() -> void:
	Settings.forget(PATH)
	var main: Node3D = load("res://src/main.gd").new()
	main.settings_path = PATH
	main.rig = CameraRig.new()
	main.view = WorldView.new()
	main.hud = Hud.new(false, "")
	main._set_flat(true)
	var yaw: float = main.rig.yaw
	var pitch: float = main.rig.pitch
	main.rig.drag(Vector2(120.0, 40.0))
	near(main.rig.yaw, yaw)
	near(main.rig.pitch, pitch)
	main._set_flat(false)
	main.rig.drag(Vector2(120.0, 40.0))
	check(absf(main.rig.yaw - yaw) > 0.01, "the solar view turns")
	Settings.forget(PATH)
	main.rig.free()
	main.view.free()
	main.hud.free()
	main.free()


func test_a_body_without_a_row_is_not_placed_in_the_tree() -> void:
	var before: Dictionary = TreeLayout.targets.duplicate()
	TreeLayout.targets.clear()
	check(not TreeLayout.placed("queue", "org/repo"))
	TreeLayout.targets[TreeLayout.key_of("queue", "org/repo")] = Vector3.ZERO
	check(TreeLayout.placed("queue", "org/repo"))
	TreeLayout.targets = before

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const SERVER := "http://127.0.0.1:8080"


## A console built as far as the settings need it, with the systems its command line asks for.
func console(arguments: Array) -> Node3D:
	var main: Node3D = load("res://src/main.gd").new()
	main.rig = CameraRig.new()
	main.hud = Hud.new(false, "")
	main.settings = SettingsLive.new(main)
	var options: Cli = main.settings.boot(PackedStringArray(arguments + [OptionTable.NO_SAVED]), "")
	for index in options.pairs.size():
		var star := StarSystem.new(index, options.pairs[index])
		main.systems.append(star)
		main.galaxy.add_child(star)
	var wanted: Array[Dictionary] = main.settings.desk.plan()
	for index in main.systems.size():
		main.settings._tag(main.systems[index], wanted[index])
	main.settings.desk.changed.connect(main.settings._on_changed)
	return main


func release(main: Node3D) -> void:
	for node in [main.settings, main.galaxy, main.hud, main.rig, main]:
		node.free()


func test_only_the_cluster_that_changed_is_opened_again() -> void:
	var main := console(["--url", SERVER, "--token", "a", "--url", "http://127.0.0.1:8081", "--token", "b"])
	var live: SettingsLive = main.settings
	var first: StarSystem = main.systems[0]
	var second: StarSystem = main.systems[1]
	live.sync_sources()
	equal(main.systems, [first, second] as Array[StarSystem], "nothing changed: nothing is touched")
	live.desk.put_cluster(1, "poll", 9.0)
	live.sync_sources()
	check(main.systems[0] == first, "the first cluster's system stays")
	check(main.systems[1] != second and not is_instance_valid(second), "the second is taken down and built again")
	equal([main.systems[1].options.poll, main.systems[1].metrics != null, main.systems[1].index], [9.0, true, 1], "with its new options, wired as at a start")
	equal(live.state_of(live.desk.clusters[1]), "down", "its lamp is its link's")
	var third := live.desk.add_cluster()
	live.desk.put_cluster(third, "url", "http://127.0.0.1:8082")
	live.desk.put_cluster(third, "token", "c")
	live.sync_sources()
	equal([main.systems.size(), main.systems[0] == first, main.systems[2].position], [3, true, StarSystem.offset_of(2)], "a cluster added is a system added")
	main.current = 2
	live.desk.remove_cluster(0)
	live.sync_sources()
	equal([main.systems.size(), not is_instance_valid(first), main.current, main.systems[1].index, main.systems[1].position], [2, true, 1, 1, StarSystem.offset_of(1)], "one removed: the others move up, the console stays on its system")
	live.desk.move_cluster(0, 1)
	var kept: Array[StarSystem] = main.systems.duplicate()
	live.sync_sources()
	equal(main.systems, [kept[1], kept[0]] as Array[StarSystem], "moved: the same systems in the new order")
	equal(main.current, 0, "and the console still on the one it was on")
	live.desk.remove_cluster(0)
	live.desk.remove_cluster(0)
	live.sync_sources()
	equal([main.systems.size(), main.systems[0].get_meta(SettingsLive.ID), main.systems[0].metrics], [1, SettingsDesk.NONE, null], "none left: one empty system")
	release(main)


func test_the_demo_is_turned_on_and_off_without_a_restart() -> void:
	var main := console(["--url", SERVER, "--token", "a"])
	var live: SettingsLive = main.settings
	var cluster: StarSystem = main.systems[0]
	live.desk.put("demo", true)
	live.sync_sources()
	equal([main.systems.size(), main.systems[0].demo != null, not is_instance_valid(cluster)], [1, true, true], "the built-in scene takes the clusters' place")
	equal(live.state_of(live.desk.clusters[0]), "waiting", "the cluster waits")
	live.desk.put("demo", false)
	live.sync_sources()
	equal([main.systems.size(), main.systems[0].demo, main.systems[0].options.url], [1, null, SERVER], "and the cluster comes back")
	release(main)


func test_an_option_is_on_the_console_when_it_changes() -> void:
	var main := console(["--url", SERVER, "--token", "a"])
	var desk: SettingsDesk = main.settings.desk
	var star: StarSystem = main.systems[0]
	desk.put("operator", "ada")
	equal(main.operator, "ada")
	desk.put("comets", 9.0)
	equal(star.world.comets, 9.0)
	desk.put("screen_fx", 0.8)
	equal([main.screen_fx, star.transmission.screen_fx, Calm.on], [0.8, 0.8, false])
	desk.put("calm", true)
	equal([main.screen_fx, Calm.on, star.world.comets], [0.0, true, 9.0], "calm stills the screen; comets asked for stay")
	desk.put("comets", Cli.COMETS)
	equal(star.world.comets, 1.0, "and without a number of their own they are one")
	desk.put("calm", false)
	equal([main.screen_fx, Calm.on, star.world.comets], [0.8, false, Cli.COMETS])
	desk.put("solver_dial", "facing")
	check(star.view.dial_facing)
	desk.put("sky", "teal")
	desk.put("sky_hue", 0.5)
	equal([star.view.sky_look.scheme, star.view.sky_look.hue], ["teal", 0.5])
	desk.put("sky", SkyLook.DEFAULT)
	desk.put("sky_color", "112233")
	equal([star.view.sky_look.scheme, star.view.sky_look.color], [SkyLook.CELESTIAL, "112233"], "a colour without a named sky asks for a celestial one, as on the command line")
	desk.put("view_only", true)
	check(main.view_only)
	desk.put("flat", true)
	equal([main.flat, star.view.flat], [true, true])
	main._set_flat(false, false)
	main.settings._follow()
	equal(desk.value("flat"), false, "the tree view's own key is followed")
	var live: SettingsLive = main.settings
	equal(desk.value("window_mode"), "maximized")
	live.toggle_fullscreen()
	equal(desk.value("window_mode"), "fullscreen", "F11 goes into fullscreen")
	live.toggle_fullscreen()
	equal(desk.value("window_mode"), "maximized", "and back to the mode it came from, not to a plain window")
	desk.put("window_mode", "windowed")
	live.toggle_fullscreen()
	live.toggle_fullscreen()
	equal(desk.value("window_mode"), "windowed")
	live._before_fullscreen = ""
	desk.saved_options["window_mode"] = "windowed"
	desk.put("window_mode", "fullscreen")
	live.toggle_fullscreen()
	equal(desk.value("window_mode"), "windowed", "a console that started in fullscreen goes back to the saved mode")
	var regular := Fonts.regular()
	var width := Fonts.width
	desk.put("font_width", "regular" if width == "narrow" else "narrow")
	check(Fonts.width != width and Fonts.regular() != null, "the face is loaded again")
	desk.put("font_width", width)
	check(regular != null)
	Calm.on = false
	release(main)


func test_the_scenes_environment_moves_to_a_system_that_stays() -> void:
	var first := WorldView.new()
	var second := WorldView.new()
	second.with_environment = false
	var tree: SceneTree = Engine.get_main_loop()
	tree.root.add_child(first)
	tree.root.add_child(second)
	var look := SkyLook.new()
	look.put("", "teal")
	second.set_sky(look)
	second.adopt_environment(first)
	equal([second.with_environment, first.with_environment, second._environment_node.get_parent(), first._environment_node], [true, false, second, null])
	equal(second._sky_material.get_shader_parameter("look"), 0, "wearing the view's own sky")
	first.free()
	second.free()


func test_a_closed_panel_takes_no_key_and_an_open_one_works_by_keys() -> void:
	var desk := SettingsDesk.start(PackedStringArray([OptionTable.NO_SAVED, "--demo"]), "")
	var panel := SettingsPanel.new(desk)
	equal([panel.visible, panel.mouse_filter], [false, Control.MOUSE_FILTER_STOP], "closed: not drawn, so no click or wheel reaches it")
	var press := InputEventKey.new()
	press.keycode = KEY_2
	press.pressed = true
	panel._unhandled_key_input(press)
	equal(panel.tab, "clusters", "closed: a key is not taken")
	panel.open("look")
	equal([panel.visible, panel.tab, panel.rows()[0]["key"]], [true, "look", "sky"])
	panel.key(KEY_RIGHT)
	equal(desk.value("sky"), SkyLook.names()[1], "right goes to the next sky")
	panel.key(KEY_LEFT)
	equal(desk.value("sky"), SkyLook.DEFAULT)
	panel.cursor = panel.rows().find(OptionTable.row("comets"))
	for i in 30:
		panel.key(KEY_RIGHT)
	equal(desk.value("comets"), Cli.COMETS_MOST, "a stepper stops at its end")
	panel.cursor = panel.rows().find(OptionTable.row("calm"))
	panel.key(KEY_ENTER)
	equal(desk.value("calm"), true, "enter turns a switch")
	panel.key(KEY_TAB)
	equal(panel.tab, "console")
	panel.key(KEY_1)
	equal([panel.tab, panel.rows().size()], ["clusters", 0], "no cluster: no rows")
	panel.key(KEY_N)
	equal([desk.clusters.size(), panel.rows()[0]["key"]], [1, "url"])
	panel.put(panel.rows()[0], "http://127.0.0.1:8080")
	equal([SettingsPanel.title_of(desk.clusters[0]), desk.cluster_origin(0, "url")], ["127.0.0.1:8080", SettingsDesk.EDITED])
	panel.key(KEY_N)
	panel.key(KEY_UP, true)
	equal([panel.picked, desk.clusters[1]["url"]], [0, "http://127.0.0.1:8080"], "ctrl+up moves the picked cluster up")
	panel.key(KEY_DELETE)
	equal(desk.clusters.size(), 1)
	panel.key(KEY_0, true)
	equal(desk.value("comets"), Cli.COMETS, "ctrl+0: the built-in values")
	panel.key(KEY_ESCAPE)
	check(not panel.visible, "esc closes")
	equal(SettingsPanel.presence(OptionTable.row("file"), ""), "none")
	equal(SettingsPanel.presence(OptionTable.row("file"), "/nonexistent/x"), "missing")
	equal(SettingsPanel.presence(OptionTable.row("file"), ProjectSettings.globalize_path("res://events/1.log")), "there")
	panel.free()

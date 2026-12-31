# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test-saved-settings.cfg"
const TOKEN_FILE := "user://test-saved-settings-token"
const KEY_FILE := "user://test-saved-settings-key"
const SECRET := "dummy-token-contents-0123"
const KEY_SECRET := "dummy-key-contents-4567"
const TYPED := "dummy-typed-token-89ab"
const SERVER := "http://127.0.0.1:8080"


func files() -> Array[String]:
	Settings.forget(PATH)
	var paths: Array[String] = []
	for pair in [[TOKEN_FILE, SECRET], [KEY_FILE, KEY_SECRET]]:
		var file := FileAccess.open(pair[0], FileAccess.WRITE)
		file.store_string(pair[1] + "\n")
		file.close()
		paths.append(ProjectSettings.globalize_path(pair[0]))
	return paths


func forget() -> void:
	for path in [PATH, TOKEN_FILE, KEY_FILE, PATH + ".tmp"]:
		Settings.forget(path)


func desk(arguments: Array = []) -> SettingsDesk:
	return SettingsDesk.start(PackedStringArray(arguments), PATH)


func test_every_flag_of_the_usage_has_a_row() -> void:
	var flags := RegEx.create_from_string("--[a-z][a-z-]*").search_all(Cli.USAGE)
	check(flags.size() > 30, "the usage names the flags")
	for found in flags:
		var flag := found.get_string()
		check(not OptionTable.by_flag(flag).is_empty() or flag in [OptionTable.NO_SAVED, OptionTable.PRINT, OptionTable.SETTINGS_FILE], "%s has no row in OptionTable: the panel and the settings file would not know it" % flag)
	for entry in OptionTable.rows():
		check(entry["tab"] in OptionTable.TABS, "%s stands on a tab" % entry["key"])
		check(SettingsLive.new().has_method("apply_" + entry["apply"]), "%s has its apply function" % entry["key"])
		equal(typeof(OptionTable.coerce(entry, entry["default"])), typeof(entry["default"]), "%s: the default is of its kind" % entry["key"])


func test_a_command_line_without_a_source_is_the_parsers_one_word() -> void:
	equal(Cli.parse(PackedStringArray()).error, SettingsDesk.NO_SOURCE)


func test_the_command_line_is_read_for_what_it_gives() -> void:
	var given := OptionTable.scan(["--sky", "Teal", "--token", "a", "--url", SERVER, "--poll", "2", "--url", "http://127.0.0.1:8081", "--fleet-poll", "9", "--hide-private-names", "--demo-seed", "7", "--calm", "--banner", "4711", "--future-flag", "x", "--no-saved-settings", "--settings-file", "/tmp/x.cfg", "--print-settings"])
	equal(given["options"], {"sky": "teal", "demo_seed": 7, "calm": true, "banner": true, "banner_dect": "4711"}, "the global options, as their kinds")
	equal(given["clusters"], [{"token": "a", "url": SERVER, "poll": 2.0}, {"url": "http://127.0.0.1:8081", "fleet_poll": 9.0, "hide_private_names": true}], "each --url starts a cluster; what stands before the first is the first's")
	equal(Array(given["rest"]), ["--future-flag", "x"], "a flag without a row goes on to the parser as typed")
	equal([given["no_saved"], given["print"], given["settings_file"]], [true, true, "/tmp/x.cfg"])
	check(not Array(given["arguments"]).has("--no-saved-settings") and not Array(given["arguments"]).has("/tmp/x.cfg"), "the flags about the settings are not the parser's")
	equal(OptionTable.scan(["--demo", "federation", "--flat"])["options"], {"demo": true, "demo_federation": true, "flat": true})
	equal(OptionTable.scan(["--fullscreen"])["options"], {"window_mode": "fullscreen"}, "--fullscreen is one of the window's modes")
	equal(OptionTable.scan(["--window", "windowed", "--splash", "hello there", "--tree"])["options"], {"window_mode": "windowed", "splash": true, "splash_note": "hello there", "flat": true})
	equal(OptionTable.scan(["--size", "1600x900"])["options"], {"size": "1600x900", "window_mode": "windowed"}, "a size asked for is a window of that size")
	equal(OptionTable.scan(["--size", "1600x900", "--fullscreen"])["options"]["window_mode"], "fullscreen")
	equal(OptionTable.scan(["--file", "x", "--fleet-url", "http://127.0.0.1:8090/fleet"])["clusters"], [{"fleet_url": "http://127.0.0.1:8090/fleet"}], "a replay's feeds are a cluster without a server")


func test_settings_written_as_a_command_line_parse_as_the_one_typed() -> void:
	var typed := PackedStringArray(["--operator", "ada", "--screen-fx", "0.2", "--comets", "7", "--sky", "ember", "--sky-hue", "0.25", "--solver-dial", "facing", "--font-width", "regular", "--view-only", "--size", "1600x900", "--banner", "12", "--url", SERVER, "--token", "t1", "--poll", "3", "--url", "http://127.0.0.1:8081", "--token", "t2", "--control-url", "http://127.0.0.1:8091"])
	var given := OptionTable.scan(typed)
	var options := OptionTable.defaults()
	options.merge(given["options"], true)
	var again := Cli.parse(OptionTable.arguments(options, given["clusters"]))
	var first := Cli.parse(typed)
	equal(again.error, "")
	for field in ["operator", "screen_fx", "comets", "solver_dial", "font_width", "view_only", "size", "banner", "dect", "url", "token", "poll"]:
		equal(again.get(field), first.get(field), field)
	equal([first.window, again.window], ["", "windowed"], "with a size the window is windowed; without a word it is the project's own mode, maximized")
	var modes := OptionTable.defaults()
	equal([OptionTable.row("window_mode")["default"], Cli.parse(OptionTable.arguments(modes, []) + PackedStringArray(["--demo"])).window], ["maximized", ""], "maximized is the default and needs no flag")
	modes["window_mode"] = "fullscreen"
	modes["splash"] = true
	modes["splash_note"] = "one line"
	var shown := Cli.parse(OptionTable.arguments(modes, []))
	equal([shown.error, shown.window, shown.fullscreen, shown.splash, shown.splash_note], ["", "fullscreen", true, true, "one line"])
	equal([Cli.parse(["--demo", "--fullscreen"]).window, Cli.parse(["--demo", "--window", "windowed"]).fullscreen, Cli.parse(["--demo", "--window", "tiled"]).error], ["fullscreen", false, "--window needs windowed, maximized or fullscreen"])
	equal(again.sky_given, first.sky_given, "the sky's flags")
	equal(again.pairs.map(func(pair: Cli.Connection) -> Array: return [pair.url, pair.token, pair.poll, pair.control_url]), first.pairs.map(func(pair: Cli.Connection) -> Array: return [pair.url, pair.token, pair.poll, pair.control_url]), "the clusters, in order")
	var calm := Cli.parse(OptionTable.arguments({"calm": true, "demo": true, "demo_federation": true}, []))
	equal([calm.error, calm.screen_fx, calm.comets, calm.demo, calm.demo_federation], ["", 0.0, 1.0, true, true], "--calm and --demo federation")


func test_the_file_is_read_back_as_written_whole_and_versioned() -> void:
	var paths := files()
	var options := OptionTable.defaults()
	options.merge({"sky": "teal", "sky_hue": 0.25, "operator": "ada", "comets": 7.0, "flat": true, "demo_seed": 3}, true)
	var clusters := [{"url": SERVER, "token_file": paths[0], "poll": 2.0}, {"url": "https://ci.example.org", "dispatch_key_file": paths[1], "hide_private_names": true}]
	check(Settings.save_panel_width(420.0, PATH), "the view's own memory is in the same file")
	check(SavedSettings.write(PATH, options, clusters), "written")
	check(not FileAccess.file_exists(PATH + ".tmp"), "the neighbour it was written to is moved over the file, none is left")
	var state := SavedSettings.read(PATH)
	equal([state["found"], state["version"], state["notes"]], [true, SavedSettings.VERSION, []])
	equal(state["options"], {"sky": "teal", "sky_hue": 0.25, "operator": "ada", "comets": 7.0, "flat": true, "demo_seed": 3}, "only what is not the built-in value")
	options["splash"] = true
	options["window_mode"] = "windowed"
	SavedSettings.write(PATH, options, clusters)
	equal([SavedSettings.read(PATH)["options"].get("window_mode"), SavedSettings.read(PATH)["options"].has("splash")], ["windowed", false], "the window's mode is kept; --splash is a start of its own and never kept")
	options["splash"] = false
	options["window_mode"] = "maximized"
	check(SavedSettings.write(PATH, options, clusters))
	equal(state["clusters"], clusters, "the clusters, in order")
	equal([Settings.load_panel_width(296.0, PATH), Settings.load_flat(false, PATH), Settings.load_sky(PATH)], [420.0, true, {"scheme": "teal", "hue": 0.25}], "the view's memory stays, and the sky is where it always was")
	check(SavedSettings.write(PATH, OptionTable.defaults(), [clusters[1]]), "written again")
	state = SavedSettings.read(PATH)
	equal([state["options"], state["clusters"]], [{}, [clusters[1]]], "a value back at its default leaves the file, a removed cluster too")
	equal(Settings.load_panel_width(296.0, PATH), 420.0)
	forget()


func test_what_cannot_be_taken_from_the_file_is_left_out_and_said() -> void:
	Settings.forget(PATH)
	var config := ConfigFile.new()
	config.set_value("settings", "version", 99)
	config.set_value("options", "comets", "many")
	config.set_value("options", "screen_fx", 7.0)
	config.set_value("options", "solver_dial", "sideways")
	config.set_value("options", "token", "x")
	config.set_value("sky", "scheme", "gold")
	config.set_value("cluster.2", "url", SERVER)
	config.set_value("cluster.2", "token", "never-read")
	config.save(PATH)
	var state := SavedSettings.read(PATH)
	equal(state["options"], {"sky": "amber", "screen_fx": 1.0}, "a name's alias is taken, a number is held to its range, the rest is left out")
	equal(state["clusters"], [{"url": SERVER}], "a token in the file is not read")
	equal(state["notes"].size(), 3, "a later version and each value left out are said: %s" % [state["notes"]])
	equal(SavedSettings.read("user://test-saved-settings-none.cfg")["found"], false)
	forget()


func test_a_token_is_never_written_only_the_path_of_its_file() -> void:
	var paths := files()
	var subject := desk(["--url", SERVER, "--token-file", paths[0], "--dispatch-key-file", paths[1], "--url", "http://127.0.0.1:8081", "--token", TYPED])
	equal(subject.cluster_fault(subject.clusters[0]), "", "the token file is read for the connection")
	check(subject.save(), "saved")
	var text := FileAccess.get_file_as_string(PATH)
	check(text.contains(paths[0]) and text.contains(paths[1]), "the paths are kept")
	for secret in [SECRET, KEY_SECRET, TYPED]:
		check(not text.contains(secret), "no token or key is in the file")
		check(not "\n".join(subject.lines()).contains(secret), "nor in what --print-settings says")
		check(not var_to_str(subject.plan().map(func(spec: Dictionary) -> String: return spec["mark"])).contains(secret), "nor in a mark")
	check("\n".join(subject.lines()).contains("(given, not shown)"), "a typed token is only said to be there")
	equal(SavedSettings.read(PATH)["clusters"][1], {"url": "http://127.0.0.1:8081"}, "a token typed on the command line is not kept")
	equal(Cli.parse(subject.plan()[1]["arguments"]).pairs[0].token, TYPED, "but is the run's")
	forget()


func test_the_command_line_wins_over_the_file_and_the_file_over_the_built_in() -> void:
	var paths := files()
	var saved := OptionTable.defaults()
	saved.merge({"sky": "teal", "operator": "ada", "comets": 7.0}, true)
	SavedSettings.write(PATH, saved, [{"url": SERVER, "token_file": paths[0]}])
	var plain := desk()
	equal([plain.value("sky"), plain.value("operator"), plain.value("comets"), plain.value("screen_fx")], ["teal", "ada", 7.0, Transmission.SCREEN_FX])
	equal([plain.origin("sky"), plain.origin("screen_fx")], [SettingsDesk.SAVED, SettingsDesk.BUILT_IN])
	equal([plain.clusters.size(), plain.clusters[0]["url"], plain.cluster_origin(0, "url"), plain.cluster_origin(0, "poll")], [1, SERVER, SettingsDesk.SAVED, SettingsDesk.BUILT_IN])
	equal([plain.mode(), plain.dirty(), plain.unsaved()], [SettingsDesk.CLUSTERS, false, false], "a start without arguments comes up as saved")
	equal(Cli.parse(plain.arguments()).pairs[0].token, SECRET, "with the token from its file")
	var typed := desk(["--sky", "ember", "--operator", "grace"])
	equal([typed.value("sky"), typed.origin("sky"), typed.value("comets"), typed.origin("comets")], ["ember", SettingsDesk.COMMAND_LINE, 7.0, SettingsDesk.SAVED])
	equal([typed.dirty(), typed.unsaved()], [false, true], "an argument is the run's: nothing was changed here, and a save would keep it")
	equal(SavedSettings.read(PATH)["options"]["sky"], "teal", "it is not saved by itself")
	check(typed.put("sky", "violet"), "changed here")
	equal([typed.origin("sky"), typed.dirty()], [SettingsDesk.EDITED, true])
	typed.revert()
	equal([typed.value("sky"), typed.origin("sky"), typed.dirty()], ["ember", SettingsDesk.COMMAND_LINE, false], "a revert is the file with this run's command line over it")
	check(typed.save(), "saved")
	equal(desk().value("sky"), "ember", "saved on her word")
	var other := desk(["--url", "http://127.0.0.1:8081", "--token", "t"])
	equal([other.clusters.size(), other.clusters[0]["url"], other.cluster_origin(0, "url")], [1, "http://127.0.0.1:8081", SettingsDesk.COMMAND_LINE], "clusters on the command line are the run's clusters")
	var off := desk(["--no-saved-settings"])
	equal([off.value("sky"), off.clusters.size(), off.mode(), off.save()], [SkyLook.DEFAULT, 0, SettingsDesk.NONE, false], "--no-saved-settings reads nothing and writes nothing")
	forget()


func test_a_source_on_the_command_line_wins_over_a_saved_one() -> void:
	Settings.forget(PATH)
	var saved := OptionTable.defaults()
	saved["demo"] = true
	SavedSettings.write(PATH, saved, [])
	equal(desk().mode(), SettingsDesk.DEMO)
	equal(desk(["--url", SERVER, "--token", "t"]).mode(), SettingsDesk.CLUSTERS, "a server typed is shown, not the saved demo")
	equal(desk(["--file", "events/1.log"]).mode(), SettingsDesk.REPLAY)
	forget()


func test_changes_revert_and_reset() -> void:
	Settings.forget(PATH)
	var subject := desk()
	var heard: Array[String] = []
	subject.changed.connect(func(key: String) -> void: heard.append(key))
	check(subject.put("comets", "9"), "text is read as the option's kind")
	equal(subject.value("comets"), 9.0)
	check(not subject.put("comets", 9.0), "the same value changes nothing")
	check(not subject.put("comets", "many"), "nor one that is none")
	check(subject.put("screen_fx", 3.0), "a number is held to its range")
	equal(subject.value("screen_fx"), 1.0)
	check(subject.put("operator", "  ada  <x> "), "an operator's name is cleaned")
	equal(subject.value("operator"), "ada x")
	check(not subject.put("size", "big") and subject.put("size", "1600x900"), "a window is WIDTHxHEIGHT")
	equal(heard, ["comets", "screen_fx", "operator", "size"])
	var index := subject.add_cluster()
	subject.put_cluster(index, "url", SERVER)
	subject.reset()
	equal([subject.value("comets"), subject.value("operator"), subject.clusters.size()], [Cli.COMETS, "", 1], "the built-in values; the clusters stay")
	check(subject.dirty(), "a cluster was added")
	subject.revert()
	equal([subject.clusters.size(), subject.dirty()], [0, false])
	forget()


func test_the_plan_keeps_a_cluster_that_did_not_change() -> void:
	Settings.forget(PATH)
	var subject := desk(["--url", SERVER, "--token", "a", "--url", "http://127.0.0.1:8081", "--token", "b"])
	var before := subject.plan()
	equal(before.map(func(spec: Dictionary) -> String: return spec["id"]), ["cluster 1", "cluster 2"])
	subject.put_cluster(1, "poll", 9.0)
	subject.put("sky", "teal")
	var after := subject.plan()
	equal([after[0]["id"], after[0]["mark"]], [before[0]["id"], before[0]["mark"]], "the first is as it was")
	check(after[1]["id"] == before[1]["id"] and after[1]["mark"] != before[1]["mark"], "the second is to be opened again")
	subject.move_cluster(0, 1)
	equal(subject.plan().map(func(spec: Dictionary) -> String: return spec["id"]), ["cluster 2", "cluster 1"], "moved, each keeps what it is")
	equal(subject.plan()[1]["mark"], before[0]["mark"], "and is not opened again for it")
	subject.turn_cluster(1)
	check(subject.plan()[1]["mark"] != before[0]["mark"], "a turn opens it again")
	var added := subject.add_cluster()
	equal(subject.plan().size(), 2, "a blank cluster is not shown")
	subject.put_cluster(added, "url", "nope")
	check(subject.cluster_fault(subject.clusters[added]).begins_with("--url needs") and subject.plan().size() == 2, "nor one the parser refuses; the others go on")
	subject.put_cluster(added, "url", "http://127.0.0.1:8082")
	subject.put_cluster(added, "token_file", "/nonexistent/token")
	check(subject.cluster_fault(subject.clusters[added]).contains("Cannot read --token-file"), "a token file that is not there is its fault")
	subject.put("demo", true)
	equal(subject.plan().map(func(spec: Dictionary) -> String: return spec["id"]), [SettingsDesk.DEMO], "the demo is shown instead of the clusters")
	subject.put("demo", false)
	subject.put("file", "/nonexistent/replay.log")
	equal([subject.plan()[0]["id"], subject.replay_fault()], [SettingsDesk.NONE, "cannot read the replay file"])
	subject.put("file", ProjectSettings.globalize_path("res://events/1.log"))
	equal([subject.plan()[0]["id"], subject.replay_fault()], [SettingsDesk.REPLAY, ""])
	forget()

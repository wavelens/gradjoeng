# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_file_replay_options() -> void:
	var options := Cli.parse(["--file", "events/1.log", "--speed", "4", "--size", "800x600"])
	equal([options.file, options.speed, options.size], ["events/1.log", 4.0, Vector2i(800, 600)])
	equal(options.error, "")


func test_url_takes_base_and_poll_interval() -> void:
	var options := Cli.parse(["--url", "https://gradient.example", "--token", "t", "--poll", "2.5"])
	equal([options.url, options.token, options.poll], ["https://gradient.example", "t", 2.5])
	equal(Cli.parse(["--url", "https://gradient.example"]).poll, 5.0)


func test_requires_exactly_one_source() -> void:
	check(Cli.parse([]).error.contains("missing"), "no source")
	check(Cli.parse(["--file", "a", "--url", "b"]).error.contains("exclusive"), "two sources")


func test_rejects_token_without_url_and_unknown_flags() -> void:
	check(Cli.parse(["--file", "x", "--token", "t"]).error != "", "token without url")
	check(Cli.parse(["--file", "x", "--bogus"]).error != "", "unknown flag")
	check(Cli.parse(["--file"]).error != "", "missing value")


func test_control_url_and_poll() -> void:
	var options := Cli.parse(["--file", "x", "--control-url", "http://127.0.0.1:8082", "--control-poll", "2"])
	equal([options.control_url, options.control_poll, options.error], ["http://127.0.0.1:8082", 2.0, ""])
	equal(Cli.parse(["--file", "x"]).control_url, "", "off by default")
	equal(Cli.parse(["--file", "x"]).control_poll, 5.0)
	for value in ["127.0.0.1:8082", "http://", "http://u@h", "http://h/?x", "http://h/#f"]:
		check(Cli.parse(["--file", "x", "--control-url", value]).error != "", "--control-url %s" % value)
	check(Cli.parse(["--file", "x", "--control-poll", "0"]).error != "", "--control-poll 0")


func test_banner_is_off_without_flag() -> void:
	equal(Cli.parse(["--file", "x"]).banner, false)


func test_banner_takes_dect_number_or_empty() -> void:
	var with_dect := Cli.parse(["--file", "x", "--banner", "1234"])
	equal([with_dect.banner, with_dect.dect, with_dect.error], [true, "1234", ""])
	var without_dect := Cli.parse(["--file", "x", "--banner", ""])
	equal([without_dect.banner, without_dect.dect, without_dect.error], [true, "", ""])


func test_fullscreen_is_a_switch() -> void:
	equal(Cli.parse(["--file", "x"]).fullscreen, false)
	var options := Cli.parse(["--fullscreen", "--file", "x"])
	equal([options.fullscreen, options.file, options.error], [true, "x", ""])


func test_token_file_reads_trimmed_token() -> void:
	var path := "user://token"
	FileAccess.open(path, FileAccess.WRITE).store_string("secret\n")
	var options := Cli.parse(["--url", "https://gradient.example", "--token-file", path])
	equal([options.token, options.error], ["secret", ""])
	DirAccess.remove_absolute(path)


func test_token_file_rejects_missing_file_and_token_conflict() -> void:
	check(Cli.parse(["--url", "http://u", "--token-file", "user://missing"]).error.begins_with("Cannot read"), "missing token file")
	check(Cli.parse(["--url", "http://u", "--token-file", "res://project.godot"]).error.begins_with("Multiple lines"), "wrong file")
	check(Cli.parse(["--url", "http://u", "--token", "t", "--token-file", "res://project.godot"]).error.contains("exclusive"), "token and token file")


func test_dispatch_key_file_is_read_per_connection_and_never_named_in_an_error() -> void:
	var path := "user://dispatch_key"
	FileAccess.open(path, FileAccess.WRITE).store_string("  a-key-of-no-value  \n")
	var options := Cli.parse(["--url", "https://one.example", "--dispatch-key-file", path, "--url", "https://two.example"])
	equal([options.error, options.pairs[0].dispatch_key, options.pairs[1].dispatch_key], ["", "a-key-of-no-value", ""], "the key of the connection it follows")
	equal(Cli.parse(["--file", "x", "--fleet-url", "http://127.0.0.1:8081/fleet", "--dispatch-key-file", path]).pairs[0].dispatch_key, "a-key-of-no-value", "a replay with a feed")
	check(not options.is_dispatch_key_sent_unencrypted(), "https")
	check(not Cli.parse(["--url", "http://127.0.0.1:8080", "--dispatch-key-file", path]).is_dispatch_key_sent_unencrypted(), "this machine")
	check(Cli.parse(["--url", "https://one.example", "--fleet-url", "http://far.example/fleet", "--dispatch-key-file", path]).is_dispatch_key_sent_unencrypted(), "plain http to another host")
	check(not Cli.parse(["--url", "http://far.example"]).is_dispatch_key_sent_unencrypted(), "no key, nothing to warn of")
	var two := "user://dispatch_key_two"
	FileAccess.open(two, FileAccess.WRITE).store_string("first-line-of-no-value\nsecond\n")
	var wrong := Cli.parse(["--url", "http://u", "--dispatch-key-file", two])
	check(wrong.error.begins_with("Multiple lines in --dispatch-key-file"), "one line only")
	check(not wrong.error.contains("first-line-of-no-value") and wrong.pairs[0].dispatch_key.is_empty(), "the error names the file, not what is in it")
	check(Cli.parse(["--url", "http://u", "--dispatch-key-file", "user://missing"]).error.begins_with("Cannot read --dispatch-key-file"), "a missing file stops the start")
	check(Cli.parse(["--file", "x", "--dispatch-key-file", path]).error.contains("needs --url or --fleet-url"), "no feed to send it to")
	check(Cli.parse(["--demo", "--dispatch-key-file", path]).error.contains("--demo is exclusive"), "the scene asks no feed")
	check(Cli.parse(["--url", "http://u", "--dispatch-key-file"]).error.contains("needs a value"))
	check(not Cli.USAGE.contains("a-key-of-no-value") and Cli.USAGE.contains("--dispatch-key-file FILE") and Cli.USAGE.contains("--operator NAME"))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(two)


func test_operator_is_a_plain_name_cut_short() -> void:
	equal(Cli.parse(["--file", "x"]).operator, "", "nobody unless said")
	equal(Cli.parse(["--file", "x", "--operator", "  ada   lovelace "]).operator, "ada lovelace")
	equal(Cli.clean_operator("ada\n[forged] line <b>é</b>\t@ops-1_a.b"), "adaforged line bb @ops-1_a.b")
	equal(Cli.clean_operator("x".repeat(200)).length(), Cli.OPERATOR_MOST)
	check(Cli.parse(["--file", "x", "--operator", "<>"]).error.begins_with("--operator needs a name"), "nothing left of it")
	check(Cli.parse(["--file", "x", "--operator"]).error.contains("needs a value"))


func test_empty_token_file_is_an_error() -> void:
	var path := "user://empty_token"
	FileAccess.open(path, FileAccess.WRITE).store_string("\n")
	check(Cli.parse(["--url", "http://u", "--token-file", path]).error != "", "no anonymous start by accident")
	DirAccess.remove_absolute(path)


func test_relative_paths_start_at_the_shell_directory() -> void:
	equal(Cli.resolve_file_path("events/1.log"), OS.get_environment("PWD").path_join("events/1.log"))
	equal(Cli.resolve_file_path("/events/1.log"), "/events/1.log")


func test_wrong_values_are_errors() -> void:
	for value in ["0", "-1", "fast", "inf", "nan", ""]:
		check(Cli.parse(["--file", "x", "--speed", value]).error != "", "--speed %s" % value)
		check(Cli.parse(["--url", "http://u", "--poll", value]).error != "", "--poll %s" % value)
	for value in ["800", "0x600", "800x-1", "axb", "800x600x1"]:
		check(Cli.parse(["--file", "x", "--size", value]).error != "", "--size %s" % value)
	for value in ["gradient.example", "wss://gradient.example", "https://", "https://user@gradient.example", "https://gradient.example/?a=b", "https://gradient.example/#a"]:
		check(Cli.parse(["--url", value]).error != "", "--url %s" % value)
	equal(Cli.parse(["--url", "https://gradient.example/ci"]).error, "")


func test_a_flag_is_no_value_and_errors_never_show_a_token() -> void:
	check(Cli.parse(["--url", "http://u", "--token", "--fullscreen"]).error.contains("needs a value"), "flag as value")
	for arguments in [["--url", "http://u", "--token=secret"], ["--token=secret", "--url", "http://u"], ["--token=secret", "x"]]:
		check(not Cli.parse(arguments).error.contains("secret"), Cli.parse(arguments).error)


func test_hiding_private_names_needs_a_server() -> void:
	equal(Cli.parse(["--url", "http://u"]).hide_private_names, false)
	equal(Cli.parse(["--url", "http://u", "--hide-private-names"]).hide_private_names, true)
	check(Cli.parse(["--file", "x", "--hide-private-names"]).error != "", "no names are read for a file")


func test_token_over_http_is_noticed_for_other_hosts() -> void:
	for url in ["http://gradient.example", "http://192.0.2.1:3000/ci"]:
		check(Cli.parse(["--url", url, "--token", "t"]).is_token_sent_unencrypted(), url)
	for url in ["https://gradient.example", "http://localhost:3000", "http://127.0.0.1", "http://[::1]:3000/", "http://[::1]"]:
		check(not Cli.parse(["--url", url, "--token", "t"]).is_token_sent_unencrypted(), url)
	check(not Cli.parse(["--url", "http://gradient.example"]).is_token_sent_unencrypted(), "no token")


func test_url_alone_points_every_feed_at_the_one_port() -> void:
	var options := Cli.parse(["--url", "http://127.0.0.1:8080/"])
	equal(options.error, "")
	equal([options.fleet_url, options.control_url, options.events_url], ["http://127.0.0.1:8080/fleet", "http://127.0.0.1:8080/control", "http://127.0.0.1:8080/events"])
	var own := Cli.parse(["--url", "https://gradient.example", "--fleet-url", "http://feed.example/fleet", "--control-url", "http://127.0.0.1:8082", "--events-url", "http://127.0.0.1:8081/events"])
	equal([own.fleet_url, own.control_url, own.events_url], ["http://feed.example/fleet", "http://127.0.0.1:8082", "http://127.0.0.1:8081/events"], "a flag given wins")
	var replay := Cli.parse(["--file", "x"])
	equal([replay.fleet_url, replay.control_url, replay.events_url], ["", "", ""], "a replay has no server to derive from")
	check(Cli.parse(["--file", "x", "--events-url", "127.0.0.1:8081"]).error != "", "--events-url needs a scheme")
	equal(Cli.parse(["--file", "x", "--events-url", "http://127.0.0.1:8081/events"]).events_url, "http://127.0.0.1:8081/events")


func test_fleet_feed_is_optional_and_works_with_replay() -> void:
	var options := Cli.parse(["--file", "x", "--fleet-url", "http://127.0.0.1:8080/fleet", "--fleet-poll", "2"])
	equal([options.fleet_url, options.fleet_poll, options.error], ["http://127.0.0.1:8080/fleet", 2.0, ""])
	equal([Cli.parse(["--file", "x"]).fleet_url, Cli.parse(["--file", "x"]).fleet_poll], ["", 5.0])
	check(Cli.parse(["--file", "x", "--fleet-url", "ftp://nope"]).error != "", "scheme")
	check(Cli.parse(["--file", "x", "--fleet-poll", "0"]).error != "", "poll above 0")
	equal(Cli.parse(["--url", "https://gradient.example", "--fleet-url", "http://feed.example/fleet?wait=20"]).error, "")


func test_a_retired_option_is_ignored_with_its_value_instead_of_failing() -> void:
	var options := Cli.parse(["--file", "x", "--dot-ratio", "100"])
	equal([options.error, options.ignored, options.file], ["", ["--dot-ratio"], "x"], "an old command still launches")
	equal(Cli.parse(["--file", "x", "--dot-ratio=auto"]).ignored, ["--dot-ratio"], "the = form too")
	equal(Cli.parse(["--dot-ratio", "100", "--file", "x"]).error, "", "wherever it sits")
	check(Cli.parse(["--file", "x", "--no-such-option", "1"]).error.begins_with("unknown option"), "an unknown option still fails")


func test_the_screen_effects_have_a_scale_and_a_switch() -> void:
	near(Cli.parse(["--file", "x"]).screen_fx, Transmission.SCREEN_FX)
	near(Cli.parse(["--file", "x", "--screen-fx", "0.8"]).screen_fx, 0.8)
	near(Cli.parse(["--file", "x", "--calm"]).screen_fx, 0.0)
	check(Cli.parse(["--file", "x", "--screen-fx", "3"]).error != "")
	check(Cli.parse(["--file", "x", "--screen-fx", "lots"]).error != "")
	equal(Cli.parse(["--file", "x", "--screen-fx", "0"]).error, "")


func test_view_only_is_a_switch() -> void:
	check(not Cli.parse(["--file", "x"]).view_only)
	check(Cli.parse(["--file", "x", "--view-only"]).view_only)
	equal(Cli.parse(["--url", "https://gradient.example", "--view-only"]).error, "")


func test_comets_take_a_multiplier_and_calm_keeps_one() -> void:
	equal(Cli.parse(["--file", "x"]).comets, Cli.COMETS, "more than one by default")
	check(Cli.COMETS >= 4.0, "clearly more")
	equal(Cli.parse(["--file", "x", "--calm"]).comets, 1.0, "calm keeps one comet a message")
	equal(Cli.parse(["--file", "x", "--comets", "8"]).comets, 8.0)
	equal(Cli.parse(["--file", "x", "--calm", "--comets", "6"]).comets, 6.0, "a given number wins over calm")
	equal(Cli.parse(["--file", "x", "--comets", "6", "--calm"]).comets, 6.0, "in either order")
	equal(Cli.parse(["--file", "x", "--screen-fx", "0"]).comets, Cli.COMETS, "the screen's stillness alone changes no traffic")
	for value in ["0", "0.5", "17", "many"]:
		check(Cli.parse(["--file", "x", "--comets", value]).error != "", "--comets %s" % value)
	check(Cli.parse(["--file", "x", "--comets"]).error != "", "--comets without a number")


func test_solver_dial_is_plane_unless_facing_is_asked_for() -> void:
	equal(Cli.parse(["--file", "x"]).solver_dial, "plane")
	equal(Cli.parse(["--file", "x", "--solver-dial", "facing"]).solver_dial, "facing")
	equal(Cli.parse(["--file", "x", "--solver-dial", "plane"]).solver_dial, "plane")
	check(Cli.parse(["--file", "x", "--solver-dial", "sideways"]).error != "")
	check(Cli.parse(["--file", "x", "--solver-dial"]).error != "")
	equal([Cli.parse(["--file", "x"]).font_width, Cli.parse(["--file", "x", "--font-width", "regular"]).font_width, Cli.parse(["--file", "x", "--font-width", "narrow"]).font_width], ["narrow", "regular", "narrow"], "the text's width: narrow unless asked")
	equal([Cli.parse(["--file", "x"]).font_dir, Cli.parse(["--file", "x", "--font-dir", "/fonts"]).font_dir], ["", "/fonts"])
	check(Cli.parse(["--file", "x", "--font-dir"]).error != "" and Cli.USAGE.contains("--font-dir"))
	check(Cli.parse(["--file", "x", "--font-width", "wide"]).error != "" and Cli.parse(["--file", "x", "--font-width"]).error != "" and Cli.USAGE.contains("--font-width"))
	check(Cli.USAGE.contains("--solver-dial plane|facing"))

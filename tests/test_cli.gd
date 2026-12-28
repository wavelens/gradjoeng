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
	for url in ["http://gradient.example", "http://10.0.0.1:3000/ci"]:
		check(Cli.parse(["--url", url, "--token", "t"]).is_token_sent_unencrypted(), url)
	for url in ["https://gradient.example", "http://localhost:3000", "http://127.0.0.1", "http://[::1]:3000/", "http://[::1]"]:
		check(not Cli.parse(["--url", url, "--token", "t"]).is_token_sent_unencrypted(), url)
	check(not Cli.parse(["--url", "http://gradient.example"]).is_token_sent_unencrypted(), "no token")

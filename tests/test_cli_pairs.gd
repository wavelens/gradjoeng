# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_one_connection_reads_as_it_always_did() -> void:
	var options := Cli.parse(["--url", "http://127.0.0.1:8080", "--token", "t1", "--poll", "2"])
	equal(options.pairs.size(), 1)
	equal([options.url, options.token, options.poll], ["http://127.0.0.1:8080", "t1", 2.0], "the fields mirror the first connection")
	equal([options.pairs[0].url, options.pairs[0].token, options.pairs[0].fleet_url], ["http://127.0.0.1:8080", "t1", "http://127.0.0.1:8080/fleet"], "with its feeds derived")
	var replay := Cli.parse(["--file", "x", "--fleet-url", "http://127.0.0.1:8090/fleet"])
	equal([replay.pairs.size(), replay.pairs[0].url, replay.pairs[0].fleet_url], [1, "", "http://127.0.0.1:8090/fleet"], "a replay is the one connection, without a server")


func test_each_url_starts_a_connection_and_the_flags_after_it_belong_to_it() -> void:
	var options := Cli.parse(["--url", "http://127.0.0.1:8080", "--token", "t1", "--url", "http://127.0.0.1:8081", "--token", "t2", "--fleet-poll", "9", "--url", "http://127.0.0.1:8083", "--token", "t3", "--control-url", "http://127.0.0.1:8091"])
	equal(options.error, "")
	equal(options.pairs.size(), 3)
	equal(options.pairs.map(func(pair: Cli.Connection) -> String: return pair.url), ["http://127.0.0.1:8080", "http://127.0.0.1:8081", "http://127.0.0.1:8083"], "in the order typed")
	equal(options.pairs.map(func(pair: Cli.Connection) -> String: return pair.token), ["t1", "t2", "t3"], "each token with its own server")
	equal([options.pairs[0].fleet_poll, options.pairs[1].fleet_poll, options.pairs[2].fleet_poll], [5.0, 9.0, 5.0], "a poll flag goes to the connection before it")
	equal([options.pairs[1].control_url, options.pairs[2].control_url], ["http://127.0.0.1:8081/control", "http://127.0.0.1:8091"], "feeds derived per connection, a flag given wins")
	equal([options.url, options.token], ["http://127.0.0.1:8080", "t1"], "the options' own fields are the first connection's")
	var leading := Cli.parse(["--token", "t1", "--url", "http://127.0.0.1:8080", "--url", "http://127.0.0.1:8081"])
	equal([leading.error, leading.pairs[0].token, leading.pairs[1].token], ["", "t1", ""], "a flag before the first --url belongs to the first connection")


func test_every_connection_is_checked_and_its_token_file_read() -> void:
	check(Cli.parse(["--url", "http://127.0.0.1:8080", "--url", "nope"]).error.begins_with("--url needs"), "a bad second server is an error")
	check(Cli.parse(["--url", "http://127.0.0.1:8080", "--url", "http://127.0.0.1:8081", "--token", "t", "--token-file", "f"]).error.contains("exclusive"), "token and token file clash within a connection")
	equal(Cli.parse(["--url", "http://127.0.0.1:8080", "--token", "t", "--url", "http://127.0.0.1:8081", "--token-file", "x"]).error.contains("exclusive"), false, "but not across connections")
	var missing := Cli.parse(["--url", "http://127.0.0.1:8080", "--url", "http://127.0.0.1:8081", "--token-file", "/nonexistent/token"])
	check(missing.error.contains("Cannot read --token-file"), "a second connection's token file is read too: %s" % missing.error)
	var first := Cli.parse(["--url", "http://127.0.0.1:8080", "--token", "a", "--url", "http://192.0.2.1:3000", "--token", "b"])
	check(first.is_token_sent_unencrypted(), "any connection sending its token in the clear is noticed")
	check(not Cli.parse(["--url", "http://127.0.0.1:8080", "--token", "a", "--url", "http://[::1]:8081", "--token", "b"]).is_token_sent_unencrypted())
	check(Cli.USAGE.contains("[--url URL"), "the usage names the repeat")

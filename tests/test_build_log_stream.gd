# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_uuid_comes_from_the_picked_body_and_the_endpoint_from_the_base() -> void:
	equal(BuildLogStream.uuid_of("01a2b5b7-0000-7000-8000-000000000001/01A2B5C5-AA60-756A-93E0-E50D07FA27A5"), "01a2b5c5-aa60-756a-93e0-e50d07fa27a5", "a build's id is evaluation/build; the uuid is lower case")
	equal(BuildLogStream.uuid_of("eval/build-7"), "", "a replay's made-up ids have no log")
	equal(BuildLogStream.uuid_of(""), "")
	var plain := BuildLogStream.endpoint("http://gradient.example", "u")
	equal([plain["host"], plain["port"], plain["tls"], plain["path"]], ["gradient.example", 80, false, "/api/v1/builds/u/log"])
	var secure := BuildLogStream.endpoint("https://ci.example.com/", "u")
	equal([secure["host"], secure["port"], secure["tls"], secure["path"]], ["ci.example.com", 443, true, "/api/v1/builds/u/log"], "a trailing slash is dropped")
	var prefixed := BuildLogStream.endpoint("http://localhost:3000/ci", "u")
	equal([prefixed["host"], prefixed["port"], prefixed["path"]], ["localhost", 3000, "/ci/api/v1/builds/u/log"], "the base's own path prefix is kept")
	var six := BuildLogStream.endpoint("http://[::1]:8080", "u")
	equal([six["host"], six["port"]], ["::1", 8080])
	equal(BuildLogStream.endpoint("https://[::1]", "u")["port"], 443)


func test_lines_are_cut_at_line_ends_and_a_cut_character_waits_for_its_rest() -> void:
	var parts := BuildLogStream.split_lines("\"a\"\n\"b\"\n\"c".to_utf8_buffer())
	equal(Array(parts[0]), ["\"a\"", "\"b\""])
	equal(parts[1].get_string_from_utf8(), "\"c", "the last, unfinished line stays as bytes")
	var umlaut := "\"ü\"\n".to_utf8_buffer()
	var head := umlaut.slice(0, 2)
	equal(Array(BuildLogStream.split_lines(head)[0]), [], "no line end yet: nothing")
	equal(BuildLogStream.split_lines(head)[1], head, "the half character waits")
	equal(Array(BuildLogStream.split_lines(umlaut)[0]), ["\"ü\""])
	equal(BuildLogStream.split_lines(PackedByteArray())[1].size(), 0)


func test_lines_land_on_the_state_keepalives_change_nothing_and_errors_are_named() -> void:
	var state := BuildLogStream.fresh()
	state = BuildLogStream.apply(state, "\"one\\n\"")
	equal([state["text"], state["chunks"], state["done"]], ["one\n", 1, false])
	state = BuildLogStream.apply(state, "\"\"")
	equal([state["text"], state["chunks"]], ["one\n", 1], "a keepalive changes nothing")
	state = BuildLogStream.apply(state, "\"two\"")
	equal(state["text"], "one\ntwo")
	state = BuildLogStream.apply(state, "{\"error\": \"access lost\"}")
	equal(state["error"], "access lost")
	state = BuildLogStream.apply(state, "\"three\"")
	equal([state["text"], state["error"]], ["one\ntwothree", ""], "the next chunk clears the error")
	equal(BuildLogStream.apply(state, "not json")["text"], state["text"], "garbage is ignored")
	equal(BuildLogStream.apply(state, "[1, 2]")["text"], state["text"])


func test_nothing_is_followed_without_a_base_or_an_id() -> void:
	var stream := BuildLogStream.new()
	check(not stream.following())
	stream.follow("01a2b5c5-aa60-756a-93e0-e50d07fa27a6")
	check(not stream.following(), "no base: nothing to follow")
	stream.base = "http://127.0.0.1:1"
	stream.follow("")
	check(not stream.following(), "no id: nothing to follow")
	stream.follow("01a2b5c5-aa60-756a-93e0-e50d07fa27a6")
	check(stream.following() and stream.follows("01a2b5c5-aa60-756a-93e0-e50d07fa27a6"))
	equal([stream.state["text"], stream.state["done"], stream.state["connects"]], ["", false, 1], "a fresh state, one connection opened")
	stream.stop()
	check(not stream.following())
	stream.free()

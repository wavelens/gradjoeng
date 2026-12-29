# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_bridge_base_and_the_uuid_come_from_the_feed_url_and_the_body_id() -> void:
	equal(LogTail.bridge_base("http://127.0.0.1:8080/fleet"), "http://127.0.0.1:8080")
	equal(LogTail.bridge_base("http://127.0.0.1:8080/fleet/"), "http://127.0.0.1:8080")
	equal(LogTail.bridge_base("http://bridge:1/feed"), "http://bridge:1/feed", "a feed not under /fleet: the same base")
	equal(LogTail.uuid_of("01a2b5b7-0000-7000-8000-000000000001/01A2B5C5-AA60-756A-93E0-E50D07FA27A5"), "01a2b5c5-aa60-756a-93e0-e50d07fa27a5", "a build's id is evaluation/build; the uuid is lower case")
	equal(LogTail.uuid_of("01a2b5c5-aa60-756a-93e0-e50d07fa27a6"), "01a2b5c5-aa60-756a-93e0-e50d07fa27a6", "an exec job's id is bare")
	equal(LogTail.uuid_of("eval/build-7"), "", "a replay's made-up ids have no log")
	equal(LogTail.uuid_of(""), "")
	equal(LogTail.path_of("build", "u", 40), "/log/build/u?since=40")
	equal(LogTail.path_of("build", "u", LogTail.NEWEST), "/log/build/u?since=-1&limit=%d" % LogTail.WINDOW, "the first read: the newest window")
	equal(LogTail.window_path("exec", "u", 4000, 2000), "/log/exec/u?from=4000&limit=2000", "a window of the whole log")
	equal(LogTail.window_path("exec", "u", LogTail.NEWEST, 500), "/log/exec/u?since=-1&limit=500", "the newest window again")
	equal(LogTail.error_text("HTTP 404: Build not found"), "log not visible to the reading account (HTTP 404)", "a 404 is the account's sight, not a lost build")
	equal(LogTail.error_text("HTTP 403"), "log not visible to the reading account (HTTP 403)")
	equal(LogTail.error_text("HTTP 500: boom"), "HTTP 500: boom")
	equal(LogTail.error_text(""), "")


func test_documents_land_as_they_came_and_the_cursor_moves_to_the_bridges_end() -> void:
	var state := LogTail.fresh()
	equal(state["cursor"], LogTail.NEWEST, "a fresh tail asks for the newest window first")
	state = LogTail.apply(state, {"from": 2, "cursor": 6, "text": "b\ncd", "done": false, "error": "", "head": 0})
	equal([state["from"], state["text"], state["cursor"], state["done"], state["polls"]], [2, "b\ncd", 6, false, 1], "the newest window as it came; the cursor is the bridge's end")
	state = LogTail.apply(state, {"from": 6, "cursor": 8, "text": "e\n", "done": true})
	equal([state["from"], state["text"], state["cursor"], state["done"], state["truncated"]], [6, "e\n", 8, true, false], "the next document alone: the tail keeps no text")
	state = LogTail.apply(state, {"from": 0, "cursor": 8, "text": "a\n", "head": 0})
	equal([state["from"], state["text"], state["cursor"]], [0, "a\n", 8], "a window from the start lands the same way")
	state = LogTail.apply(state, {"from": 9, "cursor": 12, "text": "xyz", "head": 9, "truncated": true})
	equal([state["head"], state["truncated"]], [9, true], "a bridge that lost the start says so")
	state = LogTail.apply(state, {"from": 0, "cursor": 2, "text": "ne", "error": "HTTP 404: Build not found"})
	equal([state["cursor"], state["error"], state["polls"]], [12, "HTTP 404: Build not found", 5], "the cursor never moves back")
	var tail := LogTail.new()
	check(not tail.following())
	tail.follow("build", "01a2b5c5-aa60-756a-93e0-e50d07fa27a6")
	check(not tail.following(), "no bridge base: nothing to follow")
	tail.base = "http://127.0.0.1:1"
	tail.follow("build", "")
	check(not tail.following(), "no id: nothing to follow")
	tail.free()

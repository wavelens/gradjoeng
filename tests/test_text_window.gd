# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_documents_land_by_range_and_the_window_stays_within_a_size() -> void:
	var window := TextWindow.new()
	check(window.is_empty() and not window.has_earlier() and not window.has_later())
	equal(window.take({"from": 100, "text": "ghi\n", "cursor": 104, "head": 0}), "reset", "the first document starts the window")
	equal([window.from, window.end(), window.total, window.has_earlier(), window.has_later()], [100, 104, 104, true, false])
	equal(window.take({"from": 104, "text": "jkl\n", "cursor": 108}), "append", "a document at the end goes on")
	equal(window.text, "ghi\njkl\n")
	equal(window.take({"from": 96, "text": "def\n", "cursor": 108}), "prepend", "a document ending where the window starts goes in front")
	equal([window.from, window.text], [96, "def\nghi\njkl\n"])
	equal(window.take({"from": 94, "text": "c\nDEF\ngh", "cursor": 108}), "merge", "an overlapping document is merged, its text winning")
	equal([window.from, window.text], [94, "c\nDEF\nghi\njkl\n"])
	equal(window.take({"from": 106, "text": "L\nmno", "cursor": 111}), "merge", "an overlap at the end too")
	equal([window.end(), window.text, window.total], [111, "c\nDEF\nghi\njkL\nmno", 111])
	equal(window.take({"from": 111, "text": "", "cursor": 120, "head": 0}), "none", "an empty document only moves the counts")
	equal([window.text, window.total, window.has_later()], ["c\nDEF\nghi\njkL\nmno", 120, true])
	equal(window.earlier(10), [84, 10], "the chunk before the window")
	equal(window.earlier(200), [0, 94], "lifted to the head")
	equal(window.later(5), [111, 5], "the chunk after the window")
	equal(window.later(50), [111, 9], "within the total")
	equal(window.take({"from": 300, "text": "far", "chars": 303, "head": 290}), "reset", "a document apart from the window starts it over (an answer says `chars`)")
	equal([window.from, window.text, window.total, window.head, window.has_earlier()], [300, "far", 303, 290, true])
	equal(window.earlier(100), [290, 10], "never before the head")
	window.take({"from": 0, "text": "one\ntwo\nthree\nfour\n", "cursor": 19, "head": 0})
	equal(window.trim(12, true), "one\ntwo\n", "trimmed to the newest, from a line start")
	equal([window.from, window.text], [8, "three\nfour\n"])
	equal(window.trim(100, true), "", "within the size: nothing cut")
	window.take({"from": 0, "text": "one\ntwo\nthree\nfour\n", "cursor": 19})
	equal(window.trim(12, false), "three\nfour\n", "trimmed to the oldest, to a line end")
	equal([window.from, window.text], [0, "one\ntwo\n"])
	window.reset()
	check(window.is_empty() and window.total == 0 and window.head == 0)


## The pane in the live tree: the newest window of a long log shown, the view scrolled to the top
## asks for the chunk before it, the chunk lands above the line being read (which stays put), and
## following again asks for the newest window.
func test_the_pane_pages_back_through_the_source_and_keeps_the_line_being_read() -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var pane := OutputPane.new()
	pane.size = Vector2(420.0, 220.0)
	tree.root.add_child(pane)
	var asked := []
	pane.chunk_wanted.connect(func(from: int, limit: int) -> void: asked.append([from, limit]))
	var whole := ""
	for index in 4000:
		whole += "line %05d of the metrics\n" % index
	var source := {"kind": "result", "seq": 7}
	var newest := whole.substr(whole.length() - 20000)
	pane.show_window("worker_metrics w-1", source, {"from": whole.length() - 20000, "text": newest, "chars": whole.length(), "head": 0}, "answer", "4:20PM")
	for frame in 4:
		await tree.process_frame
	check(pane.above_mark.visible and not pane.below_mark.visible, "the marks: more above, nothing below")
	check(pane.follow and asked.is_empty(), "followed to the end, nothing asked yet")
	var bar := pane._scroll.get_v_scroll_bar()
	var segments: Array = pane.band_segments()
	check(segments[0] > 0.7 and segments[1] == 1.0 and segments[3] == 1.0, "the band: the window at the end of the whole, the page at its end: %s" % str(segments))
	pane._scroll.scroll_vertical = int(bar.max_value / 2.0)
	await tree.process_frame
	check(not pane.follow and asked.is_empty(), "scrolled up into the middle of the window: held, nothing asked")
	pane._scroll.scroll_vertical = 0
	await tree.process_frame
	equal(asked, [[whole.length() - 20000 - OutputPane.CHUNK, OutputPane.CHUNK]], "at the top: the chunk before the window is asked")
	pane._scroll.scroll_vertical = 10
	await tree.process_frame
	equal(asked.size(), 1, "one ask in flight at a time")
	var top := pane.top_line()
	var from: int = asked[0][0]
	pane.show_window("worker_metrics w-1", source, {"from": from, "text": whole.substr(from, OutputPane.CHUNK), "chars": whole.length(), "head": 0}, "answer", "4:20PM")
	for frame in 6:
		await tree.process_frame
	equal(pane.window.from, from, "the chunk is laid in above")
	check(pane.top_line().ends_with(top) and pane.top_line().begins_with("line "), "the line being read stays put (now with its start): %s" % pane.top_line())
	check(pane._scroll.scroll_vertical > 100, "the view moved down by the chunk's height: %d" % pane._scroll.scroll_vertical)
	pane._scroll.scroll_vertical = 0
	await tree.process_frame
	equal(asked.size(), 2, "at the top again: the next chunk")
	equal(asked[1][0], maxi(from - OutputPane.CHUNK, 0))
	pane.show_window("worker_metrics w-1", source, {"from": asked[1][0], "text": whole.substr(asked[1][0], from - asked[1][0]), "chars": whole.length(), "head": 0}, "answer", "4:20PM")
	await tree.process_frame
	check(pane.window.text.length() <= OutputPane.WINDOW_MAX and pane.window.has_later(), "the window stays bounded: its end was cut, so there is more below")
	check(pane.below_mark.visible, "and the mark says so")
	pane.show_window("worker_metrics w-1", source, {"from": whole.length(), "text": "more\n", "chars": whole.length() + 5, "head": 0}, "answer", "4:20PM")
	equal(pane.window.total, whole.length() + 5, "text past a held window is counted, not laid in")
	check(not pane.window.text.ends_with("more\n"))
	pane.set_follow(true)
	equal(asked.size(), 3, "following again asks for the newest window")
	equal(asked[2][0], OutputPane.NEWEST)
	pane.show_window("worker_metrics w-1", {"kind": "result", "seq": 8}, {"from": 0, "text": "short\n", "chars": 6, "head": 0}, "answer", "4:21PM")
	equal([pane.window.from, pane.window.text, pane.above_mark.visible, pane.below_mark.visible], [0, "short\n", false, false], "another source starts the window over")
	pane.show_window("worker_metrics w-1", {"kind": "result", "seq": 9}, {"from": 20, "text": "tail\n", "chars": 25, "head": 20, "truncated": true}, "answer", "4:22PM")
	check(pane.count_label.text.ends_with(" · oldest cut") and not pane.above_mark.visible, "a server that lost the start: the count says so, nothing is above")
	tree.root.remove_child(pane)
	pane.free()

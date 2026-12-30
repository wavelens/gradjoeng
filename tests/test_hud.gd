# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_contact_line_lists_dect_only_when_given() -> void:
	equal(Hud.contact_line("1234"), "Matrix: @derdennisop:matrix.org   Dect: 1234")
	equal(Hud.contact_line(""), "Matrix: @derdennisop:matrix.org")


func test_quiet_text_counts_seconds_minutes_and_hours() -> void:
	equal(Hud.quiet_text(42.9), "42s")
	equal(Hud.quiet_text(185.0), "3m")
	equal(Hud.quiet_text(3600.0 * 2 + 65.0), "2h01m")


func test_fit_line_cuts_a_long_line_with_an_ellipsis_and_leaves_a_short_one() -> void:
	equal(Hud.fit_line("short", 10.0), "short")
	equal(Hud.fit_line("short", 0.0), "short", "no width, no cut")
	equal(Hud.fit_line("a long line of text", 10.0), "a long li…", "cut to the width, the ellipsis counted")
	equal(Hud.fit_line("a long line of text", 8.0), "a long…", "a cut at a space drops the space")
	var wide := func(text: String) -> float: return text.length() * 2.0
	equal(Hud.fit_line("a long line of text", 20.0, wide), "a long li…", "measured, not counted")
	equal(Hud.fit_line("abcdef", 1.0), "…")


func test_bottom_offsets_frame_the_minimum_size_at_the_bottom_edge() -> void:
	equal(Hud.bottom_offsets(Vector2(300.0, 80.0), -14.0, 20.0, false), {"top": -94.0, "bottom": -14.0, "left": 20.0, "right": 320.0}, "a left feed")
	equal(Hud.bottom_offsets(Vector2(120.0, 40.0), -50.0, -14.0, true), {"top": -90.0, "bottom": -50.0, "left": -134.0, "right": -14.0}, "a right feed hangs from its right edge")


func test_fit_rows_keeps_the_newest_rows_that_fit_and_always_one() -> void:
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 34.0, 17.0]), 60.0), 2, "17 + 17 fit, the 34 would not")
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 34.0, 17.0]), 85.0), 4)
	equal(Hud.fit_rows(PackedFloat32Array([17.0, 17.0, 17.0]), 38.0, 4.0), 2, "the separation counts between rows")
	equal(Hud.fit_rows(PackedFloat32Array([50.0, 17.0]), 10.0), 1, "the newest row always shows")
	equal(Hud.fit_rows(PackedFloat32Array(), 100.0), 0)


## The suite runs no frame, so no label has a layout here: the room and the showing are pinned by
## themselves (the windowed smoke measures the feed with real lines).
func test_the_feed_room_ends_under_the_header_and_the_oldest_rows_hide_first() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var window: float = hud._window_height()
	var header_bottom: float = hud._header.position.y + hud._header.size.y if hud._header else Hud.HEADER_AT.y
	near(hud.feed_room(), window - Hud.FEED_MARGIN - header_bottom - Hud.FEED_TOP_GAP, 0.01, "no band: the window's bottom margin up to the gap under the header")
	hud._inset = 89.0
	near(hud.feed_room(), window - 89.0 - Hud.FEED_MARGIN - header_bottom - Hud.FEED_TOP_GAP, 0.01, "the band takes its height")
	near(hud.traffic_room(), window - 89.0 - 2.0 * Hud.FEED_MARGIN, 0.01, "the traffic feed may reach the window's top margin")
	var labels: Array[Label] = []
	for index in 14:
		labels.append(Label.new())
	Hud._show_rows(labels, 3)
	equal(labels.filter(func(label: Label) -> bool: return label.visible).size(), 3)
	check(labels[0].visible and labels[2].visible and not labels[3].visible and not labels[13].visible, "the newest three show, the older ones hide")
	Hud._show_rows(labels, labels.size())
	equal(labels.filter(func(label: Label) -> bool: return label.visible).size(), labels.size(), "every line back")
	for label in labels:
		label.free()
	hud.free()


## The feed's rect follows the panels and its own lines alone: a height it grew to while its lines
## wrapped beside an open panel is not kept when the panel closes, so the bottom line stays on the
## bottom edge through any sequence of opens and closes.
func test_the_feed_sits_on_its_bottom_edge_however_the_panels_came_and_went() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var feed: VBoxContainer = hud._feed
	var traffic: VBoxContainer = hud._traffic
	var first := {}
	for step in [[0.0, 0.0, 1], [300.0, 0.0, 3], [0.0, 0.0, 1], [0.0, 574.0, 4], [300.0, 574.0, 6], [0.0, 0.0, 1], [0.0, 574.0, 2], [0.0, 0.0, 1]]:
		hud._left_inset = step[0]
		hud._right_inset = step[1]
		hud._traffic_inset = step[1]
		for label in hud._headlines:
			label.text = "\n".join(PackedStringArray(Array(range(step[2])).map(func(_i: int) -> String: return "a wrapped row")))
		hud.place_feeds()
		var minimum := feed.get_combined_minimum_size()
		near(feed.offset_bottom, -Hud.FEED_MARGIN, 0.01, "the bottom edge sits on the margin (%s)" % [step])
		near(feed.offset_top, feed.offset_bottom - minimum.y, 0.01, "the top edge is its own minimum height above (%s)" % [step])
		near(feed.offset_left, Hud.FEED_MARGIN + step[0], 0.01, "the left edge follows the list (%s)" % [step])
		near(feed.size.y, minimum.y, 0.01, "no height carries over (%s)" % [step])
		near(traffic.offset_right, -Hud.FEED_MARGIN - step[1], 0.01, "the traffic feed hangs from the controls panel's edge (%s)" % [step])
		if first.is_empty():
			first = {"top": feed.offset_top, "bottom": feed.offset_bottom, "left": feed.offset_left}
	equal({"top": feed.offset_top, "bottom": feed.offset_bottom, "left": feed.offset_left}, first, "back to where it started once everything is closed again")
	hud.free()


func test_the_hidden_fleet_band_leaves_a_b_tab_at_the_bottom_centre() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	equal(hud.fleet_tab_shown(), false, "no band, no tab")
	hud._place_fleet_tab()
	equal(hud._fleet_tab.visible, false)
	var panel := FleetPanel.new(5.0)
	panel.visible = false
	hud.attach_fleet(panel)
	equal(hud.fleet_tab_shown(), true, "the hidden band leaves its tab")
	hud._place_fleet_tab()
	equal([hud._fleet_tab.visible, hud._fleet_tab.text], [true, "▸ b fleet"], "the tab names the key")
	var width := hud.get_viewport().get_visible_rect().size.x if hud.get_viewport() else 1152.0
	near(hud._fleet_tab.offset_left, (width - Hud.FLEET_TAB_SIZE.x) / 2.0, 0.01, "centred")
	near(hud._fleet_tab.offset_bottom, -Hud.FEED_MARGIN, 0.01, "on the bottom margin")
	var asked := [0]
	hud.fleet_requested.connect(func() -> void: asked[0] += 1)
	hud._fleet_tab.pressed.emit()
	equal(asked[0], 1, "a click asks for the band")
	panel.visible = true
	hud._place_fleet_tab()
	equal([hud.fleet_tab_shown(), hud._fleet_tab.visible], [false, false], "the band back, the tab gone")
	hud.free()


func test_the_log_over_the_tree_reads_plain_and_the_tree_stops_above_it() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	equal(hud.log_over_tree(), false, "the solar system's feeds are no log over the tree")
	hud.set_feeds(true, true)
	equal(hud.log_over_tree(), false, "folded away")
	var whole := hud.tree_room()
	hud.set_feeds(false, true)
	equal(hud.log_over_tree(), true, "unfolded over the tree")
	hud._headlines[0].text = "a headline"
	for index in 6:
		hud._messages[index].text = "a message"
	hud.place_feeds()
	var room := hud.tree_room()
	var traffic_top: float = hud._window_height() - Hud.FEED_MARGIN - hud._traffic.get_combined_minimum_size().y
	near(room.end.y, traffic_top - Hud.LOG_PAD - Hud.FEED_MARGIN, 0.01, "the tree stops above the higher feed's box (six lines of traffic against one headline over the tab)")
	equal(room.end.y < whole.end.y, true, "less room than with the feeds folded")
	var label := Label.new()
	var labels: Array[Label] = [label]
	var lines: Array[Bodies.Headline] = [Bodies.Headline.new("old news", "info", 0.0, "", "")]
	var text := func(line: Bodies.Headline) -> String: return line.text
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text)
	near(label.modulate.a, 0.15, 0.01, "an old line fades in the solar system")
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, false, true)
	near(label.modulate.a, 1.0, 0.01, "over the tree it reads at full strength")
	label.free()
	var box := VBoxContainer.new()
	box.position = Vector2(10.0, 100.0)
	var rows: Array[Label] = []
	for text_of in ["", "", "one", "two"]:
		var row := Label.new()
		row.text = text_of
		rows.append(row)
		box.add_child(row)
	rows[0].position = Vector2(0.0, 0.0)
	rows[0].size = Vector2(80.0, 12.0)
	rows[1].position = Vector2(0.0, 12.0)
	rows[1].size = Vector2(80.0, 12.0)
	rows[2].position = Vector2(0.0, 24.0)
	rows[2].size = Vector2(80.0, 12.0)
	rows[3].position = Vector2(0.0, 36.0)
	rows[3].size = Vector2(80.0, 12.0)
	near(Hud.text_rect(box).position.y, rows[2].get_global_rect().position.y, 0.01, "the box starts at the first row that says something")
	near(Hud.text_rect(box).end.y, rows[3].get_global_rect().end.y, 0.01, "and ends under the last")
	check(Hud.text_rect(box).position.y > box.position.y, "the empty rows above take no box")
	box.free()
	hud.free()


## The feeds unfold over the tree by sliding in over FOLD_SECONDS: the tree is laid out against
## where the boxes settle from the first frame on (one reflow, not one per frame of the slide), and
## each box keeps to LOG_SHARE of the room under the header so the tree keeps the rest.
func test_the_log_boxes_leave_the_tree_its_room_and_it_reflows_once_as_they_unfold() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	for label in hud._headlines:
		label.text = "a headline that never ends"
	for label in hud._messages:
		label.text = "a message"
	hud.set_feeds(true, true)
	hud.place_feeds()
	hud._fold_feeds(1.0)
	var whole := hud.tree_room()
	var under_header: float = hud._window_height() - Hud.FEED_MARGIN - hud._header_bottom() - Hud.FEED_TOP_GAP
	hud.set_feeds(false, true)
	near(hud.feed_room(), under_header * Hud.LOG_SHARE, 0.01, "a box over the tree takes at most its share of the room under the header")
	near(hud.traffic_room(), hud.feed_room(), 0.01, "both boxes stop at the same height")
	var rooms: Array[Rect2] = []
	for frame in 12:
		hud.place_feeds()
		hud._fold_feeds(0.05)
		rooms.append(hud.tree_room())
	check(rooms.all(func(room: Rect2) -> bool: return room.is_equal_approx(rooms[0])), "the tree's room holds still while the boxes slide in: %s" % [rooms])
	near(hud.fold, 0.0, 1e-4, "the boxes have settled")
	var higher := minf(hud._feed.position.y, hud._traffic.position.y)
	near(rooms[0].end.y, higher - Hud.LOG_PAD - Hud.FEED_MARGIN, 0.01, "and the tree stops where the higher box settled")
	check(hud._feed.get_combined_minimum_size().y <= hud.feed_room() + 0.01, "the headline box keeps to its share")
	var least := whole.size.y * (1.0 - Hud.LOG_SHARE) - Hud.FEEDS_TAB_SIZE.y - Hud.FEEDS_TAB_CLEAR - Hud.LOG_PAD - Hud.FEED_MARGIN
	check(rooms[0].size.y >= least - 0.01, "the tree keeps its share of the room: %.0f of %.0f px" % [rooms[0].size.y, whole.size.y])
	hud.set_feeds(true, true)
	hud.place_feeds()
	equal(hud.tree_room(), whole, "folded again: the whole room at once")
	hud.free()


func test_the_log_scrolls_stays_put_as_lines_come_and_peeks_a_lines_time_at_its_left_edge() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	if hud._feed_back == null:
		hud._ready()  # the runner's root is not in the tree yet: the boxes are built by hand
	hud.set_feeds(false, true)
	var lines: Array[Bodies.Headline] = []
	for i in 100:
		lines.push_front(Bodies.Headline.new("line %d" % i, "info", float(i)))
	var text := func(line: Bodies.Headline) -> String: return line.text
	var labels: Array[Label] = hud._headlines
	equal(labels.size(), Hud.LOG_ROWS, "rows enough for a log")
	equal(hud.log_offset("feed", lines, 10), 0, "following the end")
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, false, true, 0, -1.0, false, 10)
	equal([labels[0].text, labels[9].text, labels[10].text], ["line 99", "line 90", ""], "the newest at the bottom, ten rows")
	hud.scroll_log_by("feed", 5)
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, false, true, hud.log_offset("feed", lines, 10), -1.0, false, 10)
	equal([labels[0].text, labels[9].text], ["line 94", "line 85"], "scrolled back five")
	lines.push_front(Bodies.Headline.new("line 100", "info", 100.0))
	equal(hud.log_offset("feed", lines, 10), 6, "a line came: the box stays put")
	hud.scroll_log_by("feed", 1000)
	equal(hud.log_offset("feed", lines, 10), 91, "clamped to the oldest")
	hud.log_scroll["feed"] = 0
	lines.push_front(Bodies.Headline.new("line 101", "info", 101.0))
	equal(hud.log_offset("feed", lines, 10), 0, "following the end, the newest shows")
	hud._feed_back.visible = true
	hud._feed_back.position = Vector2(10.0, 300.0)
	hud._feed_back.size = Vector2(300.0, 200.0)
	var on_box := Vector2(100.0, 400.0)
	equal([hud.scroll_log(Vector2(500.0, 100.0), 3), hud.scroll_log(on_box, 3), hud.log_scroll["feed"]], [false, true, 3], "the wheel over the box")
	equal([hud.log_key(KEY_PAGEUP, on_box), hud.log_scroll["feed"], hud.log_key(KEY_HOME, on_box), hud.log_offset("feed", lines, 10), hud.log_key(KEY_END, on_box), hud.log_scroll["feed"], hud.log_key(KEY_A, on_box), hud.log_key(KEY_END, Vector2(500.0, 100.0))], [true, 12, true, 92, true, 0, false, false], "the keys page, jump and follow again; only on the box")
	hud.set_feeds(true, true)
	equal([hud.log_scroll["feed"], hud.log_box_at(on_box)], [0, ""], "folded away: the scroll resets and no box takes the wheel")
	hud.set_feeds(false, true)
	check(Hud.stamp(0.0).match("??:??:??") and Hud.stamp(61.0) != Hud.stamp(0.0), "a time of day with seconds: %s" % Hud.stamp(0.0))
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, true, true, 0, -1.0, false, 10)
	Hud._show_rows(labels, 10)
	labels[0].size = Vector2(300.0, 14.0)
	var rect := labels[0].get_global_rect()
	hud.pointer_override = rect.position + Vector2(5.0, 5.0)
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, true, true, 0, 1000.0, false, 10)
	equal(labels[0].text, Hud.stamp(1000.0 + 101.0) + " " + Palette.marker("info") + " line 101", "at the left edge the line's time of day shows before it")
	hud.pointer_override = rect.position + Vector2(150.0, 5.0)
	hud._fill(labels, lines, 100.0, Hud.HEADLINE_FADE, Palette.tone, text, 0.0, true, true, 0, 1000.0, false, 10)
	equal(labels[0].text, Palette.marker("info") + " line 101", "further right it does not")
	var traffic: Array[Label] = hud._messages
	hud._fill(traffic, lines, 100.0, Hud.MESSAGE_FADE, Palette.message, text, 0.0, false, true, 0, -1.0, true, 10)
	Hud._show_rows(traffic, 10)
	traffic[0].size = Vector2(300.0, 14.0)
	var right := traffic[0].get_global_rect()
	var width: float = traffic[0].get_theme_font("font").get_string_size("line 101", HORIZONTAL_ALIGNMENT_LEFT, -1, traffic[0].get_theme_font_size("font_size")).x
	hud.pointer_override = Vector2(right.end.x - width + 5.0, right.position.y + 5.0)
	hud._fill(traffic, lines, 100.0, Hud.MESSAGE_FADE, Palette.message, text, 0.0, false, true, 0, 1000.0, true, 10)
	equal(traffic[0].text, Hud.stamp(1101.0) + " line 101", "a right-aligned line peeks at the start of its text")
	hud.pointer_override = Vector2(right.position.x + 5.0, right.position.y + 5.0)
	hud._fill(traffic, lines, 100.0, Hud.MESSAGE_FADE, Palette.message, text, 0.0, false, true, 0, 1000.0, true, 10)
	equal(traffic[0].text, "line 101", "not at the label's far left")
	hud.free()


func test_the_feeds_keep_outside_the_systems_box_and_never_under_their_minimum() -> void:
	var free := Hud.feed_widths(2000.0, 0.0, 0.0, Rect2())
	near(free["feed"], 2000.0 * Hud.FEED_SHARE - Hud.FEED_MARGIN, 1e-4, "no box: the share as before")
	near(free["traffic"], free["feed"])
	var boxed := Hud.feed_widths(2000.0, 0.0, 0.0, Rect2(600.0, 100.0, 800.0, 500.0))
	near(boxed["feed"], 600.0 - 2.0 * Hud.FEED_MARGIN, 1e-4, "the headline feed stops at the box")
	near(boxed["traffic"], 2000.0 - 1400.0 - 2.0 * Hud.FEED_MARGIN, 1e-4, "the traffic feed from the right")
	var inset := Hud.feed_widths(2000.0, 200.0, 300.0, Rect2(600.0, 100.0, 800.0, 500.0))
	near(inset["feed"], 600.0 - 200.0 - 2.0 * Hud.FEED_MARGIN, 1e-4, "less the list at its side")
	near(inset["traffic"], 2000.0 - 300.0 - 1400.0 - 2.0 * Hud.FEED_MARGIN, 1e-4, "less the controls panel")
	var buried := Hud.feed_widths(2000.0, 0.0, 0.0, Rect2(-100.0, 0.0, 2200.0, 900.0))
	equal([buried["feed"], buried["traffic"]], [Hud.FEED_MIN, Hud.FEED_MIN], "a box over the whole window: the minimum, never less")


func test_a_feed_keeps_the_width_its_lines_need_inside_the_systems_box_up_to_its_share() -> void:
	var box := Rect2(-100.0, 0.0, 2200.0, 900.0)
	var needed := Hud.feed_widths(2000.0, 0.0, 0.0, box, 500.0, 700.0)
	equal([needed["feed"], needed["traffic"]], [500.0, 700.0], "the box cuts a feed only down to what its lines need")
	var capped := Hud.feed_widths(1000.0, 0.0, 0.0, box, 900.0, 900.0)
	var share := 1000.0 * Hud.FEED_SHARE - Hud.FEED_MARGIN
	near(capped["feed"], share, 1e-4, "never past its share of the window")
	near(capped["traffic"], share, 1e-4)
	var small := Hud.feed_widths(2000.0, 0.0, 0.0, box, 100.0, 100.0)
	equal([small["feed"], small["traffic"]], [Hud.FEED_MIN, Hud.FEED_MIN], "short lines: the minimum still")
	var roomy := Hud.feed_widths(2000.0, 0.0, 0.0, Rect2(600.0, 100.0, 800.0, 500.0), 300.0, 300.0)
	near(roomy["feed"], 600.0 - 2.0 * Hud.FEED_MARGIN, 1e-4, "with room beside the box the box's cut stands")


func test_the_traffic_feed_moves_left_only_when_the_controls_panel_would_reach_it() -> void:
	equal(Hud.traffic_inset(Rect2(), 500.0, 306.0), 0.0, "no panel: no shift")
	equal(Hud.traffic_inset(Rect2(900.0, 10.0, 296.0, 200.0), 500.0, 306.0), 0.0, "a short panel ends above the feed: the feed stays at the window's edge")
	equal(Hud.traffic_inset(Rect2(900.0, 10.0, 296.0, 480.0), 500.0, 306.0), 306.0, "a panel reaching the feed's top, margin included, shifts it by the panel's inset")
	equal(Hud.traffic_inset(Rect2(900.0, 10.0, 296.0, 700.0), 500.0, 306.0), 306.0, "a tall panel too")


func test_the_width_a_feeds_lines_need_is_the_widest_of_the_rows_shown() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var lines: Array[Bodies.Headline] = []
	for text in ["short", "a much longer line of traffic that needs room", "mid-sized line"]:
		lines.append(Bodies.Headline.new(text, "info", 0.0))
	var describe := func(line: Bodies.Headline) -> String: return line.text
	var font := hud._messages[0].get_theme_font("font")
	var size := hud._messages[0].get_theme_font_size("font_size")
	var longest := font.get_string_size(lines[1].text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	near(hud.natural_width(hud._messages, lines, 3, 0, describe, false), longest, 0.01, "the widest of the three")
	near(hud.natural_width(hud._messages, lines, 1, 0, describe, false), font.get_string_size("short", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 0.01, "only the rows shown count")
	near(hud.natural_width(hud._messages, lines, 2, 1, describe, false), longest, 0.01, "from the scroll offset")
	check(hud.natural_width(hud._headlines, lines, 3, 0, describe, true) > longest, "a marker in front adds to it")
	equal(hud.natural_width(hud._messages, [], 3, 0, describe, false), 0.0, "nothing: nothing")
	hud.free()


func test_a_feed_is_refilled_when_its_key_changes_and_ten_times_a_second_otherwise() -> void:
	var hud := Hud.new(false, "")
	var key := [3, 1.0, 10, 0, 300.0, false, -1, Vector2.ZERO]
	check(hud._feed_due("feed", key, 10.0), "the first ask fills")
	check(not hud._feed_due("feed", key.duplicate(), 10.05), "the same key within the interval waits")
	check(hud._feed_due("feed", [4, 2.0, 10, 0, 300.0, false, -1, Vector2.ZERO], 10.06), "a new line fills at once")
	check(not hud._feed_due("feed", [4, 2.0, 10, 0, 300.0, false, -1, Vector2.ZERO], 10.1))
	check(hud._feed_due("feed", [4, 2.0, 10, 0, 300.0, false, -1, Vector2.ZERO], 10.06 + Hud.FEED_REFILL + 0.01), "the interval passed: filled for the fades")
	check(hud._feed_due("traffic", key, 10.0), "the other feed keeps its own key")
	check(hud._feed_due("feed", [4, 2.0, 10, 0, 300.0, false, 2, Vector2(20.0, 400.0)], 10.17), "the pointer over a row fills")
	hud.free()


## The title card grows with its legend, and the slide sets the card's position while it is tall;
## once the legend hides the card is its rows' size again, both ways (a box on this layer grows to
## its minimum on its own, but never shrinks to it on its own).
func test_the_title_card_shrinks_back_to_its_rows_once_the_legend_hides() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var hud := Hud.new(false, "")
	tree.root.add_child(hud)
	for i in 3:
		await tree.process_frame
	var card: PanelContainer = hud._header
	hud._fill_rows(Header.rows("10:15:00 PM", Fleet.new(), World.new(), Transmission.new(), {}))
	for i in 3:
		await tree.process_frame
	var rows := card.size
	hud._legend.text = Header.legend(World.new())
	hud._legend.visible = true
	for i in 3:
		await tree.process_frame
	check(card.size.y > rows.y and card.size.x > rows.x, "the legend makes the card taller and wider")
	hud.card_slide(1)
	while hud._slide.running:
		hud._step_slide(0.05)
		await tree.process_frame
	hud._legend.visible = false
	for i in 3:
		await tree.process_frame
	near(card.size.y, rows.y, 0.01, "the card is its rows' height again")
	near(card.size.x, rows.x, 0.01, "and their width")
	equal(card.size, card.get_combined_minimum_size(), "no size carries over")
	hud.free()


func test_a_detection_pill_is_drawn_in_front_of_the_tree_rows() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var hover := Control.new()
	var rows := Control.new()
	hud.attach_overlay(hover)
	hud.attach_overlay(rows, true)
	check(hud.detections_over(rows), "the tree's rows are a backdrop: the pill of a new body covers them")
	check(not hud.detections_over(hover), "the hover overlays stay in front of the pills")
	var late := Control.new()
	hud.attach_overlay(late)
	check(hud.detections_over(rows), "and a later overlay does not push the rows forward")
	hud.free()


func test_the_tree_rows_end_above_a_bottom_tab() -> void:
	var hud := Hud.new(false, "")
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var open := hud.tree_room()
	hud._feeds_tab.visible = true
	var tabbed := hud.tree_room()
	near(open.end.y - tabbed.end.y, hud._feeds_tab.size.y + Hud.FEED_MARGIN, 0.01, "the rows stop a margin above the tab, never under it")
	hud.free()

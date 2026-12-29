# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_a_text_is_shown_plain_with_its_line_count_and_only_the_newest_part() -> void:
	var pane := OutputPane.new()
	check(not pane.visible, "nothing to show: no pane")
	check(not pane.page(1), "the brackets mean nothing without the pane")
	pane.show_text("log · build 01a2b5c5", "\u001b[0mone\r\ntwo\nthree", "live")
	check(pane.visible)
	equal(pane.caption_label.text, "log · build 01a2b5c5")
	equal(pane.body.text, "one\ntwo\nthree", "escape codes and carriage returns stripped")
	equal(pane.count_label.text, "3 lines")
	equal(pane.state, "live")
	check(pane.page(1) and pane.page(-1), "the brackets page the pane")
	pane.show_text("log · build 01a2b5c5", "built", "done", "whole")
	equal(pane.count_label.text, "1 line · whole")
	var long := ""
	for i in 9000:
		long += "line %d of a long log\n" % i
	pane.show_text("log · build 01a2b5c5", long, "live")
	check(pane.body.text.length() <= OutputPane.KEEP and pane.body.text.begins_with("line "), "only the newest characters are laid out, from a line start")
	check(pane.count_label.text.ends_with(" · oldest cut"), "and the count says so")
	equal(OutputPane.line_count(""), 0)
	equal(OutputPane.line_count("a\nb\n"), 2)
	equal(OutputPane.plain("\u001b[1;32mok\u001b[0m\r\n"), "ok\n")
	pane.clear()
	check(not pane.visible)
	pane.free()


func test_the_body_panel_puts_the_log_under_the_card_and_names_the_keys() -> void:
	var panel := BodyPanel.new()
	panel.show_card({"caption": {"name": "build 01a2b5c5", "color": Color.WHITE, "text": "building", "badge": ""}, "rows": [CardRows.dot("state", Color.WHITE, "building")]})
	check(not panel.output.visible and panel.hint.text == BodyPanel.HINT)
	check(not panel.output_key(KEY_BRACKETRIGHT), "no log: the brackets mean nothing")
	panel.show_output("log · build 01a2b5c5", "one\n", "live", "waiting")
	check(panel.output.visible and panel.hint.text == BodyPanel.HINT_LOG)
	equal(panel.output.count_label.text, "1 line · waiting")
	var column: Node = panel.card.get_parent()
	equal(column.get_child(column.get_children().find(panel.card) + 1), panel.output, "the log sits right under the card")
	check(panel.output_key(KEY_BRACKETRIGHT) and panel.output_key(KEY_BRACKETLEFT) and not panel.output_key(KEY_A))
	panel.show_card({"caption": {"name": "build 01a2b5c5"}, "rows": []})
	check(panel.output.visible, "a card refresh keeps the log")
	panel.clear_output()
	check(not panel.output.visible and panel.hint.text == BodyPanel.HINT)
	panel.show_output("log · build 01a2b5c5", "", "error", "HTTP 404")
	panel.show_card({})
	check(not panel.output.visible and not panel.visible, "nothing picked: the log goes with the card")
	panel.free()


func test_the_pane_follows_the_newest_line_until_scrolled_up_and_again_at_the_bottom() -> void:
	var panel := BodyPanel.new()
	check(not panel.output_key(KEY_BACKSLASH), "no log: the follow key means nothing")
	panel.show_card({"caption": {"name": "build 01a2b5c5", "color": Color.WHITE, "text": "building", "badge": ""}, "rows": []})
	panel.show_output("log · build 01a2b5c5", "one\ntwo", "live")
	var pane: OutputPane = panel.output
	check(pane.follow and pane.follow_button.on and pane._stick > 0, "a shown log follows its end, the toggle lit, the box pinned")
	check(pane.follow_button.get_parent() == pane.caption_label.get_parent(), "the toggle sits in the caption row")
	check(panel.hint.text.contains("\\ follows"), "the hint strip names the key")
	check(OutputPane.at_end(830.0, 1000.0, 170.0) and OutputPane.at_end(829.5, 1000.0, 170.0) and not OutputPane.at_end(500.0, 1000.0, 170.0) and OutputPane.at_end(0.0, 100.0, 170.0), "at the end: within a pixel of the last page, or everything fits")
	pane.scrolled(500.0, 1000.0, 170.0)
	check(not pane.follow and not pane.follow_button.on and pane._stick == 0, "scrolled up: the view holds, the toggle goes off")
	panel.show_output("log · build 01a2b5c5", "one\ntwo\nthree", "live")
	equal(pane._stick, 0, "new lines do not move a held view")
	pane.scrolled(830.0, 1000.0, 170.0)
	check(pane.follow and pane.follow_button.on, "back at the bottom: it follows again")
	pane._pinning = true
	pane.scrolled(200.0, 1000.0, 170.0)
	pane._pinning = false
	check(pane.follow, "the pane's own pinning move is not read as a scroll")
	check(pane.page(-1) and not pane.follow, "a page up holds too")
	check(panel.output_key(KEY_BACKSLASH) and pane.follow and pane._stick > 0, "the key follows again and pins the end")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		pane.follow_button._gui_input(click)
	check(not pane.follow and not pane.follow_button.on, "a click on the toggle holds the view")
	check(pane.follow_button.tip()[0].begins_with("holding"), "its tip says so")
	for button in [pane.copy_all, pane.copy_page]:
		button.position = Vector2(400.0, 0.0)
	var at_toggle := pane.follow_button.global_position + Vector2(2.0, 2.0)
	equal(panel.hover_target(at_toggle).get("key", ""), "follow", "the toggle gets a hover box like the copy glyphs")
	pane.set_follow(true)
	check(pane.follow_button.tip()[0].begins_with("following"))
	pane.set_follow(false)
	pane.clear()
	check(pane.follow, "cleared: the next output follows again")
	panel.free()


static func _log_lines(count: int, start: int = 0) -> String:
	var text := ""
	for index in count:
		text += "line %05d of the build log, %s\n" % [start + index, "x".repeat(20 + (index * 7) % 90)]
	return text


func test_the_cut_above_a_held_view_is_what_the_new_text_no_longer_shows() -> void:
	equal(OutputPane.cut_between("one\ntwo\n", 0, "one\ntwo\nthree\n", 0), "", "nothing cut: nothing to move over")
	equal(OutputPane.cut_between("one\ntwo\n", 0, "two\nthree\n", 4), "one\n", "the oldest line cut above the view")
	equal(OutputPane.cut_between("one\ntwo\n", 0, "other\n", 4), "", "a text that does not carry the old one on")
	equal(OutputPane.cut_between("one\ntwo\n", 8, "one\ntwo\n", 0), "", "a text that started over")
	var pane := OutputPane.new()
	pane.body.size = Vector2(260.0, 0.0)
	equal(pane.text_height(""), 0.0)
	var one := pane.text_height("a")
	check(one > 0.0, "a line has a height")
	equal(pane.text_height("a\n"), one, "a trailing newline ends the line, it is not one more")
	equal(pane.text_height("a\nb"), 2.0 * one, "two lines")
	equal(pane.text_height("a\n\n"), 2.0 * one, "an empty line counts")
	check(pane.text_height("x".repeat(300)) > one, "a long line wraps at the body's width")
	pane.free()


## The pane in the live tree (the headless layout is real): a long log shown, the view scrolled
## up, lines coming in leave the top line where it is, with and without the oldest cut above it.
func test_a_held_view_keeps_its_top_line_as_lines_come_in_even_as_the_oldest_are_cut() -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var pane := OutputPane.new()
	pane.size = Vector2(420.0, 220.0)
	tree.root.add_child(pane)
	var text := _log_lines(300)
	pane.show_text("log · build 01a2b5c5", text, "live")
	for frame in 4:
		await tree.process_frame
	var bar := pane._scroll.get_v_scroll_bar()
	check(bar.max_value > 3000.0, "a long log laid out: %.0f px" % bar.max_value)
	check(pane.follow and OutputPane.at_end(pane._scroll.scroll_vertical, bar.max_value, bar.page), "followed to the end")
	pane._scroll.scroll_vertical = 1500
	await tree.process_frame
	check(not pane.follow, "scrolled up: held")
	var top := pane.top_line()
	check(top.begins_with("line 00"), "a line of the log in view: %s" % top)
	for round in 4:
		text += _log_lines(30, 300 + round * 30)
		pane.show_text("log · build 01a2b5c5", text, "live")
		await tree.process_frame
	equal(pane.top_line(), top, "no cut: the top line stays as 120 lines come in")
	equal(pane._scroll.scroll_vertical, 1500, "and the scroll with it")
	text = _log_lines(1500)
	pane.show_text("log · build 01a2b5c5", text, "live")
	for frame in 3:
		await tree.process_frame
	check(pane.count_label.text.ends_with(" · oldest cut") and pane._from > 0, "a log past KEEP: the oldest cut")
	pane._scroll.scroll_vertical = 9000
	await tree.process_frame
	top = pane.top_line()
	var cut_before: int = pane._from
	for round in 4:
		text += _log_lines(30, 1500 + round * 30)
		pane.show_text("log · build 01a2b5c5", text, "live")
		await tree.process_frame
	check(pane._from > cut_before and pane.body.text.contains(top), "more cut above as lines came in, the line in view still there")
	equal(pane.top_line(), top, "the top line stays as the oldest are cut above it")
	check(pane._scroll.scroll_vertical > 0 and pane._scroll.scroll_vertical < 9000, "the box moved up by the cut: %d" % pane._scroll.scroll_vertical)
	pane.set_follow(true)
	for frame in 4:
		await tree.process_frame
	check(OutputPane.at_end(pane._scroll.scroll_vertical, bar.max_value, bar.page), "following again: pinned to the end")
	tree.root.remove_child(pane)
	pane.free()

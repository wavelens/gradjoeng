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

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The copy buttons: the glyph copies its text through the clipboard call and flashes, a card with
## a `copy` shows one in its caption's corner, the output pane copies its whole text or the page in
## view, the hover box copies its lines, and `y` copies the shown card's id.


func test_the_button_copies_its_text_and_flashes() -> void:
	var button := CopyButton.new()
	var taken: Array[String] = []
	button.clipboard = func(text: String) -> void: taken.append(text)
	button.what = "the id"
	check(not button.copy(), "nothing to copy: no click lands")
	equal(taken, [] as Array[String])
	check(not button.flashing(), "nothing copied: no flash")
	button.text_of = func() -> String: return "abc-123\nmore"
	check(button.copy(), "copies")
	equal(taken, ["abc-123\nmore"] as Array[String])
	check(button.flashing(button.copied_at + 0.5) and not button.flashing(button.copied_at + CopyButton.FLASH + 0.1), "the flash lasts FLASH seconds")
	equal(Array(button.tip()).slice(0, 2), ["copy the id", "abc-123"], "the hover box names what a click takes and the text's first line")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	button._gui_input(press)
	check(button.down, "pressed on the glyph")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	button._gui_input(release)
	equal(taken.size(), 2, "released on the glyph: copied again")
	check(not button.down)
	button.free()


func test_a_card_with_a_copy_shows_the_button_in_its_corner() -> void:
	var card_ := FactCard.new()
	card_.show_card({"caption": {"name": "x", "color": Color.WHITE, "text": "", "badge": ""}, "rows": [], "tooltip": ""})
	check(not card_.copy_button.visible, "a card without a copy: no button")
	card_.size = Vector2(280.0, FactCard.ROW)
	card_.show_card({"caption": {"name": "x", "color": Color.WHITE, "text": "", "badge": ""}, "rows": [], "tooltip": "", "copy": {"what": "the id", "text": "id-1"}})
	check(card_.copy_button.visible, "a card with one: the button")
	equal(card_.copy_button.position, Vector2(280.0 - CopyButton.SIZE, 0.0), "in the caption's corner")
	equal(card_.copy_button.text(), "id-1")
	equal(card_.copy_button.what, "the id")
	card_.free()


func test_the_panel_hovers_the_card_button_and_y_copies_the_shown_id() -> void:
	var panel_ := BodyPanel.new()
	equal(panel_.copy_shown(), "", "no card shown: nothing copied")
	panel_.show_card({"caption": {"name": "w1", "color": Color.WHITE, "text": "connected", "badge": ""}, "rows": [], "tooltip": "", "copy": {"what": "the worker's id", "text": "w1-id"}})
	check(panel_.card.visible and panel_.card.copy_button.visible, "the card has its button")
	panel_.card.size = Vector2(280.0, panel_.card.custom_minimum_size.y)
	var at := panel_.card.global_position + panel_.card.copy_button.position + Vector2(3.0, 3.0)
	var target := panel_.hover_target(at)
	equal(Array(target.get("lines", [])), ["copy the worker's id", "w1-id"], "the button is a hover target")
	var taken: Array[String] = []
	panel_.card.copy_button.clipboard = func(text: String) -> void: taken.append(text)
	equal(panel_.copy_shown(), "the worker's id", "y: the shown card's id")
	equal(taken, ["w1-id"] as Array[String])
	panel_.track_hover(100.0, at)
	panel_.track_hover(100.0 + 2.0 * HoverBox.DWELL, at)
	check(panel_.hover_box.visible, "the box shows for the button")
	equal(Array(panel_.hover_box.lines)[0], "copy the worker's id")
	var on_box := panel_.hover_box.global_position + Vector2(4.0, 4.0)
	equal(panel_.hover_target(on_box)["key"], panel_.hover_target(at)["key"], "the pointer on the box keeps the target, so the box can be clicked")
	panel_.free()


func test_a_click_on_the_hover_box_copies_its_lines() -> void:
	var box := HoverBox.new()
	var taken: Array[String] = []
	box.clipboard = func(text: String) -> void: taken.append(text)
	check(not box.copy(), "an empty box: nothing")
	box.show_lines(PackedStringArray(["build b1", "building"]), Rect2(900.0, 100.0, 10.0, 10.0), Rect2(846.0, 0.0, 296.0, 648.0), Rect2(0.0, 0.0, 1152.0, 648.0))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	box._gui_input(release)
	equal(taken, ["build b1\nbuilding"] as Array[String], "a click: the lines, one each")
	check(box.flashing(), "and the flash")
	box.free()


func test_the_output_pane_copies_the_whole_text_or_the_page_in_view() -> void:
	var pane := OutputPane.new()
	equal(pane.copy_all.text(), "", "nothing shown: nothing to copy")
	var lines := PackedStringArray()
	for index in 40:
		lines.append("line %d" % index)
	pane.show_text("log", "\n".join(lines), "live")
	pane.body.size = Vector2(260.0, 0.0)
	equal(pane.copy_all.text(), "\n".join(lines), "the whole text")
	var page := pane.page_text(0.0).split("\n")
	var line_height := pane.text_height("line 0")
	var per_page := int(OutputPane.HEIGHT / line_height)
	check(page.size() >= per_page and page.size() <= per_page + 1 and page.size() < 40 and page[0] == "line 0", "the first page from the top: the lines the box's height holds, %d" % page.size())
	equal(pane.page_text(5.0 * line_height).split("\n")[0], "line 5", "the page from the fifth line down")
	equal(pane.copy_page.what, "the visible page")
	pane.free()

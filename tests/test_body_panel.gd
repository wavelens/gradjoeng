# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_panel_shows_a_card_and_hides_without_one() -> void:
	var panel := BodyPanel.new()
	check(not panel.visible and not panel.shown(), "nothing picked: hidden")
	var card := {"caption": {"name": "hello-eval", "color": Color.WHITE, "text": "building", "badge": ""}, "rows": [CardRows.dot("state", Color.WHITE, "building"), CardRows.bar("done", 0.5, Color.WHITE, "1/2")]}
	panel.show_card(card)
	check(panel.visible and panel.shown(), "a card shows the panel")
	near(panel.card.custom_minimum_size.y, 3 * FactCard.ROW + 2.0, 0.01, "the card is as tall as its caption and rows")
	equal(panel.card.card["caption"]["name"], "hello-eval")
	panel.show_card({})
	check(not panel.visible and not panel.shown(), "no card: hidden again")
	panel.free()

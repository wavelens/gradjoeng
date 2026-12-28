# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_rows_carry_their_kind_and_the_numbers_behind_them() -> void:
	var bar := CardRows.bar("done", 1.4, Color.RED, "7/5")
	equal([bar["kind"], bar["share"], bar["value"]], ["bar", 1.0, "7/5"], "a share is clamped")
	var pips := CardRows.pips("good", 3, Color.GREEN, "3")
	equal([pips["kind"], pips["items"].size(), pips["items"][0]["shape"]], ["pips", 3, "dot"])
	equal(CardRows.pips("none", -2, Color.GREEN, "0")["items"].size(), 0, "no pips below zero")
	equal(CardRows.pips("shards", 2, Color.PINK, "2", "square")["items"][1]["shape"], "square")
	var tiles := CardRows.tiles("slots", [CardRows.tile(Color.BLUE), CardRows.tile(Color.BLUE, false, true, true)], "2", 1)
	equal([tiles["kind"], tiles["tick"], tiles["items"][1]["fill"], tiles["items"][1]["outline"], tiles["items"][1]["mark"]], ["tiles", 1, false, true, true])
	var badges := CardRows.badges("", ["HOLD"], Color.ORANGE)
	equal([badges["kind"], badges["items"]], ["badges", ["HOLD"]])
	var dot := CardRows.dot("state", Color.WHITE, "building")
	equal([dot["kind"], dot["text"]], ["dot", "building"])


func test_an_age_is_a_short_word() -> void:
	equal([CardRows.age(42.0), CardRows.age(600.0), CardRows.age(3725.0), CardRows.age(-3.0)], ["42s", "10m", "1h02", "0s"])


func test_a_card_is_as_tall_as_its_caption_and_rows() -> void:
	equal(FactCard.rows_of({}), 0)
	equal(FactCard.rows_of({"caption": {"name": "x"}, "rows": [CardRows.dot("a", Color.WHITE, "b")]}), 2)
	near(FactCard.height_of({"caption": {"name": "x"}, "rows": [CardRows.dot("a", Color.WHITE, "b"), CardRows.bar("c", 0.5, Color.WHITE, "d")]}), 3 * FactCard.ROW + 2.0, 0.01)
	near(FactCard.height_of({}), 2.0, 0.01)

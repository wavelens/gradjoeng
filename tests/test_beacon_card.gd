# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const SOURCE := "upstream.example"


func world() -> World:
	var world_ := World.new()
	world_.substituters.streak(SOURCE, "upstream", "zlib-1.3", 3.0)
	world_.substituters.streak(SOURCE, "upstream", "a-rather-long-package-name-2.0", 4.0)
	world_.substituters.set_total(SOURCE, "upstream", 9, 4.0)
	world_.substituters.observe("quiet.example", "upstream", 5.0)
	world_.time = 10.0
	return world_


func test_beacon_facts_count_its_streaks_against_the_feed() -> void:
	var facts := BeaconFacts.of(world(), SOURCE)
	equal([facts["id"], facts["name"], facts["kind"], facts["kind_text"]], [SOURCE, SOURCE, "upstream", "upstream cache"])
	equal([facts["count"], facts["total"]], [2, 9])
	equal(facts["recent"], ["a-rather-long-package-name-2.0", "zlib-1.3"])
	near(facts["since_last"], 6.0)
	equal([facts["folded"], facts["unresolved"]], ["", false])
	var quiet := BeaconFacts.of(world(), "quiet.example")
	equal([quiet["count"], quiet["since_last"]], [0, -1.0], "seen in the feed, no streak yet")
	equal(BeaconFacts.of(world(), "nope"), {})
	equal(BeaconFacts.of(null, SOURCE), {})


func test_beacon_card_rows_are_the_session_bar_streaks_recent_names_and_the_last_one() -> void:
	var card := BeaconFacts.card(BeaconFacts.of(world(), SOURCE))
	equal(card["caption"]["name"], SOURCE)
	equal(card["caption"]["text"], "upstream cache")
	equal(card["caption"]["color"], Substituters.color_of(0))
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["session", "streaks", "recent", "last"])
	equal(FactCard.rows_of(card), 5)
	near(card["rows"][0]["share"], 2.0 / 9.0, 0.0001, "two of the feed's nine streaked here")
	equal(card["rows"][0]["value"], "2/9")
	equal(card["rows"][1]["items"].size(), 2)
	equal(card["rows"][2]["items"], ["a-rather-long-p…", "zlib-1.3"], "the names clipped to fit")
	equal(card["rows"][3]["text"], "6s ago")
	check("2 streaked in this session" in card["tooltip"] and "zlib-1.3" in card["tooltip"], "the stats and names in the tooltip")
	var quiet := BeaconFacts.card(BeaconFacts.of(world(), "quiet.example"))
	equal(quiet["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["session", "streaks", "last"], "nothing fetched: no recent row")
	equal([quiet["rows"][0]["value"], quiet["rows"][2]["text"]], ["0", "none yet"])
	equal(BeaconFacts.card({}), {})


func test_the_panel_draws_the_beacon_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("beacon", SOURCE, SOURCE)
	panel_.show_card("beacon", BeaconFacts.of(world(), SOURCE))
	check(panel_.card_shown(), "the beacon's card shows while it is highlighted")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	near(panel_.card.custom_minimum_size.y, 5 * FactCard.ROW + 2.0, 0.01)
	panel_.tab.free()
	panel_.free()

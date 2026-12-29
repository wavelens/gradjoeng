# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const CACHE := "c1"


func world() -> World:
	var world_ := World.new()
	world_.apply(Effects.CacheStored.new(CACHE))
	world_.apply(Effects.CacheStored.new("c2"))
	world_.apply(Effects.Names.new({CACHE: "store-main"}))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	evaluation.uploads[CACHE] = true
	world_._evaluation("e2").uploads["c2"] = true
	var landed := world_._build(evaluation, "b1")
	landed.bound = CACHE
	world_._land(landed)
	var flying := world_._build(evaluation, "b2")
	flying.stored = true
	flying.bound = CACHE
	world_.substituters.streak("store-main", "cache", "zlib-1.3", 0.0)
	world_.substituters.streak("store-main", "cache", "late-1.0", 0.0)
	world_._fold_sources()
	return world_


func fleet() -> Fleet:
	var fleet_ := Fleet.new()
	for pair in [["b1", "store-main"], ["b9", "Store-Main"], ["b8", "elsewhere"]]:
		var row := Fleet.Cached.new()
		row.build = pair[0]
		row.cache = pair[1]
		fleet_.cached.append(row)
	return fleet_


func test_cache_facts_count_what_the_cache_holds_and_serves() -> void:
	var facts := CacheFacts.of(world(), fleet(), CACHE)
	equal([facts["id"], facts["name"]], [CACHE, "store-main"])
	equal([facts["landed"], facts["inbound"], facts["window"]], [1, 1, 2], "one landed, one flying in, two in the feed's window (case aside)")
	equal([facts["fetched"], facts["uploads"]], [2, 1])
	equal(facts["sources"].size(), 1)
	equal(facts["sources"][0]["display"], "store-main")
	check(facts["lit"], "a landing lights the cache")
	equal(CacheFacts.of(world(), null, "c2")["window"], 0, "no fleet: no window")
	equal(CacheFacts.of(world(), fleet(), "nope"), {})
	equal(CacheFacts.of(null, null, CACHE), {})


func test_cache_card_rows_are_state_stored_feed_fetched_and_uploads() -> void:
	var card := CacheFacts.card(CacheFacts.of(world(), fleet(), CACHE))
	equal(card["caption"]["name"], "store-main")
	equal(card["caption"]["color"], Palette.kind("cache"))
	equal(card["caption"]["text"], "1 stored · 2 fetched")
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["state", "stored", "feed", "fetched", "uploads"])
	equal(FactCard.rows_of(card), 6)
	equal(card["rows"][0]["text"], "active")
	equal(card["rows"][1]["items"].size(), 2, "the landed build and the one flying in")
	equal(card["rows"][1]["value"], "1 +1")
	equal(card["rows"][2]["value"], "2")
	equal(card["rows"][3]["value"], "2")
	equal(card["rows"][4]["value"], "1")
	check("zlib-1.3" in card["tooltip"] and "late-1.0" in card["tooltip"], "the names fetched from here sit in the tooltip")
	equal(CacheFacts.card({}), {})


func test_the_panel_draws_the_cache_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("cache", CACHE, "store-main")
	panel_.show_card("cache", CacheFacts.of(world(), fleet(), CACHE))
	check(panel_.card_shown(), "the cache's card shows while it is highlighted")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	near(panel_.card.custom_minimum_size.y, 6 * FactCard.ROW + 2.0, 0.01)
	panel_.tab.free()
	panel_.free()

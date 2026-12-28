# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const CACHE := "c1"


func world() -> World:
	var world_ := World.new()
	world_.apply(Effects.CacheStored.new(CACHE))
	world_.apply(Effects.CacheStored.new(CACHE))
	world_.apply(Effects.CacheStored.new("c2"))
	world_.apply(Effects.Names.new({CACHE: "store-main"}))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	evaluation.uploads[CACHE] = true
	world_._evaluation("e2").uploads["c2"] = true
	world_.time = 30.0
	return world_


func test_cache_facts_count_what_the_cache_stored_and_who_uploads() -> void:
	var facts := CacheFacts.of(world(), CACHE)
	equal([facts["id"], facts["name"], facts["stored"], facts["uploads"]], [CACHE, "store-main", 2, 1])
	check(facts["lit"], "a store lights the cache")
	near(facts["age"], 30.0)
	var other := CacheFacts.of(world(), "c2")
	equal([other["name"], other["stored"], other["uploads"]], ["cache c2", 1, 1])
	equal(CacheFacts.of(world(), "nope"), {})
	equal(CacheFacts.of(null, CACHE), {})


func test_cache_card_rows_are_state_stored_and_uploads() -> void:
	var card := CacheFacts.card(CacheFacts.of(world(), CACHE))
	equal(card["caption"]["name"], "store-main")
	equal(card["caption"]["color"], Palette.CACHE)
	equal(card["caption"]["text"], "2 stored · 1 uploading")
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["state", "stored", "uploads"])
	equal(FactCard.rows_of(card), 4)
	equal([card["rows"][0]["text"], card["rows"][0]["color"]], ["active", Palette.STORE])
	equal([card["rows"][1]["items"].size(), card["rows"][1]["value"]], [2, "2"])
	equal([card["rows"][2]["items"].size(), card["rows"][2]["value"]], [1, "1"])
	var quiet := world()
	quiet.caches[CACHE].flash = 0.0
	equal(CacheFacts.card(CacheFacts.of(quiet, CACHE))["rows"][0]["text"], "quiet")
	equal(CacheFacts.card(CacheFacts.of(world(), CACHE), true)["caption"]["badge"], "SELECTED")
	equal(card["copy"], {"what": "the cache's id", "text": CACHE}, "the clipboard glyph copies the cache's id")
	equal(Array(card["rows"][2]["items"][0]["tip"]), ["e1", "building"], "an upload pip names the evaluation uploading")
	check(not card["rows"][1]["items"][0].has("tip"), "a stored pip has no name to give: the card's words")
	equal(CacheFacts.card({}), {})

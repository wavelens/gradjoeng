# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func world() -> World:
	var world_ := World.new()
	for id in ["aaaa1111bbbb2222", "cccc3333dddd4444", "eeee5555ffff6666"]:
		world_.worker_body(id)
	world_.workers["cccc3333dddd4444"].cpu = 97.0
	world_.workers["eeee5555ffff6666"].connected = false
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	for pair in [["b1", "building"], ["b2", "building"], ["b3", "queued"], ["b4", "failed"], ["b5", "completed"]]:
		world_._build(evaluation, pair[0]).state = pair[1]
	world_._evaluation("e2").phase = "completed"
	for id in ["c1", "c2"]:
		world_.apply(Effects.CacheStored.new(id))
	return world_


func test_server_facts_count_the_world() -> void:
	var facts := ServerFacts.of(world())
	equal([facts["id"], facts["name"], facts["link"]], ["", Header.TITLE, "ok"])
	equal(facts["workers"], {"connected": 1, "unstable": 1, "offline": 1})
	equal(facts["evaluations"], ["building", "completed"])
	equal(facts["builds"], {"building": 2, "queued": 1, "failed": 1, "completed": 1, "other": 0})
	equal([facts["caches"], facts["sources"]], [2, 0])
	var transmission := Transmission.new()
	transmission.connected = false
	equal(ServerFacts.of(world(), transmission)["link"], "no signal")
	equal(ServerFacts.of(null), {})


func test_server_card_rows_are_the_link_workers_evaluations_builds_and_caches() -> void:
	var card := ServerFacts.card(ServerFacts.of(world()))
	equal(card["caption"]["name"], Header.TITLE)
	equal(card["caption"]["text"], "3 workers · 2 evaluations · 2 caches")
	equal(ServerFacts.plural(1, "worker"), "1 worker")
	equal(card["caption"]["color"], Palette.kind("sun"))
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "workers", "evals", "builds", "caches"])
	equal(FactCard.rows_of(card), 6)
	equal(card["rows"][0]["text"], "link ok")
	equal(card["rows"][1]["value"], "3 · 1 off")
	equal(card["rows"][1]["items"].size(), 3)
	equal(card["rows"][2]["items"][0]["color"], Palette.state("building"))
	near(card["rows"][3]["share"], 0.4, 0.001, "two of five builds building")
	equal(card["rows"][3]["value"], "2 bld · 1 q · 1 fail")
	equal(card["rows"][4]["value"], "2")
	equal(ServerFacts.card({}), {})
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("sun", "", Header.TITLE)
	panel_.show_card("sun", ServerFacts.of(world()))
	check(panel_.card_shown(), "the sun's card shows while the server is highlighted (its id is empty)")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	panel_.tab.free()
	panel_.free()

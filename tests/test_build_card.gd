# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const HOST := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.worker_body(HOST)
	world_.apply(Effects.Names.new({HOST: "builder-1", "e1": "hello-eval", "b1": "zlib-1.3", "c1": "store-main"}))
	world_.apply(Effects.CacheStored.new("c1"))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	var building := world_._build(evaluation, "b1")
	building.state = "building"
	building.electron.host = World.worker_host(HOST)
	building.last_assigned_at = 5.0
	var stored := world_._build(evaluation, "b2")
	stored.state = "completed"
	stored.stored = true
	stored.bound = "c1"
	var incoming := world_._build(evaluation, "b3")
	incoming.state = "substituted"
	incoming.incoming = true
	world_.time = 20.0
	return world_


func test_build_facts_name_its_state_evaluation_worker_and_output() -> void:
	var facts := BuildFacts.of(world(), "e1/b1")
	equal([facts["id"], facts["build_id"], facts["name"], facts["state"]], ["e1/b1", "b1", "zlib-1.3", "building"])
	equal([facts["evaluation_id"], facts["evaluation"], facts["evaluation_phase"]], ["e1", "hello-eval", "building"])
	equal([facts["worker"], facts["worker_state"]], ["builder-1", "connected"])
	near(facts["on_worker"], 15.0)
	check(not facts["stored"] and not facts["finished"], "building: not stored, not finished")
	var stored := BuildFacts.of(world(), "e1/b2")
	equal([stored["name"], stored["worker"], stored["on_worker"], stored["stored"], stored["cache"]], ["build b2", "", -1.0, true, "store-main"])
	check(stored["finished"], "completed is finished")
	equal(BuildFacts.of(world(), "e1/nope"), {})
	equal(BuildFacts.of(world(), "nope/b1"), {})
	equal(BuildFacts.of(null, "e1/b1"), {})


func test_build_card_rows_are_state_evaluation_worker_and_output() -> void:
	var card := BuildFacts.card(BuildFacts.of(world(), "e1/b1"), true)
	equal(card["caption"]["name"], "zlib-1.3")
	equal(card["caption"]["color"], Palette.state("building"))
	equal([card["caption"]["text"], card["caption"]["badge"]], ["building", "SELECTED"])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["state", "eval", "worker", "output"])
	equal(FactCard.rows_of(card), 5)
	equal(card["rows"][0]["text"], "building")
	equal([card["rows"][1]["value"], card["rows"][1]["items"][0]["color"]], ["hello-eval", Palette.state("building")])
	equal(card["rows"][2]["text"], "builder-1 · 15s")
	equal(card["rows"][2]["color"], Palette.kind("worker"))
	equal(card["rows"][3]["text"], "not stored yet")
	var stored := BuildFacts.card(BuildFacts.of(world(), "e1/b2"))
	equal(stored["caption"]["badge"], "")
	equal(stored["rows"][2]["text"], "in its evaluation")
	equal([stored["rows"][3]["text"], stored["rows"][3]["color"]], ["stored in store-main", Palette.STORE])
	equal(BuildFacts.card(BuildFacts.of(world(), "e1/b3"))["rows"][3]["text"], "streaking in")
	equal(BuildFacts.card({}), {})


func test_the_panel_draws_the_build_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("build", "e1/b1", "zlib-1.3")
	panel_.show_card("build", BuildFacts.of(world(), "e1/b1"))
	check(panel_.card_shown(), "the build's card shows while it is highlighted")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	near(panel_.card.custom_minimum_size.y, 5 * FactCard.ROW + 2.0, 0.01)
	panel_.tab.free()
	panel_.free()

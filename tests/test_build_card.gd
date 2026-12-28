# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const HOST := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.worker_body(HOST)
	world_.apply(Effects.Names.new({HOST: "builder-1", "e1": "hello-eval"}))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	var building := world_._build(evaluation, "b1b1b1b1-0000")
	building.state = "building"
	building.electron.host = World.worker_host(HOST)
	building.last_assigned_at = 5.0
	world_._build(evaluation, "b2").state = "completed"
	var incoming := world_._build(evaluation, "b3")
	incoming.state = "substituted"
	incoming.incoming = true
	world_._build(evaluation, "b4").state = "failed"
	world_.time = 20.0
	return world_


func test_build_facts_name_its_state_evaluation_and_worker() -> void:
	var facts := BuildFacts.of(world(), "e1/b1b1b1b1-0000")
	equal([facts["id"], facts["build_id"], facts["name"], facts["state"]], ["e1/b1b1b1b1-0000", "b1b1b1b1-0000", "build b1b1b1b1", "building"])
	equal([facts["evaluation_id"], facts["evaluation"], facts["evaluation_phase"]], ["e1", "hello-eval", "building"])
	equal([facts["worker"], facts["worker_state"]], ["builder-1", "connected"])
	near(facts["on_worker"], 15.0)
	check(not facts["finished"], "building: not finished")
	var done := BuildFacts.of(world(), "e1/b2")
	equal([done["name"], done["worker"], done["on_worker"]], ["build b2", "", -1.0])
	check(done["finished"], "completed is finished")
	equal(BuildFacts.of(world(), "e1/nope"), {})
	equal(BuildFacts.of(world(), "nope/b1"), {})
	equal(BuildFacts.of(null, "e1/b1"), {})


func test_build_card_rows_are_state_evaluation_worker_and_output() -> void:
	var card := BuildFacts.card(BuildFacts.of(world(), "e1/b1b1b1b1-0000"))
	equal(card["caption"]["name"], "build b1b1b1b1")
	equal(card["caption"]["color"], Palette.state("building"))
	equal([card["caption"]["text"], card["caption"]["badge"]], ["building", ""])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["state", "eval", "worker", "output"])
	equal(FactCard.rows_of(card), 5)
	equal(card["rows"][0]["text"], "building")
	equal([card["rows"][1]["value"], card["rows"][1]["items"][0]["color"]], ["hello-eval", Palette.state("building")])
	equal(card["rows"][2]["text"], "builder-1 · 15s")
	equal(card["rows"][2]["color"], Palette.WORKER)
	equal(card["rows"][3]["text"], "still to come")
	var done := BuildFacts.card(BuildFacts.of(world(), "e1/b2"))
	equal(done["rows"][2]["text"], "in its evaluation")
	equal([done["rows"][3]["text"], done["rows"][3]["color"]], ["built", Palette.STORE])
	equal(BuildFacts.card(BuildFacts.of(world(), "e1/b3"))["rows"][3]["text"], "streaking in from a cache")
	equal(BuildFacts.card(BuildFacts.of(world(), "e1/b4"))["rows"][3]["text"], "none · failed")
	equal(Array(card["rows"][1]["items"][0]["tip"]), ["hello-eval", "building"], "the eval pip's hover lines")
	equal(card["copy"], {"what": "the build's id", "text": "b1b1b1b1-0000"}, "the clipboard glyph copies the build's id")
	equal(BuildFacts.card(BuildFacts.of(world(), "e1/b2"), true)["caption"]["badge"], "SELECTED", "the held body's card wears the badge")
	equal(BuildFacts.card({}), {})

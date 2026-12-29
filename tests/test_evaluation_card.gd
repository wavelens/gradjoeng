# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const HOST := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.worker_body(HOST)
	world_.apply(Effects.Names.new({HOST: "evaluator-1", "e1": "hello-eval"}))
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	evaluation.primary_worker = HOST
	for pair in [["b1", "building"], ["b2", "building"], ["b3", "queued"], ["b4", "completed"], ["b5", "failed"], ["b6", "substituted"]]:
		world_._build(evaluation, pair[0]).state = pair[1]
		evaluation.count(pair[0], pair[1])
	evaluation.uploads["c1"] = true
	evaluation.shards[1] = Bodies.Shard.new("cccc3333dddd4444", evaluation.electron)
	evaluation.ended_shards[1] = true
	world_.time = 20.0
	evaluation.idle = 15.0
	world_._evaluation("e2").phase = "completed"
	return world_


func test_evaluation_facts_count_its_builds_shards_worker_and_uploads() -> void:
	var facts := EvaluationFacts.of(world(), "e1")
	equal([facts["id"], facts["name"], facts["phase"]], ["e1", "hello-eval", "building"])
	equal(facts["counts"], {"building": 2, "queued": 1, "completed": 1, "failed": 1, "substituted": 1})
	equal([facts["total"], facts["dots"]], [6, 6])
	equal([facts["shards"], facts["ended_shards"], facts["uploads"]], [1, 1, 1])
	equal(facts["worker"], "evaluator-1")
	check(facts["busy"] and not facts["finished"], "building: busy, not finished")
	near(facts["idle"], 15.0)
	near(facts["fade"], World.EVAL_BUSY_STALE, 0.01, "a busy evaluation fades late")
	near(facts["age"], 20.0)
	equal(EvaluationFacts.of(world(), "e2")["worker"], "", "no evaluating worker known")
	equal(EvaluationFacts.of(world(), "nope"), {})
	equal(EvaluationFacts.of(null, "e1"), {})


func test_evaluation_card_rows_are_the_done_bar_the_states_shards_worker_uploads_and_quiet() -> void:
	var card := EvaluationFacts.card(EvaluationFacts.of(world(), "e1"), true)
	equal(card["caption"]["name"], "hello-eval")
	equal(card["caption"]["color"], Palette.state("building"))
	equal(card["caption"]["text"], "building · 6 builds")
	equal(card["caption"]["badge"], "SELECTED")
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["done", "active", "queued", "good", "bad", "shards", "worker", "uploads", "quiet"])
	equal(FactCard.rows_of(card), 10)
	near(card["rows"][0]["share"], 0.5, 0.001, "three of six builds are done")
	equal(card["rows"][0]["value"], "3/6")
	equal(card["rows"][0]["color"], Palette.state("failed"), "one failed: the bar goes red")
	equal(card["rows"][1]["items"].size(), 2)
	equal([card["rows"][1]["value"], card["rows"][2]["value"], card["rows"][3]["value"], card["rows"][4]["value"]], ["2", "1", "2", "1"])
	equal(card["rows"][5]["value"], "1 · 1 done")
	equal(card["rows"][5]["items"][0]["shape"], "square")
	equal(card["rows"][6]["text"], "evaluator-1")
	equal(card["rows"][7]["value"], "1")
	near(card["rows"][8]["share"], 15.0 / World.EVAL_BUSY_STALE, 0.0001)
	equal(card["rows"][8]["value"], "15s")
	var bare := EvaluationFacts.card(EvaluationFacts.of(world(), "e2"))
	equal(bare["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["done", "active", "queued", "good", "bad", "quiet"], "no shards, worker or uploads: no rows for them")
	equal(bare["rows"][0]["value"], "0/0")
	equal(bare["caption"]["badge"], "")
	equal([CardRows.age(42.0), CardRows.age(600.0), CardRows.age(3725.0), CardRows.age(-3.0)], ["42s", "10m", "1h02", "0s"])
	equal(EvaluationFacts.card({}), {})


func test_the_panel_draws_the_evaluation_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("evaluation", "e1", "hello-eval")
	panel_.show_card("evaluation", EvaluationFacts.of(world(), "e1"))
	check(panel_.card_shown(), "the evaluation's card shows while it is highlighted")
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible, "the card stands in for the header lines")
	near(panel_.card.custom_minimum_size.y, 10 * FactCard.ROW + 2.0, 0.01)
	panel_.tab.free()
	panel_.free()


func test_the_card_tiles_the_nodes_the_evaluation_builds_on() -> void:
	var world_ := world()
	var moons := FleetMoons.new()
	var fleet := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}, {"name": "arm-0", "arch": "aarch64"}], "jobs": [
		{"id": "41", "name": "Nix Build - a.drv", "state": "running", "node": "x86-0", "evaluations": [{"id": "e1", "build": "b1", "name": "hello-1.0"}]},
		{"id": "42", "name": "Nix Build - b.drv", "state": "running", "node": "arm-0", "evaluations": [{"id": "e1", "build": "b2", "name": "zlib-1.3", "shared": true}]}]})
	moons.observe(fleet, 0.0)
	var links := BuildLinks.new()
	links.observe(fleet, world_.evaluations, 0.0)
	var facts := EvaluationFacts.of(world_, "e1", fleet, links, moons)
	equal(facts["nodes"].map(func(entry: Dictionary) -> String: return entry["node"]), ["arm-0", "x86-0"], "the nodes by name")
	equal(facts["nodes"].map(func(entry: Dictionary) -> bool: return entry["shared"]), [true, false])
	equal(facts["nodes"][1]["color"], moons.color_of(moons.moons["x86-0"]), "in the pool's colour")
	equal(facts["nodes"][1]["tip"], PackedStringArray(["x86-0", "job 41 · hello-1.0"]))
	equal(facts["nodes"][0]["tip"][0], "arm-0 · shared build")
	var card := EvaluationFacts.card(facts)
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["done", "active", "queued", "good", "bad", "shards", "worker", "nodes", "uploads", "quiet"], "the nodes row after the worker")
	var nodes: Dictionary = card["rows"][7]
	equal([nodes["kind"], nodes["value"], nodes["items"].size()], ["tiles", "2", 2])
	equal([nodes["items"][0]["outline"], nodes["items"][1]["outline"]], [false, true], "its own dispatch outlined, a shared build plain")
	equal(EvaluationFacts.of(world_, "e1", fleet)["nodes"], [], "no links: no nodes")
	check(not EvaluationFacts.card(EvaluationFacts.of(world_, "e1", fleet))["rows"].any(func(row: Dictionary) -> bool: return row["label"] == "nodes"), "and no row")
	equal(Celestials.link_facts(world_, links, "evaluation", "e1"), PackedStringArray(["building on: arm-0, x86-0"]))
	equal(Celestials.link_facts(world_, links, "moon", "x86-0"), PackedStringArray(["building for:", Celestials.evaluation_row("hello-eval", "e1")]), "a heading and a row per evaluation, never one line of names")
	equal(Celestials.link_facts(world_, links, "moon", "x86-9"), PackedStringArray())


func test_a_nodes_evaluations_are_rows_of_columns_capped_with_a_count() -> void:
	equal(Celestials.evaluation_row("PR 1204 - feat: poll the weather buoy for its state", "0193f00a-0000-7000-8000-000000000004"), "PR 1204   feat: poll the weather buoy f…  0193f00a", "the number, the title cut, the id short, in columns")
	equal(Celestials.evaluation_row("Weekly Chart Review", "0193f00b-0000-7000-8000-000000000004"), "          Weekly Chart Review             0193f00b", "no pull request: a blank tag, the columns still aligned")
	equal(Celestials.evaluation_row("PR 1210: fix the compass driver", "e2"), "PR 1210   fix the compass driver          e2")
	equal(Celestials.evaluation_row("", "e3"), "                                          e3")
	equal(Celestials.evaluation_row("PR 1 - " + "x".repeat(40), "e4").length(), Celestials.LINK_TAG + 2 + Celestials.LINK_TITLE + 2 + 2, "every row the same width up to the id")
	var world_ := world()
	for index in 9:
		world_.apply(Effects.EvaluationChanged.new("e%d" % (index + 1), "building"))
	var jobs := []
	for index in 9:
		jobs.append({"id": str(index), "name": "Nix Build - %d.drv" % index, "state": "running", "node": "x86-0", "evaluations": [{"id": "e%d" % (index + 1), "build": "b%d" % index, "name": "thing"}]})
	var fleet := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}], "jobs": jobs})
	var links := BuildLinks.new()
	links.observe(fleet, world_.evaluations, 0.0)
	var lines := Celestials.link_facts(world_, links, "moon", "x86-0")
	equal(lines.size(), Celestials.LINK_ROWS + 2, "a heading, LINK_ROWS rows, the rest counted")
	equal([lines[0], lines[lines.size() - 1]], ["building for:", "+%d more" % (9 - Celestials.LINK_ROWS)])
	check(not lines[1].contains(","), "no comma-joining")
	var nodes := []
	for index in 9:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64"})
	var wide_jobs := []
	for index in 9:
		wide_jobs.append({"id": str(index), "name": "Nix Build - %d.drv" % index, "state": "running", "node": "x86-%d" % index, "evaluations": [{"id": "e1", "build": "b%d" % index, "name": "thing"}]})
	var wide := BuildLinks.new()
	wide.observe(Fleet.parse({"nodes": nodes, "jobs": wide_jobs}), world_.evaluations, 0.0)
	equal(Celestials.link_facts(world_, wide, "evaluation", "e1"), PackedStringArray(["building on: x86-0, x86-1, x86-2, x86-3, x86-4, x86-5 +3"]), "an evaluation's nodes, the rest counted")

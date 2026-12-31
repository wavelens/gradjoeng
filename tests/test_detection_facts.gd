# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const WIDTH := DetectionOverlay.PILL_WIDTH - DetectionOverlay.PILL_PADDING * 2.0


func test_an_evaluation_says_its_task_source_and_builds() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building", "evaluation e1"))
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal(Array(DetectionFacts.facts(world, evaluation)), [], "nothing known, nothing said")
	equal(DetectionFacts.state_of(world, evaluation), "building")
	equal(DetectionFacts.tone_of(evaluation, Color.WHITE), Palette.state("building"))
	world.apply(Effects.BuildChanged.new("b1", "e1", "queued"))
	equal(Array(DetectionFacts.facts(world, evaluation)), ["1 build"])
	world.apply(Effects.BuildChanged.new("b2", "e1", "building"))
	world.apply(Effects.EvaluationDescribed.new("e1", "shop-pr-4242", "", PackedStringArray(["ci-portal-e2e"]), "https://git.example/acme/shop.git", "9f1c2d3e4b5a69780"))
	equal(Array(DetectionFacts.facts(world, evaluation)), ["shop pr 4242", "shop @ 9f1c2d3", "2 builds"])


func test_an_evaluation_named_after_its_task_does_not_repeat_it() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("4f1e2d3c-0000", "queued", ""))
	world.apply(Effects.EvaluationDescribed.new("4f1e2d3c-0000", "build-request", "", PackedStringArray(), "", "9f1c2d3e4b5a69780"))
	var evaluation: Bodies.Evaluation = world.evaluations["4f1e2d3c-0000"]
	equal(evaluation.label, "9f1c2d3")
	equal(Array(DetectionFacts.facts(world, evaluation)), [], "its source is its name: not said twice")


func test_a_worker_says_its_systems_slots_and_load() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 1))
	var worker: Bodies.Worker = world.workers["w1"]
	equal(Array(DetectionFacts.facts(world, worker)), [], "nothing known, nothing said")
	equal(DetectionFacts.state_of(world, worker), "connected")
	world.apply(Effects.WorkersConnected.new({"w1": 41.6}, {"w1": {"systems": PackedStringArray(["aarch64-linux"]), "assigned": 3, "slots": 16}}))
	equal(Array(DetectionFacts.facts(world, worker)), ["aarch64-linux", "3/16 jobs", "cpu 42%"])
	world.apply(Effects.WorkersConnected.new({"w1": 96.0}, {"w1": {"systems": PackedStringArray(["x86_64-linux", "i686-linux", "aarch64-linux"]), "slots": 8}}))
	equal(Array(DetectionFacts.facts(world, worker)), ["x86_64-linux, i686-linux +1", "3/8 jobs", "cpu 96%"])
	equal([DetectionFacts.state_of(world, worker), DetectionFacts.tone_of(worker, Color.WHITE)], ["unstable", WorkerFacts.state_color("unstable")])
	worker.connected = false
	equal(DetectionFacts.state_of(world, worker), "offline")
	worker.assigned = -1
	equal(Array(DetectionFacts.facts(world, worker)), ["x86_64-linux, i686-linux +1", "8 slots"])


func test_a_proxy_says_how_many_workers_it_relays() -> void:
	var world := World.new()
	for effect in MetricsPoll.workers_connected([
		{"id": "p1", "cpu_usage_pct": null, "manages_workers": true, "via": null},
		{"id": "v1", "cpu_usage_pct": 20.0, "manages_workers": false, "via": {"worker_id": "p1"}},
		{"id": "v2", "cpu_usage_pct": 20.0, "manages_workers": false, "via": {"worker_id": "p1"}},
	]):
		world.apply(effect)
	equal(Array(DetectionFacts.facts(world, world.workers["p1"])), ["relays 2"])


func test_a_cache_says_its_use_then_its_priority() -> void:
	var world := World.new()
	world.apply(Effects.CachesListed.new({"c1": "main"}))
	var cache: Bodies.Cache = world.caches["c1"]
	equal(Array(DetectionFacts.facts(world, cache)), [], "nothing known, nothing said")
	equal(DetectionFacts.state_of(world, cache), "")
	world.apply(Effects.CachesListed.new({"c1": "main"}, {"c1": {"priority": 40, "public": false, "storage_gb": 500}}))
	equal(Array(DetectionFacts.facts(world, cache)), ["priority 40", "limit 500 GB"])
	equal(DetectionFacts.state_of(world, cache), "private")
	cache.landed = 12
	equal(Array(DetectionFacts.facts(world, cache)), ["12 stored", "priority 40", "limit 500 GB"])


func test_the_line_fits_the_pill_by_dropping_facts_then_eliding() -> void:
	var font := Hud.monospace()
	var short := PackedStringArray(["aarch64-linux", "3/16 jobs"])
	equal(DetectionFacts.fit(short, font, 6, WIDTH), "aarch64-linux · 3/16 jobs")
	equal(DetectionFacts.fit(PackedStringArray(), font, 6, WIDTH), "")
	var long := PackedStringArray(["a task with a long name", "repository @ 9f1c2d3", "1280 builds", "and one more fact that cannot fit"])
	var fitted := DetectionFacts.fit(long, font, 6, WIDTH)
	check(fitted.begins_with("a task with a long name") and not fitted.contains("cannot fit"), "facts leave from the end: %s" % fitted)
	check(font.get_string_size(fitted, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x <= WIDTH, "fits: %s" % fitted)
	var single := DetectionFacts.fit(PackedStringArray(["one fact far too long for any pill to hold on a single line of small text"]), font, 6, WIDTH)
	check(single.ends_with("…") and font.get_string_size(single, HORIZONTAL_ALIGNMENT_LEFT, -1, 6).x <= WIDTH, "elided: %s" % single)


func test_the_line_takes_the_larger_size_only_when_everything_fits() -> void:
	var font := Hud.monospace()
	equal(DetectionFacts.size_for(PackedStringArray(["cpu 42%"]), font, DetectionOverlay.FACT_SIZES, WIDTH), DetectionOverlay.FACT_SIZES[0])
	equal(DetectionFacts.size_for(PackedStringArray(["one fact far too long for any pill to hold on a single line of small text"]), font, DetectionOverlay.FACT_SIZES, WIDTH), DetectionOverlay.FACT_SIZES[-1])


const SCREEN := 1152.0
const NAMES := {
	"WORKER": ["build-01", "builder-aarch64-large-pool-007", "builder-x86-64-extra-large-memory-pool-eu-central-1a-node-0042"],
	"EVALUATION": ["ci-smoke", "ci-portal-e2e · ci-web-image +3", "packages.x86_64-linux.a-rather-long-package-name-with-a-suffix · checks.*"],
	"CACHE": ["main-bin", "artifacts-of-the-nightly-builds", "a-binary-cache-with-a-very-long-display-name-given-by-its-owner-team"],
}


func test_the_pill_never_cuts_the_name() -> void:
	var mono := Hud.monospace()
	for kind in NAMES:
		for name in NAMES[kind]:
			var plan := DetectionOverlay.layout(kind, "connected", name, PackedStringArray(["x86_64-linux", "3/16 jobs", "cpu 42%"]), SCREEN)
			var lines: PackedStringArray = plan["name"]
			equal(" ".join(lines).replace(" ", ""), name.replace(" ", ""), "every character of %s is on the pill" % name)
			var room: float = plan["size"].x - DetectionOverlay.PILL_PADDING * 2.0
			for line in lines:
				check(mono.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, plan["name_size"]).x <= room, "'%s' fits the pill's %d px" % [line, room])
			check(plan["size"].x >= DetectionOverlay.PILL_WIDTH and plan["size"].x <= maxf(DetectionOverlay.PILL_WIDTH, minf(DetectionOverlay.PILL_MAX, SCREEN * DetectionOverlay.PILL_SHARE)), "the pill of %s is %d px wide" % [name, plan["size"].x])
			equal(plan["size"].y, DetectionOverlay.PILL_HEIGHT + (lines.size() - 1) * DetectionOverlay.NAME_PITCH, "a line more, a pitch taller")
			check(mono.get_string_size(plan["facts"], HORIZONTAL_ALIGNMENT_LEFT, -1, plan["facts_size"]).x <= room, "the facts fit under %s" % name)


func test_the_pill_widens_for_a_long_name_and_wraps_past_its_widest() -> void:
	var short := DetectionOverlay.layout("WORKER", "connected", NAMES["WORKER"][0], PackedStringArray(), SCREEN)
	equal([short["size"], Array(short["name"])], [Vector2(DetectionOverlay.PILL_WIDTH, DetectionOverlay.PILL_HEIGHT), [NAMES["WORKER"][0]]], "a short name keeps the pill's own size")
	var long := DetectionOverlay.layout("WORKER", "connected", NAMES["WORKER"][2], PackedStringArray(), SCREEN)
	check(long["size"].x > DetectionOverlay.PILL_WIDTH and long["name"].size() == 1 and long["size"].y == DetectionOverlay.PILL_HEIGHT, "a long name widens the pill on one line: %s" % long)
	var held := DetectionOverlay.layout("WORKER", "connected", NAMES["WORKER"][2], PackedStringArray(), 600.0)
	check(held["name"].size() >= 2 and held["size"].y > DetectionOverlay.PILL_HEIGHT and held["size"].x <= 270.0, "past the pill's share of the screen it wraps: %s" % held)
	var narrow := DetectionOverlay.layout("EVALUATION", "building", NAMES["EVALUATION"][2], PackedStringArray(), 400.0)
	check(narrow["size"].x <= 180.0 and narrow["size"].x >= 170.0 and narrow["name"].size() >= 2, "a narrow screen holds the pill to its share (the wrapped lines may need a little less than all of it): %s" % narrow)
	equal(" ".join(narrow["name"]).replace(" ", ""), NAMES["EVALUATION"][2].replace(" ", ""), "and the name still shows whole: %s" % narrow["name"])


func test_wrapping_breaks_at_spaces_and_runs_a_long_word_on() -> void:
	var mono := Hud.monospace()
	equal(Array(DetectionOverlay.wrapped("short", mono, 10, 152.0)), ["short"])
	equal(Array(DetectionOverlay.wrapped("", mono, 10, 152.0)), [""])
	var words := DetectionOverlay.wrapped("alpha beta gamma delta epsilon zeta eta theta iota kappa", mono, 10, 152.0)
	check(words.size() >= 2 and " ".join(words) == "alpha beta gamma delta epsilon zeta eta theta iota kappa", "breaks at spaces only: %s" % words)
	var word := DetectionOverlay.wrapped("a".repeat(90), mono, 10, 152.0)
	check(word.size() >= 2 and "".join(word) == "a".repeat(90), "a long word runs on: %d lines" % word.size())


func test_the_pill_stays_on_the_screen() -> void:
	var screen := Vector2(1152.0, 648.0)
	var size := Vector2(300.0, 54.0)
	equal(DetectionOverlay.place(Vector2(400.0, 300.0), 1.0, size, screen), Rect2(400.0, 273.0, 300.0, 54.0), "to the right of the leader, centred on it")
	equal(DetectionOverlay.place(Vector2(400.0, 300.0), -1.0, size, screen), Rect2(100.0, 273.0, 300.0, 54.0), "to its left on the other side")
	equal(DetectionOverlay.place(Vector2(1000.0, 5.0), 1.0, size, screen).position, Vector2(1152.0 - 16.0 - 300.0, 16.0), "held inside the right and top edges")
	equal(DetectionOverlay.place(Vector2(100.0, 640.0), -1.0, size, screen).position, Vector2(16.0, 648.0 - 16.0 - 54.0), "and the left and bottom ones")


func test_the_world_keeps_a_name_whole_beside_the_cut_one() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 1))
	var long: String = NAMES["WORKER"][2]
	world.apply(Effects.Names.new({"w1": long}))
	var shown := world.worker_label(world.workers["w1"])
	check(shown.ends_with("…") and shown.length() == Bodies.MAX_NAME_LENGTH, "the label is cut: %s" % shown)
	equal(world.whole_name("w1", shown), long, "the pill gets it whole")
	equal(world.whole_name("w1", "another name"), "another name", "a body shown under another name keeps that one")
	equal(world.whole_name("w2", "worker w2"), "worker w2")
	world.move_body_name_into_logs("w1")
	equal(world.whole_name("w1", shown), shown, "forgotten with the name")


func test_pills_of_bodies_that_appear_together_never_stack_and_cover_the_tree_rows() -> void:
	var screen := Vector2(1152.0, 720.0)
	var taken: Array[Rect2] = []
	for row in 5:
		var home := DetectionOverlay.clear_of(Rect2(200.0, 300.0 + row * 17.0, 180.0, 42.0), taken, screen)
		for other in taken:
			check(not home.intersects(other), "pill %d is clear of %s: %s" % [row, other, home])
		taken.append(home)
	equal(taken[0], Rect2(200.0, 300.0, 180.0, 42.0), "the first keeps its place")
	equal(taken[1].position, Vector2(200.0, 300.0 + 42.0 + DetectionOverlay.PILL_GAP), "the next moves down past it")
	var low: Array[Rect2] = [Rect2(200.0, 650.0, 180.0, 42.0)]
	var above := DetectionOverlay.clear_of(Rect2(200.0, 655.0, 180.0, 42.0), low, screen)
	check(above.end.y <= 650.0 and above.position.y >= DetectionOverlay.MARGIN, "at the bottom edge it moves up instead: %s" % above)
	equal(DetectionOverlay.clear_of(Rect2(700.0, 300.0, 180.0, 42.0), taken, screen), Rect2(700.0, 300.0, 180.0, 42.0), "a pill elsewhere is left alone")
	near(DetectionOverlay.backdrop(0.0), DetectionOverlay.PANEL.a, 1e-6, "see-through over the solar system")
	check(DetectionOverlay.backdrop(1.0) > 0.95, "solid over the tree's rows: no row shows through")


func test_over_the_tree_a_reticle_is_a_row_glyph_and_the_fourth_new_body_is_counted() -> void:
	near(DetectionOverlay.reticle_radius(60.0, 0.0), 60.0, 1e-6, "in the solar system the body's own size")
	near(DetectionOverlay.reticle_radius(60.0, 1.0), DetectionOverlay.TREE_RETICLE, 1e-6, "over the tree the row glyph's: no box across the neighbouring rows")
	near(DetectionOverlay.reticle_radius(6.0, 1.0), 6.0, 1e-6, "never larger than the body")
	equal(DetectionOverlay.more_text(4), "+4 more")
	check(DetectionOverlay.TREE_PILLS * (DetectionOverlay.PILL_HEIGHT + DetectionOverlay.PILL_GAP) < 200.0, "the pills shown at once take a small part of the list's height")
	near(DetectionOverlay.gutter_x(100.0, 300.0, 700.0, 180.0), 300.0 + DetectionOverlay.TREE_GUTTER, 1e-6, "a wide gutter: right of the column's text")
	near(DetectionOverlay.gutter_x(100.0, 600.0, 700.0, 180.0), 700.0 - 180.0 - DetectionOverlay.PILL_GAP, 1e-6, "a narrow one: it ends before the next column")
	near(DetectionOverlay.gutter_x(100.0, 600.0, INF, 180.0), 600.0 + DetectionOverlay.TREE_GUTTER, 1e-6, "the last column: right of the text")
	near(DetectionOverlay.gutter_x(100.0, 120.0, 200.0, 180.0), 100.0 + DetectionOverlay.TREE_GUTTER, 1e-6, "never left of its own row's glyph")

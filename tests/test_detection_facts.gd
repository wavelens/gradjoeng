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
	equal(evaluation.label, "build request 4f1e2d3c")
	equal(Array(DetectionFacts.facts(world, evaluation)), ["9f1c2d3"])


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

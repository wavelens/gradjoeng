# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


## A console with one star system and a head-up display, as far as pausing needs it.
func console() -> Node3D:
	var main: Node3D = load("res://src/main.gd").new()
	main.rig = CameraRig.new()
	main.hud = Hud.new(false, "")
	var star := StarSystem.new()
	main.systems.append(star)
	return main


func release(main: Node3D) -> void:
	main._set_paused(false)
	for star in main.systems:
		star.free()
	main.hud.free()
	main.rig.free()
	main.free()


func test_a_pause_stands_every_clock_still_and_a_resume_starts_them() -> void:
	var main := console()
	main._set_paused(true)
	equal([main.paused, Engine.time_scale, main.systems[0].transmission.paused], [true, 0.0, true])
	var stood := ApiSource.now()
	check(stood > 0.0 and ApiSource.frozen_at == stood and main.hud.frozen_clock != "", "the clocks stand at the pause")
	OS.delay_msec(30)
	equal(ApiSource.now(), stood, "and do not run on")
	equal(Header.link_text(main.systems[0].transmission)["text"], "PAUSED · space resumes")
	main._set_paused(false)
	equal([main.paused, Engine.time_scale, ApiSource.frozen_at, main.hud.frozen_clock, main.hud.frame_delta, main.systems[0].transmission.paused], [false, 1.0, -1.0, "", -1.0, false])
	check(ApiSource.now() >= stood, "the clock runs again")
	release(main)


func test_nothing_advances_and_nothing_is_taken_in_while_paused() -> void:
	var main := console()
	var star: StarSystem = main.systems[0]
	main._on_effects([Effects.WorkersConnected.new({"w1": 5.0}), Effects.EvaluationChanged.new("e1", "building", "ci-smoke")], star)
	star.world.spawn(Spark.burst(Vector3.ZERO, Color.WHITE, 12, 1.0, 5.0))
	star.tick(0.1, 0.1, false, 30)
	var beacon := star.world.substituters.observe("cache.example", "upstream", star.world.time)
	main._set_paused(true)
	var time := star.world.time
	var ages: Array = star.world.fx.map(func(effect: Variant) -> float: return effect.age)
	var at: Vector3 = star.world.evaluations["e1"].position
	var rows := Header.rows(main.hud.frozen_clock, null, star.world, star.transmission, {}, FeedGate.NONE)
	main._on_effects([Effects.WorkersConnected.new({"w1": 5.0, "w2": 5.0}), Effects.EvaluationChanged.new("e2", "queued", "ci-docs")], star)
	main._on_event({"event": "evaluation.queued", "at": "2026-01-01T00:00:00Z", "content": {"evaluation_id": "e3", "phase": "queued", "status": 0}}, star)
	main._on_fleet(Fleet.parse({"nodes": [{"name": "node-1", "arch": "x86_64", "state": "idle"}]}), star)
	var row := Fleet.Substitution.new()
	row.build = "d1"
	row.source = "mirror.example"
	row.kind = "upstream"
	main._on_fleet_rows("substitutions", [row], star)
	for i in 30:
		star.tick(0.0, 0.0, true, 30)
	equal([star.world.time, star.world.workers.size(), star.world.evaluations.size(), star.world.headlines.size()], [time, 1, 1, star.world.headlines.size()], "no time, no worker, no evaluation")
	equal(star.world.fx.map(func(effect: Variant) -> float: return effect.age), ages, "no effect ages")
	equal(star.world.evaluations["e1"].position, at, "no body moves")
	equal([star.fleet.hosts.size(), star.world.substituters.ordered().size(), beacon.flash], [0, 1, 1.0], "no feed is taken, no source appears, what was lit stays as it was")
	equal(Header.rows(main.hud.frozen_clock, null, star.world, star.transmission, {}, FeedGate.NONE)[0], rows[0], "the header's rows stand, but for the link row")
	release(main)


func test_a_resume_takes_the_current_state_in_again() -> void:
	var main := console()
	var star: StarSystem = main.systems[0]
	main._set_paused(true)
	main._on_effects([Effects.WorkersConnected.new({"w1": 5.0})], star)
	equal(star.world.workers.size(), 0)
	main._set_paused(false)
	# what the resume asks for again answers as it would at a start: workers, evaluations, headlines
	main._on_effects([Effects.WorkersConnected.new({"w1": 5.0, "w2": 5.0}), Effects.EvaluationChanged.new("e2", "building", "ci-docs"), Effects.Headline.new("evaluation building {0}", "info", "e2", "ci-docs")], star)
	equal([star.world.workers.size(), star.world.evaluations.size(), star.world.headlines.size()], [2, 1, 1])
	var before := star.world.time
	star.tick(0.1, 0.1, false, 30)
	check(star.world.time > before, "and time runs again")
	release(main)

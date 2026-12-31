# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_done_when_every_lane_has_data() -> void:
	var startup := Startup.new()
	check(startup.done(), "no lane: nothing to wait for")
	var api := startup.add("one", "api")
	var fleet := startup.add("one", "fleet")
	check(not startup.done(), "two lanes connecting")
	startup.set_state(api, Startup.OK)
	check(not startup.done(), "one lane in")
	startup.set_state(fleet, Startup.FAILED, "result 4, HTTP 0\nmore")
	check(startup.failed() and not startup.done(), "a failed lane keeps the screen")
	equal(fleet.reason, "result 4, HTTP 0", "the reason's first line")
	startup.set_state(fleet, Startup.OK)
	equal([startup.done(), startup.failed(), fleet.reason], [true, false, ""])


func test_dropped_lane_is_not_waited_for() -> void:
	var startup := Startup.new()
	startup.set_state(startup.add("one", "api"), Startup.OK)
	var probed := startup.add("two", "fleet")
	check(not startup.done())
	startup.drop(probed)
	check(startup.done(), "a feed that is not there is no lane")
	equal(Array(startup.systems()), ["one"])


func test_systems_and_their_lanes_in_order() -> void:
	var startup := Startup.new()
	for pair in [["a", "api"], ["a", "fleet"], ["b", "api"]]:
		startup.add(pair[0], pair[1])
	equal(Array(startup.systems()), ["a", "b"])
	equal(startup.lanes_of("a").map(func(lane: Startup.Lane) -> String: return lane.kind), ["api", "fleet"])


func test_long_reason_is_cut() -> void:
	equal(Startup.short("x".repeat(200)).length(), Startup.REASON)


func test_one_or_two_rings_rest_at_any_time() -> void:
	for beat in Startup.PHASE_BEATS * Startup.RESTS.size() * 2:
		var still := 0
		for ring in Startup.RINGS:
			still += int(Startup.resting(ring, beat))
		check(still == 1 or still == 2, "beat %d: %d rings rest" % [beat, still])


func test_rings_click_and_rest() -> void:
	var was := Calm.on
	Calm.on = false
	var beat := Startup.BEAT
	# ring 0 rests through the first phase, ring 1 moves a click a beat
	near(Startup.clicks_at(0, beat * 4.9), 0.0)
	near(Startup.clicks_at(1, beat * 2.9), 3.0)
	near(Startup.clicks_at(1, beat * 5.5), 5.0, 1e-4, "ring 1 rests in the second phase")
	check(Startup.clicks_at(1, beat * 2.0 + SolverShow.CLICK * 0.5) > 2.0, "on its way within a click")
	var cycle := beat * Startup.PHASE_BEATS * Startup.RESTS.size()
	near(Startup.clicks_at(2, cycle * 3.0), Startup.clicks_at(2, cycle) * 3.0, 1e-3, "the same every cycle")
	check(Startup.angle_at(1, beat * 3.0) < 0.0, "the middle ring turns the other way")
	Calm.on = true
	near(Startup.angle_at(1, beat * 3.0), 0.0, 1e-6, "still on a calm screen")
	Calm.on = was


func test_splash_flag() -> void:
	var bare := Cli.parse(["--splash"])
	equal([bare.error, bare.splash, bare.splash_note], ["", true, ""])
	var noted := Cli.parse(["--splash", "updating", "--size", "640x400"])
	equal([noted.error, noted.splash, noted.splash_note, noted.size], ["", true, "updating", Vector2i(640, 400)])
	equal(Cli.parse(["--splash", "--font-width", "regular"]).splash_note, "", "a flag is no note")
	check(not Cli.parse(["--demo"]).splash)

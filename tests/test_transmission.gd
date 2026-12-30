# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func run(transmission: Transmission, seconds: float, dt: float = 0.05) -> Array:
	var samples := []
	for i in ceili(seconds / dt):
		transmission.update(dt)
		samples.append(transmission.glitch)
	return samples


func test_link_stays_clean_without_traffic() -> void:
	check(run(Transmission.new(), 600.0).all(func(g): return g == 0.0), "no random dropouts")


func test_frames_count_up_and_telemetry_reports_link_state() -> void:
	var transmission := Transmission.new()
	run(transmission, 1.0)
	check(transmission.frame > 0, "frames advance")
	transmission.glitch = 0.0
	check(not transmission.telemetry(0.0, null).contains("UNDER HEAVY USE"), "clean link")
	equal(Array(transmission.telemetry(0.0, null).split("\n")).back().strip_edges(), "LINK NOMINAL")
	transmission.glitch = 0.8
	check(transmission.telemetry(0.0, null).contains("LINK UNDER HEAVY USE"), "dropout is reported")
	check(transmission.telemetry(1790000000.0, null).contains("2026-09-21 "), "UTC timestamp")


func test_lost_connection_is_reported_as_no_signal() -> void:
	var transmission := Transmission.new()
	transmission.connected = false
	check(transmission.link_degraded and transmission.telemetry(0.0, null).ends_with("NO SIGNAL"), transmission.telemetry(0.0, null))


func test_rate_is_the_measured_traffic() -> void:
	var transmission := Transmission.new()
	check(transmission.telemetry(0.0, null).contains("0 bps"), "idle link")
	for i in 100:
		transmission.receive(1_000_000)
		transmission.update(0.1)
	near(transmission.bits_per_second, 80e6, 1e6)
	check(transmission.telemetry(0.0, null).contains("80.0 Mbps"), transmission.telemetry(0.0, null))
	run(transmission, 10.0)
	check(transmission.bits_per_second < 1e3, "falls back when traffic stops")


func test_utilization_is_the_average_worker_traffic() -> void:
	var transmission := Transmission.new()
	check(transmission.telemetry(0.0, 12.34).contains("UTIL  12.3 Mbps\n"), transmission.telemetry(0.0, 12.34))
	check(transmission.telemetry(0.0, null).contains(" --\n"), "unknown without worker samples")


func test_telemetry_lines_keep_a_constant_width() -> void:
	var transmission := Transmission.new()
	var idle := transmission.telemetry(0.0, null).split("\n")
	transmission.glitch = 0.8
	for i in 100:
		transmission.receive(1_000_000)
		transmission.update(0.1)
	var busy := transmission.telemetry(0.0, 1234.5).split("\n")
	for row in idle.size():
		equal(busy[row].length(), idle[row].length())


func test_bitrate_picks_a_readable_unit() -> void:
	equal(Transmission.bitrate(0.0), "0 bps")
	equal(Transmission.bitrate(1500.0), "1.5 kbps")
	equal(Transmission.bitrate(2.5e9), "2.5 Gbps")


func test_messages_add_small_interference_that_stacks_and_decays() -> void:
	var transmission := Transmission.new()
	transmission.update(0.016)
	transmission.receive(10)
	var single := transmission.glitch
	check(single > 0.0 and single <= Transmission.PER_MESSAGE.y, "one message is a tiny blip: %s" % single)
	for i in 200:
		transmission.receive(10)
	check(transmission.glitch > single, "many messages add up")
	check(transmission.glitch <= Transmission.INTERFERENCE_CAP + 1e-6, "capped")
	for i in 60:
		transmission.update(0.05)
	check(transmission.glitch < 0.01, "decays when traffic stops")


func test_failing_polls_are_reported_as_reconnecting() -> void:
	var transmission := Transmission.new()
	transmission.reconnecting = 12.4
	check(transmission.link_degraded, "degraded while reconnecting")
	equal(Array(transmission.telemetry(0.0, null).split("\n")).back().strip_edges(), "RECONNECTING 12s")
	transmission.reconnecting = 0.0
	transmission.glitch = 0.0
	equal(Array(transmission.telemetry(0.0, null).split("\n")).back().strip_edges(), "LINK NOMINAL")


func test_a_link_that_answers_late_says_slow_with_its_round_trip_not_no_signal() -> void:
	var transmission := Transmission.new()
	transmission.connected = true
	transmission.round_trip = 0.4
	check(not transmission.slow(), "a quick link is not slow")
	transmission.round_trip = 3.24
	check(transmission.slow())
	equal([Header.link_text(transmission)["text"], Header.link_text(transmission)["tone"]], ["LINK SLOW 3.2s", "warn"])
	check(transmission.telemetry(0.0, null).strip_edges().ends_with("LINK SLOW 3.2s"), transmission.telemetry(0.0, null))
	transmission.reconnecting = 25.0
	equal(Header.link_text(transmission)["text"], "RECONNECTING 25s", "an outage outranks slow")
	equal(Transmission.outage(8.0, false), 0.0, "a first failure is not an outage yet")
	equal(Transmission.outage(60.0, true), 0.0, "nor is any failure while late answers still arrive")
	equal(Transmission.outage(25.0, false), 25.0, "nothing arriving past the grace is")


func test_the_guard_measures_the_round_trip_and_sees_late_answers_arriving() -> void:
	var guard := PollGuard.new()
	var request := FakeRequest.new()
	guard.begin("workers", request, 0.0)
	near(guard.round_trip(5.0), 5.0, 1e-6, "a request still running counts by its age")
	check(not guard.arriving(5.0), "nothing received yet")
	request.bytes = 400
	guard.reap(6.0)
	check(guard.arriving(7.0), "bytes are coming in: slow, not gone")
	guard.finish("workers", true, 9.0)
	near(guard.round_trip(9.5), 9.0, 1e-6, "the newest answer's time stands until the next")
	guard.begin("workers", request, 20.0)
	guard.finish("workers", true, 20.3)
	near(guard.round_trip(21.0), 0.3, 1e-6, "and a quick answer clears it")


class FakeRequest:
	var bytes := 0

	func get_downloaded_bytes() -> int:
		return bytes

	func cancel_request() -> void:
		pass


func test_a_busy_stream_tears_the_screen_in_rare_short_bursts_not_all_the_time() -> void:
	var transmission := Transmission.new()
	var torn := 0.0
	var longest := 0.0
	var run := 0.0
	var strongest := 0.0
	var dt := 1.0 / 60.0
	for frame in 60 * 120:  # two minutes of a stream that holds the interference at its cap
		transmission.receive(1000)
		transmission.update(dt)
		if frame > 120:
			check(transmission.glitch >= 0.2, "the link's own level stays what it was")
		if transmission.lens > 0.0:
			torn += dt
			run += dt
			longest = maxf(longest, run)
			strongest = maxf(strongest, transmission.lens)
		else:
			run = 0.0
	check(torn > 0.0, "it still tears now and then")
	check(torn <= 120.0 * 0.03, "at most three seconds in a hundred: %.2f s of 120" % torn)
	check(longest <= Transmission.BURST + 2.0 * dt, "a burst is short: %.2f s" % longest)
	check(strongest <= Transmission.INTERFERENCE_CAP * Transmission.SCREEN_FX + 1e-6, "and scaled down")


func test_a_change_of_the_links_state_is_one_burst_and_a_calm_screen_never_tears() -> void:
	var transmission := Transmission.new()
	for frame in 600:
		transmission.update(0.05)
	near(transmission.lens, 0.0)
	transmission.round_trip = 3.0  # the link turns slow
	transmission.update(0.05)
	check(transmission.lens > 0.0, "the change shows")
	var bursts := 0
	var was := true
	for frame in 20 * 60:  # a minute of staying slow
		transmission.update(0.05)
		if transmission.lens > 0.0 and not was:
			bursts += 1
		was = transmission.lens > 0.0
	equal(bursts, 0, "staying slow is no reason to tear")
	var calm := Transmission.new()
	calm.screen_fx = 0.0
	for frame in 600:
		calm.receive(1000)
		calm.connected = frame % 100 < 50
		calm.update(0.05)
		near(calm.lens, 0.0)

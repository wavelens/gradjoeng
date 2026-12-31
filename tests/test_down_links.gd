# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## Links that are down: the console starts without them, shows them as down, keeps trying in
## the background without a busy loop and takes them in when they answer, each cluster by
## itself. The servers are LinkServers on local ports.


func tree() -> SceneTree:
	return Engine.get_main_loop()


## Waits until `met` says so, `seconds` at most; whether it did.
func until(met: Callable, seconds: float) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < seconds * 1000.0:
		if met.call():
			return true
		await tree().process_frame
	return met.call()


func serve(server: LinkServer) -> LinkServer:
	tree().root.add_child(server)
	return server


## The whole console on a command line of its own, as a start from the shell builds it, once it is ready.
func console(arguments: Array) -> Node3D:
	var main: Node3D = load("res://src/main.gd").new()
	main.arguments = PackedStringArray(arguments + ["--poll", "0.4", "--fleet-poll", "0.4", "--control-poll", "0.4", "--token", "t", OptionTable.NO_SAVED])
	tree().root.add_child(main)
	while not main.is_node_ready():
		await tree().process_frame
	return main


func leave(nodes: Array) -> void:
	for node: Node in nodes:
		node.queue_free()
	await tree().process_frame
	await tree().process_frame


func started(main: Node3D) -> bool:
	return not is_instance_valid(main.startup) or main.startup._done_at >= 0.0


func test_the_console_starts_once_one_feed_is_in_or_the_wait_is_over() -> void:
	var startup := Startup.new()
	check(startup.ready(0.0, 4.0), "no lane: nothing to wait for")
	var one := startup.add("one", "api")
	var two := startup.add("two", "api")
	check(not startup.ready(0.0, 4.0) and not startup.ready(3.9, 4.0), "nothing in yet: the wait runs")
	check(startup.ready(4.0, 4.0), "nothing answered within the wait: the console starts without")
	startup.set_state(two, Startup.FAILED, "result 4, HTTP 0")
	check(not startup.ready(1.0, 4.0), "a failed lane alone starts nothing before the wait is over")
	startup.set_state(one, Startup.OK)
	check(not startup.ready(1.0, 4.0), "the first lane in: the others get a moment")
	check(not startup.ready(1.0 + Startup.SETTLE * 0.5, 4.0))
	check(startup.ready(1.0 + Startup.SETTLE, 4.0), "and then the console starts, the other lane down")
	equal(startup.out().map(func(lane: Startup.Lane) -> String: return lane.system), ["two"])
	check(Startup.dark(startup.lanes_of("two")) and not Startup.dark(startup.lanes_of("one")), "the failed system is the dark one")
	check(Startup.lit(startup.lanes_of("one")) and not Startup.lit(startup.lanes_of("two")))
	startup.set_state(two, Startup.OK)
	check(startup.ready(1.1, 4.0), "every lane in: at once")
	equal([Startup.plain("result 4, HTTP 0"), Startup.plain("result 2, HTTP 0"), Startup.plain("result 0, HTTP 502"), Startup.plain("not a fleet feed"), Startup.plain("result 99, HTTP 0")], ["connection dropped", "refused", "HTTP 502", "not a fleet feed", "result 99, HTTP 0"], "the strip says a failure in plain words")
	var instant := Startup.new()
	instant.add("one", "api")
	check(instant.ready(0.0, 0.0), "a wait of 0 starts at once")


func test_startup_wait_flag() -> void:
	equal(Cli.parse(["--demo"]).startup_wait, Startup.WAIT, "a few seconds unless told")
	equal(Cli.parse(["--demo", "--startup-wait", "0"]).startup_wait, 0.0)
	equal(Cli.parse(["--demo", "--startup-wait", "9.5"]).startup_wait, 9.5)
	for value in ["-1", "x", "inf", "61"]:
		check(Cli.parse(["--demo", "--startup-wait", value]).error != "", "--startup-wait %s" % value)
	equal(OptionTable.by_flag("--startup-wait").get("key"), "startup_wait", "and it is a setting like every other")


func test_a_link_that_answers_again_has_the_others_try_at_once() -> void:
	var watch := LinkWatch.new()
	equal(Array(watch.observe({"api": true, "stream": true, "fleet": true}, 0.0)), [], "all out: each waits its own pause")
	check(watch.any_out())
	equal(Array(watch.observe({"api": true, "stream": true, "fleet": true}, 1.0)), [])
	equal(Array(watch.observe({"api": false, "stream": true, "fleet": true}, 2.0)), ["stream", "fleet"], "one answers: the others try now")
	equal(Array(watch.observe({"api": false, "stream": true, "fleet": true}, 2.1)), [], "once, not every frame")
	equal(Array(watch.observe({"api": false, "stream": false, "fleet": true}, 2.0 + LinkWatch.REST)), ["fleet"])
	equal(Array(watch.observe({"api": false, "stream": false, "fleet": false}, 9.0)), [], "all in: nothing to try")
	check(not watch.any_out())
	equal(Array(watch.observe({"api": true, "stream": false, "fleet": false}, 10.0)), [], "a link that fails kicks nothing")
	equal(Array(watch.observe({"api": true, "stream": false, "fleet": false, "control": false}, 11.0)), ["api"], "a link seen for the first time that answers counts as back")
	var fresh := LinkWatch.new()
	equal(Array(fresh.observe({"api": false, "stream": false}, 0.0)), [], "a start with everything up tries nothing")
	var flapping := LinkWatch.new()
	var rounds := 0
	for step in 100:
		rounds += int(not flapping.observe({"api": step % 2 == 0, "fleet": true}, step * 0.1).is_empty())
	check(rounds <= 4, "a flapping link has the others tried a few times in 10 s, not at every flap: %d" % rounds)


func test_the_stream_waits_longer_after_every_failure() -> void:
	equal([WebSource.delay_after(1), WebSource.delay_after(2), WebSource.delay_after(3), WebSource.delay_after(4), WebSource.delay_after(9)], [3.0, 6.0, 12.0, 24.0, 30.0])
	equal(WebSource.delay_after(0), 3.0)
	equal(WebSource.delay_after(3, 0.5, 30.0), 2.0)


func test_a_released_guard_tries_now_and_keeps_its_growing_pause() -> void:
	var guard := PollGuard.new()
	guard.begin("k", null, 0.0)
	guard.finish("k", false, 0.0)
	guard.begin("k", null, 1.0)
	guard.finish("k", false, 1.0)
	check(guard.held("k", 2.0) and guard.failing(), "waiting out the second pause")
	guard.release()
	check(not guard.held("k", 2.0), "released: it may try now")
	equal(guard.pause_of("k"), 2.0)
	guard.begin("k", null, 2.0)
	guard.finish("k", false, 2.0)
	equal(guard.pause_of("k"), 4.0, "and a further failure waits longer still")
	guard.begin("k", null, 6.0)
	guard.finish("k", true, 6.0)
	check(not guard.failing())


func test_a_gateway_answer_settles_nothing_about_the_token() -> void:
	check(GradientTokenPermissionCheck.settles(HTTPRequest.RESULT_SUCCESS, 200))
	check(GradientTokenPermissionCheck.settles(HTTPRequest.RESULT_SUCCESS, 401), "the server's own refusal settles it")
	check(not GradientTokenPermissionCheck.settles(HTTPRequest.RESULT_SUCCESS, 502), "a proxy without its upstream is not the server")
	check(not GradientTokenPermissionCheck.settles(HTTPRequest.RESULT_CONNECTION_ERROR, 0))
	check(not GradientTokenPermissionCheck.settles(HTTPRequest.RESULT_CANT_CONNECT, 0))


func test_a_feed_whose_link_is_out_is_dimmed_as_stale_and_comes_back() -> void:
	var health := FleetHealth.new()
	equal(health.observe_link(0.0, "", 100.0), [] as Array[Dictionary])
	equal(health.observe_link(FleetHealth.OUT_GRACE - 1.0, "result 4, HTTP 0", 111.0), [] as Array[Dictionary], "a short gap says nothing")
	equal(health.dim(), 1.0)
	var news := health.observe_link(FleetHealth.OUT_GRACE, "result 4, HTTP 0", 112.0)
	equal([news.size(), news[0]["tone"], health.out, health.dim()], [1, "warn", true, FleetHealth.DIM], "out: one line, the moons dim")
	check("result 4" in news[0]["text"])
	equal(health.observe_link(40.0, "result 4, HTTP 0", 140.0), [] as Array[Dictionary], "never a line a poll")
	news = health.observe_link(0.0, "", 150.0)
	equal([news.size(), news[0]["tone"], news[0]["text"], health.out, health.dim()], [1, "good", "fleet feed back after 50 s", false, 1.0])
	var fleet := Fleet.new()
	check(not FleetHealth.old(fleet) and not FleetHealth.old(null))
	equal(FeedGate.text_of(FeedGate.LIVE, fleet), "live")
	fleet.unreachable_s = 31.4
	check(FleetHealth.old(fleet), "what an unreachable feed last said is old")
	equal([FeedGate.text_of(FeedGate.LIVE, fleet), FeedGate.text_of(FeedGate.WAITING, fleet), FeedGate.text_of(FeedGate.PROBING, fleet)], ["feed down 31s", "feed down 31s", "probing"], "the card's word says the feed is down")
	var rows := Header.rows("12:00", fleet, World.new(), Transmission.new(), {}, FeedGate.LIVE)
	var feed_row: Dictionary = rows.filter(func(row: Dictionary) -> bool: return row["label"] == "feed")[0]
	equal([feed_row["segments"][0]["text"], feed_row["segments"][0]["tone"]], ["feed down 31s", "warn"], "in the warning tone")


## (d) The port takes the connection and drops it (a tunnel with nothing behind it), then a
## proxy answers 502: both are a link that is down, tried again with growing pauses and no busy
## loop, and never taken for "no feed here" even by a probe; the feed joins when it answers.
func test_accept_then_reset_and_502_are_down_links_retried_calmly() -> void:
	var server := serve(LinkServer.cluster("alpha"))
	server.mode = LinkServer.RESET
	var poll := FleetPoll.new(server.url() + "/fleet", 0.1, true)
	var fleets := []
	poll.fleet_ready.connect(func(fleet: Fleet) -> void: fleets.append(fleet))
	tree().root.add_child(poll)
	check(await until(func() -> bool: return poll.failure() != "", 3.0), "the dropped connection is a failure")
	check(poll.failing_for() >= 0.0 and not poll.absent and fleets.is_empty(), "down, not absent: %s" % poll.failure())
	await until(func() -> bool: return false, 2.5)
	check(server.taken >= 2, "it is tried again (%d connections)" % server.taken)
	check(server.taken <= 4, "with growing pauses, not in a busy loop: %d connections in 2.5 s at a poll every 0.1 s" % server.taken)
	server.mode = LinkServer.BAD_GATEWAY
	check(await until(func() -> bool: return "502" in poll.failure(), 6.0), "a proxy's 502 is a failure too: %s" % poll.failure())
	check(not poll.absent, "and settles nothing about the feed")
	var before := server.taken
	server.mode = LinkServer.UP
	check(await until(func() -> bool: return not fleets.is_empty(), 10.0), "the feed joins when it answers")
	equal([poll.failure(), poll.failing_for(), fleets[-1].project if fleets else ""], ["", 0.0, "alpha"])
	check(server.taken - before <= 3, "the first answer ends the retries")
	var stream := WebSource.new(server.url(), "t")
	stream.retry_delay = 0.2
	var states := []
	stream.connection_changed.connect(func(connected: bool) -> void: states.append(connected))
	server.mode = LinkServer.RESET
	tree().root.add_child(stream)
	await until(func() -> bool: return stream.tries >= 3, 4.0)
	check(stream.tries >= 3 and states.is_empty(), "the stream is tried again and never counted as open")
	server.mode = LinkServer.BAD_GATEWAY
	var tried := stream.tries
	await until(func() -> bool: return stream.tries >= tried + 1, 4.0)
	check(states.is_empty(), "nor on a 502")
	server.mode = LinkServer.UP
	stream.retry_now()
	check(await until(func() -> bool: return states == [true], 4.0), "and opens when the server is there: %s" % str(states))
	equal(stream.tries, 0, "an open stream starts its pauses over")
	await leave([poll, stream, server])


## (a) Two clusters, the first dead at the start (nothing listens on its port): the console
## starts on the one that answers within moments, the dead one is shown as down and dimmed, and
## when its server comes up it joins the running console whole, with no restart.
func test_one_cluster_dead_at_start_the_console_starts_and_it_joins_later() -> void:
	var dead := serve(LinkServer.cluster("alpha", 3))
	var live := serve(LinkServer.cluster("beta", 2))
	dead.mode = LinkServer.CLOSED
	var main: Node3D = await console(["--url", dead.url(), "--url", live.url()])
	check(await until(func() -> bool: return started(main), Startup.SETTLE + 3.0), "the console starts though a cluster is dead")
	var first: StarSystem = main.systems[0]
	var second: StarSystem = main.systems[1]
	check(await until(func() -> bool: return second.world.workers.size() == 2 and second.fleet.hosts.size() == 2, 5.0), "the live cluster shows its workers and hosts")
	equal(main.current, 1, "the console starts on the cluster that answers")
	check(first.down() and not second.down(), "the dead cluster is down, the other is not")
	equal([first.tone(), second.tone(), first.status_label.text], ["bad", "good", "NO SIGNAL"], "and says so on its pip and under its sun")
	check(first.world.workers.is_empty(), "nothing of it is made up")
	await until(func() -> bool: return first.dim >= StarSystem.DIM_MAX, 3.0)
	equal([first.dim, second.dim], [StarSystem.DIM_MAX, 0.0], "it is dimmed, the live one is not")
	dead.mode = LinkServer.UP
	check(await until(func() -> bool: return not first.down() and first.world.workers.size() == 3 and first.fleet.hosts.size() == 2, 20.0), "its server comes up: it joins the running console")
	equal([first.tone(), first.status_label.text, first.world.title, first.feed.state()], ["good", "", "alpha", FeedGate.LIVE])
	check(not second.down() and main.current == 1, "and nothing moved for the other")
	await leave([main, dead, live])


## (b) Every cluster dead at the start (one refuses the connection, one is a tunnel with nothing
## behind it): the console starts after the wait with both shown as down, and each joins by
## itself when it answers.
func test_all_clusters_dead_at_start_the_console_starts_after_the_wait() -> void:
	var one := serve(LinkServer.cluster("alpha"))
	var two := serve(LinkServer.cluster("beta"))
	one.mode = LinkServer.CLOSED
	two.mode = LinkServer.RESET
	var main: Node3D = await console(["--url", one.url(), "--url", two.url(), "--startup-wait", "1"])
	var began := Time.get_ticks_msec()
	check(not started(main), "the screen is up at first")
	check(await until(func() -> bool: return started(main), 4.0), "it goes after the wait with nothing answering")
	var took := (Time.get_ticks_msec() - began) / 1000.0
	check(took >= 0.5 and took < 2.5, "after the wait of 1 s, not at once and not much later: %.2f s" % took)
	var first: StarSystem = main.systems[0]
	var second: StarSystem = main.systems[1]
	equal([main.current, first.down(), second.down(), first.tone(), second.tone()], [0, true, true, "bad", "bad"], "both down, the console on its first system")
	check(await until(func() -> bool: return not is_instance_valid(main.startup), 3.0), "the screen is gone for good")
	two.mode = LinkServer.UP
	check(await until(func() -> bool: return not second.down() and second.world.workers.size() == 2, 20.0), "the second answers: it joins")
	check(first.down() and first.world.workers.is_empty(), "the first is still down")
	one.mode = LinkServer.UP
	check(await until(func() -> bool: return not first.down() and first.world.workers.size() == 2, 20.0), "then the first")
	await leave([main, one, two])


## (c) A link dies while the console runs and comes back: that cluster goes down and dim and its
## fleet feed counts as out, the other cluster is untouched, and on its return the cluster is
## live again with what its server says now.
func test_a_link_dying_mid_run_goes_down_and_recovers() -> void:
	var one := serve(LinkServer.cluster("alpha", 2))
	var two := serve(LinkServer.cluster("beta", 2))
	var main: Node3D = await console(["--url", one.url(), "--url", two.url()])
	var first: StarSystem = main.systems[0]
	var second: StarSystem = main.systems[1]
	check(await until(func() -> bool: return started(main) and not first.down() and not second.down() and second.fleet.hosts.size() == 2, 8.0), "both clusters up")
	equal(main.current, 0, "with every cluster up the console starts on the first")
	check(await until(func() -> bool: return two.streams() == 1, 3.0), "the stream is held open")
	two.mode = LinkServer.RESET
	check(await until(func() -> bool: return second.down(), 3.0), "the link dies: the cluster is down at once")
	check(await until(func() -> bool: return second.fleet_poll.failing_for() > 0.0 and second.metrics.failing_for() > 0.0, 4.0), "its feed and its polls fail")
	equal([second.tone(), second.status_label.text], ["bad", "NO SIGNAL"])
	await tree().process_frame
	equal(Array(main.hud._pips.tones), ["good", "bad"], "the title card's pip of the cluster turns bad")
	check(not first.down() and first.dim == 0.0, "the other cluster is untouched")
	check(second.links_out()["fleet"] and second.links_out()["api"] and second.links_out()["stream"])
	two.documents["/api/v1/board/workers"]["message"].append({"id": "beta-w9", "name": "beta-worker-9", "cpu_usage_pct": 5.0})
	var before := two.taken
	await until(func() -> bool: return false, 2.0)
	check(two.taken - before <= 16, "while it is down every link retries calmly: %d connections in 2 s over five links" % (two.taken - before))
	two.mode = LinkServer.UP
	check(await until(func() -> bool: return not second.down() and second.fleet_poll.failing_for() == 0.0 and second.metrics.failing_for() == 0.0, 20.0), "it comes back: up again")
	check(await until(func() -> bool: return second.world.workers.size() == 3, 5.0), "with what its server says now")
	check(await until(func() -> bool: return second.dim == 0.0, 3.0), "and no longer dim")
	await tree().process_frame
	equal(Array(main.hud._pips.tones), ["good", "good"], "the title card's pips say so")
	check(not first.down(), "the other never noticed")
	await leave([main, one, two])

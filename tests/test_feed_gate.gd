# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## Every fleet layer is absent for a connection without a fleet feed and present with the fixture
## feed: the moons and their activity rings, the fleet band, the header's fleet rows and keys,
## the substitution streaks' landing on a host, the exec hosts and the merge-queue gates.


static func feed() -> Dictionary:
	return {
		"polled_at": "2026-01-01T00:00:00Z",
		"label": "lab",
		"nodes": [
			{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "allocated", "cpus_alloc": 4, "cpus_total": 16, "jobs": ["7"]},
			{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 32, "jobs": []}],
		"jobs": [{"id": "7", "name": "Nix Build - abcdefghijklmnopqrstuvwxyz012345-example-1.drv", "node": "arm-0", "state": "RUNNING", "elapsed_s": 12}],
		"topology": {"exec_hosts": {"host-1": {"worker": "0123456789abcdef"}}},
	}


static func moons() -> FleetMoons:
	var result := FleetMoons.new()
	result.observe(Fleet.parse(feed()), 0.0)
	return result


func kinds(rows: Array) -> Array:
	return rows.map(func(row: Variant) -> String: return row.kind if row is Celestials.Entry else str(row["kind"]))


func labels(rows: Array[Dictionary]) -> Array:
	return rows.map(func(entry: Dictionary) -> String: return entry["label"])


func value(rows: Array[Dictionary], label: String) -> String:
	for entry in rows:
		if entry["label"] == label:
			return Header.join(entry["segments"])
	return ""


func test_a_feed_given_by_flag_shows_at_once_and_a_probe_only_once_it_answers() -> void:
	var none := FeedGate.new()
	equal([none.state(), none.shown()], [FeedGate.NONE, false], "no feed URL at all")
	var probe := FeedGate.new()
	probe.configured = true
	equal([probe.state(), probe.shown()], [FeedGate.PROBING, false], "a derived URL: nothing shows until it answers")
	probe.observe_absent()
	equal([probe.state(), probe.shown()], [FeedGate.NONE, false], "a plain Gradient server: no feed, nothing shows")
	var answered := FeedGate.new()
	answered.configured = true
	answered.observe_answer()
	equal([answered.state(), answered.shown()], [FeedGate.LIVE, true], "a probe that answered as a feed")
	answered.observe_absent()
	equal(answered.state(), FeedGate.LIVE, "a feed that answered once is never given up on")
	var given := FeedGate.new()
	given.configured = true
	given.given = true
	equal([given.state(), given.shown()], [FeedGate.WAITING, true], "--fleet-url: the layers show, waiting for the first answer")
	given.observe_absent()
	equal(given.state(), FeedGate.WAITING, "a 404 on a feed given by flag changes nothing")
	given.observe_answer()
	equal(given.state(), FeedGate.LIVE)
	equal(FeedGate.text_of(FeedGate.NONE), "none")
	var stale := Fleet.parse({"nodes": [], "stale": true, "stale_s": 73.0})
	equal(FeedGate.text_of(FeedGate.LIVE, stale), "fleet stale 73s", "a live feed's word is its own staleness")
	equal(FeedGate.text_of(FeedGate.LIVE, Fleet.new()), "live")


func test_a_feed_document_is_told_from_another_page_at_the_same_path() -> void:
	check(Fleet.is_feed(feed()), "the fixture is a feed")
	check(Fleet.is_feed({"polled_at": "t", "nodes": []}), "an empty fleet is a feed")
	check(Fleet.is_feed({"merge_queues": []}), "a feed of queues alone too")
	check(not Fleet.is_feed(null), "no document (an HTML page decodes to nothing)")
	check(not Fleet.is_feed({"status": "ok"}), "a JSON page that is no feed")
	check(not Fleet.is_feed([1, 2]), "a list")


func test_the_cli_marks_the_feeds_given_by_flag_apart_from_the_derived_probes() -> void:
	var derived := Cli.parse(["--url", "http://127.0.0.1:8080"]).pairs[0]
	equal([derived.fleet_url, derived.fleet_given, derived.control_given, derived.events_given], ["http://127.0.0.1:8080/fleet", false, false, false], "derived from --url: probes")
	var given := Cli.parse(["--url", "http://127.0.0.1:8080", "--fleet-url", "http://feed.example/fleet", "--control-url", "http://127.0.0.1:8082"]).pairs[0]
	equal([given.fleet_given, given.control_given, given.events_given], [true, true, false])
	var replay := Cli.parse(["--file", "x", "--fleet-url", "http://127.0.0.1:8090/fleet"]).pairs[0]
	check(replay.fleet_given, "a replay's feed is given by flag")


func test_the_header_names_no_fleet_without_a_feed_and_the_feed_row_says_the_state() -> void:
	var fleet := Fleet.parse(feed())
	var transmission := Transmission.new()
	var none := Header.rows("t", null, World.new(), transmission, {}, FeedGate.NONE)
	equal(labels(none), ["feed", "evals", "link", "clock"], "no fleet row, no pool rows")
	equal(value(none, "feed"), "none")
	var probing := Header.rows("t", null, World.new(), transmission, {}, FeedGate.PROBING)
	equal([labels(probing).has("fleet"), value(probing, "feed")], [false, "probing"])
	var waiting := Header.rows("t", Fleet.new(), World.new(), transmission, {}, FeedGate.WAITING)
	equal([value(waiting, "fleet"), value(waiting, "feed")], ["waiting for feed", "waiting"], "a feed given by flag: the fleet row waits")
	var live := Header.rows("t", fleet, World.new(), transmission, {}, FeedGate.LIVE)
	equal(labels(live), ["arm", "x86", "feed", "evals", "link", "clock"], "with the feed: a row per pool")
	equal(value(live, "feed"), "live")
	var hidden := Header.rows("t", fleet, World.new(), transmission, {}, FeedGate.NONE)
	check(not labels(hidden).has("arm") and not labels(hidden).has("fleet"), "a fleet handed in with no feed state shows nothing")


func test_the_hint_strip_and_the_legend_name_the_fleet_only_with_a_feed() -> void:
	var world := World.new()
	check(Header.keys_hint(true, true) == Header.KEYS_HINT, "with everything: the whole strip")
	var bare := Header.keys_hint(false, false)
	check(not bare.contains("b fleet") and not bare.contains("m moons") and not bare.contains("c controls"), "no fleet, no control server: no key for them: " + bare)
	check(bare.contains("l list") and bare.contains("f tree") and bare.contains("q quit"), "the console's own keys stay")
	check(Header.keys_hint(true, false).contains("b fleet") and not Header.keys_hint(true, false).contains("c controls"))
	check(not Header.legend(world, false, false).contains("moon"), "without a feed the legend never mentions a moon: " + Header.legend(world, false, false))
	check(Header.legend(world, false, false).begins_with(Header.BARE_LEGEND))
	check(Header.legend(world, false, true).begins_with(Header.MOON_LEGEND), "with one it explains the moons")
	check(Header.legend(world, true, false).begins_with(Header.FLAT_LEGEND) and not Header.legend(world, true, false).contains("moon"), "in the tree view too")


func test_the_moons_and_their_activity_rings_are_absent_without_a_feed_and_present_with_one() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	equal(kinds(Celestials.list(world, null, "").rows).count("moon"), 0, "no feed: no moon in the list")
	equal(kinds(Celestials.list(world, moons(), "").rows).count("moon"), 2, "the fixture's two hosts are moons")
	equal(FleetMoons.new().rings().size(), 0, "no feed: no activity ring")
	var with := moons()
	check(with.rings().size() > 0, "the moons ride their rings")
	for name in ["arm-0", "x86-1"]:
		check(FleetMoons.packed_of(with.moons[name]).size() > 0, "%s wears an activity ring" % name)
	var moon_rows := func(rows: Array[Dictionary]) -> int: return rows.filter(func(row: Dictionary) -> bool: return str(row["key"]).begins_with("moon:")).size()
	equal(moon_rows.call(TreeLayout.rows(world, Fleet.new(), null, 100)), 0, "no feed: no moon row in the tree")
	with.update(0.05)
	equal(moon_rows.call(TreeLayout.rows(world, Fleet.parse(feed()), with, 100)), 2, "with the feed: a row per host")
	var bare := World.new()
	for i in 12:
		bare.apply(Effects.WorkerMessage.new("w%d" % i, true, "assign_job", 320))
	for i in 80:
		bare.update(0.05)
	near(bare.worker_ring, World.WORKER_RING, 0.05, "without a feed a dozen workers keep the base ring: no families to make room for")


func test_a_substitution_streak_lands_on_a_host_only_with_a_feed() -> void:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	evaluation.primary_worker = "w1"
	var row := Fleet.Substitution.new()
	row.build = "d9"
	row.host = "arm-0"
	equal(SubstitutionLanding.resolve(row, evaluation, world.workers, null, null), {"kind": "worker", "id": "w1"}, "no feed: the streak lands on the worker evaluating")
	equal(SubstitutionLanding.resolve(row, evaluation, world.workers, moons(), BuildLinks.new()), {"kind": "moon", "id": "arm-0"}, "with the feed: on the host whose log saw the copy")


func test_exec_hosts_come_from_the_feeds_topology_only() -> void:
	var world := World.new()
	world.worker_body("0123456789abcdef")
	equal(Topology.parse({}).role_of("0123456789abcdef", world)["role"], "", "no feed: a worker is a worker")
	equal(Fleet.parse(feed()).topology.role_of("0123456789abcdef", world), {"role": Topology.ROLE_EXEC_HOST, "which": "host-1"}, "the feed names the exec host")
	equal(WorkerFacts.of(world, null, "0123456789abcdef")["role"], "", "the card says nothing of a host without a feed")


func test_merge_queue_gates_and_their_ships_are_absent_without_a_feed() -> void:
	var world := World.new()
	var bodies := QueueBodies.new()
	bodies.place([], 0.0)
	equal(bodies.bodies.size(), 0, "no feed: no gate")
	var queued: Fleet = load("res://tests/test_queue_body.gd").fleet()
	bodies.place(queued.queues, 0.0)
	equal(bodies.bodies.size(), 1, "the fixture's queue is a gate")
	var without := kinds(Celestials.entries(world, null, false, []))
	equal([without.count("queue"), without.count("ship")], [0, 0], "no feed: no queue, no ship in the list")
	var with := kinds(Celestials.entries(world, null, false, queued.queues))
	check(with.count("queue") == 1 and with.count("ship") > 0, "with the feed: the queue and its ships")


func test_the_hud_keeps_the_band_and_its_tab_away_without_a_feed() -> void:
	var hud := Hud.new(false, "")
	var band := FleetPanel.new(5.0)
	hud.attach_fleet(band)
	band.visible = false
	hud.fleet_available = false
	check(not hud.fleet_tab_shown(), "no feed: no `b fleet` tab for the hidden band")
	hud.fleet_available = true
	check(hud.fleet_tab_shown(), "with one: the tab stands in for the hidden band")
	band.visible = true
	check(not hud.fleet_tab_shown(), "and goes once the band shows")
	hud.free()

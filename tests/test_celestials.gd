# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func world_with_bodies(builds: int = 3) -> World:
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.apply(Effects.Names.new({"w1": "worker one"}))
	world.apply(Effects.EvaluationChanged.new("e1", "queued", "gobgp.nix"))
	for index in builds:
		world.apply(Effects.BuildChanged.new("b%d" % index, "e1", "building" if index == 1 else "queued"))
	world.apply(Effects.CacheStored.new("c1"))
	world.substituters.streak("cache.nixos.org", "upstream", "hello-2.12", 0.0)
	return world


static func moons_with_hosts() -> FleetMoons:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": [
		{"name": "arm-0", "arch": "aarch64", "state": "allocated", "cpus_alloc": 4, "cpus_total": 16, "jobs": ["7"], "activity": "copying in"},
		{"name": "x86-1", "arch": "x86_64", "state": "idle", "cpus_alloc": 0, "cpus_total": 32, "jobs": []}],
		"jobs": [{"id": "7", "name": "job7", "node": "arm-0", "state": "RUNNING"}]}), 0.0)
	return moons


func kinds(listing: Celestials.Listing) -> Array:
	return listing.rows.map(func(entry: Celestials.Entry) -> String: return entry.kind)


## Every body of the replay log, named or not: its title says the kind once.
func test_a_title_names_the_kind_once_for_every_body() -> void:
	equal(Celestials.title("build", "build 01a2b5bb"), "build 01a2b5bb", "an unnamed build already says build")
	equal(Celestials.title("worker", "worker adbaf9ad"), "worker adbaf9ad")
	equal(Celestials.title("worker", "x86-2"), "worker x86-2")
	equal(Celestials.title("moon", "arm-3"), "slurm node arm-3")
	equal(Celestials.title("evaluation", "evaluation 01a2b651"), "evaluation 01a2b651")
	equal(Celestials.title("evaluation", "gobgp.nix"), "evaluation gobgp.nix")
	equal(Celestials.title("cache", "cache-a"), "binary cache cache-a")
	equal(Celestials.title_of("binary cache", "cache-a"), "binary cache cache-a", "from a body's own label")
	equal(Celestials.title("beacon", "cache.nixos.org"), "substituter cache.nixos.org")
	equal(Celestials.title("sun", Header.TITLE), "server", "the server is the server")
	equal(Celestials.short_name("build", "build 01a2b5bb"), "01a2b5bb")
	equal(Celestials.short_name("worker", "x86-2"), "x86-2")
	equal(Celestials.short_name("worker", "worker one"), "worker one", "a given name stays whole")
	equal(Celestials.short_name("sun", Header.TITLE), Header.TITLE)
	var world := World.new()
	for line in FileAccess.get_file_as_string("res://events/1.log").split("\n", false):
		var event: Variant = EventDecoder.decode(line)
		if event != null:
			for effect in EventParser.parse(event):
				world.apply(effect)
	var seen := {}
	for entry in Celestials.entries(world, moons_with_hosts(), true):
		seen[entry.kind] = true
		var title := Celestials.title(entry.kind, entry.name)
		var label := Celestials.label_of(entry.kind)
		check(not title.to_lower().begins_with("%s %s " % [label, label]), "%s repeats its kind: %s" % [entry.kind, title])
		check(title.to_lower().begins_with(label.to_lower()), "%s starts with its kind: %s" % [entry.kind, title])
	for kind in ["sun", "worker", "moon", "evaluation", "build"]:
		check(seen.has(kind), "the log has a %s" % kind)


func test_describe_finds_one_body_of_every_kind_and_facts_read_it() -> void:
	var world := world_with_bodies()
	var moons := moons_with_hosts()
	equal(Celestials.label_of("moon"), "slurm node")
	equal(Celestials.label_of("beacon"), "substituter")
	equal(Celestials.label_of("odd"), "odd")
	var sun := Celestials.describe(world, moons, "sun", "")
	equal([sun.kind, sun.name], ["sun", Header.TITLE])
	world.title = "proj-a"
	equal(Celestials.describe(world, moons, "sun", "").name, "proj-a", "the server row carries the system's title")
	world.title = Header.TITLE
	equal(Celestials.facts(world, sun), PackedStringArray(["server", "state: server", "1 workers · 1 evaluations · 1 caches"]))
	var worker := Celestials.describe(world, moons, "worker", "w1")
	equal(Celestials.facts(world, worker), PackedStringArray(["worker one", "state: connected", "id: w1"]))
	var moon := Celestials.describe(world, moons, "moon", "arm-0")
	equal(Celestials.facts(world, moon), PackedStringArray(["slurm node arm-0", "state: allocated", "4/16 cpus · 1 jobs · copying in"]))
	equal(Celestials.describe(world, null, "moon", "arm-0"), null, "no fleet: no moon")
	var evaluation := Celestials.describe(world, moons, "evaluation", "e1")
	equal(Celestials.facts(world, evaluation), PackedStringArray(["evaluation gobgp.nix", "state: queued", "3 builds · 1 building · 2 queued", "id: e1"]))
	var cache := Celestials.describe(world, moons, "cache", "c1")
	equal([cache.kind, cache.id], ["cache", "c1"])
	var beacon := Celestials.describe(world, moons, "beacon", "cache.nixos.org")
	var beacon_facts := Celestials.facts(world, beacon)
	equal(beacon_facts.slice(0, 4), PackedStringArray(["substituter cache.nixos.org", Celestials.ROLES["upstream"], "state: upstream cache", "×1 · last hello-2.12"]))
	check(beacon_facts.size() > 3, "a substituter adds its stats")
	var build := Celestials.describe(world, moons, "build", "e1/b1")
	equal(Celestials.facts(world, build), PackedStringArray(["build b1", "state: building", "in gobgp.nix", "id: e1/b1"]))
	equal(Celestials.describe(world, moons, "build", "e1/nope"), null)
	equal(Celestials.describe(world, moons, "worker", "w9"), null)
	equal(Celestials.facts(world, null), PackedStringArray())


func test_lists_every_kind_in_order_and_keeps_builds_out_without_a_query() -> void:
	var listing := Celestials.list(world_with_bodies(), moons_with_hosts(), "")
	equal(kinds(listing), ["sun", "worker", "moon", "moon", "evaluation", "cache", "beacon"])
	equal([listing.builds_total, listing.hidden_builds], [0, 0])
	var sun := listing.rows[0]
	equal([sun.name, sun.state, sun.detail], [Header.TITLE, "server", "1 workers · 1 evaluations · 1 caches"])
	var worker := listing.rows[1]
	equal([worker.id, worker.name, worker.state], ["w1", "worker one", "connected"])
	var moon := listing.rows[2]
	equal([moon.id, moon.name, moon.state, moon.detail], ["arm-0", "arm-0", "allocated", "4/16 cpus · 1 jobs · copying in"])
	equal(listing.rows[3].detail, "0/32 cpus · 0 jobs")
	var evaluation := listing.rows[4]
	equal([evaluation.id, evaluation.name, evaluation.state, evaluation.detail], ["e1", "gobgp.nix", "queued", "3 builds · 1 building · 2 queued"])
	equal([listing.rows[5].id, listing.rows[5].state], ["c1", "cache"])
	var beacon := listing.rows[6]
	equal([beacon.id, beacon.name, beacon.state, beacon.detail], ["cache.nixos.org", "cache.nixos.org", "upstream cache", "×1 · last hello-2.12"])
	equal(Celestials.list(world_with_bodies(), null, "").rows.size(), 5, "no fleet: no moons")


func test_a_query_narrows_the_rows_and_brings_the_builds_in() -> void:
	var world := world_with_bodies()
	var moons := moons_with_hosts()
	var builds := Celestials.list(world, moons, "kind:build")
	equal(kinds(builds), ["build", "build", "build"])
	equal([builds.rows[0].id, builds.rows[0].name, builds.rows[0].state, builds.rows[0].detail], ["e1/b0", "build b0", "queued", "in gobgp.nix"])
	equal(builds.builds_total, 3)
	var building := Celestials.list(world, moons, "building")
	equal(kinds(building), ["evaluation", "build"], "the evaluation's detail names it too")
	equal(building.rows[1].id, "e1/b1")
	equal(kinds(Celestials.list(world, moons, "worker one")), ["worker"])
	equal(kinds(Celestials.list(world, moons, "kind:mo arm")), ["moon"])
	equal(kinds(Celestials.list(world, moons, "nothing-like-this")), [])
	equal(kinds(Celestials.list(world, moons, "  ")), ["sun", "worker", "moon", "moon", "evaluation", "cache", "beacon"], "blank is no query")


func test_the_build_cap_hides_the_rest() -> void:
	var listing := Celestials.list(world_with_bodies(Celestials.BUILD_CAP + 50), null, "kind:build")
	equal([listing.rows.size(), listing.builds_total, listing.hidden_builds], [Celestials.BUILD_CAP, Celestials.BUILD_CAP + 50, 50])


func test_cursor_moves_and_wraps() -> void:
	var model := Celestials.new()
	equal(model.move(-1, 5), 4, "wraps up")
	equal(model.move(1, 5), 0, "wraps down")
	equal(model.move(7, 5), 2)
	equal(model.move(1, 0), 0, "nothing listed")
	model.cursor = 9
	equal(model.clamp_cursor(3), 2)
	equal(model.clamp_cursor(0), 0)


func test_matches_words_and_kind_prefixes() -> void:
	var entry := Celestials.Entry.new()
	entry.kind = "moon"
	entry.name = "arm-0"
	entry.state = "allocated"
	entry.detail = "4/16 cpus"
	check(Celestials.matches(entry, Celestials.words_of("ARM alloc")))
	check(Celestials.matches(entry, Celestials.words_of("kind:m cpus")))
	check(not Celestials.matches(entry, Celestials.words_of("kind:worker")))
	check(not Celestials.matches(entry, Celestials.words_of("arm idle")))
	equal(entry.row(), PackedStringArray(["moon", "arm-0", "allocated", "4/16 cpus"]))


func test_facts_with_the_fleet_name_the_dispatcher_and_its_gate_numbers() -> void:
	var world := world_with_bodies()
	var moons := moons_with_hosts()
	var fleet := Fleet.parse({"nodes": [], "topology": {"dispatchers": {"arm": {"worker": "worker one"}}, "exec_hosts": {"host-x": {"worker": "w2"}}},
		"autoscale": {"slurm": {"known": true, "stale": false, "age_s": 3, "entries": {"arm": {"target": 1, "replicas": 1, "busy": 1, "usable": 1, "min": 0, "max": 2, "paused": false, "last_decision": "arm steady"}}}}})
	var moon := Celestials.facts(world, Celestials.describe(world, moons, "moon", "arm-0"), fleet, moons)
	check("partition: arm" in moon and "dispatcher: worker one" in moon and "target: 1" in moon and "last: arm steady" in moon, "a node names its partition, dispatcher and numbers: %s" % moon)
	var other := Celestials.facts(world, Celestials.describe(world, moons, "moon", "x86-1"), fleet, moons)
	check("dispatcher: none known (orbits the server)" in other and "gate: no numbers for x86" in other, "a partition without a dispatcher says so: %s" % other)
	var worker := Celestials.facts(world, Celestials.describe(world, moons, "worker", "w1"), fleet, moons)
	check("dispatches to: partition arm (1 nodes · 1 busy)" in worker and "max: 2" in worker, "a dispatcher names its partition: %s" % worker)
	world.apply(Effects.WorkerMessage.new("w2", true, "assign_job", 320))
	var host := Celestials.facts(world, Celestials.describe(world, moons, "worker", "w2"), fleet, moons)
	check("exec host: host-x" in host and "gate: %s" % Topology.NO_STATE in host, "an exec host names its gate's gap: %s" % host)
	var plain := Celestials.facts(world, Celestials.describe(world, moons, "worker", "w1"))
	check(not "dispatches to" in "\n".join(plain), "without the fleet, no fleet lines")


## A cache says what it is: the instance's own caches are binary caches (the satellite, and the
## same cache seen as a source through the feed), the rest substituters, each with its role in a
## sentence under its title, wherever the body is named.
func test_caches_are_named_by_their_role_wherever_they_show() -> void:
	var world := World.new()
	world.names["c1"] = "cache-a"
	world.caches["c1"] = Bodies.Cache.new("c1", 0.0)
	world.substituters.streak("cache-a", "cache", "bash-5.3", 1.0)
	world.substituters.streak("cache.nixos.org", "upstream", "zlib-1.3", 2.0)
	var moons := FleetMoons.new()
	var satellite := Celestials.describe(world, moons, "cache", "c1")
	equal([satellite.label, Celestials.title_of(satellite.label, satellite.name)], ["binary cache", "binary cache cache-a"])
	equal(Celestials.facts(world, satellite).slice(0, 3), PackedStringArray(["binary cache cache-a", Celestials.ROLES["cache"], "state: cache"]))
	var own := Celestials.describe(world, moons, "beacon", "cache-a")
	equal([own.kind, own.label, Celestials.title_of(own.label, own.name)], ["beacon", "binary cache", "binary cache cache-a"], "the same cache through the feed keeps the same words")
	equal(Celestials.facts(world, own).slice(0, 3), PackedStringArray(["binary cache cache-a", Celestials.ROLES["cache"], "state: cache of the instance"]))
	var upstream := Celestials.describe(world, moons, "beacon", "cache.nixos.org")
	equal([upstream.label, Celestials.title_of(upstream.label, upstream.name)], ["substituter", "substituter cache.nixos.org"])
	equal(Celestials.facts(world, upstream).slice(0, 3), PackedStringArray(["substituter cache.nixos.org", Celestials.ROLES["upstream"], "state: upstream cache"]))
	var rows := Celestials.list(world, moons, "cache-a").rows
	equal(rows.map(func(entry: Celestials.Entry) -> String: return entry.label), ["binary cache", "binary cache"], "the list's kind column says binary cache for both")
	check(Celestials.list(world, moons, "binary").rows.size() == 2, "and the words find them")
	var desk := ControlDesk.new()
	desk.set_highlight("beacon", "cache-a", "cache-a", PackedStringArray(), "", own.label)
	equal(desk.header_text(), "highlighted: binary cache cache-a")
	desk.set_highlight("beacon", "cache.nixos.org", "cache.nixos.org")
	equal(desk.header_text(), "highlighted: substituter cache.nixos.org", "the kind's label when the body gives none")


func test_a_worker_sharing_its_partition_says_how_many_of_its_nodes_orbit_it() -> void:
	var world := World.new()
	for id in ["w1", "w2"]:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 320))
	world.apply(Effects.Names.new({"w1": "builder-x86-0", "w2": "builder-x86-1"}))
	var nodes := []
	for index in 3:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	var fleet := Fleet.parse({"nodes": nodes})
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	var unplaced := Celestials.facts(world, Celestials.describe(world, moons, "moon", "x86-1"), fleet, moons)
	check("dispatcher: worker builder-x86-0" in unplaced, "before the moons move: the partition's first worker by name (the feed named none, the names stand in): %s" % unplaced)
	moons.set_parents(fleet.topology.parents(world))
	moons.update(0.05, {"w1": Vector3(40, 0, 0), "w2": Vector3(-40, 0, 0)})
	var moon := Celestials.facts(world, Celestials.describe(world, moons, "moon", "x86-1"), fleet, moons)
	check("dispatcher: worker builder-x86-1" in moon, "a node names the worker it orbits: %s" % moon)
	var worker := Celestials.facts(world, Celestials.describe(world, moons, "worker", "w1"), fleet, moons)
	check("dispatches to: partition x86 (3 nodes · 0 busy) · 2 orbit here" in worker, "a worker sharing its partition counts its own: %s" % worker)

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

## Two loops of the scene with seed 0, simulated once for every test here.
static var _run := {}


## Everything a feed answers over `seconds`, in order.
static func outputs(feed: DemoFeed, seconds: float) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	var left := seconds
	while left > 0.0:
		all.append_array(feed.advance(minf(left, 10.0)))
		left -= 10.0
	return all


static func run() -> Dictionary:
	if _run.is_empty():
		var feed := DemoFeed.new(0)
		var first := outputs(feed, DemoFeed.LOOP)
		var after_first := feed.stats.duplicate(true)
		var up := [feed.count(0, DemoFeed.UP), feed.count(1, DemoFeed.UP), feed.count(0, DemoFeed.BOOTING), feed.count(1, DemoFeed.BOOTING)]
		var second := outputs(feed, DemoFeed.LOOP)
		_run = {"feed": feed, "first": first, "second": second, "stats": after_first, "up": up}
	return _run


static func events_of(items: Array[Dictionary], name: String = "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item in items:
		if item["kind"] == DemoFeed.EVENT and (name.is_empty() or item["event"]["event"] == name):
			found.append(item["event"])
	return found


static func documents_of(items: Array[Dictionary]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item in items:
		if item["kind"] == DemoFeed.FLEET:
			found.append(item["document"])
	return found


static func lines_of(items: Array[Dictionary]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item in items:
		if item["kind"] == DemoFeed.LOG:
			found.append_array(item["answer"]["events"])
	return found


func test_the_same_seed_answers_the_same() -> void:
	var a := outputs(DemoFeed.new(7, 1700000000.0, 60), 200.0)
	var b := outputs(DemoFeed.new(7, 1700000000.0, 60), 200.0)
	check(a.size() > 1000, "a scene of %d outputs in 200 s" % a.size())
	equal(JSON.stringify(a).md5_text(), JSON.stringify(b).md5_text(), "two feeds, one seed")


func test_the_steps_taken_do_not_change_the_answers() -> void:
	var whole := DemoFeed.new(3).advance(120.0)
	var feed := DemoFeed.new(3)
	var pieces: Array[Dictionary] = []
	for frame in 7680:
		pieces.append_array(feed.advance(1.0 / 64.0))
	equal(JSON.stringify(pieces).md5_text(), JSON.stringify(whole).md5_text(), "120 s in one step and in frames")


func test_another_seed_is_another_scene() -> void:
	var a := outputs(DemoFeed.new(1), 120.0)
	var b := outputs(DemoFeed.new(2), 120.0)
	check(JSON.stringify(a) != JSON.stringify(b), "seeds 1 and 2 differ")
	check(events_of(a, "evaluation.queued")[0]["content"]["evaluation_id"] != events_of(b, "evaluation.queued")[0]["content"]["evaluation_id"], "their ids differ")


func test_the_scene_loops_with_new_ids() -> void:
	var feed: DemoFeed = run()["feed"]
	equal(feed.loop, 2)
	equal(run()["up"], [DemoFeed.FLOOR, 0, 0, 0], "builders and heavy workers up, and starting, when the loop ends")
	var first := events_of(run()["first"], "evaluation.queued")
	var second := events_of(run()["second"], "evaluation.queued")
	equal(first.size(), DemoFeed.WAVES.size())
	equal(second.size(), first.size())
	var seen := {}
	for event in first + second:
		seen[event["content"]["evaluation_id"]] = true
	equal(seen.size(), first.size() + second.size(), "every evaluation of both loops has its own id")
	for index in first.size():
		equal(second[index]["content"]["task_name"], first[index]["content"]["task_name"], "wave %d's task" % index)
	for name in ["build.completed", "build.substituted", "build.failed", "evaluation.completed", "evaluation.failed", "evaluation.aborted"]:
		equal(events_of(run()["second"], name).size(), events_of(run()["first"], name).size(), name)
	for key in ["waves", "passed", "failed", "aborted", "cut", "retry", "declined", "denied", "budget", "merged", "turned_back", "exec", "shards", "down"]:
		equal(feed.stats[key], 2 * int(run()["stats"][key]), "%s in two loops" % key)
	for key in ["upgrades", "downgrades"]:
		check(int(feed.stats[key]) - int(run()["stats"][key]) >= 2, "%s in the second loop: %d" % [key, int(feed.stats[key]) - int(run()["stats"][key])])


func test_the_fleets_scale_to_their_caps_and_back_to_the_floor() -> void:
	var peak: Array = run()["stats"]["peak"]
	equal([peak[DemoFeed.BUILDERS], peak[DemoFeed.HEAVY]], [6, 4], "the most builders and heavy workers up at once: their caps")
	check(peak[DemoFeed.X86] >= 30 and peak[DemoFeed.ARM] >= 14, "the most x86 and arm nodes up at once: %s" % [peak])
	var most := 0
	var least := 99
	var states := {}
	var activities := {}
	for document in documents_of(run()["first"]):
		most = maxi(most, document["nodes"].size())
		least = mini(least, document["nodes"].size())
		for node in document["nodes"]:
			states[node["state"]] = true
		for job in document["jobs"]:
			activities[job.get("activity_kind", "building" if job["state"] == "running" else "pending")] = true
	check(most >= 44, "%d Slurm nodes at the busiest" % most)
	equal(least, 5, "the partitions' floors at the quietest")
	for state in ["idle", "mixed", "allocated", "drain", "down"]:
		check(states.has(state), "a node %s" % state)
	for activity in ["building", "fetching", "copying", "uploading", "pending"]:
		check(activities.has(activity), "a job %s" % activity)


func test_a_loop_shows_every_feature() -> void:
	var stats: Dictionary = run()["stats"]
	equal(stats["waves"], DemoFeed.WAVES.size())
	equal(stats["passed"] + stats["failed"] + stats["aborted"], stats["waves"], "every evaluation ends by itself: %s" % [stats])
	equal(stats["cut"], 0, "none is cut short by the loop")
	for key in ["passed", "failed", "aborted", "ceiling", "unplaced", "fallback", "declined", "denied", "budget", "substituted", "built", "merged", "turned_back", "exec", "shards", "down"]:
		check(int(stats[key]) >= 1, "%s: %s" % [key, stats[key]])
	check(stats["upgrades"] >= 2 and stats["downgrades"] >= 2, "the plan replaces a type by the other both ways, more than once: %s" % [stats])
	equal(stats["retry"], DemoFeed.HEALER_PER_HOUR, "the healer spends its hour's retries")
	var first: Array[Dictionary] = run()["first"]
	var classes := {}
	var tasks := {}
	for line in lines_of(first):
		classes[line["class"]] = true
		if line["tag"] == "scene" and " queued, " in line["text"]:
			tasks[str(line["text"]).get_slice(":", 0)] = true
	equal(classes.size(), OperatorEvents.CLASSES.size(), "a line of every class: %s" % [classes.keys()])
	equal(tasks.size(), 4, "every task: %s" % [tasks.keys()])
	var causes := {}
	var kinds := {}
	var sources := {}
	var queue_states := {}
	var left := {}
	var solver := {"binds": false, "unplaced": false, "greedy": false, "ahead": false, "release": false, "add": false}
	for document in documents_of(first):
		for action in document["healer"]["actions"]:
			kinds[action["kind"]] = true
			if action["kind"] == "retry":
				causes[action["class"]] = true
			check(float(document["healer"]["now"]) >= float(action["at"]), "an action is not ahead of the feed's clock")
		for row in document["substitutions"]:
			sources[row["source"]] = row["kind"]
		for entry in document["merge_queues"][0]["entries"]:
			queue_states[entry["state"]] = true
		for gone in document["merge_queues"][0]["left"]:
			left[gone["merged"]] = true
		var plan: Dictionary = document["solver"]
		solver["binds"] = solver["binds"] or plan["ceiling_binds"]
		solver["unplaced"] = solver["unplaced"] or not plan["unplaced_work"].is_empty()
		solver["greedy"] = solver["greedy"] or plan["method"] != "exact"
		for node in plan["nodes"]:
			solver["ahead"] = solver["ahead"] or node["ahead"]
			solver["release"] = solver["release"] or node["release"]
		for type in plan["types"]:
			solver["add"] = solver["add"] or type["add"] > 0
		check(Cost.parse(document["cost"]).any(), "the cost view has machines")
	equal(kinds.keys(), ["retry", "denied", "declined", "budget"], "the healer's actions in the order the scene plays them")
	equal(causes.size(), 3, "retries for three causes: %s" % [causes.keys()])
	equal(sources, {DemoFeed.UPSTREAM: "upstream", DemoFeed.COMMUNITY: "upstream", DemoFeed.PROJECT: "cache"})
	for state in ["QUEUED", "AWAITING_CHECKS"]:
		check(queue_states.has(state), "a pull request %s" % state)
	equal(left.size(), 2, "pull requests merged and turned back")
	for key in solver:
		check(solver[key], "a plan with %s" % key)
	var names := {}
	for event in events_of(first):
		names[event["event"]] = true
	for name in ["worker.connected", "worker.disconnected", "worker.job_dispatched", "evaluation.queued", "evaluation.started", "evaluation.evaluating", "evaluation.building",
			"evaluation.waiting", "evaluation.completed", "evaluation.failed", "evaluation.aborted", "evaluation.progress", "build.status_changed", "build.substituted", "build.failed",
			"build.completed", "cache.nar.signed", "graph.recorded", "vm.state", "exec_job.queued", "exec_job.started", "exec_job.phase", "exec_job.completed",
			"proto.client.eval_shards_planned", "proto.server.eval_shard_reply", "proto.client.log_chunk", "proto.client.upload_chunk", "proto.client.nar_push", "proto.server.assign_job"]:
		check(names.has(name), "an event %s" % name)
	var build_states := {}
	for event in events_of(first):
		if str(event["event"]).begins_with("build."):
			build_states[EventParser.lookup(EventParser.BUILD_STATES, event["content"]["status"], "")] = true
	for state in ["queued", "building", "completed", "failed", "dependency_failed", "substituted", "retrying", "timeout"]:
		check(build_states.has(state), "a build %s" % state)


func test_a_faulty_step_fails_once_is_retried_and_passes() -> void:
	var first: Array[Dictionary] = run()["first"]
	var build: String = events_of(first, "build.failed")[0]["content"]["build_id"]
	var states := []
	for event in events_of(first):
		if str(event["event"]).begins_with("build.") and event["content"].get("build_id") == build:
			states.append(EventParser.lookup(EventParser.BUILD_STATES, event["content"]["status"], ""))
	equal(states, ["queued", "building", "failed", "retrying", "queued", "building", "completed"])


## The view's model fed as the console feeds it: the events and effects into a World, the fleet
## feed's rows after them.
func test_a_world_fed_by_the_source_fills_and_empties_again() -> void:
	var world := World.new()
	world.offline_visible = DemoFeed.OFFLINE_VISIBLE
	world.stream_opened()
	var source := DemoSource.new(0, 1.0)
	var moons := FleetMoons.new()
	var fleets: Array[Fleet] = []
	source.event_received.connect(func(event: Dictionary) -> void:
		for effect in EventParser.parse(event):
			world.apply(effect))
	source.effects_ready.connect(func(effects: Array) -> void:
		for effect in effects:
			world.apply(effect))
	source.fleet_ready.connect(func(fleet: Fleet) -> void:
		fleets.append(fleet)
		moons.set_parents(fleet.topology.parents(world))
		moons.observe(fleet, 0.0)
		world.observe_substitutions(fleet.substitutions, fleet.substitution_sources)
		world.observe_cached(fleet.cached)
		world.observe_evaluations(fleet.evaluations))
	var most := {"workers": 0, "evaluations": 0, "moons": 0, "vms": 0, "shards": 0, "comets": 0}
	var named := false
	for step in int(DemoFeed.LOOP / 0.25):
		source.step(0.25)
		world.update(0.25)
		moons.update(0.25, {})
		most["workers"] = maxi(most["workers"], world.workers.values().filter(func(worker: Bodies.Worker) -> bool: return worker.connected).size())
		most["evaluations"] = maxi(most["evaluations"], world.evaluations.size())
		most["moons"] = maxi(most["moons"], moons.moons.size())
		most["vms"] = maxi(most["vms"], world.vms.size())
		most["comets"] = maxi(most["comets"], world.comets_live)
		for evaluation in world.evaluations.values():
			most["shards"] = maxi(most["shards"], evaluation.shards.size())
		named = named or world.names.values().has("heavy-3")
	check(most["workers"] >= 17, "%d workers connected at the busiest" % most["workers"])
	check(most["evaluations"] >= 4, "%d evaluations in sight at once" % most["evaluations"])
	check(most["moons"] >= 44, "%d Slurm nodes as moons at once" % most["moons"])
	check(most["vms"] >= DemoFeed.GUESTS, "%d guests on the exec worker" % most["vms"])
	check(most["shards"] >= 2, "an evaluation read in %d shards" % most["shards"])
	check(most["comets"] >= 40, "%d comets in flight at the busiest" % most["comets"])
	check(named, "the workers carry their names")
	check(world.workers.values().any(func(worker: Bodies.Worker) -> bool: return worker.is_proxy_worker), "a proxy")
	check(world.workers.values().any(func(worker: Bodies.Worker) -> bool: return worker.proxy_worker_id != ""), "a worker behind it")
	equal(world.substituters.entries.size(), 3, "the caches substituted from")
	equal(world.caches.size(), 2, "the instance's caches")
	check(world.headlines.size() > 100, "headlines: %d" % world.headlines.size())
	check(world.messages.size() > 100, "traffic lines: %d" % world.messages.size())
	equal(world.workers.values().filter(func(worker: Bodies.Worker) -> bool: return worker.connected).size(), DemoFeed.FIXED.size() + DemoFeed.FLOOR, "connected workers at the loop's end")
	equal(world.evaluations.values().filter(func(evaluation: Bodies.Evaluation) -> bool: return not evaluation.finished).size(), 0, "nothing left in flight")
	equal(moons.moons.values().filter(func(moon: FleetMoons.Moon) -> bool: return not moon.gone).size(), 5, "the Slurm nodes have drained to their floors")
	check(not fleets.is_empty() and fleets.back().received > 0.0, "a fleet document has its time of arrival")
	check(not fleets.back().topology.parents(world).is_empty(), "the partitions have their dispatchers")
	source.free()


func test_a_render_runs_only_on_a_heavy_worker_and_no_machine_is_overbooked() -> void:
	var feed := DemoFeed.new(0)
	var seen := 0
	for second in int(DemoFeed.LOOP):
		feed.advance(1.0)
		for evaluation in feed.evaluations:
			for step in evaluation.steps:
				if step.state == DemoFeed.RUNNING and step.pool == DemoFeed.HEAVY:
					seen += 1
					equal(step.machine.pool, DemoFeed.HEAVY, "%s runs on %s" % [step.name, step.machine.name])
		for machine in feed.machines:
			check(machine.used <= machine.cores and machine.used >= 0, "%s holds %d of %d cores" % [machine.name, machine.used, machine.cores])
	check(seen > 50, "renders seen running: %d" % seen)


func test_every_answer_reads_as_the_live_sources_do() -> void:
	var first: Array[Dictionary] = run()["first"]
	var effects := 0
	for event in events_of(first):
		var parsed := EventParser.parse(event)
		check(not parsed.is_empty(), "%s parses" % event["event"])
		effects += parsed.size()
	check(effects > 5000, "effects of a loop: %d" % effects)
	var solves := {}
	var sources := {}
	for document in documents_of(first):
		check(Fleet.is_feed(document), "a fleet feed document")
		var fleet := Fleet.parse(document)
		equal([fleet.project, fleet.solver.known, fleet.healer.known, fleet.error], [DemoFeed.PROJECT, true, true, ""])
		equal(fleet.hosts.size(), document["nodes"].size())
		solves[fleet.solver.planned_at] = true
		for row in fleet.substitutions:
			sources[row.source] = row.kind
		for job in fleet.running_jobs():
			check(not job.evaluations.is_empty(), "a running job names its evaluation")
	check(solves.size() > 60, "plans in a loop: %d" % solves.size())
	check(sources.has(DemoFeed.UPSTREAM), "the public cache is a source")
	var stream := OperatorEvents.new()
	for item in first:
		if item["kind"] == DemoFeed.LOG:
			stream.ingest(item["answer"])
	equal(stream.cursor, lines_of(first).size())
	for line in lines_of(first):
		check(line["class"] in OperatorEvents.CLASSES, "class %s" % line["class"])


func test_the_demo_asks_nothing_of_anyone() -> void:
	var source := DemoSource.new(0, 4.0)
	source.step(5.0)
	equal(source.get_child_count(), 0, "no request, timer or socket under the source")
	source.free()
	for path in ["res://src/model/demo_feed.gd", "res://src/ingest/demo_source.gd"]:
		var text := FileAccess.get_file_as_string(path)
		check(not text.is_empty(), "%s is read" % path)
		for word in ["HTTPRequest", "HTTPClient", "WebSocketPeer", "StreamPeer", "PacketPeer", "TCPServer", "UDPServer", "FileAccess", "DirAccess", "OS.execute", "OS.create_process", "OS.shell_open"]:
			check(not text.contains(word), "%s does not use %s" % [path, word])


## A console as far as opening a source needs it.
func console() -> Node3D:
	var main: Node3D = load("res://src/main.gd").new()
	main.rig = CameraRig.new()
	main.hud = Hud.new(false, "")
	main.systems.append(StarSystem.new())
	return main


func test_the_console_opens_the_demo_without_a_source_that_asks() -> void:
	var options := Cli.parse(["--demo", "--demo-seed", "5", "--demo-speed", "2"])
	equal(options.error, "")
	var main := console()
	var star: StarSystem = main.systems[0]
	main._open_demo(options, star)
	check(star.demo != null and star.demo.get_parent() == star, "the demo source is the system's")
	equal([star.demo.feed.scene_seed, star.demo.speed], [5, 2.0])
	for source in [star.metrics, star.directory, star.details, star.stream, star.fleet_poll, star.control_poll, star.events_poll, star.file_source]:
		check(source == null, "no live source beside the demo")
	equal([star.feed.shown(), star.log_tail.base, star.log_stream.base, star.world.offline_visible], [true, "", "", DemoFeed.OFFLINE_VISIBLE])
	check(star.fleet_moons != null and main.fleet_panel != null, "the fleet layers are up")
	for found in star.find_children("*", "HTTPRequest", true, false) + main.hud.find_children("*", "HTTPRequest", true, false):
		check(false, "a request node: %s" % found)
	for emitted in [star.demo.event_received, star.demo.effects_ready, star.demo.fleet_ready, star.demo.events_ready]:
		equal(emitted.get_connections().size(), 1, "%s is wired" % emitted.get_name())
	star.free()
	main.hud.free()
	main.rig.free()
	main.free()


func test_demo_flags() -> void:
	var plain := Cli.parse(["--demo"])
	equal([plain.error, plain.demo, plain.demo_seed, plain.demo_speed], ["", true, 0, 1.0])
	equal([plain.url, plain.fleet_url, plain.control_url, plain.events_url, plain.file], ["", "", "", "", ""], "nothing to connect to")
	var tuned := Cli.parse(["--demo", "--demo-seed", "42", "--demo-speed", "2.5", "--view-only", "--calm", "--size", "1600x1000", "--flat"])
	equal([tuned.error, tuned.demo_seed, tuned.demo_speed, tuned.view_only, tuned.screen_fx, tuned.flat], ["", 42, 2.5, true, 0.0, true])
	equal(Cli.parse(["--demo", "--screen-fx", "0.2"]).screen_fx, 0.2)
	equal(Cli.parse(["--demo", "--demo-seed", "-3"]).demo_seed, -3)
	equal(Cli.parse(["--file", "x"]).demo, false, "off by default")
	for refused in [["--demo", "--file", "x"], ["--demo", "--url", "http://h"], ["--demo", "--fleet-url", "http://h/fleet"], ["--demo", "--control-url", "http://h"],
			["--demo", "--events-url", "http://h/events"], ["--demo", "--hide-private-names"], ["--demo", "--demo-seed", "x"], ["--demo", "--demo-seed", "1.5"],
			["--demo", "--demo-speed", "0"], ["--demo", "--demo-speed", "fast"], ["--demo", "--demo-seed"]]:
		check(Cli.parse(PackedStringArray(refused)).error != "", " ".join(refused))
	check(Cli.parse([]).error.contains("--demo"), "the usage names it")
	check(Cli.USAGE.contains("--demo"), "the usage line names it")


func test_a_released_worker_leaves_after_the_worlds_own_wait() -> void:
	var world := World.new()
	world.offline_visible = 20.0
	world.apply(Effects.WorkerLink.new("w1", true))
	world.apply(Effects.WorkerLink.new("w1", false))
	for step in 19:
		world.update(1.0)
	check(world.workers.has("w1"), "in sight for 19 s")
	for step in 3:
		world.update(1.0)
	check(not world.workers.has("w1"), "gone after 20 s")
	equal(World.new().offline_visible, World.OFFLINE_VISIBLE_SECONDS, "five minutes unless said otherwise")


func test_the_plan_sizes_the_slurm_partitions_as_pools_of_hosts() -> void:
	var stats: Dictionary = run()["stats"]
	check(stats["pool_adds"] >= 3 and stats["pool_releases"] >= 3, "plans that grow a partition and plans that shrink one: %s" % [stats])
	var marked := 0
	var ghosts := 0
	var stepped := {}
	for document in documents_of(run()["first"]):
		var fleet := Fleet.parse(document)
		equal(fleet.solver.pools.size(), 3, "the workers and a pool per partition")
		check(not fleet.solver.pools[0].of_hosts(), "the first is the plan's own nodes")
		var pools := fleet.solver.host_pools()
		equal(pools.size(), 2)
		var held := 0
		for pool in pools:
			check(pool.acting, "the server sets the partition's autoscaler by the plan")
			check(pool.add == 0 or pool.release == 0, "a pool grows or shrinks, never both")
			check(pool.nodes_planned >= 2 and pool.nodes_planned <= 36, "within the floor and the cap: %d" % pool.nodes_planned)
			check(pool.release <= DemoFeed.STOPS and pool.add <= 9, "a few nodes a plan, so few marks at once: +%d -%d" % [pool.add, pool.release])
			check(Solver.released_hosts(pool, fleet.hosts).size() <= pool.release)
			stepped[pool.resize()] = true
			for host in fleet.hosts:
				held += 1 if pool.holds(host.arch) else 0
		equal(held, fleet.hosts.size(), "every node of the fleet is a host of one pool")
		var show := SolverShow.new()
		show.observe(fleet.solver, 0.0, fleet.hosts)
		equal(show.host_marks.size(), fleet.hosts.size(), "so the planner's lattice and its reticle take in every Slurm node")
		for mark in show.host_marks.values():
			marked += 1 if mark.wants_release else 0
		ghosts += show.host_ghosts.size()
	check(marked > 0, "hosts a release would take, over a loop: %d" % marked)
	check(ghosts > 0, "nodes a pool adds, over a loop: %d" % ghosts)
	check(stepped.has(0) and stepped.size() >= 3, "pools kept, stepped up and stepped down: %s" % [stepped.keys()])

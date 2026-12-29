# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [
		{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "mixed", "cpus_alloc": 2, "cpus_total": 16, "jobs": ["15"], "disk_pct": 81},
		{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 16},
		{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "drain"}],
		"autoscale": {"slurm": {"known": true, "stale": false, "entries": {"x86": {"target": 4, "replicas": 3, "busy": 1, "usable": 3, "pending_jobs": 2, "pending_cpus": 8, "min": 1, "max": 6, "hold_until": 0, "paused": false}}}}})


func test_host_facts_are_numbers_for_the_card() -> void:
	var facts := HostFacts.of(World.new(), fleet(), null, "x86-0")
	equal([facts["name"], facts["state"], facts["partition"], facts["cpus_alloc"], facts["cpus_total"], facts["jobs"], facts["disk_pct"]], ["x86-0", "mixed", "x86", 2, 16, 1, 81])
	equal([facts["pool"], facts["own"]], [["mixed", "idle"], 0], "the partition's hosts by state, this one first")
	equal(int(facts["gate"]["target"]), 4)
	equal(int(facts["gate"]["pending_jobs"]), 2)
	equal(HostFacts.of(World.new(), fleet(), null, "x86-1")["own"], 1)
	equal(HostFacts.of(World.new(), fleet(), null, "nope"), {}, "an unknown host has no card")
	equal(HostFacts.of(World.new(), null, null, "x86-0"), {}, "no fleet, no card")


func test_the_card_counts_its_rows() -> void:
	var facts := HostFacts.of(World.new(), fleet(), null, "x86-0")
	equal(FactCard.rows_of(HostFacts.card(facts)), 4 + 1 + 2, "caption, cpu, jobs, pool, disk, slots, queue")
	var with_pod := HostFacts.card(facts, {"at": "3:01PM", "ok": true, "lines": ["pod ok", "nix-daemon up"]})
	equal(FactCard.rows_of(with_pod), 8, "the inspect adds a row")
	equal([with_pod["rows"][-1]["label"], with_pod["rows"][-1]["text"], with_pod["tooltip"]], ["pod", "3:01PM · pod ok", "pod ok\nnix-daemon up"], "a dot with the first line; every line in the tooltip")
	equal(with_pod["rows"][0]["kind"], "bar")
	equal(with_pod["rows"][3]["items"][0]["outline"], true, "this host outlined among its pool")
	equal(with_pod["rows"][4]["tick"], 4, "the target tick after four slots")
	var arm := HostFacts.of(World.new(), fleet(), null, "arm-0")
	equal(FactCard.rows_of(HostFacts.card(arm)), 4, "no disk, no gate numbers: the four rows")
	equal(FactCard.rows_of(HostFacts.card({})), 0)
	equal(CardRows.flags_of({"hold_until": 0, "paused": false}), [], "no badge without a hold or a pause")
	equal(CardRows.flags_of({"paused": true}), ["PAUSED"])
	check(CardRows.flags_of({"hold_until": 1800000000.0})[0].begins_with("HOLD until "), "a hold names its end")


func test_the_panel_draws_the_card_in_place_of_the_fact_lines() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n1", "n1", PackedStringArray(["slurm node n1", "state: idle"]))
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.facts_label.visible and panel_.highlight_label.visible, "no numbers: the lines")
	panel_.show_card("moon", {"name": "n1", "state": "idle", "partition": "p", "cpus_alloc": 0, "cpus_total": 8, "jobs": 0, "disk_pct": -1, "pool": ["idle", "allocated"], "own": 0, "gate": {}, "gate_status": "", "activity": "", "building": []})
	panel_.refresh(100.0)
	check(panel_.card.visible, "the card")
	check(not panel_.facts_label.visible and not panel_.highlight_label.visible and not panel_._jobs_title.visible, "the lines give way")
	check(not panel_._group_lines[0].visible, "the fleet group's lines too; its buttons stay")
	equal(panel_.button_captions().size(), 6)
	equal(panel_.card.card["caption"]["badge"], "SELECTED", "the server holds n1 selected: the caption says so")
	near(panel_.card.custom_minimum_size.y, 4 * FactCard.ROW + 2.0, 0.01)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.highlight_label.visible, "another node without numbers: the lines again")
	panel_.desk.set_highlight("evaluation", "e1", "gobgp.nix", PackedStringArray(["evaluation: gobgp.nix"]))
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.facts_label.visible, "an evaluation keeps its lines")
	panel_.tab.free()
	panel_.free()


func test_the_card_names_the_worker_the_host_orbits() -> void:
	var world := World.new()
	for id in ["w1", "w2"]:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 320))
	world.apply(Effects.Names.new({"w1": "builder-x86-0", "w2": "builder-x86-1"}))
	var nodes := []
	for index in 3:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	var snapshot := Fleet.parse({"nodes": nodes, "topology": {"dispatchers": {"x86": {"worker": "^builder-x86-"}}}})
	var moons := FleetMoons.new()
	moons.observe(snapshot, 0.0)
	moons.set_parents(snapshot.topology.parents(world))
	moons.update(0.05, {"w1": Vector3(40, 0, 0), "w2": Vector3(-40, 0, 0)})
	equal(HostFacts.of(world, snapshot, moons, "x86-1")["dispatcher"], "builder-x86-1")
	equal(HostFacts.of(world, snapshot, moons, "x86-2")["dispatcher"], "builder-x86-0")
	equal(HostFacts.of(world, snapshot, null, "x86-1")["dispatcher"], "builder-x86-0", "without the moons: the partition's first worker")
	check(str(HostFacts.card(HostFacts.of(world, snapshot, moons, "x86-1"))["caption"]["text"]).ends_with("via builder-x86-1"))
	equal(HostFacts.of(World.new(), snapshot, moons, "x86-1")["dispatcher"], "", "no worker body: none named")


func test_the_card_tiles_the_evaluations_the_node_builds_for() -> void:
	var world := World.new()
	world.apply(Effects.Names.new({"e1": "pr-7", "e2": "pr-8"}))
	world._evaluation("e1").phase = "building"
	world._evaluation("e2").phase = "building"
	var snapshot := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "mixed", "cpus_alloc": 2, "cpus_total": 16, "jobs": ["15"]}],
		"jobs": [{"id": "15", "name": "Nix Build - a.drv", "state": "running", "node": "x86-0", "evaluations": [
			{"id": "e1", "build": "b1", "name": "hello-1.0"}, {"id": "e2", "build": "b1", "name": "hello-1.0", "shared": true}, {"id": "e3", "build": "b2", "name": "gone-1.0"}]}]})
	var links := BuildLinks.new()
	links.observe(snapshot, world.evaluations, 0.0)
	var facts := HostFacts.of(world, snapshot, null, "x86-0", links)
	equal(facts["evaluations"].map(func(entry: Dictionary) -> String: return entry["name"]), ["pr-7", "pr-8"], "the evaluations the view has bodies for, by id")
	equal(facts["evaluations"].map(func(entry: Dictionary) -> bool: return entry["shared"]), [false, true])
	equal(facts["evaluations"][0]["color"], Palette.state("building"))
	equal(facts["evaluations"][1]["tip"], PackedStringArray(["pr-8 · building · shared build", "builds: hello-1.0"]))
	var card := HostFacts.card(facts)
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels.slice(0, 3), ["cpu", "jobs", "evals"], "the evaluations' tiles after the jobs")
	equal([card["rows"][2]["kind"], card["rows"][2]["value"], card["rows"][2]["items"][0]["outline"], card["rows"][2]["items"][1]["outline"]], ["tiles", "2", true, false])
	equal(HostFacts.of(world, snapshot, null, "x86-0")["evaluations"], [], "no links: none")
	check(not HostFacts.card(HostFacts.of(world, snapshot, null, "x86-0"))["rows"].any(func(row: Dictionary) -> bool: return row["label"] == "evals"))

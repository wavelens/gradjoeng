# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const SNAPSHOT := {
	"topology": {
		"dispatchers": {"pool-a": {"worker": "^builder-a-"}, "pool-b": {"worker": "0123456789abcdef"}},
		"exec_hosts": {"host-a": {"worker": "fedcba98"}}},
	"autoscale": {
		"slurm": {"known": true, "stale": false, "age_s": 12.0, "error": "", "entries": {
			"pool-a": {"target": 3, "replicas": 3, "busy": 1, "usable": 3, "pending_jobs": 0, "pending_cpus": 0, "need": 1, "min": 0, "max": 12, "hold_target": null, "hold_until": 0, "paused": true, "last_decision": "pool-a paused by override"},
			"gate": {"heartbeat": 1, "pid": 2}}},
		"exec": {"known": false, "stale": false, "age_s": -1, "error": "no state file yet", "entries": {}}}}


static func world_with_workers() -> World:
	var world := World.new()
	for id in ["aaaa1111", "0123456789abcdef", "fedcba9876543210"]:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 320))
	world.apply(Effects.Names.new({"aaaa1111": "builder-a-0", "0123456789abcdef": "builder-b-0", "fedcba9876543210": "exec-host-a"}))
	return world


func test_the_fleet_snapshot_carries_the_dispatchers_exec_hosts_and_gate_numbers() -> void:
	var topology := Fleet.parse(SNAPSHOT).topology
	check(topology.known())
	equal(topology.dispatchers, {"pool-a": "^builder-a-", "pool-b": "0123456789abcdef"})
	equal(topology.exec_hosts, {"host-a": "fedcba98"})
	equal(topology.autoscale["slurm"]["known"], true)
	equal(topology.autoscale["slurm"]["entries"].keys(), ["pool-a", "gate"])
	equal(topology.autoscale["exec"]["error"], "no state file yet")
	var bare := Fleet.parse({"nodes": []}).topology
	check(not bare.known(), "a feed without topology names none")
	equal(bare.status("slurm"), Topology.NO_STATE)
	equal(bare.numbers("slurm", "pool-a"), {})
	equal(Topology.parse({"topology": {"dispatchers": {"p": "plain-ref"}}}).dispatchers, {"p": "plain-ref"}, "a bare string is a reference too")


func test_a_reference_names_a_worker_by_id_prefix_name_or_pattern() -> void:
	var topology := Topology.new()
	check(topology.matches("0123456789abcdef", "0123456789abcdef", ""), "the id")
	check(topology.matches("01234567", "0123456789abcdef", ""), "8 characters of the id")
	check(not topology.matches("0123456", "0123456789abcdef", ""), "7 are too few")
	check(topology.matches("Builder-A-0", "x", "builder-a-0"), "the name, case aside")
	check(topology.matches("^BUILDER-A-", "x", "builder-a-0"), "a pattern on the name, case aside")
	check(not topology.matches("^builder-a-", "x", "builder-b-0"))
	check(not topology.matches("", "x", "builder-a-0"), "an empty reference matches nothing")
	check(not topology.matches("^b", "", ""), "no name, no pattern match")


func test_dispatchers_resolve_to_every_worker_of_the_view_they_name() -> void:
	var topology := Topology.parse(SNAPSHOT)
	var world := world_with_workers()
	equal(topology.parents(world), {"pool-a": ["aaaa1111"], "pool-b": ["0123456789abcdef"]})
	equal(topology.role_of("aaaa1111", world), {"role": "dispatcher", "which": "pool-a"})
	equal(topology.role_of("0123456789abcdef", world), {"role": "dispatcher", "which": "pool-b"})
	equal(topology.role_of("fedcba9876543210", world), {"role": "exec_host", "which": "host-a"})
	equal(topology.role_of("nobody", world), {"role": "", "which": ""})
	world.apply(Effects.WorkerMessage.new("bbbb2222", true, "assign_job", 320))
	world.apply(Effects.WorkerMessage.new("cccc3333", true, "assign_job", 320))
	world.apply(Effects.Names.new({"bbbb2222": "builder-a-10", "cccc3333": "builder-a-2"}))
	equal(topology.resolve_all("^builder-a-", world), ["aaaa1111", "cccc3333", "bbbb2222"], "three workers match: all dispatch, in the natural order of their names")
	equal(topology.resolve("^builder-a-", world), "aaaa1111", "the first by name")
	equal(topology.parents(world), {"pool-a": ["aaaa1111", "cccc3333", "bbbb2222"], "pool-b": ["0123456789abcdef"]})
	equal(topology.role_of("bbbb2222", world), {"role": "dispatcher", "which": "pool-a"}, "every one of them is a dispatcher")
	equal(topology.resolve_all("^nobody", world), [], "no match: none")
	equal(topology.resolve("^nobody", world), "")


func test_a_worker_named_for_the_pool_stands_in_when_the_feed_names_no_dispatcher() -> void:
	var world := World.new()
	for id in ["w-x0", "w-x1", "w-a0", "w-e0", "w-p0"]:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 320))
	world.apply(Effects.Names.new({"w-x0": "builder-x86-0", "w-x1": "builder-x86-1", "w-a0": "builder-aarch64-0", "w-e0": "exec-host-x86-0", "w-p0": "plain-worker"}))
	check(Topology.carries("builder-x86-1", "x86"), "a word of the name")
	check(Topology.carries("builder-aarch64-0", "arm"), "aarch64 counts as arm")
	check(Topology.carries("Builder_ARM64.2", "arm"), "words split on - _ . / : and space, case aside")
	check(Topology.carries("builder:amd64/3", "x86_64"), "the label reads through the pool labels too")
	check(not Topology.carries("builder-x86-1", "arm"))
	check(not Topology.carries("x86worker", "x86"), "a word, not a substring")
	check(not Topology.carries("", "x86") and not Topology.carries("x86-0", ""))
	var nodes := [{"name": "x86-0", "arch": "x86_64", "partition": "x86"}, {"name": "arm-0", "arch": "aarch64", "partition": "arm"}, {"name": "gpu-0", "arch": "x86_64", "partition": "gpu"}]
	var old := Fleet.parse({"nodes": nodes})
	equal(old.topology.labels, ["x86", "arm", "gpu"], "the partitions in order of first sight, then the pools not among them")
	equal(Fleet.parse({"nodes": [{"name": "n", "arch": "aarch64"}]}).topology.labels, ["arm"], "a node without a partition: its pool")
	check(not old.topology.known(), "an older feed names no topology")
	equal(old.topology.parents(world), {"x86": ["w-x0", "w-x1"], "arm": ["w-a0"]}, "the workers named for the labels stand in (never one named exec); the gpu partition has none")
	equal(old.topology.role_of("w-x1", world), {"role": "dispatcher", "which": "x86"})
	equal(old.topology.role_of("w-a0", world), {"role": "dispatcher", "which": "arm"})
	equal(old.topology.role_of("w-e0", world), {"role": "", "which": ""})
	equal(old.topology.role_of("w-p0", world), {"role": "", "which": ""})
	var mixed := Fleet.parse({"nodes": nodes, "topology": {"dispatchers": {"x86": {"worker": "^builder-x86-0$"}}, "exec_hosts": {"host-e": {"worker": "exec-host-x86-0"}}}})
	equal(mixed.topology.parents(world), {"x86": ["w-x0"], "arm": ["w-a0"]}, "the feed's word is final for the labels it names; the rest still stand in")
	equal(mixed.topology.role_of("w-x1", world), {"role": "", "which": ""}, "a worker the feed's word leaves out is no dispatcher")
	equal(mixed.topology.role_of("w-e0", world), {"role": "exec_host", "which": "host-e"})
	var absent := Fleet.parse({"nodes": nodes, "topology": {"dispatchers": {"x86": {"worker": "^nobody-"}}}})
	equal(absent.topology.parents(world), {"arm": ["w-a0"]}, "a named dispatcher the view has no body for: the partition keeps its pool ring, nobody stands in")
	equal(Fleet.parse({"nodes": nodes}).topology.parents(World.new()), {}, "no workers, no parents")


func test_gate_numbers_become_facts_lines_and_their_status_says_why_they_are_missing() -> void:
	var topology := Topology.parse(SNAPSHOT)
	equal(topology.numbers("slurm", "pool-a")["target"], 3)
	equal(topology.numbers("slurm", "gate"), {}, "the gate's heartbeat is not a partition")
	equal(topology.numbers("exec", "host-a"), {})
	equal(topology.status("slurm"), "")
	equal(topology.status("exec"), "no state file yet")
	var lines := Topology.lines("slurm", topology.numbers("slurm", "pool-a"))
	equal(lines[0], "target: 3")
	check("paused: yes" in lines, "a flag reads yes/no: %s" % lines)
	check("hold until: -" in lines, "a zero time reads -")
	check(not lines.has("hold target: <null>"), "a null is skipped: %s" % lines)
	equal(lines[lines.size() - 1], "last: pool-a paused by override")
	var stale := Topology.parse({"autoscale": {"slurm": {"known": true, "stale": true, "age_s": 300, "entries": {}}}})
	equal(stale.status("slurm"), "stale: 5m old")
	var clock := Topology.value_text("hold_until", 1798360234)
	check(clock.length() >= 6 and (clock.ends_with("AM") or clock.ends_with("PM")) and ":" in clock, "a time reads as the clock: " + clock)
	equal(Topology.value_text("want", "auto"), "auto")
	equal(Topology.value_text("busy", 2.0), "2")
	equal(Topology.lines("exec", {"state": "running", "work": 57, "open_attempts": 2, "idle_since": null, "want": "auto", "hold_until": 0}), PackedStringArray(["state: running", "work: 57", "open attempts: 2", "want: auto", "hold until: -"]))


func test_the_fleet_snapshot_carries_the_scaling_objects_behind_each_partition() -> void:
	var topology := Fleet.parse({"scaling": {"known": true, "error": "", "polled_at": "2026-01-01T00:00:00Z", "entries": {
		"pool-a": {"driver": "keda", "replicas": 3, "ready": 3, "nodes": 3, "busy": 1, "target": 4, "min": 0, "max": 12, "paused": false, "instance_type": "m7i.2xlarge"},
		"junk": "no"}}}).topology
	equal(topology.scaling["known"], true)
	equal(topology.scaling_of("pool-a")["driver"], "keda")
	equal(topology.scaling_of("pool-b"), {}, "a partition without scaling objects")
	equal(topology.scaling_of("junk"), {}, "a malformed entry is dropped")
	equal(Fleet.parse({"nodes": []}).topology.scaling_of("pool-a"), {}, "a feed without scaling")

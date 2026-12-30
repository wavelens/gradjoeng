# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func snapshot() -> Dictionary:
	return {
		"polled_at": "2026-01-01T00:00:00Z",
		"label": "lab",
		"error": "",
		"nodes": [
			{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 16, "jobs": []},
			{"name": "arm-10", "arch": "aarch64", "partition": "arm", "state": "allocated", "cpus_alloc": 4, "cpus_total": 4, "jobs": ["7"]},
			{"name": "arm-2", "arch": "aarch64", "partition": "arm", "state": "DRAINING*", "cpus_alloc": 2, "cpus_total": 4, "jobs": []},
			{"name": "", "state": "idle"},
			"junk",
		],
		"jobs": [
			{"id": "7", "name": "Nix Build - abcdefghijklmnopqrstuvwxyz012345-example-1.drv", "partition": "arm", "node": "arm-10", "state": "RUNNING", "elapsed_s": 3725, "user": "ci"},
			{"id": "8", "name": "other", "node": "arm-2", "state": "running", "elapsed_s": 5},
			{"id": "9", "name": "later", "node": "", "state": "pending", "elapsed_s": 0},
			{"id": "", "name": "no id"},
		],
		"substitutions": [
			{"build": "d9", "derivation": "x9", "name": "hello-2.12", "at": "2026-01-01T00:00:00Z", "source": "cache.nixos.org", "kind": "UPSTREAM", "via": "our cache", "cache_id": "", "host": "x86-3", "job": "4711", "system": "x86_64-linux"},
			{"build": "d8", "derivation": "x8", "name": "zlib-1.3", "at": "2026-01-01T00:00:00Z", "source": "our cache", "kind": "cache", "via": "", "cache_id": "c1"},
			{"build": "", "name": "no build"},
			"junk",
		],
		"substitution_sources": [{"source": "cache.nixos.org", "kind": "upstream", "count": 3}, {"source": "our cache", "kind": "cache", "count": 1}, {"kind": "unknown"}],
	}


func ids(jobs: Array) -> Array:
	return jobs.map(func(job: Fleet.Job) -> String: return job.id)


func test_parse_keeps_named_hosts_in_natural_order() -> void:
	var fleet := Fleet.parse(snapshot())
	equal(fleet.hosts.map(func(host: Fleet.Host) -> String: return host.name), ["arm-2", "arm-10", "x86-1"])
	equal([fleet.polled_at, fleet.label, fleet.jobs.size()], ["2026-01-01T00:00:00Z", "lab", 3])
	equal(fleet.project, "lab", "without a project the feed's label names the system")
	equal(Fleet.parse({"project": "proj-a", "label": "lab"}).project, "proj-a", "the feed's project when it names one")
	equal([fleet.hosts[1].cpus_alloc, fleet.hosts[1].cpus_total, fleet.hosts[1].job_ids], [4, 4, ["7"]])


func test_parse_reads_substitutions_and_their_sources() -> void:
	var fleet := Fleet.parse(snapshot())
	equal(fleet.substitutions.map(func(row: Fleet.Substitution) -> String: return row.build), ["d9", "d8"], "rows without a build are dropped")
	equal([fleet.substitutions[0].host, fleet.substitutions[0].job, fleet.substitutions[0].system], ["x86-3", "4711", "x86_64-linux"], "where the download landed, when the feed says")
	equal([fleet.substitutions[1].host, fleet.substitutions[1].job, fleet.substitutions[1].system], ["", "", ""], "nothing known on an older row")
	equal([fleet.substitutions[0].source, fleet.substitutions[0].kind, fleet.substitutions[0].via, fleet.substitutions[0].name], ["cache.nixos.org", "upstream", "our cache", "hello-2.12"])
	equal(fleet.substitutions[1].cache_id, "c1")
	equal(fleet.substitution_sources, [{"source": "cache.nixos.org", "kind": "upstream", "count": 3}, {"source": "our cache", "kind": "cache", "count": 1}])
	equal(Fleet.parse({"substitutions": 3}).substitutions.size(), 0)


func test_parse_tolerates_garbage() -> void:
	equal(Fleet.parse(null).hosts.size(), 0)
	equal(Fleet.parse([1]).jobs.size(), 0)
	equal(Fleet.parse({"nodes": "x", "jobs": 3}).summary(), "no nodes in the fleet")


func test_states_normalize_slurm_spellings() -> void:
	var raw := ["idle*", "ALLOCATED+", "mixed~", "draining", "drained", "down*", "fail", "completing", "planned", "unknown"]
	equal(raw.map(Fleet.normalize_state), ["idle", "allocated", "mixed", "drain", "drain", "down", "down", "allocated", "other", "down"])


func test_groups_by_arch_with_unknown_last() -> void:
	var fleet := Fleet.parse(snapshot())
	fleet.hosts[0].arch = ""
	var groups := fleet.groups()
	equal(groups.map(func(group: Dictionary) -> String: return group["arch"]), ["aarch64", "x86_64", ""])
	equal(groups[0]["hosts"].size(), 1)


func test_counts_and_summary() -> void:
	var fleet := Fleet.parse(snapshot())
	equal(fleet.counts(), {"idle": 1, "allocated": 1, "drain": 1})
	equal(fleet.summary(), "3 nodes: 1 idle, 1 allocated, 1 drain · 2 running, 1 pending")


func test_jobs_on_host_by_id_or_node_name() -> void:
	var fleet := Fleet.parse(snapshot())
	equal(ids(fleet.jobs_on(fleet.hosts[1])), ["7"])
	equal(ids(fleet.jobs_on(fleet.hosts[0])), ["8"])
	equal(fleet.jobs_on(fleet.hosts[2]).size(), 0)
	equal([fleet.running_jobs().size(), fleet.pending_jobs()], [2, 1])


func test_elapsed_text() -> void:
	equal([0, 59, 60, 3599, 3725, 86400 + 7200].map(Fleet.elapsed_text), ["<1m", "<1m", "1m", "59m", "1h 02m", "1d 2h"])


func test_short_name_drops_prefix_hash_and_drv() -> void:
	equal(Fleet.short_name("Nix Build - abcdefghijklmnopqrstuvwxyz012345-example-1.drv"), "example-1")
	equal(Fleet.short_name("plain name"), "plain name")
	equal(Fleet.short_name("a - b - c.drv"), "c")
	equal(Fleet.short_name(""), "")


func test_jobs_carry_what_they_build_when_the_feed_says_so() -> void:
	var fleet := Fleet.parse({"nodes": [], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "building": ["pybind11-2.13", "foo"], "building_more": 3, "building_kind": "live", "log_bytes": 1200},
		{"id": "2", "name": "Nix Build - b.drv", "state": "running", "building": [], "log_bytes": 5},
		{"id": "3", "name": "Nix Build - c.drv", "state": "running"},
	]})
	equal(fleet.jobs[0].building, PackedStringArray(["pybind11-2.13", "foo"]))
	equal(fleet.jobs[0].building_more, 3)
	equal(fleet.jobs[0].building_kind, "live")
	equal(fleet.jobs[0].log_bytes, 1200)
	equal(fleet.jobs[1].building_kind, "none", "an empty list without a kind means nothing builds")
	equal(fleet.jobs[2].building_kind, "", "an older feed says nothing")
	equal(fleet.jobs[0].activity, "", "no activity field: nothing to say")


func test_jobs_and_hosts_carry_their_activity_when_nothing_builds() -> void:
	var fleet := Fleet.parse({"nodes": [
		{"name": "x86-0", "state": "allocated", "activity": "copying in: zlib-1.3 · 2 derivations", "activity_kind": "copying"},
	], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "building": [], "building_kind": "none", "activity": "waiting for its output", "activity_kind": "waiting"},
		{"id": "2", "name": "Nix Build - b.drv", "state": "running", "activity": 7},
	]})
	equal(fleet.hosts[0].activity, "copying in: zlib-1.3 · 2 derivations")
	equal(fleet.hosts[0].activity_kind, "copying")
	equal(fleet.jobs[0].activity, "waiting for its output")
	equal(fleet.jobs[0].activity_kind, "waiting")
	equal(fleet.jobs[1].activity, "7", "any value becomes text")


func test_hosts_carry_what_they_build_when_the_feed_says_so() -> void:
	var fleet := Fleet.parse({"nodes": [
		{"name": "x86-0", "state": "allocated", "building": ["zlib-1.3", 7, ""], "building_more": 2, "building_kind": "recent"},
		{"name": "x86-1", "state": "idle"},
	], "jobs": []})
	equal(fleet.hosts[0].building, PackedStringArray(["zlib-1.3"]))
	equal(fleet.hosts[0].building_more, 2)
	equal(fleet.hosts[0].building_kind, "recent")
	equal(fleet.hosts[1].building_kind, "", "a host without the field says nothing")


func test_parse_reads_the_feeds_own_staleness() -> void:
	var live := Fleet.parse(snapshot())
	equal([live.stale, live.stale_s, live.stale_since, live.last_error], [false, 0.0, "", ""], "a feed that says nothing is live")
	var old := snapshot()
	old.merge({"stale": true, "stale_s": 73.4, "stale_since": "2026-01-01T00:00:00Z", "last_error": "fleet poll timed out after 90s"}, true)
	var stale := Fleet.parse(old)
	equal([stale.stale, stale.stale_s, stale.stale_since, stale.last_error], [true, 73.4, "2026-01-01T00:00:00Z", "fleet poll timed out after 90s"])
	equal(stale.hosts.size(), live.hosts.size(), "the last known hosts are still there")
	var junk := snapshot()
	junk.merge({"stale": "yes", "stale_s": "soon", "last_error": 7}, true)
	var parsed := Fleet.parse(junk)
	equal([parsed.stale, parsed.stale_s, parsed.last_error], [false, 0.0, "7"], "garbage reads as live")


func test_fleet_health_marks_a_stale_feed_calmly_and_writes_one_line_each_way() -> void:
	var health := FleetHealth.new()
	var live := Fleet.parse(snapshot())
	equal(health.observe(live, 100.0), [], "nothing to say while live")
	equal([FleetHealth.marker(live), health.dim()], ["", 1.0])
	var old := snapshot()
	old.merge({"stale": true, "stale_s": 73.0, "stale_since": "2026-01-01T00:00:00Z", "last_error": "fleet poll timed out after 90s"}, true)
	var stale := Fleet.parse(old)
	equal(health.observe(stale, 110.0), [{"text": "fleet feed stale: fleet poll timed out after 90s (snapshot from 00:00:00Z)", "tone": "warn"}], "one line on going stale")
	equal(FleetHealth.marker(stale), "fleet stale 73s")
	equal(health.dim(), FleetHealth.DIM)
	old["stale_s"] = 80.0
	equal(health.observe(Fleet.parse(old), 120.0), [], "no line per stale poll")
	old["last_error"] = ""
	equal(FleetHealth.reason(Fleet.parse(old)), "no fresh poll for 80 s", "an old snapshot without a failure says so")
	equal(health.observe(live, 160.0), [{"text": "fleet feed live again after 50 s", "tone": "good"}], "one line on coming back")
	equal(health.observe(live, 170.0), [])
	equal(health.dim(), 1.0)


func test_parse_reads_the_evaluations_status_the_lean_mark_and_names_the_routes_beside_the_feed() -> void:
	var fleet := Fleet.parse({"lean": true, "evaluations": [{"id": "e1", "status": "ABORTED", "at": "2026-01-01T00:00:01Z"}, {"id": "", "status": "building"}, {"id": "e2"}, "junk"]})
	equal(fleet.lean, true)
	equal(fleet.evaluations.map(func(row: Fleet.EvaluationStatus) -> Array: return [row.id, row.status, row.at]), [["e1", "aborted", "2026-01-01T00:00:01Z"]])
	equal([Fleet.parse(snapshot()).lean, Fleet.parse(snapshot()).evaluations.size(), Fleet.parse({"lean": "yes"}).lean], [false, 0, false])
	equal(Fleet.substitutions_of(snapshot()["substitutions"]).map(func(row: Fleet.Substitution) -> String: return row.build), ["d9", "d8"])
	equal(Fleet.cached_of([{"build": "db1", "cache": "main"}, {"build": ""}, 3]).map(func(row: Fleet.Cached) -> String: return row.cache), ["main"])
	equal(Fleet.lean_url("http://h:1/fleet"), "http://h:1/fleet?lean=1")
	equal(Fleet.lean_url("http://h:1/fleet?x=1"), "http://h:1/fleet?x=1&lean=1")
	equal(Fleet.sibling_url("http://h:1/fleet?x=1", "cached"), "http://h:1/cached")
	equal(Fleet.sibling_url("http://h:1/", "substitutions"), "http://h:1/substitutions")
	equal(Fleet.sibling_url("http://h:1", "substitutions"), "http://h:1/substitutions")
	var poll := FleetPoll.new("http://h:1/fleet", 5.0)
	equal(poll.route_url("cached"), "http://h:1/cached?since=")
	poll.since["cached"] = "2026-01-01T00:00:01Z"
	equal(poll.route_url("cached"), "http://h:1/cached?since=2026-01-01T00%3A00%3A01Z")
	poll.free()


func test_jobs_on_indexes_every_host_once_in_feed_order_and_starts_over_when_the_snapshot_grows() -> void:
	var fleet := Fleet.parse({"nodes": [
		{"name": "a", "arch": "x86_64", "state": "allocated", "cpus_alloc": 8, "cpus_total": 8, "jobs": ["2"]},
		{"name": "b", "arch": "x86_64", "state": "allocated", "cpus_alloc": 8, "cpus_total": 8, "jobs": []},
	], "jobs": [
		{"id": "1", "state": "running", "node": "a"},
		{"id": "2", "state": "running", "node": "b"},
		{"id": "3", "state": "pending", "node": "a"},
		{"id": "4", "state": "running", "node": "a"},
	]})
	equal(ids(fleet.jobs_on(fleet.hosts[0])), ["1", "2", "4"], "by id or node, in the feed's order, a pending job left out")
	equal(ids(fleet.jobs_on(fleet.hosts[1])), ["2"], "a job counts once per host it is on")
	var stranger := Fleet.Host.new()
	stranger.name = "zzz"
	equal(fleet.jobs_on(stranger).size(), 0, "a host outside the snapshot has no jobs")
	var late := Fleet.Job.new()
	late.id = "5"
	late.state = "running"
	late.node = "b"
	fleet.jobs.append(late)
	equal(ids(fleet.jobs_on(fleet.hosts[1])), ["2", "5"], "a job added afterwards is seen (the index is rebuilt)")
	equal(fleet.groups().size(), 1)
	var extra := Fleet.Host.new()
	extra.name = "c"
	extra.arch = "aarch64"
	fleet.hosts.append(extra)
	equal(fleet.groups().size(), 2, "groups follow a host added afterwards")


func test_substitution_rows_carry_their_worker_job_and_keys() -> void:
	var rows := Fleet.substitutions_of([{"build": "d1", "worker": "builder-1", "dispatched_job": "0123", "signed_by": ["key-1"]}, {"build": "d2", "worker": null, "signed_by": null}])
	equal([rows[0].worker, rows[0].dispatched_job, Array(rows[0].signed_by)], ["builder-1", "0123", ["key-1"]])
	equal([rows[1].worker, rows[1].dispatched_job, Array(rows[1].signed_by)], ["", "", []])


func test_substitution_rows_carry_their_method_and_label_and_the_feed_its_unresolved_count() -> void:
	var fleet := Fleet.parse({"polled_at": "t", "nodes": [], "jobs": [], "substitutions_unresolved": 2,
		"substitutions": [{"build": "d1", "name": "x-1", "source": "unresolved lab/-/01a2bc15/aaaaaaaaaaaa", "kind": "Unresolved", "method": "unresolved", "label": "unresolved lab/-/01a2bc15/aaaaaaaaaaaa", "seq": 7},
			{"build": "d2", "name": "y-1", "source": "cache.nixos.org", "kind": "upstream"}]})
	equal(fleet.substitutions_unresolved, 2)
	equal([fleet.substitutions[0].method, fleet.substitutions[0].label, fleet.substitutions[0].kind], ["unresolved", "unresolved lab/-/01a2bc15/aaaaaaaaaaaa", "unresolved"])
	equal([fleet.substitutions[1].method, fleet.substitutions[1].label], ["", ""], "older feeds carry neither")
	equal(Fleet.parse({"polled_at": "t"}).substitutions_unresolved, 0)


func test_jobs_carry_the_evaluations_they_build_for_when_the_feed_says_so() -> void:
	var fleet := Fleet.parse({"nodes": [], "jobs": [
		{"id": "1", "name": "Nix Build - a.drv", "state": "running", "node": "x86-0", "evaluations": [
			{"id": "e1", "build": "b1", "name": "hello-1.0"}, {"id": "e2", "build": "b1", "name": "hello-1.0", "shared": true}, {"id": "", "build": "b9"}, "junk"]},
		{"id": "2", "name": "Nix Build - b.drv", "state": "running", "node": "x86-1", "evaluations": []},
		{"id": "3", "name": "Nix Build - c.drv", "state": "running", "node": "x86-1"},
	]})
	equal(fleet.jobs[0].evaluations, [{"id": "e1", "build": "b1", "name": "hello-1.0", "shared": false}, {"id": "e2", "build": "b1", "name": "hello-1.0", "shared": true}],
		"an entry without an id and junk are dropped; shared is told only by a true")
	equal([fleet.jobs[1].evaluations, fleet.jobs[2].evaluations], [[], []], "an empty list and an older feed say the same: none known")


func test_a_queues_pr_tasks_are_read_by_number_with_every_field_a_string() -> void:
	var fleet := Fleet.parse({"nodes": [], "jobs": [], "merge_queues": [{"repo": "org/repo", "entries": [],
		"pr_tasks": {"7": {"task": "pr-7", "task_id": "t-7", "evaluation": "e-7", "task_display": "PR 7 - fix"}, "8": "no", "9": {}}}]})
	equal(fleet.queues.size(), 1)
	equal(fleet.queues[0].pr_tasks, {"7": {"task": "pr-7", "task_id": "t-7", "evaluation": "e-7", "display": "PR 7 - fix"}, "9": {"task": "", "task_id": "", "evaluation": "", "display": ""}})
	equal(Fleet.parse({"nodes": [], "jobs": [], "merge_queues": [{"repo": "org/repo", "pr_tasks": []}]}).queues[0].pr_tasks, {}, "a list is no table")


func test_an_unchanged_answer_keeps_the_fleet_held_and_moves_its_clocks() -> void:
	var held := Fleet.parse({"polled_at": "2026-01-02T03:00:00Z", "nodes": [{"name": "node-a", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16}], "jobs": []})
	held.received = 10.0
	equal(FleetPoll.held({"polled_at": "x", "nodes": []}, held, 20.0), null, "a whole document is parsed as ever")
	equal(FleetPoll.held({"unchanged": true}, null, 20.0), null, "nothing held: nothing to keep")
	var same := FleetPoll.held({"unchanged": true, "digest": "abc", "polled_at": "2026-01-02T03:00:05Z", "stale": false, "error": ""}, held, 20.0)
	check(same == held, "the fleet held stands for the answer")
	equal([same.polled_at, same.received, same.hosts.size()], ["2026-01-02T03:00:05Z", 20.0, 1], "with the answer's clocks")
	check(Fleet.is_feed({"unchanged": true, "polled_at": "x"}), "and the short answer still counts as the feed answering")

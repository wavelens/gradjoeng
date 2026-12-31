# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const NOW := 1767225600.0


static func job(state: String, partition: String, reason: String = "", wait: float = 0.0, cpus: int = 8) -> Dictionary:
	return {"id": "%s-%s-%d" % [state, partition, int(wait)], "name": "job", "partition": partition, "state": state, "reason": reason, "wait_s": wait, "cpus": cpus, "node": ""}


static func node(name: String, partition: String, state: String = "allocated", alloc: int = 16) -> Dictionary:
	return {"name": name, "arch": "x86_64", "partition": partition, "state": state, "cpus_alloc": alloc, "cpus_total": 16, "jobs": []}


static func feed(jobs: Array = [], nodes: Array = [], more: Dictionary = {}) -> Fleet:
	var document := {"polled_at": "2026-01-01T00:00:00Z", "label": "atlas", "jobs": jobs, "nodes": nodes}
	document.merge(more)
	return Fleet.parse(document)


func kinds(found: Array) -> Array:
	return found.map(func(finding: Findings.Finding) -> String: return finding.kind)


func test_a_quiet_fleet_has_no_finding() -> void:
	var findings := Findings.new()
	check(findings.observe(feed([job("running", "x86")], [node("a", "x86")]), {}, NOW).is_empty())
	equal(findings.worst(), 0)


func test_jobs_waiting_on_nodes_in_a_full_pool_are_a_shortage_now() -> void:
	var findings := Findings.new()
	var scaling := {"scaling": {"known": true, "entries": {"x86": {"replicas": 4, "ready": 3, "min": 1, "max": 4}}}}
	var found := findings.observe(feed([job("pending", "x86", "Resources", 400.0), job("pending", "x86", "Priority", 200.0)], [node("a", "x86")], scaling), {}, NOW)
	equal(kinds(found), [Findings.SHORTAGE])
	equal(found[0].severity, Findings.BAD, "at its ceiling")
	equal(found[0].evidence[0]["text"], "2")
	equal(found[0].target, {"kind": "pool", "id": "x86", "name": "x86"})
	check("pin-scaler-min" in found[0].levers)
	# room that stands free is the scheduler's wait, a young wait is none yet
	check(findings.observe(feed([job("pending", "x86", "Resources", 400.0)], [node("a", "x86", "idle", 0)]), {}, NOW).is_empty())
	check(findings.observe(feed([job("pending", "x86", "Resources", 20.0)], [node("a", "x86")]), {}, NOW).is_empty())
	check(findings.observe(feed([job("pending", "x86", "Dependency", 900.0)], [node("a", "x86")]), {}, NOW).is_empty())


func test_a_worker_that_holds_builds_with_no_cluster_job_is_stuck_after_a_while() -> void:
	var findings := Findings.new()
	var facts := {"workers": [{"id": "w1", "name": "graph-a", "assigned": 9, "pool": "x86"}, {"id": "w2", "name": "plain", "assigned": 3, "pool": ""}]}
	var quiet := feed([job("running", "arm")], [node("a", "x86", "idle", 0)])
	check(findings.observe(quiet, facts, NOW).is_empty(), "not at once")
	var found := findings.observe(quiet, facts, NOW + Findings.ORPHAN_AFTER + 1.0)
	equal(kinds(found), [Findings.ORPHANS])
	equal(found[0].subject, "graph-a")
	near(found[0].age(NOW + 200.0), 200.0)
	equal(found[0].levers[0], "release-orphan-builds")
	check(findings.observe(feed([job("pending", "x86", "Resources", 5.0)], []), facts, NOW + 400.0).is_empty(), "a job stands behind them")
	check(findings.observe(quiet, facts, NOW + 500.0).is_empty(), "and the watch starts over")


func test_the_triage_rows_name_pods_stores_and_held_builds() -> void:
	var findings := Findings.new()
	var triage := {"orphans": [{"worker": "w1", "name": "graph-a", "builds": 4, "since_s": 600.0}],
		"pods": [{"name": "graph-b", "role": "worker", "reason": "ImagePullBackOff", "since_s": 300.0}],
		"stores": [{"name": "graph-a store", "kind": "store", "used_pct": 96.0, "free_gb": 3}, {"name": "roomy", "kind": "cache", "used_pct": 40.0}]}
	var found := findings.observe(feed(), {"triage": triage}, NOW)
	equal(kinds(found), [Findings.ORPHANS, Findings.PODS, Findings.STORE])
	near(found[0].age(NOW), 600.0)
	equal(found[1].evidence[0]["text"], "ImagePullBackOff")
	equal(found[2].severity, Findings.BAD)
	equal(found[2].levers, PackedStringArray(["storage-use", "store-gc-now"]))


func test_the_healer_and_a_stale_feed_rank_by_severity() -> void:
	var findings := Findings.new()
	var healer := {"healer": {"known": true, "mode": "live", "now": NOW, "breaker": {"open": true}, "budget": {"per_hour": 12, "used": 12, "left": 0}, "actions": []},
		"stale": true, "stale_s": 240.0, "last_error": "timeout"}
	var found := findings.observe(feed([], [node("a", "x86", "down"), node("b", "x86"), node("c", "x86"), node("d", "x86"), node("e", "x86")], healer), {}, NOW)
	equal(kinds(found), [Findings.FEED, Findings.HEALER, Findings.HOSTS])
	equal(found[1].title, "breaker open")
	equal(found[2].severity, Findings.NOTE)
	equal(findings.worst(), Findings.BAD)
	equal(kinds(findings.observe(null, {"feed_silent": 45.0}, NOW)), [Findings.FEED])


func test_nodes_a_scaler_drains_on_its_way_down_are_no_finding() -> void:
	var nodes := [node("a", "x86", "idle", 0), node("b", "x86", "drain"), node("c", "x86", "drain"), node("d", "x86", "drain")]
	var scaling := {"scaling": {"known": true, "entries": {"x86": {"replicas": 4, "ready": 4, "target": 1, "min": 1, "max": 8}}}}
	check(Findings.new().observe(feed([], nodes, scaling), {}, NOW).is_empty())
	scaling["scaling"]["entries"]["x86"]["target"] = 3
	var found := Findings.new().observe(feed([], nodes, scaling), {}, NOW)
	equal(kinds(found), [Findings.HOSTS])
	equal(found[0].evidence[0]["text"], "2 of 4")


func test_a_burst_of_failed_evaluations_is_a_finding() -> void:
	var rows := []
	for index in 5:
		rows.append({"id": "eval-%d" % index, "status": "failed", "at": "2025-12-31T23:5%d:00Z" % index})
	rows.append({"id": "old", "status": "failed", "at": "2025-12-31T20:00:00Z"})
	var found := Findings.new().observe(feed([], [], {"evaluations": rows}), {}, NOW)
	equal(kinds(found), [Findings.FAILURES])
	equal(found[0].evidence[0]["text"], "5")
	equal(found[0].target["id"], "eval-4")


func test_a_lever_is_off_until_a_server_offers_it_and_says_why() -> void:
	var levers := ResolveLevers.new()
	var abort := levers.by_id("abort-evaluation")
	equal(levers.blocked(abort), "needs: control server")
	levers.reachable = true
	levers.update(null)
	equal(levers.blocked(abort), "needs: levers on the control server", "a server that answers without them")
	levers.update({"mode": "live", "key": true, "levers": [
		{"id": "abort-evaluation", "level": "operator-only", "enabled": true},
		{"id": "evaluation-failures", "enabled": true},
		{"id": "restart-worker", "level": "off", "enabled": false},
		{"id": "rollback-live-change", "level": "operator+assistant", "enabled": false, "needs": "a registered rollback"}]})
	equal(levers.blocked(abort, {"operator": "", "key": true}), "needs: --operator")
	equal(levers.blocked(abort, {"operator": "sam", "key": false}), "needs: key file")
	equal(levers.blocked(abort, {"operator": "sam", "key": true, "view_only": true}), "view only")
	equal(levers.blocked(abort, {"operator": "sam", "key": true}), "")
	equal(levers.blocked(levers.by_id("evaluation-failures")), "", "a read needs no name")
	equal(levers.blocked(levers.by_id("restart-worker"), {"operator": "sam", "key": true}), "off")
	equal(levers.blocked(levers.by_id("rollback-live-change"), {"operator": "sam", "key": true}), "needs: a registered rollback")
	equal(levers.blocked(levers.by_id("hold-node"), {"operator": "sam", "key": true}), "needs: backend", "one the server does not name")
	for group in ResolveLevers.GROUPS:
		check(not levers.of_group(group).is_empty())


func test_the_panel_shows_the_worst_finding_and_steps_through_them() -> void:
	var panel := ResolvePanel.new()
	panel.findings.observe(feed(), {"triage": {"pods": [{"name": "p", "role": "worker", "reason": "Pending", "since_s": 90.0}], "stores": [{"name": "s", "kind": "cache", "used_pct": 90.0}]}}, NOW)
	equal(panel.shown().kind, Findings.PODS)
	equal(panel.offered().map(func(lever: ResolveLevers.Lever) -> String: return lever.id), ["pod-reason", "restart-worker"])
	panel.key(KEY_DOWN)
	equal(panel.shown().kind, Findings.STORE)
	panel.key(KEY_RIGHT)
	equal(panel.cursor, 1)
	panel.open()
	panel.key(KEY_ESCAPE)
	check(not panel.visible)
	panel.free()

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Findings
extends RefCounted
## What is wrong right now, read off the feeds: a short ranked list, each finding with the
## numbers it rests on and the levers that answer it. Nothing here is an average over the hour:
## a finding is the present state (jobs that wait now, a breaker that is open now), and it is
## gone on the first snapshot that no longer shows it. A finding keeps the time it was first
## seen, so its age is how long the console has watched it.
##
## The kinds, most urgent first when their severity is equal:
## - `feed`: the fleet feed is stale or does not answer (every other finding is then old news);
## - `orphans`: a worker holds builds while its pool has no cluster job, running or pending,
##   for ORPHAN_AFTER seconds: the builds are listed as running with nothing behind them;
## - `pods`: a pod that should run does not (the control server's `triage.pods` rows);
## - `shortage`: jobs wait on nodes in a pool whose nodes are all taken;
## - `store`: a store or a cache is nearly full (`triage.stores` rows, a host's disk);
## - `healer`: the healer's breaker is open, its hour's budget is spent, or it retried in a burst;
## - `hosts`: hosts of the fleet are down or drained;
## - `failures`: evaluations failed in a burst.

const BAD := 3
const WARN := 2
const NOTE := 1

const FEED := "feed"
const ORPHANS := "orphans"
const PODS := "pods"
const SHORTAGE := "shortage"
const STORE := "store"
const HEALER := "healer"
const HOSTS := "hosts"
const FAILURES := "failures"
const ORDER := [FEED, ORPHANS, PODS, SHORTAGE, STORE, HEALER, HOSTS, FAILURES]

## Seconds a worker's builds stand without a cluster job before that is a finding.
const ORPHAN_AFTER := 180.0
## Seconds the oldest job of a pool has waited on nodes before the pool is short, and before
## the shortage is bad.
const SHORT_AFTER := 120.0
const SHORT_BAD := 1800.0
## The scheduler's reasons that mean a job waits on nodes.
const NODE_REASONS := ["resources", "priority", "reqnodenotavail"]
## A store's fill, in percent, that is a warning and that is bad.
const STORE_WARN := 85.0
const STORE_BAD := 95.0
## Retries within BURST_WINDOW seconds that make a burst.
const BURST := 5
const BURST_WINDOW := 600.0
## Failed evaluations within FAILED_WINDOW seconds that make a burst.
const FAILED := 4
const FAILED_WINDOW := 900.0
## Seconds without an answer before a feed counts as silent.
const SILENT_AFTER := 30.0
const MOST := 12


class Finding:
	var id := ""
	var kind := ""
	var severity := NOTE
	## Two or three words, and the body it is about.
	var title := ""
	var subject := ""
	## Unix seconds it was first seen at (0 until the list takes it in).
	var since := 0.0
	## Rows of {label, text, share (0..1, -1 for none), tone ("", "warn", "bad", "good")}.
	var evidence: Array[Dictionary] = []
	## The levers that answer it (ResolveLevers ids), the likeliest first.
	var levers: PackedStringArray = []
	## What a lever acts on: {kind, id, name}.
	var target := {}

	func age(now: float) -> float:
		return maxf(0.0, now - since)


var listed: Array[Finding] = []
var _since := {}


## Reads the present state. `facts`: `feed_silent` and `control_silent` (seconds without an
## answer, 0 while they answer), `workers` (rows of {id, name, assigned, pool}: the builds each
## worker holds and the pool it hands them to, "" for none) and `triage` (the control
## server's rows, see the README).
func observe(fleet: Fleet, facts: Dictionary, now: float) -> Array[Finding]:
	var found: Array[Finding] = []
	var triage: Dictionary = facts.get("triage", {}) if facts.get("triage") is Dictionary else {}
	_feed(found, fleet, facts)
	if fleet != null:
		_orphans(found, fleet, facts, triage, now)
		_shortage(found, fleet)
		_healer(found, fleet)
		_hosts(found, fleet)
		_failures(found, fleet)
	_pods(found, triage, now)
	_stores(found, fleet, triage)
	var kept := {}
	for finding in found:
		if not _since.has(finding.id):
			_since[finding.id] = now if finding.since <= 0.0 else finding.since
		finding.since = minf(_since[finding.id], finding.since) if finding.since > 0.0 else float(_since[finding.id])
		kept[finding.id] = true
	for id: String in _since.keys():
		if not kept.has(id):
			_since.erase(id)
	found = found.filter(func(finding: Finding) -> bool: return finding.kind != ORPHANS or finding.age(now) >= ORPHAN_AFTER)
	found.sort_custom(func(a: Finding, b: Finding) -> bool:
		if a.severity != b.severity:
			return a.severity > b.severity
		if a.kind != b.kind:
			return ORDER.find(a.kind) < ORDER.find(b.kind)
		return a.since < b.since if a.since != b.since else a.id < b.id)
	listed = found.slice(0, MOST)
	return listed


## The worst severity listed (0 with none).
func worst() -> int:
	return listed[0].severity if not listed.is_empty() else 0


func by_id(id: String) -> Finding:
	for finding in listed:
		if finding.id == id:
			return finding
	return null


static func _make(kind: String, key: String, severity: int, title: String, subject: String) -> Finding:
	var finding := Finding.new()
	finding.kind = kind
	finding.id = "%s:%s" % [kind, key]
	finding.severity = severity
	finding.title = title
	finding.subject = subject
	return finding


static func _row(label: String, text: String, share: float = -1.0, tone: String = "") -> Dictionary:
	return {"label": label, "text": text, "share": share, "tone": tone}


func _feed(found: Array[Finding], fleet: Fleet, facts: Dictionary) -> void:
	var silent := float(facts.get("feed_silent", 0.0))
	if fleet != null and fleet.stale:
		var finding := _make(FEED, "stale", BAD, "feed stale", fleet.label)
		finding.evidence.append(_row("age", SlurmQueue.age_text(fleet.stale_s), clampf(fleet.stale_s / 600.0, 0.0, 1.0), "bad"))
		if fleet.last_error:
			finding.evidence.append(_row("error", fleet.last_error))
		finding.levers = ["feed-status"]
		found.append(finding)
	elif silent >= SILENT_AFTER:
		var finding := _make(FEED, "silent", BAD, "feed silent", fleet.label if fleet != null else "")
		finding.evidence.append(_row("no answer", SlurmQueue.age_text(silent), clampf(silent / 600.0, 0.0, 1.0), "bad"))
		finding.levers = ["feed-status"]
		found.append(finding)
	var control := float(facts.get("control_silent", 0.0))
	if control >= SILENT_AFTER:
		var finding := _make(FEED, "control", WARN, "control silent", "")
		finding.evidence.append(_row("no answer", SlurmQueue.age_text(control), clampf(control / 600.0, 0.0, 1.0), "warn"))
		finding.evidence.append(_row("levers", "off"))
		found.append(finding)


## A worker with builds and a pool without one cluster job. The control server may say the same
## from its own side (`triage.orphans`: {worker, name, builds, since_s, evaluations}): its
## rows win, as it sees the instance's own list.
func _orphans(found: Array[Finding], fleet: Fleet, facts: Dictionary, triage: Dictionary, now: float) -> void:
	var said := {}
	if triage.get("orphans") is Array:
		for row in triage["orphans"]:
			if not row is Dictionary or int(_number(row.get("builds"))) <= 0:
				continue
			var worker := str(row.get("worker", ""))
			said[worker] = true
			var finding := _make(ORPHANS, worker, BAD, "builds stuck", str(row.get("name", worker)))
			finding.since = now - maxf(_number(row.get("since_s")), ORPHAN_AFTER)
			finding.evidence.append(_row("builds held", str(int(_number(row.get("builds")))), 1.0, "bad"))
			finding.evidence.append(_row("cluster jobs", "0", 0.0))
			if row.get("evaluations") is Array and not row["evaluations"].is_empty():
				finding.evidence.append(_row("evaluations", str(row["evaluations"].size())))
			finding.levers = ["release-orphan-builds", "restart-worker", "evaluation-failures"]
			finding.target = {"kind": "worker", "id": worker, "name": str(row.get("name", worker))}
			found.append(finding)
	if fleet.stale:
		return
	var jobs := {}
	for job in fleet.jobs:
		jobs[job.partition] = int(jobs.get(job.partition, 0)) + 1
	for row in facts.get("workers", []):
		var pool := str(row.get("pool", ""))
		var held := int(row.get("assigned", 0))
		if pool.is_empty() or held <= 0 or int(jobs.get(pool, 0)) > 0 or said.has(str(row.get("id", ""))):
			continue
		var finding := _make(ORPHANS, str(row.get("id", "")), BAD, "builds stuck", str(row.get("name", "")))
		finding.evidence.append(_row("builds held", str(held), 1.0, "bad"))
		finding.evidence.append(_row("cluster jobs", "0", 0.0))
		finding.evidence.append(_row("pool", pool))
		finding.levers = ["release-orphan-builds", "restart-worker", "evaluation-failures"]
		finding.target = {"kind": "worker", "id": str(row.get("id", "")), "name": str(row.get("name", ""))}
		found.append(finding)


## The shortage now: jobs that wait on nodes, against the nodes the pool has and may have.
func _shortage(found: Array[Finding], fleet: Fleet) -> void:
	var waiting := {}
	var oldest := {}
	var cpus := {}
	for job in fleet.jobs:
		if job.state != "pending" or not job.reason.to_lower() in NODE_REASONS:
			continue
		waiting[job.partition] = int(waiting.get(job.partition, 0)) + 1
		oldest[job.partition] = maxf(float(oldest.get(job.partition, 0.0)), job.wait_s)
		cpus[job.partition] = int(cpus.get(job.partition, 0)) + job.cpus
	for pool: String in waiting:
		if float(oldest[pool]) < SHORT_AFTER:
			continue
		var free := 0
		var hosts := 0
		for host in fleet.hosts:
			if host.partition == pool and host.state in ["idle", "mixed", "allocated"]:
				hosts += 1
				free += maxi(0, host.cpus_total - host.cpus_alloc)
		if int(cpus[pool]) > 0 and free >= int(cpus[pool]):
			continue  # room stands free: the wait is the scheduler's, not the pool's
		var scaling := fleet.topology.scaling_of(pool)
		var ceiling := int(_number(scaling.get("max")))
		var nodes := int(_number(scaling.get("replicas"))) if scaling.has("replicas") else hosts
		var ready := int(_number(scaling.get("ready"))) if scaling.has("ready") else nodes
		var capped := ceiling > 0 and nodes >= ceiling
		var long := float(oldest[pool]) >= SHORT_BAD
		var finding := _make(SHORTAGE, pool, BAD if capped or long else WARN, "pool short", pool)
		finding.evidence.append(_row("jobs waiting", str(waiting[pool]), clampf(float(waiting[pool]) / maxf(float(waiting[pool]) + hosts, 1.0), 0.0, 1.0), "warn"))
		finding.evidence.append(_row("oldest wait", SlurmQueue.age_text(float(oldest[pool])), clampf(float(oldest[pool]) / SHORT_BAD, 0.0, 1.0), "bad" if long else "warn"))
		finding.evidence.append(_row("cpus free", "%d of %d" % [free, int(cpus[pool])], clampf(float(free) / maxf(float(cpus[pool]), 1.0), 0.0, 1.0)))
		if ceiling > 0:
			finding.evidence.append(_row("nodes", "%d of %d" % [nodes, ceiling], clampf(float(nodes) / ceiling, 0.0, 1.0), "bad" if capped else ""))
		else:
			finding.evidence.append(_row("nodes", str(nodes)))
		if ready < nodes:
			finding.evidence.append(_row("booting", str(nodes - ready), -1.0, "good"))
		finding.levers = ["pin-scaler-min", "queue-reasons", "solver-inputs"]
		finding.target = {"kind": "pool", "id": pool, "name": pool}
		found.append(finding)


func _healer(found: Array[Finding], fleet: Fleet) -> void:
	var healer := fleet.healer
	if not healer.known:
		return
	var recent := 0
	for action in healer.actions:
		if action.kind == Healer.RETRY and healer.now - action.at <= BURST_WINDOW:
			recent += 1
	if not healer.breaker_open and not healer.spent() and recent < BURST:
		return
	var title := "breaker open" if healer.breaker_open else ("budget spent" if healer.spent() else "retry burst")
	var finding := _make(HEALER, "state", BAD if healer.breaker_open else WARN, title, "healer")
	finding.evidence.append(_row("breaker", "open" if healer.breaker_open else "closed", 1.0 if healer.breaker_open else 0.0, "bad" if healer.breaker_open else "good"))
	if healer.per_hour > 0:
		finding.evidence.append(_row("budget", "%d of %d" % [healer.used, healer.per_hour], clampf(float(healer.used) / healer.per_hour, 0.0, 1.0), "warn" if healer.spent() else ""))
	finding.evidence.append(_row("retries 10m", str(recent), clampf(float(recent) / BURST, 0.0, 1.0), "warn" if recent >= BURST else ""))
	finding.levers = ["healer-recent", "healer-pause-rule"]
	finding.target = {"kind": "healer", "id": "healer", "name": "healer"}
	found.append(finding)


## Hosts that are down, and drained ones the pool's scaler did not ask to go: a scaler that
## wants fewer nodes than the pool lists drains the rest before it lets them go (and the list
## may name them a while longer), and that is no fault.
func _hosts(found: Array[Finding], fleet: Fleet) -> void:
	var down := {}
	var drained := {}
	var total := {}
	var first := {}
	for host in fleet.hosts:
		total[host.partition] = int(total.get(host.partition, 0)) + 1
		if host.state in ["down", "drain"]:
			var counts := down if host.state == "down" else drained
			counts[host.partition] = int(counts.get(host.partition, 0)) + 1
			if not first.has(host.partition) or host.state == "down":
				first[host.partition] = host.name
	for pool: String in first:
		var scaling := fleet.topology.scaling_of(pool)
		var leaving := maxi(0, int(total[pool]) - int(_number(scaling.get("target")))) if scaling.has("target") else 0
		var out := int(down.get(pool, 0)) + maxi(0, int(drained.get(pool, 0)) - leaving)
		if out <= 0:
			continue
		var share := float(out) / maxf(float(total[pool]), 1.0)
		var finding := _make(HOSTS, pool, WARN if share >= 0.25 else NOTE, "hosts out", pool)
		finding.evidence.append(_row("down or drained", "%d of %d" % [out, total[pool]], share, "warn"))
		if leaving > 0:
			finding.evidence.append(_row("scaling in", str(leaving)))
		finding.evidence.append(_row("first", str(first[pool])))
		finding.levers = ["node-inspect", "hold-node"]
		finding.target = {"kind": "node", "id": str(first[pool]), "name": str(first[pool])}
		found.append(finding)


func _failures(found: Array[Finding], fleet: Fleet) -> void:
	var polled := Timestamps.parse(fleet.polled_at)
	var recent := 0
	var latest := ""
	var latest_at := 0.0
	for row in fleet.evaluations:
		if row.status != "failed":
			continue
		var at := Timestamps.parse(row.at)
		if polled > 0.0 and at >= polled - FAILED_WINDOW:
			recent += 1
			if at >= latest_at:
				latest_at = at
				latest = row.id
	if recent < FAILED:
		return
	var finding := _make(FAILURES, "burst", WARN, "failures", "evaluations")
	finding.evidence.append(_row("failed 15m", str(recent), clampf(float(recent) / (2.0 * FAILED), 0.0, 1.0), "warn"))
	finding.evidence.append(_row("newest", latest.left(8)))
	finding.levers = ["evaluation-failures", "rerun-evaluation", "healer-recent"]
	finding.target = {"kind": "evaluation", "id": latest, "name": latest.left(8)}
	found.append(finding)


## `triage.pods`: rows of {name, role, phase, reason, since_s, restarts}.
func _pods(found: Array[Finding], triage: Dictionary, now: float) -> void:
	if not triage.get("pods") is Array:
		return
	for row in triage["pods"]:
		if not row is Dictionary:
			continue
		var name := str(row.get("name", ""))
		var core := str(row.get("role", "")) in ["worker", "server"]
		var finding := _make(PODS, name, BAD if core else WARN, "pod not up", name)
		finding.since = now - _number(row.get("since_s")) if _number(row.get("since_s")) > 0.0 else 0.0
		finding.evidence.append(_row("reason", str(row.get("reason", row.get("phase", "")))))
		finding.evidence.append(_row("for", SlurmQueue.age_text(_number(row.get("since_s"))), clampf(_number(row.get("since_s")) / 1800.0, 0.0, 1.0), "bad" if core else "warn"))
		if _number(row.get("restarts")) > 0.0:
			finding.evidence.append(_row("restarts", str(int(_number(row.get("restarts")))), clampf(_number(row.get("restarts")) / 10.0, 0.0, 1.0), "warn"))
		finding.levers = ["pod-reason", "restart-worker"]
		finding.target = {"kind": "pod", "id": name, "name": name}
		found.append(finding)


## `triage.stores`: rows of {name, kind, used_pct, free_gb}; and the hosts' own disks.
func _stores(found: Array[Finding], fleet: Fleet, triage: Dictionary) -> void:
	var rows: Array = triage["stores"].duplicate() if triage.get("stores") is Array else []
	if fleet != null:
		for host in fleet.hosts:
			if host.disk_pct >= 0:
				rows.append({"name": host.name, "kind": "host", "used_pct": host.disk_pct})
	for row in rows:
		if not row is Dictionary or _number(row.get("used_pct")) < STORE_WARN:
			continue
		var used := _number(row.get("used_pct"))
		var name := str(row.get("name", ""))
		var kind := str(row.get("kind", "store"))
		var finding := _make(STORE, name, BAD if used >= STORE_BAD else WARN, "%s full" % ("cache" if kind == "cache" else ("disk" if kind == "host" else "store")), name)
		finding.evidence.append(_row("used", "%d%%" % int(used), used / 100.0, "bad" if used >= STORE_BAD else "warn"))
		if row.has("free_gb"):
			finding.evidence.append(_row("free", "%d GB" % int(_number(row.get("free_gb")))))
		finding.levers = ["node-inspect", "hold-node"] if kind == "host" else ["storage-use", "store-gc-now"]
		finding.target = {"kind": "node" if kind == "host" else kind, "id": name, "name": name}
		found.append(finding)


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0

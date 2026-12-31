# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Fleet
extends RefCounted
## Snapshot of a Slurm fleet from a JSON feed: hosts grouped by architecture, running jobs per host.

const STATES := ["idle", "allocated", "mixed", "drain", "down", "other"]
const STATE_SUFFIXES := "*~#!%$@^-+"
const NAME_SEPARATOR := " - "
const STORE_HASH := 32


class Host:
	var name := ""
	var arch := ""
	var partition := ""
	var state := "other"
	var cpus_alloc := 0
	var cpus_total := 0
	var job_ids: Array[String] = []
	## Derivation names the host builds ("live") or built last ("recent"), when the feed knows.
	var building: PackedStringArray = []
	var building_more := 0
	var building_kind := ""
	## What the host does when nothing builds, e.g. "copying in: zlib-1.3, …"; "" when the feed says nothing.
	var activity := ""
	var activity_kind := ""
	## Disk use of the host in percent when the feed reports it, -1 when it does not.
	var disk_pct := -1


class Job:
	var id := ""
	var name := ""
	var partition := ""
	var node := ""
	var state := ""
	var elapsed_s := 0.0
	var user := ""
	## What the queue view shows of a job, when the feed carries it: the cpus and the memory (MB) it
	## asks for, why it is pending (the scheduler's reason, "" when running or unknown), how long it
	## has waited (seconds from its submission until now, or until it started), when it was
	## submitted and its priority; `queued` says whether the feed carried these fields at all.
	var cpus := 0
	var mem_mb := 0
	var reason := ""
	var wait_s := 0.0
	var submitted := ""
	var priority := 0
	var queued := false
	## Derivation names the job builds, when the feed knows: "live" ones build right now, "recent"
	## ones started last; "" when the feed carries no such field, "none" when the job builds nothing.
	var building: PackedStringArray = []
	var building_more := 0
	var building_kind := ""
	var log_bytes := 0
	## What the job does when nothing builds (copying, fetching, substituting, waiting); "" when unknown.
	var activity := ""
	var activity_kind := ""
	## The evaluations the job builds for, when the feed knows (its `evaluations` rows: {id, build,
	## name, shared}, `shared` for an evaluation that shares the build with the one that dispatched
	## it); empty when the feed says nothing or knows none.
	var evaluations: Array[Dictionary] = []


## Where the server found a build it substituted, when the feed knows: the derivation build's id,
## the derivation and its name, the source as the feed names it and its kind (`upstream`: a cache the
## instance pulls from, `cache`: a cache of the instance, `unknown`), the cache it came via, and the
## cache's id when the source is a cache of the instance.
## A build whose output is stored in a cache: the derivation build's id, its derivation, when the
## first output was stored, the cache's name.
class Cached:
	var build := ""
	var derivation := ""
	var at := ""
	var cache := ""


class Substitution:
	var build := ""
	var derivation := ""
	var name := ""
	var at := ""
	var source := ""
	var kind := ""
	var via := ""
	var cache_id := ""
	## How the feed named the source, and, on an `unresolved` row, the feed's identifying label.
	var method := ""
	var label := ""
	## The fleet host (and its job) whose log showed the copy, when one did, and the derivation's
	## nix system (`x86_64-linux`), when the feed says it: where the download lands.
	var host := ""
	var job := ""
	var system := ""
	## The worker the path was fetched by or from and its dispatched job, and the keys the
	## source's narinfo was signed with.
	var worker := ""
	var dispatched_job := ""
	var signed_by: PackedStringArray = []


## The status of a recently updated evaluation as the feed's database has it (the feed's
## `evaluations` rows): the id, the status by name (queued, evaluating, fetching, building,
## waiting, completed, failed, aborted) and when it last changed.
class EvaluationStatus:
	var id := ""
	var status := ""
	var at := ""


## A GitHub merge queue the feed serves, one per GitHub-connected project (the feed's
## `merge_queues` rows, see README): the project, the repository (`owner/name`) and its branch,
## the tasks that point at it, the entries in queue order (each a dictionary: the pull request's
## number, title, url, author, branch and draft flag; the entry's state and its word, when it was
## enqueued and how long ago, the estimate to merge, jump and solo, its place in a stack, the head
## commit and its checks; the task and evaluation the pull request ties to), the depth, when and
## how long ago the feed read it, and its error.
class Queue:
	var project := ""
	var project_display := ""
	var repo := ""
	var repository := ""
	var branch := ""
	var label := ""
	var tasks: PackedStringArray = []
	## The task of each pull request the bridge knows (`pr_tasks`: the number as a string ->
	## {task, task_id, evaluation, display}), queued or not: the console links a queued pull
	## request to the evaluations of its task through it.
	var pr_tasks := {}
	var entries: Array[Dictionary] = []
	## The entries that left the queue since the feed's last read (the bridge's `left`), each
	## told merged from removed by the pull request itself, see _departure.
	var left: Array[Dictionary] = []
	var total := 0
	var polled_at := ""
	var age_s := -1.0
	var error := ""
	var known := false


var hosts: Array[Host] = []
var jobs: Array[Job] = []
## The merge queues of the GitHub-connected projects (empty without a feed that serves them).
var queues: Array[Queue] = []
## Newest first; and the feed's totals per source: [{source, kind, count}].
var substitutions: Array[Substitution] = []
var substitution_sources: Array[Dictionary] = []
## How many of the feed's substitution rows it named no source for (`substitutions_unresolved`).
var substitutions_unresolved := 0
## The recent builds whose output a binary cache of the instance holds (the feed's `cached` rows).
var cached: Array[Cached] = []
## The feed's word on the recently updated evaluations' status (empty without it).
var evaluations: Array[EvaluationStatus] = []
## Whether the feed left the `substitutions` and `cached` lists out (a lean document): the rows
## come from the feed's `/substitutions` and `/cached` routes instead, see FleetPoll.
var lean := false
## The dispatchers, exec hosts and autoscale numbers the feed serves (empty without them).
var topology := Topology.new()
## What the fleet's machines cost (the feed's `cost` object; unknown without one).
var cost := Cost.new()
## The node planner's newest plan (the feed's `solver` object; unknown without one).
var solver := Solver.new()
## The healer's state and its recent actions (the feed's `healer` object; unknown without one).
var healer := Healer.new()
## The federated instance the feed tells of (its `federation` object, or the document itself
## when it is one; unknown without).
var federation := Federation.new()
## The machine the Gradient server itself runs on (the feed's `dispatch` object; unknown without one).
var dispatch := Dispatch.new()
## The machines the bodies run on, by instance type (the feed's `instance_types` object and
## what the rest of the feed says of types; empty without either).
var machine_types := MachineTypes.new()
var polled_at := ""
var label := ""
## The project this instance builds, as the feed names it (`project`, else its `label`): the
## system's title in the console.
var project := ""
var error := ""
## The feed's own word that its snapshot is old (the bridge keeps its last good poll in service while the
## controller is slow to answer): the snapshot's age, its time, and the last poll's failure.
var stale := false
var stale_s := 0.0
var stale_since := ""
var last_error := ""
## Seconds the console's own link to the feed has been out (FleetHealth.observe_link; 0 while
## the feed answers): what is held is then the last answer, shown as stale.
var unreachable_s := 0.0
var received := 0.0
## jobs_on's index (host name -> its running jobs) and the host and job counts it was built for;
## groups() and the host count it was built for.
var _jobs_by_host := {}
var _jobs_index_for := Vector2i(-1, -1)
var _groups: Array[Dictionary] = []
var _groups_for := -1


## The keys a feed's document carries (any one of them): what tells a feed from another page at
## the same path (a Gradient server's own pages are no feed).
const FEED_KEYS := ["polled_at", "nodes", "jobs", "label", "project", "merge_queues", "substitutions", "cached", "evaluations", "topology", "autoscale", "federation", "instances"]


## Whether a document answers as a fleet feed.
static func is_feed(document: Variant) -> bool:
	if not document is Dictionary:
		return false
	for key in FEED_KEYS:
		if document.has(key):
			return true
	return false


static func parse(snapshot: Variant) -> Fleet:
	var fleet := Fleet.new()
	if not snapshot is Dictionary:
		return fleet
	fleet.polled_at = str(snapshot.get("polled_at", ""))
	fleet.label = str(snapshot.get("label", ""))
	fleet.project = str(snapshot.get("project", fleet.label))
	fleet.error = str(snapshot.get("error", ""))
	var stale: Variant = snapshot.get("stale", false)
	fleet.stale = stale is bool and stale
	fleet.stale_s = _seconds(snapshot.get("stale_s"))
	fleet.stale_since = str(snapshot.get("stale_since", ""))
	fleet.last_error = str(snapshot.get("last_error", ""))
	fleet.topology = Topology.parse(snapshot)
	fleet.cost = Cost.parse(snapshot.get("cost"))
	fleet.solver = Solver.parse(snapshot.get("solver"))
	fleet.healer = Healer.parse(snapshot.get("healer"))
	fleet.federation = Federation.parse(snapshot.get("federation") if snapshot.has("federation") else snapshot)
	fleet.dispatch = Dispatch.parse(snapshot.get("dispatch"))
	fleet.machine_types = MachineTypes.parse(snapshot.get("instance_types"))
	fleet.machine_types.gather(fleet)
	for row in _rows(snapshot.get("nodes")):
		var host := Host.new()
		host.name = str(row.get("name", ""))
		host.arch = str(row.get("arch", ""))
		host.partition = str(row.get("partition", ""))
		host.state = normalize_state(str(row.get("state", "")))
		host.cpus_alloc = _count(row.get("cpus_alloc"))
		host.cpus_total = _count(row.get("cpus_total"))
		for id in row.get("jobs") if row.get("jobs") is Array else []:
			host.job_ids.append(str(id))
		if row.has("building"):
			host.building = _names(row.get("building"))
			host.building_more = _count(row.get("building_more"))
			host.building_kind = str(row.get("building_kind", "live" if not host.building.is_empty() else "none"))
		host.activity = str(row.get("activity", ""))
		host.activity_kind = str(row.get("activity_kind", ""))
		host.disk_pct = clampi(_count(row.get("disk_pct")), 0, 100) if row.get("disk_pct") is float or row.get("disk_pct") is int else -1
		if host.name:
			fleet.hosts.append(host)
	fleet.topology.labels = labels_of(fleet.hosts)
	for row in _rows(snapshot.get("jobs")):
		var job := Job.new()
		job.id = str(row.get("id", ""))
		job.name = str(row.get("name", ""))
		job.partition = str(row.get("partition", ""))
		job.node = str(row.get("node", ""))
		job.state = str(row.get("state", "")).to_lower()
		job.elapsed_s = float(row.get("elapsed_s")) if row.get("elapsed_s") is float or row.get("elapsed_s") is int else 0.0
		job.user = str(row.get("user", ""))
		job.cpus = _count(row.get("cpus"))
		job.mem_mb = _count(row.get("mem_mb"))
		job.reason = str(row.get("reason", ""))
		job.wait_s = float(row.get("wait_s")) if row.get("wait_s") is float or row.get("wait_s") is int else 0.0
		job.submitted = str(row.get("submitted", ""))
		job.priority = _count(row.get("priority"))
		job.queued = row.has("reason") or row.has("wait_s")
		if row.has("building"):
			job.building = _names(row.get("building"))
			job.building_more = _count(row.get("building_more"))
			job.building_kind = str(row.get("building_kind", "live" if not job.building.is_empty() else "none"))
			job.log_bytes = _count(row.get("log_bytes"))
		job.activity = str(row.get("activity", ""))
		job.activity_kind = str(row.get("activity_kind", ""))
		for entry in _rows(row.get("evaluations")):
			var evaluation := str(entry.get("id", ""))
			if evaluation:
				job.evaluations.append({"id": evaluation, "build": str(entry.get("build", "")), "name": str(entry.get("name", "")),
					"shared": entry.get("shared", false) is bool and entry.get("shared", false)})
		if job.id:
			fleet.jobs.append(job)
	fleet.substitutions = substitutions_of(snapshot.get("substitutions"))
	fleet.substitutions_unresolved = _count(snapshot.get("substitutions_unresolved"))
	fleet.cached = cached_of(snapshot.get("cached"))
	fleet.evaluations = evaluations_of(snapshot.get("evaluations"))
	var lean: Variant = snapshot.get("lean", false)
	fleet.lean = lean is bool and lean
	for row in _rows(snapshot.get("substitution_sources")):
		var source := str(row.get("source", ""))
		if source:
			fleet.substitution_sources.append({"source": source, "kind": str(row.get("kind", "")).to_lower(), "count": _count(row.get("count"))})
	for row in _rows(snapshot.get("merge_queues")):
		var queue := Queue.new()
		queue.project = str(row.get("project", ""))
		queue.project_display = str(row.get("project_display", ""))
		queue.repo = str(row.get("repo", ""))
		queue.repository = str(row.get("repository", ""))
		queue.branch = str(row.get("branch", ""))
		queue.label = str(row.get("label", queue.project if queue.project else queue.repo))
		queue.tasks = _names(row.get("tasks"))
		queue.pr_tasks = _pr_tasks(row.get("pr_tasks"))
		for entry in _rows(row.get("entries")):
			queue.entries.append(_queue_entry(entry))
		queue.entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["position"] < b["position"])
		for gone in _rows(row.get("left")):
			queue.left.append(_departure(gone))
		queue.total = maxi(_count(row.get("total")), queue.entries.size())
		queue.polled_at = str(row.get("polled_at", ""))
		queue.age_s = float(row.get("age_s")) if row.get("age_s") is float or row.get("age_s") is int else -1.0
		queue.error = str(row.get("error", ""))
		queue.known = row.get("known", false) is bool and row.get("known", false)
		if queue.repo:
			fleet.queues.append(queue)
	fleet.hosts.sort_custom(func(a: Host, b: Host) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	return fleet


## The labels of the hosts, for the topology's name-based stand-in (Topology.guess): their
## partitions in order of first sight, then their pools (`arch`) not already among them.
static func labels_of(p_hosts: Array[Host]) -> Array[String]:
	var result: Array[String] = []
	for host in p_hosts:
		if host.partition and host.partition not in result:
			result.append(host.partition)
	for host in p_hosts:
		var pool := FleetMoons.pool_label(host.arch)
		if pool and pool not in result:
			result.append(pool)
	return result


## The feed's substitution rows (dictionaries) as Substitution objects, a row without a build dropped.
static func substitutions_of(list: Variant) -> Array[Substitution]:
	var result: Array[Substitution] = []
	for row in _rows(list):
		var substitution := Substitution.new()
		substitution.build = str(row.get("build", ""))
		substitution.derivation = str(row.get("derivation", ""))
		substitution.name = str(row.get("name", ""))
		substitution.at = str(row.get("at", ""))
		substitution.source = str(row.get("source", ""))
		substitution.kind = str(row.get("kind", "")).to_lower()
		substitution.via = str(row.get("via", ""))
		substitution.cache_id = str(row.get("cache_id", ""))
		substitution.method = str(row.get("method", "")).to_lower()
		substitution.label = str(row.get("label", ""))
		substitution.host = str(row.get("host", ""))
		substitution.job = str(row.get("job", ""))
		substitution.system = str(row.get("system", ""))
		substitution.worker = _text(row.get("worker"))
		substitution.dispatched_job = _text(row.get("dispatched_job"))
		substitution.signed_by = _names(row.get("signed_by"))
		if substitution.build:
			result.append(substitution)
	return result


static func _text(value: Variant) -> String:
	return value if value is String else ""


## The feed's cached rows as Cached objects, a row without a build dropped.
static func cached_of(list: Variant) -> Array[Cached]:
	var result: Array[Cached] = []
	for row in _rows(list):
		var entry := Cached.new()
		entry.build = str(row.get("build", ""))
		entry.derivation = str(row.get("derivation", ""))
		entry.at = str(row.get("at", ""))
		entry.cache = str(row.get("cache", ""))
		if entry.build:
			result.append(entry)
	return result


## The feed's evaluation rows as EvaluationStatus objects, a row without an id or a status dropped.
static func evaluations_of(list: Variant) -> Array[EvaluationStatus]:
	var result: Array[EvaluationStatus] = []
	for row in _rows(list):
		var status := EvaluationStatus.new()
		status.id = str(row.get("id", ""))
		status.status = str(row.get("status", "")).to_lower()
		status.at = str(row.get("at", ""))
		if status.id and status.status:
			result.append(status)
	return result


## The feed's URL asking for a lean document: `lean=1` joins the query.
static func lean_url(url: String) -> String:
	return url + ("&" if "?" in url else "?") + "lean=1"


## A route beside the feed's (`/substitutions` beside `/fleet`): the query dropped, the last path segment replaced.
static func sibling_url(url: String, name: String) -> String:
	var path := url.get_slice("?", 0).rstrip("/")
	var cut := path.rfind("/")
	return (path.left(cut) if cut > path.find("://") + 2 else path) + "/" + name


## The feed's `pr_tasks` of a queue: the pull request's number (a string) -> its task's name and
## id, the task's latest evaluation and its display name, every field a string; a row that is no
## dictionary is dropped.
static func _pr_tasks(raw: Variant) -> Dictionary:
	var result := {}
	if not raw is Dictionary:
		return result
	for number in raw:
		var pr: Variant = raw[number]
		if pr is Dictionary:
			result[str(number)] = {"task": str(pr.get("task", "")), "task_id": str(pr.get("task_id", "")),
				"evaluation": str(pr.get("evaluation", "")), "display": str(pr.get("task_display", ""))}
	return result


## One queue entry as the feed serves it, every field typed and present.
static func _queue_entry(row: Dictionary) -> Dictionary:
	var checks: Variant = row.get("checks")
	var failed := PackedStringArray()
	if checks is Dictionary:
		failed = _names(checks.get("failed"))
	return {"id": str(row.get("id", "")), "position": _count(row.get("position")), "number": _count(row.get("number")),
		"title": str(row.get("title", "")), "url": str(row.get("url", "")), "author": str(row.get("author", "")), "branch": str(row.get("branch", "")),
		"draft": row.get("draft", false) is bool and row.get("draft", false), "state": str(row.get("state", "")).to_upper(), "word": str(row.get("word", "")),
		"enqueued_at": str(row.get("enqueued_at", "")), "age_s": _count(row.get("age_s")) if row.get("age_s") is float or row.get("age_s") is int else -1,
		"eta_s": _count(row.get("eta_s")) if row.get("eta_s") is float or row.get("eta_s") is int else -1,
		"jump": row.get("jump", false) is bool and row.get("jump", false), "solo": row.get("solo", false) is bool and row.get("solo", false),
		"stack": str(row.get("stack", "")), "head": str(row.get("head", "")),
		"checks": {"state": str(checks.get("state", "")) if checks is Dictionary else "", "failed": failed,
			"pending": _count(checks.get("pending")) if checks is Dictionary else 0, "passed": _count(checks.get("passed")) if checks is Dictionary else 0,
			"total": _count(checks.get("total")) if checks is Dictionary else 0},
		"task": str(row.get("task", "")), "task_id": str(row.get("task_id", "")), "evaluation": str(row.get("evaluation", ""))}


## A departed entry of the feed's `left` list: the pull request's number and title, its last state
## and word in the queue, its place, task and evaluation, when it left, and what became of it:
## `merged` (true only when the bridge read the pull request merged), `pr_state` (merged, closed,
## open, unknown), `merged_at`, and `error` when the read failed.
static func _departure(row: Dictionary) -> Dictionary:
	var merged: Variant = row.get("merged", false)
	return {"number": _count(row.get("number")), "title": str(row.get("title", "")), "state": str(row.get("state", "")).to_upper(), "word": str(row.get("word", "")),
		"position": _count(row.get("position")), "task": str(row.get("task", "")), "evaluation": str(row.get("evaluation", "")), "left_at": str(row.get("left_at", "")),
		"merged": merged is bool and merged, "pr_state": str(row.get("pr_state", "unknown")), "merged_at": str(row.get("merged_at", "")), "error": str(row.get("error", ""))}


## The merge queue of a repository (`owner/name`), null when the feed serves none.
func queue_of(repo: String) -> Queue:
	for queue in queues:
		if queue.repo == repo:
			return queue
	return null


static func normalize_state(raw: String) -> String:
	var state := raw.to_lower().rstrip(STATE_SUFFIXES)
	if state in STATES:
		return state
	if state.begins_with("alloc") or state.begins_with("comp"):
		return "allocated"
	if state.begins_with("drain"):
		return "drain"
	for prefix in ["fail", "unk", "error", "inval"]:
		if state.begins_with(prefix):
			return "down"
	return "other"


## Hosts grouped by architecture: [{"arch": String, "hosts": Array}], named architectures first, then unknown.
## The hosts by architecture, built once per snapshot (a snapshot's hosts do not change once
## parsed; one that grows afterwards, as in a test, starts the cache over).
func groups() -> Array[Dictionary]:
	if _groups_for == hosts.size():
		return _groups
	var by_arch := {}
	for host in hosts:
		if not by_arch.has(host.arch):
			by_arch[host.arch] = []
		by_arch[host.arch].append(host)
	var archs := by_arch.keys()
	archs.sort_custom(func(a: String, b: String) -> bool: return b.is_empty() if a.is_empty() != b.is_empty() else a < b)
	var result: Array[Dictionary] = []
	for arch in archs:
		result.append({"arch": arch, "hosts": by_arch[arch]})
	_groups = result
	_groups_for = hosts.size()
	return result


func counts() -> Dictionary:
	var result := {}
	for host in hosts:
		result[host.state] = result.get(host.state, 0) + 1
	return result


func running_jobs() -> Array[Job]:
	return jobs.filter(func(job: Job) -> bool: return job.state == "running")


func pending_jobs() -> int:
	return jobs.filter(func(job: Job) -> bool: return job.state == "pending").size()


## The running jobs on a host (by the host's job ids or the job's node), in the feed's order. The
## index over every host is built on the first ask and kept for the snapshot: the band, the moon
## overlay and the moons ask for every host every frame, and a filter per host per frame was the
## costliest thing in a frame at fleet scale.
func jobs_on(host: Host) -> Array[Job]:
	var counts := Vector2i(hosts.size(), jobs.size())
	if counts != _jobs_index_for:
		_jobs_index_for = counts
		_jobs_by_host = {}
		var hosts_by_job := {}
		for other in hosts:
			_jobs_by_host[other.name] = [] as Array[Job]
			for id in other.job_ids:
				if not hosts_by_job.has(id):
					hosts_by_job[id] = []
				hosts_by_job[id].append(other.name)
		for job in jobs:
			if job.state != "running":
				continue
			var names: Array = hosts_by_job.get(job.id, []).duplicate()
			if _jobs_by_host.has(job.node) and job.node not in names:
				names.append(job.node)
			for name in names:
				_jobs_by_host[name].append(job)
	if _jobs_by_host.has(host.name):
		return _jobs_by_host[host.name]
	return jobs.filter(func(job: Job) -> bool: return job.state == "running" and (job.id in host.job_ids or job.node == host.name))


func summary() -> String:
	var parts := PackedStringArray()
	var by_state := counts()
	for state in STATES:
		if by_state.has(state):
			parts.append("%d %s" % [by_state[state], state])
	var pending := pending_jobs()
	var load := "%d running" % running_jobs().size() + (", %d pending" % pending if pending else "")
	if hosts.is_empty():
		return "no nodes in the fleet" + (" · %d pending" % pending if pending else "")
	return "%d nodes: %s · %s" % [hosts.size(), ", ".join(parts) if parts else "none", load]


static func elapsed_text(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	if total < 60:
		return "<1m"
	if total < 3600:
		return "%dm" % (total / 60)
	if total < 86400:
		return "%dh %02dm" % [total / 3600, (total % 3600) / 60]
	return "%dd %dh" % [total / 86400, (total % 86400) / 3600]


## Last " - " segment of a job name, without a leading Nix store hash and a ".drv" suffix.
static func short_name(name: String) -> String:
	var short := name.get_slice(NAME_SEPARATOR, name.get_slice_count(NAME_SEPARATOR) - 1).strip_edges()
	if short.length() > STORE_HASH + 1 and short[STORE_HASH] == "-" and not " " in short.left(STORE_HASH):
		short = short.substr(STORE_HASH + 1)
	return short.trim_suffix(".drv")


static func _rows(list: Variant) -> Array:
	return list.filter(func(row): return row is Dictionary) if list is Array else []


static func _seconds(value: Variant) -> float:
	return maxf(float(value), 0.0) if value is float or value is int else 0.0


static func _count(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


static func _names(value: Variant) -> PackedStringArray:
	var names := PackedStringArray()
	for name in value if value is Array else []:
		if name is String and name:
			names.append(name)
	return names

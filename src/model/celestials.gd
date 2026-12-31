# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Celestials
extends RefCounted
## Every selectable body as a list: the server, the Gradient workers, the fleet moons, the
## evaluations, the caches, the substituter beacons and, behind a filter so thousands of dots do
## not flood it, the builds. One row per body: kind, name, state, a one-line detail, and the
## instance type of a body that runs on a machine the feed names. A query of words narrows the
## list (every word must appear in the row, its type and its type family's word among it;
## `kind:moon` keeps one kind), and a cursor walks it. Pure, no nodes.

## Kinds in the order the list shows them.
const KINDS := ["sun", "worker", "exec", "moon", "evaluation", "queue", "ship", "cache", "beacon", "build"]
## What each kind is, in the operator's words.
const LABELS := {"sun": "server", "worker": "worker", "exec": "exec job", "moon": "slurm node", "evaluation": "evaluation", "queue": "merge queue", "ship": "pull request", "cache": "binary cache", "beacon": "substituter", "build": "build"}
## What a cache is for, by where it stands: the instance's own (finished builds go there) or an
## upstream the instance fetches from. A source of the instance's own kind seen through the feed is
## labelled a binary cache too, never a substituter.
const ROLES := {"cache": "the instance's binary cache: finished builds are pushed here", "upstream": "upstream substituter: paths fetched from here", "store": "a worker's own store: paths fetched from it"}
## Builds listed at most, and only while a query narrows them.
const BUILD_CAP := 200
## The states an evaluation's detail names first.
const STATE_ORDER := ["building", "queued", "created", "substituted", "completed", "failed", "dependency_failed", "aborted", "timeout", "skipped"]


class Entry:
	var kind := ""
	var id := ""
	var name := ""
	var state := ""
	var detail := ""
	## What the body is called (the kind's label, or a cache's role for a source of the instance's own).
	var label := ""
	## What a cache is for, in a sentence ("" for every other body).
	var role := ""
	## The body's colour in the view (its state's, its pool's, its kind's).
	var color := Color.WHITE
	## The instance type the body runs on ("" when the feed names none) and its vcpus (0 unknown).
	var machine := ""
	var vcpu := 0

	func row() -> PackedStringArray:
		return PackedStringArray([kind, name, state, detail])

	func haystack() -> String:
		var text := "%s %s %s %s %s" % [kind, label, name, state, detail]
		if machine:
			text += " %s %s %s" % [machine, WorkerFacts.short_type(machine), MachineTypes.family_word(machine)]
		return text.to_lower()

	## The chip the body's plate wears: {tone, size_class}; {} without a type.
	func chip() -> Dictionary:
		return {"tone": MachineTypes.tone(machine), "size_class": MachineTypes.size_class(machine, vcpu)} if machine else {}


## The listing: the rows that match the query in kind order, and how many builds the cap hid.
class Listing:
	var rows: Array[Entry] = []
	var hidden_builds := 0
	var builds_total := 0


var query := ""
var cursor := 0


## What a kind is, in the operator's words (the kind itself when unknown).
static func label_of(kind: String) -> String:
	return LABELS.get(kind, kind)


## One name for a body everywhere (the panel's header, its facts, the list): the kind and the
## body's name, the kind once: a name that already starts with it (an unnamed build is
## "build 01a2b5bb") stands alone; the server is just "server".
static func title(kind: String, name: String) -> String:
	return title_of(label_of(kind), name)


## The same from the label a body carries (an entry's `label`): the one place the kind and the
## name are joined.
static func title_of(label: String, name: String) -> String:
	if label == LABELS["sun"]:
		return label
	if name.is_empty():
		return label
	if name.to_lower().begins_with(label.to_lower() + " "):
		return name
	return "%s %s" % [label, name]


## The body's name for the list's name column (next to its kind column): an unnamed body's
## stand-in name ("build 01a2b5bb") loses the kind word, a given name stays whole.
static func short_name(kind: String, name: String) -> String:
	var label := label_of(kind)
	if kind != "sun" and name.to_lower().begins_with(label.to_lower() + " "):
		var rest := name.substr(label.length() + 1)
		if rest.length() >= 8 and rest.is_valid_hex_number():
			return rest
	return name


## Every body now, unfiltered, builds included (the caller filters; see list()); `queues` are the
## fleet feed's merge queues (Fleet.Queue), one row each.
static func entries(world: World, moons: FleetMoons, with_builds: bool, queues: Array = []) -> Array[Entry]:
	var result: Array[Entry] = []
	result.append(_sun(world))
	for worker in world.workers.values():
		result.append(_worker(world, worker))
	for job_id in exec_ids(world):
		result.append(_exec(world, job_id))
	if moons:
		for moon in moons.ordered():
			result.append(_moon(moon, moons.color_of(moon)))
	for evaluation in world.evaluations.values():
		result.append(_evaluation(world, evaluation))
	for queue in queues:
		if queue is Fleet.Queue:
			result.append(_queue(queue))
			for entry in queue.entries:
				result.append(_ship(queue, entry))
	for cache in world.caches.values():
		result.append(_cache(world, cache))
	for beacon in world.substituters.ordered():
		result.append(_beacon(beacon))
	if with_builds:
		for evaluation in world.evaluations.values():
			for build in evaluation.builds.values():
				result.append(_build(world, evaluation, build))
	result.sort_custom(func(a: Entry, b: Entry) -> bool:
		var ka := KINDS.find(a.kind)
		var kb := KINDS.find(b.kind)
		return ka < kb if ka != kb else a.name.naturalnocasecmp_to(b.name) < 0)
	return result


## The key of a body in `machines` (list()).
static func machine_key(kind: String, id: String) -> String:
	return kind if kind == "sun" else "%s/%s" % [kind, id]


## The rows for the query: builds join only while a query narrows them, at most BUILD_CAP.
## `machines` names the instance type of the bodies that run on one: machine_key -> {type, vcpu}.
static func list(world: World, moons: FleetMoons, query_: String, queues: Array = [], machines: Dictionary = {}) -> Listing:
	var listing := Listing.new()
	var words := words_of(query_)
	var with_builds := not words.is_empty()
	for entry in entries(world, moons, with_builds, queues):
		var on: Dictionary = machines.get(machine_key(entry.kind, entry.id), {}) if not machines.is_empty() else {}
		entry.machine = str(on.get("type", ""))
		entry.vcpu = int(on.get("vcpu", 0))
		if not matches(entry, words):
			continue
		if entry.kind == "build":
			listing.builds_total += 1
			if listing.builds_total > BUILD_CAP:
				listing.hidden_builds += 1
				continue
		listing.rows.append(entry)
	return listing


## One body by kind and id (a build's id is evaluation/build), as its list row; null when it is
## not there now.
static func describe(world: World, moons: FleetMoons, kind: String, id: String, queues: Array = []) -> Entry:
	match kind:
		"queue":
			for queue in queues:
				if queue is Fleet.Queue and queue.repo == id:
					return _queue(queue)
		"ship":
			for queue in queues:
				if queue is Fleet.Queue and queue.repo == QueueBodies.repo_of(id):
					for entry in queue.entries:
						if int(entry.get("number", 0)) == QueueBodies.number_of(id):
							return _ship(queue, entry)
		"sun":
			return _sun(world)
		"worker":
			return _worker(world, world.workers[id]) if world.workers.has(id) else null
		"exec":
			return _exec(world, id) if world.exec_jobs.has(id) or VmMoons.moon_of(world, id) else null
		"moon":
			if moons:
				for moon in moons.ordered():
					if moon.name == id:
						return _moon(moon, moons.color_of(moon))
		"evaluation":
			return _evaluation(world, world.evaluations[id]) if world.evaluations.has(id) else null
		"cache":
			return _cache(world, world.caches[id]) if world.caches.has(id) else null
		"beacon":
			return _beacon(world.substituters.entries[id]) if world.substituters.entries.has(id) else null
		"build":
			var evaluation_id := id.get_slice("/", 0)
			var build_id := id.get_slice("/", 1)
			if world.evaluations.has(evaluation_id) and world.evaluations[evaluation_id].builds.has(build_id):
				var evaluation: Bodies.Evaluation = world.evaluations[evaluation_id]
				return _build(world, evaluation, evaluation.builds[build_id])
	return null


## The read-only facts of a body, one line each: what it is, its state, its detail, its id; a
## substituter adds its stats; with the fleet, a slurm node names the worker that dispatches to it
## and its partition's gate numbers, a dispatching worker its partition and those numbers, an exec
## host its gate's.
static func facts(world: World, entry: Entry, fleet: Fleet = null, moons: FleetMoons = null, links: BuildLinks = null) -> PackedStringArray:
	var lines := PackedStringArray()
	if entry == null:
		return lines
	lines.append(title_of(entry.label, entry.name))
	if entry.role:
		lines.append(entry.role)
	if entry.state:
		lines.append("state: %s" % entry.state)
	if entry.detail:
		lines.append(entry.detail)
	if entry.id and entry.id != entry.name:
		lines.append("id: %s" % entry.id)
	if entry.kind == "beacon" and world.substituters.entries.has(entry.id):
		for line in Substituters.tooltip(world.substituters.entries[entry.id]):
			if not line["text"] in lines:
				lines.append(line["text"])
	if entry.kind == "cache":
		for source in world.substituters.folded_into(entry.id):
			for line in Substituters.tooltip(source):
				if not line["text"] in lines:
					lines.append(line["text"])
	if fleet and entry.kind == "sun" and fleet.dispatch.known:
		lines.append("runs on: %s · %d vcpu · %s GiB · %s" % [fleet.dispatch.instance_type, fleet.dispatch.vcpu, String.num(fleet.dispatch.mem_gb, 1).trim_suffix(".0"), Dispatch.price_text(fleet.dispatch.usd_h)])
		if fleet.dispatch.pending():
			lines.append("requested: %s (pending)" % fleet.dispatch.requested)
	if fleet and entry.kind in ["worker", "moon"]:
		var type := fleet.machine_types.worker_type(world, fleet, entry.id) if entry.kind == "worker" else (fleet.machine_types.host_type(fleet, moons.moons[entry.id].host) if moons and moons.moons.has(entry.id) else "")
		if type:
			var plate := fleet.machine_types.plate(type, "", moons.moons[entry.id].host.cpus_total if entry.kind == "moon" else 0)
			lines.append("runs on: %s" % " · ".join(Array(plate["tip"])))
	if fleet and (fleet.topology.known() or not fleet.topology.labels.is_empty()):
		if entry.kind == "moon":
			lines.append_array(moon_facts(world, fleet, moons, entry.id))
		elif entry.kind == "worker":
			lines.append_array(worker_facts(world, fleet, moons, entry.id))
	if links:
		lines.append_array(link_facts(world, links, entry.kind, entry.id))
	return lines


## How many nodes or evaluations the link facts name before counting the rest, and how long an
## evaluation's title may run in its row.
const LINK_ROWS := 6
const LINK_TITLE := 30
const LINK_TAG := 8


## `building on: x86-0, x86-3 +2` for an evaluation (the nodes by name, LINK_ROWS of them, the
## rest counted) and, for a slurm node, a heading `building for:` over a row per evaluation
## (evaluation_row: the pull request's number, the title cut, the id short, in columns; LINK_ROWS
## rows, then `+N more`), from the activity links; nothing without any. Never one line of
## names: the rows read in a hover box and on a card.
static func link_facts(world: World, links: BuildLinks, kind: String, id: String) -> PackedStringArray:
	var lines := PackedStringArray()
	if kind == "evaluation":
		var nodes := links.nodes_of(id)
		if not nodes.is_empty():
			var shown := nodes.slice(0, LINK_ROWS)
			var rest := nodes.size() - shown.size()
			lines.append("building on: " + ", ".join(shown) + (" +%d" % rest if rest > 0 else ""))
	elif kind == "moon":
		var ids := links.evaluations_of(id)
		if not ids.is_empty():
			lines.append("building for:")
			for evaluation_id in ids.slice(0, LINK_ROWS):
				var evaluation: Bodies.Evaluation = world.evaluations.get(evaluation_id) if world else null
				lines.append(evaluation_row(evaluation_name(world, evaluation) if evaluation else "", evaluation_id))
			if ids.size() > LINK_ROWS:
				lines.append("+%d more" % (ids.size() - LINK_ROWS))
	return lines


## One evaluation as a row of aligned columns: its pull request's number (`PR 1204`, from a
## label `PR 1204 - title`; blank without one), its title cut to LINK_TITLE glyphs with an
## ellipsis, its id's first eight characters: `PR 1204   feat: poll the weather buoy f…  0193f00a`.
static func evaluation_row(label: String, id: String) -> String:
	var tag := ""
	var title := label.strip_edges()
	var found := RegEx.create_from_string("^(PR \\d+)\\s*[-:·]\\s*(.*)$").search(title)
	if found:
		tag = found.get_string(1)
		title = found.get_string(2).strip_edges()
	if title.length() > LINK_TITLE:
		title = title.left(LINK_TITLE - 1).rstrip(" ") + "…"
	return "%s  %s  %s" % [tag.rpad(LINK_TAG), title.rpad(LINK_TITLE), id.left(8)]


## A slurm node's place in the fleet: its partition, the worker it orbits (or that none is known:
## it orbits the server), the partition's gate numbers or why they are missing.
static func moon_facts(world: World, fleet: Fleet, moons: FleetMoons, name: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var moon: FleetMoons.Moon = moons.moons.get(name) if moons else null
	if moon == null:
		return lines
	var partition := FleetMoons.label_of(moon)
	lines.append("partition: %s" % partition)
	var parent := moons.dispatcher_of(moon)
	if parent.is_empty():
		var ids: Array = fleet.topology.parents(world).get(partition, [])
		parent = str(ids[0]) if not ids.is_empty() else ""
	if parent and world.workers.has(parent):
		lines.append("dispatcher: %s" % title("worker", world.worker_label(world.workers[parent])))
	else:
		lines.append("dispatcher: none known (orbits the server)")
	lines.append_array(gate_facts(fleet, "slurm", partition))
	return lines


## A worker's place in the fleet: the partition it dispatches into with its nodes (and how many
## of them orbit it when it shares the partition), or the exec host it is, and that gate's
## numbers; nothing for any other worker.
static func worker_facts(world: World, fleet: Fleet, moons: FleetMoons, id: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var role := fleet.topology.role_of(id, world)
	match role["role"]:
		Topology.ROLE_DISPATCHER:
			var nodes := 0
			var busy := 0
			var here := 0
			if moons:
				for moon in moons.moons.values():
					if moon.gone or FleetMoons.label_of(moon) != role["which"]:
						continue
					nodes += 1
					busy += 1 if moon.jobs > 0 else 0
					here += 1 if moon.parent == id else 0
			var line := "dispatches to: partition %s (%d nodes · %d busy)" % [role["which"], nodes, busy]
			var sharing: Array = fleet.topology.parents(world).get(role["which"], [])
			if sharing.size() > 1:
				line += " · %d orbit here" % here
			lines.append(line)
			lines.append_array(gate_facts(fleet, "slurm", role["which"]))
		Topology.ROLE_EXEC_HOST:
			lines.append("exec host: %s" % role["which"])
			lines.append_array(gate_facts(fleet, "exec", role["which"]))
	return lines


## A gate's numbers for one partition or host, or the one line that says why there are none.
static func gate_facts(fleet: Fleet, kind: String, which: String) -> PackedStringArray:
	var status := fleet.topology.status(kind)
	var numbers := fleet.topology.numbers(kind, which)
	if status and numbers.is_empty():
		return PackedStringArray(["gate: %s" % status])
	var lines := Topology.lines(kind, numbers)
	if lines.is_empty():
		lines.append("gate: no numbers for %s" % which)
	if status:
		lines.append("gate: %s" % status)
	return lines


static func words_of(query_: String) -> PackedStringArray:
	return query_.to_lower().split(" ", false)


## Every word must appear in the row's text; `kind:x` keeps the kinds that start with x.
static func matches(entry: Entry, words: PackedStringArray) -> bool:
	var text := entry.haystack()
	for word in words:
		if word.begins_with("kind:"):
			if not entry.kind.begins_with(word.substr(5)):
				return false
		elif not text.contains(word):
			return false
	return true


## The cursor moved by `delta` rows, wrapping, over `count` rows.
func move(delta: int, count: int) -> int:
	cursor = posmod(cursor + delta, count) if count > 0 else 0
	return cursor


func clamp_cursor(count: int) -> int:
	cursor = clampi(cursor, 0, maxi(count - 1, 0))
	return cursor


static func worker_detail(worker: Bodies.Worker) -> String:
	var parts := PackedStringArray()
	if worker.cpu != null:
		parts.append("cpu %d%%" % roundi(float(worker.cpu)))
	if worker.network != null:
		parts.append("net %s" % str(worker.network))
	if worker.offline_seconds > 0.0:
		parts.append("offline %ds" % int(worker.offline_seconds))
	return " · ".join(parts)


static func evaluation_name(world: World, evaluation: Bodies.Evaluation) -> String:
	if evaluation.label:
		return evaluation.label
	return world.names.get(evaluation.id, "evaluation %s" % evaluation.id.substr(0, 8))


## `12 builds · 3 building · 2 queued`: the counts in STATE_ORDER, the first three states that have any.
static func evaluation_detail(evaluation: Bodies.Evaluation) -> String:
	var parts := PackedStringArray(["%d builds" % evaluation.builds.size()])
	var named := 0
	for state in STATE_ORDER:
		var count := int(evaluation.state_counts.get(state, 0))
		if count > 0 and named < 3:
			parts.append("%d %s" % [count, state])
			named += 1
	return " · ".join(parts)


static func _sun(world: World) -> Entry:
	return _entry("sun", "", world.title, "server", "%d workers · %d evaluations · %d caches" % [world.workers.size(), world.evaluations.size(), world.caches.size()], Palette.kind("sun"))


## The exec jobs the world knows: the ones in the feed and the lit guests' (a guest lit before its
## job's event has only the moon).
static func exec_ids(world: World) -> Array[String]:
	var ids: Array[String] = []
	for job_id in world.exec_jobs.keys():
		ids.append(str(job_id))
	for moon in world.vms.values():
		if moon.lit and moon.job_id and not ids.has(moon.job_id):
			ids.append(moon.job_id)
	return ids


static func _exec(world: World, job_id: String) -> Entry:
	var job: Effects.ExecJobChanged = world.exec_jobs.get(job_id)
	var moon := VmMoons.moon_of(world, job_id)
	var state: String = job.state if job else ("running" if moon and moon.lit else "warm")
	var worker: Bodies.Worker = world.workers.get(moon.worker_id) if moon else null
	var detail := ("on " + world.worker_label(worker)) if worker else "no guest yet"
	var evaluation: Bodies.Evaluation = world.evaluations.get(job.evaluation_id) if job else null
	if evaluation:
		detail += " · in " + evaluation_name(world, evaluation)
	return _entry("exec", job_id, world.names.get(job_id, "exec %s" % job_id.trim_prefix("exec:").left(8)), state, detail, ExecFacts.state_color(state))


static func _worker(world: World, worker: Bodies.Worker) -> Entry:
	var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	return _entry("worker", worker.id, world.worker_label(worker), state, worker_detail(worker), Palette.kind("worker") if worker.connected else Palette.TONES["bad"])


static func _moon(moon: FleetMoons.Moon, color: Color = Palette.kind("moon")) -> Entry:
	var host: Fleet.Host = moon.host
	var detail := "%d/%d cpus · %d jobs" % [host.cpus_alloc, host.cpus_total, host.job_ids.size()] if host else ""
	if host and host.activity:
		detail += " · " + host.activity
	return _entry("moon", moon.name, moon.name, moon.state, detail, color)


static func _evaluation(world: World, evaluation: Bodies.Evaluation) -> Entry:
	var detail := evaluation_detail(evaluation)
	var tag := EvaluationNaming.tag_of(evaluation.task_name, evaluation.task_display) if evaluation.described else ""
	if tag:
		detail = "%s · %s" % [tag, detail]
	return _entry("evaluation", evaluation.id, evaluation_name(world, evaluation), evaluation.phase, detail, Palette.state(evaluation.phase) if Palette.STATES.has(evaluation.phase) else Palette.kind("evaluation"))


## A merge queue: its project as the name, the depth as the state, the head entry as the detail
## (or the feed's error), in the head entry's colour.
## A queued pull request as a body: the ship waiting in line at its queue's gate.
static func _ship(queue: Fleet.Queue, entry: Dictionary) -> Entry:
	var number := int(entry.get("number", 0))
	var state := str(entry.get("state", ""))
	var word := str(entry.get("word", "")) if str(entry.get("word", "")) else state.to_lower()
	var detail := "%s · %d/%d" % [queue.label if queue.label else queue.repo, int(entry.get("position", 0)), maxi(queue.total, queue.entries.size())]
	if str(entry.get("author", "")):
		detail += " · %s" % str(entry.get("author", ""))
	var age := int(entry.get("age_s", -1))
	if age >= 0:
		detail += " · queued %s" % ("%dh %dm" % [age / 3600, (age % 3600) / 60] if age >= 3600 else "%dm" % (age / 60))
	return _entry("ship", QueueBodies.ship_id(queue.repo, number), "#%d %s" % [number, str(entry.get("title", ""))], word, detail, QueueFacts.color_of(state))


static func _queue(queue: Fleet.Queue) -> Entry:
	var head: Dictionary = queue.entries[0] if not queue.entries.is_empty() else {}
	var state := "not read"
	if queue.known:
		state = "%d queued" % queue.total if queue.total > 0 else "empty"
	elif queue.error:
		state = "error"
	var detail := "%s · " % queue.branch
	if not head.is_empty():
		detail += "head #%d %s · %s" % [int(head.get("number", 0)), str(head.get("word", "")), str(head.get("title", "")).left(40)]
	elif queue.error:
		detail += queue.error.left(60)
	else:
		detail += "no entry"
	var color := QueueFacts.color_of(str(head.get("state", ""))) if not head.is_empty() else (Palette.kind("queue") if queue.known else Palette.TONES["bad"])
	return _entry("queue", queue.repo, queue.label if queue.label else queue.repo, state, detail, color)


static func _cache(world: World, cache: Bodies.Cache) -> Entry:
	var detail := ""
	var fetched := world.substituters.folded_count(cache.id)
	if fetched > 0:
		detail = "×%d substituted from here" % fetched
	var entry := _entry("cache", cache.id, world.cache_label(cache), "cache", detail, Palette.kind("cache"))
	entry.role = ROLES["cache"]
	return entry


## A source of substitutions: an upstream is a substituter, a cache of the instance's own seen
## through the feed is a binary cache (the same words as the satellite it stands for).
static func _beacon(beacon: Substituters.Entry) -> Entry:
	var detail := "×%d" % maxi(beacon.count, beacon.total)
	if not beacon.recent.is_empty():
		detail += " · last " + beacon.recent[0]
	var entry := _entry("beacon", beacon.id, beacon.display, Substituters.kind_text(beacon.kind), detail, beacon.color)
	if beacon.kind == "cache":
		entry.label = LABELS["cache"]
	entry.role = ROLES.get(beacon.kind, "")
	return entry


static func _build(world: World, evaluation: Bodies.Evaluation, build: Bodies.Build) -> Entry:
	return _entry("build", "%s/%s" % [evaluation.id, build.id], world.names.get(build.id, "build %s" % build.id.substr(0, 8)), build.state, "in " + evaluation_name(world, evaluation), Palette.state(build.state))


static func _entry(kind: String, id: String, name: String, state: String, detail: String, color: Color = Color.WHITE) -> Entry:
	var entry := Entry.new()
	entry.kind = kind
	entry.id = id
	entry.name = name
	entry.state = state
	entry.detail = detail
	entry.label = label_of(kind)
	entry.color = color
	return entry

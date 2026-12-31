# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Federation
extends RefCounted
## A federated instance as a feed carries it (its `federation` object, or a document that is
## one): one dispatcher that hands evaluations out and keeps the cache, and an instance of its
## own on every node, a small server with its own worker on the same node. An instance says what
## it holds (its evaluations and their builds, what it builds now, its queue), what it pushes to
## the dispatcher's cache, the statistics it sends, and how often it waited for or reused a
## build of another instance; `dedup_events` are those moments, each naming the two instances.
## Unknown without the object.

const CONNECTED := "connected"
const LOST := "lost"
const RECONCILING := "reconciling"
const WAIT := "wait"
const REUSE := "reuse"


class Evaluation:
	var id := ""
	var status := ""
	var queued := 0
	var building := 0
	var done := 0
	var substituted := 0
	var failed := 0

	func total() -> int:
		return queued + building + done + substituted + failed

	## How much of it is over (0..1; 0 for one without builds).
	func progress() -> float:
		var all := total()
		return float(done + substituted + failed) / all if all > 0 else 0.0


class Instance:
	var id := ""
	## The node it runs on (a host of the fleet when the feed has one of that name).
	var node := ""
	## The instance type of that node, when the feed says it (`instance_type`; "" without).
	var instance_type := ""
	var worker_id := ""
	var worker_name := ""
	var worker_connected := true
	## CONNECTED, LOST (the dispatcher hears nothing of it) or RECONCILING (back, catching up).
	var state := CONNECTED
	var last_seen_secs := 0.0
	var evaluations: Array[Evaluation] = []
	## How many builds run on its worker now, and how many wait.
	var building := 0
	var queue_depth := 0
	var claims_held := 0
	## Its pushes to the dispatcher's cache: under way, waiting, done so far, failed attempts.
	var pushing_paths := 0
	var pushing_bytes := 0
	var push_queued := 0
	var pushed_paths := 0
	var pushed_bytes := 0
	var push_failed := 0
	## Its statistics rows: sent so far, and waiting to be sent.
	var rows_sent := 0
	var rows_queued := 0
	## How often it waited for another instance's build, took a build from the cache, built
	## itself, and built because it could not ask (failed open).
	var waits := 0
	var cache_hits := 0
	var built_here := 0
	var failed_open := 0


class DedupEvent:
	var at := 0.0
	var kind := WAIT
	var name := ""
	var waiting := ""
	var building := ""
	## What tells it from every other event.
	var key := ""


var known := false
var generated_at := 0.0
## The dispatcher: whether it is up, its cache's name, and its counts.
var dispatcher_up := true
var cache := ""
var evaluations_dispatched := 0
var claims_open := 0
var statistics_rows := 0
var instances: Array[Instance] = []
var dedup_events: Array[DedupEvent] = []


## Whether a document is a federation's by itself (a feed that serves nothing else).
static func is_document(document: Variant) -> bool:
	return document is Dictionary and document.get("instances") is Array and document.get("dispatcher") is Dictionary


static func parse(document: Variant) -> Federation:
	var federation := Federation.new()
	if not is_document(document) or (document.get("known", true) is bool and not document.get("known", true)):
		return federation
	federation.known = true
	federation.generated_at = _number(document.get("generated_at"))
	var dispatcher: Dictionary = document["dispatcher"]
	federation.dispatcher_up = str(dispatcher.get("state", "up")) == "up"
	federation.cache = str(dispatcher.get("cache", ""))
	federation.evaluations_dispatched = _count(dispatcher.get("evaluations_dispatched"))
	federation.claims_open = _count(dispatcher.get("claims_open"))
	federation.statistics_rows = _count(dispatcher.get("statistics_rows"))
	var seen := {}
	for row in _rows(document.get("instances")):
		var instance := Instance.new()
		instance.id = str(row.get("id", ""))
		if instance.id.is_empty() or seen.has(instance.id):
			continue
		seen[instance.id] = true
		instance.node = str(row.get("node", ""))
		instance.instance_type = str(row.get("instance_type", "")) if row.get("instance_type") is String else ""
		var worker: Variant = row.get("worker")
		if worker is Dictionary:
			instance.worker_id = str(worker.get("id", ""))
			instance.worker_name = str(worker.get("name", ""))
			instance.worker_connected = not (worker.get("connected") is bool and not worker.get("connected"))
		var state := str(row.get("state", CONNECTED))
		instance.state = state if state in [CONNECTED, LOST, RECONCILING] else CONNECTED
		instance.last_seen_secs = _number(row.get("last_seen_secs"))
		for item in _rows(row.get("evaluations")):
			var evaluation := Evaluation.new()
			evaluation.id = str(item.get("id", ""))
			evaluation.status = str(item.get("status", ""))
			var builds: Variant = item.get("builds")
			if builds is Dictionary:
				evaluation.queued = _count(builds.get("queued"))
				evaluation.building = _count(builds.get("building"))
				evaluation.done = _count(builds.get("done"))
				evaluation.substituted = _count(builds.get("substituted"))
				evaluation.failed = _count(builds.get("failed"))
			instance.evaluations.append(evaluation)
		instance.building = _rows(row.get("building")).size()
		instance.queue_depth = _count(row.get("queue_depth"))
		instance.claims_held = _count(row.get("claims_held"))
		var pushes: Variant = row.get("pushes")
		if pushes is Dictionary:
			var flying: Variant = pushes.get("in_flight")
			if flying is Dictionary:
				instance.pushing_paths = _count(flying.get("paths"))
				instance.pushing_bytes = _count(flying.get("bytes"))
			instance.push_queued = _count(pushes.get("queued_paths"))
			instance.pushed_paths = _count(pushes.get("done_paths"))
			instance.pushed_bytes = _count(pushes.get("done_bytes"))
			instance.push_failed = _count(pushes.get("failed_attempts"))
		var statistics: Variant = row.get("statistics")
		if statistics is Dictionary:
			instance.rows_sent = _count(statistics.get("rows_sent"))
			instance.rows_queued = _count(statistics.get("rows_queued"))
		var dedup: Variant = row.get("dedup")
		if dedup is Dictionary:
			instance.waits = _count(dedup.get("waits"))
			instance.cache_hits = _count(dedup.get("cache_hits"))
			instance.built_here = _count(dedup.get("built_here"))
			instance.failed_open = _count(dedup.get("failed_open"))
		federation.instances.append(instance)
	for row in _rows(document.get("dedup_events")):
		var event := DedupEvent.new()
		event.at = _number(row.get("at"))
		event.kind = REUSE if str(row.get("kind", WAIT)) == REUSE else WAIT
		event.name = str(row.get("name", ""))
		event.waiting = str(row.get("waiting_instance", ""))
		event.building = str(row.get("building_instance", ""))
		if event.waiting.is_empty() or event.building.is_empty() or event.waiting == event.building:
			continue
		event.key = "%s|%s|%s|%s|%s" % [row.get("at", ""), event.kind, row.get("path_hash", event.name), event.waiting, event.building]
		federation.dedup_events.append(event)
	return federation


func instance(id: String) -> Instance:
	for item in instances:
		if item.id == id:
			return item
	return null


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0


static func _rows(list: Variant) -> Array:
	var rows := []
	if list is Array:
		for row in list:
			if row is Dictionary:
				rows.append(row)
	return rows

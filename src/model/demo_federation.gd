# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DemoFederation
extends RefCounted
## The federated act of the built-in scene (`--demo federation`): a made-up federation told as
## a feed's `federation` object. Every host of the scene's fleet runs an instance of its own
## with its own worker (OWN nodes of its own while the fleet has no host). The dispatcher hands
## an evaluation to the instance that holds the fewest every HAND_OUT seconds; an instance
## evaluates it, then builds its packages on its worker, a few at a time, sends a statistics
## row and pushes the output to the dispatcher's cache for each. A package another instance is
## building is waited for and then taken over (a wait, then a reuse). Every LOSS seconds one
## instance drops out of the dispatcher's sight for LOST_FOR seconds, its rows piling up, and
## then catches up for CATCH_UP seconds. Seeded: the same seed plays the same scene. Pure.

const OWN := 4
## The instance type of the act's own nodes (a node on a host of the fleet is that host's machine).
const OWN_TYPE := "c8g.xlarge"
const MOST := 8
const HAND_OUT := 7.0
const HELD := 3
const EVALUATING := 3.0
const SLOTS := 3
const BUILD := Vector2(2.5, 6.0)
const PUSH := 2.0
const LINGER := 4.0
const LOSS := 55.0
const LOST_FOR := 14.0
const CATCH_UP := 7.0
const EVENTS := 60
const PACKAGES := ["bat", "curl", "fd", "file", "flex", "fzf", "gawk", "jq", "lz4", "pigz", "tree", "which", "zstd", "hello", "gzip", "bison"]


class Job:
	var name := ""
	var left := 0.0
	var evaluation: Work


class Work:
	var id := ""
	var status := "evaluating"
	var since := 0.0
	var packages: Array[String] = []
	var building := 0
	var done := 0
	var substituted := 0
	var over := -1.0


class Seat:
	var id := ""
	var node := ""
	var state := Federation.CONNECTED
	var until := 0.0
	var works: Array[Work] = []
	var jobs: Array[Job] = []
	var pushing: Array[float] = []
	var pushed := 0
	var pushed_bytes := 0
	var rows_sent := 0
	var rows_queued := 0
	var waits := 0
	var cache_hits := 0
	var built_here := 0


var time := 0.0
var epoch := 1767225600.0
var nodes: Array[Seat] = []
var events: Array[Dictionary] = []
var dispatched := 0
var granted := 0
var rows := 0
var _random := RandomNumberGenerator.new()
var _next_hand_out := 2.0
var _next_loss := LOSS * 0.5
var _serial := 0


func _init(p_seed: int = 0, p_epoch: float = 1767225600.0) -> void:
	_random.seed = p_seed + 7919
	epoch = p_epoch


## Steps the act by `dt` seconds; `hosts` are the names of the fleet's hosts now.
func advance(dt: float, hosts: Array = []) -> void:
	time += dt
	_seat(hosts)
	if nodes.is_empty():
		return
	if time >= _next_hand_out:
		_next_hand_out = time + HAND_OUT * _random.randf_range(0.7, 1.3)
		_hand_out()
	if time >= _next_loss:
		_next_loss = time + LOSS
		var up := nodes.filter(func(node: Seat) -> bool: return node.state == Federation.CONNECTED)
		if up.size() > 1:
			var node: Seat = up[_random.randi() % up.size()]
			node.state = Federation.LOST
			node.until = time + LOST_FOR
	for node in nodes:
		_step(node, dt)


## One instance per host (MOST at most); OWN nodes of the act's own while there is no host.
func _seat(hosts: Array) -> void:
	var names: Array = hosts.slice(0, MOST)
	if names.is_empty():
		for index in OWN:
			names.append("node-%d" % (index + 1))
	var kept: Array[Seat] = []
	for name in names:
		var found: Seat = null
		for node in nodes:
			if node.node == name:
				found = node
		if found == null:
			found = Seat.new()
			found.node = str(name)
			found.id = "sub-" + str(name)
		kept.append(found)
	nodes = kept


func _hand_out() -> void:
	var best: Seat = null
	for node in nodes:
		if node.state == Federation.CONNECTED and node.works.size() < HELD and (best == null or node.works.size() < best.works.size()):
			best = node
	if best == null:
		return
	_serial += 1
	dispatched += 1
	var work := Work.new()
	work.id = "eval-%04d" % _serial
	work.since = time
	var count := _random.randi_range(5, 10)
	var start := _random.randi() % PACKAGES.size()
	for index in count:
		work.packages.append(PACKAGES[(start + index) % PACKAGES.size()])
	best.works.append(work)


func _step(node: Seat, dt: float) -> void:
	if node.state == Federation.LOST and time >= node.until:
		node.state = Federation.RECONCILING
		node.until = time + CATCH_UP
	elif node.state == Federation.RECONCILING and time >= node.until:
		node.state = Federation.CONNECTED
		node.rows_sent += node.rows_queued
		rows += node.rows_queued
		node.rows_queued = 0
	for work in node.works:
		if work.status == "evaluating" and time - work.since >= EVALUATING:
			work.status = "building"
		if work.status != "building" and work.status != "waiting":
			continue
		while node.jobs.size() < SLOTS and not work.packages.is_empty():
			var name: String = work.packages.pop_front()
			var other := _builder_of(name, node)
			if other != null and node.state == Federation.CONNECTED:
				node.waits += 1
				node.cache_hits += 1
				work.substituted += 1
				_event(Federation.WAIT, name, node, other, 0.0)
				_event(Federation.REUSE, name, node, other, _random.randf_range(2.0, 4.0))
				continue
			var job := Job.new()
			job.name = name
			job.left = _random.randf_range(BUILD.x, BUILD.y)
			job.evaluation = work
			work.building += 1
			granted += 1
			node.jobs.append(job)
		work.status = "building" if work.building > 0 or not work.packages.is_empty() else work.status
		if work.packages.is_empty() and work.building == 0 and work.over < 0.0:
			work.status = "completed"
			work.over = time
	for job in node.jobs.duplicate():
		job.left -= dt
		if job.left <= 0.0:
			node.jobs.erase(job)
			job.evaluation.building -= 1
			job.evaluation.done += 1
			node.built_here += 1
			node.pushing.append(time + PUSH)
			if node.state == Federation.CONNECTED:
				node.rows_sent += 1
				rows += 1
			else:
				node.rows_queued += 1
	if node.state == Federation.CONNECTED:
		for at in node.pushing.duplicate():
			if time >= at:
				node.pushing.erase(at)
				node.pushed += 1
				node.pushed_bytes += 4_000_000
	node.works = node.works.filter(func(work: Work) -> bool: return work.over < 0.0 or time - work.over < LINGER)


## Another instance that builds `name` now and can be asked (null for none).
func _builder_of(name: String, but: Seat) -> Seat:
	for node in nodes:
		if node != but and node.state == Federation.CONNECTED:
			for job in node.jobs:
				if job.name == name:
					return node
	return null


func _event(kind: String, name: String, waiting: Seat, building: Seat, after: float) -> void:
	events.append({"at": snappedf(epoch + time + after, 0.001), "kind": kind, "path_hash": "%s-%d" % [name, events.size() + _serial * 1000], "name": name,
		"waiting_instance": waiting.id, "building_instance": building.id})
	if events.size() > EVENTS:
		events = events.slice(events.size() - EVENTS)


## The act as a feed's `federation` object, now. An event that is still to come (a reuse after
## its wait) is left out until its time.
func document() -> Dictionary:
	var instances := []
	var open := 0
	for node in nodes:
		var evaluations := []
		var queue := 0
		for work in node.works:
			queue += work.packages.size()
			evaluations.append({"id": work.id, "status": work.status,
				"builds": {"queued": work.packages.size(), "building": work.building, "done": work.done, "substituted": work.substituted, "failed": 0}})
		var building := []
		for job in node.jobs:
			building.append({"name": job.name})
		open += node.jobs.size()
		instances.append({"id": node.id, "node": node.node, "instance_type": OWN_TYPE if node.node.begins_with("node-") else "", "worker": {"id": "worker-" + node.node, "name": "worker", "connected": true},
			"state": node.state, "last_seen_secs": 0.0 if node.state != Federation.LOST else snappedf(LOST_FOR - (node.until - time), 0.1),
			"evaluations": evaluations, "building": building, "queue_depth": queue, "claims_held": node.jobs.size(),
			"pushes": {"in_flight": {"paths": node.pushing.size() if node.state == Federation.CONNECTED else 0, "bytes": node.pushing.size() * 4_000_000},
				"queued_paths": 0 if node.state == Federation.CONNECTED else node.pushing.size(), "done_paths": node.pushed, "done_bytes": node.pushed_bytes, "failed_attempts": 0},
			"statistics": {"rows_sent": node.rows_sent, "rows_queued": node.rows_queued},
			"dedup": {"waits": node.waits, "cache_hits": node.cache_hits, "built_here": node.built_here, "failed_open": 0}})
	var now := epoch + time
	return {"version": 1, "known": true, "generated_at": snappedf(now, 0.001),
		"dispatcher": {"id": "dispatcher", "state": "up", "cache": DemoFeed.PROJECT, "evaluations_dispatched": dispatched, "claims_open": open, "claims_granted": granted, "statistics_rows": rows},
		"instances": instances, "dedup_events": events.filter(func(event: Dictionary) -> bool: return event["at"] <= now)}

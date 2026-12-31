# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Solver
extends RefCounted
## The node planner's newest plan as the fleet feed carries it (its `solver` object): when it was
## planned and how, and what it would change: per instance type how many nodes it keeps, adds and
## releases, per node (a worker, by its id) whether the plan releases it or it was started ahead
## of the queue. A plan may also count the nodes in pools (`pools`): the workers, and the hosts of
## a cluster that builds are handed on to, one pool per architecture; of those hosts it names
## none, only how many there are and how many it wants. Unknown without the object: a feed of an
## instance without a planner has none.

class Type:
	var instance_type := ""
	var existing := 0
	var keep := 0
	var add := 0
	var release := 0
	var held := 0
	## Jobs the plan places on the type, and its price per hour.
	var jobs := 0.0
	var price := 0.0
	## What the plan under the other objective does with the type (-1 without one).
	var other_keep := -1
	var other_add := 0


## A class of work the plan has to place: jobs of one size.
class Work:
	var architecture := ""
	var cpus_milli := 0
	var memory_mb := 0
	var secs := 0.0
	var jobs := 0
	## Whether the plan found a node for it.
	var placed := true


class PlannedNode:
	var worker_id := ""
	var instance_type := ""
	var release := false
	var ahead := false
	var holds_work := false
	var ready := true


## A pool of nodes of the plan in a few numbers (a row of the feed's `pools`).
class Pool:
	var name := ""
	## The architecture of a pool of the fleet's hosts (`x86_64-linux`); empty for the pool of
	## the plan's own nodes, the workers.
	var architecture := ""
	var instance_type := ""
	var queued := 0
	var running := 0
	var nodes_now := 0
	var nodes_planned := 0
	var add := 0
	var release := 0
	var actual_per_hour := 0.0
	var planned_per_hour := 0.0
	## Whether the server sets the pool's autoscaler by the plan, and whether this plan did.
	var acting := false
	var wrote := false

	## Whether the pool is hosts of the fleet (the feed's `nodes`) instead of workers.
	func of_hosts() -> bool:
		return not architecture.is_empty()

	## Whether a host of architecture `arch` (`x86_64`, as the feed's `nodes` say it) is the pool's.
	func holds(arch: String) -> bool:
		return of_hosts() and not arch.is_empty() and (architecture == arch or architecture.get_slice("-", 0) == arch)

	## The resize the plan decides for the pool: 1..3 when it only adds nodes, -1..-3 when it
	## only releases some (one step under a quarter of the nodes there are, two under three
	## quarters, three beyond), 0 when it does neither or both.
	func resize() -> int:
		if (add > 0) == (release > 0):
			return 0
		var share := float(maxi(add, release)) / maxi(nodes_now, 1)
		var steps := 1 if share < 0.25 else 2 if share < 0.75 else 3
		return steps if add > 0 else -steps


var known := false
## The plan's own time: a new one is a new solve.
var planned_at := ""
## `exact` or the planner's fallback method, and what it optimises (`cost`, `time`).
var method := ""
var objective := ""
var mode := ""
var types: Array[Type] = []
var nodes: Array[PlannedNode] = []
## The plan's pools of nodes (none in a feed without `pools`).
var pools: Array[Pool] = []
var unplaced := 0
## What the plan has to place, the classes it found no node for last.
var work: Array[Work] = []
## Price per hour of the nodes as they are, of the plan, and of the plan under the other
## objective (-1 without one); whether the spend ceiling binds the plan.
var actual_per_hour := 0.0
var planned_per_hour := 0.0
var other_per_hour := -1.0
var ceiling_binds := false
## Seconds within which the plan finishes the work at hand, and the same of the plan under the
## other objective (-1 in a feed that carries none).
var horizon_secs := -1.0
var other_horizon_secs := -1.0


static func parse(document: Variant) -> Solver:
	var solver := Solver.new()
	if not document is Dictionary or not document.get("known", true) is bool or not document.get("known", true):
		return solver
	solver.planned_at = str(document.get("planned_at", ""))
	if solver.planned_at.is_empty():
		return solver
	solver.known = true
	solver.method = str(document.get("method", ""))
	solver.objective = str(document.get("objective", ""))
	solver.mode = str(document.get("mode", ""))
	solver.unplaced = _count(document.get("unplaced"))
	for row in _rows(document.get("types")):
		var type := Type.new()
		type.instance_type = str(row.get("instance_type", ""))
		type.existing = _count(row.get("existing"))
		type.keep = _count(row.get("keep"))
		type.add = _count(row.get("add"))
		type.release = _count(row.get("release"))
		type.held = _count(row.get("held"))
		type.jobs = _number(row.get("jobs"))
		type.price = _number(row.get("price_per_hour"))
		solver.types.append(type)
	solver.actual_per_hour = _number(document.get("actual_per_hour"))
	solver.planned_per_hour = _number(document.get("planned_per_hour"))
	solver.ceiling_binds = document.get("ceiling_binds") is bool and document.get("ceiling_binds")
	if document.has("horizon_secs"):
		solver.horizon_secs = maxf(_number(document.get("horizon_secs")), 0.0)
	var other: Variant = document.get("other")
	if other is Dictionary and other.has("horizon_secs"):
		solver.other_horizon_secs = maxf(_number(other.get("horizon_secs")), 0.0)
	if other is Dictionary and other.has("planned_per_hour"):
		solver.other_per_hour = _number(other.get("planned_per_hour"))
		for row in _rows(other.get("types")):
			for type in solver.types:
				if type.instance_type == str(row.get("instance_type", "")):
					type.other_keep = _count(row.get("keep"))
					type.other_add = _count(row.get("add"))
	for placed in [true, false]:
		for row in _rows(document.get("work" if placed else "unplaced_work")):
			var work := Work.new()
			work.architecture = str(row.get("architecture", ""))
			work.cpus_milli = _count(row.get("cpus_milli"))
			work.memory_mb = _count(row.get("memory_mb"))
			work.secs = _number(row.get("secs"))
			work.jobs = _count(row.get("jobs"))
			work.placed = placed
			solver.work.append(work)
	for row in _rows(document.get("nodes")):
		var node := PlannedNode.new()
		node.worker_id = str(row.get("worker_id", ""))
		node.instance_type = str(row.get("instance_type", ""))
		node.release = row.get("release") is bool and row.get("release")
		node.ahead = row.get("ahead") is bool and row.get("ahead")
		node.holds_work = row.get("holds_work") is bool and row.get("holds_work")
		node.ready = not (row.get("ready") is bool and not row.get("ready"))
		solver.nodes.append(node)
	for row in _rows(document.get("pools")):
		var pool := Pool.new()
		pool.name = str(row.get("name", ""))
		if pool.name.is_empty():
			continue
		pool.architecture = str(row.get("architecture", ""))
		pool.instance_type = str(row.get("instance_type", ""))
		pool.queued = _count(row.get("queued"))
		pool.running = _count(row.get("running"))
		pool.nodes_now = _count(row.get("nodes_now"))
		pool.nodes_planned = _count(row.get("nodes_planned"))
		pool.add = _count(row.get("add"))
		pool.release = _count(row.get("release"))
		pool.actual_per_hour = _number(row.get("actual_per_hour"))
		pool.planned_per_hour = _number(row.get("planned_per_hour"))
		pool.acting = row.get("acting") is bool and row.get("acting")
		pool.wrote = row.get("wrote") is bool and row.get("wrote")
		solver.pools.append(pool)
	return solver


## The pools of the fleet's hosts.
func host_pools() -> Array[Pool]:
	var result: Array[Pool] = []
	for pool in pools:
		if pool.of_hosts():
			result.append(pool)
	return result


## The hosts (Fleet.Host) a pool's release would take, by name: the plan says how many, not
## which, so these are the picture's: hosts of the pool without a job, the last-numbered first,
## as many as the plan releases and never one that runs a job.
static func released_hosts(pool: Pool, hosts: Array) -> Array[String]:
	var free: Array[String] = []
	for host in hosts:
		if pool.holds(host.arch) and host.job_ids.is_empty():
			free.append(host.name)
	free.sort_custom(func(a: String, b: String) -> bool:
		var x := FleetMoons.ordinal_of(a)
		var y := FleetMoons.ordinal_of(b)
		return x > y if x != y else a > b)
	return free.slice(0, pool.release)


## How many nodes the plan adds, over every type.
func adds() -> int:
	var total := 0
	for type in types:
		total += type.add
	return total


## How many nodes the plan releases: the types' count, or the marked nodes when they are more.
func releases() -> int:
	var total := 0
	for type in types:
		total += type.release
	var marked := 0
	for node in nodes:
		if node.release:
			marked += 1
	return maxi(total, marked)


## Whether the plan differs from the fleet as it stands (it adds, releases, or a node runs
## ahead; a pool of hosts that grows or shrinks counts).
func rebalances() -> bool:
	if adds() > 0 or releases() > 0:
		return true
	for pool in pools:
		if pool.of_hosts() and (pool.add > 0 or pool.release > 0):
			return true
	for node in nodes:
		if node.ahead:
			return true
	return false


## How much the plan would change the spend (0 none, 1 all of it), the pools of hosts included.
func change() -> float:
	var actual := actual_per_hour
	var planned := planned_per_hour
	for pool in pools:
		if pool.of_hosts():
			actual += pool.actual_per_hour
			planned += pool.planned_per_hour
	var most := maxf(actual, planned)
	return clampf(absf(actual - planned) / most, 0.0, 1.0) if most > 0.0 else 0.0


## How much of the fleet the plan moves (0 none, 1 all of it): the nodes it adds and releases
## against the nodes there are and the ones it adds, the pools of hosts included.
func moved() -> float:
	var changed := adds() + releases()
	var there := adds()
	for type in types:
		there += type.existing
	for pool in pools:
		if pool.of_hosts():
			changed += pool.add + pool.release
			there += pool.nodes_now + pool.add
	return clampf(float(changed) / there, 0.0, 1.0) if there > 0 else 0.0


## How much time is at stake between the two objectives (0 none: both plans are done in the
## same time; towards 1 the shorter the one's horizon is against the other's); -1 in a feed
## without both horizons.
func time_at_stake() -> float:
	if horizon_secs < 0.0 or other_horizon_secs < 0.0:
		return -1.0
	var longest := maxf(horizon_secs, other_horizon_secs)
	return clampf(absf(horizon_secs - other_horizon_secs) / longest, 0.0, 1.0) if longest > 0.0 else 0.0


## How far the plans under the two objectives stand apart (0 the same plan, 1 nothing shared):
## the nodes they would run that differ, or their prices, whichever is more.
func disagreement() -> float:
	if other_per_hour < 0.0:
		return 0.0
	var differ := 0
	var total := 0
	for type in types:
		if type.other_keep < 0:
			continue
		differ += absi((type.keep + type.add) - (type.other_keep + type.other_add))
		total += maxi(type.keep + type.add, type.other_keep + type.other_add)
	var nodes := float(differ) / total if total > 0 else 0.0
	var most := maxf(planned_per_hour, other_per_hour)
	var price := absf(planned_per_hour - other_per_hour) / most if most > 0.0 else 0.0
	return clampf(maxf(nodes, price), 0.0, 1.0)


## The replacements the plan makes: [{from, to, steps}], a type it only releases paired with a
## type it only adds; `steps` is 1..3 for an upgrade (the added type is the dearer: under 1.5
## times, under 2.5 times, more) and -1..-3 for a downgrade. Only a pairing the plan leaves no
## doubt about is made: one released type (with any number of added ones) or one added type
## (with any number of released ones), both priced; anything else is no replacement. The
## types' sizes are judged by their price per hour (the plan carries no other measure of them).
func replacements() -> Array:
	var released: Array[Type] = []
	var added: Array[Type] = []
	for type in types:
		if type.release > 0 and type.add == 0 and type.keep == 0:
			released.append(type)
		elif type.add > 0 and type.release == 0:
			added.append(type)
	var pairs := []
	if released.is_empty() or added.is_empty() or (released.size() > 1 and added.size() > 1):
		return pairs
	for from in released:
		for to in added:
			if from.price <= 0.0 or to.price <= 0.0 or is_equal_approx(from.price, to.price):
				continue
			var ratio := maxf(to.price / from.price, from.price / to.price)
			var steps := 1 if ratio < 1.5 else 2 if ratio < 2.5 else 3
			pairs.append({"from": from.instance_type, "to": to.instance_type, "steps": steps if to.price > from.price else -steps})
	return pairs


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


static func _rows(list: Variant) -> Array:
	var rows := []
	if list is Array:
		for row in list:
			if row is Dictionary:
				rows.append(row)
	return rows


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0

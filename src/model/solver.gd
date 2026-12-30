# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Solver
extends RefCounted
## The node planner's newest plan as the fleet feed carries it (its `solver` object): when it was
## planned and how, and what it would change: per instance type how many nodes it keeps, adds and
## releases, per node (a worker, by its id) whether the plan releases it or it was started ahead
## of the queue. Unknown without the object: a feed of an instance without a planner has none.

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


var known := false
## The plan's own time: a new one is a new solve.
var planned_at := ""
## `exact` or the planner's fallback method, and what it optimises (`cost`, `time`).
var method := ""
var objective := ""
var mode := ""
var types: Array[Type] = []
var nodes: Array[PlannedNode] = []
var unplaced := 0
## What the plan has to place, the classes it found no node for last.
var work: Array[Work] = []
## Price per hour of the nodes as they are, of the plan, and of the plan under the other
## objective (-1 without one); whether the spend ceiling binds the plan.
var actual_per_hour := 0.0
var planned_per_hour := 0.0
var other_per_hour := -1.0
var ceiling_binds := false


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
	var other: Variant = document.get("other")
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
	return solver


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


## Whether the plan differs from the fleet as it stands (it adds, releases, or a node runs ahead).
func rebalances() -> bool:
	if adds() > 0 or releases() > 0:
		return true
	for node in nodes:
		if node.ahead:
			return true
	return false


## How much the plan would change the spend (0 none, 1 all of it).
func change() -> float:
	var most := maxf(actual_per_hour, planned_per_hour)
	return clampf(absf(actual_per_hour - planned_per_hour) / most, 0.0, 1.0) if most > 0.0 else 0.0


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

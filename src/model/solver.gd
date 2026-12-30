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
		solver.types.append(type)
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


static func _rows(list: Variant) -> Array:
	var rows := []
	if list is Array:
		for row in list:
			if row is Dictionary:
				rows.append(row)
	return rows


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0

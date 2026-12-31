# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DemoSolverInputs
extends RefCounted
## The planner's inputs of `--demo`: a made-up list with every kind of input, a dry run that
## answers from a toy plan (more nodes for a higher floor, fewer under a tight budget, a longer
## horizon when cost is the objective), a change log and the switch to advisory. Nothing is
## planned by it and nothing is scaled.

const X86 := "x86_64-linux"
const ARM := "aarch64-linux"
const PRICES := {"m8i.2xlarge": 0.42, "m8g.2xlarge": 0.36, "c8i.4xlarge": 0.81}
## name, scope, group, type, min, max, choices, default, unit, meaning.
const TABLE := [
	["pool_acting", "", "acting", "boolean", null, null, [], true, "", "the server sets the pools' scalers by the plan"],
	["base_acting", "", "acting", "boolean", null, null, [], true, "", "the server sets the base's scaler by the plan"],
	["plan_objective", "", "objective", "enum", null, null, ["time", "cost"], "time", "", "fastest nodes under the ceiling, or cheapest within the target"],
	["plan_target_secs", "", "objective", "integer", 30, 86400, [], 600, "s", "the work at hand is to be done within it"],
	["plan_slack_percent", "", "objective", "integer", 0, 400, [], 25, "%", "slack on the longest job"],
	["plan_side_by_side", "", "objective", "boolean", null, null, [], true, "", "every waiting job gets room at once"],
	["plan_budget_per_week", "", "budget", "number", 0, 100000, [], 4500.0, "USD per week", "the weekly budget; 0 is no ceiling"],
	["plan_budget_peak_percent", "", "budget", "integer", 100, 10000, [], 400, "%", "the hourly ceiling as a share of the average hour"],
	["plan_wait_value_per_hour", "", "floor", "number", 0, 10000, [], 0.0, "USD per job-hour", "what an hour of a job waiting is worth"],
	["plan_floor", "", "floor", "enum", null, null, ["auto", "fixed"], "auto", "", "who chooses the warm floor"],
	["pool_min_nodes", X86, "floor", "integer", 0, 16, [], 1, "nodes", "the fixed floor"],
	["pool_min_nodes", ARM, "floor", "integer", 0, 16, [], 1, "nodes", "the fixed floor"],
	["pool_max_nodes", X86, "pool", "integer", 1, 64, [], 16, "nodes", "the most nodes the server ever allows"],
	["pool_max_nodes", ARM, "pool", "integer", 1, 64, [], 16, "nodes", "the most nodes the server ever allows"],
	["pool_min_headroom", "", "pool", "integer", 0, 64, [], 2, "nodes", "how far the lower bound may stand above demand"],
	["pool_idle_release_secs", "", "pool", "integer", 0, 7200, [], 300, "s", "a planned node is held this long after its last need"],
	["pool_window_secs", "", "pool", "integer", 30, 3600, [], 120, "s", "the queue is to be worked off within it"],
	["pool_boot_secs", "", "pool", "integer", 0, 3600, [], 150, "s", "the boot time counted for a new node"],
	["plan_solver", "", "solver", "enum", null, null, ["exact", "greedy"], "exact", "", "how the plan is found"],
	["plan_solver_secs", "", "solver", "number", 0.5, 30, [], 5.0, "s", "the time one plan may take"],
]
const LISTED := [
	["pool_job_vcpus", X86, "infra", 16, "the node a build takes whole"],
	["scale_down_window_secs", "", "cluster", 120, "the scaler's own wait before it lets a node go"],
	["drain_quiet_secs", "", "cluster", 300, "the quiet wait before a node goes"],
]

var revision := 3
var overrides := {"plan_wait_value_per_hour": {"value": 36.0, "by": "sam", "at": 0.0, "reason": "a wave of pull requests, keep two warm"}}
var entries: Array = []


func _init(now: float = 0.0) -> void:
	overrides["plan_wait_value_per_hour"]["at"] = now - 7200.0
	entries = [
		{"revision": 3, "at": _stamp(now - 7200.0), "operator": "sam", "reason": "a wave of pull requests, keep two warm", "kind": "change",
			"changes": [{"name": "plan_wait_value_per_hour", "scope": null, "from": 0.0, "to": 36.0, "from_source": "default"}]},
		{"revision": 2, "at": _stamp(now - 90000.0), "operator": "kim", "reason": "back to the usual floor", "kind": "change",
			"changes": [{"name": "pool_min_nodes", "scope": X86, "from": 3, "to": 1, "from_source": "override"}]},
	]


static func _stamp(at: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(at)) + "Z"


static func _key(row: Array) -> String:
	return str(row[0]) if str(row[1]).is_empty() else "%s@%s" % [row[0], row[1]]


## The value each input stands at, with `changes` (key -> value, null for the default) over them.
func values(changes: Dictionary = {}) -> Dictionary:
	var result := {}
	for row in TABLE:
		var key := _key(row)
		result[key] = overrides[key]["value"] if overrides.has(key) else row[7]
		if changes.has(key):
			result[key] = row[7] if changes[key] == null else changes[key]
	return result


## `GET /control/solver/inputs`.
func document() -> Dictionary:
	var inputs := []
	for row in TABLE:
		var key := _key(row)
		var held: Dictionary = overrides.get(key, {})
		inputs.append({"name": row[0], "scope": row[1] if row[1] != "" else null, "group": row[2], "type": row[3], "min": row[4], "max": row[5],
			"choices": row[6] if not row[6].is_empty() else null, "value": held["value"] if not held.is_empty() else row[7], "default": row[7],
			"unit": row[8], "meaning": row[9], "source": "override" if not held.is_empty() else "default",
			"changed_by": held.get("by"), "changed_at": _stamp(held["at"]) if not held.is_empty() else null, "reason": held.get("reason"),
			"safe": "any_time", "note": null, "live": true, "owner": "server"})
	for row in LISTED:
		inputs.append({"name": row[0], "scope": row[1] if row[1] != "" else null, "group": "pool", "type": "integer", "value": row[3], "default": row[3],
			"unit": "", "meaning": row[4], "source": "default", "live": false, "owner": row[2]})
	return {"known": true, "revision": revision, "applies": "next_plan", "plan_every_secs": 30, "persisted": true, "inputs": inputs}


## Why `changes` cannot be made: rows of {name, value, why} (empty when they can).
func rejected(changes: Dictionary) -> Array:
	var refused := []
	for key: String in changes:
		var found := false
		for row in TABLE:
			if _key(row) != key:
				continue
			found = true
			var value: Variant = changes[key]
			if value == null:
				continue
			if row[3] in ["integer", "number"]:
				if not (value is float or value is int):
					refused.append({"name": key, "value": value, "why": "not a number"})
				elif float(value) > float(row[5]):
					refused.append({"name": key, "value": value, "why": "above the maximum of %s" % row[5]})
				elif float(value) < float(row[4]):
					refused.append({"name": key, "value": value, "why": "below the minimum of %s" % row[4]})
			elif row[3] == "enum" and not str(value) in row[6]:
				refused.append({"name": key, "value": value, "why": "not one of %s" % ", ".join(row[6])})
			elif row[3] == "boolean" and not value is bool:
				refused.append({"name": key, "value": value, "why": "not on or off"})
		if not found:
			refused.append({"name": key, "value": changes[key], "why": "no such input"})
	return refused


## `POST /control/solver/dry-run {changes}`: the toy plan now and with the changes.
func dry_run(changes: Dictionary, now: float) -> Dictionary:
	var refused := rejected(changes)
	return {"valid": refused.is_empty(), "rejected": refused, "based_on": _stamp(now - 12.0), "now": plan(values()), "would": plan(values(changes) if refused.is_empty() else values())}


## The toy plan for a set of values: a pool of build hosts for two architectures, and workers.
static func plan(v: Dictionary) -> Dictionary:
	var cost: bool = v["plan_objective"] == "cost"
	var warm := 2 if float(v["plan_wait_value_per_hour"]) >= 20.0 else (1 if float(v["plan_wait_value_per_hour"]) > 0.0 else 0)
	var ceiling := float(v["plan_budget_per_week"]) / 168.0 * float(v["plan_budget_peak_percent"]) / 100.0
	var want := {X86: 3 if cost else 5, ARM: 1 if cost else 2}
	var have := {X86: 4, ARM: 1}
	var types := []
	var rate := 0.0
	var nodes := 0
	var scalers := []
	var floors := []
	var unplaced := 0
	for arch: String in [X86, ARM]:
		var type := "m8i.2xlarge" if arch == X86 else "m8g.2xlarge"
		var floor_nodes := int(v["pool_min_nodes@" + arch]) if v["plan_floor"] == "fixed" else warm
		var wanted := mini(maxi(int(want[arch]), floor_nodes), int(v["pool_max_nodes@" + arch]))
		if ceiling > 0.0:
			while wanted > 0 and rate + wanted * float(PRICES[type]) > ceiling:
				wanted -= 1
				unplaced += 3
		var keep := mini(wanted, int(have[arch]))
		types.append({"instance_type": type, "existing": have[arch], "keep": keep, "add": wanted - keep, "release": int(have[arch]) - keep})
		rate += wanted * float(PRICES[type])
		nodes += wanted
		floors.append({"architecture": arch, "warm": floor_nodes})
		scalers.append({"architecture": arch, "min_wanted": floor_nodes, "max_wanted": wanted + int(v["pool_min_headroom"])})
	var horizon := float(v["plan_target_secs"]) if cost else 140.0 * (1.0 + float(v["plan_slack_percent"]) / 100.0)
	if unplaced > 0:
		horizon *= 2.5
	var pool := {"objective": v["plan_objective"], "method": v["plan_solver"], "horizon_secs": roundf(horizon), "rate_per_hour": snappedf(rate, 0.01),
		"ceiling_per_hour": snappedf(ceiling, 0.01), "ceiling_binds": unplaced > 0, "types": types, "nodes": nodes, "unplaced_jobs": unplaced, "floors": floors, "base": [], "scalers": scalers}
	var hosts := 2 if cost else 3
	var workers := {"objective": v["plan_objective"], "method": v["plan_solver"], "horizon_secs": roundf(horizon * 0.6), "rate_per_hour": snappedf(hosts * float(PRICES["c8i.4xlarge"]), 0.01),
		"ceiling_per_hour": snappedf(ceiling, 0.01), "ceiling_binds": false, "types": [{"instance_type": "c8i.4xlarge", "existing": 3, "keep": hosts, "add": 0, "release": 3 - hosts}],
		"nodes": hosts, "unplaced_jobs": 0, "floors": [], "base": [], "scalers": []}
	return {"pool": pool, "workers": workers}


## Makes `changes` as `operator` for `reason`: the applied rows, as the log has them.
func apply(changes: Dictionary, operator: String, reason: String, now: float, kind: String = "change") -> Array:
	var applied := []
	var before := values()
	for key: String in changes:
		var row: Array = TABLE.filter(func(candidate: Array) -> bool: return _key(candidate) == key)[0]
		applied.append({"name": row[0], "scope": row[1] if row[1] != "" else null, "from": before[key], "to": row[7] if changes[key] == null else changes[key], "from_source": "override" if overrides.has(key) else "default"})
		if changes[key] == null:
			overrides.erase(key)
		else:
			overrides[key] = {"value": changes[key], "by": operator, "at": now, "reason": reason}
	revision += 1
	entries.push_front({"revision": revision, "at": _stamp(now), "operator": operator, "reason": reason, "kind": kind, "changes": applied})
	return applied


## The kill switch: every acting input off; and its way back.
func advisory(operator: String, reason: String, now: float, on: bool = false) -> void:
	var changes := {}
	for row in TABLE:
		if row[2] == "acting":
			changes[_key(row)] = on
	apply(changes, operator, reason, now, "advisory" if not on else "change")

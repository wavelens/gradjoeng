# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverConsole
extends RefCounted
## The node planner's console: what the newest plan says, sorted onto a few small data screens,
## each with a three-letter label and a loop of pages (a label card, then readouts: bars, plots,
## tables, a grid of nodes), one page further on every plan and still between plans. observe() takes every plan of the feed and keeps a short history of
## the plans seen this session; say() takes the planner's lines for the message screen; screens()
## answers the screens as plain data for the panel to draw (SolverConsolePanel). Nothing on a
## page is made up: every figure is a number of the feed's `solver` object (each page names its
## fields in `from`), a page whose numbers the feed does not carry is left out, and a screen
## without a page is dark. Pure.

## The screens, in the panel's order (two rows of four): the three quantities a plan trades
## (the money, the time, the nodes: the rings' own), how it was solved, the demand, what the
## server wrote to the pools' autoscalers, the planner's lines, and the solve's trace.
const LABELS := ["MNY", "TIM", "NOD", "MTH", "DMD", "ACT", "MSG", "TRC"]
## Plans kept for the plots, lines kept for the message screen, and rows a table shows.
const HISTORY := 24
const MESSAGES := 6
const ROWS := 4
## Seconds after a plan lands at which each screen cuts to its next page after the one before
## it, so the screens cut one after the other instead of all at once. Between plans nothing
## moves: the console works when the planner does.
const STAGGER := 0.4
## Seconds a screen shows in inverse after a plan that changed it for the better.
const FLASH_SECS := 0.3
## The least change between two plans that counts (a share of the larger number).
const CHANGE := 0.005

## The newest plan, its readings (Solver.readings) and when it landed.
var solver: Solver = null
var readings: Array[Solver.Reading] = []
var landed := -INF
## Plans seen this session (a new `planned_at` each).
var plans := 0
## One row per plan seen, oldest first: {at, planned, actual, ceiling, horizons: {pool: secs}}.
var history: Array[Dictionary] = []
## The planner's lines, newest first: {text, tone}.
var messages: Array[Dictionary] = []
## The last write per pool by name: {at, nodes_now, nodes_planned, demand}, in the order of the
## first write.
var writes := {}
## The screens that flash, by label: the time the flash began.
var flashes := {}
## Counts up whenever what the screens show may have changed (a feed answer, a line).
var revision := 0
var _planned_at := ""


## Takes the feed's newest plan at `now`; true when it is a new one (a new `planned_at`).
func observe(plan: Solver, now: float) -> bool:
	revision += 1
	if plan == null or not plan.known:
		solver = null
		readings = []
		return false
	solver = plan
	readings = plan.readings()
	if plan.planned_at == _planned_at:
		return false
	_planned_at = plan.planned_at
	plans += 1
	landed = now
	var row := {"at": plan.planned_at, "planned": 0.0, "actual": 0.0, "ceiling": plan.ceiling_per_hour, "horizons": {}, "unplaced": unplaced(), "method": plan.method}
	for reading in readings:
		row["planned"] += reading.planned_per_hour
		row["actual"] += reading.actual_per_hour
		if reading.horizon_secs >= 0.0:
			row["horizons"][reading.pool] = reading.horizon_secs
	for pool in plan.pools:
		if pool.wrote:
			writes[pool.name] = {"at": plan.planned_at, "nodes_now": pool.nodes_now, "nodes_planned": pool.nodes_planned, "demand": pool.demand}
	flashes = {}
	if not history.is_empty():
		for label in improved(history.back(), row, plan):
			flashes[label] = now
	history.append(row)
	if history.size() > HISTORY:
		history.pop_front()
	return true


## The screens a plan (`after`, its history row) changed for the better against the plan
## before: the money's for a lower planned spend, the time's for a shorter horizon in a pool
## and a longer one in none, the nodes' for less work without a node, the method's for the
## exact method after a fallback, and the autoscalers' for a plan that wrote one.
static func improved(before: Dictionary, after: Dictionary, plan: Solver) -> Array[String]:
	var labels: Array[String] = []
	if float(after["planned"]) < float(before["planned"]) * (1.0 - CHANGE):
		labels.append("MNY")
	var shorter := false
	var longer := false
	for pool in after["horizons"]:
		if before["horizons"].has(pool):
			shorter = shorter or float(after["horizons"][pool]) < float(before["horizons"][pool]) * (1.0 - CHANGE)
			longer = longer or float(after["horizons"][pool]) > float(before["horizons"][pool]) * (1.0 + CHANGE)
	if shorter and not longer:
		labels.append("TIM")
	if int(after["unplaced"]) < int(before["unplaced"]):
		labels.append("NOD")
	if str(after["method"]) == "exact" and not str(before["method"]).is_empty() and str(before["method"]) != "exact":
		labels.append("MTH")
	for pool in plan.pools:
		if pool.wrote:
			labels.append("ACT")
			break
	return labels


## A line of the planner's for the message screen, as it is.
func say(text: String, tone: String) -> void:
	revision += 1
	messages.push_front({"text": text, "tone": tone})
	if messages.size() > MESSAGES:
		messages.resize(MESSAGES)


## Jobs the plan found no node for: the classes of work it lists, else its count, else the pools'.
func unplaced() -> int:
	if solver == null:
		return 0
	var jobs := 0
	for work in solver.work:
		if not work.placed:
			jobs += work.jobs
	var most := maxi(jobs, solver.unplaced)
	for reading in readings:
		most = maxi(most, reading.unplaced)
	return most


## Whether a spend ceiling binds the plan, in any pool.
func ceiling_binds() -> bool:
	if solver == null:
		return false
	for reading in readings:
		if reading.ceiling_binds:
			return true
	return solver.ceiling_binds


## Whether the screen `label` is in its flash at `now`.
func flashing(label: String, now: float) -> bool:
	return flashes.has(label) and now - float(flashes[label]) < FLASH_SECS and now >= float(flashes[label])


## The page (0..count-1) the screen at `index` shows `since` seconds after the `plans`-th plan
## landed: the next page on every plan and none between plans; the screens cut one after the
## other, STAGGER seconds apart from the first on (`still`: all at once as the plan lands).
static func page_at(index: int, count: int, plans_seen: int, since: float, still: bool = false) -> int:
	if count <= 0:
		return 0
	var shown := plans_seen if still or since >= index * STAGGER else plans_seen - 1
	return posmod(shown + index, count)


## The screens as data, in LABELS' order: {label, state, pages}, `state` `warn` while the
## screen's quantity is bound (the money's by a spend ceiling, the nodes' by work without a
## node), `dark` for a screen without a page. A page is {kind, title, from, ...} (see the
## builders below); the first page of a lit screen is its label card.
func screens() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var built := {"MNY": money_pages(), "TIM": time_pages(), "NOD": node_pages(), "MTH": method_pages(), "DMD": demand_pages(), "ACT": acting_pages(),
		"MSG": message_pages(), "TRC": trace_pages()}
	var bound := {"MNY": ceiling_binds(), "NOD": unplaced() > 0}
	for label in LABELS:
		var pages: Array = built[label]
		result.append({"label": label, "state": "dark" if pages.is_empty() else "warn" if bound.get(label, false) else "", "pages": pages})
	return result


## A pool's name as three letters for a row: of the last part of its name (after the last `/`)
## the first three letters and digits, in capitals (`workers`: WOR, `slurm/x86_64-linux`: X86).
static func tag(pool: String) -> String:
	var part := pool.get_slice("/", pool.get_slice_count("/") - 1)
	var out := ""
	for index in part.length():
		var letter := part[index]
		if (letter >= "a" and letter <= "z") or (letter >= "A" and letter <= "Z") or (letter >= "0" and letter <= "9"):
			out += letter.to_upper()
		if out.length() == 3:
			break
	return out


## An amount per hour: cents under a hundred, whole above.
static func money(amount: float) -> String:
	return "$%.2f" % amount if absf(amount) < 100.0 else "$%d" % roundi(amount)


## Seconds as a whole number.
static func secs(seconds: float) -> String:
	return "%dS" % roundi(seconds)


static func _card(label: String, figure: String, from: Array) -> Dictionary:
	return {"kind": "card", "title": label, "figure": figure, "from": from}


## The money: the planned spend of the ceiling per pool as bars with a mark at the spend now
## (a pool without a ceiling has a bar without a reading), the planned and the present spend of
## all pools over the plans seen with the ceiling's line, and the figures.
func money_pages() -> Array:
	var pages := []
	if solver == null or readings.is_empty():
		return pages
	var planned := 0.0
	for reading in readings:
		planned += reading.planned_per_hour
	pages.append(_card("MNY", "%s/H" % money(planned), ["pools[].planned_per_hour"]))
	var bars := []
	var rows := []
	for reading in readings.slice(0, ROWS):
		bars.append({"name": tag(reading.pool), "share": reading.spend_share(), "mark": reading.actual_share(), "text": money(reading.planned_per_hour), "tone": "warn" if reading.ceiling_binds else ""})
		rows.append({"cells": [tag(reading.pool), money(reading.actual_per_hour).trim_prefix("$"), money(reading.planned_per_hour).trim_prefix("$"),
			money(reading.ceiling_per_hour).trim_prefix("$") if reading.ceiling_per_hour > 0.0 else "--"], "tone": "warn" if reading.ceiling_binds else ""})
	pages.append({"kind": "bars", "title": "$/H OF CEILING", "rows": bars, "from": ["pools[].planned_per_hour", "pools[].ceiling_per_hour", "pools[].actual_per_hour", "pools[].ceiling_binds"]})
	if history.size() >= 2:
		var plan_line := []
		var now_line := []
		for row in history:
			plan_line.append(float(row["planned"]))
			now_line.append(float(row["actual"]))
		var ceiling: float = history.back()["ceiling"]
		pages.append({"kind": "plot", "title": "$/H PLAN %d" % plans, "series": [{"values": now_line, "tone": "dim"}, {"values": plan_line, "tone": ""}], "level": ceiling if ceiling > 0.0 else -1.0,
			"low": "0", "high": money(_top([plan_line, now_line], ceiling)), "last": money(plan_line.back()), "from": ["pools[].planned_per_hour", "pools[].actual_per_hour", "ceiling_per_hour", "planned_at"]})
	pages.append({"kind": "table", "title": "$/H", "head": ["", "NOW", "PLAN", "CEIL"], "rows": rows, "from": ["pools[].actual_per_hour", "pools[].planned_per_hour", "pools[].ceiling_per_hour"]})
	return pages


## The time: the horizon of the target per pool as bars, each pool's horizon over the plans
## seen, and the figures (with the seconds a node takes to boot where the feed says them).
func time_pages() -> Array:
	var pages := []
	if solver == null:
		return pages
	var bars := []
	var rows := []
	var longest := -1.0
	for reading in readings.slice(0, ROWS):
		if reading.horizon_secs < 0.0:
			continue
		longest = maxf(longest, reading.horizon_secs)
		bars.append({"name": tag(reading.pool), "share": reading.time_share(), "mark": -1.0, "text": secs(reading.horizon_secs), "tone": ""})
		rows.append({"cells": [tag(reading.pool), "%d" % roundi(reading.horizon_secs), "%d" % roundi(reading.target_secs) if reading.target_secs > 0.0 else "--",
			"%d" % roundi(reading.boot_secs) if reading.boot_secs >= 0.0 else "--"], "tone": ""})
	if bars.is_empty():
		return pages
	pages.append(_card("TIM", secs(longest), ["pools[].horizon_secs"]))
	pages.append({"kind": "bars", "title": "HORIZON OF TARGET", "rows": bars, "from": ["pools[].horizon_secs", "pools[].other_horizon_secs", "pools[].objective"]})
	if history.size() >= 2:
		var series := []
		var top := 0.0
		for reading in readings.slice(0, ROWS):
			var values := []
			for row in history:
				if row["horizons"].has(reading.pool):
					values.append(float(row["horizons"][reading.pool]))
			if values.size() >= 2:
				series.append({"values": values, "tone": ""})
				top = maxf(top, _top([values], -1.0))
		if not series.is_empty():
			pages.append({"kind": "plot", "title": "HORIZON PLAN %d" % plans, "series": series, "level": -1.0, "low": "0", "high": secs(top), "from": ["pools[].horizon_secs", "planned_at"]})
	pages.append({"kind": "table", "title": "SECONDS", "head": ["", "HRZ", "TGT", "BOOT"], "rows": rows, "from": ["pools[].horizon_secs", "pools[].other_horizon_secs", "pools[].boot_secs"]})
	return pages


## The nodes: what the plan does with each instance type (kept, added, released), each pool's
## nodes as a bar of the kept, the released and the added, and the plan's single nodes as a
## grid of cells (one that holds work filled, one released crossed, one started ahead marked).
func node_pages() -> Array:
	var pages := []
	if solver == null or readings.is_empty():
		return pages
	var add := 0
	var release := 0
	for reading in readings:
		add += reading.add
		release += reading.release
	pages.append(_card("NOD", "+%d -%d" % [add, release], ["pools[].add", "pools[].release"]))
	if not solver.types.is_empty():
		var rows := []
		for type in solver.types.slice(0, ROWS):
			rows.append({"cells": [WorkerFacts.short_type(type.instance_type), "%d" % type.keep, "+%d" % type.add, "-%d" % type.release], "tone": "", "type": type.instance_type})
		pages.append({"kind": "table", "title": "TYPES", "head": ["", "KEEP", "ADD", "REL"], "rows": rows, "chips": true, "from": ["types[].instance_type", "types[].keep", "types[].add", "types[].release"]})
	var stacks := []
	for reading in readings.slice(0, ROWS):
		stacks.append({"name": tag(reading.pool), "keep": maxi(reading.nodes_now - reading.release, 0), "release": reading.release, "add": reading.add, "text": "%d" % reading.nodes_now})
	pages.append({"kind": "stack", "title": "NODES KEEP REL ADD", "rows": stacks, "from": ["pools[].nodes_now", "pools[].release", "pools[].add"]})
	if not solver.nodes.is_empty():
		var cells := []
		for node in solver.nodes:
			cells.append({"state": "release" if node.release else "ahead" if node.ahead else "keep", "held": node.holds_work, "type": node.instance_type})
		pages.append({"kind": "grid", "title": "NODES %d" % cells.size(), "cells": cells, "from": ["nodes[].release", "nodes[].ahead", "nodes[].holds_work", "nodes[].instance_type"]})
	return pages


## How it was solved: per pool the objective, the method and the milliseconds of its solve (or
## the bound that holds the plan, where the plan says what it considered), and per pool whose
## plans under the two objectives are both priced the two as points of spend against horizon,
## with the horizons the planner says it tried.
func method_pages() -> Array:
	var pages := []
	if solver == null or readings.is_empty():
		return pages
	var rows := []
	var named := false
	for index in mini(readings.size(), ROWS):
		var reading := readings[index]
		var pool: Solver.Pool = solver.pools[index] if index < solver.pools.size() else null
		var last := "%d" % roundi(pool.solve_millis) if pool != null and pool.solve_millis >= 0.0 else reading.binding.to_upper() if not reading.binding.is_empty() else "--"
		named = named or not reading.method.is_empty() or not reading.objective.is_empty()
		rows.append({"cells": [tag(reading.pool), reading.objective.to_upper() if not reading.objective.is_empty() else "--", reading.method.to_upper() if not reading.method.is_empty() else "--", last],
			"tone": "" if reading.method in ["exact", ""] else "warn"})
	if not named:
		return pages
	var head := ["", "FOR", "BY", "MS" if solver.pools.any(func(pool: Solver.Pool) -> bool: return pool.solve_millis >= 0.0) else ""]
	if rows.all(func(row: Dictionary) -> bool: return row["cells"][3] == "--"):
		head.pop_back()
		for row in rows:
			row["cells"].pop_back()
	pages.append(_card("MTH", solver.method.to_upper() if not solver.method.is_empty() else readings[0].method.to_upper(), ["method"]))
	pages.append({"kind": "table", "title": "SOLVE", "head": head, "rows": rows, "from": ["pools[].objective", "pools[].method", "pools[].solve_millis", "considered.<pool>.binding"]})
	for reading in readings.slice(0, ROWS):
		if reading.other_per_hour < 0.0 or reading.horizon_secs < 0.0 or reading.target_secs <= 0.0:
			continue
		var pool := _pool(reading.pool)
		var other_secs := pool.other_horizon_secs if pool != null and pool.other_horizon_secs >= 0.0 else solver.other_horizon_secs
		if other_secs < 0.0:
			continue
		var points := [{"x": reading.horizon_secs, "y": reading.planned_per_hour, "kind": "plan"}, {"x": other_secs, "y": reading.other_per_hour, "kind": "other"}]
		for step in reading.horizons:
			if (step.get("secs") is float or step.get("secs") is int) and (step.get("per_hour") is float or step.get("per_hour") is int):
				points.append({"x": float(step["secs"]), "y": float(step["per_hour"]), "kind": "tried" if step.get("feasible") is bool and step["feasible"] else "refused"})
		var far := 0.0
		var dear := 0.0
		for point in points:
			far = maxf(far, point["x"])
			dear = maxf(dear, point["y"])
		pages.append({"kind": "scatter", "title": "%s $/H BY SECS" % tag(reading.pool), "points": points, "far": far, "dear": dear, "x": secs(far), "y": money(dear),
			"from": ["pools[].horizon_secs", "pools[].planned_per_hour", "pools[].other_horizon_secs", "pools[].other_per_hour", "considered.<pool>.horizons"]})
	return pages


## The demand: the jobs each pool has to place as bars (of the most any pool has), the pools'
## running and queued jobs with what their autoscalers ask for and have, and the classes of
## work the plan places (the ones without a node in amber).
func demand_pages() -> Array:
	var pages := []
	if solver == null:
		return pages
	var bars := []
	var most := 0
	var total := 0
	for reading in readings.slice(0, ROWS):
		if reading.jobs >= 0:
			most = maxi(most, reading.jobs)
			total += reading.jobs
	for reading in readings.slice(0, ROWS):
		if reading.jobs >= 0:
			bars.append({"name": tag(reading.pool), "share": float(reading.jobs) / most if most > 0 else 0.0, "mark": -1.0, "text": "%d" % reading.jobs, "tone": "warn" if reading.unplaced > 0 else ""})
	var rows := []
	for pool in solver.pools.slice(0, ROWS):
		if pool.demand >= 0 or pool.replicas >= 0:
			rows.append({"cells": [tag(pool.name), "%d" % pool.running, "%d" % pool.queued, "%d" % pool.demand if pool.demand >= 0 else "--", "%d" % pool.replicas if pool.replicas >= 0 else "--"], "tone": ""})
	var classes := []
	for work in solver.work.slice(0, ROWS):
		classes.append({"cells": ["%.1f" % (work.cpus_milli / 1000.0), "%.0fG" % (work.memory_mb / 1024.0), "%d" % roundi(work.secs), "%d" % work.jobs], "tone": "" if work.placed else "warn"})
	if bars.is_empty() and rows.is_empty() and classes.is_empty():
		return pages
	pages.append(_card("DMD", "%d JOBS" % total if not bars.is_empty() else "", ["pools[].jobs"]))
	if not bars.is_empty():
		pages.append({"kind": "bars", "title": "JOBS TO PLACE", "rows": bars, "from": ["pools[].jobs", "pools[].unplaced"]})
	if not rows.is_empty():
		pages.append({"kind": "table", "title": "SCALERS", "head": ["", "RUN", "QUE", "ASK", "HAS"], "rows": rows, "from": ["pools[].running", "pools[].queued", "pools[].demand", "pools[].replicas"]})
	if not classes.is_empty():
		pages.append({"kind": "table", "title": "WORK", "head": ["CPU", "MEM", "SEC", "JOBS"], "rows": classes, "from": ["work[].cpus_milli", "work[].memory_mb", "work[].secs", "work[].jobs", "unplaced_work[]"]})
	return pages


## The writes: per pool whose row says `acting`, whether the server sets its autoscaler by the
## plan and whether this plan wrote it, with the nodes it has and plans; and the last write
## seen this session per pool (the plan's time of day and the nodes it went to).
func acting_pages() -> Array:
	var pages := []
	if solver == null:
		return pages
	var rows := []
	var acting := 0
	for pool in solver.pools.slice(0, ROWS):
		if pool.acting_said:
			acting += 1 if pool.acting else 0
			rows.append({"cells": [tag(pool.name), "%d>%d" % [pool.nodes_now, pool.nodes_planned]], "lamps": [pool.acting, pool.wrote], "tone": ""})
	if rows.is_empty():
		return pages
	pages.append(_card("ACT", solver.mode.to_upper(), ["mode"]))
	pages.append({"kind": "lamps", "title": "SCALERS", "head": ["ACT", "WRT", "NODES"], "rows": rows, "from": ["pools[].acting", "pools[].wrote", "pools[].nodes_now", "pools[].nodes_planned"]})
	if not writes.is_empty():
		var last := []
		for name in writes:
			var write: Dictionary = writes[name]
			last.append({"cells": [tag(name), clock(str(write["at"])), "%d>%d" % [write["nodes_now"], write["nodes_planned"]]], "tone": ""})
		pages.append({"kind": "table", "title": "LAST WRITE", "head": ["", "AT", "NODES"], "rows": last.slice(maxi(last.size() - ROWS, 0)), "from": ["pools[].wrote", "planned_at", "pools[].nodes_now", "pools[].nodes_planned"]})
	return pages


## The planner's lines, newest first, as they are.
func message_pages() -> Array:
	var pages := []
	if messages.is_empty():
		return pages
	pages.append(_card("MSG", "%d" % messages.size(), []))
	pages.append({"kind": "lines", "title": "NEWEST FIRST", "lines": messages.duplicate(true), "from": []})
	return pages


## What the feed's `trace` says of the solve (nothing without one): {pool, incumbents: [{millis,
## per_hour}] in the order they were found, bound, gap, nodes}, a number the trace does not
## carry -1. The rows may spell their time `millis` or `ms` and their value `per_hour`,
## `objective` or `value`; the count of nodes explored `nodes` or `nodes_explored`.
static func trace_of(trace: Dictionary) -> Dictionary:
	var incumbents := []
	var rows: Variant = trace.get("incumbents")
	if rows is Array:
		for row in rows:
			if not row is Dictionary:
				continue
			var at := _first(row, ["millis", "ms"])
			var value := _first(row, ["per_hour", "objective", "value"])
			if value >= 0.0:
				incumbents.append({"millis": at, "per_hour": value})
	return {"pool": str(trace.get("pool", "")), "incumbents": incumbents, "bound": _first(trace, ["bound"]), "gap": _first(trace, ["gap"]), "nodes": int(_first(trace, ["nodes", "nodes_explored"]))}


## The solve's trace, from a feed that carries one: the plans the solver held one after the
## other as steps down to the last, with the bound's line under them, and the figures.
func trace_pages() -> Array:
	var pages := []
	if solver == null or solver.trace.is_empty():
		return pages
	var trace := trace_of(solver.trace)
	var incumbents: Array = trace["incumbents"]
	if incumbents.is_empty() and trace["bound"] < 0.0 and trace["gap"] < 0.0 and trace["nodes"] < 0:
		return pages
	pages.append(_card("TRC", "GAP %.1f%%" % (trace["gap"] * 100.0) if trace["gap"] >= 0.0 else "", ["trace.gap"]))
	if incumbents.size() >= 2:
		var values := []
		for row in incumbents:
			values.append(float(row["per_hour"]))
		pages.append({"kind": "plot", "title": "INCUMBENTS %d" % incumbents.size(), "series": [{"values": values, "tone": ""}], "steps": true, "level": trace["bound"], "low": "0", "high": money(_top([values], trace["bound"])),
			"from": ["trace.incumbents[]", "trace.bound"]})
	var rows := []
	if not incumbents.is_empty():
		rows.append({"cells": ["BEST", money(incumbents.back()["per_hour"])], "tone": ""})
	if trace["bound"] >= 0.0:
		rows.append({"cells": ["BOUND", money(trace["bound"])], "tone": ""})
	if trace["gap"] >= 0.0:
		rows.append({"cells": ["GAP", "%.1f%%" % (trace["gap"] * 100.0)], "tone": ""})
	if trace["nodes"] >= 0:
		rows.append({"cells": ["NODES", "%d" % trace["nodes"]], "tone": ""})
	pages.append({"kind": "table", "title": tag(trace["pool"]) if not str(trace["pool"]).is_empty() else "SOLVE", "head": [], "rows": rows, "from": ["trace.incumbents[]", "trace.bound", "trace.gap", "trace.nodes"]})
	return pages


## The time of day of a plan's `planned_at` (`2026-01-01T00:00:30Z`: `00:00:30`), the text
## itself when it is not such a time.
static func clock(planned_at: String) -> String:
	var at := planned_at.find("T")
	return planned_at.substr(at + 1, 8) if at >= 0 and planned_at.length() >= at + 9 else planned_at


func _pool(name: String) -> Solver.Pool:
	for pool in solver.pools:
		if pool.name == name:
			return pool
	return null


## The most among the `lists` of numbers and `level`.
static func _top(lists: Array, level: float) -> float:
	var top := maxf(level, 0.0)
	for list in lists:
		for value in list:
			top = maxf(top, float(value))
	return top


## The number of `row` under the first of `keys` it has, -1 without one.
static func _first(row: Dictionary, keys: Array) -> float:
	for key in keys:
		if row.get(key) is float or row.get(key) is int:
			return float(row[key])
	return -1.0

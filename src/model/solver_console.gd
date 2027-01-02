# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverConsole
extends RefCounted
## The node planner's console: what the newest plan says, sorted onto a few small data screens,
## each with a three-letter label and a loop of pages (a label card, then readouts: bars, plots,
## tables, a grid of nodes): on every plan it cuts to its next page, to the one with what the
## plan changed when there is one, builds it in a few steps, points at each changed thing in
## turn, and then stands still until the next plan. observe() takes every plan of the feed and keeps a short history of
## the plans seen this session; say() takes the planner's lines for the message screen; screens()
## answers the screens as plain data for the panel to draw (SolverConsolePanel). Nothing on a
## page is made up: every figure is a number of the feed's `solver` object (each page names its
## fields in `from`), a page whose numbers the feed does not carry is left out, and a screen
## without a page is dark. Pure.

## The screens, in the panel's order (two rows of four): the three quantities a plan trades
## (the money, the time, the nodes: the rings' own), how it was solved, the demand, what the
## server wrote to the pools' autoscalers, the planner's lines, and the node under the reticle
## (the solve's trace, when the feed carries one, is on the method's screen, and what the
## server wrote to the pools' autoscalers on the demand's), and how well the planner does.
const LABELS := ["MNY", "TIM", "NOD", "MTH", "DMD", "PRF", "MSG", "TGT"]
## The share of its time limit from which a solve's milliseconds are shown on the performance
## screen: under it they are as they should be and only the `SLV` band carries them.
const SOLVE_NEAR := 0.5
## Plans kept for the plots, lines kept for the message screen, and rows a table shows.
const HISTORY := 24
const MESSAGES := 6
const ROWS := 4
## Seconds after a plan lands at which each screen cuts to its next page after the one before
## it, so the screens cut one after the other instead of all at once. Between plans nothing
## moves: the console works when the planner does.
const STAGGER := 0.15
## A page builds in BUILD_STEPS steps of BUILD_STEP seconds after its screen cuts to it; then
## the screen points at what the plan changed, one thing after the other in the page's
## order, POINT_SECS each and POINTS at most, the thing blinking twice (BLINK seconds on, off,
## on); after that nothing moves until the next plan.
const BUILD_STEPS := 4
const BUILD_STEP := 0.15
const POINT_SECS := 0.45
const BLINK := 0.1
const POINTS := 4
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
## What the newest plan changed against the plan before, by key (`MNY/<pool>/planned`, see
## values_of): a number that differs, an autoscaler written, a line said since.
## Whether a measure of the performance screen stands badly (it flashes: the panel redraws for it).
var performance_bad := false
var changed := {}
## The bodies the scene's reticles are on, as the target screen shows them (aim()).
var targets: Array[Dictionary] = []
var _aimed := ""
## The page each screen shows since the newest plan, and showed before it, by label.
var shown := {}
var before := {}
## The wall clock at the newest feed answer (unix seconds; -1 unknown), and how the plans seen
## this session were made (`exact`, or the fallback's name: how many of each), for what the
## console works out of the planner's performance itself (derived()).
var unix := -1.0
var methods := {}
var _values := {}
var _fresh := 0
var _planned_at := ""


## Takes the feed's newest plan at `now`; true when it is a new one (a new `planned_at`).
func observe(plan: Solver, now: float, unix_now: float = -1.0) -> bool:
	revision += 1
	unix = unix_now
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
	if not plan.method.is_empty():
		methods[plan.method] = int(methods.get(plan.method, 0)) + 1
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
	var values := values_of(plan, readings)
	changed = differing(_values, values) if not history.is_empty() else {}
	for pool in plan.pools:
		if pool.wrote and not history.is_empty():
			changed["ACT/%s/wrote" % pool.name] = true
	_values = values
	_fresh = 0
	history.append(row)
	if history.size() > HISTORY:
		history.pop_front()
	for screen in screens():
		var label: String = screen["label"]
		if label == "TGT":
			continue  # it follows the scene's reticles, not the plans
		before[label] = shown.get(label, 0)
		shown[label] = next_page(screen["pages"], before[label], changed)
	return true


## What a plan says, as one flat table of its numbers by key, for telling two plans apart:
## `<screen>/<pool, type:<name>, node:<id> or work:<class>>/<field>`, and `TRC/<field>`.
static func values_of(plan: Solver, pools: Array[Solver.Reading]) -> Dictionary:
	var values := {}
	for index in pools.size():
		var reading := pools[index]
		var name := reading.pool
		values["MNY/%s/planned" % name] = reading.planned_per_hour
		values["MNY/%s/actual" % name] = reading.actual_per_hour
		values["MNY/%s/ceiling" % name] = reading.ceiling_per_hour
		values["MNY/%s/binds" % name] = reading.ceiling_binds
		values["MNY/%s/other" % name] = reading.other_per_hour
		values["TIM/%s/horizon" % name] = reading.horizon_secs
		values["TIM/%s/target" % name] = reading.target_secs
		values["TIM/%s/boot" % name] = reading.boot_secs
		values["NOD/%s/now" % name] = reading.nodes_now
		values["NOD/%s/add" % name] = reading.add
		values["NOD/%s/release" % name] = reading.release
		values["MTH/%s/objective" % name] = reading.objective
		values["MTH/%s/method" % name] = reading.method
		values["MTH/%s/binding" % name] = reading.binding
		values["DMD/%s/jobs" % name] = reading.jobs
		values["DMD/%s/unplaced" % name] = reading.unplaced
	for pool in plan.pools:
		values["MTH/%s/millis" % pool.name] = pool.solve_millis
		values["MTH/%s/other" % pool.name] = pool.other_horizon_secs
		values["DMD/%s/running" % pool.name] = pool.running
		values["DMD/%s/queued" % pool.name] = pool.queued
		values["DMD/%s/demand" % pool.name] = pool.demand
		values["DMD/%s/replicas" % pool.name] = pool.replicas
		values["ACT/%s/acting" % pool.name] = pool.acting
		values["ACT/%s/nodes" % pool.name] = "%d>%d" % [pool.nodes_now, pool.nodes_planned]
	for type in plan.types:
		values["NOD/type:%s/keep" % type.instance_type] = type.keep
		values["NOD/type:%s/add" % type.instance_type] = type.add
		values["NOD/type:%s/release" % type.instance_type] = type.release
	for node in plan.nodes:
		values["NOD/node:%s/state" % node.worker_id] = "%s %s %s" % [node.release, node.ahead, node.holds_work]
	for work in plan.work:
		values["DMD/%s/secs" % work_key(work)] = work.secs
		values["DMD/%s/jobs" % work_key(work)] = work.jobs
	if not plan.trace.is_empty():
		var trace := trace_of(plan.trace)
		var incumbents: Array = trace["incumbents"]
		values["TRC/best"] = incumbents.back()["per_hour"] if not incumbents.is_empty() else -1.0
		values["TRC/count"] = incumbents.size()
		values["TRC/bound"] = trace["bound"]
		values["TRC/gap"] = trace["gap"]
		values["TRC/nodes"] = trace["nodes"]
	return values


## A class of work by what it asks for (its seconds and jobs change from plan to plan).
static func work_key(work: Solver.Work) -> String:
	return "work:%s:%d:%d:%s" % [work.architecture, work.cpus_milli, work.memory_mb, work.placed]


## The keys both tables have whose values differ (a key only one of them has is no change:
## there is nothing to compare).
static func differing(old: Dictionary, new: Dictionary) -> Dictionary:
	var result := {}
	for key in new:
		if old.has(key) and (typeof(old[key]) != typeof(new[key]) or old[key] != new[key]):
			result[key] = true
	return result


## The page a screen cuts to on a plan: from the one after `from` on, the first with something
## the plan changed on it; the one after `from` when none has.
static func next_page(pages: Array, from: int, marks: Dictionary) -> int:
	if pages.is_empty():
		return 0
	for step in pages.size():
		var index := (from + 1 + step) % pages.size()
		if not highlights(pages[index], marks).is_empty():
			return index
	return (from + 1) % pages.size()


## Whether any of `keys` is among `marks`.
static func any_of(keys: Variant, marks: Dictionary) -> bool:
	if keys is Array:
		for key in keys:
			if key is String and marks.has(key):
				return true
	return false


## The things on `page` the plan changed (`marks`), in the page's order, each by its place:
## `r<row>` a row of bars, of nodes or of lamps, `r<row>c<column>` a figure of a table,
## `pt` the newest point of a plot, `p<index>` a point, `g<index>` a node's cell, `l<index>` a line.
static func highlights(page: Dictionary, marks: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if marks.is_empty():
		return found
	match page["kind"]:
		"bars", "stack", "lamps":
			for index in page["rows"].size():
				if any_of(page["rows"][index].get("keys"), marks):
					found.append("r%d" % index)
		"table":
			for index in page["rows"].size():
				var keys: Variant = page["rows"][index].get("keys")
				if keys is Array:
					for column in keys.size():
						if marks.has(keys[column]):
							found.append("r%dc%d" % [index, column])
		"plot":
			if any_of(page.get("keys"), marks):
				found.append("pt")
		"scatter":
			for index in page["points"].size():
				if any_of(page["points"][index].get("keys"), marks):
					found.append("p%d" % index)
		"grid":
			for index in page["cells"].size():
				if marks.has(page["cells"][index].get("key", "")):
					found.append("g%d" % index)
		"lines":
			for index in page["lines"].size():
				if marks.has("MSG/%d" % index):
					found.append("l%d" % index)
	return found


## How much of a page is built `local` seconds after its screen cut to it: a share in
## BUILD_STEPS steps, whole from the last step on (and before the cut, for the page that stands).
static func build_share(local: float) -> float:
	if local < 0.0:
		return 1.0
	return clampf(floorf(local / BUILD_STEP + 1.0e-4) + 1.0, 1.0, BUILD_STEPS) / BUILD_STEPS


## Which of `count` changed things the screen points at `local` seconds after its cut (-1:
## none, while the page builds and after the last was pointed at), and whether that thing
## shows in inverse at that moment (two blinks at the start of its turn).
static func pointer_at(local: float, count: int) -> int:
	var slot := int(floorf((local - BUILD_STEPS * BUILD_STEP) / POINT_SECS + 1.0e-4))
	return slot if slot >= 0 and slot < mini(count, POINTS) else -1


static func blink_on(local: float) -> bool:
	var into := fposmod(local - BUILD_STEPS * BUILD_STEP + 1.0e-4, POINT_SECS)
	return local >= BUILD_STEPS * BUILD_STEP - 1.0e-4 and (into < BLINK or (into >= 2.0 * BLINK and into < 3.0 * BLINK))


## A figure in `text` at `share` of its value, for a figure that counts up as its page builds
## (`$12.00` at a half: `$6.00`; the text itself at 1 and for a text without a figure).
static func counted(text: String, share: float) -> String:
	if share >= 1.0:
		return text
	var from := -1
	var to := -1
	for index in text.length():
		var digit := (text[index] >= "0" and text[index] <= "9") or (text[index] == "." and from >= 0)
		if digit and from < 0:
			from = index
		if from >= 0 and not digit:
			break
		if digit:
			to = index
	if from < 0:
		return text
	var figure := text.substr(from, to - from + 1)
	var decimals := figure.length() - figure.find(".") - 1 if "." in figure else 0
	return text.substr(0, from) + ("%.*f" % [decimals, whole(figure.to_float() * share, 0.5 * pow(10.0, -decimals))]) + text.substr(to + 1)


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
			labels.append("DMD")
			break
	return labels


## A line of the planner's for the message screen, as it is.
func say(text: String, tone: String) -> void:
	revision += 1
	_fresh = mini(_fresh + 1, MESSAGES)
	for index in MESSAGES:
		changed.erase("MSG/%d" % index)
	for index in _fresh:
		changed["MSG/%d" % index] = true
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


## The page (0..count-1) the screen `label` at `index` shows `since` seconds after the newest
## plan landed: the page that plan cut it to (next_page), and until its turn, STAGGER seconds
## after the screen before it, the page it showed before (`still`: all at once).
func page_of(index: int, label: String, count: int, since: float, still: bool = false) -> int:
	if count <= 0:
		return 0
	if label == "TGT":
		return count - 1  # the node under the reticle while there is one, else the card
	return posmod(int(shown.get(label, 0)) if still or since >= index * STAGGER else int(before.get(label, 0)), count)


## The screens as data, in LABELS' order: {label, state, pages}, `state` `warn` while the
## screen's quantity is bound (the money's by a spend ceiling, the nodes' by work without a
## node), `dark` for a screen without a page. A page is {kind, title, from, ...} (see the
## builders below); the first page of a lit screen is its label card.
func screens() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var built := {"MNY": money_pages(), "TIM": time_pages(), "NOD": node_pages(), "MTH": method_pages() + trace_pages(), "DMD": demand_pages() + acting_pages(), "PRF": performance_pages(),
		"MSG": message_pages(), "TGT": target_pages()}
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
	amount = whole(amount, 0.005)
	return "$%.2f" % amount if absf(amount) < 100.0 else "$%d" % roundi(amount)


## Dollars an hour in little room: a tenth under ten dollars, whole dollars from there.
static func rate(amount: float) -> String:
	amount = whole(amount, 0.05)
	return "$%.1f" % amount if absf(amount) < 9.95 else "$%d" % roundi(amount)


## `amount`, and plain 0 for one nearer nothing than `least` on either side: a figure is never
## written as a negative nothing (`-0.00`).
static func whole(amount: float, least: float) -> float:
	return 0.0 if absf(amount) < least else amount


## Seconds as a whole number.
static func secs(seconds: float) -> String:
	return "%dS" % roundi(whole(seconds, 0.5))


## A sum of dollars in little room: cents under ten dollars, a tenth under a hundred, whole
## dollars under ten thousand, thousands from there (`$0.04`, `$12.4`, `$124`, `$12.4K`).
static func sum(amount: float) -> String:
	amount = whole(amount, 0.005)
	var sign := "-" if amount < 0.0 else ""
	var size := absf(amount)
	if size < 9.995:
		return "%s$%.2f" % [sign, size]
	if size < 99.95:
		return "%s$%.1f" % [sign, size]
	if size < 9999.5:
		return "%s$%d" % [sign, roundi(size)]
	return "%s$%.1fK" % [sign, size / 1000.0]


## A length of time in its two largest units: seconds under a minute, minutes under an hour,
## then hours and minutes, then days and hours (`45S`, `32M`, `1H 32M`, `2H`, `3D 4H`).
static func span(seconds: float) -> String:
	var sign := "-" if seconds <= -0.5 else ""
	var whole_secs := roundi(absf(seconds))
	if whole_secs < 60:
		return "%s%dS" % [sign, whole_secs]
	var minutes := roundi(whole_secs / 60.0)
	if minutes < 60:
		return "%s%dM" % [sign, minutes]
	if minutes < 24 * 60:
		return "%s%dH" % [sign, minutes / 60] + (" %dM" % (minutes % 60) if minutes % 60 > 0 else "")
	var hours := roundi(whole_secs / 3600.0)
	return "%s%dD" % [sign, hours / 24] + (" %dH" % (hours % 24) if hours % 24 > 0 else "")


## A number of `row` under `key`, or null where there is none: unlike a count or a share, a
## sum that may be nothing or less has no number that could stand for `not said`.
static func _said(row: Dictionary, key: String) -> Variant:
	var value: Variant = row.get(key)
	return float(value) if value is float or value is int else null


## How the newest solve's own figures stand: {millis, gap}, each `` while it is as it should
## be, `warn` once it is worth a look (the solve took SOLVE_NEAR of its time limit or more; the
## plan stands over the proven bound by a gap that shows), `bad` when the solve took its whole
## limit. A figure that is not there is as it should be.
static func solve_marks(solve: Dictionary) -> Dictionary:
	var millis := _first(solve, ["millis"])
	var limit := _first(solve, ["limit_millis"])
	var marks := {"millis": "", "gap": ""}
	if millis >= 0.0 and limit > 0.0 and millis >= limit * SOLVE_NEAR:
		marks["millis"] = "bad" if millis >= limit else "warn"
	if whole(_first(solve, ["gap"]) * 100.0, 0.05) > 0.0:
		marks["gap"] = "warn"
	return marks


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
		bars.append({"name": tag(reading.pool), "share": reading.spend_share(), "mark": reading.actual_share(), "text": money(reading.planned_per_hour), "tone": "warn" if reading.ceiling_binds else "",
			"keys": ["MNY/%s/planned" % reading.pool, "MNY/%s/ceiling" % reading.pool, "MNY/%s/actual" % reading.pool, "MNY/%s/binds" % reading.pool]})
		rows.append({"cells": [tag(reading.pool), money(reading.actual_per_hour).trim_prefix("$"), money(reading.planned_per_hour).trim_prefix("$"),
			money(reading.ceiling_per_hour).trim_prefix("$") if reading.ceiling_per_hour > 0.0 else "--"], "tone": "warn" if reading.ceiling_binds else "",
			"keys": ["", "MNY/%s/actual" % reading.pool, "MNY/%s/planned" % reading.pool, "MNY/%s/ceiling" % reading.pool]})
	pages.append({"kind": "bars", "title": "$/H OF CEILING", "rows": bars, "from": ["pools[].planned_per_hour", "pools[].ceiling_per_hour", "pools[].actual_per_hour", "pools[].ceiling_binds"]})
	if history.size() >= 2:
		var plan_line := []
		var now_line := []
		for row in history:
			plan_line.append(float(row["planned"]))
			now_line.append(float(row["actual"]))
		var ceiling: float = history.back()["ceiling"]
		pages.append({"kind": "plot", "title": "$/H PLAN %d" % plans, "series": [{"values": now_line, "tone": "dim"}, {"values": plan_line, "tone": ""}], "level": ceiling if ceiling > 0.0 else -1.0,
			"low": "0", "high": money(_top([plan_line, now_line], ceiling)), "last": money(plan_line.back()),
			"keys": readings.map(func(reading: Solver.Reading) -> String: return "MNY/%s/planned" % reading.pool), "from": ["pools[].planned_per_hour", "pools[].actual_per_hour", "ceiling_per_hour", "planned_at"]})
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
		bars.append({"name": tag(reading.pool), "share": reading.time_share(), "mark": -1.0, "text": secs(reading.horizon_secs), "tone": "", "keys": ["TIM/%s/horizon" % reading.pool, "TIM/%s/target" % reading.pool]})
		rows.append({"cells": [tag(reading.pool), "%d" % roundi(reading.horizon_secs), "%d" % roundi(reading.target_secs) if reading.target_secs > 0.0 else "--",
			"%d" % roundi(reading.boot_secs) if reading.boot_secs >= 0.0 else "--"], "tone": "",
			"keys": ["", "TIM/%s/horizon" % reading.pool, "TIM/%s/target" % reading.pool, "TIM/%s/boot" % reading.pool]})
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
			pages.append({"kind": "plot", "title": "HORIZON PLAN %d" % plans, "series": series, "level": -1.0, "low": "0", "high": secs(top),
				"keys": readings.map(func(reading: Solver.Reading) -> String: return "TIM/%s/horizon" % reading.pool), "from": ["pools[].horizon_secs", "planned_at"]})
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
			rows.append({"cells": [WorkerFacts.short_type(type.instance_type), "%d" % type.keep, "+%d" % type.add, "-%d" % type.release], "tone": "", "type": type.instance_type,
				"keys": ["", "NOD/type:%s/keep" % type.instance_type, "NOD/type:%s/add" % type.instance_type, "NOD/type:%s/release" % type.instance_type]})
		pages.append({"kind": "table", "title": "TYPES", "head": ["", "KEP", "ADD", "REL"], "rows": rows, "chips": true, "from": ["types[].instance_type", "types[].keep", "types[].add", "types[].release"]})
	var stacks := []
	for reading in readings.slice(0, ROWS):
		stacks.append({"name": tag(reading.pool), "keep": maxi(reading.nodes_now - reading.release, 0), "release": reading.release, "add": reading.add, "text": "%d" % reading.nodes_now,
			"keys": ["NOD/%s/now" % reading.pool, "NOD/%s/add" % reading.pool, "NOD/%s/release" % reading.pool]})
	pages.append({"kind": "stack", "title": "NODES KEEP REL ADD", "rows": stacks, "from": ["pools[].nodes_now", "pools[].release", "pools[].add"]})
	if not solver.nodes.is_empty():
		var cells := []
		for node in solver.nodes:
			cells.append({"state": "release" if node.release else "ahead" if node.ahead else "keep", "held": node.holds_work, "type": node.instance_type, "key": "NOD/node:%s/state" % node.worker_id})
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
			"tone": "" if reading.method in ["exact", ""] else "warn",
			"keys": ["", "MTH/%s/objective" % reading.pool, "MTH/%s/method" % reading.pool, "MTH/%s/millis" % reading.pool if pool != null and pool.solve_millis >= 0.0 else "MTH/%s/binding" % reading.pool]})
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
		var points := [{"x": reading.horizon_secs, "y": reading.planned_per_hour, "kind": "plan", "keys": ["TIM/%s/horizon" % reading.pool, "MNY/%s/planned" % reading.pool]},
			{"x": other_secs, "y": reading.other_per_hour, "kind": "other", "keys": ["MTH/%s/other" % reading.pool, "MNY/%s/other" % reading.pool]}]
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
			bars.append({"name": tag(reading.pool), "share": float(reading.jobs) / most if most > 0 else 0.0, "mark": -1.0, "text": "%d" % reading.jobs, "tone": "warn" if reading.unplaced > 0 else "",
				"keys": ["DMD/%s/jobs" % reading.pool, "DMD/%s/unplaced" % reading.pool]})
	var rows := []
	for pool in solver.pools.slice(0, ROWS):
		if pool.demand >= 0 or pool.replicas >= 0:
			rows.append({"cells": [tag(pool.name), "%d" % pool.running, "%d" % pool.queued, "%d" % pool.demand if pool.demand >= 0 else "--", "%d" % pool.replicas if pool.replicas >= 0 else "--"], "tone": "",
				"keys": ["", "DMD/%s/running" % pool.name, "DMD/%s/queued" % pool.name, "DMD/%s/demand" % pool.name, "DMD/%s/replicas" % pool.name]})
	var classes := []
	for work in solver.work.slice(0, ROWS):
		classes.append({"cells": ["%.1f" % whole(work.cpus_milli / 1000.0, 0.05), "%.0fG" % (work.memory_mb / 1024.0), "%d" % roundi(work.secs), "%d" % work.jobs], "tone": "" if work.placed else "warn",
			"keys": ["", "", "DMD/%s/secs" % work_key(work), "DMD/%s/jobs" % work_key(work)]})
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
			rows.append({"cells": [tag(pool.name), "%d>%d" % [pool.nodes_now, pool.nodes_planned]], "lamps": [pool.acting, pool.wrote], "tone": "",
				"keys": ["ACT/%s/wrote" % pool.name, "ACT/%s/acting" % pool.name, "ACT/%s/nodes" % pool.name]})
	if rows.is_empty():
		return pages
	pages.append({"kind": "lamps", "title": "WRITES", "head": ["ACT", "WRT", "NODES"], "rows": rows, "from": ["pools[].acting", "pools[].wrote", "pools[].nodes_now", "pools[].nodes_planned"]})
	if not writes.is_empty():
		var last := []
		for name in writes:
			var write: Dictionary = writes[name]
			last.append({"cells": [tag(name), clock(str(write["at"])), "%d>%d" % [write["nodes_now"], write["nodes_planned"]]], "tone": "", "keys": ["", "ACT/%s/wrote" % name, ""]})
		pages.append({"kind": "table", "title": "LAST WRITE", "head": ["", "AT", "NODES"], "rows": last.slice(maxi(last.size() - ROWS, 0)), "from": ["pools[].wrote", "planned_at", "pools[].nodes_now", "pools[].nodes_planned"]})
	return pages


## Takes the bodies the scene's reticles are on this frame (target_rows); the screens are made
## again only when something of them that shows has changed.
func aim(rows: Array[Dictionary]) -> void:
	var aimed := ""
	for row in rows:
		aimed += "%s|%s|%d|%s|%s|%s|%s;" % [row["id"], row["lock"] >= 1.0, row["lit"], row["decided"], row.get("cpu", ""), row.get("jobs", ""), row["index"]]
	targets = rows
	if aimed != _aimed:
		_aimed = aimed
		revision += 1


## What the target screen says of each body a reticle of the scene is on (SolverShow.targets):
## the reticle's own state as it is, and of the body what the model knows: a worker's name,
## its cpu (percent) and the jobs assigned to it of those it takes at once; a host's cpus
## allocated of its cpus and its running jobs; the type the plan names for it, else the one
## its plate wears. A number the model does not have is left out.
static func target_rows(aimed: Array[Dictionary], world: World, fleet: Fleet) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for target in aimed:
		var row := target.duplicate()
		row["name"] = str(target["id"])
		if target["kind"] == "worker":
			var worker: Bodies.Worker = world.workers.get(target["id"]) if world != null else null
			if worker != null:
				row["name"] = world.worker_label(worker)
				if worker.cpu is float or worker.cpu is int:
					row["cpu"] = "%d%%" % roundi(float(worker.cpu))
				if worker.assigned >= 0:
					row["jobs"] = "%d/%d" % [worker.assigned, worker.slots] if worker.slots >= 0 else "%d" % worker.assigned
			if str(row["type"]).is_empty() and fleet != null and world != null:
				row["type"] = fleet.machine_types.worker_type(world, fleet, target["id"])
		elif fleet != null:
			for host in fleet.hosts:
				if host.name == target["id"]:
					if host.cpus_total > 0:
						row["cpu"] = "%d/%d" % [host.cpus_alloc, host.cpus_total]
					row["jobs"] = "%d" % host.job_ids.size()
					if str(row["type"]).is_empty():
						row["type"] = fleet.machine_types.host_type(fleet, host)
					break
		rows.append(row)
	return rows


## The node under the reticle: a block per reticle of the scene (the workers', the hosts'),
## each the body the reticle is on at this moment. Without a reticle the screen keeps its card.
func target_pages() -> Array:
	var pages := []
	if solver == null:
		return pages
	pages.append(_card("TGT", "%d" % solver.nodes.size() if not solver.nodes.is_empty() else "", ["nodes[]"]))
	if not targets.is_empty():
		pages.append({"kind": "target", "title": "RETICLE", "rows": targets.duplicate(true), "from": ["nodes[]", "pools[]", "the reticles' own state"]})
	return pages


## The share of the spend that bought nothing: what was spent an hour over the least that
## would have done the same work (-1 without both).
static func waste(money: Dictionary) -> float:
	var actual := _first(money, ["actual_per_hour"])
	var oracle := _first(money, ["oracle_per_hour"])
	return clampf((actual - oracle) / actual, 0.0, 1.0) if actual > 0.0 and oracle >= 0.0 else -1.0


## How far the wait's band runs, as a multiple of the target, and the share of waste above
## which the spend is bad.
const WAIT_BAD := 2.0
const WASTE_BAD := 0.5


## The mark of a measure the console worked out itself from the plan, where the feed does not
## measure the planner (derived()).
const DERIVED := "~"


## What the console can work out of the planner's performance from the plan alone, for a feed
## without the `performance` section (or without a part of it), in that section's own form:
## `money` is what the pools cost an hour now against the ceiling for all nodes (no least
## that would have done the work: the plan does not say it, so there is no waste); `fit` is
## per pool the nodes that hold work, the nodes the plan releases (there, and over what it
## plans) as idle, and the nodes it adds while work waits as short; `solve` is the solve's
## milliseconds (the server's `solve`, else the most among the pools), its limit and its gap
## where the server says them, the plan's age by the clock, and the shares of the plans seen
## this session that were exact or not. The wait cannot be worked out from a plan: there is
## none. A part with nothing to go on is left out.
func derived() -> Dictionary:
	var parts := {}
	if solver == null:
		return parts
	var actual := 0.0
	var pools := []
	for index in readings.size():
		var reading := readings[index]
		actual += reading.actual_per_hour
		var pool: Solver.Pool = solver.pools[index] if index < solver.pools.size() else null
		var waits := reading.unplaced > 0 or (pool != null and pool.queued > 0) or (reading.jobs >= 0 and reading.held >= 0 and reading.jobs > reading.held)
		if reading.nodes_now > 0 or reading.add > 0 or reading.release > 0:  # a pool the plan says no nodes of is no measure
			pools.append({"name": reading.pool, "busy": maxi(reading.held, 0), "idle": reading.release, "short": reading.add if waits else 0})
	if actual > 0.0 or solver.ceiling_per_hour > 0.0:
		parts["money"] = {"actual_per_hour": actual}
		if solver.ceiling_per_hour > 0.0:
			parts["money"]["ceiling_per_hour"] = solver.ceiling_per_hour
	if not pools.is_empty():
		parts["fit"] = {"pools": pools}
	var solve := {}
	var millis := _first(solver.solve, ["millis"])
	for pool in solver.pools:
		millis = maxf(millis, pool.solve_millis)
	if millis >= 0.0:
		solve["millis"] = millis
	if _first(solver.solve, ["time_limit_secs"]) > 0.0:
		solve["limit_millis"] = _first(solver.solve, ["time_limit_secs"]) * 1000.0
	var gap := _first(solver.solve, ["gap"])
	if gap < 0.0 and not solver.trace.is_empty():
		gap = trace_of(solver.trace)["gap"]
	if gap >= 0.0:
		solve["gap"] = gap
	var planned := Time.get_unix_time_from_datetime_string(solver.planned_at) if solver.planned_at.contains("T") else 0
	if unix >= 0.0 and planned > 0:
		solve["age_secs"] = maxf(unix - planned, 0.0)
	var seen := 0
	for method in methods:
		seen += int(methods[method])
	if seen > 0:
		var exact := float(int(methods.get("exact", 0))) / seen
		solve["shares"] = {"optimal": exact, "limit": 0.0, "greedy": 1.0 - exact, "fallback": 0.0}
	if not solve.is_empty():
		parts["solve"] = solve
	return parts


## How each measure of the planner's performance stands: {wait, money, fit, solve}, each
## `good`, `bad` or `dim` (nothing to judge by: no number, or nothing was asked of the
## planner). A measure is never good for want of a number and never bad without one.
## - wait: bad when the 95th percentile of what jobs waited for a node is over the target,
##   good when it is within it; dim without both, or when no job waited in the window.
## - money: bad when the spend is over its ceiling; dim when no work was done at all (the
##   least that would have done it is nothing: an idle fleet's floor is not waste); else bad
##   when more than WASTE_BAD of the spend bought nothing and the idle nodes, a spare one a
##   pool allowed, outnumber the nodes at work (without the fit's counts: on the waste
##   alone); else good. Dim without the least that would have done the work.
## - fit: bad when a pool was short of nodes for work that waited, else good; dim without pools.
## - solve: bad when the solve took its whole time limit, or any plan of the window stopped at
##   the limit or was made without the solver (`shares.limit`, `shares.fallback` above
##   nothing); good when the solver earned something: plans that ended off the greedy answer
##   and saved money (`beat_greedy.differed` and `saved_per_hour` above nothing); else dim: a
##   solver whose plans match the greedy ones is at no fault, it only earns nothing.
static func states(performance: Dictionary) -> Dictionary:
	var wait: Dictionary = performance.get("wait") if performance.get("wait") is Dictionary else {}
	var spend: Dictionary = performance.get("money") if performance.get("money") is Dictionary else {}
	var fit: Dictionary = performance.get("fit") if performance.get("fit") is Dictionary else {}
	var solve: Dictionary = performance.get("solve") if performance.get("solve") is Dictionary else {}
	var result := {"wait": "dim", "money": "dim", "fit": "dim", "solve": "dim"}
	var p95 := _first(wait, ["p95_secs"])
	var target := _first(wait, ["target_secs"])
	if p95 >= 0.0 and target > 0.0 and _first(wait, ["jobs"]) != 0.0:
		result["wait"] = "bad" if p95 > target else "good"
	var idle := 0.0
	var short := 0.0
	var busy := 0.0
	var pools := _rows(fit.get("pools"))
	for pool in pools:
		idle += maxf(_first(pool, ["idle"]), 0.0)
		short += maxf(_first(pool, ["short"]), 0.0)
		busy += maxf(_first(pool, ["busy"]), 0.0)
	if not pools.is_empty():
		result["fit"] = "bad" if short > 0.0 else "good"
	var actual := _first(spend, ["actual_per_hour"])
	var ceiling := _first(spend, ["ceiling_per_hour"])
	var oracle := _first(spend, ["oracle_per_hour"])
	if actual >= 0.0 and ceiling > 0.0 and actual > ceiling:
		result["money"] = "bad"
	elif actual > 0.0 and oracle > 0.0:
		var spare := pools.is_empty() or idle - pools.size() > busy
		result["money"] = "bad" if waste(spend) > WASTE_BAD and spare else "good"
	var millis := _first(solve, ["millis"])
	var limit := _first(solve, ["limit_millis"])
	var shares: Dictionary = solve.get("shares") if solve.get("shares") is Dictionary else {}
	var beat: Dictionary = solve.get("beat_greedy") if solve.get("beat_greedy") is Dictionary else {}
	if (limit > 0.0 and millis >= limit) or _first(shares, ["limit"]) > 0.0 or _first(shares, ["fallback"]) > 0.0:
		result["solve"] = "bad"
	elif _first(beat, ["differed"]) > 0.0 and _first(beat, ["saved_per_hour"]) > 0.0:
		result["solve"] = "good"
	return result


## One verdict on the planner, after the worst of its measures (states): {word, driver, tone}.
## `SLOW` when the wait is bad (driver `WAIT`) or the fit is (`FIT`); else `COSTLY` when the
## money is bad (`MNY`); else `STUCK` when the solver's own health is (`SLV`): all `bad`.
## With nothing bad: `WELL` (`good`) when at least one of the wait, the money and the fit is
## good; else `NO DATA` (`dim`).
static func verdict(performance: Dictionary) -> Dictionary:
	var how := states(performance)
	for bad in [["wait", "SLOW", "WAIT"], ["fit", "SLOW", "FIT"], ["money", "COSTLY", "MNY"], ["solve", "STUCK", "SLV"]]:
		if how[bad[0]] == "bad":
			return {"word": bad[1], "driver": bad[2], "tone": "bad"}
	if how["wait"] == "good" or how["money"] == "good" or how["fit"] == "good":
		return {"word": "WELL", "driver": "", "tone": "good"}
	return {"word": "NO DATA", "driver": "", "tone": "dim"}


## Which way the solver's plans went against the greedy answer, both sides named in that
## order: the plans that ended on the solver's own answer, then the plans that ended on the
## greedy one (`3:13` of 16 plans, 3 of them off the greedy answer).
static func own_to_greedy(differed: float, plans: float) -> String:
	var own := maxi(roundi(differed), 0)
	return "%d:%d" % [own, maxi(roundi(plans) - own, 0)]


## How well the planner does its job, from the feed's `performance` and, for every part of it
## the feed does not have, from what the console works out of the plan itself (derived(),
## marked with DERIVED after the measure's name): never nothing while there is a plan. The
## verdict on its card; the four measures as bands (the wait jobs had for a node against the
## target with a stroke at the median, the spend of its ceiling with a stroke at the least
## that would have done the work, the nodes that stood idle or were short, the solve's time
## of its limit), each in the tone of how it stands and `--` where the feed does not measure
## it; the wait over the last hours with the target's line; the money's figures; per pool
## the nodes idle (to the right) and short (to the left) of what the work needed; and the
## solver's own health: the shares of its plans that were proven best, stopped at the time
## limit, greedy or made without it, with the time, the gap and the plan's age.
func performance_pages() -> Array:
	var pages := []
	if solver == null:
		return pages
	var own := derived()
	var performance := {}
	var worked_out := {}
	for part in ["wait", "money", "fit", "solve"]:
		if solver.performance.get(part) is Dictionary:
			performance[part] = solver.performance[part]
		elif own.has(part):
			performance[part] = own[part]
			worked_out[part] = true
	var wait: Dictionary = performance.get("wait", {})
	var spend: Dictionary = performance.get("money", {})
	var fit: Dictionary = performance.get("fit", {})
	var solve: Dictionary = performance.get("solve", {})
	var of_the_feed := {}
	for part in performance:
		if not worked_out.has(part):
			of_the_feed[part] = performance[part]
	var said := verdict(of_the_feed)  # a measure the console worked out itself is shown, and judged by nothing
	var how := states(of_the_feed)
	performance_bad = "bad" in how.values()
	var some := worked_out.has("money") or worked_out.has("fit") or worked_out.has("wait")
	pages.append({"kind": "card", "title": "PRF", "figure": "%s%s%s" % [said["word"], " " + said["driver"] if not str(said["driver"]).is_empty() else "", DERIVED if some and said["word"] == "NO DATA" else ""], "tone": said["tone"],
		"from": ["performance"] if worked_out.is_empty() else ["performance", "pools[]", "ceiling_per_hour", "solve", "planned_at"]})
	var bands := []
	var p95 := _first(wait, ["p95_secs"])
	var target := _first(wait, ["target_secs"])
	var p50 := _first(wait, ["p50_secs"])
	var scale := maxf(target * WAIT_BAD, 1.0)
	bands.append({"name": "WAIT", "share": clampf(p95 / scale, 0.0, 1.0) if p95 >= 0.0 and target > 0.0 else -1.0, "mark": clampf(p50 / scale, 0.0, 1.0) if p50 >= 0.0 and target > 0.0 else -1.0,
		"limit": 1.0 / WAIT_BAD if target > 0.0 else -1.0, "text": secs(p95) if p95 >= 0.0 else "--", "tone": how["wait"]})
	var actual := _first(spend, ["actual_per_hour"])
	var ceiling := _first(spend, ["ceiling_per_hour"])
	var oracle := _first(spend, ["oracle_per_hour"])
	var wasted := waste(spend)
	var top := maxf(ceiling, actual)
	bands.append({"name": "MNY" + (DERIVED if worked_out.has("money") else ""), "share": clampf(actual / top, 0.0, 1.0) if actual >= 0.0 and top > 0.0 else -1.0, "mark": clampf(oracle / top, 0.0, 1.0) if oracle >= 0.0 and top > 0.0 else -1.0, "limit": -1.0,
		"text": "%d%% %s/H" % [roundi(wasted * 100.0), rate(maxf(actual - oracle, 0.0))] if wasted >= 0.0 else money(actual) if actual >= 0.0 else "--",
		"tone": how["money"]})
	var idle := 0
	var short := 0
	var busy := 0
	var pools := _rows(fit.get("pools"))
	for pool in pools:
		idle += maxi(int(_first(pool, ["idle"])), 0)
		short += maxi(int(_first(pool, ["short"])), 0)
		busy += maxi(int(_first(pool, ["busy"])), 0)
	bands.append({"name": "FIT" + (DERIVED if worked_out.has("fit") else ""), "share": clampf(float(busy) / (busy + idle + short), 0.0, 1.0) if busy + idle + short > 0 else (-1.0 if pools.is_empty() else 1.0), "mark": -1.0, "limit": -1.0,
		"text": "+%d -%d" % [idle, short] if not pools.is_empty() else "--", "tone": how["fit"]})
	var millis := _first(solve, ["millis"])
	var limit := _first(solve, ["limit_millis"])
	var shares: Dictionary = solve.get("shares") if solve.get("shares") is Dictionary else {}
	var poor := maxf(_first(shares, ["fallback"]), 0.0) + maxf(_first(shares, ["greedy"]), 0.0)
	var beat: Dictionary = solve.get("beat_greedy") if solve.get("beat_greedy") is Dictionary else {}
	var beat_plans := _first(beat, ["plans"])
	var differed := maxf(_first(beat, ["differed"]), 0.0)
	var saved := _first(beat, ["saved_per_hour"])
	bands.append({"name": "SLV" + (DERIVED if worked_out.has("solve") else ""), "share": clampf(millis / limit, 0.0, 1.0) if millis >= 0.0 and limit > 0.0 else -1.0, "mark": -1.0, "limit": -1.0, "text": own_to_greedy(differed, beat_plans) if beat_plans > 0.0 else "%dMS" % roundi(millis) if millis >= 0.0 else "--",
		"tone": how["solve"]})
	pages.append({"kind": "bars", "title": said["word"], "rows": bands, "from": ["performance.wait", "performance.money", "performance.fit", "performance.solve"]})
	var seen := []
	for row in _rows(wait.get("history")):
		if _first(row, ["p95_secs"]) >= 0.0:
			seen.append(_first(row, ["p95_secs"]))
	if seen.size() >= 2:
		pages.append({"kind": "plot", "title": "WAIT P95 %dH" % maxi(roundi(_first(wait, ["history_secs"]) / 3600.0), 1) if _first(wait, ["history_secs"]) > 0.0 else "WAIT P95", "series": [{"values": seen, "tone": ""}], "level": target,
			"low": "0", "high": secs(_top([seen], target)), "last": secs(seen.back()), "from": ["performance.wait.history[]", "performance.wait.target_secs"]})
	if actual >= 0.0:
		var rows := [{"cells": ["SPENT", money(actual)], "tone": ""}]
		if oracle >= 0.0:
			rows.append({"cells": ["NEEDED", money(oracle)], "tone": ""})
		if ceiling > 0.0:
			rows.append({"cells": ["CEILING", money(ceiling)], "tone": "bad" if actual > ceiling and not worked_out.has("money") else ""})
		if wasted >= 0.0:
			rows.append({"cells": ["WASTE", "%d%% %s" % [roundi(wasted * 100.0), money(maxf(actual - oracle, 0.0))]], "tone": how["money"] if how["money"] != "dim" else ""})
		pages.append({"kind": "table", "title": "$/H" + (DERIVED if worked_out.has("money") else ""), "head": [], "rows": rows, "from": ["performance.money"] if not worked_out.has("money") else ["pools[].actual_per_hour", "ceiling_per_hour"]})
	if not pools.is_empty():
		var signed := []
		for pool in pools.slice(0, ROWS):
			signed.append({"name": tag(str(pool.get("name", ""))), "over": maxi(int(_first(pool, ["idle"])), 0), "under": maxi(int(_first(pool, ["short"])), 0)})
		var overruled := _first(fit, ["overruled"])
		pages.append({"kind": "signed", "title": ("SHORT IDLE" if overruled < 0.0 else "OVERRULED %d" % roundi(overruled)) + (DERIVED if worked_out.has("fit") else ""), "rows": signed,
			"from": ["performance.fit.pools[]", "performance.fit.overruled"] if not worked_out.has("fit") else ["pools[].held", "pools[].release", "pools[].add", "pools[].queued"]})
	if not shares.is_empty() or millis >= 0.0:
		var parts := []
		for key in ["optimal", "limit", "greedy", "fallback"]:
			parts.append({"name": key, "share": maxf(_first(shares, [key]), 0.0)})
		var rows := []
		if beat_plans > 0.0:
			rows.append({"cells": ["OWN:GREEDY", own_to_greedy(differed, beat_plans)], "tone": "good" if differed > 0.0 and saved > 0.0 else ""})
		# What the solver's plans saved over the greedy ones for the same work, summed by the
		# feed over its own window: a sum the feed does not say is `--`, never a nothing.
		var summed: Dictionary = beat.get("saved") if beat.get("saved") is Dictionary else {}
		var dollars: Variant = _said(summed, "dollars")
		var sooner: Variant = _said(summed, "secs")
		rows.append({"cells": ["$ SAVED", sum(dollars) if dollars != null else "--"], "tone": "good" if dollars != null and dollars >= 0.005 else ""})
		rows.append({"cells": ["TIME SAVED", span(sooner) if sooner != null else "--"], "tone": "good" if sooner != null and sooner >= 0.5 else ""})
		# The solve's own milliseconds and gap stand here only while they are not as they should
		# be; the `SLV` band and the trace carry them at all times.
		# One row is theirs, the last: the gap before the milliseconds (the stroke under the bar
		# says those as well), and the plan's age while both are as they should be.
		var marks := solve_marks(solve)
		if not str(marks["gap"]).is_empty():
			rows.append({"cells": ["GAP", "%.1f%%" % (_first(solve, ["gap"]) * 100.0)], "tone": marks["gap"]})
		elif not str(marks["millis"]).is_empty():
			rows.append({"cells": ["MS", "%d/%d" % [roundi(millis), roundi(limit)]], "tone": marks["millis"]})
		elif _first(solve, ["age_secs"]) >= 0.0:
			rows.append({"cells": ["AGE", secs(_first(solve, ["age_secs"]))], "tone": ""})
		var budget := clampf(millis / limit, 0.0, 1.0) if not str(marks["millis"]).is_empty() else -1.0
		pages.append({"kind": "shares", "title": "SOLVES" + (DERIVED if worked_out.has("solve") else ""), "parts": parts if not shares.is_empty() else [], "rows": rows, "budget": budget, "budget_tone": marks["millis"], "from": ["performance.solve"]})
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
	if incumbents.size() >= 2:
		var values := []
		for row in incumbents:
			values.append(float(row["per_hour"]))
		pages.append({"kind": "plot", "title": "INCUMBENTS %d" % incumbents.size(), "series": [{"values": values, "tone": ""}], "steps": true, "level": trace["bound"], "low": "0", "high": money(_top([values], trace["bound"])),
			"last": money(values.back()), "keys": ["TRC/best", "TRC/count"],
			"from": ["trace.incumbents[]", "trace.bound"]})
	var rows := []
	if not incumbents.is_empty():
		rows.append({"cells": ["BEST", money(incumbents.back()["per_hour"])], "tone": "", "keys": ["", "TRC/best"]})
	if trace["bound"] >= 0.0:
		rows.append({"cells": ["BOUND", money(trace["bound"])], "tone": "", "keys": ["", "TRC/bound"]})
	if trace["gap"] >= 0.0:
		rows.append({"cells": ["GAP", "%.1f%%" % whole(trace["gap"] * 100.0, 0.05)], "tone": "", "keys": ["", "TRC/gap"]})
	if trace["nodes"] >= 0:
		rows.append({"cells": ["NODES", "%d" % trace["nodes"]], "tone": "", "keys": ["", "TRC/nodes"]})
	if not rows.is_empty():
		pages.append({"kind": "table", "title": "TRACE %s" % tag(trace["pool"]) if not str(trace["pool"]).is_empty() else "TRACE", "head": [], "rows": rows, "from": ["trace.incumbents[]", "trace.bound", "trace.gap", "trace.nodes"]})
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


static func _rows(list: Variant) -> Array:
	var rows := []
	if list is Array:
		for row in list:
			if row is Dictionary:
				rows.append(row)
	return rows


## The number of `row` under the first of `keys` it has, -1 without one.
static func _first(row: Dictionary, keys: Array) -> float:
	for key in keys:
		if row.get(key) is float or row.get(key) is int:
			return float(row[key])
	return -1.0

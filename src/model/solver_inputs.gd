# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverInputs
extends RefCounted
## The node planner's inputs as its server lists them (through the control server's
## `GET /control/solver/inputs`, see the README), and the changes an operator has staged but
## not applied. Each input says what it is, its unit, its bounds or choices, what the next plan
## uses, what it would use without an override, and who overrode it, when and why. An input
## that is not `live` is listed with its owner and cannot be changed from here.
##
## A staged change changes nothing: it is what the dry run is asked about (`dry_request`), and
## only `apply_request`, with a name and a reason, asks for it to be made. `null` staged for an
## input means: back to its default.

const INPUTS := "/control/solver/inputs"
const DRY_RUN := "/control/solver/dry-run"
const LOG := "/control/solver/log"
## The lever an apply goes through (its level, its key and its log are the resolve view's).
const LEVER := "solver-inputs"
const KILL := "solver-kill-switch"
const GROUPS := ["acting", "objective", "budget", "floor", "pool", "base", "sizes", "solver"]
const NUMBER := "number"
const INTEGER := "integer"
const BOOLEAN := "boolean"
const ENUM := "enum"
## The group of the inputs that say whether the plan is acted on: the kill switch turns them off.
const ACTING := "acting"
## A range wider than this is shown and stepped on a logarithmic track.
const WIDE := 400.0
const PREFIXES := ["plan_", "pool_", "base_"]


class Knob:
	var name := ""
	var scope := ""
	var group := ""
	var meaning := ""
	var unit := ""
	var type := NUMBER
	var low := 0.0
	var high := 0.0
	var bounded := false
	var choices: PackedStringArray = []
	var value: Variant = null
	var default: Variant = null
	var overridden := false
	var changed_by := ""
	var changed_at := ""
	var reason := ""
	var note := ""
	var live := true
	var owner := ""

	## How a change names it: `name`, or `name@scope`.
	func key() -> String:
		return name if scope.is_empty() else "%s@%s" % [name, scope]

	## Two or three words: the name without its family's prefix, and its scope's first word.
	func label() -> String:
		var short := name
		for prefix: String in PREFIXES:
			if short.begins_with(prefix) and group != "acting":
				short = short.substr(prefix.length())
		short = short.replace("_", " ")
		return short if scope.is_empty() else "%s %s" % [short, scope.get_slice("-", 0).replace("x86_64", "x86").replace("aarch64", "arm")]

	func numeric() -> bool:
		return type in [NUMBER, INTEGER]

	func wide() -> bool:
		return bounded and high - low > WIDE

	## Where `amount` stands on the input's track, 0..1.
	func share(amount: float) -> float:
		if not bounded or high <= low:
			return 0.0
		if wide():
			return clampf(log(1.0 + amount - low) / log(1.0 + high - low), 0.0, 1.0)
		return clampf((amount - low) / (high - low), 0.0, 1.0)

	## The value a share of the track stands for.
	func at_share(part: float) -> float:
		var amount := low + (exp(part * log(1.0 + high - low)) - 1.0 if wide() else part * (high - low))
		return _snap(amount)

	## One step up or down from `amount`: a hundredth of the range, in round numbers; on a
	## wide range a tenth of the amount itself.
	func stepped(amount: float, by: int) -> float:
		var size := maxf(absf(amount - low) * 0.1, (high - low) / 2000.0) if wide() else (high - low) / 100.0
		size = _round_step(size)
		if type == INTEGER:
			size = maxf(1.0, size)
		return _snap(amount + by * size)

	func _snap(amount: float) -> float:
		amount = clampf(amount, low, high) if bounded else amount
		if type == INTEGER:
			return roundf(amount)
		return snappedf(amount, 0.01) if high - low < 10.0 else snappedf(amount, 0.5)

	static func _round_step(size: float) -> float:
		if size <= 0.0:
			return 1.0
		var power := pow(10.0, floorf(log(size) / log(10.0)))
		var lead := size / power
		return (1.0 if lead < 1.5 else 2.0 if lead < 3.5 else 5.0 if lead < 7.5 else 10.0) * power

	## A value in a few characters, with its unit's first word where that is short.
	func word(amount: Variant) -> String:
		if amount == null:
			return "—"
		match type:
			BOOLEAN:
				return "on" if amount else "off"
			ENUM:
				return str(amount)
		var number := float(amount)
		var text := str(int(number)) if type == INTEGER or is_equal_approx(number, roundf(number)) else "%.2f" % number
		if unit.begins_with("USD"):
			return "$" + text
		if unit in ["s", "%"]:
			return text + unit
		return text


var known := false
var revision := 0
var plan_every := 0.0
var persisted := true
var inputs: Array[Knob] = []
## The server's change log, newest first: rows of {revision, at, operator, reason, kind, changes}.
var entries: Array = []
## Staged changes: key -> value (null: back to the default).
var staged := {}
## The dry run of what is staged ({} before one answered), and whether it is of what is staged now.
var dry := {}
var dry_fresh := false
var error := ""


## Takes the server's list in; a document without one makes the inputs unknown.
func update(document: Variant) -> void:
	known = document is Dictionary and document.get("inputs") is Array
	if not known:
		inputs = []
		return
	revision = int(_number(document.get("revision")))
	plan_every = _number(document.get("plan_every_secs"))
	persisted = not (document.get("persisted") is bool and not document["persisted"])
	inputs = []
	for row in document["inputs"]:
		if not row is Dictionary:
			continue
		var input := Knob.new()
		input.name = str(row.get("name", ""))
		input.scope = str(row["scope"]) if row.get("scope") is String else ""
		input.group = str(row.get("group", ""))
		input.meaning = str(row.get("meaning", ""))
		input.unit = str(row.get("unit", ""))
		input.type = str(row.get("type", NUMBER))
		input.bounded = (row.get("min") is float or row.get("min") is int) and (row.get("max") is float or row.get("max") is int)
		input.low = _number(row.get("min"))
		input.high = _number(row.get("max"))
		if row.get("choices") is Array:
			input.choices = PackedStringArray(row["choices"])
		input.value = row.get("value")
		input.default = row.get("default")
		input.overridden = str(row.get("source", "")) == "override"
		input.changed_by = str(row["changed_by"]) if row.get("changed_by") is String else ""
		input.changed_at = str(row["changed_at"]) if row.get("changed_at") is String else ""
		input.reason = str(row["reason"]) if row.get("reason") is String else ""
		input.note = str(row["note"]) if row.get("note") is String else ""
		input.live = not (row.get("live") is bool and not row["live"])
		input.owner = str(row.get("owner", ""))
		inputs.append(input)
	for key: String in staged.keys():
		var input := by_key(key)
		if input == null or not input.live or (staged[key] != null and _same(staged[key], input.value)) or (staged[key] == null and not input.overridden):
			staged.erase(key)
			dry_fresh = false


func by_key(key: String) -> Knob:
	for input in inputs:
		if input.key() == key:
			return input
	return null


## The live inputs of a group, and the ones that are only listed.
func of_group(group: String) -> Array[Knob]:
	return inputs.filter(func(input: Knob) -> bool: return input.live and input.group == group)


func listed_only() -> Array[Knob]:
	return inputs.filter(func(input: Knob) -> bool: return not input.live)


## Whether the plan is acted on: 1 while any acting input is on, 0 when every one is off (the
## switch to advisory turns them all off; one that is off by its own default does not make the
## planner half advisory); -1 when the server lists none.
func acting() -> float:
	var on := 0
	var all := 0
	for input in inputs:
		if input.group == ACTING and input.type == BOOLEAN and input.live:
			all += 1
			if input.value is bool and input.value:
				on += 1
	return -1.0 if all == 0 else (1.0 if on > 0 else 0.0)


## What the input stands at with the staged change: its value, the staged one, or its default.
func shown(input: Knob) -> Variant:
	if not staged.has(input.key()):
		return input.value
	return input.default if staged[input.key()] == null else staged[input.key()]


func is_staged(input: Knob) -> bool:
	return staged.has(input.key())


## Stages `wanted` for an input (null: its default); staging what stands unstages it.
func stage(input: Knob, wanted: Variant) -> void:
	if not input.live:
		return
	if wanted != null and input.numeric():
		wanted = input._snap(float(wanted))
		if input.type == INTEGER:
			wanted = int(wanted)
	if (wanted == null and not input.overridden) or (wanted != null and _same(wanted, input.value)):
		staged.erase(input.key())
	else:
		staged[input.key()] = wanted
	dry_fresh = false
	error = ""


## A step of the input's control: a number one step, a switch over, a choice to the next.
func step(input: Knob, by: int) -> void:
	var now: Variant = shown(input)
	match input.type:
		BOOLEAN:
			stage(input, not bool(now))
		ENUM:
			if not input.choices.is_empty():
				stage(input, input.choices[posmod(input.choices.find(str(now)) + by, input.choices.size())])
		_:
			stage(input, input.stepped(float(now) if now != null else input.low, by))


func clear() -> void:
	staged.clear()
	dry = {}
	dry_fresh = false
	error = ""


## Stages the undoing of `operator`'s newest change in the log; false when there is none.
func stage_revert(operator: String) -> bool:
	for entry in entries:
		if not entry is Dictionary or str(entry.get("operator", "")) != operator or str(entry.get("kind", "change")) != "change" or not entry.get("changes") is Array:
			continue
		for change in entry["changes"]:
			var key := str(change.get("name", "")) + ("@" + str(change["scope"]) if change.get("scope") is String and change["scope"] != "" else "")
			var input := by_key(key)
			if input != null:
				stage(input, null if str(change.get("from_source", "")) == "default" else change.get("from"))
		return true
	return false


## The dry run of what is staged: {path, body}.
func dry_request() -> Dictionary:
	return {"path": DRY_RUN, "body": {"changes": staged.duplicate()}}


func take_dry(ok: bool, answer: Dictionary) -> void:
	if ok and answer.get("now") is Dictionary and answer.get("would") is Dictionary:
		dry = answer
		dry_fresh = true
		var rejected: Array = answer["rejected"] if answer.get("rejected") is Array else []
		error = "" if rejected.is_empty() else "%s: %s" % [str(rejected[0].get("name", "")), str(rejected[0].get("why", "refused"))]
	else:
		dry_fresh = false
		error = str(answer.get("error", "no dry run"))


## Whether what is staged may be applied: something is staged and its dry run is in and valid.
func ready() -> bool:
	return not staged.is_empty() and dry_fresh and error.is_empty() and not (dry.get("valid") is bool and not dry["valid"])


## The preview of the apply (the resolve view's lever): {path, body}.
func apply_request(operator: String, reason: String) -> Dictionary:
	return {"path": ResolveDesk.PREVIEW, "body": {"lever": LEVER, "target": {"kind": "", "id": "", "name": ""}, "by": operator, "reason": reason,
		"changes": staged.duplicate(), "expect_revision": revision}}


## A plan of the dry run in a few numbers: {rate, horizon, nodes, add, release, unplaced,
## types: {type: {keep, add, release}}} of its `side` ("now", "would") and `part` ("pool",
## "workers"); {} without it.
func plan_of(side: String, part: String) -> Dictionary:
	var plan: Variant = dry.get(side, {}).get(part) if dry.get(side) is Dictionary else null
	if not plan is Dictionary:
		return {}
	var types := {}
	var add := 0
	var release := 0
	var keep := 0
	for row in plan.get("types", []):
		if not row is Dictionary:
			continue
		types[str(row.get("instance_type", ""))] = {"keep": int(_number(row.get("keep"))), "add": int(_number(row.get("add"))), "release": int(_number(row.get("release")))}
		add += int(_number(row.get("add")))
		release += int(_number(row.get("release")))
		keep += int(_number(row.get("keep")))
	return {"rate": _number(plan.get("rate_per_hour")), "horizon": _number(plan.get("horizon_secs")), "nodes": int(_number(plan.get("nodes"))) if plan.has("nodes") else keep + add,
		"keep": keep, "add": add, "release": release, "unplaced": int(_number(plan.get("unplaced_jobs"))), "types": types, "ceiling_binds": plan.get("ceiling_binds") is bool and plan["ceiling_binds"]}


static func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0

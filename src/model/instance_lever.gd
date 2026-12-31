# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name InstanceLever
extends RefCounted
## The instance-type levers of a control server (`GET /control/levers`): per worker class (the
## exec hosts of a pool, a node group of workers, a Slurm partition) the instance type it runs on
## now and every type it could run on (all the region offers that fit the class), each with its
## vcpus, memory and price per hour, and optionally how many of its hosts are `awake` now (a
## class that stops idle hosts: only those are paid for by the hour). The types are a list to pick from, each row with what it
## would change against the current type already worked out (vcpus, memory, the price per hour
## for one host and for the whole class at its host count, whether running work would be
## disturbed), sortable and filtered by typing. Picking a row other than the current one arms it and asks the
## server what that would mean (`GET /control/lever/whatif`: the hosts that would change, the
## price per hour before and after, whether running work would be disturbed, how an apply would
## go about it); Enter then asks to confirm, and Enter again applies when the server lets this
## lever apply at all. A server that only reads (`apply` is not "enabled") answers LOCKED and the
## handle springs back. The stages after a confirmed apply (applying, awaiting an operator, done,
## failed) come from the server's answer alone. The handle eases between detents (Spacing).

const LEVERS_PATH := "/control/levers"
const WHATIF_PATH := "/control/lever/whatif"
## The plan for a pull (`GET /control/lever/plan?class=..&type=..`): what the server computes would
## happen (`computed`, lines) and, where the class's type is under an infrastructure plan tool,
## that tool's own read-only plan: `status` (running, done or unavailable), `summary`, `changes`
## ([{address, action}], this type's own), `pending` (changes planned whatever the type) and,
## when it cannot be planned, `missing` in plain words. Asked again every PLAN_EVERY seconds
## while it runs.
const PLAN_PATH := "/control/lever/plan"
const PLAN_EVERY := 3.0
## The stages a lever goes through, in the order its lamps stand.
const STAGES: Array[String] = ["armed", "confirm", "applying", "done"]
const REST := "rest"
const LOCKED := "locked"
const AWAITING := "awaiting"
const FAILED := "failed"
## Seconds the LOCKED lamp shows before the handle springs back to the current detent.
const LOCK_SECONDS := 2.5
const SORTS: Array[String] = ["price", "vcpu", "memory", "name"]
const KINDS := {"exec_hosts": "exec hosts", "node_group": "node group", "slurm_partition": "slurm partition", "dispatch": "dispatch server"}

var levers: Array[Dictionary] = []
var error := ""
## The lever shown, the detent the handle is pulled to and where the handle is now (eased).
var index := 0
var detent := 0
var handle := 0.0
var stage := REST
var stage_for := 0.0
## The server's what-if for the pull under way ({} until it answers), and the pull it is for.
var whatif := {}
var _asked := ""
## The list: what is typed to filter it, how it is sorted, and the row the cursor is on.
var plan := {}
## The plan state keeper as the server reports it ({} when it reports none): state, since,
## baseline_at, drift.
var keeper := {}
var _plan_asked := -INF
var filter := ""
var sort := SORTS[0]
var cursor := 0


## The levers of a `GET /control/levers` answer: every one with an id, its numbers typed.
static func parse(document: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not document is Dictionary or not document.get("levers") is Array:
		return result
	for row in document["levers"]:
		if not row is Dictionary or str(row.get("id", "")).is_empty():
			continue
		var allowed: Array[Dictionary] = []
		for entry in row.get("allowed") if row.get("allowed") is Array else []:
			if entry is Dictionary and str(entry.get("type", "")):
				allowed.append({"type": str(entry["type"]), "vcpu": int(_number(entry.get("vcpu"))), "mem_gb": _number(entry.get("mem_gb")), "usd_h": _number(entry.get("usd_h"))})
		result.append({"id": str(row["id"]), "label": str(row.get("label", row["id"])), "kind": str(row.get("kind", "")), "current": str(row.get("current", "")),
			"hosts": int(_number(row.get("hosts"), -1.0)), "busy": int(_number(row.get("busy"), -1.0)), "awake": int(_number(row.get("awake"), -1.0)), "allowed": allowed, "error": str(row.get("error", "")),
			"mechanism": str(row.get("mechanism", "")), "apply": str(row.get("apply", "not enabled"))})
	return result


static func _number(value: Variant, otherwise: float = 0.0) -> float:
	return float(value) if value is float or value is int else otherwise


## The hosts of a class that are paid for by the hour now: the ones awake when the server says
## how many are (`awake`: a class whose hosts are stopped while idle), else all of them. A price
## change for the class counts these, so it follows the hosts as they start and stop.
static func paying(lever_: Dictionary) -> int:
	var awake := int(lever_.get("awake", -1))
	return maxi(awake if awake >= 0 else int(lever_.get("hosts", -1)), 0)


## The levers as the server lists them now: the one shown stays shown (by its id), and the
## handle stays where it is pulled unless that type left the lever.
func observe(document: Variant) -> void:
	var shown := str(lever().get("id", ""))
	var pulled := pulled_type()
	levers = parse(document)
	error = str(document.get("error", "")) if document is Dictionary else "no answer"
	keeper = keeper_of(document.get("keeper") if document is Dictionary else null)
	index = 0
	for at in levers.size():
		if levers[at]["id"] == shown:
			index = at
	var at_rest := stage == REST or types().find(pulled) < 0
	var first := shown.is_empty()
	if at_rest:
		_rest()
	else:
		detent = types().find(pulled)
	if first:
		home()
	cursor = clampi(cursor, 0, maxi(rows().size() - 1, 0))


## The lever shown ({} without any).
func lever() -> Dictionary:
	return levers[index] if index >= 0 and index < levers.size() else {}


func types() -> Array:
	return lever().get("allowed", []).map(func(row: Dictionary) -> String: return row["type"])


## The detent of the type the class runs on now (-1 when it is not one of the allowed types).
func current_detent() -> int:
	return types().find(str(lever().get("current", "")))


func pulled_type() -> String:
	var all := types()
	return all[detent] if detent >= 0 and detent < all.size() else ""


func _rest() -> void:
	detent = maxi(current_detent(), 0)
	stage = REST
	stage_for = 0.0
	whatif = {}
	_asked = ""
	plan = {}
	_plan_asked = -INF


## Another class's lever (`step` +1 or -1, round the list); its handle starts on its current type.
func next_lever(step: int) -> void:
	if levers.is_empty():
		return
	index = posmod(index + step, levers.size())
	_rest()
	handle = float(detent)
	filter = ""
	home()


## Pulls the handle `step` detents (inside the lever). Off the current type the lever is armed
## and the what-if is asked again; back on it the lever is at rest. Not while an apply runs.
func pull(step: int) -> void:
	if stage in ["applying", AWAITING] or types().is_empty():
		return
	detent = clampi(detent + step, 0, types().size() - 1)
	whatif = {}
	_asked = ""
	plan = {}
	_plan_asked = -INF
	stage = REST if detent == current_detent() else "armed"
	stage_for = 0.0


## A pull the server already holds (a request written down and still pending, as a feed reports
## it): the handle goes to that type and the lever waits for an operator. Nothing when the type
## is not one of the lever's.
func hold(type: String) -> void:
	var at := types().find(type)
	if at < 0:
		return
	if detent != at or stage != AWAITING:
		stage_for = 0.0
	detent = at
	stage = AWAITING
	whatif = {}
	_asked = ""


## The pull the server held is gone (cancelled, or carried out): a waiting lever is at rest again.
func release() -> void:
	if stage == AWAITING:
		_rest()


## The cursor goes to `type`'s row and picks it, as a click on the row would (the filter is
## cleared so the row is listed); false when the lever has no such type.
func pick(type: String) -> bool:
	if types().find(type) < 0:
		return false
	filter = ""
	var listed := rows()
	for at in listed.size():
		if listed[at]["type"] == type:
			cursor = at
	choose()
	return true


## Enter: an armed lever with its what-if asks to confirm; a confirmed one applies when the
## server lets this lever apply, else it is LOCKED (and springs back). Returns "apply" when the
## owner is to send the apply, "" otherwise.
func press() -> String:
	if stage == "armed" and not whatif.is_empty() and not whatif.has("error"):
		stage = "confirm"
		stage_for = 0.0
	elif stage == "confirm":
		stage_for = 0.0
		if str(lever().get("apply", "")) == "enabled":
			stage = "applying"
			return "apply"
		stage = LOCKED
	elif stage in ["done", FAILED, LOCKED]:
		_rest()
	return ""


## Esc: one step back (confirm -> armed -> rest); true when there was a step to take.
func back() -> bool:
	if stage == "confirm":
		stage = "armed"
	elif stage in ["armed", "done", FAILED, LOCKED]:
		_rest()
	else:
		return false
	stage_for = 0.0
	return true


## The what-if the owner is to ask the server for now ("" when none is due): the path with the
## class and the type, once per pull.
func whatif_due() -> String:
	if stage != "armed" or not whatif.is_empty() or pulled_type().is_empty():
		return ""
	var path := "%s?class=%s&type=%s" % [WHATIF_PATH, str(lever()["id"]).uri_encode(), pulled_type().uri_encode()]
	if path == _asked:
		return ""
	_asked = path
	return path


## The what-if for the pull under way as the row itself has it, before (or without) the server's
## answer: the same numbers the picked row shows, so the readout never disagrees with the row.
## {} at rest.
func row_whatif() -> Dictionary:
	if stage == REST or pulled_type().is_empty():
		return {}
	var shown := lever()
	for row in rows_of(shown):
		if row["type"] == pulled_type():
			var hosts := int(shown.get("hosts", -1))
			return {"class": shown["id"], "from": str(shown.get("current", "")), "to": row["type"], "same": row["current"], "hosts": hosts, "affected": 0 if row["current"] else maxi(hosts, 0),
				"busy": int(shown.get("busy", -1)), "awake": int(shown.get("awake", -1)), "disturbs": null if row["disturbs"] == "unknown" else row["disturbs"] == "yes", "usd_h_delta": row["d_class"],
				"mechanism": str(shown.get("mechanism", "")), "apply": str(shown.get("apply", "not enabled")), "local": true}
	return {}


## What the readout shows: the picked row's own numbers from the levers as they are read now (the
## hosts, how many change, the price change for the class, whether running work is disturbed),
## so the row and the readout always count the same hosts at the same moment and both follow a
## count that changes while the panel is open; of the server's what-if only how an apply would go
## about it (and its error, should the row be gone).
func shown_whatif() -> Dictionary:
	var row := row_whatif()
	if row.is_empty():
		return whatif
	if not whatif.is_empty() and not whatif.has("error") and str(whatif.get("mechanism", "")):
		row["mechanism"] = str(whatif["mechanism"])
	return row


## The plan the owner is to ask the server for at `now` ("" when none is due): once for the pull
## under way, then every PLAN_EVERY seconds while the server says it is still running.
func plan_due(now: float) -> String:
	if stage not in ["armed", "confirm"] or pulled_type().is_empty():
		return ""
	var waiting := plan.is_empty() or str(plan.get("status", "")) == "running"
	if not waiting or now - _plan_asked < PLAN_EVERY:
		return ""
	_plan_asked = now
	return plan_path()


func plan_path() -> String:
	return "%s?class=%s&type=%s" % [PLAN_PATH, str(lever().get("id", "")).uri_encode(), pulled_type().uri_encode()]


## The server's answer to a plan: kept when it is for the pull under way. One that failed is an
## unavailable plan with what the server said, never a bare error.
func observe_plan(path: String, ok: bool, answer: Dictionary) -> void:
	if path != plan_path() or stage not in ["armed", "confirm"]:
		return
	plan = answer if ok else {"status": "unavailable", "missing": str(answer.get("error", "no answer from the control server")), "computed": plan.get("computed", [])}


## The plan as lines for the readout: [{text, tone}] with tone "head", "good", "warn", "dim" or
## "text": its state, this type's own changes (the resource's last two name parts and what
## happens to it, PLAN_ROWS at most), what is pending regardless, what is missing, and the
## server's computed description when the tool has nothing of its own to list.
static func plan_lines(plan_: Dictionary) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	if plan_.is_empty():
		return lines
	var status := str(plan_.get("status", ""))
	var changes: Array = plan_.get("changes", []) if plan_.get("changes") is Array else []
	if status == "running":
		lines.append({"text": "planning…", "tone": "dim"})
	elif status == "done":
		lines.append({"text": str(plan_.get("summary", "")), "tone": "good" if changes.is_empty() else "warn"})
		for index in mini(changes.size(), PLAN_ROWS):
			lines.append({"text": "%s %s" % [action_glyph(str(changes[index].get("action", ""))), short_address(str(changes[index].get("address", "")))], "tone": "text"})
		if changes.size() > PLAN_ROWS:
			lines.append({"text": "+%d more" % (changes.size() - PLAN_ROWS), "tone": "dim"})
		var pending := int(_number(plan_.get("pending")))
		if pending > 0:
			lines.append({"text": "%d other change%s pending whatever the type" % [pending, "" if pending == 1 else "s"], "tone": "dim"})
	else:
		lines.append({"text": str(plan_.get("missing", "no plan")), "tone": "warn"})
	if status != "done" or changes.is_empty():
		for line in plan_.get("computed", []) if plan_.get("computed") is Array else []:
			lines.append({"text": "· " + str(line), "tone": "dim"})
	return lines


const PLAN_ROWS := 5


## What happens to a resource as a glyph: replaced ⟳, created +, destroyed −, changed in place ~.
static func action_glyph(action: String) -> String:
	return {"replaced": "⟳", "created": "+", "destroyed": "−", "updated in-place": "~"}.get(action, "•")


## A resource's address by its last two parts (`node_group.workers["x86"]` of a longer module path).
static func short_address(address: String) -> String:
	var cut := address
	while cut.begins_with("module."):
		var close := cut.find("].")
		var dot := cut.find(".", 7)
		var next := close + 2 if close >= 0 and (dot < 0 or cut.find("[") < dot) else dot + 1
		if next <= 0 or next >= cut.length():
			break
		cut = cut.substr(next)
	return cut


## The server's answer to a what-if: kept when it is for the pull under way.
func observe_whatif(path: String, ok: bool, answer: Dictionary) -> void:
	if path != _asked or stage != "armed":
		return
	whatif = answer if ok else {"error": str(answer.get("error", "no answer"))}


## The server's answer to an apply: its `stage` (applying, awaiting, done or failed) is the lever's.
func observe_apply(ok: bool, answer: Dictionary) -> void:
	var said := str(answer.get("stage", "done" if ok else FAILED))
	stage = said if said in ["applying", AWAITING, "done", FAILED] else (FAILED if not ok else "done")
	stage_for = 0.0


## A frame: the handle eases to its detent, and a LOCKED lever springs back after LOCK_SECONDS.
func update(dt: float) -> void:
	stage_for += dt
	if stage == LOCKED and stage_for > LOCK_SECONDS:
		_rest()
	handle = Spacing.step(handle, float(detent), dt, HANDLE_SPEED)


## The fastest the handle travels (detents per second).
const HANDLE_SPEED := 6.0


## The rows of the list for the lever shown: every allowed type that matches the filter (a part of
## its name), sorted (`price`: the cheapest first, the unpriced last; `vcpu` and `memory`: the
## smallest first; `name`), each {type, vcpu, mem_gb, usd_h, priced, current, d_vcpu, d_mem,
## d_usd (per host and hour; null when either price is unknown), d_class (for the hosts paid for
## now, see `paying`),
## disturbs ("no" for the current type, else "yes", "no" or "unknown" by the class's busy count)}.
func rows() -> Array[Dictionary]:
	return rows_of(lever(), filter, sort)


static func rows_of(lever_: Dictionary, filter_: String = "", sort_: String = "price") -> Array[Dictionary]:
	var allowed: Array = lever_.get("allowed", [])
	var current := str(lever_.get("current", ""))
	var base := {}
	for row in allowed:
		if row["type"] == current:
			base = row
	var hosts := maxi(int(lever_.get("hosts", -1)), 0)
	var busy := int(lever_.get("busy", -1))
	var result: Array[Dictionary] = []
	for row in allowed:
		if filter_ and not str(row["type"]).containsn(filter_):
			continue
		var is_current: bool = row["type"] == current
		var priced: bool = float(row["usd_h"]) > 0.0
		var both: bool = priced and not base.is_empty() and float(base["usd_h"]) > 0.0
		var d_usd: Variant = float(row["usd_h"]) - float(base["usd_h"]) if both else null
		result.append({"type": row["type"], "vcpu": int(row["vcpu"]), "mem_gb": float(row["mem_gb"]), "usd_h": float(row["usd_h"]), "priced": priced, "current": is_current,
			"d_vcpu": int(row["vcpu"]) - int(base.get("vcpu", row["vcpu"])), "d_mem": float(row["mem_gb"]) - float(base.get("mem_gb", row["mem_gb"])),
			"d_usd": d_usd, "d_class": float(d_usd) * paying(lever_) if d_usd != null else null,
			"disturbs": "no" if is_current or hosts == 0 else ("unknown" if busy < 0 else ("yes" if busy > 0 else "no"))})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match sort_:
			"vcpu":
				if a["vcpu"] != b["vcpu"]:
					return a["vcpu"] < b["vcpu"]
			"memory":
				if a["mem_gb"] != b["mem_gb"]:
					return a["mem_gb"] < b["mem_gb"]
			"price":
				if a["priced"] != b["priced"]:
					return a["priced"]
				if a["usd_h"] != b["usd_h"]:
					return a["usd_h"] < b["usd_h"]
		return str(a["type"]).naturalnocasecmp_to(str(b["type"])) < 0)
	return result


## The cursor moves `step` rows (inside the list).
func move(step: int) -> void:
	cursor = clampi(cursor + step, 0, maxi(rows().size() - 1, 0))


## The cursor goes to the current type's row (the top when it is filtered out).
func home() -> void:
	var listed := rows()
	cursor = 0
	for index in listed.size():
		if listed[index]["current"]:
			cursor = index


## The row under the cursor is picked: off the current type the lever is armed for it (and its
## what-if asked), on it the lever is at rest. Not while an apply runs.
func choose() -> void:
	var listed := rows()
	if stage in ["applying", AWAITING] or cursor < 0 or cursor >= listed.size():
		return
	detent = types().find(listed[cursor]["type"])
	whatif = {}
	_asked = ""
	plan = {}
	_plan_asked = -INF
	stage = REST if detent == current_detent() else "armed"
	stage_for = 0.0


## Typing filters the list (letters, digits, `.` and `-`); the cursor goes to the top.
func type(character: String) -> void:
	filter += character.to_lower()
	cursor = 0


func erase() -> void:
	filter = filter.left(filter.length() - 1)
	cursor = 0


func next_sort() -> void:
	sort = SORTS[(SORTS.find(sort) + 1) % SORTS.size()]
	home()


## A change against the current type as text: +8, -16, ±0 (a whole number or one decimal).
static func delta_text(delta: float) -> String:
	if absf(delta) < 0.05:
		return "±0"
	var whole := absf(delta - roundf(delta)) < 0.05
	return ("%+d" % int(roundf(delta))) if whole else ("%+.1f" % delta)


## Each allowed type's three bars against the lever's largest: [{type, vcpu, mem, price}] (0..1).
static func bars(allowed: Array) -> Array[Dictionary]:
	var most := {"vcpu": 1.0, "mem_gb": 0.001, "usd_h": 0.0001}
	for row in allowed:
		for key in most:
			most[key] = maxf(most[key], float(row[key]))
	var result: Array[Dictionary] = []
	for row in allowed:
		result.append({"type": row["type"], "vcpu": float(row["vcpu"]) / most["vcpu"], "mem": float(row["mem_gb"]) / most["mem_gb"], "price": float(row["usd_h"]) / most["usd_h"]})
	return result


## The what-if in short parts for the readout: {hosts, delta (signed $/h text), cheaper,
## disturbs ("yes", "no" or "unknown"), mechanism, error}.
static func readout(answer: Dictionary) -> Dictionary:
	if answer.is_empty() or answer.has("error"):
		return {"error": str(answer.get("error", ""))}
	var delta: Variant = answer.get("usd_h_delta")
	var disturbs: Variant = answer.get("disturbs")
	return {"error": "", "from": str(answer.get("from", "")), "to": str(answer.get("to", "")), "affected": int(_number(answer.get("affected"))), "hosts": int(_number(answer.get("hosts"), -1.0)),
		"awake": int(_number(answer.get("awake"), -1.0)),
		"busy": int(_number(answer.get("busy"), -1.0)), "delta": price_text(float(delta)) if delta is float or delta is int else "?",
		"cheaper": (delta is float or delta is int) and float(delta) < 0.0, "disturbs": "unknown" if disturbs == null else ("yes" if disturbs else "no"),
		"mechanism": str(answer.get("mechanism", ""))}


## A price change per hour with its sign: +$1.20/h, -$0.43/h, ±$0/h.
static func price_text(delta: float) -> String:
	if absf(delta) < 0.005:
		return "±$0/h"
	return "%s$%.2f/h" % ["+" if delta > 0.0 else "-", absf(delta)]


## Which of the stage lamps is lit: the index in STAGES (-1 at rest; AWAITING lights `applying`,
## FAILED and LOCKED light none of them and show their own lamp).
func lamp() -> int:
	return STAGES.find("applying" if stage == AWAITING else stage)


## The keeper block of a levers document, reduced to what the chip shows; {} without one.
static func keeper_of(block: Variant) -> Dictionary:
	if not (block is Dictionary) or str(block.get("state", "")) in ["", "off"]:
		return {}
	return {"state": str(block.get("state", "")), "since": _number(block.get("since")), "baseline_at": _number(block.get("baseline_at")), "drift": int(_number(block.get("drift"), -1.0))}


## A span of seconds as the chip says it: under a minute, minutes, hours, days.
static func span(seconds: float) -> String:
	if seconds < 60.0:
		return "<1 m"
	if seconds < 3600.0:
		return "%d m" % int(seconds / 60.0)
	if seconds < 172800.0:
		return "%d h" % int(seconds / 3600.0)
	return "%d d" % int(seconds / 86400.0)


## The small status chip of the plan state: {text, tone} (tone good | warn | dim), {} when the
## server keeps none. ok shows the baseline's age and how many changes are pending whatever
## the type; every other state says in plain words why a plan may be old or missing.
static func keeper_chip(kept: Dictionary, now: float) -> Dictionary:
	if kept.is_empty():
		return {}
	var state := str(kept.get("state", ""))
	var since := span(maxf(now - float(kept.get("since", now)), 0.0))
	match state:
		"ok":
			var drift := int(kept.get("drift", -1))
			var text := "plan state ok · %s" % span(maxf(now - float(kept.get("baseline_at", now)), 0.0))
			return {"text": text + (" · %d pending" % drift if drift > 0 else ""), "tone": "good"}
		"starting":
			return {"text": "plan state starting", "tone": "dim"}
		"stale":
			return {"text": "plan state stale · %s" % since, "tone": "warn"}
		"creds expired":
			return {"text": "plan state: sign-in expired · %s" % since, "tone": "warn"}
		"creds unavailable":
			return {"text": "plan state: no cloud access · %s" % since, "tone": "warn"}
		"no state":
			return {"text": "plan state: none on this server", "tone": "warn"}
	return {"text": "plan state: %s · %s" % [state, since], "tone": "warn"}

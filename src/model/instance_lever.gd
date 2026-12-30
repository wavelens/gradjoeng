# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name InstanceLever
extends RefCounted
## The instance-type levers of a control server (`GET /control/levers`): per worker class (the
## exec hosts of a pool, a node group of workers, a Slurm partition) the instance type it runs on
## now and the types it may be pulled to, each with its vcpus, memory and price per hour. A lever
## has a detent per allowed type; pulling the handle off the current one arms it and asks the
## server what that would mean (`GET /control/lever/whatif`: the hosts that would change, the
## price per hour before and after, whether running work would be disturbed, how an apply would
## go about it); Enter then asks to confirm, and Enter again applies when the server lets this
## lever apply at all. A server that only reads (`apply` is not "enabled") answers LOCKED and the
## handle springs back. The stages after a confirmed apply (applying, awaiting an operator, done,
## failed) come from the server's answer alone. The handle eases between detents (Spacing).

const LEVERS_PATH := "/control/levers"
const WHATIF_PATH := "/control/lever/whatif"
## The stages a lever goes through, in the order its lamps stand.
const STAGES: Array[String] = ["armed", "confirm", "applying", "done"]
const REST := "rest"
const LOCKED := "locked"
const AWAITING := "awaiting"
const FAILED := "failed"
## Seconds the LOCKED lamp shows before the handle springs back to the current detent.
const LOCK_SECONDS := 2.5
const KINDS := {"exec_hosts": "exec hosts", "node_group": "node group", "slurm_partition": "slurm partition"}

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
			"hosts": int(_number(row.get("hosts"), -1.0)), "busy": int(_number(row.get("busy"), -1.0)), "allowed": allowed, "error": str(row.get("error", "")),
			"mechanism": str(row.get("mechanism", "")), "apply": str(row.get("apply", "not enabled"))})
	return result


static func _number(value: Variant, otherwise: float = 0.0) -> float:
	return float(value) if value is float or value is int else otherwise


## The levers as the server lists them now: the one shown stays shown (by its id), and the
## handle stays where it is pulled unless that type left the lever.
func observe(document: Variant) -> void:
	var shown := str(lever().get("id", ""))
	var pulled := pulled_type()
	levers = parse(document)
	error = str(document.get("error", "")) if document is Dictionary else "no answer"
	index = 0
	for at in levers.size():
		if levers[at]["id"] == shown:
			index = at
	var at_rest := stage == REST or types().find(pulled) < 0
	if at_rest:
		_rest()
	else:
		detent = types().find(pulled)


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


## Another class's lever (`step` +1 or -1, round the list); its handle starts on its current type.
func next_lever(step: int) -> void:
	if levers.is_empty():
		return
	index = posmod(index + step, levers.size())
	_rest()
	handle = float(detent)


## Pulls the handle `step` detents (inside the lever). Off the current type the lever is armed
## and the what-if is asked again; back on it the lever is at rest. Not while an apply runs.
func pull(step: int) -> void:
	if stage in ["applying", AWAITING] or types().is_empty():
		return
	detent = clampi(detent + step, 0, types().size() - 1)
	whatif = {}
	_asked = ""
	stage = REST if detent == current_detent() else "armed"
	stage_for = 0.0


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

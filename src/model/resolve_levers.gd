# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ResolveLevers
extends RefCounted
## The levers of the resolve view: what an operator can do about a finding, in three groups.
## A read looks and changes nothing; a reversible lever has a way back (its `undo`, or it runs
## out by itself); a destructive one has none. The console never acts on a cluster itself: a
## lever is a request to the control server, which says for each one whether it may be pulled
## (`GET /control/resolve`, see the README): its permission level, whether its backend is
## there, and its bounds. A lever the server does not offer is shown, switched off, with what
## it needs; it is never hidden and never acted out.

const READ := "read"
const REVERSIBLE := "reversible"
const DESTRUCTIVE := "destructive"
const GROUPS := [READ, REVERSIBLE, DESTRUCTIVE]

## The permission levels the server sets per lever: nobody; the person at the console alone;
## the person, and an assistant on that person's word.
const OFF := "off"
const OPERATOR := "operator-only"
const SHARED := "operator+assistant"

## How a lever is confirmed after its preview: a press; a press held for HOLD_SECONDS; the
## target's name typed out.
const PRESS := "press"
const HOLD := "hold"
const TYPE := "type"
const HOLD_SECONDS := 1.2

## id, group, label, the kind of body it needs ("" for none), its confirmation, its way back.
const TABLE := [
	["evaluation-failures", READ, "failing builds", "evaluation", PRESS, ""],
	["queue-reasons", READ, "why jobs wait", "pool", PRESS, ""],
	["node-inspect", READ, "inspect node", "node", PRESS, ""],
	["pod-reason", READ, "pod events", "pod", PRESS, ""],
	["healer-recent", READ, "healer log", "", PRESS, ""],
	["storage-use", READ, "storage use", "", PRESS, ""],
	["feed-status", READ, "feed health", "", PRESS, ""],
	["live-changes", READ, "live changes", "", PRESS, ""],
	["retry-build", REVERSIBLE, "retry build", "build", PRESS, ""],
	["rerun-evaluation", REVERSIBLE, "re-run evaluation", "evaluation", PRESS, ""],
	["drain-worker", REVERSIBLE, "drain worker", "worker", HOLD, "undrain"],
	["hold-node", REVERSIBLE, "hold node", "node", HOLD, "resume"],
	["pin-scaler-min", REVERSIBLE, "pin pool minimum", "pool", HOLD, "release"],
	["exec-host-override", REVERSIBLE, "exec host on", "exec_host", HOLD, "release"],
	["healer-pause-rule", REVERSIBLE, "pause healer", "healer", HOLD, "resume"],
	["solver-kill-switch", REVERSIBLE, "planner advisory", "", HOLD, "acting"],
	["solver-inputs", REVERSIBLE, "planner inputs", "", HOLD, "revert"],
	["abort-evaluation", DESTRUCTIVE, "abort evaluation", "evaluation", TYPE, ""],
	["release-orphan-builds", DESTRUCTIVE, "release held builds", "worker", TYPE, ""],
	["restart-worker", DESTRUCTIVE, "restart worker", "worker", TYPE, ""],
	["store-gc-now", DESTRUCTIVE, "collect garbage", "", TYPE, ""],
	["rollback-live-change", DESTRUCTIVE, "roll back change", "change", TYPE, ""],
]

## Why a lever cannot be pulled, as its chip says it.
const NO_SERVER := "control server"
const NO_LEVERS := "levers on the control server"
const NO_OPERATOR := "--operator"
const NO_KEY := "key file"
const VIEW_ONLY := "view only"


class Lever:
	var id := ""
	var group := READ
	var label := ""
	var needs := ""
	var confirm := PRESS
	var undo := ""
	## From the server: its level, whether it may be pulled now, what is missing when not, and
	## its bounds ({unit, low, high, default} for a value, {minutes_most} for a time limit).
	var level := OFF
	var offered := false
	var missing := NO_SERVER
	var bounds := {}

	func changes() -> bool:
		return group != READ


var levers: Array[Lever] = []
## Whether a control server answered with its list, whether it runs for real (`live`) or only
## says what it would do (`dry-run`), and its name for the cluster.
var known := false
## Whether there is a control server at all (one may answer without serving the levers).
var reachable := false
var mode := ""
var cluster := ""
## Whether the server wants a key with a change, and an operator's name.
var key_wanted := false
var operator_wanted := true


func _init() -> void:
	for row in TABLE:
		var lever := Lever.new()
		lever.id = row[0]
		lever.group = row[1]
		lever.label = row[2]
		lever.needs = row[3]
		lever.confirm = row[4]
		lever.undo = row[5]
		levers.append(lever)


## Takes the server's list in (`GET /control/resolve`'s `levers`: rows of {id, level, enabled,
## needs, bounds, label}); a lever it does not name stays off, wanting its backend.
func update(document: Variant) -> void:
	known = document is Dictionary and document.get("levers") is Array
	for lever in levers:
		lever.offered = false
		lever.level = OFF
		lever.missing = "backend" if known else (NO_LEVERS if reachable else NO_SERVER)
		lever.bounds = {}
	if not known:
		return
	mode = str(document.get("mode", ""))
	cluster = str(document.get("cluster", ""))
	key_wanted = document.get("key") is bool and document["key"]
	operator_wanted = not (document.get("operator") is bool and not document["operator"])
	for row in document["levers"]:
		if not row is Dictionary:
			continue
		var lever := by_id(str(row.get("id", "")))
		if lever == null:
			continue
		lever.level = str(row.get("level", OFF)) if lever.changes() else SHARED
		if not lever.level in [OFF, OPERATOR, SHARED]:
			lever.level = OFF
		lever.missing = str(row.get("needs", ""))
		lever.offered = row.get("enabled") is bool and row["enabled"] and lever.missing.is_empty() and lever.level != OFF
		if row.get("bounds") is Dictionary:
			lever.bounds = row["bounds"]


func by_id(id: String) -> Lever:
	for lever in levers:
		if lever.id == id:
			return lever
	return null


func of_group(group: String) -> Array[Lever]:
	return levers.filter(func(lever: Lever) -> bool: return lever.group == group)


## Why `lever` cannot be pulled from this console now ("" when it can). `seat`: `view_only`,
## `operator` (the name given), `key` (whether a key file was).
func blocked(lever: Lever, seat: Dictionary = {}) -> String:
	if not known:
		return "needs: %s" % (NO_LEVERS if reachable else NO_SERVER)
	if not lever.missing.is_empty():
		return "needs: %s" % lever.missing
	if lever.changes():
		if lever.level == OFF:
			return OFF
		if seat.get("view_only", false):
			return VIEW_ONLY
		if operator_wanted and str(seat.get("operator", "")).is_empty():
			return "needs: %s" % NO_OPERATOR
		if key_wanted and not seat.get("key", false):
			return "needs: %s" % NO_KEY
	if not lever.offered:
		return OFF
	return ""

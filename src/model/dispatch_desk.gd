# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DispatchDesk
extends RefCounted
## The request for another instance type of the machine the server runs on, as the list's
## dispatch section walks it: a cursor over the types the feed's `dispatch` object lists, and a
## stage. At rest Enter on a type other than the current one arms it; Enter on the armed type
## asks the owner to send the request; it is SENDING until the feed answers, PENDING once the
## feed took it (or reports one made elsewhere) and FAILED when it did not. Del asks the owner
## to cancel a pending one. A feed that takes no request arms nothing (`locked`). Between a
## request (or a cancellation) being sent and the feed's next answers the feed may still say
## the old state: for SETTLE seconds after one was sent, what was sent wins. Pure.

## Seconds after a request or a cancellation was sent in which a feed that does not show it yet
## is not believed.
const SETTLE := 12.0
const REST := "rest"
const ARMED := "armed"
const SENDING := "sending"
const PENDING := "pending"
const FAILED := "failed"
## What enter() and cancel() ask of the owner.
const ASK_REQUEST := "request"
const ASK_CANCEL := "cancel"
const ASK_LOCKED := "locked"

var dispatch := Dispatch.new()
## Evaluations in flight (-1 unknown): what a move of the server would disturb.
var busy := -1
var stage := REST
## The type the stage is about: armed, sent or pending ("" at rest).
var asked := ""
## The type the cursor is on (kept by name, so a list that changes moves nothing).
var cursor_type := ""
## Whether the pending request was sent from this console.
var own := false
var _sent_at := -INF
var _sent_cancel := false


## The feed answered: the machine is its machine now; a pending request it reports is the
## stage, one that is gone ends it.
func observe(p_dispatch: Dispatch, p_busy: int, now: float) -> void:
	dispatch = p_dispatch if p_dispatch else Dispatch.new()
	busy = p_busy
	if not dispatch.known:
		stage = REST
		asked = ""
		cursor_type = ""
		own = false
		return
	if dispatch.option(cursor_type).is_empty():
		cursor_type = dispatch.requested if dispatch.pending() else dispatch.instance_type
	var settling := now - _sent_at < SETTLE
	if dispatch.pending():
		if stage in [REST, PENDING] and not (settling and _sent_cancel):
			if stage != PENDING or asked != dispatch.requested:
				own = own and asked == dispatch.requested
			stage = PENDING
			asked = dispatch.requested
	elif stage == PENDING and not (settling and not _sent_cancel):
		_rest()
	if stage in [ARMED, FAILED] and (dispatch.option(asked).is_empty() or asked == dispatch.instance_type):
		_rest()


func _rest() -> void:
	stage = REST
	asked = ""
	own = false


## The index of the cursor's row among the options (0 without one).
func cursor() -> int:
	for index in dispatch.options.size():
		if dispatch.options[index]["type"] == cursor_type:
			return index
	return 0


func move(step: int) -> void:
	if dispatch.options.is_empty():
		return
	cursor_type = str(dispatch.options[clampi(cursor() + step, 0, dispatch.options.size() - 1)]["type"])


## The cursor goes to `type`: false when it is none of the options.
func point(type: String) -> bool:
	if dispatch.option(type).is_empty():
		return false
	cursor_type = type
	return true


## Whether a request can be armed now: the feed takes requests and none is on its way or pending.
func open() -> bool:
	return dispatch.known and dispatch.requests and stage in [REST, ARMED, FAILED]


## Enter on the cursor's row: arms it, and on the armed row asks for the request (ASK_REQUEST:
## the owner sends it, see sending()); ASK_LOCKED where the feed takes none; "" otherwise (the
## current type, a request already pending).
func enter() -> String:
	if not dispatch.known or stage in [SENDING, PENDING]:
		return ""
	if cursor_type == dispatch.instance_type or dispatch.option(cursor_type).is_empty():
		_rest()
		return ""
	if not dispatch.requests:
		return ASK_LOCKED
	if stage == ARMED and asked == cursor_type:
		return ASK_REQUEST
	stage = ARMED
	asked = cursor_type
	return ""


## Esc: an armed (or failed) pick is let go; false when there was none.
func back() -> bool:
	if stage in [ARMED, FAILED]:
		_rest()
		return true
	return false


## Del: ASK_CANCEL when a request is pending (the owner sends the cancellation), else "".
func cancel() -> String:
	return ASK_CANCEL if stage == PENDING else ""


## A request for the armed type goes out: the type ("" when nothing is armed).
func sending(now: float) -> String:
	if stage != ARMED:
		return ""
	_sent_at = now
	_sent_cancel = false
	stage = SENDING
	return asked


## A cancellation goes out.
func cancelling(now: float) -> void:
	_sent_at = now
	_sent_cancel = true


## The feed's answer to a request: taken, it is pending; refused, it failed. Returns the line
## to flash.
func requested(ok: bool, answer: Dictionary, now: float) -> String:
	_sent_at = now
	_sent_cancel = false
	stage = PENDING if ok else FAILED
	own = ok
	if ok:
		return "%s requested for the dispatch server: pending, nothing is resized from here" % asked
	return "request not taken: %s" % str(answer.get("error", "no answer from the feed"))


## The feed's answer to a cancellation: taken, at rest on the current type again.
func cancelled(ok: bool, answer: Dictionary, now: float) -> String:
	if not ok:
		_sent_at = -INF
		return "request not cancelled: %s" % str(answer.get("error", "no answer from the feed"))
	_sent_at = now
	_sent_cancel = true
	var type := asked
	_rest()
	return "request for %s cancelled" % type


## The section in numbers, at `now` (unix seconds): {} when the machine is unknown, else
## {plate (Dispatch.plate's, with the desk's own stage as its request), vcpu, memory, price
## (texts), locked, locked_why ("" for a feed that takes none at all), stage, asked, from, age
## ("" unknown), by, delta, cheaper, cursor, rows}.
## A row: {type, tone, size_class, vcpu, vcpu_share, memory, mem_share (shares by the root of
## the largest option's), price, delta ("" for the current type or without prices), cheaper,
## current, mark ("current", "pending", "sending", "armed", "failed" or "")}.
func facts(now: float = 0.0) -> Dictionary:
	if not dispatch.known:
		return {}
	var top := dispatch.most()
	var rows: Array[Dictionary] = []
	for option in dispatch.options:
		var type := str(option["type"])
		var current := type == dispatch.instance_type
		var priced := float(option["usd_h"]) > 0.0 and dispatch.usd_h > 0.0 and not current
		var delta := float(option["usd_h"]) - dispatch.usd_h
		rows.append({"type": type, "tone": MachineTypes.tone(type), "size_class": MachineTypes.size_class(type, int(option["vcpu"])),
			"vcpu": str(int(option["vcpu"])) if int(option["vcpu"]) > 0 else "?", "vcpu_share": sqrt(clampf(float(option["vcpu"]) / float(top["vcpu"]), 0.0, 1.0)),
			"memory": Dispatch.memory_text(float(option["mem_gb"])) if float(option["mem_gb"]) > 0.0 else "?", "mem_share": sqrt(clampf(float(option["mem_gb"]) / float(top["mem_gb"]), 0.0, 1.0)),
			"price": Dispatch.price_text(float(option["usd_h"])).trim_suffix("/h"), "delta": InstanceLever.price_text(delta).trim_suffix("/h") if priced else "", "cheaper": priced and delta < -0.005,
			"current": current, "mark": "current" if current else (stage if type == asked and stage != REST else "")})
	var asked_row := dispatch.option(asked)
	var priced := not asked_row.is_empty() and float(asked_row["usd_h"]) > 0.0 and dispatch.usd_h > 0.0
	var delta := float(asked_row.get("usd_h", 0.0)) - dispatch.usd_h
	var at := dispatch.requested_at if stage == PENDING and asked == dispatch.requested else 0.0
	var by := dispatch.requested_by if stage == PENDING and asked == dispatch.requested and dispatch.requested_by else ("here" if own else "")
	return {"plate": dispatch.plate(now), "vcpu": str(dispatch.vcpu) if dispatch.vcpu > 0 else "?", "memory": Dispatch.memory_text(dispatch.mem_gb) if dispatch.mem_gb > 0.0 else "?",
		"price": Dispatch.price_text(dispatch.usd_h), "locked": not dispatch.requests, "locked_why": dispatch.locked_why if not dispatch.requests else "", "stage": stage, "asked": asked, "from": dispatch.instance_type,
		"age": CardRows.age(now - at) if at > 0.0 and now >= at else "", "by": by, "delta": InstanceLever.price_text(delta) if priced else "", "cheaper": priced and delta < 0.0,
		"cursor": cursor(), "rows": rows}

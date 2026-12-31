# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DispatchDesk
extends RefCounted
## Keeps the instance-type panel's lever for the dispatch server (`t`) in step with the feed.
## The lever is made from the feed's `dispatch` object (Dispatch.levers) each time the feed
## answers; an armed pull gets its what-if and its plan from the same object at once (there is no
## server to ask); a request the feed reports as pending holds the handle on that type
## (InstanceLever.hold) and one that is gone lets it go. Between a request (or a cancellation)
## being sent and the feed's next answers the feed may still say the old state: for SETTLE
## seconds after one was sent, what was sent wins.

## Seconds after a request or a cancellation was sent in which a feed that does not show it yet
## is not believed.
const SETTLE := 12.0

var model: InstanceLever
var dispatch := Dispatch.new()
## Evaluations in flight (-1 unknown): what a move of the server would disturb.
var busy := -1
var _sent_at := -INF
var _sent_cancel := false


func _init(p_model: InstanceLever = null) -> void:
	model = p_model if p_model else InstanceLever.new()


## The feed answered: the lever is its machine now, and a pending request holds the handle.
func observe(p_dispatch: Dispatch, p_busy: int, now: float) -> void:
	dispatch = p_dispatch if p_dispatch else Dispatch.new()
	busy = p_busy
	model.observe(dispatch.levers(busy))
	var settling := now - _sent_at < SETTLE
	if dispatch.pending():
		if model.stage in [InstanceLever.REST, InstanceLever.AWAITING, "done"] and not (settling and _sent_cancel):
			model.hold(dispatch.requested)
	elif model.stage == InstanceLever.AWAITING and not (settling and not _sent_cancel):
		model.release()
	answer(now)


## A frame while the panel shows: an armed pull's what-if and plan are answered from the feed's
## own numbers, and a held request shows its plan too.
func answer(now: float) -> void:
	var asked := model.whatif_due()
	if asked:
		model.observe_whatif(asked, true, dispatch.whatif(model.pulled_type(), busy))
	var plan := model.plan_due(now)
	if plan:
		model.observe_plan(plan, true, dispatch.plan(model.pulled_type()))
	if model.stage == InstanceLever.AWAITING and model.plan.is_empty():
		model.plan = dispatch.plan(model.pulled_type())


## A request for the pulled type goes out (the panel's second Enter): the type, "" when there is
## nothing to ask for.
func sending(now: float) -> String:
	_sent_at = now
	_sent_cancel = false
	return model.pulled_type()


## A cancellation goes out (Del on a pending request).
func cancelling(now: float) -> void:
	_sent_at = now
	_sent_cancel = true


## The feed's answer to a request: taken, the lever waits for an operator; refused, it failed.
## Returns the line to flash.
func requested(ok: bool, answer_: Dictionary, now: float) -> String:
	_sent_at = now
	_sent_cancel = false
	model.observe_apply(ok, {"stage": InstanceLever.AWAITING if ok else InstanceLever.FAILED})
	if ok:
		return "%s requested for the dispatch server: pending, nothing is resized from here" % model.pulled_type()
	return "request not taken: %s" % str(answer_.get("error", "no answer from the feed"))


## The feed's answer to a cancellation: taken, the lever is at rest on the current type again.
func cancelled(ok: bool, answer_: Dictionary, now: float) -> String:
	if not ok:
		_sent_at = -INF
		return "request not cancelled: %s" % str(answer_.get("error", "no answer from the feed"))
	_sent_at = now
	_sent_cancel = true
	var type := model.pulled_type()
	model.release()
	return "request for %s cancelled" % type

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Healer
extends RefCounted
## The healer as the fleet feed carries it (its `healer` object): a service beside the instance
## that reads each failure and retries the ones that were the infrastructure's. Its mode, its
## breaker, this hour's retry budget and what it did lately, each action with its time, its kind
## and the evaluation it was about. Unknown without the object.

## An action's kinds: it retried; it looked and declined (the failure is the code's own); a
## deny-list refused; it would have retried but the budget is spent or the breaker is open.
const RETRY := "retry"
const DECLINED := "declined"
const DENIED := "denied"
const BUDGET := "budget"
const BREAKER := "breaker"


class Action:
	## Unix seconds.
	var at := 0.0
	var kind := ""
	var evaluation := ""
	var id := ""

	func key() -> String:
		return "%s|%s|%d" % [id, kind, int(at)]


var known := false
var mode := ""
## The feed's clock when it answered (Unix seconds): what an action's age is measured against.
var now := 0.0
var breaker_open := false
var per_hour := 0
var used := 0
var left := 0
var actions: Array[Action] = []


static func parse(document: Variant) -> Healer:
	var healer := Healer.new()
	if not document is Dictionary or (document.get("known", true) is bool and not document.get("known", true)):
		return healer
	healer.known = true
	healer.mode = str(document.get("mode", ""))
	healer.now = _number(document.get("now"))
	var breaker: Variant = document.get("breaker")
	healer.breaker_open = breaker is Dictionary and breaker.get("open") is bool and breaker.get("open")
	var budget: Variant = document.get("budget")
	if budget is Dictionary:
		healer.per_hour = maxi(0, int(_number(budget.get("per_hour"))))
		healer.used = maxi(0, int(_number(budget.get("used"))))
		healer.left = maxi(0, int(_number(budget.get("left", healer.per_hour - healer.used))))
	var rows: Variant = document.get("actions")
	if rows is Array:
		for row in rows:
			if not row is Dictionary:
				continue
			var action := Action.new()
			action.at = _number(row.get("at"))
			action.kind = str(row.get("kind", ""))
			action.evaluation = str(row.get("evaluation", ""))
			action.id = str(row.get("id", ""))
			healer.actions.append(action)
	return healer


## Whether the hour's budget is spent (a healer without a budget never is).
func spent() -> bool:
	return per_hour > 0 and left <= 0


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0

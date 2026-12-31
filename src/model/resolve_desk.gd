# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ResolveDesk
extends RefCounted
## One pull of a lever, step by step. A lever that only looks is asked at once and its answer
## shown. A lever that changes anything goes: a reason typed (and its value and its minutes,
## where it has them) -> the server's preview (what it will do, in the server's own words, what
## is lost, the way back, when it ends by itself) -> a deliberate confirmation (a press, a
## press held, or the target's name typed, as the lever says) -> the server's answer, with the
## way back offered where there is one. Nothing is sent that was not previewed: the
## confirmation carries the preview's token, and a preview is good for a short while only.
##
## The desk sends nothing itself: each step hands back the request to send ({path, body}, or
## {} for none) and `answer` takes the server's word in.

const DOCUMENT := "/control/resolve"
const READ := "/control/resolve/read"
const PREVIEW := "/control/resolve/preview"
const APPLY := "/control/resolve/apply"

const IDLE := "idle"
const READING := "reading"
const REASON := "reason"
const PREVIEWING := "previewing"
const READY := "ready"
const APPLYING := "applying"
const DONE := "done"
const REASON_MOST := 200

var stage := IDLE
var lever: ResolveLevers.Lever
var target := {}
## Whether this pull is the way back of an earlier one.
var undo := false
var reason := ""
## The lever's value (a count of nodes) and its time limit in minutes, where it has them.
var value := 0
var minutes := 0
var preview := {}
var previewed_at := 0.0
## The server's last answer: `ok`, its lines, its error.
var result := {}
var error := ""
var held := 0.0
var typed := ""
var by := ""


## Starts a pull of `lever` on `target` ({kind, id, name}); `p_undo` for the way back.
func begin(p_lever: ResolveLevers.Lever, p_target: Dictionary, p_by: String = "", p_undo: bool = false) -> Dictionary:
	cancel()
	lever = p_lever
	target = p_target
	undo = p_undo
	by = p_by
	var bounds := lever.bounds
	value = int(bounds.get("default", 0))
	minutes = int(bounds.get("minutes", 0))
	if not lever.changes():
		stage = READING
		return {"path": READ, "body": {"lever": lever.id, "target": target, "by": by}}
	stage = REASON
	return {}


func cancel() -> void:
	stage = IDLE
	lever = null
	target = {}
	undo = false
	reason = ""
	preview = {}
	result = {}
	error = ""
	held = 0.0
	typed = ""


func active() -> bool:
	return stage != IDLE


## Whether the lever takes a count, and a time limit.
func has_value() -> bool:
	return lever != null and lever.bounds.has("high") and not undo


func has_minutes() -> bool:
	return lever != null and lever.bounds.has("minutes_most") and not undo


## Steps the value or the minutes within the lever's bounds; a changed number wants a new preview.
func step_value(by_steps: int) -> void:
	value = clampi(value + by_steps, int(lever.bounds.get("low", 0)), int(lever.bounds.get("high", 0)))
	_stale()


func step_minutes(by_steps: int) -> void:
	minutes = clampi(minutes + by_steps * 5, 5, int(lever.bounds.get("minutes_most", 60)))
	_stale()


## Moves the pull to another body of the same kind: a preview of the old one is void.
func retarget(p_target: Dictionary) -> void:
	if p_target.get("id", "") != target.get("id", ""):
		target = p_target
		_stale()


func set_reason(text: String) -> void:
	if text.strip_edges().left(REASON_MOST) != reason:
		reason = text.strip_edges().left(REASON_MOST)
		_stale()


func _stale() -> void:
	if stage in [READY, PREVIEWING]:
		stage = REASON
		preview = {}
		held = 0.0
		typed = ""


## Asks for the preview: needs a reason.
func ask_preview() -> Dictionary:
	if stage != REASON:
		return {}
	if reason.is_empty():
		error = "a reason first"
		return {}
	error = ""
	stage = PREVIEWING
	var body := {"lever": lever.id, "target": target, "reason": reason, "by": by}
	if undo:
		body["undo"] = true
	if has_value():
		body["value"] = value
	if has_minutes():
		body["minutes"] = minutes
	return {"path": PREVIEW, "body": body}


## How the shown preview is confirmed (the server may ask for more than the lever's own).
func confirm() -> String:
	var said := str(preview.get("confirm", ""))
	return said if said in [ResolveLevers.PRESS, ResolveLevers.HOLD, ResolveLevers.TYPE] else (ResolveLevers.PRESS if undo else lever.confirm)


## What must be typed to confirm.
func phrase() -> String:
	return str(preview.get("phrase", target.get("name", lever.id if lever else "")))


## Seconds the preview is still good for.
func preview_left(now: float) -> float:
	return maxf(0.0, previewed_at + float(preview.get("expires_in", 60.0)) - now)


## A frame of time: a preview that ran out goes back to the reason.
func tick(now: float) -> void:
	if stage == READY and preview_left(now) <= 0.0:
		stage = REASON
		preview = {}
		held = 0.0
		typed = ""
		error = "the preview ran out"


## The confirm key or button held for `delta` more seconds: the request once it was held long
## enough (HOLD), {} until then.
func hold(delta: float) -> Dictionary:
	if stage != READY or confirm() != ResolveLevers.HOLD:
		return {}
	held += delta
	return _apply() if held >= ResolveLevers.HOLD_SECONDS else {}


func release() -> void:
	held = 0.0


## The confirm key or button pressed once: the request for a lever that asks no more than
## that, or one whose name was typed right.
func press() -> Dictionary:
	if stage != READY:
		return {}
	match confirm():
		ResolveLevers.PRESS:
			return _apply()
		ResolveLevers.TYPE:
			if typed == phrase() and not typed.is_empty():
				return _apply()
			error = "type %s" % phrase()
	return {}


func _apply() -> Dictionary:
	stage = APPLYING
	error = ""
	return {"path": APPLY, "body": {"token": str(preview.get("token", "")), "by": by, "reason": reason, "typed": typed}}


## The server's answer to a request the desk handed out.
func answer(path: String, ok: bool, body: Dictionary, now: float) -> void:
	match path:
		READ:
			if stage != READING:
				return
			stage = DONE
			result = body
			result["ok"] = ok and not body.has("error")
			error = str(body.get("error", ""))
		PREVIEW:
			if stage != PREVIEWING:
				return
			if ok and body.has("token"):
				stage = READY
				preview = body
				previewed_at = now
			else:
				stage = REASON
				error = str(body.get("error", "no preview"))
		APPLY:
			if stage != APPLYING:
				return
			stage = DONE
			result = body
			result["ok"] = ok and not body.has("error") and bool(body.get("ok", true))
			error = str(body.get("error", ""))

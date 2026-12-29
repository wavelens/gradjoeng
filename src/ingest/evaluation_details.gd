# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EvaluationDetails
extends ApiSource
## What an evaluation builds, from the API's own page for it (`api/v1/evals/{id}`: the task's
## name and display name, the wildcard it was asked for, its entry points, repository and
## commit): asked once per evaluation the world shows, IN_FLIGHT at a time, answered as an
## EvaluationDescribed effect (the world names the evaluation from it, EvaluationNaming). A page
## that fails is asked again up to ATTEMPTS times (the guard's backoff between), then the
## evaluation keeps the name it has.

const PATH := "api/v1/evals/%s"
const IN_FLIGHT := 3
const ATTEMPTS := 3

## Attempts per evaluation id, the ids answered, the ids with a request out.
var _asked := {}
var _answered := {}
var _running := {}


func _init(base: String, token: String) -> void:
	super(base, token)


## Asks for the evaluations among `ids` not answered yet, as far as the in-flight budget goes
## (the rest wait for the next call).
func want(ids: Array) -> void:
	for id in ids:
		if _running.size() >= IN_FLIGHT:
			return
		var key := str(id)
		if key.is_empty() or _answered.has(key) or _running.has(key) or _asked.get(key, 0) >= ATTEMPTS:
			continue
		if _guard.held([PATH % key, false], now()):
			continue
		_ask(key)


func _ask(id: String) -> void:
	_asked[id] = _asked.get(id, 0) + 1
	_running[id] = true
	_fetch(PATH % id, _headers, func(answer: Variant) -> void:
		_running.erase(id)
		_answered[id] = true
		effects_ready.emit(described(id, answer)))


## A failed request frees its slot (the guard holds the path back before the next attempt).
func _record_request_failure(key: Array, failure: String) -> void:
	super(key, failure)
	if failure:
		_running.erase(id_of(str(key[0])))


## The evaluation id a request path names.
static func id_of(path: String) -> String:
	return path.get_slice("/", 3)


## The page's answer as an EvaluationDescribed effect ([] for an answer that is no page).
static func described(id: String, answer: Variant) -> Array:
	if not answer is Dictionary:
		return []
	var points := PackedStringArray()
	for point in rows(answer.get("entry_points")):
		var attr := EventParser.text(point, "eval")
		if attr:
			points.append(attr)
	var attrs := EvaluationNaming.attrs_of(EventParser.text(answer, "wildcard"), points)
	return [Effects.EvaluationDescribed.new(id, EventParser.text(answer, "task_name"), EventParser.text(answer, "task_display_name"), attrs, EventParser.text(answer, "repository"), EventParser.text(answer, "commit"))]

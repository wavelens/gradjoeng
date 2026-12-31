# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverNotes
extends RefCounted
## The node planner's news for the event feed: a line when something of the plan changes, never
## a line per plan. observe() takes the feed's newest plan and answers the lines it is worth
## ([{text, short, tone}]: `short` says the same in a few letters, for the console's message screen): the first plan seen and every plan that differs from the last one a line
## was written for (what it keeps, releases and adds, and the spend it moves), at most one such
## line every PLAN_EVERY seconds (a plan that flips back and forth is told when the time is up,
## if it still differs); a replacement of one type by another the plan decides (once, until it
## is gone); the spend ceiling starting or ceasing to bind; work without a node appearing or
## clearing; the method changing; the planner leaving the feed and coming back. Pure.

## The least seconds between two lines about the plan itself.
const PLAN_EVERY := 120.0

var _known := false
var _ever := false
var _shape := ""
var _told := -INF
var _resizes := {}
var _ceiling := false
var _unplaced := 0
var _method := ""


func observe(solver: Solver, now: float) -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	var known := solver != null and solver.known
	if not known:
		if _known:
			news.append({"text": "solver  gone from the feed", "short": "feed gone", "tone": "warn"})
		_known = false
		return news
	if not _known and _ever:
		news.append({"text": "solver  back in the feed", "short": "feed back", "tone": "good"})
	_known = true
	var shape := shape_of(solver)
	if shape != _shape and now - _told >= PLAN_EVERY:
		_shape = shape
		_told = now
		news.append({"text": plan_line(solver), "short": plan_short(solver), "tone": "info" if solver.rebalances() else "good"})
	var resizes := {}
	for pair in solver.replacements():
		var key := "%s>%s" % [pair["from"], pair["to"]]
		resizes[key] = true
		if not _resizes.has(key):
			news.append({"text": "solver  resize  %s → %s  %s" % [pair["from"], pair["to"], "upgrade" if pair["steps"] > 0 else "downgrade"], "short": "%s → %s %s" % [pair["from"], pair["to"], "up" if pair["steps"] > 0 else "down"], "tone": "info"})
	_resizes = resizes
	if solver.ceiling_binds != _ceiling and (_ever or solver.ceiling_binds):
		news.append({"text": "solver  spend ceiling binds the plan" if solver.ceiling_binds else "solver  spend ceiling no longer binds", "short": "ceiling binds" if solver.ceiling_binds else "ceiling free", "tone": "warn" if solver.ceiling_binds else "good"})
	_ceiling = solver.ceiling_binds
	var unplaced := 0
	for work in solver.work:
		if not work.placed:
			unplaced += work.jobs
	unplaced = maxi(unplaced, solver.unplaced if unplaced == 0 else 0)
	if (unplaced > 0) != (_unplaced > 0):
		news.append({"text": "solver  %d job%s without a node" % [unplaced, "" if unplaced == 1 else "s"] if unplaced > 0 else "solver  all work placed again", "short": "%d job%s no node" % [unplaced, "" if unplaced == 1 else "s"] if unplaced > 0 else "all placed", "tone": "bad" if unplaced > 0 else "good"})
	_unplaced = unplaced
	if _ever and not solver.method.is_empty() and not _method.is_empty() and solver.method != _method:
		news.append({"text": "solver  method %s → %s" % [_method, solver.method], "short": "%s → %s" % [_method, solver.method], "tone": "good" if solver.method == "exact" else "warn"})
	if not solver.method.is_empty():
		_method = solver.method
	_ever = true
	return news


## What a plan does with the types, as one text: two plans with the same text are the same plan.
static func shape_of(solver: Solver) -> String:
	var shape := ""
	for type in solver.types:
		shape += "%s:%d:%d:%d;" % [type.instance_type, type.keep, type.add, type.release]
	return shape


static func plan_line(solver: Solver) -> String:
	var keep := 0
	for type in solver.types:
		keep += type.keep
	var text := "solver  plan  keep %d · release %d · add %d" % [keep, solver.releases(), solver.adds()]
	if solver.actual_per_hour > 0.0 or solver.planned_per_hour > 0.0:
		text += "   $%d → $%d/h" % [roundi(solver.actual_per_hour), roundi(solver.planned_per_hour)]
	return text


## The same in little room, for a screen a line wide: what the plan keeps, adds and releases
## as signed counts, and the spend it moves.
static func plan_short(solver: Solver) -> String:
	var keep := 0
	for type in solver.types:
		keep += type.keep
	var text := "plan =%d +%d -%d" % [keep, solver.adds(), solver.releases()]
	if solver.actual_per_hour > 0.0 or solver.planned_per_hour > 0.0:
		text += " $%d→$%d" % [roundi(solver.actual_per_hour), roundi(solver.planned_per_hour)]
	return text

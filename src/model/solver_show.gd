# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverShow
extends RefCounted
## What the scene shows of the node planner (Solver), as amounts that ease: no step in any of
## them, so nothing jumps when a plan lands. A plan with a new time is one solve: `landed` is
## when, and for SETTLE seconds after it the lattice between the planned nodes lights from the
## sun outward and settles (flash()). Between solves the two rings round the sun drift apart
## (the search), and close again as the next plan lands (drift()). A plan that changes the fleet
## raises `rebalance`: a node the plan releases wears `release`, one started ahead of the queue
## `ahead`, and every node the plan adds is a ghost on the workers' ring, hovering in the widest
## gaps between the workers. A plan that keeps everything leaves all of them at rest and the
## solve is a faint heartbeat (strength()). Pure: the view draws.

## Seconds a solve's light takes to settle, and to cross the lattice from the sun to its rim.
const SETTLE := 3.6
const SWEEP := 1.1
## Seconds an amount takes to ease in or out.
const EASE := 1.4
## Seconds a ghost takes to reach a new place.
const GHOST_MOVE := 1.2
## The most ghosts drawn (a plan that adds more shows these).
const GHOSTS := 12
## Seconds between solves the rings' drift is measured against, and their widest drift (radians).
const SOLVE_EVERY := 30.0
const DRIFT := 0.52
## How strong a solve shows when the plan keeps everything, against one that rebalances.
const CALM := 0.32
## How high a ghost hovers above the ring's plane.
const GHOST_LIFT := 5.0
## Where in a gap its ghosts stand, by turn.
const GAP_PLACES := [0.5, 0.26, 0.74]


class Mark:
	var worker_id := ""
	var release := 0.0
	var ahead := 0.0
	var holds := 0.0
	var wants_release := false
	var wants_ahead := false
	var wants_holds := false
	var planned := true


class Ghost:
	var key := ""
	var instance_type := ""
	var alpha := 0.0
	var gone := false
	var position := Vector3.ZERO
	var placed := false
	## A stable number in 0..1 of the ghost's own (its turn's phase).
	var seed := 0.0


## Whether a planner is there at all, eased (0 without one).
var presence := 0.0
var rebalance := 0.0
## When the newest plan landed (the world's time), how many landed, and the plan's time.
var landed := -INF
var solves := 0
var planned_at := ""
var exact := true
## worker id -> Mark, the planned nodes (a node the plan no longer names fades and leaves).
var marks := {}
## key -> Ghost.
var ghosts := {}
var _known := false
var _rebalances := false


## Takes the feed's newest plan in at `now` (the world's time).
func observe(solver: Solver, now: float) -> void:
	_known = solver != null and solver.known
	if not _known:
		_rebalances = false
		for mark in marks.values():
			mark.planned = false
			mark.wants_release = false
			mark.wants_ahead = false
			mark.wants_holds = false
		for ghost in ghosts.values():
			ghost.gone = true
		return
	if solver.planned_at != planned_at:
		planned_at = solver.planned_at
		landed = now
		solves += 1
	exact = solver.method == "exact" or solver.method.is_empty()
	_rebalances = solver.rebalances()
	var named := {}
	for node in solver.nodes:
		if node.worker_id.is_empty():
			continue
		named[node.worker_id] = true
		var mark: Mark = marks.get(node.worker_id)
		if mark == null:
			mark = Mark.new()
			mark.worker_id = node.worker_id
			marks[node.worker_id] = mark
		mark.planned = true
		mark.wants_release = node.release
		mark.wants_ahead = node.ahead
		mark.wants_holds = node.holds_work
	for id in marks:
		if not named.has(id):
			var mark: Mark = marks[id]
			mark.planned = false
			mark.wants_release = false
			mark.wants_ahead = false
			mark.wants_holds = false
	var wanted := {}
	for type in solver.types:
		for index in type.add:
			if wanted.size() >= GHOSTS:
				break
			var key := "%s#%d" % [type.instance_type, index]
			wanted[key] = true
			var ghost: Ghost = ghosts.get(key)
			if ghost == null:
				ghost = Ghost.new()
				ghost.key = key
				ghost.instance_type = type.instance_type
				ghost.seed = float(hash(key) % 1000) / 1000.0
				ghosts[key] = ghost
			ghost.gone = false
	for key in ghosts:
		if not wanted.has(key):
			ghosts[key].gone = true


func update(dt: float) -> void:
	var rate := dt / EASE
	presence = move_toward(presence, 1.0 if _known else 0.0, rate)
	rebalance = move_toward(rebalance, 1.0 if _rebalances else 0.0, rate)
	for id in marks.keys():
		var mark: Mark = marks[id]
		mark.release = move_toward(mark.release, 1.0 if mark.wants_release else 0.0, rate)
		mark.ahead = move_toward(mark.ahead, 1.0 if mark.wants_ahead else 0.0, rate)
		mark.holds = move_toward(mark.holds, 1.0 if mark.wants_holds else 0.0, rate)
		if not mark.planned and mark.release <= 0.0 and mark.ahead <= 0.0:
			marks.erase(id)
	for key in ghosts.keys():
		var ghost: Ghost = ghosts[key]
		ghost.alpha = move_toward(ghost.alpha, 0.0 if ghost.gone else 1.0, rate)
		if ghost.gone and ghost.alpha <= 0.0:
			ghosts.erase(key)


## Whether there is anything to draw.
func any() -> bool:
	return presence > 0.0


## How strong the newest solve shows: CALM for a plan that keeps everything, 1 for one that
## rebalances, eased between.
func strength() -> float:
	return lerpf(CALM, 1.0, smooth(rebalance))


## The light of the newest solve at `now` on a part of the lattice `reach` (0 at the sun, 1 at
## the rim) from it: nothing before the sweep arrives, a quick rise, then a decay to nothing by
## SETTLE; never negative, never above 1.
func flash(now: float, reach: float) -> float:
	var age := now - landed - clampf(reach, 0.0, 1.0) * SWEEP
	if age <= 0.0 or age >= SETTLE - SWEEP:
		return 0.0
	var rise := smooth(clampf(age / 0.18, 0.0, 1.0))
	var fall := 1.0 - smooth(clampf((age - 0.18) / (SETTLE - SWEEP - 0.18), 0.0, 1.0))
	return rise * fall * fall


## How far along the sweep a solve's front is at `now` (0 at the sun, 1 at the rim), -1 with none
## under way.
func front(now: float) -> float:
	var age := now - landed
	if age < 0.0 or age > SWEEP:
		return -1.0
	return smooth(age / SWEEP)


## The angle the sun's two rings stand apart at `now`: none as a plan lands, growing while the
## next is awaited, closing over the sweep when it lands (the closing starts from where the drift
## stood, which the caller need not know: the drift is a function of the time since the solve
## before, and a solve is at most SOLVE_EVERY late before the drift stops growing).
func drift(now: float) -> float:
	var age := now - landed
	if age < 0.0:
		return DRIFT
	var open := DRIFT * smooth(clampf((age - SWEEP) / (SOLVE_EVERY - SWEEP), 0.0, 1.0))
	var closing := DRIFT * (1.0 - smooth(clampf(age / SWEEP, 0.0, 1.0)))
	return maxf(open, closing)


## Puts the ghosts in the widest gaps between the workers' `angles` (radians round the sun, any
## order) on a ring of `radius` round `centre`, each easing to its place over GHOST_MOVE (a new
## one starts there). With no worker the ghosts spread round the ring.
func place(angles: Array, radius: float, centre: Vector3, dt: float) -> void:
	if ghosts.is_empty():
		return
	var gaps := gaps_of(angles)
	var keys := ghosts.keys()
	keys.sort()
	for index in keys.size():
		var ghost: Ghost = ghosts[keys[index]]
		var gap: Vector2 = gaps[index % gaps.size()]
		var turn: int = (index / gaps.size()) % GAP_PLACES.size()
		var angle: float = gap.x + gap.y * GAP_PLACES[turn]
		var to := centre + Vector3(cos(angle) * radius, GHOST_LIFT, sin(angle) * radius)
		if not ghost.placed:
			ghost.position = to
			ghost.placed = true
		else:
			ghost.position = ghost.position.lerp(to, clampf(dt / GHOST_MOVE * 3.0, 0.0, 1.0))


## The gaps between `angles`, widest first: each a Vector2 of its start angle and its width; the
## whole turn from 0 without any angle.
static func gaps_of(angles: Array) -> Array:
	if angles.is_empty():
		return [Vector2(0.0, TAU)]
	var sorted := []
	for angle in angles:
		sorted.append(fposmod(float(angle), TAU))
	sorted.sort()
	var gaps := []
	for index in sorted.size():
		var from: float = sorted[index]
		var to: float = sorted[(index + 1) % sorted.size()]
		var width := fposmod(to - from, TAU)
		if sorted.size() == 1:
			width = TAU
		gaps.append(Vector2(from, width))
	gaps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y if not is_equal_approx(a.y, b.y) else a.x < b.x)
	return gaps


static func smooth(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

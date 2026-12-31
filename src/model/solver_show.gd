# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverShow
extends RefCounted
## What the scene shows of the node planner (Solver), as amounts that ease: no step in any of
## them, so nothing jumps when a plan lands. A plan with a new time is one solve: `landed` is
## when, and for SETTLE seconds after it the lattice between the planned nodes lights from the
## sun outward and settles (flash()). A plan that changes the fleet
## raises `rebalance`: a node the plan releases wears `release`, one started ahead of the queue
## `ahead`, and every node the plan adds is a ghost on the workers' ring, hovering in the widest
## gaps between the workers. A plan that keeps everything leaves all of them at rest and the
## solve is a faint heartbeat (strength()).
##
## Between solves the planner is a machine at work, and everything shown is something the plan
## holds. Nothing flies along a path. Its three rings are the three quantities a plan trades
## (MONEY, TIME, NODES): at rest they lie in one plane and stand still (nothing of them moves until the next
## plan); for a solve and while
## the plan changes the fleet they are at work: they open one after the other and take turns
## about their own axes (_click), a ring by how much its quantity is in play and each plan a
## little differently (program()); the time's stands off by how far the plans under the two
## objectives stand apart (lean_at(), an amount). A reticle
## goes round the planned nodes one at a time (scan_id): it snaps shut on a node (lock()), a
## readout of marks fills in steps (readout()) and when it is full the brackets take the plan's
## word for the node (decided()); it stays longer on a node the plan releases or that holds
## work, and goes out of turn to a node whose word changed. While a node is under the reticle
## its connections are there, whole: to the sun and to its neighbours on the ring; they are gone
## when the reticle moves on. The instance types are tokens. The work the plan has to place is
## packets (Packet): each stands at its type's token, then a line to a node of that type is
## there for a beat (linked()), then the packet stands at the node (landed_at()); one the plan
## found no node for blinks where it is. A type the plan adds in place of one it releases carries
## the size of that step on its token and on the released nodes (shift: up for a dearer type,
## down for a cheaper); nothing else is a resize. Light comes in steps (step()).
##
## A plan with pools of the fleet's hosts (Solver.Pool) is shown on those hosts in the same way:
## every host of a pool is a planned node (host_marks), the hosts that share a ring round their
## worker are a ring of the lattice (ring_of), a second reticle goes round them
## (host_scan_id) with its connections, a host the pool's release would take wears `release`
## and the size of that step (shift, down), and every node a pool adds is a ghost beside the
## pool's hosts (host_ghosts, just outside the ring of a worker's hosts) with the step up. Pure: the view draws.

## Seconds a solve's light takes to settle, and to cross the lattice from the sun to its rim.
const SETTLE := 3.6
const SWEEP := 1.1
## Seconds an amount takes to ease in or out.
const EASE := 1.4
## Seconds a ghost takes to reach a new place.
const GHOST_MOVE := 1.2
## The most ghosts drawn (a plan that adds more shows these).
const GHOSTS := 12
## How strong a solve shows when the plan keeps everything, against one that rebalances.
const CALM := 0.6
## How high a ghost hovers above the ring's plane.
const GHOST_LIFT := 5.0
## Where in a gap its ghosts stand, by turn.
const GAP_PLACES := [0.5, 0.26, 0.74]
## Clicks in a turn of the rings, seconds between clicks at rest and with a plan that changes
## everything, and the seconds a click takes.
const CLICKS := 24
const TICK := 0.5
const TICK_FAST := 0.22
const CLICK := 0.12
## The most the second ring stands off (an amount the view scales), in LEAN_STEPS steps.
const LEAN := 0.7
const LEAN_STEPS := 4
## Seconds the reticle stays on a node, on one the plan releases or that holds work, and the
## seconds it takes to lock.
const DWELL := 1.3
const DWELL_LONG := 2.3
const LOCK := 0.16
## Marks of a node's readout.
const READOUT := 8
## The most packets (a plan with more work shows these and counts the rest, see hidden()) and the most of their lines at once; a
## packet's round in seconds and the parts of it: at the token, the line there, at the node,
## then gone until the next round.
const PACKETS := 6
const LINKS := 3
const ROUND := 6.0
const WAIT := 0.4
const LINK := 0.5
const STAY := 0.8
## Where every packet is in its round on a still screen (Calm): at its node, without the line.
const STILL_ROUND := 0.6
## Steps of light.
const LIGHT_STEPS := 4
## The planner's three rings, one for each quantity a plan trades against the others: the money
## the nodes cost an hour, the time within which the work at hand is done (the plan's horizon),
## and the nodes themselves (the fleet the plan adds to, keeps and releases).
const MONEY := 0
const TIME := 1
const NODES := 2
const RINGS := 3
## Seconds the rings stay open after a plan lands (a solve); a plan that changes the fleet keeps
## them open until one that keeps it lands.
const SOLVE := 2.4
## How far a ring that can leave the plane stands out of it is a gauge: QUARTER clicks (a
## quarter turn, the ring upright) for the whole of what it is measured against, the money's
## ring for the planned spend against the spend ceiling, the time's for the plan's horizon
## against the target (gauge_clicks); OPEN_TILT for a quantity the feed does not carry. FLAT is
## the clicks in the half turn that brings a ring back into the plane.
const OPEN_TILT := 3
const QUARTER := CLICKS / 4
const FLAT := CLICKS / 2
## The figures of a plan (see _click). TURNS is the usual one: the rings go over the plan's
## pools and take each pool's readings in turns. A plan with an event has another first: ALIGN,
## for every SETTLED-th plan in a row that keeps the fleet and weighs the same numbers as the
## one before (the planner has settled): all three stop with their corners in one line for
## ALIGN_BEATS clicks; WHEEL, for a plan whose method is not the last one's (exact, or the
## fallback): the rings are spun one after the other, each in its own plane (whirl),
## WHEEL_SIDES sides each, the second the other way, and nothing else moves until the last was
## spun. PAIR is no plan's figure but a pool's: in the turns of a pool whose plans under the
## two objectives differ in cost, the money's ring and the time's move in one click.
const TURNS := 0
const PAIR := 2
const ALIGN := 3
const WHEEL := 4
const WHEEL_SIDES := [12, -6, 6]
const WHEEL_BEATS := 2
const ALIGN_BEATS := 2
const SETTLED := 3
## A spin: a ring turned fast in its own plane about its own middle, like a wheel, apart from
## its slow turn in clicks and from the turn of its plane about its axis. It goes a whole
## number of the hexagon's sides (PIVOT clicks each, so a ring that is out keeps a corner on
## its axis), fast at first, slower to a little past its place and back onto it (whirl_ease),
## in SPIN_SECS and SPIN_SIDE_SECS more a side. One ring spins at a time. A spin says that a
## pool's number changed between two plans: the money's ring for its planned spend, the time's
## for its horizon, the nodes' for the nodes it plans; SPIN_FROM or more of the larger of the
## two numbers apart, and the further apart the longer (spin_sides: one side, half a turn, a
## turn, two), the ring's way for a number that grew and back for one that shrank.
const SPIN_SECS := 0.3
const SPIN_SIDE_SECS := 0.06
const SPIN_FROM := 0.03
## The clicks between two places where a ring has a corner on its axis.
const PIVOT := CLICKS / 6
## The most clicks a ring makes in one (its gear): the more its quantity is in play.
const GEARS := 3
## What a host's mark is filed under: this and the host's name (a worker's is its id).
const HOST := "host:"
## Seconds the second reticle stays on a host, and on one the plan releases.
const HOST_DWELL := 1.0
const HOST_DWELL_LONG := 2.0
## The most ghosts of one pool of hosts, and how far outside the pool's hosts they stand.
const HOST_GHOSTS := 6
const HOST_GHOST_OUT := 3.0


class Mark:
	var worker_id := ""
	var instance_type := ""
	## The plan replaces its type by a dearer one (1..3) or a cheaper one (-1..-3); 0 for neither.
	var shift := 0
	var release := 0.0
	var ahead := 0.0
	var holds := 0.0
	var wants_release := false
	var wants_ahead := false
	var wants_holds := false
	var planned := true
	## A host of the fleet instead of a worker: its name and its pool's ("" for a worker).
	var host := ""
	var pool := ""


class Token:
	var instance_type := ""
	var existing := 0
	var keep := 0
	var add := 0
	var release := 0
	var jobs := 0.0
	## Its price against the dearest type's (0..1).
	var weight := 0.0
	## The plan adds it in place of a cheaper type (1..3) or a dearer one (-1..-3); 0 for neither.
	var shift := 0
	var alpha := 0.0
	var gone := false


class Packet:
	var key := ""
	## The size of its job against the largest (0..1), and its seconds against the longest.
	var size := 0.0
	var length := 0.0
	var placed := true
	## The instance type the plan places it on ("" when the plan names none).
	var instance_type := ""
	var alpha := 0.0
	var gone := false
	var seed := 0.0
	var index := 0


class Ghost:
	var key := ""
	var instance_type := ""
	var alpha := 0.0
	var gone := false
	var position := Vector3.ZERO
	var placed := false
	## A stable number in 0..1 of the ghost's own (its turn's phase).
	var seed := 0.0
	## The pool of hosts it is added to ("" for a worker), its turn among that pool's ghosts and
	## the size of the pool's step up (1..3, 0 for none).
	var pool := ""
	var index := 0
	var shift := 0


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
## instance type -> Token; key -> Packet.
var tokens := {}
var packets := {}
## How many jobs the plan has to place, and how many of them are packets (PACKETS at most).
var jobs := 0
## The rings' clicks so far and when the last one fell; how fast they fall (0 rest, 1 fastest).
var clicks := 0
var clicked := -INF
var change := 0.0
## The second ring's lean: from, to, since.
var lean_from := 0.0
var lean_to := 0.0
var leaned := -INF
var _tick := 0.0
var ceiling := false
## The three rings (MONEY, TIME, NODES). `open`: whether they stand out of the plane, each
## turning about its own axis, or lie in it one inside the other (see _click). `spin` is a
## ring's turn in its own plane and `tumble` the turn of that plane about the ring's axis, a
## line in the rest plane: both in clicks, with where they were a click ago (the motion between
## is snap()). `gear` is a ring's quantity as 1 to GEARS, by `amounts` (how much the
## plan would change the spend, the horizon's share of the target, how much of the fleet the
## plan moves: 0..1; -1 for one the feed says nothing of: gear 1); a ring whose quantity is
## `bound` in any pool (the spend ceiling binds, work has no node) shows in the bound's colour,
## and is not spun. `driven` is the ring of the quantity the plan
## minimises (-1 unknown).
var open := false
var opened := -INF
var closed := -INF
var spin: Array[int] = [0, 0, 0]
var spin_from: Array[int] = [0, 0, 0]
var tumble: Array[int] = [0, 0, 0]
var tumble_from: Array[int] = [0, 0, 0]
var gear: Array[int] = [1, 1, 1]
var amounts: Array[float] = [0.0, -1.0, 0.0]
var bound: Array[bool] = [false, false, false]
var driven := -1
## What the newest plan makes of the rings' motion (program()): its `figure`, the `order` the
## rings take their turns in, and `beat`, the clicks since it landed. `readings` is what the
## planner weighed, one Solver.Reading per pool of the plan, and `cursor` the pool whose turn
## it is: every move of a ring at work is that pool's number. `out`: whether a ring stands out
## of the plane, and `tilt` by how many clicks (its gauge). `settled`: how many plans in a row
## kept the fleet and weighed the same numbers.
var figure := TURNS
var order: Array[int] = [MONEY, TIME, NODES]
var beat := 0
var readings: Array[Solver.Reading] = []
var cursor := 0
var out: Array[bool] = [false, false, false]
var tilt: Array[int] = [0, 0, 0]
var settled := 0
var _signature := ""
var _method := ""
var _fresh := false
## The spins: `whirl` is how far each ring was spun so far (clicks), `whirl_from` where it was
## as its newest spin began, `whirled` when that was and `whirl_secs` how long it takes;
## `spins` is the spins that wait their turn ([ring, sides, the pool's place in `readings`]).
var whirl: Array[int] = [0, 0, 0]
var whirl_from: Array[float] = [0.0, 0.0, 0.0]
var whirled: Array[float] = [-INF, -INF, -INF]
var whirl_secs: Array[float] = [SPIN_SECS, SPIN_SECS, SPIN_SECS]
var spins: Array = []
## The node under the reticle, since when, and the nodes it goes to next out of turn.
var scan_id := ""
var scanned := -INF
var urgent: Array[String] = []
## HOST + name -> Mark, the hosts of the plan's pools; key -> Ghost, the nodes those pools add;
## the host under the second reticle, since when, and the hosts it goes to next out of turn.
var host_marks := {}
var host_ghosts := {}
var host_scan_id := ""
var host_scanned := -INF
var host_urgent: Array[String] = []
## Pool name -> whether the server sets that pool's autoscaler by the plan.
var acting := {}
var _known := false
var _rebalances := false


## Takes the feed's newest plan in at `now` (the world's time), and the fleet's `hosts`
## (Fleet.Host) the plan's pools of hosts are about.
func observe(solver: Solver, now: float, hosts: Array = []) -> void:
	_known = solver != null and solver.known
	_observe_hosts(solver if _known else null, hosts)
	if not _known:
		_rebalances = false
		for mark in marks.values():
			mark.planned = false
			mark.shift = 0
			mark.wants_release = false
			mark.wants_ahead = false
			mark.wants_holds = false
		for ghost in ghosts.values():
			ghost.gone = true
		for token in tokens.values():
			token.gone = true
		for packet in packets.values():
			packet.gone = true
		return
	if solver.planned_at != planned_at:
		planned_at = solver.planned_at
		landed = now
		solves += 1
		_fresh = true
		if Calm.on:  # no clicks on a still screen: each new plan shows the next pool's readings
			cursor += 1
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
		elif (mark.wants_release != node.release or mark.wants_holds != node.holds_work or mark.wants_ahead != node.ahead) and not urgent.has(node.worker_id):
			urgent.append(node.worker_id)  # its word changed: the reticle goes there next
		mark.planned = true
		mark.instance_type = node.instance_type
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
	change = solver.change()
	ceiling = solver.ceiling_binds
	var were := readings
	readings = solver.readings()
	cursor = cursor % maxi(readings.size(), 1) if Calm.on else mini(cursor, maxi(readings.size() - 1, 0))
	amounts = [change, readings[0].time_share() if not readings.is_empty() else -1.0, solver.moved()]
	for ring in RINGS:
		gear[ring] = gear_of(amounts[ring])
	bound = [ceiling, false, solver.unplaced > 0]
	for reading in readings:
		bound[MONEY] = bound[MONEY] or reading.ceiling_binds
		bound[NODES] = bound[NODES] or reading.unplaced > 0
	driven = MONEY if solver.objective == "cost" else TIME if solver.objective == "time" else -1
	if _fresh:
		_fresh = false
		program(solver.method, were)
	var lean := step(solver.disagreement(), LEAN_STEPS) * LEAN
	if not is_equal_approx(lean, lean_to):
		lean_from = lean_at(now)
		lean_to = lean
		leaned = now
	_observe_tokens(solver)
	_observe_packets(solver)


## The pools of hosts: a mark per host of a pool (it holds work while it runs a job, the plan
## releases it when it is one of Solver.released_hosts, with the pool's step down), a ghost per
## node a pool adds (HOST_GHOSTS at most, with the pool's step up). A host whose release
## changed is where the second reticle goes next.
func _observe_hosts(solver: Solver, hosts: Array) -> void:
	var named := {}
	var wanted := {}
	acting = {}
	for pool in solver.host_pools() if solver != null else []:
		acting[pool.name] = pool.acting
		var released := Solver.released_hosts(pool, hosts)
		var shift: int = pool.resize()
		for host in hosts:
			if not pool.holds(host.arch) or host.name.is_empty():
				continue
			var id: String = HOST + host.name
			var release: bool = released.has(host.name)
			named[id] = true
			var mark: Mark = host_marks.get(id)
			if mark == null:
				mark = Mark.new()
				mark.worker_id = id
				mark.host = host.name
				host_marks[id] = mark
			elif mark.wants_release != release and not host_urgent.has(id):
				host_urgent.append(id)
			mark.planned = true
			mark.pool = pool.name
			mark.instance_type = pool.instance_type
			mark.wants_release = release
			mark.wants_holds = not host.job_ids.is_empty()
			mark.shift = shift if release and shift < 0 else 0
		for index in mini(pool.add, HOST_GHOSTS):
			var key := "%s#%d" % [pool.name, index]
			wanted[key] = true
			var ghost: Ghost = host_ghosts.get(key)
			if ghost == null:
				ghost = Ghost.new()
				ghost.key = key
				ghost.pool = pool.name
				ghost.index = index
				ghost.seed = float(hash(key) % 1000) / 1000.0
				host_ghosts[key] = ghost
			ghost.instance_type = pool.instance_type
			ghost.shift = maxi(shift, 0)
			ghost.gone = false
	for id in host_marks:
		if not named.has(id):
			var mark: Mark = host_marks[id]
			mark.planned = false
			mark.shift = 0
			mark.wants_release = false
			mark.wants_holds = false
	for key in host_ghosts:
		if not wanted.has(key):
			host_ghosts[key].gone = true


func _observe_tokens(solver: Solver) -> void:
	var dearest := 0.0
	for type in solver.types:
		dearest = maxf(dearest, type.price)
	var named := {}
	for type in solver.types:
		named[type.instance_type] = true
		var token: Token = tokens.get(type.instance_type)
		if token == null:
			token = Token.new()
			token.instance_type = type.instance_type
			tokens[type.instance_type] = token
		token.gone = false
		token.existing = type.existing
		token.keep = type.keep
		token.add = type.add
		token.release = type.release
		token.jobs = type.jobs
		token.weight = type.price / dearest if dearest > 0.0 else 0.0
		token.shift = 0
	var from := {}
	for pair in solver.replacements():
		tokens[pair["to"]].shift = pair["steps"]
		from[pair["from"]] = pair["steps"]
	for mark in marks.values():
		mark.shift = from.get(mark.instance_type, 0) if mark.wants_release else 0
	for key in tokens:
		if not named.has(key):
			tokens[key].gone = true
			tokens[key].shift = 0


## One packet per job the plan has to place, PACKETS at most, each given the instance type the
## plan places jobs on (the types take turns by their share of the placed jobs).
func _observe_packets(solver: Solver) -> void:
	var seats: Array[String] = []
	for type in solver.types:
		for index in int(round(type.jobs)):
			if seats.size() < PACKETS:
				seats.append(type.instance_type)
	var most_cpus := 1
	var longest := 1.0
	jobs = 0
	for work in solver.work:
		most_cpus = maxi(most_cpus, work.cpus_milli)
		longest = maxf(longest, work.secs)
		jobs += work.jobs
	var wanted := {}
	var seat := 0
	for work in solver.work:
		for index in work.jobs:
			if wanted.size() >= PACKETS:
				break
			var key := "%s|%d|%d|%s|%d" % [work.architecture, work.cpus_milli, work.memory_mb, "p" if work.placed else "u", index]
			wanted[key] = true
			var packet: Packet = packets.get(key)
			if packet == null:
				packet = Packet.new()
				packet.key = key
				packet.seed = float(hash(key) % 1000) / 1000.0
				packets[key] = packet
			packet.gone = false
			packet.index = wanted.size() - 1
			packet.size = float(work.cpus_milli) / most_cpus
			packet.length = work.secs / longest
			packet.placed = work.placed
			packet.instance_type = ""
			if work.placed and not seats.is_empty():
				packet.instance_type = seats[seat % seats.size()]
				seat += 1
	for key in packets:
		if not wanted.has(key):
			packets[key].gone = true


func update(dt: float, now: float = 0.0) -> void:
	var rate := dt / EASE
	for table in [tokens, packets]:
		for key in table.keys():
			var item: Variant = table[key]
			item.alpha = move_toward(item.alpha, 0.0 if item.gone else 1.0, dt / 0.4)
			if item.gone and item.alpha <= 0.0:
				table.erase(key)
	if _known and Calm.on:  # a still screen: the rings stand and no reticle goes round: it stands on a node, shut
		scan_id = still_on(marks, urgent, scan_id)
	elif _known:
		_tick += dt
		var every := lerpf(TICK, TICK_FAST, change)
		if _tick >= every:
			_tick = fmod(_tick, every)
			_click(now)
		_scan(now)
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
	for id in host_marks.keys():
		var mark: Mark = host_marks[id]
		mark.release = move_toward(mark.release, 1.0 if mark.wants_release else 0.0, rate)
		mark.holds = move_toward(mark.holds, 1.0 if mark.wants_holds else 0.0, rate)
		if not mark.planned and mark.release <= 0.0:
			host_marks.erase(id)
	for key in host_ghosts.keys():
		var ghost: Ghost = host_ghosts[key]
		ghost.alpha = move_toward(ghost.alpha, 0.0 if ghost.gone else 1.0, rate)
		if ghost.gone and ghost.alpha <= 0.0:
			host_ghosts.erase(key)
	if _known and Calm.on:
		host_scan_id = still_on(host_marks, host_urgent, host_scan_id)
	elif _known:
		_scan_hosts(now)
	else:
		host_scan_id = ""


## Whether a solve is under way at `now`: a plan landed within SOLVE.
func solving(now: float) -> bool:
	return now - landed < SOLVE


## Sets the rings' motion for the newest plan, from what the plan says and what the plan
## before (`were`, its readings) said; nothing is drawn by lot. A plan whose method is not the
## last one's is a WHEEL; every SETTLED-th plan in a row that keeps the fleet and weighs the
## same numbers is an ALIGN (when every ring is in the plane); any other plan queues a spin for
## every number of a pool that changed (spin_sides).
func program(method: String, were: Array[Solver.Reading]) -> void:
	beat = 0
	figure = TURNS
	spins.clear()
	var signature := ""
	for reading in readings:
		signature += "%s|%.4f|%.2f|%d|%d|%d|%d|%s;" % [reading.pool, reading.planned_per_hour, reading.horizon_secs, reading.nodes_now, reading.add, reading.release, reading.unplaced, reading.ceiling_binds]
	settled = settled + 1 if signature == _signature and not _rebalances else 0
	_signature = signature
	var switched := not _method.is_empty() and not method.is_empty() and method != _method
	_method = method if not method.is_empty() else _method
	if switched:
		figure = WHEEL
		return
	if settled > 0 and settled % SETTLED == 0 and not out[MONEY] and not out[TIME]:
		figure = ALIGN
		return
	for index in readings.size():
		var reading := readings[index]
		for was in were:
			if was.pool != reading.pool:
				continue
			var turns := [spin_sides(was.planned_per_hour, reading.planned_per_hour), spin_sides(was.horizon_secs, reading.horizon_secs),
				spin_sides(was.nodes_now + was.add - was.release, reading.nodes_now + reading.add - reading.release)]
			for ring in RINGS:
				if turns[ring] != 0:
					spins.append([ring, turns[ring], index])


## How many clicks a ring stands out of the plane for `share` (0..1) of what it is measured
## against: none for nothing, QUARTER for all of it, one at least for any of it; OPEN_TILT for a
## share the feed does not carry (under 0).
static func gauge_clicks(share: float) -> int:
	if share < 0.0:
		return OPEN_TILT
	return clampi(roundi(share * QUARTER), 1, QUARTER) if share > 0.0 else 0


## The clicks each ring takes for `reading`: the money's ring its gauge of the planned spend
## against the ceiling, the time's its gauge of the horizon against the target, the nodes' the
## gear of how much of the pool the plan moves (none for a pool it keeps as it is, or whose
## work has no node).
static func clicks_for(reading: Solver.Reading) -> Array[int]:
	var moved := reading.moved()
	return [gauge_clicks(reading.spend_share()), gauge_clicks(reading.time_share()), gear_of(moved) if moved > 0.0 and reading.unplaced == 0 else 0]


## One click of the machine at `now`. At rest the three rings lie in the plane and each turns a
## click in it (the nodes' ring by its gear). With a solve under way or a plan that changes the
## fleet they are at work: a WHEEL or an ALIGN plays first; then the turns. The turns go over the plan's pools,
## RINGS clicks a pool (`cursor`), and in a pool's clicks the rings take that pool's readings
## one after the other (clicks_for): the money's ring stands out of the plane by its gauge, the
## time's by its gauge the other way (each stops turning in its plane on the nearest place
## with a corner on its axis as it leaves the plane), and the nodes' ring turns in the plane by
## its gear. A spin that waits for a number of that pool's takes a click of the pool's alone,
## before the rings go on. A ring whose reading is what it already shows makes no move, so a
## click may move nothing. In a pool whose objectives differ in cost the money's ring and the time's move in
## one click (PAIR). When the planner is at rest again the rings that are out go back into the
## plane, one a click, a spin that still waits is made, and then nothing moves and no click is
## counted until the next plan: the rings stand where they stopped.
func _click(now: float) -> void:
	var want := solving(now) or _rebalances
	if want != open:
		open = want
		if open:
			opened = now
		else:
			closed = now
	if not want and spins.is_empty() and not out[MONEY] and not out[TIME]:
		cursor = 0
		return
	clicks += 1
	clicked = now
	spin_from = spin.duplicate()
	tumble_from = tumble.duplicate()
	if not want and not spins.is_empty() and not spinning(now):
		var next: Array = spins.pop_front()
		if not bound[next[0]]:
			spin_ring(next[0], next[1], now)
	if not want:
		cursor = 0
		for ring in [MONEY, TIME]:
			if out[ring]:
				_stand(ring, 0)
				break
		beat += 1
		return
	if figure == WHEEL and beat < WHEEL_BEATS * RINGS:
		if beat % WHEEL_BEATS == 0:
			if spinning(now):
				return  # the ring before is still turning: this one waits a click
			if not bound[order[beat / WHEEL_BEATS]]:
				spin_ring(order[beat / WHEEL_BEATS], WHEEL_SIDES[beat / WHEEL_BEATS], now)
	elif figure == ALIGN and beat < ALIGN_BEATS:
		if beat == 0:
			for ring in RINGS:
				spin[ring] = roundi(float(spin[ring] - (PIVOT / 2 if ring == TIME else 0)) / PIVOT) * PIVOT + (PIVOT / 2 if ring == TIME else 0)
	elif not readings.is_empty():
		var step := beat - (ALIGN_BEATS if figure == ALIGN else WHEEL_BEATS * RINGS if figure == WHEEL else 0)
		cursor = (step / RINGS) % readings.size()
		for index in spins.size():  # a spin of this pool's that waits takes the click alone, when no ring is being spun
			if spins[index][2] == cursor and not spinning(now):
				var next: Array = spins.pop_at(index)
				if not bound[next[0]]:
					spin_ring(next[0], next[1], now)
					return
				break
		var reading := readings[cursor]
		var wanted := clicks_for(reading)
		var ring: int = order[step % RINGS]
		if reading.disagrees() and ring != NODES:
			if ring == MONEY:
				_stand(MONEY, wanted[MONEY])
				_stand(TIME, wanted[TIME])
		elif ring == NODES:
			spin[NODES] += wanted[NODES]
		else:
			_stand(ring, wanted[ring])
	beat += 1


## Stands `ring` out of the plane by `clicks_` (0: back into it): the money's one way, the
## time's the other. A ring that leaves the plane stops on the nearest place with a corner on
## its axis.
func _stand(ring: int, clicks_: int) -> void:
	if clicks_ == tilt[ring]:
		return
	if tilt[ring] == 0:
		spin[ring] = roundi(float(spin[ring]) / PIVOT) * PIVOT
	tumble[ring] += (clicks_ - tilt[ring]) * (1 if ring == MONEY else -1)
	tilt[ring] = clicks_
	out[ring] = clicks_ > 0


## Spins `ring` by `sides` sides of its hexagon from `now` (the other way under 0).
func spin_ring(ring: int, sides: int, now: float) -> void:
	whirl_from[ring] = whirl_clicks(ring, now)
	whirl[ring] += sides * PIVOT
	whirled[ring] = now
	whirl_secs[ring] = SPIN_SECS + SPIN_SIDE_SECS * absi(sides)


## Whether the rings are at work at `now`: a plan is being shown, or a click or a spin is
## under way. Otherwise nothing of the rings moves, breathes or blinks.
func working(now: float) -> bool:
	return _known and (open or out[MONEY] or out[TIME] or not spins.is_empty() or spinning(now) or now - clicked < CLICK)


## Whether a ring is being spun at `now`.
func spinning(now: float) -> bool:
	for ring in RINGS:
		if now - whirled[ring] < whirl_secs[ring]:
			return true
	return false


## How far `ring` was spun at `now` (clicks): on its place between spins.
func whirl_clicks(ring: int, now: float) -> float:
	return lerpf(whirl_from[ring], whirl[ring], whirl_ease((now - whirled[ring]) / whirl_secs[ring]))


## A spin's motion: fast at first and slower to a little past its place, then a line back onto
## it, then still.
static func whirl_ease(t: float) -> float:
	if t >= 1.0:
		return 1.0
	if t <= 0.0:
		return 0.0
	if t < 0.85:
		return 1.03 * (1.0 - pow(1.0 - t / 0.85, 3.0))
	return lerpf(1.03, 1.0, (t - 0.85) / 0.15)


## The sides a ring is spun by when a pool's number goes from `was` to `now_` between two
## plans: none for a number the feed does not carry (under 0) or under SPIN_FROM of the larger
## apart; else one side, half a turn, a turn or two turns by how far apart; the ring's way for
## a number that grew, the other for one that shrank.
static func spin_sides(was: float, now_: float) -> int:
	var most := maxf(absf(was), absf(now_))
	if was < 0.0 or now_ < 0.0 or most <= 0.0:
		return 0
	var apart := absf(now_ - was) / most
	if apart < SPIN_FROM:
		return 0
	var sides := 1 if apart < 0.1 else 3 if apart < 0.25 else 6 if apart < 0.5 else 12
	return sides if now_ > was else -sides


## What a ring's corners count, for the pool `reading`: {top, unit, share, value}. A ring's
## first trace runs from its first corner round to the share of `top` the plan chose, so the
## corner `k` of six stands for k sixths of `top` and the first corner, where the trace would
## end, for all of it: the money's ring counts the spend an hour up to the pool's ceiling
## (`$`), the time's the seconds up to the target (`s`), the nodes' the pool's nodes that
## hold work up to the nodes there are (``), or, where the plan says how full it packs them,
## the share of their CPU time the work takes (`%`). `share` is where on the ring the plan's
## own value is and `value` that value; without the numbers (no ceiling, no target, no
## nodes) `top` is -1 and the ring has no numbers.
static func scale_of(reading: Solver.Reading, ring: int) -> Dictionary:
	match ring:
		MONEY:
			if reading.ceiling_per_hour > 0.0:
				return {"top": reading.ceiling_per_hour, "unit": "$", "share": reading.spend_share(), "value": reading.planned_per_hour}
		TIME:
			if reading.target_secs > 0.0 and reading.horizon_secs >= 0.0:
				return {"top": reading.target_secs, "unit": "s", "share": reading.time_share(), "value": reading.horizon_secs}
		NODES:
			if reading.cpu >= 0.0 and reading.memory >= 0.0:
				return {"top": 100.0, "unit": "%", "share": reading.cpu, "value": reading.cpu * 100.0}
			if reading.held >= 0 and reading.nodes_now > 0:
				return {"top": float(reading.nodes_now), "unit": "", "share": reading.held_share(), "value": float(reading.held)}
	return {"top": -1.0, "unit": "", "share": -1.0, "value": -1.0}


## A value of a ring's scale as its corner says it: `$12`, `$1.50` (cents only under ten),
## `100s`, `17%`, `4`.
static func value_text(value: float, unit: String) -> String:
	value = SolverConsole.whole(value, 0.005)  # never a negative nothing
	match unit:
		"$":
			return "$%.2f" % value if value < 10.0 and not is_equal_approx(value, roundf(value)) else "$%d" % roundi(value)
		"s":
			return "%ds" % roundi(value)
		"%":
			return "%d%%" % roundi(value)
	return "%d" % roundi(value)


## The plan's own value on a ring, said with what it is: `$2.50/h`, `64s`, `68% cpu`, `5 nodes`.
static func chosen_text(scale: Dictionary) -> String:
	var text := value_text(scale["value"], scale["unit"])
	match scale["unit"]:
		"$":
			return text + "/h"
		"%":
			return text + " cpu"
		"":
			return text + (" node" if is_equal_approx(scale["value"], 1.0) else " nodes")
	return text


## The number at corner `corner` (0..5) of a ring that counts `scale` (scale_of): the whole at
## the first corner, a sixth more at each one after it; nothing on a ring without numbers, and
## nothing at a corner of a ring that counts whole things (nodes) where no whole number falls.
static func corner_text(scale: Dictionary, corner: int) -> String:
	var top: float = scale["top"]
	if top <= 0.0:
		return ""
	var value := top if corner == 0 else top * corner / 6.0
	if scale["unit"] == "" and not is_equal_approx(value, roundf(value)):
		return ""
	return value_text(value, scale["unit"])


## The clicks a ring makes in one for `amount` (0..1) of its quantity in play: 1 to GEARS; 1 for
## an amount the feed does not carry (under 0).
static func gear_of(amount: float) -> int:
	return 1 + roundi(clampf(amount, 0.0, 1.0) * (GEARS - 1))


## A ring's turn in its own plane at `now` (radians). From the sun outward the rings are the
## nodes', the money's and the time's, and each turns against the next: the money's one way, the
## other two the other, the time's a twelfth of a turn off, so a ring that has stopped for its
## axis has a corner on it (the money's axis is the rest plane's first, the time's its second).
func spin_at(ring: int, now: float) -> float:
	var at := (lerpf(spin_from[ring], spin[ring], snap((now - clicked) / CLICK)) + whirl_clicks(ring, now)) * TAU / CLICKS
	return -at if ring == MONEY else at + PI / 6.0 if ring == TIME else at


## How far a ring's plane is turned about its axis out of the rest plane at `now` (radians; 0
## and every half turn are the rest plane). The nodes' ring never leaves it.
func tumble_at(ring: int, now: float) -> float:
	return lerpf(tumble_from[ring], tumble[ring], snap((now - clicked) / CLICK)) * TAU / CLICKS


## The tilt the view shows for a ring turned `angle` about its axis, with `sweep` of the motion
## (1 whole: the ring goes all the way round; under 1 it rocks to that share of a quarter turn
## either side of the plane and back; 0, a still screen: it stays in the plane).
static func tilt_shown(angle: float, sweep: float) -> float:
	if sweep >= 1.0:
		return angle
	if sweep <= 0.0:
		return 0.0
	var phase := fposmod(angle / TAU, 1.0)
	var rock := 4.0 * phase if phase < 0.25 else 2.0 - 4.0 * phase if phase < 0.75 else 4.0 * phase - 4.0
	return rock * sweep * PI / 2.0


## How long a reticle has been on its node, as its drawing takes it, on a still screen (Calm):
## long past its lock and its readout, so it is shut with every mark lit, and stays so.
const STILL_SINCE := 1.0e6


## Seconds the reticle has been on its node at `now`; STILL_SINCE on a still screen, where no
## clock runs under it: it neither closes in again nor counts its marks up again.
func scan_since(now: float) -> float:
	return STILL_SINCE if Calm.on else now - scanned


## The same for the reticle on the hosts.
func host_scan_since(now: float) -> float:
	return STILL_SINCE if Calm.on else now - host_scanned


## The node a reticle stands on on a still screen: the one of `marks` it is on (`id`), until a
## node's word changes (`urgent`: it steps there, once) or its own node is gone (the first by
## id); none without nodes. Nothing of it goes by the clock.
static func still_on(planned: Dictionary, changed: Array[String], id: String) -> String:
	if planned.is_empty():
		changed.clear()
		return ""
	while not changed.is_empty():
		var next: String = changed.pop_front()
		if planned.has(next):
			return next
	if planned.has(id):
		return id
	var order := planned.keys()
	order.sort()
	return order[0]


## Moves the reticle on when its time on a node is over: to a node whose word changed, else to
## the next planned node in the order of their ids.
func _scan(now: float) -> void:
	var order := marks.keys()
	if order.is_empty():
		scan_id = ""
		return
	if marks.has(scan_id) and now - scanned < dwell_of(scan_id):
		return
	order.sort()
	var next := ""
	while not urgent.is_empty() and next.is_empty():
		var id: String = urgent.pop_front()
		if marks.has(id) and id != scan_id:
			next = id
	if next.is_empty():
		next = order[(order.find(scan_id) + 1) % order.size()]
	scan_id = next
	scanned = now


## Moves the second reticle on among the hosts when its time on one is over: to a host whose
## release changed, else to the next host in the order of their names.
func _scan_hosts(now: float) -> void:
	if host_marks.is_empty():
		host_scan_id = ""
		return
	if host_marks.has(host_scan_id) and now - host_scanned < host_dwell_of(host_scan_id):
		return
	var order := host_marks.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var next := ""
	while not host_urgent.is_empty() and next.is_empty():
		var id: String = host_urgent.pop_front()
		if host_marks.has(id) and id != host_scan_id:
			next = id
	if next.is_empty():
		next = order[(order.find(host_scan_id) + 1) % order.size()]
	host_scan_id = next
	host_scanned = now


## The bodies the two reticles are on at `now`, for whatever shows the same thing elsewhere
## (the console's screen): none, one or two of {kind (`worker`, `host`), id (the worker's id,
## the host's name), index and count (its place in the reticle's round and how many the round
## has), since (seconds the reticle has been on it), lock (the reticle's size against its
## locked size), lit (how many of READOUT marks of its readout are lit), decided (whether the
## brackets show the plan's word yet), word (`release`, `ahead`, `holds`, `keep`), type (the
## plan's instance type for it, "" when it names none) and pool}. This is the reticles' own
## state, read, not a second clock.
func targets(now: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if marks.has(scan_id):
		var order := marks.keys()
		order.sort()
		var mark: Mark = marks[scan_id]
		var lit := readout(now)
		found.append({"kind": "worker", "id": scan_id, "index": order.find(scan_id), "count": order.size(), "since": scan_since(now), "lock": lock(now), "lit": lit, "decided": lit >= READOUT,
			"word": word_of(mark), "type": mark.instance_type, "pool": "workers"})
	if host_marks.has(host_scan_id):
		var order := host_marks.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
		var mark: Mark = host_marks[host_scan_id]
		var lit := readout_since(host_scan_since(now), host_dwell_of(host_scan_id))
		found.append({"kind": "host", "id": mark.host, "index": order.find(host_scan_id), "count": order.size(), "since": host_scan_since(now), "lock": lock_since(host_scan_since(now)), "lit": lit,
			"decided": lit >= READOUT, "word": word_of(mark), "type": mark.instance_type, "pool": mark.pool})
	return found


## The plan's word for a marked node.
static func word_of(mark: Mark) -> String:
	return "release" if mark.wants_release else "ahead" if mark.wants_ahead else "holds" if mark.wants_holds else "keep"


## Seconds the reticle stays on a node.
func dwell_of(id: String) -> float:
	var mark: Mark = marks.get(id)
	return DWELL_LONG if mark != null and (mark.wants_release or mark.wants_holds) else DWELL


## How strong the marks of a pool of hosts show: whole when the server sets the pool's
## autoscaler by the plan, `advice` when the plan is advice only.
func host_strength(pool: String, advice: float) -> float:
	return 1.0 if acting.get(pool, false) else advice


## The ring a host's moon stands on, as a key: the shell of its worker's orbit while it orbits
## one, else the shell of its pool's ring round the sun. The hosts of one ring are joined like
## the workers on theirs, in the order of their slots there.
static func ring_of(moon: FleetMoons.Moon) -> String:
	return "%s|%d" % [moon.parent if not moon.parent.is_empty() else "ring:%d" % moon.ring, moon.shell]


## Seconds the second reticle stays on a host.
func host_dwell_of(id: String) -> float:
	var mark: Mark = host_marks.get(id)
	return HOST_DWELL_LONG if mark != null and mark.wants_release else HOST_DWELL


## The reticle's size at `now` against its locked size: wide as it arrives, closing in a line to
## a little under, then locked at 1.
func lock(now: float) -> float:
	return lock_since(scan_since(now))


## The same for a reticle that has been on its node for `since` seconds.
static func lock_since(since: float) -> float:
	var t := since / LOCK
	if t >= 1.0:
		return 1.0
	if t < 0.7:
		return lerpf(2.6, 0.9, maxf(t, 0.0) / 0.7)
	return lerpf(0.9, 1.0, (t - 0.7) / 0.3)


## How many of a node's READOUT marks are lit at `now`: none until the reticle locks, then one
## more at even steps until all are, a moment before it moves on.
func readout(now: float) -> int:
	return readout_since(scan_since(now), dwell_of(scan_id))


## The same for a reticle that has been on its node for `since` of the `dwell` seconds it stays.
static func readout_since(since: float, dwell: float) -> int:
	var span := dwell - LOCK - 0.3
	if span <= 0.0:
		return READOUT
	return clampi(int(floor((since - LOCK) / span * READOUT)) + 1, 0, READOUT) if since >= LOCK else 0


## Whether the brackets show the plan's word for the node yet (its readout is full).
func decided(now: float) -> bool:
	return readout(now) >= READOUT


## The rings' turn at `now` (radians): CLICKS to the turn, each click a quick line past its mark
## and back onto it.
func turn(now: float) -> float:
	return (clicks - 1.0 + snap((now - clicked) / CLICK)) * TAU / CLICKS


## The second ring's lean at `now`: stepped to its new angle in a click when the plans' distance
## changes.
func lean_at(now: float) -> float:
	return lerpf(lean_from, lean_to, snap((now - leaned) / CLICK))


## A click's motion: a line to a little past the mark, a line back onto it, then still.
static func snap(t: float) -> float:
	if t >= 1.0:
		return 1.0
	if t <= 0.0:
		return 0.0
	return t / 0.7 * 1.12 if t < 0.7 else lerpf(1.12, 1.0, (t - 0.7) / 0.3)


## Where a packet is in its round at `now` (0..1): the packets take their turns one after the
## other, so that few lines are there at once.
static func round_of(packet: Packet, now: float) -> float:
	return STILL_ROUND if Calm.on else fposmod(now / ROUND - packet.index * 0.137, 1.0)


## Whether a packet's line to its node is there at `phase` of its round, and whether the packet
## stands at the node (before, it stands at its token; after STAY it is gone until the next round).
static func linked(phase: float) -> bool:
	return phase >= WAIT and phase < LINK


static func landed_at(phase: float) -> bool:
	return phase >= WAIT and phase < STAY


static func waiting(phase: float) -> bool:
	return phase < LINK


## How many jobs the plan has to place beyond the packets shown, as 0..4 marks: none, up to 10,
## up to 50, up to 200, more.
func hidden() -> int:
	var more := jobs - packets.size()
	return 0 if more <= 0 else 1 if more <= 10 else 2 if more <= 50 else 3 if more <= 200 else 4


## `value` (0..1) in `steps` steps of light.
static func step(value: float, steps: int = LIGHT_STEPS) -> float:
	return ceilf(clampf(value, 0.0, 1.0) * steps - 1e-6) / steps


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
	if age <= 0.0 or age >= SETTLE - SWEEP or Calm.on:
		return 0.0
	var rise := smooth(clampf(age / 0.18, 0.0, 1.0))
	var fall := 1.0 - smooth(clampf((age - 0.18) / (SETTLE - SWEEP - 0.18), 0.0, 1.0))
	return rise * fall * fall


## How far along the sweep a solve's front is at `now` (0 at the sun, 1 at the rim), -1 with none
## under way.
func front(now: float) -> float:
	var age := now - landed
	if age < 0.0 or age > SWEEP or Calm.on:
		return -1.0
	return smooth(age / SWEEP)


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


## Puts the ghosts of the pools of hosts beside their pool's hosts. `families` is pool name ->
## the rings its hosts stand on round their workers ([{centre, reach}]: the worker's place and
## how far out its farthest host of the pool is): a pool's ghosts take the families in turn and
## stand HOST_GHOST_OUT outside the family's ring, the ghosts of one family spread round it, so
## a node the plan adds waits where it would join. For a pool without such a ring, `spots` is
## pool name -> the places (Vector3) of its hosts in sight; its ghosts stand round the middle of
## them, HOST_GHOST_OUT outside the farthest, a turn apart. The ghosts of a pool without a host
## in sight stand outside the ring of `radius` round `centre`. All are lifted like the workers'
## ghosts, and each eases to its place over GHOST_MOVE (a new one starts there).
func place_hosts(spots: Dictionary, radius: float, centre: Vector3, dt: float, families: Dictionary = {}) -> void:
	for key in host_ghosts:
		var ghost: Ghost = host_ghosts[key]
		var places: Array = spots.get(ghost.pool, [])
		var rings: Array = families.get(ghost.pool, [])
		var middle := centre
		var reach := radius * 1.2
		var turn := ghost.seed * TAU
		if not rings.is_empty():
			var ring: Dictionary = rings[ghost.index % rings.size()]
			var beside := ceili(float(HOST_GHOSTS) / rings.size())
			middle = ring["centre"]
			reach = float(ring["reach"]) + HOST_GHOST_OUT
			turn = float(hash(ghost.pool) % 1000) / 1000.0 * TAU + (ghost.index % rings.size()) * 0.9 + (ghost.index / rings.size()) * TAU / beside
		elif not places.is_empty():
			middle = Vector3.ZERO
			for place in places:
				middle += place
			middle /= places.size()
			reach = 0.0
			for place in places:
				reach = maxf(reach, (place - middle).length())
			reach += HOST_GHOST_OUT
			turn = float(hash(ghost.pool) % 1000) / 1000.0 * TAU + ghost.index * TAU / HOST_GHOSTS
		var to := Vector3(middle.x + cos(turn) * reach, centre.y + GHOST_LIFT, middle.z + sin(turn) * reach)
		if not ghost.placed:
			ghost.position = to
			ghost.placed = true
		else:
			ghost.position = ghost.position.lerp(to, clampf(dt / GHOST_MOVE * 3.0, 0.0, 1.0))


## The rings the hosts of each pool stand on round their workers, for place_hosts: `hosts` is a
## list of [pool, worker, the worker's place, the host's place] (a host that orbits no worker is
## left out); pool name -> [{centre, reach}] in the order of the workers' ids.
static func families_of(hosts: Array) -> Dictionary:
	var found := {}
	for host in hosts:
		var worker := str(host[1])
		if worker.is_empty():
			continue
		if not found.has(host[0]):
			found[host[0]] = {}
		var ring: Dictionary = found[host[0]].get(worker, {"centre": host[2], "reach": 0.0})
		var flat: Vector3 = (host[3] - host[2]) * Vector3(1.0, 0.0, 1.0)
		ring["reach"] = maxf(ring["reach"], flat.length())
		found[host[0]][worker] = ring
	var result := {}
	for pool in found:
		var workers: Array = found[pool].keys()
		workers.sort()
		result[pool] = workers.map(func(worker: String) -> Dictionary: return found[pool][worker])
	return result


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

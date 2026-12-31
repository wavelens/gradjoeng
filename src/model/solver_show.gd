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
## (MONEY, TIME, NODES): at rest they lie in one plane and turn against each other in clicks all
## the time (turn()), the faster the more the plan would change the spend; for a solve and while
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
## Clicks a ring is out of the plane by as it opens: OPEN_TILT (an eighth of a turn) or one
## less or more, by the plan (out_of); and the clicks in the half turn that brings a ring back
## into the plane.
const OPEN_TILT := 3
const FLAT := CLICKS / 2
## The figures the rings make while they are open (see _click). TURNS is the usual one: the
## rings take turns. Now and then (one plan in FIGURE_EVERY, by the plan's own time) a plan has
## another: LONE, one ring turns steadily about its axis, LONE_CLICKS a click, while the other
## two hold in the plane; PAIR, the money's ring and the time's turn together, one each way,
## while the nodes' holds; ALIGN, all three stop with their corners in one line for ALIGN_BEATS
## clicks before they take their turns; WHEEL, the rings are spun one after the other, each in
## its own plane (whirl), WHEEL_SIDES sides each, the second the other way, and nothing else moves until the last
## was spun (no other spin waits beside a wheel).
const TURNS := 0
const LONE := 1
const PAIR := 2
const ALIGN := 3
const WHEEL := 4
const WHEEL_SIDES := [12, -6, 6]
const WHEEL_BEATS := 2
## A spin: a ring turned fast in its own plane about its own middle, like a wheel, apart from
## its slow turn in clicks and from the turn of its plane about its axis. It goes a whole
## number of the hexagon's sides (PIVOT clicks each, so a ring that is out keeps a corner on
## its axis), fast at first, slower to a little past its place and back onto it (whirl_ease),
## in SPIN_SECS and SPIN_SIDE_SECS more a side. One ring spins at a time. A plan whose amount
## for a ring differs from the plan before by SPIN_FROM or more spins that ring: the further
## apart the longer (spin_sides: one side, half a turn, a turn, two), its usual way when the
## amount grew and back when it shrank. In a round one move in SPIN_EVERY is a flick of one
## to three sides either way in place of the ring's move.
const SPIN_SECS := 0.3
const SPIN_SIDE_SECS := 0.06
const SPIN_FROM := 0.03
const SPIN_EVERY := 8
const FIGURE_EVERY := 4
const LONE_CLICKS := 2
const ALIGN_BEATS := 2
## In a round, one turn in TWO_EVERY has two rings moving, one move in LONG_EVERY is twice as
## long, one in BACK_EVERY turns the ring the other way from then on, and one turn in
## HOLD_EVERY is a rest: nothing moves.
const TWO_EVERY := 2
const LONG_EVERY := 7
const BACK_EVERY := 5
const HOLD_EVERY := 8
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
## is snap()). `gear` is how many clicks a ring makes in one, by `amounts`, how much its
## quantity is in play (0..1; -1 for one the feed says nothing of: gear 1); a ring whose quantity is `bound` (the spend
## ceiling binds the money, work without a node holds the nodes) stands still while it is.
## `driven` is the ring of the quantity the plan minimises (-1 unknown).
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
## What the newest plan makes of the rings' motion, all of it from the plan (program()): its
## `seed` (its own time, hashed), its `figure`, the `order` the rings take their turns in (the
## ring whose quantity is most in play first), and `beat`, the clicks since it landed. `out`:
## whether a ring stands out of the plane; `way`: which way it turns about its axis (1, -1).
var seed := 0
var figure := TURNS
var order: Array[int] = [MONEY, TIME, NODES]
var beat := 0
var out: Array[bool] = [false, false, false]
var way: Array[int] = [1, -1, 1]
var _fresh := false
## The spins: `whirl` is how far each ring was spun so far (clicks), `whirl_from` where it was
## as its newest spin began, `whirled` when that was and `whirl_secs` how long it takes;
## `spins` is the spins that wait their turn ([ring, sides]).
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
	var were := amounts.duplicate()
	amounts = [change, solver.time_at_stake(), solver.moved()]
	if _fresh and solves > 1:
		for ring in RINGS:
			var sides := spin_sides(were[ring], amounts[ring], planned_at.hash(), ring)
			if sides != 0:
				spins.append([ring, sides])
	for ring in RINGS:
		gear[ring] = gear_of(amounts[ring])
	bound = [ceiling, false, solver.unplaced > 0]
	driven = MONEY if solver.objective == "cost" else TIME if solver.objective == "time" else -1
	if _fresh:
		_fresh = false
		program()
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
	if _known:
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
	if _known:
		_scan_hosts(now)
	else:
		host_scan_id = ""


## Whether a solve is under way at `now`: a plan landed within SOLVE.
func solving(now: float) -> bool:
	return now - landed < SOLVE


## Sets the rings' motion for the newest plan, from the plan alone (the same plan always gives
## the same motion): the seed is the hash of its time; one plan in FIGURE_EVERY has a figure
## of its own (ALIGN only when every ring is in the plane as it lands); the rings take their
## turns the ring with the highest gear first, equal ones in an order that goes round by the
## seed.
func program() -> void:
	seed = planned_at.hash()
	beat = 0
	figure = TURNS
	if roll(seed, 0, 0) % FIGURE_EVERY == 0:
		figure = [LONE, PAIR, ALIGN, WHEEL][roll(seed, 0, 1) % 4]
		if figure == ALIGN and (out[MONEY] or out[TIME]):
			figure = TURNS
		if figure == WHEEL:
			spins.clear()  # the wheel is the plan's spins: none waits beside it
	var first := roll(seed, 0, 2) % RINGS
	var turns: Array[int] = []
	for wanted in range(GEARS, 0, -1):
		for step in RINGS:
			var ring := (first + step) % RINGS
			if gear[ring] == wanted:
				turns.append(ring)
	order = turns


## A whole number from `seed` and two more (which click, which question): the same for the
## same three, anything for others.
static func roll(seed_: int, a: int, b: int) -> int:
	var mixed := (seed_ ^ (a * 0x9E3779B1) ^ (b * 0x85EBCA6B)) & 0xFFFFFFFF
	mixed = ((mixed ^ (mixed >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF
	mixed = ((mixed ^ (mixed >> 12)) * 0x297A2D39) & 0xFFFFFFFF
	return (mixed ^ (mixed >> 15)) & 0x7FFFFFFF


## How many clicks a ring of `gear_` makes in its move at `beat_` of the plan `seed_`: its gear
## or one more (so a quantity more in play is a longer move, within a band), twice that one
## move in LONG_EVERY.
static func step_of(seed_: int, beat_: int, ring: int, gear_: int) -> int:
	var clicks_ := gear_ + roll(seed_, beat_, 10 + ring) % 2
	return clicks_ * 2 if roll(seed_, beat_, 20 + ring) % LONG_EVERY == 0 else clicks_


## How many clicks a ring is out of the plane by as it opens under the plan `seed_`: OPEN_TILT,
## one less or one more.
static func out_of(seed_: int, ring: int) -> int:
	return OPEN_TILT - 1 + roll(seed_, 0, 30 + ring) % 3


## The rings that move at `beat_` of a round of the plan `seed_`, of `order_`: one of them by
## turns, the next with it one turn in TWO_EVERY (never all three), none one turn in HOLD_EVERY
## (not in the first RINGS turns, where each ring starts).
static func movers_of(seed_: int, beat_: int, order_: Array[int]) -> Array[int]:
	if beat_ >= RINGS and roll(seed_, beat_, 1) % HOLD_EVERY == 0:
		return []
	var movers: Array[int] = [order_[beat_ % RINGS]]
	if beat_ >= RINGS and roll(seed_, beat_, 2) % TWO_EVERY == 0:
		movers.append(order_[(beat_ + 1) % RINGS])
	return movers


## One click of the machine at `now`. At rest the three rings lie in the plane and each turns a
## click in it (the nodes' ring by its gear). With a solve under way or a plan that changes the
## fleet they are at work, by the plan's program: in a round they take turns, one or two a click
## (movers_of). On its first turn the money's ring or the time's opens: it stops turning in its
## plane on the nearest place with a corner on its axis and stands out of the plane (out_of),
## the two of them one each way; on its later turns it turns about its axis by step_of, and
## now and then the other way from then on. The nodes' ring turns in the plane on its turns.
## The other figures are LONE, PAIR and ALIGN (see there). A ring whose quantity is bound
## makes no move. When neither holds any more the rings that are out shut, one a click in
## their order, each plane back into the nearest flat, and the rest turn as at rest.
func _click(now: float) -> void:
	clicks += 1
	clicked = now
	spin_from = spin.duplicate()
	tumble_from = tumble.duplicate()
	var want := solving(now) or _rebalances
	if want != open:
		open = want
		if open:
			opened = now
		else:
			closed = now
	var spun := false
	if not spins.is_empty() and not spinning(now):  # a spin that waits takes this click: nothing else starts in it
		var next: Array = spins.pop_front()
		if not bound[next[0]]:
			spin_ring(next[0], next[1], now)
			spun = true
	if want and spun:
		return
	if not want:
		for ring in order:
			if out[ring]:
				_shut(ring)
				break
		for ring in RINGS:
			if not bound[ring] and not out[ring]:
				spin[ring] += gear[ring] if ring == NODES else 1
		beat += 1
		return
	match figure:
		LONE:
			var lead := order[0] if order[0] != NODES else order[1]
			var other := MONEY + TIME - lead
			if out[other]:
				_shut(other)
			elif not bound[lead]:
				if not out[lead]:
					_open(lead)
				else:
					tumble[lead] += way[lead] * LONE_CLICKS
		PAIR:
			var clicks_ := step_of(seed, beat, MONEY, maxi(gear[MONEY], gear[TIME]))
			var opening := not out[MONEY] or not out[TIME]
			for ring in [MONEY, TIME]:
				if bound[ring]:
					continue
				if not out[ring]:
					_open(ring)
				elif not opening:
					tumble[ring] += (1 if ring == MONEY else -1) * way[MONEY] * clicks_
		WHEEL when beat < WHEEL_BEATS * RINGS:
			if beat % WHEEL_BEATS == 0:
				if spinning(now):
					return  # the ring before is still turning: this one waits a click
				if not bound[order[beat / WHEEL_BEATS]]:
					spin_ring(order[beat / WHEEL_BEATS], WHEEL_SIDES[beat / WHEEL_BEATS], now)
		_:
			if figure == ALIGN and beat < ALIGN_BEATS:
				if beat == 0:
					for ring in RINGS:
						spin[ring] = roundi(float(spin[ring] - (PIVOT / 2 if ring == TIME else 0)) / PIVOT) * PIVOT + (PIVOT / 2 if ring == TIME else 0)
			else:
				for ring in movers_of(seed, beat - (ALIGN_BEATS if figure == ALIGN else WHEEL_BEATS * RINGS if figure == WHEEL else 0), order):
					_move(ring, now)
	beat += 1


## A ring's move on its turn in a round: a move of step_of, or one time in SPIN_EVERY (and when
## no ring spins) a flick in its own plane instead.
func _move(ring: int, now: float) -> void:
	if bound[ring]:
		return
	var clicks_ := step_of(seed, beat, ring, gear[ring])
	if (ring == NODES or out[ring]) and not spinning(now) and roll(seed, beat, 50 + ring) % SPIN_EVERY == 0:
		spin_ring(ring, (1 + roll(seed, beat, 60 + ring) % 3) * (1 if roll(seed, beat, 70 + ring) % 2 == 0 else -1), now)
	elif ring == NODES:
		spin[ring] += clicks_
	elif not out[ring]:
		_open(ring)
	else:
		if roll(seed, beat, 40 + ring) % BACK_EVERY == 0:
			way[ring] = -way[ring]
		tumble[ring] += way[ring] * clicks_


## A ring leaves the plane: it stops on the nearest place with a corner on its axis and stands
## out by out_of, the money's one way and the time's the other.
func _open(ring: int) -> void:
	out[ring] = true
	way[ring] = 1 if ring == MONEY else -1
	spin[ring] = roundi(float(spin[ring]) / PIVOT) * PIVOT
	tumble[ring] += way[ring] * out_of(seed, ring)


## Spins `ring` by `sides` sides of its hexagon from `now` (the other way under 0).
func spin_ring(ring: int, sides: int, now: float) -> void:
	whirl_from[ring] = whirl_clicks(ring, now)
	whirl[ring] += sides * PIVOT
	whirled[ring] = now
	whirl_secs[ring] = SPIN_SECS + SPIN_SIDE_SECS * absi(sides)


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


## The sides a ring is spun by when its amount goes from `was` to `now_` between two plans (the
## plan `seed_`): none under SPIN_FROM apart or with an amount the feed does not carry; else one
## side, half a turn, a turn or two turns by how far apart, now and then a side more; the
## ring's way for an amount that grew, the other for one that shrank.
static func spin_sides(was: float, now_: float, seed_: int, ring: int) -> int:
	if was < 0.0 or now_ < 0.0 or absf(now_ - was) < SPIN_FROM:
		return 0
	var apart := absf(now_ - was)
	var sides := 1 if apart < 0.1 else 3 if apart < 0.25 else 6 if apart < 0.5 else 12
	sides += roll(seed_, 0, 80 + ring) % 2
	return sides if now_ > was else -sides


## A ring goes back into the nearest flat.
func _shut(ring: int) -> void:
	out[ring] = false
	tumble[ring] = roundi(float(tumble[ring]) / FLAT) * FLAT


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
	return lock_since(now - scanned)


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
	return readout_since(now - scanned, dwell_of(scan_id))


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
	return fposmod(now / ROUND - packet.index * 0.137, 1.0)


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

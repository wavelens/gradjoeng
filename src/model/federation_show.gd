# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FederationShow
extends RefCounted
## What the scene shows of a federated instance (Federation): a place for every node that runs
## an instance (Spot: on the fleet host of that name when there is one, else on a ring of the
## federation's own), and on it two things side by side: the instance, a small sun of its own,
## and its worker. The work is out at the nodes: an instance's evaluations stand round its
## little sun and its builds round its worker. The dispatcher, the sun, only hands out and
## receives, and everything between it and a node is one of four things:
##
## - a hand-out: an evaluation that appears at an instance flies there from the sun (Flight);
## - statistics: a thin stream of dashes from the node to the sun, there while rows were sent
##   in the last STREAM_HOLD seconds, still and amber while rows wait and cannot be sent;
## - a push to the dispatcher's cache: a comet from the node to the cache per push that is
##   under way or was finished since the feed's last word (FLIGHTS at most per node and word,
##   none from an instance that is lost);
## - a dedup: a straight line between two instances that is there for POP seconds and gone
##   (Pop): one waits for the other's build, or takes what the other built.
##
## An instance the dispatcher hears nothing of is `lost`: its sun is out, its link is broken;
## one that is back and catching up is `reconciling`: its sun blinks. Amounts ease, lines are
## on or off. Pure: the view draws.

## Seconds an amount takes to ease.
const EASE := 1.2
## Seconds a statistics stream stays after the last rows, a flight takes, a dedup's line stays,
## and the seconds between two flights or two lines of one word of the feed.
const STREAM_HOLD := 12.0
const FLIGHT := 1.8
const POP := 1.4
const STAGGER := 0.3
## The most comets a node sends and the most dedup lines there are per word of the feed.
const FLIGHTS := 3
const POPS := 6
## The most evaluations and builds shown at a node, and the marks of its queue.
const EVALUATIONS := 6
const BUILDS := 8
const QUEUE_MARKS := 6
## A node's size on a ring of the federation's own, and the turn it takes a second.
const NODE := 2.6
const SPIN := 0.012
## Clicks to a turn of an instance's little ring, and the seconds between two.
const CLICKS := 12
const TICK := 0.6

const HAND_OUT := "hand-out"
const PUSH := "push"


class Spot:
	var id := ""
	var node := ""
	var instance: Federation.Instance
	var alpha := 0.0
	var gone := false
	## Eased 0..1: out of the dispatcher's sight, catching up, building.
	var lost := 0.0
	var reconciling := 0.0
	var heat := 0.0
	## Until when its statistics stream flows (the world's time), and whether rows are held up.
	var stream_until := -INF
	var held := false
	## Its place: the middle of its node's body, that body's radius, and whether the body is a
	## host the fleet draws (the federation then draws no body of its own).
	var position := Vector3.ZERO
	var size := NODE
	var hosted := false
	var slot := 0
	var placed := false
	var seed := 0.0
	var _rows := -1
	var _pushed := -1
	var _evaluations := {}


class Flight:
	var kind := PUSH
	var spot := ""
	var born := 0.0
	var size := 0.12
	var bend := 0.2


class Pop:
	var kind := Federation.WAIT
	var waiting := ""
	var building := ""
	var born := 0.0
	## How many of the feed's events it stands for.
	var count := 1


var presence := 0.0
var dispatcher_up := true
var cache := ""
## instance id -> Spot.
var spots := {}
var flights: Array[Flight] = []
var pops: Array[Pop] = []
var _known := false
var _seen_events := {}
var _first := true


## Takes the feed's newest word in at `now` (the world's time).
func observe(federation: Federation, now: float) -> void:
	_known = federation != null and federation.known
	if not _known:
		for spot in spots.values():
			spot.gone = true
		_first = true
		_seen_events = {}
		return
	dispatcher_up = federation.dispatcher_up
	cache = federation.cache
	var named := {}
	for instance in federation.instances:
		named[instance.id] = true
		var spot: Spot = spots.get(instance.id)
		var fresh := spot == null
		if fresh:
			spot = Spot.new()
			spot.id = instance.id
			spot.seed = float(hash(instance.id) % 1000) / 1000.0
			spots[instance.id] = spot
		spot.gone = false
		spot.node = instance.node
		spot.instance = instance
		spot.held = instance.rows_queued > 0 and instance.state != Federation.CONNECTED
		if not fresh and spot._rows >= 0 and instance.rows_sent > spot._rows:
			spot.stream_until = now + STREAM_HOLD
		spot._rows = instance.rows_sent
		var pushes := mini(instance.pushing_paths, FLIGHTS)
		if not fresh and spot._pushed >= 0:
			pushes = mini(pushes + instance.pushed_paths - spot._pushed, FLIGHTS)
		if instance.state == Federation.LOST:
			pushes = 0  # nothing of it reaches the dispatcher
		spot._pushed = instance.pushed_paths
		for index in maxi(pushes, 0):
			_fly(PUSH, spot.id, now + index * STAGGER, 0.1 + 0.08 * clampf(log(instance.pushing_bytes + 1.0) / 20.0, 0.0, 1.0), 0.18 + 0.08 * index)
		var held := {}
		var handed := 0
		for evaluation in instance.evaluations:
			held[evaluation.id] = true
			if not spot._evaluations.has(evaluation.id) and not _first and handed < FLIGHTS:
				_fly(HAND_OUT, spot.id, now + handed * STAGGER, 0.2, -0.15 - 0.06 * handed)
				handed += 1
		spot._evaluations = held
	for id in spots:
		if not named.has(id):
			spots[id].gone = true
	var slots := spots.keys()
	slots.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for index in slots.size():
		spots[slots[index]].slot = index
	var seen := {}
	var by_pair := {}
	for event in federation.dedup_events:
		seen[event.key] = true
		if _seen_events.has(event.key) or _first or not spots.has(event.waiting) or not spots.has(event.building):
			continue
		var pair := "%s|%s|%s" % [event.kind, event.waiting, event.building]
		var pop: Pop = by_pair.get(pair)
		if pop != null:
			pop.count += 1
		elif by_pair.size() < POPS:
			pop = Pop.new()
			pop.kind = event.kind
			pop.waiting = event.waiting
			pop.building = event.building
			pop.born = now + by_pair.size() * STAGGER
			by_pair[pair] = pop
			pops.append(pop)
	_seen_events = seen
	_first = false


func _fly(kind: String, spot: String, born: float, size: float, bend: float) -> void:
	var flight := Flight.new()
	flight.kind = kind
	flight.spot = spot
	flight.born = born
	flight.size = size
	flight.bend = bend
	flights.append(flight)


func update(dt: float, now: float = 0.0) -> void:
	var rate := dt / EASE
	presence = move_toward(presence, 1.0 if _known else 0.0, rate)
	for id in spots.keys():
		var spot: Spot = spots[id]
		spot.alpha = move_toward(spot.alpha, 0.0 if spot.gone else 1.0, rate)
		if spot.gone and spot.alpha <= 0.0:
			spots.erase(id)
			continue
		var state: String = spot.instance.state if spot.instance else Federation.CONNECTED
		spot.lost = move_toward(spot.lost, 1.0 if state == Federation.LOST else 0.0, rate)
		spot.reconciling = move_toward(spot.reconciling, 1.0 if state == Federation.RECONCILING else 0.0, rate)
		spot.heat = move_toward(spot.heat, 1.0 if spot.instance and spot.instance.building > 0 and state != Federation.LOST else 0.0, rate)
	flights = flights.filter(func(flight: Flight) -> bool: return now - flight.born < FLIGHT and spots.has(flight.spot))
	pops = pops.filter(func(pop: Pop) -> bool: return now - pop.born < POP and spots.has(pop.waiting) and spots.has(pop.building))


## Whether there is anything to draw.
func any() -> bool:
	return presence > 0.0 and not spots.is_empty()


## Puts the nodes: one whose name is in `hosts` (name -> [its place, its radius]: the fleet's
## hosts in sight) stands there and is that host; the others stand on a ring of `radius` round
## `centre`, in the order of their instances' ids, turning slowly. A node eases to a new place
## (a new one starts there).
func place(hosts: Dictionary, radius: float, centre: Vector3, dt: float, now: float = 0.0) -> void:
	var loose := 0
	for spot in spots.values():
		if not hosts.has(spot.node):
			loose += 1
	var index := 0
	var order := spots.values()
	order.sort_custom(func(a: Spot, b: Spot) -> bool: return a.slot < b.slot)
	for spot in order:
		var to: Vector3
		spot.hosted = hosts.has(spot.node)
		if spot.hosted:
			to = hosts[spot.node][0]
			spot.size = maxf(hosts[spot.node][1], 0.6)
			spot.position = to
			spot.placed = true
			continue
		var angle := index * TAU / maxi(loose, 1) + Calm.beat(now) * SPIN + PI / 6.0
		index += 1
		spot.size = NODE * InstanceSize.of(spot.instance.instance_type if spot.instance else "")
		to = centre + Vector3(cos(angle), 0.0, sin(angle)) * radius
		if not spot.placed:
			spot.position = to
			spot.placed = true
		else:
			spot.position = spot.position.lerp(to, clampf(Calm.jump(dt) * 3.0, 0.0, 1.0))


## How far from `centre` the federation's own nodes reach, with room for what they carry (0
## without one: a node on a host of the fleet is inside the fleet's reach).
func reach(centre: Vector3) -> float:
	var farthest := 0.0
	for spot in spots.values():
		if spot.placed and not spot.hosted and not spot.gone:
			farthest = maxf(farthest, spot.position.distance_to(centre) + spot.size * 3.0)
	return farthest


## Where an instance's little sun and its worker stand on their node for an eye at `eye`: side
## by side on the body's near side, the sun to the left and a little higher, the worker to the
## right: two things on one node from wherever it is seen ({core, worker, right, up}). `size`
## is the measure they are set out by: the body's radius, or what the view draws them at when
## the body is small on the screen.
static func seats(spot: Spot, eye: Vector3, size: float = -1.0) -> Dictionary:
	if size < 0.0:
		size = spot.size
	var toward := spot.position - eye
	var right := toward.cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
	var up := right.cross(toward)
	up = up.normalized() if up.length() > 0.001 else Vector3.UP
	var near := -toward.normalized() * size if toward.length() > 0.001 else Vector3.ZERO
	return {
		"core": spot.position + near + (up * 0.55 - right * 0.62) * size,
		"worker": spot.position + near + (up * 0.3 + right * 0.86) * size,
		"right": right, "up": up,
	}


## Whether a node's statistics stream flows at `now`.
func streaming(spot: Spot, now: float) -> bool:
	return now < spot.stream_until and not spot.held and (spot.instance == null or spot.instance.state != Federation.LOST)


## How far a flight is at `now` (0..1), -1 before it leaves.
static func progress(flight: Flight, now: float) -> float:
	var age := now - flight.born
	return clampf(age / FLIGHT, 0.0, 1.0) if age >= 0.0 and not Calm.on else -1.0  # nothing flies on a still screen


## Whether a dedup's line is there at `now`: it pops in whole, blinks once and is gone.
static func popped(pop: Pop, now: float) -> bool:
	var age := now - pop.born
	return age >= 0.0 and age < POP and (Calm.on or not (age > POP * 0.7 and age < POP * 0.8))


## How many of the QUEUE_MARKS a queue of `depth` lights: none for an empty one, then one more
## each time it doubles.
static func queue_marks(depth: int) -> int:
	return 0 if depth <= 0 else clampi(int(floor(log(float(depth)) / log(2.0))) + 1, 1, QUEUE_MARKS)


## The turn of an instance's little ring at `now` (radians): a click every TICK while it holds
## an evaluation, still otherwise.
static func turn(spot: Spot, now: float) -> float:
	if spot.instance == null or spot.instance.evaluations.is_empty() or spot.instance.state == Federation.LOST:
		return spot.seed * TAU
	return spot.seed * TAU + floorf(Calm.beat(now) / TICK) * TAU / CLICKS

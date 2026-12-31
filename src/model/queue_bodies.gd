# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueBodies
extends RefCounted
## The merge queues as bodies of the world: one warp gate per GitHub-connected project's queue in
## the fleet feed (`merge_queues`, Fleet.Queue), always in the world whether or not a queued pull
## request's evaluation is in sight, so the queue can be hovered, clicked and followed like any
## other body, with its card and the AUTOVON controls on the panel. The gates sit on an outer arc
## of the far half of the cache band, QUEUE_STEP beyond the binary caches' slots, spread evenly in
## label order; a gate flashes when its queue's head or depth changes. The queue itself is drawn
## physically: a ship per queued pull request waits in line behind the gate (away from the sun)
## on the gate's own axis, its nose at the hub, in queue order, each a body of its own
## (hoverable, clickable, listed), easing forward as the line moves. An entry that leaves the queue gets its fate from the feed's `left` list, never
## guessed: merged, the ship warps through the gate toward the sun and the gate pulses; removed,
## it drops out sideways and fades; unknown, it fades where it is. Pure: the view draws the gates
## and the ships.

## World units beyond the caches' arc.
const QUEUE_STEP := 9.0
## Seconds a flash takes to fade.
const FLASH_FADE := 2.5
## World units from the gate's ring to the first ship, and between ships, down the line; the line
## runs from the ring (the gate's own position: the view hangs the hub on the body's origin)
## straight away from the sun along the gate's axis (the ring's normal), so every ship points at
## the hub and a merge flies through the ring's centre: the first slot clears the ring as seen
## from the console's resting tilt, the gap leaves room for a ship's wake.
const SHIP_FIRST := 6.0
const SHIP_GAP := 4.0
## Seconds a ship takes to ease most of the way to its place, to warp, to drop out.
const SHIP_EASE := 0.5
const WARP_SECONDS := 1.4
const DROP_SECONDS := 1.8
## How far past the gate toward the sun a warping ship flies before it is gone; how far sideways
## and how far down a dropped one falls.
const WARP_REACH := 10.0
const DROP_REACH := 4.0
const DROP_FALL := 1.5
## Seconds the gate's pulse on a warp, and its sputter on a drop-out, take to fade.
const PULSE_FADE := 0.9
const SPUTTER_FADE := 1.2


## A queued pull request waiting at its gate.
class Ship:
	var number: int
	var title := ""
	var state := ""
	var word := ""
	var task := ""
	var evaluation := ""
	var age_s := -1
	## The feed's whole entry (the card's and the hover box's facts).
	var entry := {}
	## Its place in line (0 the head), where that place is, and where the ship is now, all in the
	## gate's own orbit (the view maps them into the tree).
	var slot := 0
	var home := Vector3.ZERO
	var at := Vector3.ZERO
	var born: float
	var flash := 1.0
	## "" while queued; once gone, "warp" (merged), "drop" (removed) or "fade" (fate unknown), how
	## far along the leaving is (0..1) and where it started; what the feed said of the pull request.
	var fate := ""
	var progress := 0.0
	var from := Vector3.ZERO
	var pr_state := ""
	var merged_at := ""
	## How fast the ship moved over the last tick (world units a second): 0 at rest in its slot,
	## up as it eases forward or leaves (the view's engines and wake).
	var speed := 0.0

	func _init(p_number: int, time: float) -> void:
		number = p_number
		born = time

	## How visible the ship is: whole while queued or warping, fading as it drops or fades.
	func alpha() -> float:
		return 1.0 if fate == "" or fate == "warp" else 1.0 - progress

	func gone() -> bool:
		return fate != "" and progress >= 1.0


class Body:
	var id: String
	var label: String
	var _orbit := Vector3.ZERO
	var position: Vector3:
		get:
			return TreeLayout.at("queue", id, _orbit)
		set(value):
			_orbit = value
	var flash := 1.0
	## Whether the gate has taken its slot (from then on it eases to a new one, its line with it).
	var placed := false
	var head := 0
	var count := 0
	var born: float
	## The ships by pull request number, and the numbers still in line, in queue order.
	var ships := {}
	var line: Array[int] = []
	## The gate's pulse (1 on a warp, fading), its sputter (1 on a drop-out, fading) and how many
	## ships warped and dropped this session.
	var pulse := 0.0
	var sputter := 0.0
	var warped := 0
	var dropped := 0

	func _init(p_id: String, p_label: String, time: float) -> void:
		id = p_id
		label = p_label
		born = time

	## The way the line runs: away from the sun, level.
	func outward() -> Vector3:
		return QueueBodies.outward_of(_orbit)

	## Where the index-th ship of the line waits, in the gate's own orbit.
	func slot_at(index: int) -> Vector3:
		return QueueBodies.ship_slot(_orbit, outward(), index)


var bodies := {}
var order: Array[String] = []
## The radius of the system's outer edge now (the world's, widening with the workers' ring).
var band := Bodies.GATE_RING


## The slot of the index-th of `count` queues: on the gates' ring in the workers' plane, QUEUE_STEP
## outside the system's edge of `radius` (the caches hang above the system, not here).
static func slot(index: int, count: int, radius: float = Bodies.GATE_RING) -> Vector3:
	return Bodies.ring_slot(index, maxi(count, 1), radius + QUEUE_STEP)


## The direction away from the sun at `gate`, level.
static func outward_of(gate: Vector3) -> Vector3:
	var level := Vector3(gate.x, 0.0, gate.z)
	return level.normalized() if level.length() > 0.001 else Vector3.BACK


## The gate's ring, where the line starts and a warp passes: the gate's own position (the view
## hangs the hub, the portal and the glow on the body's origin, WarpGate.RING_AT).
static func ring_of(gate: Vector3) -> Vector3:
	return gate


## Where the index-th ship in line waits: SHIP_FIRST beyond the ring along the gate's axis,
## SHIP_GAP between ships.
static func ship_slot(gate: Vector3, outward: Vector3, index: int) -> Vector3:
	return ring_of(gate) + outward * (SHIP_FIRST + index * SHIP_GAP)


## A ship's id: the queue's repository and the pull request's number.
static func ship_id(repo: String, number: int) -> String:
	return "%s#%d" % [repo, number]


static func repo_of(id: String) -> String:
	var mark := id.rfind("#")
	return id.substr(0, mark) if mark > 0 else ""


static func number_of(id: String) -> int:
	var mark := id.rfind("#")
	return int(id.substr(mark + 1)) if mark > 0 else 0


## Where a leaving ship is `progress` of the way through its fate, from `from`: a warp flies
## through the ring and on toward the sun, faster as it goes; a drop slides out sideways and sinks;
## a fade stays put.
static func fate_position(from: Vector3, gate: Vector3, outward: Vector3, fate: String, progress: float) -> Vector3:
	match fate:
		"warp":
			return from.lerp(ring_of(gate) - outward * WARP_REACH, progress * progress)
		"drop":
			var side := outward.cross(Vector3.UP).normalized()
			var eased := 1.0 - (1.0 - progress) * (1.0 - progress)
			return from + side * DROP_REACH * eased + Vector3.DOWN * DROP_FALL * progress
	return from


## The feed's queues: a body per queue (made on first sight, flashing), kept in label order; one
## whose queue left the feed leaves the world. A head or depth change flashes the body. Then the
## ships of each queue, see _place_ships.
func place(queues: Array, time: float) -> void:
	var seen := {}
	for queue in queues:
		var id: String = queue.repo
		if id == "":
			continue
		var label: String = queue.label if queue.label else id
		var body: Body = bodies.get(id)
		if body == null:
			body = Body.new(id, label, time)
			bodies[id] = body
		var head := int(queue.entries[0].get("number", 0)) if not queue.entries.is_empty() else 0
		if head != body.head or queue.entries.size() != body.count:
			body.flash = 1.0
		body.head = head
		body.count = queue.entries.size()
		body.label = label
		seen[id] = true
	for id in bodies.keys():
		if not seen.has(id):
			bodies.erase(id)
	var ids: Array[String] = []
	for id in bodies:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return bodies[a].label.naturalnocasecmp_to(bodies[b].label) < 0)
	order = ids
	for index in order.size():
		var body: Body = bodies[order[index]]
		if not body.placed:
			body.placed = true
			body.position = slot(index, order.size(), band)
	for queue in queues:
		var body: Body = bodies.get(queue.repo)
		if body:
			_place_ships(body, queue, time)


## The queue's entries as ships in line (a new one comes from one place further down and eases
## in; a changed state or place flashes it); a ship whose entry left gets its fate from the feed's
## `left` word on the pull request: merged warps (the gate pulses), closed or open drops out, no
## word fades. A number queued again is a new ship.
func _place_ships(body: Body, queue: Fleet.Queue, time: float) -> void:
	var line: Array[int] = []
	var seen := {}
	for index in queue.entries.size():
		var entry: Dictionary = queue.entries[index]
		var number := int(entry.get("number", 0))
		if number <= 0 or seen.has(number):
			continue
		var ship: Ship = body.ships.get(number)
		if ship == null or ship.fate != "":
			ship = Ship.new(number, time)
			ship.at = body.slot_at(index + 1)
			body.ships[number] = ship
		var state := str(entry.get("state", ""))
		if state != ship.state or index != ship.slot:
			ship.flash = 1.0
		ship.state = state
		ship.word = str(entry.get("word", ""))
		ship.title = str(entry.get("title", ""))
		ship.task = str(entry.get("task", ""))
		ship.evaluation = str(entry.get("evaluation", ""))
		ship.age_s = int(entry.get("age_s", -1))
		ship.entry = entry
		ship.slot = index
		ship.home = body.slot_at(index)
		seen[number] = true
		line.append(number)
	body.line = line
	var left := {}
	for gone in queue.left:
		left[int(gone.get("number", 0))] = gone
	for number in body.ships.keys():
		var ship: Ship = body.ships[number]
		if seen.has(number) or ship.fate != "":
			continue
		var gone: Dictionary = left.get(number, {})
		var merged: bool = gone.get("merged", false) is bool and gone.get("merged", false)
		var pr_state := str(gone.get("pr_state", "unknown")) if not gone.is_empty() else "unknown"
		ship.fate = "warp" if merged else ("drop" if pr_state in ["closed", "open"] else "fade")
		ship.pr_state = "merged" if merged else pr_state
		ship.merged_at = str(gone.get("merged_at", ""))
		ship.from = ship.at
		ship.progress = 0.0
		if ship.fate == "warp":
			body.pulse = 1.0
			body.warped += 1
		elif ship.fate == "drop":
			body.sputter = 1.0
			body.dropped += 1


## The flashes and the gate's pulse fade; a queued ship eases to its place, a leaving one goes
## its way and is gone at the end of it.
func tick(delta: float) -> void:
	for index in order.size():
		var gate: Body = bodies[order[index]]
		var moved: Vector3 = Spacing.glide(gate._orbit, slot(index, order.size(), band), delta) - gate._orbit
		gate._orbit += moved
		for ship in gate.ships.values():
			ship.home += moved
			ship.at += moved
			ship.from += moved
	for body in bodies.values():
		body.flash = maxf(0.0, body.flash - delta / FLASH_FADE)
		body.pulse = maxf(0.0, body.pulse - delta / PULSE_FADE)
		body.sputter = maxf(0.0, body.sputter - delta / SPUTTER_FADE)
		var outward: Vector3 = body.outward()
		for number in body.ships.keys():
			var ship: Ship = body.ships[number]
			ship.flash = maxf(0.0, ship.flash - delta / FLASH_FADE)
			var before := ship.at
			if ship.fate == "":
				ship.at = ship.at.lerp(ship.home, 1.0 - exp(-Calm.jump(delta) / SHIP_EASE))
			else:
				ship.progress = minf(1.0, ship.progress + Calm.jump(delta) / (WARP_SECONDS if ship.fate == "warp" else DROP_SECONDS))
				ship.at = fate_position(ship.from, body._orbit, outward, ship.fate, ship.progress)
			ship.speed = 0.0 if Calm.on else ship.at.distance_to(before) / maxf(delta, 1e-6)  # a still screen: a ship is in its place at once
			if ship.gone():
				body.ships.erase(number)


func ordered() -> Array:
	var result := []
	for id in order:
		result.append(bodies[id])
	return result


func has(id: String) -> bool:
	return bodies.has(id)


func position_of(id: String) -> Vector3:
	return bodies[id].position


## Every ship now: gate by gate in label order, the ships in line order, the leaving ones after;
## [{id, body, ship}].
func ships() -> Array:
	var result := []
	for id in order:
		var body: Body = bodies[id]
		var done := {}
		for number in body.line:
			if body.ships.has(number):
				result.append({"id": ship_id(id, number), "body": body, "ship": body.ships[number]})
				done[number] = true
		for number in body.ships:
			if not done.has(number):
				result.append({"id": ship_id(id, number), "body": body, "ship": body.ships[number]})
	return result


## The ship by its id ({} for none): {id, body, ship}.
func ship_of(id: String) -> Dictionary:
	var body: Body = bodies.get(repo_of(id))
	if body == null:
		return {}
	var ship: Ship = body.ships.get(number_of(id))
	return {"id": id, "body": body, "ship": ship} if ship else {}


## Where the ship is now, in its gate's own orbit; null for none.
func ship_at(id: String) -> Variant:
	var found := ship_of(id)
	return found["ship"].at if not found.is_empty() else null

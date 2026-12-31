# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetMoons
extends RefCounted
## The hosts of the Slurm fleet as moons: one ring per pool between the evaluation orbits and the
## worker ring, a moon per host sized by its CPUs, lit while it builds and dim while it idles, its
## phase the share of its allocated CPUs (or the disk the feed reports), dark when drained and
## cracked when down, a mote circling it per running job. A host whose partition has dispatching
## workers (the feed's topology, or a worker named for the pool) leaves its pool ring and orbits
## one of them as its satellite, moving over in REPARENT seconds: several workers of one
## partition share its hosts evenly, a host keeping its worker by the number at the end of its
## name (host 7 of two workers orbits the second, as does host 9; a host without a number takes
## its turn in name order), so the families hold still as the fleet scales; without a worker the
## host keeps the pool ring. A crowd shares its ring in shells
## (shells()), shrinking when its room runs out, and past LABEL_ALL moons only the busy, hovered
## and selected ones carry their names. Each moon's activity ring says what the host does
## (activity_shares()). Pure simulation, no nodes.

const RING_BASE := 26.0
const RING_GAP := 3.2
const RING_TILT := 0.16
const RING_SPIN := 0.03
const SETTLE := 2.5
const LIGHT_EASE := 1.8
const IDLE_LIT := 0.22
const FADE := 3.0
## A moon's size: SIZE for a host of InstanceSize.NORMAL vcpus (and for one the feed does not
## size), times InstanceSize.factor of its machine's. A layout is made for moons of SIZE_ROOM
## at most: larger ones take more room (girth_of).
const SIZE := 0.98
const SIZE_ROOM := 1.15
const MAX_MOTES := 8
const MOTE_RATE := 1.4
const POOL_COLORS := {"arm": Color("c8a2ff"), "x86": Color("7fe7ff")}
const SPARE_COLORS := [Color("ffd27f"), Color("7fffb5"), Color("ff9ad5"), Color("b5b5ff")]
const UNKNOWN_COLOR := Color("9aa0b4")
## The orbit around a dispatching worker: its radius (growing with the moons on it), spin, tilt,
## and the seconds a moon takes to move between its pool ring and it.
## A worker's orbit: wide at the base, wider per moon on it, and never more than LOCAL_ROOM of the
## distance to the nearest other worker, so a twelve-node ring stays clear of its neighbours.
const LOCAL_BASE := 9.5
const LOCAL_GAP := 0.45
const LOCAL_ROOM := 0.4
const LOCAL_SPIN := 0.22
const LOCAL_TILT := 0.42
const REPARENT := 4.0
## A crowd shares its ring in shells: SPACING world units along a shell per moon (at scale 1), the
## shells SHELL_GAP apart, each turned a little against the last; both clear the largest moon's
## activity ring (SIZE_ROOM * ACTIVITY_REACH * 2 = 4.6 across; times its girth for larger moons). A crowd whose shells outgrow their
## room shrinks its moons, by SCALE_STEP at a time, never below SCALE_MIN (then the shells
## overflow). The pool rings at the centre may reach pool_limit(): POOL_MARGIN inside the worker
## ring (`worker_ring`, the world's, set by the owner).
const SPACING := 4.6
const SHELL_GAP := 4.2
const SHELL_TURN := 0.37
const SCALE_MIN := 0.45
const SCALE_STEP := 0.08
const POOL_MARGIN := 6.0
## Past this many moons on one ring or orbit the names show only for busy, hovered and selected
## moons (the rest are read by hovering).
const LABEL_ALL := 16
## The step of the moons' reach in the camera's fit key (fit_key): a family that grows its shells
## inside one count band still refits once its reach crosses a step.
const EXTENT_STEP := 6.0
const BUSY_LIT := 0.6
## What a host does, as its activity ring's arcs: one colour per state, in this order (the ring
## runs clockwise from the top), each arc the host's share in that state (ACTIVITY_COLORS: the
## ring's and the legend's colours, mirrored in the ring shader).
const ACTIVITY_ORDER: Array[String] = ["building", "running", "fetching", "copying", "uploading", "waiting", "idle", "drain", "down", "failed"]
## Draining is yellow-green and hatched (HATCH dashes round a full ring), far from fetching's orange in
## hue and in pattern: the two were near twins as amber and orange, more so under the scene's
## exposure. The ring shader and the band draw the same hatch.
const DRAIN_COLOR := Color("d8f020")
const HATCH := 40
const ACTIVITY_COLORS := {
	"building": Color("3c96ff"), "running": Color("32f078"), "fetching": Color("ffa03c"), "copying": Color("c050ff"),
	"uploading": Color("ff8cdc"), "waiting": Color("8a94c8"), "idle": Color("3e4663"), "drain": DRAIN_COLOR,
	"down": Color("ff3250"), "failed": Color("ff3250"),
}
const ACTIVITY_WORDS := {
	"building": "building", "running": "running (nothing reported)", "fetching": "fetching / substituting", "copying": "copying in",
	"uploading": "uploading", "waiting": "waiting for an output", "idle": "idle", "drain": "draining", "down": "down", "failed": "failed",
}


class Moon:
	var name := ""
	var pool := ""
	var ring := 0
	var angle := 0.0
	var target := 0.0
	var size := SIZE
	var state := "other"
	var lit := 0.0
	var target_lit := IDLE_LIT
	var phase := 0.0
	var dark := false
	var cracked := false
	var flash := 0.0
	var alpha := 0.0
	var gone := false
	var jobs := 0
	## Substituted paths that streaked into the host's store this session.
	var landed := 0
	## The host's shares by state (ACTIVITY_ORDER), summing to 1; and the shares packed for the
	## ring shader as its row of bytes (packed_of; empty means not packed yet).
	var shares := PackedFloat32Array()
	var packed := PackedByteArray()
	## The moons in its pool, and the moons sharing its ring or orbit now (crowd_of).
	var pool_crowd := 1
	var crowd := 1
	## The moon's crowd scale (1 alone, less in a crowd), eased toward the layout's.
	var scale := 1.0
	var target_scale := 1.0
	## The shell of its pool ring, its slot there, the moons in that shell, the shell's radius and
	## the pool's crowd scale (observe); and the same for where it is now: its pool shell, or its
	## worker's orbit shell while it orbits one (update).
	var pool_shell := 0
	var pool_slot := 0
	var pool_count := 1
	var pool_radius := RING_BASE
	var pool_scale := 1.0
	var shell := 0
	var shell_slot := 0
	var shell_count := 1
	var radius := RING_BASE
	## Where the moon is on its way to those: its turn along its worker's shell, that shell's
	## radius and its pool ring's radius, each eased (Spacing), so a host joining or leaving a
	## family moves its siblings over instead of jumping them.
	var eased_turn := 0.0
	var eased_radius := RING_BASE
	var eased_pool := RING_BASE
	var settled := false
	var _orbit := Vector3.ZERO
	## Where the moon is: on its ring or its worker's orbit, or gliding to its row of the tree view.
	var position: Vector3:
		get:
			return TreeLayout.at("moon", name, _orbit)
		set(value):
			_orbit = value
	var host: Fleet.Host
	var born := 0.0
	## The worker the moon orbits ("" on the pool ring), its place among that worker's moons, and
	## how far over it has moved (0 = the pool ring, 1 = the worker's orbit); the worker's last position.
	var parent := ""
	var slot := 0
	var siblings := 1
	var blend := 0.0
	var anchor := Vector3.ZERO
	## The distance from the moon's worker to the nearest other worker (INF when there is none).
	var room := INF


var moons := {}
## The radius of the workers' ring (World.worker_ring): the pool rings stay inside it.
var worker_ring := World.WORKER_RING
## Label (a partition, or a pool) -> the ids of the workers that dispatch into it, in name order;
## worker id -> its position.
var parents := {}
var anchors := {}
## Worker id -> how much wider than its own size its body is (World.worker_swell): its moons'
## orbit stands that much farther out.
var swells := {}
var pools: Array[String] = []
## girth_of the whole fleet's moons: what the workers' pitch and the moons' own reach widen by.
var girth := 1.0
## Per pool (by ring index): its shells, see shells().
var pool_shells: Array[Dictionary] = []
var selected := ""
## rings(), kept between observe and update calls (it is asked for more than once a frame).
var _rings: Array[Dictionary] = []
var _rings_stale := true
## The moon under the pointer ("" when none): its name shows in a crowd.
var hovered := ""
var time := 0.0
## The alpha the moons settle at: 1 while the feed is live, less while its snapshot is stale.
var dim := 1.0


## Short pool label of an architecture: aarch64 -> arm, x86_64 -> x86, anything else as given.
static func pool_label(arch: String) -> String:
	if arch.begins_with("aarch64") or arch.begins_with("arm"):
		return "arm"
	if arch.begins_with("x86") or arch.begins_with("amd64"):
		return "x86"
	return arch


static func pool_color(pool: String, index: int) -> Color:
	if POOL_COLORS.has(pool):
		return POOL_COLORS[pool]
	if pool.is_empty():
		return UNKNOWN_COLOR
	return SPARE_COLORS[maxi(index, 0) % SPARE_COLORS.size()]


## A moon's size for a host of `cpus_total` vcpus (0: not known).
static func size_for(cpus_total: int) -> float:
	return SIZE * InstanceSize.factor(cpus_total)


## A host's moon's size: by the vcpus of the machine the feed says it runs on, else by the
## cpus the host itself reports.
static func size_of(fleet: Fleet, host: Fleet.Host) -> float:
	var type := fleet.machine_types.host_type(fleet, host)
	var vcpus := InstanceSize.vcpus_of(type, int(fleet.machine_types.spec(type)["vcpu"])) if type else 0
	return size_for(vcpus if vcpus > 0 else host.cpus_total)


## How many times the room of a layout's moon the largest of `sizes` needs (1 up to SIZE_ROOM):
## what a ring's spacing and its shells' gap are widened by, so large moons' rings keep clear.
static func girth_of(sizes: Array) -> float:
	var largest := 0.0
	for size in sizes:
		largest = maxf(largest, float(size))
	return maxf(largest / SIZE_ROOM, 1.0)


static func ring_radius(ring: int) -> float:
	return RING_BASE + RING_GAP * ring


## How far out the pool rings' shells may reach: inside the workers' ring by POOL_MARGIN.
func pool_limit() -> float:
	return worker_ring - POOL_MARGIN


## The room a worker has on a ring of `ring` radius shared by `workers`: the chord to its
## neighbour (INF alone), the measure its family's orbit is capped by (LOCAL_ROOM of it).
static func room_of(ring: float, workers: int) -> float:
	if workers < 2:
		return INF
	return 2.0 * ring * sin(PI / workers)


## The farthest a family's single-shell orbit reaches on a ring of `ring` radius shared by
## `workers`, with `count` moons: the cap by the room, else the orbit's own width.
static func family_reach(ring: float, workers: int, count: int) -> float:
	return local_radius(count, room_of(ring, workers))


## The shells of `count` moons from radius `base` outward: {scale, radii, counts}. One shell at
## `base` while it holds them all at scale 1; else more shells SHELL_GAP * scale apart, the scale
## cut by SCALE_STEP until the outer shell stays inside `limit` (or SCALE_MIN is reached: then the
## shells overflow it). Slots are filled inner shell first.
static func shells(count: int, base: float, limit: float = INF, girth: float = 1.0) -> Dictionary:
	var scale := 1.0
	while true:
		var radii: Array[float] = []
		var counts := PackedInt32Array()
		var left := count
		var radius := base
		while left > 0:
			var room := maxi(1, floori(TAU * radius / (SPACING * scale * girth)))
			var here := mini(room, left)
			radii.append(radius)
			counts.append(here)
			left -= here
			radius += SHELL_GAP * scale * girth
		var outer := radii[radii.size() - 1] if radii.size() > 0 else base
		if radii.size() <= 1 or outer <= limit or scale <= SCALE_MIN + 1e-6:
			return {"scale": scale, "radii": radii, "counts": counts}
		scale = maxf(scale - SCALE_STEP, SCALE_MIN)
	return {}


## The outer shell's radius of a layout (its base with no moon).
static func outer_radius(layout: Dictionary, base: float) -> float:
	var radii: Array = layout["radii"]
	return radii[radii.size() - 1] if radii.size() > 0 else base


## The shell and the slot of the `index`th moon of a layout: [shell, slot, moons in that shell].
static func shell_of(layout: Dictionary, index: int) -> Array:
	var counts: PackedInt32Array = layout["counts"]
	var at := index
	for shell in counts.size():
		if at < counts[shell]:
			return [shell, at, counts[shell]]
		at -= counts[shell]
	return [0, 0, 1]


## A worker's orbit shells for `count` moons with `room` to the nearest other worker: one shell
## at local_radius while it holds them all, else shells from LOCAL_BASE (inside the room's share).
static func local_shells(count: int, room: float = INF, girth: float = 1.0, swell: float = 0.0) -> Dictionary:
	var limit := room * LOCAL_ROOM
	var single := shells(count, local_radius(count, room, girth, swell), INF, girth)
	if single["radii"].size() <= 1:
		return single
	return shells(count, minf(LOCAL_BASE + swell, limit), limit, girth)


## Lit fraction of a host: the disk the feed reports when it does, else its allocated CPUs.
static func phase_of(host: Fleet.Host) -> float:
	if host.disk_pct >= 0:
		return clampf(host.disk_pct / 100.0, 0.0, 1.0)
	if host.cpus_total <= 0:
		return 0.0
	return clampf(float(host.cpus_alloc) / host.cpus_total, 0.0, 1.0)


## Takes a fleet snapshot: new hosts get a moon, known ones their state, missing ones fade out.
func observe(fleet: Fleet, now: float) -> void:
	var seen := {}
	var by_pool := {}
	for host in fleet.hosts:
		var pool := pool_label(host.arch)
		if not by_pool.has(pool):
			by_pool[pool] = []
		by_pool[pool].append(host)
		seen[host.name] = true
	var ordered: Array[String] = []
	for pool in pools:
		if by_pool.has(pool):
			ordered.append(pool)
	var fresh: Array[String] = []
	for pool in by_pool.keys():
		if pool not in ordered:
			fresh.append(pool)
	fresh.sort_custom(func(a: String, b: String) -> bool: return b.is_empty() if a.is_empty() != b.is_empty() else a < b)
	ordered.append_array(fresh)
	pools = ordered
	pool_shells = []
	var sizes := {}
	for host in fleet.hosts:
		sizes[host.name] = size_of(fleet, host)
	girth = girth_of(sizes.values())
	var base := RING_BASE
	for ring in pools.size():
		var hosts: Array = by_pool[pools[ring]]
		hosts.sort_custom(func(a: Fleet.Host, b: Fleet.Host) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
		var wide := girth_of(hosts.map(func(host: Fleet.Host) -> float: return sizes[host.name]))
		base += RING_GAP * (wide - 1.0)
		var layout := shells(hosts.size(), base, pool_limit(), wide)
		layout["base"] = base
		pool_shells.append(layout)
		base = outer_radius(layout, base) + RING_GAP * wide
		for index in hosts.size():
			var host: Fleet.Host = hosts[index]
			var moon: Moon = moons.get(host.name)
			var placed := shell_of(layout, index)
			var target: float = placed[1] * TAU / placed[2] + ring * 0.7 + placed[0] * SHELL_TURN
			if moon == null:
				moon = Moon.new()
				moon.name = host.name
				moon.born = now
				moon.angle = target
				moon.flash = 1.0
				moons[host.name] = moon
			moon.host = host
			moon.pool = pools[ring]
			moon.ring = ring
			moon.target = target
			moon.pool_shell = placed[0]
			moon.pool_slot = placed[1]
			moon.pool_count = placed[2]
			moon.pool_radius = layout["radii"][placed[0]]
			moon.pool_scale = layout["scale"]
			moon.pool_crowd = hosts.size()
			if moon.parent.is_empty():
				moon.crowd = moon.pool_crowd
			moon.size = sizes[host.name]
			moon.state = host.state
			var jobs := fleet.jobs_on(host)
			moon.jobs = jobs.size()
			var shares := activity_shares(host, jobs)
			if shares != moon.shares:
				moon.shares = shares
				moon.packed = PackedByteArray()
			var building := host.building_kind == "live" and not host.building.is_empty()
			moon.target_lit = 1.0 if building or moon.jobs > 0 else IDLE_LIT
			if moon.gone:
				moon.gone = false
				moon.flash = 1.0
			moon.phase = phase_of(host)
			moon.dark = host.state == "drain"
			moon.cracked = host.state == "down"
	for name in moons:
		if not seen.has(name):
			moons[name].gone = true
	if selected and not moons.has(selected):
		selected = ""
	_rings_stale = true


## Takes the dispatchers by label (Topology.parents): the worker ids per label, as a list or one.
func set_parents(by_partition: Dictionary) -> void:
	parents = {}
	for label in by_partition:
		var value: Variant = by_partition[label]
		var ids: Array[String] = []
		if value is Array:
			for id in value:
				if str(id):
					ids.append(str(id))
		elif str(value):
			ids.append(str(value))
		if not ids.is_empty():
			parents[str(label)] = ids


## The label a moon's dispatchers are looked up by: its host's partition, else its pool.
static func label_of(moon: Moon) -> String:
	return moon.host.partition if moon.host and moon.host.partition else moon.pool


## The workers that dispatch into a moon's partition (else its pool), in name order; empty
## without one.
func dispatchers_of(moon: Moon) -> Array:
	var partition: String = moon.host.partition if moon.host else ""
	var ids: Array = parents.get(partition, []) if partition else []
	if ids.is_empty():
		ids = parents.get(moon.pool, [])
	return ids


## The workers a moon may orbit now: its dispatchers the view has a body for (anchored).
func candidates_of(moon: Moon) -> Array:
	return dispatchers_of(moon).filter(func(id: String) -> bool: return anchors.has(id))


## The worker a moon's facts name: the one it orbits, else the first of its dispatchers ("" without any).
func dispatcher_of(moon: Moon) -> String:
	if moon.parent:
		return moon.parent
	var ids := dispatchers_of(moon)
	return str(ids[0]) if not ids.is_empty() else ""


## The number at the end of a host's name (`x86-7` -> 7), -1 without one.
static func ordinal_of(name: String) -> int:
	var start := name.length()
	while start > 0 and name.unicode_at(start - 1) >= 48 and name.unicode_at(start - 1) <= 57:
		start -= 1
	return name.substr(start).to_int() if start < name.length() else -1


## The distinct workers the moons' labels dispatch to.
func parent_count() -> int:
	var seen := {}
	for label in parents:
		for id in parents[label]:
			seen[id] = true
	return seen.size()


## What the camera's auto-fit is keyed on (Main): the moon count's band, the labels with
## dispatchers and the distinct workers they orbit, and the moons' reach in EXTENT_STEP units.
func fit_key() -> Array:
	return [count_band(moons.size()), parents.size(), parent_count(), roundi(extent() / EXTENT_STEP)]


## The largest family (moons on one worker) now, 0 without any.
func biggest_family() -> int:
	var biggest := 0
	for moon in moons.values():
		if moon.parent and not moon.gone:
			biggest = maxi(biggest, moon.siblings)
	return biggest


## How far the moons would reach with the workers on a ring of `ring` radius shared by
## `workers` (the ring the world eases to, before the workers have moved): the biggest family's
## orbit beyond the ring, else the pool rings (extent()).
func extent_at(ring: float, workers: int, reach: float = 1.5) -> float:
	var family := biggest_family()
	if family <= 0:
		return extent(reach)
	return maxf(extent(reach), ring + family_reach(ring, workers, family) + reach * girth)


## A frame: the moons settle on their rings or move over to their workers (`p_anchors`: worker id
## -> position; a label's workers share its moons by their numbers), the lights ease, the gone
## ones fade.
func update(dt: float, p_anchors: Dictionary = {}, p_swells: Dictionary = {}) -> void:
	time += dt
	anchors = p_anchors
	swells = p_swells
	var families := {}
	var unnumbered := {}
	for moon in ordered():
		moon.parent = ""
		var candidates := candidates_of(moon)
		if candidates.is_empty():
			continue
		var ordinal := ordinal_of(moon.name)
		if ordinal < 0:
			var label := label_of(moon)
			ordinal = int(unnumbered.get(label, 0))
			unnumbered[label] = ordinal + 1
		moon.parent = str(candidates[ordinal % candidates.size()])
		if not families.has(moon.parent):
			families[moon.parent] = []
		families[moon.parent].append(moon)
	for parent in families:
		var family: Array = families[parent]
		var layout := local_shells(family.size(), nearest_other(anchors, parent), girth_of(family.map(func(moon: Moon) -> float: return moon.size)), float(swells.get(parent, 0.0)))
		for index in family.size():
			var moon: Moon = family[index]
			var placed := shell_of(layout, index)
			moon.slot = index
			moon.siblings = family.size()
			moon.crowd = family.size()
			moon.shell = placed[0]
			moon.shell_slot = placed[1]
			moon.shell_count = placed[2]
			moon.radius = layout["radii"][placed[0]]
			moon.target_scale = layout["scale"]
	for name in moons.keys():
		var moon: Moon = moons[name]
		if moon.parent.is_empty():
			moon.shell = moon.pool_shell
			moon.shell_slot = moon.pool_slot
			moon.shell_count = moon.pool_count
			moon.radius = moon.pool_radius
			moon.target_scale = moon.pool_scale
			moon.crowd = moon.pool_crowd
		moon.angle = Spacing.turn(moon.angle, moon.target, dt)
		moon.scale = Spacing.step(moon.scale, moon.target_scale, dt)
		var turn := local_turn(moon.shell_slot, moon.shell_count, moon.shell)
		if not moon.settled or moon.blend <= 0.0:
			moon.eased_turn = turn
			moon.eased_radius = moon.radius
		if not moon.settled:
			moon.eased_pool = moon.pool_radius
			moon.settled = true
		moon.eased_turn = Spacing.turn(moon.eased_turn, turn, dt)
		moon.eased_radius = Spacing.step(moon.eased_radius, moon.radius, dt)
		moon.eased_pool = Spacing.step(moon.eased_pool, moon.pool_radius, dt)
		moon.lit = lerpf(moon.lit, moon.target_lit, minf(dt / LIGHT_EASE, 1.0))
		moon.flash *= pow(0.1, dt)
		moon.alpha = move_toward(moon.alpha, 0.0 if moon.gone else dim, dt / FADE)
		if moon.gone and moon.alpha <= 0.0:
			moons.erase(name)
			if selected == name:
				selected = ""
			continue
		if moon.parent:
			moon.anchor = anchors[moon.parent]
			moon.room = nearest_other(anchors, moon.parent)
		moon.blend = move_toward(moon.blend, 1.0 if moon.parent else 0.0, dt / REPARENT)
		var on_ring := place_on(moon.eased_pool, moon.ring, moon.angle, time)
		if moon.blend <= 0.0:
			moon.position = on_ring
		else:
			moon.position = on_ring.lerp(place_turned(moon.anchor, moon.eased_radius, moon.eased_turn, time), smoothstep(0.0, 1.0, moon.blend))
	_rings_stale = true


## How far the worker `parent` is from the nearest other worker in `anchors` (INF when alone).
static func nearest_other(anchors: Dictionary, parent: String) -> float:
	var nearest := INF
	var at: Vector3 = anchors[parent]
	for other in anchors:
		if other != parent:
			nearest = minf(nearest, at.distance_to(anchors[other]))
	return nearest


## Position of a moon on its ring: the inner ring spins fastest, every ring tilts a little more.
static func place(ring: int, angle: float, at: float) -> Vector3:
	return place_on(ring_radius(ring), ring, angle, at)


## Position of a moon on a pool ring's shell of this radius.
static func place_on(radius: float, ring: int, angle: float, at: float) -> Vector3:
	var spin := angle + Calm.beat(at) * RING_SPIN / (1.0 + 0.5 * ring)
	var tilt := RING_TILT * (ring + 1)
	return Vector3(cos(spin) * radius, sin(spin) * radius * sin(tilt), sin(spin) * radius * cos(tilt))


## Position of a moon on its worker's orbit shell of this radius: `count` moons share the shell
## evenly, spinning together, every shell turned SHELL_TURN against the last.
static func place_local(centre: Vector3, radius: float, slot: int, count: int, at: float, shell: int = 0) -> Vector3:
	return place_turned(centre, radius, local_turn(slot, count, shell), at)


## A slot's turn along its shell (before the shell's spin).
static func local_turn(slot: int, count: int, shell: int = 0) -> float:
	return slot * TAU / maxi(count, 1) + shell * SHELL_TURN


## Position on a worker's orbit shell at `turn` along it, spinning with the time `at`.
static func place_turned(centre: Vector3, radius: float, turn: float, at: float) -> Vector3:
	var a := turn + Calm.beat(at) * LOCAL_SPIN
	return centre + Vector3(cos(a) * radius, sin(a) * radius * sin(LOCAL_TILT), sin(a) * radius * cos(LOCAL_TILT))


## The radius of a worker's orbit with `count` moons: LOCAL_BASE plus LOCAL_GAP per moon, capped at
## LOCAL_ROOM of the distance to the nearest other worker.
static func local_radius(count: int, room: float = INF, girth: float = 1.0, swell: float = 0.0) -> float:
	return minf(LOCAL_BASE + swell + LOCAL_GAP * count * girth, room * LOCAL_ROOM)


## The rings to draw: one per pool at the centre (fading as its moons leave for their workers) and
## one per worker with moons (growing in as they arrive): [{centre, radius, tilt, color, alpha}].
func rings() -> Array[Dictionary]:
	if not _rings_stale:
		return _rings
	_rings_stale = false
	var result: Array[Dictionary] = []
	var families := {}
	for ring in pools.size():
		var pool: String = pools[ring]
		var count := 0
		var away := 0.0
		for moon in moons.values():
			if moon.pool != pool or moon.gone:
				continue
			count += 1
			away += moon.blend
			if moon.parent:
				var key := "%s/%d" % [moon.parent, moon.shell]
				if not families.has(key):
					families[key] = {"centre": moon.anchor, "radius": moon.radius, "tilt": LOCAL_TILT, "color": pool_color(pool, ring), "alpha": 0.0, "count": 0}
				families[key]["alpha"] += moon.blend
				families[key]["count"] += 1
		var alpha := 1.0 - away / count if count > 0 else 1.0
		var radii: Array = pool_shells[ring]["radii"] if ring < pool_shells.size() else []
		if radii.is_empty():
			radii = [ring_radius(ring)]
		for radius in radii:
			result.append({"centre": Vector3.ZERO, "radius": radius, "tilt": RING_TILT * (ring + 1), "color": pool_color(pool, ring), "alpha": alpha})
	for key in families:
		var family: Dictionary = families[key]
		family["alpha"] = family["alpha"] / maxi(family["count"], 1)
		family.erase("count")
		result.append(family)
	_rings = result
	return result


## Positions of the motes circling a moon, one per running job (MAX_MOTES at most).
static func motes(moon: Moon, at: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var count := mini(moon.jobs, MAX_MOTES)
	for index in count:
		var a := Calm.beat(at) * MOTE_RATE + index * TAU / count + moon.angle
		var r: float = moon.size * moon.scale * 1.7
		result.append(moon.position + Vector3(cos(a) * r, sin(a * 1.3) * r * 0.35, sin(a) * r))
	return result


func color_of(moon: Moon) -> Color:
	return pool_color(moon.pool, pools.find(moon.pool))


## How many moons share the moon's ring or orbit (its family's, else its pool's), as observe and
## update counted them.
func crowd_of(moon: Moon) -> int:
	return moon.crowd


## The band a moon count falls in, for the camera's auto-fit: 0 up to LABEL_ALL moons, then one
## band per doubling (17-32, 33-64, 65-128, ...), so the view refits as the fleet grows or
## shrinks past a doubling and not on every host that comes and goes.
static func count_band(count: int) -> int:
	if count <= LABEL_ALL:
		return 0
	return ceili(log(float(count)) / log(2.0))


## How far the moons reach from the origin by their layout's targets: a pool ring's outer shell,
## or a worker's anchor plus its orbit shell, plus the moon's own reach (`reach` world units).
func extent(reach: float = 1.5) -> float:
	var farthest := 0.0
	reach *= girth
	for layout in pool_shells:
		farthest = maxf(farthest, outer_radius(layout, layout.get("base", RING_BASE)) + reach)
	for moon in moons.values():
		if moon.gone:
			continue
		if moon.parent and anchors.has(moon.parent):
			farthest = maxf(farthest, Vector3(anchors[moon.parent]).length() + moon.radius + reach)
		elif moon.parent.is_empty():
			farthest = maxf(farthest, moon.pool_radius + reach)
	return farthest


## Whether the moon's name shows: always in a small crowd (LABEL_ALL at most), else only while
## it is busy, hovered or selected.
func labelled(moon: Moon) -> bool:
	return crowd_of(moon) <= LABEL_ALL or moon.lit > BUSY_LIT or moon.name == hovered or moon.name == selected


## What a job does, as an arc of its host's ring: building when it builds, else its activity
## (fetching, copying, uploading, waiting, failed), else running.
static func job_category(job: Fleet.Job) -> String:
	if job.building_kind == "live" and not job.building.is_empty():
		return "building"
	match job.activity_kind:
		"fetching", "substituting":
			return "fetching"
		"copying":
			return "copying"
		"uploading":
			return "uploading"
		"waiting":
			return "waiting"
		"error":
			return "failed"
	return "running"


## A host's shares by state, in ACTIVITY_ORDER, summing to 1: a down host is all down; the
## running jobs split the allocated share evenly, each in its category (a host building without
## a job in the feed is building); the rest is idle, or draining on a drained host.
static func activity_shares(host: Fleet.Host, jobs: Array) -> PackedFloat32Array:
	var shares := PackedFloat32Array()
	shares.resize(ACTIVITY_ORDER.size())
	shares.fill(0.0)
	if host.state == "down":
		shares[ACTIVITY_ORDER.find("down")] = 1.0
		return shares
	var busy := 0.0
	if host.cpus_total > 0:
		busy = clampf(float(host.cpus_alloc) / host.cpus_total, 0.0, 1.0)
	var building := host.building_kind == "live" and not host.building.is_empty()
	if jobs.is_empty() and building:
		busy = maxf(busy, 0.5)
	elif not jobs.is_empty() and busy <= 0.0:
		busy = 0.5
	if jobs.is_empty():
		if building:
			shares[ACTIVITY_ORDER.find("building")] = busy
	else:
		for job in jobs:
			var category := job_category(job)
			if category == "running" and building:
				category = "building"
			shares[ACTIVITY_ORDER.find(category)] += busy / jobs.size()
	var rest := maxf(1.0 - busy, 0.0)
	shares[ACTIVITY_ORDER.find("drain" if host.state == "drain" else "idle")] += rest
	return shares


## The ring shader's row of facts for a moon: ROW_BYTES bytes, the ten shares (ACTIVITY_ORDER)
## as bytes, then the flash as a byte, the rest spare; the shader reads the row from the rings'
## facts texture (ActivityBatch), which arrives exact on every renderer.
const ROW_BYTES := 16
const FLASH_BYTE := 10


static func pack_activity(shares: PackedFloat32Array, flash: float) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(ROW_BYTES)
	row.fill(0)
	for index in ACTIVITY_ORDER.size():
		row[index] = roundi(clampf(shares[index] if index < shares.size() else 0.0, 0.0, 1.0) * 255.0)
	row[FLASH_BYTE] = roundi(clampf(flash, 0.0, 1.0) * 255.0)
	return row


## pack_activity for a moon: its shares packed once per change (on the first ask), the flash
## byte written each time.
static func packed_of(moon: Moon) -> PackedByteArray:
	if moon.packed.is_empty():
		moon.packed = pack_activity(moon.shares, 0.0)
	moon.packed[FLASH_BYTE] = roundi(clampf(moon.flash, 0.0, 1.0) * 255.0)
	return moon.packed


## The states a host is in, for a legend or a hover: [{state, word, share, color}] by share,
## the empty ones left out.
static func activity_legend(shares: PackedFloat32Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in ACTIVITY_ORDER.size():
		var share := shares[index] if index < shares.size() else 0.0
		if share > 0.005:
			var state: String = ACTIVITY_ORDER[index]
			result.append({"state": state, "word": ACTIVITY_WORDS[state], "share": share, "color": ACTIVITY_COLORS[state]})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["share"] > b["share"] if not is_equal_approx(a["share"], b["share"]) else ACTIVITY_ORDER.find(a["state"]) < ACTIVITY_ORDER.find(b["state"]))
	return result


## Selects a host by name for the controls; an unknown name clears the selection. Returns the selection.
func select(name: String) -> String:
	selected = name if moons.has(name) else ""
	return selected


func ordered() -> Array:
	var result := moons.values()
	result.sort_custom(func(a: Moon, b: Moon) -> bool: return a.ring < b.ring if a.ring != b.ring else a.name.naturalnocasecmp_to(b.name) < 0)
	return result


func lit_count() -> int:
	return moons.values().filter(func(moon: Moon) -> bool: return moon.target_lit >= 1.0 and not moon.gone).size()

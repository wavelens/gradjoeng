# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name VmMoons
## VMs orbit their worker as moons; an exec job is the lit moon. Logs without `vm.state` get a moon keyed by the exec job.

const ORBIT := World.WORKER_ORBIT_MAX + 1.5
## A moon's body, and the room each moon keeps along its worker's orbit: the orbit widens once
## the moons would sit closer than PITCH (Spacing.ring_of), and never spreads them wider than
## a SLOTS-th of the round.
const BODY := 0.5
const PITCH := 1.6
const SLOTS := 8
## The moons' tilt off the workers' plane and how fast they go round (the same for all of a
## worker's moons: they share one orbit and keep their places on it).
const TILT := 0.25
const SPEED := 0.49
## The room two neighbouring workers keep between their moons' orbits.
const NEIGHBOUR_GAP := 2.0


## The orbit `count` moons of one worker share.
static func orbit_for(count: int) -> float:
	return Spacing.ring_of(count, PITCH, ORBIT)


## The pitch the workers' ring needs so that neighbours' moons never meet: twice the widest
## moon orbit with its bodies, NEIGHBOUR_GAP between (0 without moons).
static func pitch_for(world: World) -> float:
	var counts := {}
	var most := 0
	for moon in world.vms.values():
		counts[moon.worker_id] = counts.get(moon.worker_id, 0) + 1
		most = maxi(most, counts[moon.worker_id])
	return 2.0 * (orbit_for(most) + BODY) + NEIGHBOUR_GAP if most > 0 else 0.0


## Where a worker's moons start their round (a fixed turn per worker, so neighbours differ).
static func turn_of(worker_id: String) -> float:
	return float(absi(hash(worker_id)) % 628) / 100.0


static func vm_changed(world: World, change: Effects.VmChanged) -> void:
	if change.job_id and world.vms.has(change.job_id):
		world.vms.erase(change.job_id)
	if change.state == "stopped" and not world.vms.has(change.vm):
		return
	var moon := _moon(world, change.vm, change.worker_id)
	moon.flash = 1.0
	moon.link = 1.0
	if change.state != "stopped":
		moon.fading = false
	match change.state:
		"warm":
			moon.lit = false
		"running":
			_light(world, moon, change.job_id)
		"stopped":
			moon.fading = true


static func exec_job_changed(world: World, change: Effects.ExecJobChanged) -> void:
	world.exec_jobs[change.job_id] = change
	if change.label:
		world.apply(Effects.Names.new({change.job_id: change.label}))
	if change.state in Bodies.TERMINAL_PHASES:
		world.exec_job_end_times[change.job_id] = world.time
	var moon := _moon_of(world, change.job_id)
	if not moon:
		return
	moon.link = 1.0
	if change.state not in Bodies.TERMINAL_PHASES:
		return
	var color := Palette.state(change.state)
	moon.color = color
	moon.flash = 1.0
	if change.state in EventParser.BAD:
		world.spawn(Spark.burst(moon.position, color, 45, 6.4, 1.3))
	else:
		world.spawn(Spark.burst(moon.position, color, 18, 3.8, 0.9))
	if moon.synthetic:
		moon.linger = World.EVAL_LINGER


static func exec_message(world: World, message: Effects.WorkerMessage, worker: Bodies.Worker) -> bool:
	if not message.job_id.begins_with("exec:"):
		return false
	var moon := _moon_of(world, message.job_id)
	if not moon and message.outbound and message.kind == "assign_job":
		moon = _moon(world, message.job_id, worker.id)
		moon.synthetic = true
		_light(world, moon, message.job_id)
	if not moon:
		return false
	moon.link = 1.0
	if moon.synthetic and message.kind in SplitEvaluation.JOB_ENDS and moon.linger < 0.0:
		moon.linger = World.EVAL_LINGER
	var at_moon := func() -> Vector3: return moon.position
	var points := ProxyAsteroids.message_route_points(world, worker) + [at_moon]
	var arrive := func() -> void: moon.flash = 1.0
	if not message.outbound:
		points.reverse()
		arrive = func() -> void: world.core_flash = maxf(world.core_flash, 0.35)
	world.spawn_comet_along_points(points, Palette.message(message.kind), Comet.size_from_byte_count(message.size), randf_range(0.85, 1.35), randf_range(-0.3, 0.3), arrive)
	return true


## Every worker's moons ease to even places on one orbit (as they came, 1/max(count, SLOTS) of
## the round apart) that widens with their count, so no two share a place and they close ranks
## smoothly when one leaves.
static func space(world: World, dt: float) -> void:
	var families := {}
	for moon in world.vms.values():
		families.get_or_add(moon.worker_id, []).append(moon)
	for worker_id in families:
		var family: Array = families[worker_id]
		family.sort_custom(func(a: Bodies.Vm, b: Bodies.Vm) -> bool: return a.seq < b.seq)
		var radius := orbit_for(family.size())
		var gap := TAU / maxi(family.size(), SLOTS)
		var base := SPEED * world.time + turn_of(worker_id)
		for index in family.size():
			var moon: Bodies.Vm = family[index]
			moon.offset = Spacing.step(moon.offset, index * gap, dt, Spacing.MAX_TURN)
			moon.electron.orbit.radius = Spacing.step(moon.electron.orbit.radius, radius, dt)
			moon.electron.orbit.phase = base + moon.offset


static func update(world: World, dt: float) -> void:
	space(world, dt)
	for id in world.vms.keys():
		var moon: Bodies.Vm = world.vms[id]
		var worker: Bodies.Worker = world.workers.get(moon.worker_id)
		moon.fading = moon.fading or (worker and not worker.connected)
		moon.electron.update(dt)
		if not moon.fading:
			moon.alpha = move_toward(moon.alpha, 1.0, dt / Spacing.GROW)
		moon.flash *= pow(0.1, dt)
		moon.link *= pow(0.25, dt)
		if moon.linger >= 0.0:
			moon.linger -= dt
			moon.fading = moon.fading or moon.linger < 0.0
		if moon.fading:
			moon.alpha = minf(moon.alpha - dt / World.EVAL_FADE, worker.attach_amount if worker else 0.0)
		if moon.alpha <= 0.0:
			world.vms.erase(id)
	for job_id in world.exec_job_end_times.keys():
		if world.time - world.exec_job_end_times[job_id] > World.EVAL_LINGER and not _lit_moon_of(world, job_id):
			world.exec_job_end_times.erase(job_id)
			world.exec_jobs.erase(job_id)
			world.move_body_name_into_logs(job_id)


static func _moon(world: World, id: String, worker_id: String) -> Bodies.Vm:
	if world.vms.has(id):
		return world.vms[id]
	var worker := world.worker_body(worker_id)
	var family := world.vms.values().filter(func(other): return other.worker_id == worker_id)
	var orbit := Orbit.new(orbit_for(family.size() + 1) if family.is_empty() else family[0].electron.orbit.radius, TILT, turn_of(worker_id), 0.0)
	var moon := Bodies.Vm.new(id, worker_id, Electron.new(World.worker_host(worker_id), func() -> Vector3: return worker.position, orbit, worker.position, 0.0))
	world._seq += 1
	moon.seq = world._seq
	moon.offset = family.size() * TAU / maxi(family.size() + 1, SLOTS)
	moon.alpha = 0.0
	world.vms[id] = moon
	return moon


## The moon an exec job lights (null while it has none).
static func moon_of(world: World, job_id: String) -> Bodies.Vm:
	return _moon_of(world, job_id)


static func _moon_of(world: World, job_id: String) -> Bodies.Vm:
	for moon in world.vms.values():
		if moon.job_id == job_id:
			return moon
	return null


static func _lit_moon_of(world: World, job_id: String) -> bool:
	var moon := _moon_of(world, job_id)
	return moon != null and moon.lit


static func _light(world: World, moon: Bodies.Vm, job_id: String) -> void:
	moon.lit = true
	moon.job_id = job_id
	var job: Effects.ExecJobChanged = world.exec_jobs.get(job_id)
	var evaluation: Bodies.Evaluation = world.evaluations.get(job.evaluation_id) if job else null
	moon.color = Palette.state(evaluation.phase) if evaluation else Palette.state("evaluating")
	if evaluation:
		var stops := ProxyAsteroids.message_route_points(world, world.worker_body(moon.worker_id)).slice(1, -1)
		var points := [world.follow(evaluation.electron)] + stops + [func() -> Vector3: return moon.position]
		world.spawn_comet_along_points(points, moon.color, 0.09, randf_range(1.0, 1.3), randf_range(-0.3, 0.3), Callable())

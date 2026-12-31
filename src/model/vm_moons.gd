# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name VmMoons
## VMs orbit their worker as moons; an exec job is the lit moon. Logs without `vm.state` get a moon keyed by the exec job.

const ORBIT := World.WORKER_ORBIT_MAX + 1.5
## A moon's body, and the room each moon keeps along its worker's orbit: the orbit widens once
## the moons would sit closer than PITCH along their arc.
const BODY := 0.5
const PITCH := 1.6
## The moons of a worker stand on an arc of its orbit, ARC wide, centred on the side towards the
## resting camera (the near side); the far side stays empty, and that is where the worker's name
## stands on screen, so no moon is ever under its own worker's name. They do not circle: each
## sways SWAY either way about its place (once every SWAY_PERIOD seconds), all together.
const ARC := TAU * 2.0 / 3.0
const NEAR := -PI / 2.0
const SWAY := 0.05
const SWAY_PERIOD := 9.0
## The moons' tilt off the workers' plane.
const TILT := 0.05
## The room two neighbouring workers keep between their moons' orbits.
const NEIGHBOUR_GAP := 2.0


## The orbit of an arc cut into `places` (Spacing.capacity of the moons' count: the orbit keeps
## its size while moons come and go within a step).
static func orbit_for(places: int) -> float:
	return maxf(ORBIT, places * PITCH / ARC)


## The turn of the moon in `slot` from the middle of an arc of `places`: the slots count out
## from the middle (0, one right, one left, ...), so a moon keeps its place whoever else comes
## or goes and a few moons stand together in front.
static func place_of(slot: int, places: int) -> float:
	return ARC / maxi(places, 1) * Spacing.centred(slot)


## The pitch the workers' ring needs so that neighbours' moons never meet: twice the widest
## moon orbit with its bodies, NEIGHBOUR_GAP between (0 without moons).
static func pitch_for(world: World) -> float:
	size(world)
	var most := 0
	for worker_id in world.moon_capacity:
		most = maxi(most, world.moon_capacity[worker_id])
	return 2.0 * (orbit_for(most) + BODY) + NEIGHBOUR_GAP if most > 0 else 0.0  # the workers' own swell is the ring's to add (World.pitch_goal)


## The arcs' sizes follow the moons' counts (Spacing.capacity, with its hysteresis); a worker
## without moons has none.
static func size(world: World) -> Dictionary:
	var families := {}
	for moon in world.vms.values():
		families.get_or_add(moon.worker_id, []).append(moon)
	for worker_id in world.moon_capacity.keys():
		if not families.has(worker_id):
			world.moon_capacity.erase(worker_id)
	for worker_id in families:
		var peak := 0
		for moon in families[worker_id]:
			peak = maxi(peak, moon.slot + 1)
		world.moon_capacity[worker_id] = Spacing.capacity(peak, world.moon_capacity.get(worker_id, 0))
	return families


static func vm_changed(world: World, change: Effects.VmChanged) -> void:
	if change.job_id and world.vms.has(change.job_id):
		world.vms.erase(change.job_id)
	if change.state == "stopped" and not world.vms.has(change.vm):
		return
	var moon := _moon(world, change.vm, change.worker_id)
	moon.flash = world.pop(moon.flash)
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
	moon.flash = world.pop(moon.flash)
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
	var arrive := func() -> void: moon.flash = world.pop(moon.flash)
	if not message.outbound:
		points.reverse()
		arrive = func() -> void: world.core_flash = maxf(world.core_flash, 0.35 * world.quiet())
	var bend := randf_range(-0.3, 0.3)
	world.spawn_comet_along_points(points, Palette.message(message.kind), Comet.size_from_byte_count(message.size), randf_range(0.85, 1.35), bend, arrive)
	world.escort(points, Palette.message(message.kind), Comet.size_from_byte_count(message.size), 1.1, bend)
	return true


## Every worker's moons stand at their own places along the arc of its orbit that faces the eye
## (the world's view_heading: the far side, where the worker's name stands on screen, stays
## empty from any side the system is seen from), swaying together; the orbit eases to its size.
static func space(world: World, dt: float) -> void:
	var families := size(world)
	var sway := SWAY * sin(Calm.beat(world.time) * TAU / SWAY_PERIOD)
	for worker_id in families:
		var places: int = world.moon_capacity[worker_id]
		var radius := orbit_for(places) + world.worker_swell(worker_id)
		for moon in families[worker_id]:
			moon.offset = Spacing.step(moon.offset, place_of(moon.slot, places), dt, Spacing.MAX_TURN)
			moon.electron.orbit.radius = Spacing.step(moon.electron.orbit.radius, radius, dt)
			moon.electron.orbit.phase = NEAR + world.view_heading + moon.offset + sway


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
	var orbit := Orbit.new(orbit_for(world.moon_capacity.get(worker_id, Spacing.STEPS[0])) if family.is_empty() else family[0].electron.orbit.radius, TILT, 0.0, 0.0)
	var moon := Bodies.Vm.new(id, worker_id, Electron.new(World.worker_host(worker_id), func() -> Vector3: return worker.position, orbit, worker.position, 0.0))
	world._seq += 1
	moon.seq = world._seq
	moon.slot = Spacing.free_slot(family.map(func(other): return other.slot))
	moon.offset = place_of(moon.slot, Spacing.capacity(moon.slot + 1, world.moon_capacity.get(worker_id, 0)))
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

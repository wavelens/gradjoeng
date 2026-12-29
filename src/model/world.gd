# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name World
extends RefCounted
## Simulation state of the live view in world units: the server is a sun at the origin, workers circle it on the ground ring.

const SUN_RADIUS := 6.25
const FLARE_COLOR := Color("ff5a1e")
const WORKER_RING := 40.0
## The workers' ring widens past WORKER_RING when they crowd it: neighbours keep WORKER_PITCH
## apart (the chord between them: room for each worker's own orbits and its label on both sides),
## so the ring grows with the count (ring_for) and `worker_ring` eases to it.
const WORKER_PITCH := 14.0
const WORKER_SPIN := 0.04
const WORKER_ORBIT_MAX := 5.5
const CACHE_ARC_CENTER := Vector3(0.0, 17.0, 0.0)
const CACHE_ARC := 18.0
const CACHE_SPACING := 14.0
## Where the external substituter's beacon sits: at the rim, beyond the worker ring.
const SUBSTITUTER_RING := 54.0
const EVAL_LINGER := 10.0
const EVAL_FADE := 3.0
const EVAL_STALE := 30.0
const EVAL_BUSY_STALE := 1800.0
const CALM_DELAY := 30.0
const CALM_FADE := 1.5
const PUSH_DROUGHT := 600.0
const MAX_FX := 2500
const MAX_HEADLINES := 9
const MAX_MESSAGES := 14
const MESSAGE_GAP := 0.005
const PUSH_GAPS := [0.0, 0.001]
const MESSAGE_LAG := 2.0
const SERVER := "server"
const WORKER_PHASES := ["fetching", "evaluating"]
const UNFINISHED_BUILD_STATES := ["queued", "building", "retrying"]
const ACTIVITY := ["nar_push", "upload_chunk", "log_chunk"]
const UPLOAD_FINISHED_MESSAGE_KINDS := ["nar_push", "upload_finished", "upload_outputs"]
const OFFER_MESSAGE_KINDS := ["job_offer", "job_demand"]
const JOB_OFFER_REPLIES := ["request_job_chunk", "request_job"]
const GOLDEN_ANGLE := PI * (3.0 - sqrt(5.0))
const FORMATION_GAP := 0.45
const UNSTABLE_SPARK_RATE := 4.0
const ECHO_TIME := 0.45
const SHOCK_TIME := 0.8
const LINK_FADE := 1.2
const OFFLINE_VISIBLE_SECONDS := 300.0
const SCORE_HALF := 600.0

var time := 0.0
var shake := 0.0
## The substituter beacon's pulse (1 when a streak leaves it) and how many substitutions came from
## it or from a cache.
var substituter_flash := 0.0
var substitutions := {"external": 0, "cache": 0}
var core_flash := 0.0
var calm := 0.0
var drought := 0.0
var workers := {}
## The radius of the workers' ring now (ring_for the goal, eased in _update_workers).
var worker_ring := WORKER_RING
var removed_worker_times := {}
var evaluations := {}
var caches := {}
var vms := {}
var exec_jobs := {}
var exec_job_end_times := {}
var build_owner := {}
var derivations := {}
var dispatched := {}
var assigned_evaluation := {}
var names := {}
var offers := {}
var pacing := {}
var backlog := []
var fx := []
var headlines: Array[Bodies.Headline] = []
var messages: Array[Bodies.Headline] = []

var banner: float:
	get:
		return clampf(maxf(calm - CALM_DELAY, drought - PUSH_DROUGHT) / CALM_FADE, 0.0, 1.0)


static func substituter_position() -> Vector3:
	return Vector3(-SUBSTITUTER_RING * 0.82, 3.0, -SUBSTITUTER_RING * 0.57)


## The radius of the ring `count` workers share: WORKER_RING, or wider so that neighbours stay
## WORKER_PITCH apart (the chord between them).
static func ring_for(count: int) -> float:
	if count < 2:
		return WORKER_RING
	return maxf(WORKER_RING, WORKER_PITCH / (2.0 * sin(PI / count)))


static func server_position() -> Vector3:
	return Vector3.ZERO


static func worker_host(worker_id: String) -> String:
	return "worker:%s" % worker_id


static func evaluation_host(evaluation_id: String) -> String:
	return "evaluation:%s" % evaluation_id


func apply(effect: Variant) -> void:
	if not effect is Effects.WorkerProxyLink and removed_worker_times.has(effect.get("worker_id")):
		return
	if effect is Effects.WorkerMessage:
		if not effect.outbound and effect.kind in UPLOAD_FINISHED_MESSAGE_KINDS:
			drought = 0.0
		_claim(effect, worker_body(effect.worker_id))
		_pace(effect)
	elif effect is Effects.WorkersConnected:
		_workers_connected(effect.cpu_loads)
	elif effect is Effects.WorkerProxyLink:
		ProxyAsteroids.worker_proxy_changed(self, effect)
	elif effect is Effects.WorkerLink:
		if effect.connected or workers.has(effect.worker_id):
			worker_body(effect.worker_id).connected = effect.connected
	elif effect is Effects.WorkerNetwork:
		if workers.has(effect.worker_id) and workers[effect.worker_id].connected:
			workers[effect.worker_id].network = effect.mbps
	elif effect is Effects.ActiveEvaluations:
		_active_evaluations(effect)
	elif effect is Effects.EvaluationChanged:
		_evaluation_changed(effect)
	elif effect is Effects.BuildChanged:
		_build_changed(effect)
	elif effect is Effects.JobDispatched:
		_dispatch(effect)
	elif effect is Effects.VmChanged:
		VmMoons.vm_changed(self, effect)
	elif effect is Effects.ExecJobChanged:
		VmMoons.exec_job_changed(self, effect)
	elif effect is Effects.ServerPulse:
		_pulse(effect.kind)
	elif effect is Effects.CacheStored:
		_store(effect.cache_id)
	elif effect is Effects.PackageUploaded:
		if evaluations.has(effect.evaluation_id):
			evaluations[effect.evaluation_id].uploads[effect.cache_id] = true
	elif effect is Effects.CacheQueried:
		_query_caches()
	elif effect is Effects.Names:
		_resolve(effect.names)
	elif effect is Effects.CachesListed:
		_list_caches(effect.caches)
	elif effect is Effects.Headline:
		headlines.push_front(Bodies.Headline.new(effect.text, effect.tone, time, effect.subject, effect.fallback))
		headlines.resize(mini(headlines.size(), MAX_HEADLINES))


func update(dt: float) -> void:
	time += dt
	_release()
	shake *= pow(0.02, dt)
	core_flash *= pow(0.08, dt)
	substituter_flash *= pow(0.1, dt)
	calm = 0.0 if _workers_busy() else calm + dt
	drought += dt
	_update_workers(dt)
	_update_evaluations(dt)
	VmMoons.update(self, dt)
	for cache in caches.values():
		cache.flash *= pow(0.1, dt)
	var current := fx
	var alive := []
	fx = []
	for effect in current:
		if effect.update(dt):
			alive.append(effect)
	fx = alive + fx


func describe(line: Bodies.Headline) -> String:
	if not line.subject:
		return line.text
	return line.text.format([names.get(line.subject, line.fallback)])


func worker_label(worker: Bodies.Worker) -> String:
	return names.get(worker.id, "%s %s" % ["proxy" if worker.is_proxy_worker else "worker", worker.id.substr(0, 8)])


func cache_label(cache: Bodies.Cache) -> String:
	return names.get(cache.id, "cache %s" % cache.id.substr(0, 8))


func average_network() -> Variant:
	var samples := workers.values().filter(func(worker: Bodies.Worker): return worker.network != null)
	if samples.is_empty():
		return null
	return samples.reduce(func(total: float, worker: Bodies.Worker): return total + worker.network, 0.0) / samples.size()


func electrons() -> Array:
	var result := []
	for evaluation in evaluations.values():
		result.append(evaluation.electron)
		result.append_array(evaluation.builds.values().map(func(build): return build.electron))
		result.append_array(evaluation.shards.values().map(func(shard): return shard.electron))
	result.append_array(vms.values().map(func(moon): return moon.electron))
	return result


func _resolve(resolved: Dictionary) -> void:
	for id in resolved:
		var name := Bodies.fit_name_to_screen(resolved[id])
		if not name or names.get(id) == name:
			continue
		names[id] = name
		for bodies in [workers, caches]:
			if bodies.has(id):
				bodies[id].born = time
		if evaluations.has(id):
			evaluations[id].label = name


func move_body_name_into_logs(id: String) -> void:
	if not names.has(id):
		return
	for line in headlines + messages:
		if line.subject == id:
			line.fallback = names[id]
	names.erase(id)


func _list_caches(listed: Dictionary) -> void:
	for id in listed:
		_cache(id)
	_resolve(listed)


func spawn(effects: Array) -> void:
	fx.append_array(effects)


func spawn_comet_along_points(points: Array, color: Color, size: float, duration: float, bend: float, arrive: Callable) -> void:
	var rest := points.slice(1)
	var leg_duration := duration / rest.size()
	var next := arrive
	if rest.size() > 1:
		next = func() -> void: spawn_comet_along_points(rest, color, size, duration - leg_duration, bend, arrive)
	spawn([Comet.new(points[0], rest[0], color, size, leg_duration, bend, next)])


func spawn_shockwave_legs(points: Array, color: Color, duration: float, arrive: Callable = Callable(), strength: float = 1.0) -> void:
	var rest := points.slice(1)
	var leg_duration := duration / rest.size()
	var next := arrive
	if rest.size() > 1:
		next = func() -> void: spawn_shockwave_legs(rest, color, duration - leg_duration, arrive, strength)
	var start: Vector3 = points[0].call()
	var toward: Callable = Callable() if start == server_position() else rest[0]
	spawn([Shockwave.new(points[0], color, start.distance_to(rest[0].call()), leg_duration, next, toward, strength)])


static func byte_size(size: int) -> String:
	return "%.1f kB" % (size / 1024.0) if size >= 1024 else "%d B" % size


func _pace(message: Effects.WorkerMessage) -> void:
	var ready := minf(maxf(time, pacing.get(message.worker_id, time)), time + MESSAGE_LAG)
	pacing[message.worker_id] = ready + (PUSH_GAPS.pick_random() if message.kind in ACTIVITY else MESSAGE_GAP)
	if ready <= time:
		_message(message)
	else:
		backlog.append([ready, message])


func _release() -> void:
	var waiting := backlog
	backlog = []
	for entry in waiting:
		if entry[0] <= time:
			_message(entry[1])
		else:
			backlog.append(entry)


func _message(message: Effects.WorkerMessage) -> void:
	var worker := worker_body(message.worker_id)
	var line := "{0}  %s  %s" % ["->" if message.outbound else "<-", message.kind]
	if message.size > 0:
		line += "  " + byte_size(message.size)
	messages.push_front(Bodies.Headline.new(line, message.kind, time, worker.id, "worker %s" % worker.id.substr(0, 8)))
	messages.resize(mini(messages.size(), MAX_MESSAGES))
	if message.kind in ACTIVITY:
		calm = 0.0
	if message.kind in OFFER_MESSAGE_KINDS:
		_offer(worker)
		return
	if message.kind in JOB_OFFER_REPLIES and offers.has(worker.id):
		_answer(worker)
		return
	if fx.size() > MAX_FX:
		return
	if VmMoons.exec_message(self, message, worker):
		return
	var points := ProxyAsteroids.message_route_points(self, worker)
	if not message.outbound:
		points.reverse()
	var arrive := func() -> void:
		if message.outbound:
			worker.heat = 1.0
		else:
			core_flash = maxf(core_flash, 0.35)
	var route := RandomNumberGenerator.new()
	route.seed = hash("%s:%s:%s" % [message.worker_id, message.job_id, message.kind]) if message.job_id else randi()
	var size := Comet.size_from_byte_count(message.size)
	spawn_comet_along_points(points, Palette.message(message.kind), size, route.randf_range(0.55, 0.9), route.randf_range(-0.3, 0.3), arrive)


func _workers_connected(cpu_loads: Dictionary) -> void:
	for id in cpu_loads:
		var worker := worker_body(id)
		worker.connected = true
		worker.cpu = cpu_loads[id]
	for worker in workers.values():
		if cpu_loads.has(worker.id) or not worker.connected:
			continue
		worker.worker_absent_list_count += 1
		if worker.worker_absent_list_count > 1:
			worker.connected = false


func _active_evaluations(active: Effects.ActiveEvaluations) -> void:
	for evaluation in evaluations.values():
		if not active.evaluation_ids.has(evaluation.id) and evaluation.idle > active.age:
			_fade_out_body(evaluation)
		_send_missing_builds_home(evaluation, active)


func _send_missing_builds_home(evaluation: Bodies.Evaluation, active: Effects.ActiveEvaluations) -> void:
	for build in evaluation.builds.values():
		if build.electron.host.begins_with("worker:") and not active.running_build_ids.has(build.derivation_build) and time - build.last_assigned_at > active.age:
			_send_build_home(evaluation, build)
			dispatched.erase(build.derivation_build)


func _evaluation_changed(change: Effects.EvaluationChanged) -> void:
	var evaluation := _evaluation(change.evaluation_id, change.group)
	evaluation.flash = 1.0
	evaluation.idle = 0.0
	if change.group:
		_join(evaluation, change.group)
	if change.label and not names.has(evaluation.id):
		_resolve({evaluation.id: change.label})
	var anchor := func() -> Vector3: return evaluation.position
	if not change.phase:
		if change.progress_step and evaluation.phase in ["queued", "fetching"]:
			evaluation.phase = change.progress_step
		spawn([Comet.new(server_position, anchor, Palette.PROGRESS, 0.07, 0.9, 0.2)])
		return
	if change.phase == evaluation.phase:
		return
	evaluation.phase = change.phase
	if change.phase not in WORKER_PHASES:
		_send_home(evaluation)
		SplitEvaluation.merge(self, evaluation)
	if evaluation.finished:
		for build in evaluation.builds.values():
			_send_build_home(evaluation, build)
	var color := Palette.state(change.phase)
	spawn([Ripple.new(anchor, color, 1.5, 1.0, 0.05)])
	if change.phase == "completed":
		spawn(Spark.burst(evaluation.position, color, 90, 8.0, 1.6))
		spawn([Ripple.new(anchor, Color.WHITE, 3.4, 1.4, 0.09)])
	elif change.phase in EventParser.BAD:
		shake = maxf(shake, 1.0)
		spawn(Spark.burst(evaluation.position, color, 120, 9.8, 1.8))
		spawn([Ripple.new(anchor, color, 4.7, 1.2, 0.12)])


func _build_changed(change: Effects.BuildChanged) -> void:
	var evaluation_id: String = change.evaluation_id if change.evaluation_id else build_owner.get(change.build_id, "")
	if not evaluations.has(evaluation_id):
		if not evaluation_id or change.state not in UNFINISHED_BUILD_STATES:
			return
		_evaluation(evaluation_id).phase = "building"
	var evaluation: Bodies.Evaluation = evaluations[evaluation_id]
	var build := _build(evaluation, change.build_id)
	if change.derivation_build:
		_link_derivation(build, change.derivation_build)
	if build.state == change.state:
		return
	var restarted := build.finished
	build.state = change.state
	if restarted and not build.finished:
		build.absorbed = false
		build.electron.jump(evaluation_host(evaluation.id), follow(evaluation.electron), _build_orbit(build.index))
	if change.state == "building" and dispatched.has(build.derivation_build):
		_board_derivation(build.derivation_build, worker_body(dispatched[build.derivation_build]))
	elif change.state != "building":
		_send_build_home(evaluation, build)
	if build.finished:
		dispatched.erase(build.derivation_build)
		assigned_evaluation.erase(build.derivation_build)
	build.flash = 1.0
	evaluation.idle = 0.0
	evaluation.flash = maxf(evaluation.flash, 0.5)
	var color := Palette.state(change.state)
	if change.state == "substituted":
		_substitute(evaluation, build, color)
	elif change.state in EventParser.GOOD:
		spawn(Spark.burst(build.position, color, 18, 3.8, 0.9))
	elif change.state in EventParser.BAD:
		shake = maxf(shake, 0.5)
		spawn(Spark.burst(build.position, color, 45, 6.4, 1.3))
		spawn([Ripple.new(func() -> Vector3: return build.position, color, 1.3, 0.8, 0.05)])


## A substituted build streaks in on a comet: from a cache of the instance when the evaluation
## uploads to one (any cache known, else), in the state's colour; otherwise from the external
## substituter's beacon at the rim, in the substituter's own colour, and the beacon pulses. The API
## reports only the transition to substituted, not the substitution in flight nor its source.
func _substitute(evaluation: Bodies.Evaluation, build: Bodies.Build, color: Color) -> void:
	var external := substitution_external(evaluation)
	var tint := Palette.SUBSTITUTER if external else color
	if external:
		substituter_flash = 1.0
		substitutions["external"] += 1
	else:
		substitutions["cache"] += 1
	build.incoming = true
	var arrive := func() -> void:
		build.incoming = false
		build.flash = 1.0
		spawn(Spark.burst(build.position, tint, 18, 3.8, 0.9))
	spawn([Comet.new(_substitution_source(evaluation), func() -> Vector3: return build.position, tint, 0.085, randf_range(1.0, 1.4), randf_range(-0.3, 0.3), arrive)])


## The caches a substitution for the evaluation may come from: the ones it uploads to, else every
## cache known.
func _substitution_caches(evaluation: Bodies.Evaluation) -> Array:
	var sources: Array = evaluation.uploads.keys().filter(func(id: String): return caches.has(id)).map(func(id: String): return caches[id])
	return sources if not sources.is_empty() else caches.values()


## Whether a substitution for the evaluation comes from outside the instance (no cache to credit).
func substitution_external(evaluation: Bodies.Evaluation) -> bool:
	return _substitution_caches(evaluation).is_empty()


func _substitution_source(evaluation: Bodies.Evaluation) -> Callable:
	var sources := _substitution_caches(evaluation)
	if not sources.is_empty():
		var cache: Bodies.Cache = sources.pick_random()
		return func() -> Vector3: return cache.position
	var beacon := substituter_position()
	return func() -> Vector3: return beacon


func _dispatch(dispatch: Effects.JobDispatched) -> void:
	var worker := worker_body(dispatch.worker_id)
	worker.heat = 1.0
	if offers.has(worker.id):
		offers[worker.id].score = dispatch.score
	if dispatch.derivation_build:
		if dispatch.evaluation_id and not evaluations.has(dispatch.evaluation_id):
			_evaluation(dispatch.evaluation_id).phase = "building"
		dispatched[dispatch.derivation_build] = worker.id
		_assign(dispatch.derivation_build, dispatch.evaluation_id)
		_board_derivation(dispatch.derivation_build, worker)
	elif dispatch.evaluation_id and dispatch.kind == 0 and (not dispatch.job_key or SplitEvaluation.shard_index(dispatch.job_key) == 0):
		var evaluation := _evaluation(dispatch.evaluation_id)
		_start(evaluation)
		if evaluation.phase in WORKER_PHASES and not evaluation.electron.host.begins_with("worker:"):
			board(evaluation, worker)


func board(job: Variant, worker: Bodies.Worker) -> void:
	job.electron.jump(worker_host(worker.id), func() -> Vector3: return worker.position, _worker_orbit(worker.id), 2 * SHOCK_TIME)


func _claim(message: Effects.WorkerMessage, worker: Bodies.Worker) -> void:
	var job_id := message.job_id
	var id := job_id.get_slice(":", 1)
	var host := worker_host(worker.id)
	match job_id.get_slice(":", 0):
		"eval":
			var evaluation: Bodies.Evaluation = evaluations.get(id)
			if not evaluation:
				return
			evaluation.idle = 0.0
			_start(evaluation)
			var index := SplitEvaluation.shard_index(job_id)
			SplitEvaluation.on_message(self, evaluation, index, message, worker)
			if index > 0:
				return
			if evaluation.phase in WORKER_PHASES and evaluation.electron.host != host:
				board(evaluation, worker)
		"build":
			if assigned_evaluation.has(id):
				dispatched[id] = worker.id
				_board_derivation(id, worker)
			var owner: Bodies.Evaluation = evaluations.get(assigned_evaluation.get(id, ""))
			if owner:
				owner.idle = 0.0


func _start(evaluation: Bodies.Evaluation) -> void:
	if evaluation.phase == "queued":
		_evaluation_changed(Effects.EvaluationChanged.new(evaluation.id, "fetching"))


func _board_derivation(derivation_build: String, worker: Bodies.Worker) -> void:
	var build := _assigned_build(derivation_build)
	if not build or build.finished:
		return
	build.last_assigned_at = time
	if build.electron.host != worker_host(worker.id):
		board(build, worker)


func _assign(derivation_build: String, evaluation_id: String) -> void:
	var previous := _assigned_build(derivation_build)
	assigned_evaluation[derivation_build] = evaluation_id
	if previous and build_owner[previous.id] != evaluation_id:
		_send_build_home(evaluations[build_owner[previous.id]], previous)


func _assigned_build(derivation_build: String) -> Bodies.Build:
	var owner: String = assigned_evaluation.get(derivation_build, "")
	for build in _builds_of(derivation_build):
		if build_owner[build.id] == owner:
			return build
	return null


func _builds_of(derivation_build: String) -> Array:
	return derivations.get(derivation_build, [])


func _link_derivation(build: Bodies.Build, derivation_build: String) -> void:
	if build.derivation_build == derivation_build:
		return
	_unlink_derivation(build)
	build.derivation_build = derivation_build
	if not derivations.has(derivation_build):
		derivations[derivation_build] = []
	derivations[derivation_build].append(build)


func _unlink_derivation(build: Bodies.Build) -> void:
	var linked: Array = derivations.get(build.derivation_build, [])
	linked.erase(build)
	if linked.is_empty():
		derivations.erase(build.derivation_build)


func _offer(worker: Bodies.Worker) -> void:
	var offer := Bodies.Offer.new()
	offers[worker.id] = offer
	var arrive := func() -> void:
		offer.arrived = true
		_reflect(worker)
	spawn_shockwave_legs(ProxyAsteroids.message_route_points(self, worker), Palette.PING, SHOCK_TIME, arrive)


func _answer(worker: Bodies.Worker) -> void:
	if offers.has(worker.id):
		offers[worker.id].answered = true
		_reflect(worker)


func _reflect(worker: Bodies.Worker) -> void:
	var offer: Bodies.Offer = offers.get(worker.id)
	if not offer or not offer.arrived or not offer.answered:
		return
	offers.erase(worker.id)
	var points := ProxyAsteroids.message_route_points(self, worker)
	points.reverse()
	if offer.score == null:
		spawn_shockwave_legs(points, Palette.PING, SHOCK_TIME, Callable(), 0.3)
		return
	var quality: float = maxf(offer.score, 0.0) / (maxf(offer.score, 0.0) + SCORE_HALF)
	var color := Palette.ECHO_BAD.lerp(Palette.ECHO_GOOD, quality)
	spawn_shockwave_legs(points, color, SHOCK_TIME, Callable(), 0.1 + 0.9 * quality)


func _send_home(evaluation: Bodies.Evaluation) -> void:
	if evaluation.electron.host != SERVER:
		evaluation.electron.jump(SERVER, server_position, _server_orbit(evaluation.slot, evaluation.group))


func _send_build_home(evaluation: Bodies.Evaluation, build: Bodies.Build) -> void:
	var host := evaluation_host(evaluation.id)
	if build.finished:
		build.electron.jump(host, follow(evaluation.electron), Orbit.new(0.0, 0.0, 0.0, 0.0))
	elif build.electron.host != host:
		build.electron.jump(host, follow(evaluation.electron), _build_orbit(build.index))


func _join(evaluation: Bodies.Evaluation, group: String) -> void:
	if evaluation.group == group:
		return
	var slot := _lane(group)
	if evaluation.electron.host == SERVER:
		evaluation.electron.jump(SERVER, server_position, _server_orbit(slot, group))
	evaluation.group = group
	evaluation.slot = slot


func _pulse(kind: String) -> void:
	core_flash = 1.0
	if kind == "graph":
		_erupt()


static func flare_height() -> float:
	var roll := randf()
	return SUN_RADIUS * (0.02 + 0.08 * roll + 0.5 * pow(roll, 14.0))


func _erupt() -> void:
	var root := Vector3(randfn(0, 1), randfn(0, 1) * 0.6, randfn(0, 1)).normalized()
	var height := flare_height()
	spawn([Flare.new(root, SUN_RADIUS, height, FLARE_COLOR, 4.0 + height * 2.0)])


func _store(cache_id: String) -> void:
	var cache := _cache(cache_id)
	cache.stored += 1
	var arrive := func() -> void: cache.flash = 1.0
	spawn([Comet.new(server_position, func() -> Vector3: return cache.position, Palette.STORE, 0.1, 1.3, randf_range(-0.2, 0.2), arrive)])


func _query_caches() -> void:
	for cache in caches.values():
		var arrive := func() -> void: cache.flash = maxf(cache.flash, 0.4)
		spawn([Echo.new(server_position, func() -> Vector3: return cache.position, Palette.PING, 0.4, ECHO_TIME, arrive)])


func _cache(cache_id: String) -> Bodies.Cache:
	if not caches.has(cache_id):
		caches[cache_id] = Bodies.Cache.new(cache_id, time)
		_place_caches()
	return caches[cache_id]


func _place_caches() -> void:
	var ids := caches.keys()
	ids.sort()
	var radius := maxf(CACHE_ARC, CACHE_SPACING * (ids.size() + 1) / PI)
	for index in ids.size():
		var angle := PI * (index + 1) / (ids.size() + 1)
		caches[ids[index]].position = CACHE_ARC_CENTER + Vector3(-cos(angle), 0.0, -sin(angle)) * radius


func worker_body(worker_id: String) -> Bodies.Worker:
	if not workers.has(worker_id):
		workers[worker_id] = Bodies.Worker.new(worker_id, randf() * TAU, time)
		ProxyAsteroids.assign_orbit_target_angles(self)
		_place_worker(workers[worker_id])
	return workers[worker_id]


func _remove_offline_worker(worker: Bodies.Worker) -> void:
	var host := worker_host(worker.id)
	for evaluation in evaluations.values():
		if evaluation.electron.host == host:
			_send_home(evaluation)
		for build in evaluation.builds.values():
			if build.electron.host == host:
				_send_build_home(evaluation, build)
		for index in evaluation.shards:
			if evaluation.shards[index].electron.host == host:
				SplitEvaluation.end_shard(self, evaluation, index)
	for derivation_build in dispatched.keys():
		if dispatched[derivation_build] == worker.id:
			dispatched.erase(derivation_build)
	backlog = backlog.filter(func(entry: Array): return entry[1].worker_id != worker.id)
	pacing.erase(worker.id)
	offers.erase(worker.id)
	workers.erase(worker.id)
	if worker.proxy_worker_id:
		for id in removed_worker_times.keys():
			if time - removed_worker_times[id] > OFFLINE_VISIBLE_SECONDS:
				removed_worker_times.erase(id)
		removed_worker_times[worker.id] = time
	move_body_name_into_logs(worker.id)
	ProxyAsteroids.assign_orbit_target_angles(self)


func _evaluation(evaluation_id: String, group: String = "") -> Bodies.Evaluation:
	if not evaluations.has(evaluation_id):
		var lane_group := group if group else evaluation_id
		var slot := _lane(lane_group)
		var electron := Electron.new(SERVER, server_position, _server_orbit(slot, lane_group), server_position(), 0.0)
		evaluations[evaluation_id] = Bodies.Evaluation.new(evaluation_id, names.get(evaluation_id, evaluation_id.substr(0, 8)), slot, lane_group, electron, time)
	return evaluations[evaluation_id]


func _lane(group: String) -> int:
	var lanes := {}
	for evaluation in evaluations.values():
		lanes[evaluation.group] = evaluation.slot
	if lanes.has(group):
		return lanes[group]
	var slot := 0
	while slot in lanes.values():
		slot += 1
	return slot


func _build(evaluation: Bodies.Evaluation, build_id: String) -> Bodies.Build:
	if not evaluation.builds.has(build_id):
		var index := evaluation.builds.size()
		var electron := Electron.new(evaluation_host(evaluation.id), follow(evaluation.electron), _build_orbit(index), evaluation.position, 0.0)
		evaluation.builds[build_id] = Bodies.Build.new(build_id, index, electron)
		build_owner[build_id] = evaluation.id
	return evaluation.builds[build_id]


func follow(host: Electron) -> Callable:
	return func() -> Vector3: return host.position


func _workers_busy() -> bool:
	for evaluation in evaluations.values():
		if evaluation.busy:
			return true
	return vms.values().any(func(moon: Bodies.Vm): return moon.lit)


func _electrons_on(host: String) -> int:
	var count := 0
	for evaluation in evaluations.values():
		count += int(evaluation.electron.host == host)
		for build in evaluation.builds.values():
			count += int(build.electron.host == host)
		for shard in evaluation.shards.values():
			count += int(shard.electron.host == host)
	return count


func _server_orbit(slot: int, group: String) -> Orbit:
	var radius := 13.0 + 2.2 * (slot % 4)
	var speed := Orbit.kepler_speed(radius, 1 if slot % 2 else -1)
	return Orbit.new(radius, 0.08 + 0.08 * (slot % 3), slot * GOLDEN_ANGLE, speed, _formation_phase(group, speed))


func _formation_phase(group: String, speed: float) -> float:
	var siblings := evaluations.values().filter(func(e): return e.group == group and e.electron.host == SERVER)
	if siblings.is_empty():
		return randf() * TAU
	return siblings[0].electron.orbit.phase - signf(speed) * FORMATION_GAP * siblings.size()


func _build_orbit(index: int) -> Orbit:
	var radius := 0.65 + 0.17 * sqrt(index)
	return Orbit.new(radius, 0.7, index * GOLDEN_ANGLE, Orbit.kepler_speed(radius, 1) * 1.6, randf() * TAU)


func _worker_orbit(worker_id: String) -> Orbit:
	var radius := 2.6 + 0.7 * (_electrons_on(worker_host(worker_id)) % 5)
	return Orbit.new(radius, randf_range(0.3, 0.9), randf() * TAU, Orbit.kepler_speed(radius, 1) * 1.3, randf() * TAU)


## The workers on the ring (the proxies sit on their own ring inside it).
func ring_workers() -> int:
	var count := 0
	for worker in workers.values():
		if not worker.is_proxy_worker:
			count += 1
	return count


func _update_workers(dt: float) -> void:
	worker_ring = lerpf(worker_ring, ring_for(ring_workers()), minf(dt * 2.5, 1.0))
	for worker in workers.values():
		worker.angle += wrapf(worker.target - worker.angle, -PI, PI) * minf(dt * 2.5, 1.0)
		worker.heat *= pow(0.25, dt)
		worker.smoothed_cpu = lerpf(0.0 if worker.cpu == null else worker.cpu / 100.0, worker.smoothed_cpu, pow(0.3, dt))
		if worker.proxy_worker_id:
			worker.attach_amount = move_toward(worker.attach_amount, 1.0 if worker.connected else 0.0, dt / ProxyAsteroids.WORKER_ATTACH_SECONDS)
		else:
			worker.link = move_toward(worker.link, 1.0 if worker.connected else 0.0, dt / LINK_FADE)
		_place_worker(worker)
		if not worker.connected:
			worker.offline_seconds += dt
			if worker.attach_amount <= 0.0 or worker.offline_seconds > OFFLINE_VISIBLE_SECONDS:
				_remove_offline_worker(worker)
		if worker.unstable and randf() < dt * UNSTABLE_SPARK_RATE:
			spawn(Spark.burst(worker.position, Palette.cpu(worker.cpu), 8, 3.0, 0.6))


func _update_evaluations(dt: float) -> void:
	for evaluation in evaluations.values().duplicate():
		evaluation.flash *= pow(0.1, dt)
		evaluation.idle += dt
		evaluation.alpha = 1.0 - clampf((evaluation.idle - _get_evaluation_fade_delay(evaluation)) / EVAL_FADE, 0.0, 1.0)
		if evaluation.alpha <= 0.0:
			_retire(evaluation)
			continue
		evaluation.electron.update(dt)
		SplitEvaluation.update(evaluation, dt)
		for build in evaluation.builds.values():
			build.flash *= pow(0.1, dt)
			build.electron.update(dt)
			_absorb(evaluation, build)


func _get_evaluation_fade_delay(evaluation: Bodies.Evaluation) -> float:
	return EVAL_LINGER if evaluation.finished else EVAL_BUSY_STALE if evaluation.busy else EVAL_STALE


func _fade_out_body(evaluation: Bodies.Evaluation) -> void:
	evaluation.idle = maxf(evaluation.idle, _get_evaluation_fade_delay(evaluation))


func _absorb(evaluation: Bodies.Evaluation, build: Bodies.Build) -> void:
	if build.absorbed or not build.finished or build.incoming or build.electron.hop < 1.0 or build.electron.orbit.radius > 0.0:
		return
	build.absorbed = true
	evaluation.flash = maxf(evaluation.flash, 0.6)


func _retire(evaluation: Bodies.Evaluation) -> void:
	evaluations.erase(evaluation.id)
	for build in evaluation.builds.values():
		build_owner.erase(build.id)
		_unlink_derivation(build)
	for derivation_build in assigned_evaluation.keys():
		if assigned_evaluation[derivation_build] == evaluation.id:
			assigned_evaluation.erase(derivation_build)
			dispatched.erase(derivation_build)
	move_body_name_into_logs(evaluation.id)


func _place_worker(worker: Bodies.Worker) -> void:
	var angle := worker.angle + time * WORKER_SPIN
	var radius := worker_ring - (WORKER_RING - ProxyAsteroids.PROXY_RING) if worker.is_proxy_worker else worker_ring
	worker.position = Vector3(cos(angle), 0.0, sin(angle)) * radius
	var proxy := ProxyAsteroids.get_worker_proxy_body(self, worker)
	if proxy:
		worker.position = proxy.position.lerp(worker.position, Electron.ease_in_out(worker.attach_amount))

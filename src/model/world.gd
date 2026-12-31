# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name World
extends RefCounted
## Simulation state of the live view in world units: the server is a sun at the origin, workers circle it on the ground ring.

const SUN_RADIUS := 6.25
const FLARE_COLOR := Color("ff5a1e")
const WORKER_RING := 40.0
## The workers' ring widens past WORKER_RING when they crowd it: neighbours keep a pitch apart,
## so the ring grows with the count (ring_for) and `worker_ring` eases to it. The pitch is
## BARE_PITCH without a fleet feed and WORKER_PITCH with one (room for a family of fleet moons on
## each side of every worker); `worker_pitch` is the one in force.
const WORKER_PITCH := 26.0
const BARE_PITCH := 14.0
## The resting tilt the system is seen from (the camera's own), the steepest tilt the cache band
## still follows, and the room the band keeps above the system's edge as seen (a cache's body
## and the names around it).
const VIEW_PITCH := 0.62
const TILT_MOST := 1.0
## How far the resting camera stands from the sun, in reaches of the system's edge (what a
## frame that holds the system comes to): the cache band's height is worked out for an eye there.
const VIEW_DEPTH := 3.0
const BAND_RISE := 3.5
## The room the system's outer edge keeps outside the workers' reach (a worker's name).
const BAND_CLEAR := 6.0
## How many evaluations of one group share its lane before the next ones take the emptiest lane.
const LANE_ROOM := 6
## The shells evaluations take around a worker (each its own radius, more than a body apart),
## and how many share a shell (evenly round it) before bodies could touch.
const WORKER_SHELLS := 4
const WORKER_SHELL_BASE := 2.6
const WORKER_SHELL_GAP := 0.95
const WORKER_SHELL_ROOM := 8
const WORKER_SPIN := 0.04
## The evaluations' orbits around the server: EVAL_ORBIT for the first lane, EVAL_LANE more per
## lane, four lanes (inside the fleet's pool rings, see FleetMoons.RING_BASE).
const EVAL_ORBIT := 14.0
const EVAL_LANE := 2.2
const EVAL_LANES := 6
## The lanes a group calls home (slot by slot); the lanes beyond take the overflow of a crowd.
const HOME_LANES := 4
## A build's orbit around its evaluation: BUILD_ORBIT for the first, wider by the root of its index.
const BUILD_ORBIT := 0.8
const WORKER_ORBIT_MAX := 5.5
const CACHE_ARC_CENTER := Bodies.CACHE_BAND_CENTER
const CACHE_ARC := Bodies.CACHE_BAND_RADIUS
const CACHE_SPACING := Bodies.CACHE_BAND_SPACING
const SKY := 60.0
## How long a substituted build waits for the feed to name its source before it streaks from the
## unresolved beacon with a `feed/<build>` label of its own: the bridge sweeps its database every
## 10 s but a sweep can take a minute, and the feed is polled every 5 s. Without a feed it never waits.
const SUBSTITUTION_GRACE := 90.0
## Seconds after the event stream opens during which a build seen substituted belongs to the
## initial state (the console catching up on what the server already did), and how long such
## a build is remembered waiting for a feed row that may never come.
const INITIAL_SETTLE := 20.0
const INITIAL_REMEMBERED := 1800.0
## Builds that streaked from the unresolved beacon, by substitution key, each with its label: a row
## that names one later moves its streak to the real source.
const UNNAMED_REMEMBERED := 500
## Feed rows remembered by derivation build, so a substitution the feed named before the event streaks at once
## (a lean feed serves each row once, so the memory spans a busy day).
const SUBSTITUTIONS_REMEMBERED := 20000
const EVAL_LINGER := 10.0
const EVAL_FADE := 3.0
const EVAL_STALE := 30.0
const EVAL_BUSY_STALE := 1800.0
## With `--calm` (Calm) nothing flies: an effect is over in its first step and what it carries
## has arrived, the legs of one flight in one frame up to CALM_LEGS.
const CALM_LEGS := 8
const CALM_DELAY := 30.0
const CALM_FADE := 1.5
const PUSH_DROUGHT := 600.0
const MAX_FX := 2500
## The most sparks in the air at once (a burst that would pass it is cut to the room left: a
## thousand builds landing together light the sky once, not a thousand times) and the most
## substitution streaks in flight at once (a substitution past it lands at once, counted and lit
## but with no comet of its own).
const MAX_SPARKS := 600
const MAX_STREAKS := 48
## An evaluation with more dots than this moves them in turns: each step a share of them, each
## for the time it waited, so a crowd of thousands costs a step no more than this many.
const CROWD_STEPPED := 500
## Comets in flight for one worker at most: a chatty worker's traffic thins to this, so a big
## fleet's messages never bury the system.
const WORKER_FX := 24
## The most comets in flight at once: past it a flow's escorts and the comets of the added flows
## are left out (a comet that carries an arrival always flies), so the frame holds at any `comets`.
const MAX_COMETS := 1400
## Seconds between two comets of one flow, how much smaller and how much slower or faster an
## escort is than the comet it follows, and how far its bend may differ.
const STAGGER := 0.12
const ESCORT_SIZE := 0.72
const ESCORT_PACE := Vector2(0.9, 1.25)
const ESCORT_BEND := 0.14
## How many times longer a comet's trail is once the flows send more than one comet.
const TRAIL_STRETCH := 2.6
## The most comets one evaluation's new builds fan out at once (the rest of a large graph is told
## by the dots themselves), and the seconds between them.
const FAN_OUT := 32
const FAN_GAP := 0.07
const MAX_HEADLINES := 14
const MAX_MESSAGES := 14
## Lines of each feed kept for the log over the tree (the solar system shows the newest MAX_* of them).
const LOG_KEPT := 500
const MESSAGE_GAP := 0.005
const PUSH_GAPS := [0.0, 0.001]
const MESSAGE_LAG := 2.0
const SERVER := "server"
const WORMHOLE := "wormhole"
const WORKER_PHASES := ["fetching", "evaluating"]
const UNFINISHED_BUILD_STATES := ["queued", "building", "retrying"]
const ACTIVITY := ["nar_push", "upload_chunk", "log_chunk"]
const UPLOAD_FINISHED_MESSAGE_KINDS := ["nar_push", "upload_finished", "upload_outputs"]
const OFFER_MESSAGE_KINDS := ["job_offer", "job_demand"]
const JOB_OFFER_REPLIES := ["request_job_chunk", "request_job"]
const GOLDEN_ANGLE := PI * (3.0 - sqrt(5.0))
const FORMATION_GAP := 0.45
## How many times its share of the lane an evaluation's name may be wide before it is left out.
const LABEL_ROOM := 2.5
## How fast the evaluations' lanes turn round the server (radians per second).
const LANE_TURN := 0.1
## The stream is calm up to CALM_RATE events a second; past it each event shows less, never
## under CALM_FLOOR; the rate is smoothed over BUSTLE_SPAN seconds. The camera shakes at most
## once every SHAKE_REST seconds.
const CALM_RATE := 3.0
const CALM_FLOOR := 0.2
const BUSTLE_SPAN := 3.0
const SHAKE_REST := 12.0
## Messages of one kind from one worker within this many seconds of the line's first are one
## traffic line that counts them.
const COALESCE := 1.0
const UNSTABLE_SPARK_RATE := 4.0
const ECHO_TIME := 0.45
const SHOCK_TIME := 0.8
const LINK_FADE := 1.2
const OFFLINE_VISIBLE_SECONDS := 300.0
const SCORE_HALF := 600.0
## Seconds a build's dot takes to fade out once its output is stored in a cache (or substituted).
const CACHED_FADE := 1.2
## Derivation builds the fleet feed named as cached, remembered at most this many.
const CACHED_REMEMBERED := 5000
## Seconds a failed build's dot fades out in its orbit before it leaves (a retry brings it back).
const DEAD_FADE := 60.0
## Evaluations the feed or an event said are aborted, remembered so their builds' late events draw nothing.
const ABORTED_REMEMBERED := 1000

var time := 0.0
## The system's name: the console's title, or the project its fleet feed names (the header, the
## sun's label, the tree's root and the list say it).
var title := Header.TITLE
## The derivation builds (or build ids) the fleet feed reported as stored in a cache, oldest first,
## each with the name of the cache that holds it ("" when the feed did not say).
var cached_ids := {}
## The evaluations known to be aborted (the feed's rows or an event), newest last.
var aborted_ids := {}
var shake := 0.0
## The sources substituted builds streak in from (a beacon each, made on first use), how many streaks
## came per kind, the feed's rows by derivation build, the builds waiting for the feed to name their
## source, and whether a feed has ever reported (without one nothing waits).
var substituters := Substituters.new()
## The fleet's moons and the activity links (the owner sets them; null without a fleet feed): a
## substituted build streaks to the host or worker whose store takes it (SubstitutionLanding).
var moons: FleetMoons = null
var links: BuildLinks = null
var substitutions := {}
var substitution_rows := {}
var pending_substitutions := {}
var substitutions_fed := false
## When the event stream last opened (world time, -1 before it ever did) and whether the feed
## has swept its substitutions since: the initial state lasts until both are behind, see
## initial_state.
var stream_opened_at := -1.0
var swept_since_open := false
var unnamed_streaks := {}
var core_flash := 0.0
var calm := 0.0
var drought := 0.0
var workers := {}
## Seconds a worker that went offline stays in sight before it leaves (the demo's fleet scales
## in on purpose, so its released workers leave sooner).
var offline_visible := OFFLINE_VISIBLE_SECONDS
var removed_worker_times := {}
var evaluations := {}
## The radius of the workers' ring now (ring_for the goal, eased in _update_workers).
var worker_ring := WORKER_RING
## How large the server's body is drawn for the machine it runs on (InstanceSize.of_sun: 1
## while no feed says), eased to `sun_goal`.
var sun_size := 1.0
var sun_goal := 1.0
var worker_pitch := BARE_PITCH
## The turn of the whole ring: the workers' slots are `target + ring_turn`, chosen each time a
## worker comes or goes so that the ones already there move as little as possible.
var ring_turn := 0.0
## The radius of the system's outer edge in the workers' plane now (the workers' ring and reach,
## where the merge queues' gates stand): it eases to band_goal().
var band_radius := Bodies.GATE_RING
## How high the cache band hangs above the workers' plane now: it eases to height_goal().
var band_height := Bodies.CACHE_BAND_HEIGHT
## The tilt the system is seen from (radians above the plane); the owner sets it from the camera.
var view_pitch := VIEW_PITCH
## The heading the system is seen from (radians round the vertical, 0 the resting front): the
## owner sets it from the camera; the moons keep to the arc of their orbits that faces it.
var view_heading := 0.0
## How many places each worker's moons' arc is cut into (Spacing.capacity, by worker id).
var moon_capacity := {}
## How busy the stream is: events a second, smoothed over BUSTLE_SPAN; `quiet()` turns it into
## how strongly one event may still show (1 in a quiet system, down to CALM_FLOOR in a flood), so
## a busy system glows steadily instead of flickering with every event.
var bustle := 0.0
var _events := 0
var _shook := -INF
var _seq := 0
var caches := {}
var vms := {}
var exec_jobs := {}
var exec_job_end_times := {}
var build_owner := {}
var derivations := {}
var dispatched := {}
var assigned_evaluation := {}
var names := {}
## The same names uncut (Bodies.WHOLE_NAME_LENGTH at most), for the places that show one whole.
var whole_names := {}
var offers := {}
var pacing := {}
var backlog := []
var fx := []
## The sparks among the effects, and the substitution streaks in flight (see MAX_SPARKS, MAX_STREAKS).
var sparks := 0
var streaks := 0
var _crowd_turn := 0
## Worker id -> its comets in flight (WORKER_FX at most).
var fx_by_worker := {}
## How many comets a flow sends (`--comets`). 1 is one comet per worker message, per substitution
## and per cache write, with the short trail: the amount of old. More sends that many down each
## of those flows, STAGGER apart so they read as a stream, with longer trails, and puts comets on
## the flows that had none: every dispatch (server to worker), every build that ends well (its
## dot to the server), every build an evaluation's graph adds (server to evaluation) and every
## build stored in a cache (its dot to the cache).
var comets := 1.0
## The comets in flight (the waiting ones of a stream included), see MAX_COMETS.
var comets_live := 0
var headlines: Array[Bodies.Headline] = []
var messages: Array[Bodies.Headline] = []

var banner: float:
	get:
		return clampf(maxf(calm - CALM_DELAY, drought - PUSH_DROUGHT) / CALM_FADE, 0.0, 1.0)


## Where the server is: the origin, or gliding to the root row of the tree view.
static func server_position() -> Vector3:
	return TreeLayout.at("sun", "", Vector3.ZERO)


## The radius of the ring `count` workers share: WORKER_RING, or wider so that neighbours stay
## `pitch` apart (the chord between them).
static func ring_for(count: int, pitch: float = WORKER_PITCH) -> float:
	if count < 2:
		return WORKER_RING
	return maxf(WORKER_RING, pitch / (2.0 * sin(PI / count)))


## The ring the workers ease to now.
func ring_goal() -> float:
	return ring_for(ring_workers(), pitch_goal())


## The pitch the workers keep now: `worker_pitch`, or wider where a worker's moons need the room.
func pitch_goal() -> float:
	return maxf(worker_pitch * (moons.girth if moons != null else 1.0), VmMoons.pitch_for(self)) + 2.0 * widest_swell()


## How wide the cache band's circle is now: by its fuller half.
func band_reach() -> float:
	return Bodies.band_radius(maxi(caches.size(), substituters.ordered().size()))


## The height the cache band eases to: just above the far edge of the system as the resting
## camera sees it, no higher (a band far above the system would need a frame that tall on both
## sides of the sun, and the system would be small in it). The eye is `VIEW_DEPTH` reaches from
## the sun, `tilt` above the plane. The far edge of a ring of radius `r` is `r * sin(tilt)` up
## the eye's frame and `r * cos(tilt)` farther away than the sun, so it is seen at the slope
## `f = r * sin(tilt) / (depth + r * cos(tilt))`; a point `h` above the plane and `d` from the
## axis on the eye's side is `h * cos(tilt) - d * sin(tilt)` up and `h * sin(tilt) + d * cos(tilt)`
## nearer. The band's nearest body is seen on the far edge when the two slopes are the same:
## `h = (f * (depth - d * cos(tilt)) + d * sin(tilt)) / (cos(tilt) + f * sin(tilt))`; BAND_RISE
## more for its bodies and the names under it. The tilt is the camera's, never less than the
## resting one (a lower camera only lifts the band on screen) and never more than TILT_MOST
## (from straight above nothing is above anything).
## `band`: band_goal() when the caller has it already (it is not cheap, and a frame asks for
## several goals that stand on it).
func height_goal(band: float = -1.0) -> float:
	return band_height_for((band if band >= 0.0 else band_goal()) - BAND_CLEAR / 2.0, band_reach(), clampf(view_pitch, VIEW_PITCH, TILT_MOST))


## height_goal for a system whose edge is `edge` from the sun and a band of radius `reach` seen
## from `tilt` above the plane.
static func band_height_for(edge: float, reach: float, tilt: float) -> float:
	var depth := edge * VIEW_DEPTH
	var slope := edge * sin(tilt) / (depth + edge * cos(tilt))
	return maxf(Bodies.CACHE_BAND_HEIGHT, (slope * (depth - reach * cos(tilt)) + reach * sin(tilt)) / (cos(tilt) + slope * sin(tilt)) + BAND_RISE)


## The radius the system's outer edge eases to: outside the workers' ring and everything around a
## worker (half a pitch, or the fleet moons' reach), BAND_CLEAR beyond; never under its own least.
func band_goal() -> float:
	var pitch := pitch_goal()
	var ring := ring_for(ring_workers(), pitch)
	var reach := ring + pitch / 2.0
	if moons != null and not moons.moons.is_empty():
		reach = maxf(reach, moons.extent_at(ring, workers.size()))
	return maxf(Bodies.GATE_RING, reach + BAND_CLEAR)


## The server's radius now: SUN_RADIUS at the size of its machine.
func sun_radius() -> float:
	return SUN_RADIUS * sun_size


## How much wider than its own size a worker's body is now (world units, 0 at size 1 and for
## a smaller one): what everything around it stands farther out by.
func worker_swell(worker_id: String) -> float:
	var worker: Bodies.Worker = workers.get(worker_id)
	return maxf(worker.size - 1.0, 0.0) * Bodies.WORKER_BODY if worker else 0.0


## The widest worker_swell among the workers.
func widest_swell() -> float:
	var widest := 0.0
	for worker in workers.values():
		widest = maxf(widest, maxf(worker.size_goal - 1.0, 0.0) * Bodies.WORKER_BODY)
	return widest


static func worker_host(worker_id: String) -> String:
	return "worker:%s" % worker_id


static func evaluation_host(evaluation_id: String) -> String:
	return "evaluation:%s" % evaluation_id


## How strongly one event shows now (CALM_FLOOR..1): all of it in a quiet system, less the
## busier the stream is.
func quiet() -> float:
	return clampf(CALM_RATE / maxf(bustle, CALM_RATE), CALM_FLOOR, 1.0)


## A body's flash for one event: full in a quiet system; in a busy one a steady glow that the
## next event tops up instead of a blink per event.
func pop(held: float = 0.0) -> float:
	return maxf(held, lerpf(0.45, 1.0, (quiet() - CALM_FLOOR) / (1.0 - CALM_FLOOR)))


## How far beneath the plane the wormhole sits now (eased) and where that eases to: below the
## system's edge as the camera's tilt shows it (the same tilt the cache band rises for).
var wormhole_depth := MergeQueues.DEPTH_LEAST


func wormhole_goal(band: float = -1.0) -> float:
	return MergeQueues.depth_for(band if band >= 0.0 else band_goal(), clampf(view_pitch, VIEW_PITCH, TILT_MOST))


## Where the wormhole is: beneath the sun.
func wormhole_position() -> Vector3:
	return server_position() + Vector3.DOWN * wormhole_depth


## A merged pull request's evaluation flies into the wormhole and is gone there (its builds go
## with it); one already gone is left alone.
func enter_wormhole(evaluation_id: String) -> void:
	var evaluation: Bodies.Evaluation = evaluations.get(evaluation_id)
	if evaluation == null or evaluation.entering:
		return
	evaluation.entering = true
	evaluation.shell = -1
	evaluation.electron.jump(WORMHOLE, wormhole_position, Orbit.new(0.0, 0.0, 0.0, 0.0))


## A pull request dropped from its queue: its evaluation flashes and stays where it is.
func turn_back(evaluation_id: String) -> void:
	var evaluation: Bodies.Evaluation = evaluations.get(evaluation_id)
	if evaluation and not evaluation.entering:
		evaluation.flash = 1.0
		spawn([Ripple.new(func() -> Vector3: return evaluation.position, Palette.state("aborted"), 2.2, 1.0, 0.08)])


## The camera shakes for a failure: its strength by how calm the stream is, and not again within
## SHAKE_REST seconds (a run of failures is one jolt, not a tremor).
func jolt(strength: float) -> void:
	if time - _shook < SHAKE_REST:
		return
	_shook = time
	shake = maxf(shake, strength * quiet())


func apply(effect: Variant) -> void:
	if not (effect is Effects.Headline or effect is Effects.Names or effect is Effects.WorkersConnected or effect is Effects.CachesListed):
		_events += 1
	if not effect is Effects.WorkerProxyLink and removed_worker_times.has(effect.get("worker_id")):
		return
	if effect is Effects.WorkerMessage:
		if not effect.outbound and effect.kind in UPLOAD_FINISHED_MESSAGE_KINDS:
			drought = 0.0
		_claim(effect, worker_body(effect.worker_id))
		_pace(effect)
	elif effect is Effects.WorkersConnected:
		_workers_connected(effect.cpu_loads)
		_workers_offer(effect.offers)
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
	elif effect is Effects.EvaluationDescribed:
		_describe(effect)
	elif effect is Effects.CachesListed:
		_list_caches(effect.caches)
		_note_caches(effect.facts)
	elif effect is Effects.Headline:
		var line := Bodies.Headline.new(effect.text, effect.tone, time, effect.subject, effect.fallback)
		line.indent = maxi(effect.text.find("{0}"), 0)
		_headline(line)


func update(dt: float) -> void:
	time += dt
	_release()
	shake *= pow(0.02, dt)
	if dt > 0.0:
		bustle = lerpf(bustle, _events / dt, 1.0 - exp(-dt / BUSTLE_SPAN))
		_events = 0
	core_flash *= pow(0.08, dt)
	substituters.update(dt)
	substituters.expire(time)
	_expire_pending_substitutions()
	calm = 0.0 if _workers_busy() else calm + dt
	drought += dt
	_update_workers(dt)
	var band := band_goal()
	band_radius = Spacing.step(band_radius, band, dt)
	band_height = Spacing.step(band_height, height_goal(band), dt)
	wormhole_depth = Spacing.step(wormhole_depth, wormhole_goal(band), dt)
	substituters.band = band_height
	_settle_caches(dt)
	for entry in substituters.entries.values():
		if entry.folded and caches.has(entry.folded):
			entry.position = caches[entry.folded].position
	_update_evaluations(dt)
	VmMoons.update(self, dt)
	for cache in caches.values():
		cache.flash *= pow(0.1, dt)
	for _pass in CALM_LEGS if Calm.on else 1:  # a still screen: what flies has landed before it is drawn, leg after leg
		var current := fx
		var alive := []
		fx = []
		for effect in current:
			if effect.update(Calm.jump(dt)):
				alive.append(effect)
			elif effect is Spark:
				sparks = maxi(sparks - 1, 0)
			elif effect is Comet:
				comets_live = maxi(comets_live - 1, 0)
				if effect.owner:
					fx_by_worker[effect.owner] = maxi(comets_of(effect.owner) - 1, 0)
		fx = alive + fx
		if fx.is_empty():
			break


## A line of the operator's event stream joins the headlines as it comes (newest first, like the
## server's own), in its class's tone, with the bodies it names.
func note(text: String, tone: String, indent: int = 0, refs: Array[Dictionary] = []) -> void:
	var line := Bodies.Headline.new(text, tone, time)
	line.indent = indent
	line.refs = refs
	_headline(line)


func _headline(line: Bodies.Headline) -> void:
	headlines.push_front(line)
	headlines.resize(mini(headlines.size(), LOG_KEPT))


func describe(line: Bodies.Headline) -> String:
	if not line.subject:
		return line.text
	return line.text.format([names.get(line.subject, line.fallback)])


func worker_label(worker: Bodies.Worker) -> String:
	return names.get(worker.id, "%s %s" % ["proxy" if worker.is_proxy_worker else "worker", worker.id.substr(0, 8)])


## A body's name uncut where `shown` is the cut name the view shows for it; `shown` itself for a
## body named otherwise.
func whole_name(id: String, shown: String) -> String:
	return whole_names[id] if whole_names.has(id) and names.get(id) == shown else shown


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


## Names from the stream and the boards. An evaluation the API's page has described keeps the name
## of what it builds: a later name for it from elsewhere (the job board names an evaluation by its
## task, the same for every request of that task) is passed over unless it is `described` too,
## and the catch-all task's name is never a body's name (`request <short id>` until the page says more).
func _resolve(resolved: Dictionary, described: bool = false) -> void:
	for id in resolved:
		var name := Bodies.fit_name_to_screen(resolved[id])
		if EvaluationNaming.is_catch_all(name):
			name = "request %s" % str(id).left(8)
		if not name or names.get(id) == name:
			continue
		if not described and evaluations.has(id) and evaluations[id].described:
			continue
		names[id] = name
		whole_names[id] = Bodies.printable_name(resolved[id], Bodies.WHOLE_NAME_LENGTH)
		for bodies in [workers, caches]:
			if bodies.has(id):
				bodies[id].born = time
		if evaluations.has(id):
			evaluations[id].label = name


## The API's page for an evaluation names it by what it builds (EvaluationNaming): the label,
## the headlines' name for it and its card's tag and source follow; an evaluation the world no
## longer shows is left alone.
func _describe(described: Effects.EvaluationDescribed) -> void:
	var evaluation: Bodies.Evaluation = evaluations.get(described.evaluation_id)
	if evaluation == null:
		return
	evaluation.task_name = described.task_name
	evaluation.task_display = described.task_display
	evaluation.attrs = described.attrs
	evaluation.source = EvaluationNaming.source_of(described.repository, described.commit)
	evaluation.described = true
	_resolve({evaluation.id: EvaluationNaming.label_of(described.attrs, described.task_name, evaluation.id, evaluation.source)}, true)


func move_body_name_into_logs(id: String) -> void:
	if not names.has(id):
		return
	for line in headlines + messages:
		if line.subject == id:
			line.fallback = names[id]
	names.erase(id)
	whole_names.erase(id)


func _list_caches(listed: Dictionary) -> void:
	for id in listed:
		_cache(id)
	_resolve(listed)


func spawn(effects: Array) -> void:
	if not effects.is_empty() and effects[0] is Spark:
		var room := MAX_SPARKS - sparks
		if room <= 0:
			return
		if effects.size() > room:
			effects = effects.slice(0, room)
		sparks += effects.size()
	for effect in effects:
		if effect is Comet:
			comets_live += 1
			if comets > 1.0:
				effect.trail = Comet.TRAIL_TIME * TRAIL_STRETCH
	fx.append_array(effects)


## A comet along `points` (callables), leg by leg, `duration` in all; the first leg is `owner`'s
## (one comet in flight counts for the worker it belongs to) and starts `delay` seconds from now.
func spawn_comet_along_points(points: Array, color: Color, size: float, duration: float, bend: float, arrive: Callable, owner: String = "", delay: float = 0.0) -> void:
	var rest := points.slice(1)
	var leg_duration := duration / rest.size()
	var next := arrive
	if rest.size() > 1:
		next = func() -> void: spawn_comet_along_points(rest, color, size, duration - leg_duration, bend, arrive)
	var comet := Comet.new(points[0], rest[0], color, size, leg_duration, bend, next)
	comet.owner = owner
	comet.age = -delay
	spawn([comet])


## How many more comets a flow sends than the one it always sent (`comets` - 1, none at 1).
func escorts() -> int:
	return maxi(roundi(comets) - 1, 0)


## The escorts of a flow's comet: escorts() more along the same points, each STAGGER behind the
## one before, a little smaller, on a bend and at a pace of its own, the first `first` seconds
## from now; they carry no arrival. None while MAX_COMETS are in flight.
func escort(points: Array, color: Color, size: float, duration: float, bend: float, first: float = STAGGER) -> void:
	for index in escorts():
		if comets_live >= MAX_COMETS:
			return
		spawn_comet_along_points(points, color, size * ESCORT_SIZE, duration * randf_range(ESCORT_PACE.x, ESCORT_PACE.y), bend + randf_range(-ESCORT_BEND, ESCORT_BEND), Callable(), "", first + index * STAGGER)


## A flow that had no comet before `comets`: a stream of escorts() comets along the points, the
## first `delay` seconds from now. Nothing at 1.
func stream(points: Array, color: Color, size: float, duration: float, delay: float = 0.0) -> void:
	escort(points, color, size / ESCORT_SIZE, duration, randf_range(-0.3, 0.3), delay)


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


## A traffic line: the direction, the kind, how many of them the line stands for (past one) and
## their bytes together.
static func message_line(outbound: bool, kind: String, bytes: int, count: int) -> String:
	var line := "{0}  %s  %s" % ["->" if outbound else "<-", kind]
	if count > 1:
		line += "  ×%d" % count
	if bytes > 0:
		line += "  " + byte_size(bytes)
	return line


func _message(message: Effects.WorkerMessage) -> void:
	var worker := worker_body(message.worker_id)
	var newest: Bodies.Headline = messages[0] if not messages.is_empty() else null
	if newest and newest.subject == worker.id and newest.tone == message.kind and newest.outbound == message.outbound and time - newest.born < COALESCE:
		newest.count += 1  # a burst of one kind from one worker is one line that counts, not a line each
		newest.bytes += message.size
		newest.text = message_line(message.outbound, message.kind, newest.bytes, newest.count)
	else:
		var entry := Bodies.Headline.new(message_line(message.outbound, message.kind, message.size, 1), message.kind, time, worker.id, "worker %s" % worker.id.substr(0, 8))
		entry.outbound = message.outbound
		entry.bytes = message.size
		messages.push_front(entry)
		messages.resize(mini(messages.size(), LOG_KEPT))
	if message.kind in ACTIVITY:
		calm = 0.0
	if message.kind in OFFER_MESSAGE_KINDS:
		_offer(worker)
		return
	if message.kind in JOB_OFFER_REPLIES and offers.has(worker.id):
		_answer(worker)
		return
	if fx.size() > MAX_FX or comets_of(worker.id) >= WORKER_FX:
		return
	if VmMoons.exec_message(self, message, worker):
		return
	var points := ProxyAsteroids.message_route_points(self, worker)
	if not message.outbound:
		points.reverse()
	var arrive := func() -> void:
		if message.outbound:
			worker.heat = pop(worker.heat)
		else:
			core_flash = maxf(core_flash, 0.35 * quiet())
	var route := RandomNumberGenerator.new()
	route.seed = hash("%s:%s:%s" % [message.worker_id, message.job_id, message.kind]) if message.job_id else randi()
	var size := Comet.size_from_byte_count(message.size)
	fx_by_worker[worker.id] = comets_of(worker.id) + 1
	var duration := route.randf_range(0.55, 0.9)
	var bend := route.randf_range(-0.3, 0.3)
	spawn_comet_along_points(points, Palette.message(message.kind), size, duration, bend, arrive, worker.id)
	escort(points, Palette.message(message.kind), size, duration, bend)


## The comets in flight for a worker.
func comets_of(worker_id: String) -> int:
	return int(fx_by_worker.get(worker_id, 0))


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


## What the worker list says each worker offers (its systems, assigned jobs and slots), kept on
## the bodies the view has.
func _workers_offer(offers: Dictionary) -> void:
	for id in offers:
		var worker: Bodies.Worker = workers.get(id)
		if worker == null:
			continue
		var offer: Dictionary = offers[id]
		if offer.has("systems"):
			worker.systems = offer["systems"]
		worker.assigned = int(offer.get("assigned", worker.assigned))
		worker.slots = int(offer.get("slots", worker.slots))


## What the cache list says about each cache (priority, public, storage limit), kept on the
## bodies the view has.
func _note_caches(facts: Dictionary) -> void:
	for id in facts:
		var cache: Bodies.Cache = caches.get(id)
		if cache == null:
			continue
		var fact: Dictionary = facts[id]
		cache.priority = fact.get("priority", cache.priority)
		cache.public = fact.get("public", cache.public)
		cache.storage_gb = int(fact.get("storage_gb", cache.storage_gb))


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
	evaluation.flash = pop(evaluation.flash)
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
		escort([server_position, anchor], Palette.PROGRESS, 0.07, 0.9, 0.2)
		return
	if change.phase == evaluation.phase:
		return
	evaluation.phase = change.phase
	if change.phase == "aborted":
		_abort_builds(evaluation)
	elif change.phase not in Bodies.TERMINAL_PHASES:
		aborted_ids.erase(evaluation.id)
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
		jolt(1.0)
		spawn(Spark.burst(evaluation.position, color, 120, 9.8, 1.8))
		spawn([Ripple.new(anchor, color, 4.7, 1.2, 0.12)])


func _build_changed(change: Effects.BuildChanged) -> void:
	var evaluation_id: String = change.evaluation_id if change.evaluation_id else build_owner.get(change.build_id, "")
	if aborted_ids.has(evaluation_id) and change.state in UNFINISHED_BUILD_STATES:
		return  # the evaluation is aborted: a late queued or building event draws no dot
	if not evaluations.has(evaluation_id):
		if not evaluation_id or change.state not in UNFINISHED_BUILD_STATES:
			return
		_evaluation(evaluation_id).phase = "building"
	var evaluation: Bodies.Evaluation = evaluations[evaluation_id]
	evaluation.count(change.build_id, change.state)
	build_owner[change.build_id] = evaluation.id
	if not evaluation.builds.has(change.build_id) and change.state in UNFINISHED_BUILD_STATES and comets > 1.0 and comets_live < MAX_COMETS:
		_fan_out(evaluation)
	var build := _build(evaluation, change.build_id)
	if change.derivation_build:
		_link_derivation(build, change.derivation_build)
	if build.state == change.state:
		return
	var restarted := build.finished
	build.state = change.state
	build.alpha = 1.0
	build.dead_at = time if change.state in EventParser.BAD else -1.0
	if not build.finished:
		build.stored = false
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
		var from := build.position
		stream([func() -> Vector3: return from, server_position], color, 0.075, 0.9)
	elif change.state in EventParser.BAD:
		jolt(0.5)
		spawn(Spark.burst(build.position, color, 45, 6.4, 1.3))
		spawn([Ripple.new(func() -> Vector3: return build.position, color, 1.3, 0.8, 0.05)])


## A build joins an evaluation's graph: one comet from the server to the evaluation, FAN_GAP
## behind the last of the same graph, FAN_OUT at most at once (see `comets`).
func _fan_out(evaluation: Bodies.Evaluation) -> void:
	evaluation.fanned = maxf(evaluation.fanned, time) + FAN_GAP
	if evaluation.fanned - time > FAN_OUT * FAN_GAP:
		evaluation.fanned = time + FAN_OUT * FAN_GAP
		return
	var comet := Comet.new(server_position, func() -> Vector3: return evaluation.position, Palette.state("queued"), 0.06, randf_range(0.8, 1.1), randf_range(-0.3, 0.3))
	comet.age = time - evaluation.fanned
	spawn([comet])


## The fleet feed's word on which builds have an output in a binary cache of the instance: their
## dots vanish once the build has finished and fallen into its evaluation (an active build keeps
## its dot until then; a substituted build counts as stored without a row).
func observe_cached(rows: Array) -> void:
	for row in rows:
		if row is Fleet.Cached and not row.build.is_empty():
			cached_ids[row.build] = row.cache
	while cached_ids.size() > CACHED_REMEMBERED:
		cached_ids.erase(cached_ids.keys()[0])


## The fleet feed's word on the evaluations' status: an evaluation the view holds as active that
## the feed's database shows finished settles (completed, failed, aborted) without the fanfare of
## a live transition, and an aborted one loses its unfinished dots at once; later queued or
## building events of an aborted evaluation draw nothing (the event stream never repeats an
## abort, so a view that connected after it would keep those dots in orbit for good). The feed
## makes no bodies of its own.
func observe_evaluations(rows: Array) -> void:
	for row in rows:
		if not row is Fleet.EvaluationStatus or row.id.is_empty():
			continue
		if row.status == "aborted":
			_remember_aborted(row.id)
		if evaluations.has(row.id) and row.status in Bodies.TERMINAL_PHASES and not evaluations[row.id].finished:
			_settle(evaluations[row.id], row.status)


func _settle(evaluation: Bodies.Evaluation, phase: String) -> void:
	evaluation.phase = phase
	evaluation.idle = minf(evaluation.idle, EVAL_LINGER)
	_send_home(evaluation)
	SplitEvaluation.merge(self, evaluation)
	if phase == "aborted":
		_abort_builds(evaluation)
	for build in evaluation.builds.values():
		_send_build_home(evaluation, build)


## An aborted evaluation's unfinished builds are aborted too: their dots leave at once, the counts say so.
func _abort_builds(evaluation: Bodies.Evaluation) -> void:
	_remember_aborted(evaluation.id)
	for build in evaluation.builds.values().duplicate():
		if not build.finished:
			evaluation.count(build.id, "aborted")
			build.state = "aborted"
			_drop_build(evaluation, build)


func _remember_aborted(evaluation_id: String) -> void:
	aborted_ids[evaluation_id] = true
	while aborted_ids.size() > ABORTED_REMEMBERED:
		aborted_ids.erase(aborted_ids.keys()[0])


## A dot leaves for good (the counts keep the build): nothing its derivation build was tied to stays.
func _drop_build(evaluation: Bodies.Evaluation, build: Bodies.Build) -> void:
	_unlink_derivation(build)
	dispatched.erase(build.derivation_build)
	assigned_evaluation.erase(build.derivation_build)
	evaluation.builds.erase(build.id)


## A stored dot leaves: into the binary cache body that holds it when the view has one of that
## name (it flies there and vanishes on arrival), else it fades where it is.
func _mark_stored(build: Bodies.Build, cache_name: String = "") -> void:
	if build.stored:
		return
	build.stored = true
	build.stored_at = time
	var cache := _cache_named(cache_name)
	if cache:
		build.bound = cache.id
		build.electron.jump("cache:%s" % cache.id, func() -> Vector3: return cache.position, Orbit.new(0.0, 0.0, 0.0, 0.0))
		var from := build.position
		stream([func() -> Vector3: return from, func() -> Vector3: return cache.position], Palette.STORE, 0.07, 1.1)


func _cache_named(name: String) -> Bodies.Cache:
	if name.is_empty():
		return null
	for cache in caches.values():
		if cache_label(cache).nocasecmp_to(name) == 0:
			return cache
	return null


## A dot lands in its cache: the cache lights up and sparks mark the arrival.
func _land(build: Bodies.Build) -> void:
	var cache: Bodies.Cache = caches.get(build.bound)
	if cache:
		cache.flash = 1.0
		cache.landed += 1
		spawn(Spark.burst(cache.position, Palette.STORE, 10, 3.0, 0.8))


## How many builds the evaluations hold now.
func build_count() -> int:
	var count := 0
	for evaluation in evaluations.values():
		count += evaluation.builds.size()
	return count


## The event stream opened (or caught up after a lag): what arrives now is the initial state.
func stream_opened() -> void:
	stream_opened_at = time
	swept_since_open = false


## Whether a substitution seen now belongs to the initial state rather than to live work: before
## the stream ever opened, until the feed has swept its substitutions since the stream opened,
## and for INITIAL_SETTLE seconds after it opened. A console that connects mid-evaluation learns
## of builds the server substituted long ago, and the feed keeps only its newest rows, so such a
## build may never get a row: it is no unresolved source, just history.
func initial_state() -> bool:
	return stream_opened_at < 0.0 or not swept_since_open or time - stream_opened_at < INITIAL_SETTLE


## A substituted build streaks in on a comet from its source. The API reports only the transition,
## not the source: the fleet feed names it (where the server's probe found the build), so the build
## waits, hidden, until the feed's row arrives or SUBSTITUTION_GRACE runs out. A build of the
## initial state (initial_state) waits in sight instead, with no grace to run out: a row that
## comes names it, none leaves it as it is, never the unresolved beacon. Without a feed it
## streaks at once: from a cache of the instance the evaluation uploads to (any cache known, else)
## in the state's colour, or from the unknown-source beacon.
func _substitute(evaluation: Bodies.Evaluation, build: Bodies.Build, color: Color) -> void:
	var key := substitution_key(build)
	if substitution_rows.has(key):
		build.incoming = true
		_streak(evaluation, build, color, substitution_rows[key])
	elif substitutions_fed:
		var initial := initial_state()
		build.incoming = not initial
		pending_substitutions[key] = {"evaluation": evaluation, "build": build, "color": color, "since": time, "initial": initial}
	else:
		build.incoming = true
		_streak(evaluation, build, color, null)


static func substitution_key(build: Bodies.Build) -> String:
	return build.derivation_build if build.derivation_build else build.id


## The fleet feed's substitutions: every row's source appears (its beacon, the first time), a row
## names the source of a build still waiting, and the feed's totals reach the legend. Rows that
## come without totals (a lean feed's own route) leave the counts as they were.
func observe_substitutions(rows: Array, totals: Variant = null) -> void:
	substitutions_fed = true
	swept_since_open = true
	for row in rows:
		if not row is Fleet.Substitution or row.build.is_empty():
			continue
		var known: Fleet.Substitution = substitution_rows.get(row.build)
		if known == null or (known.kind == Substituters.UNRESOLVED and row.kind != Substituters.UNRESOLVED):
			substitution_rows[row.build] = row
			substituters.observe(row.source, row.kind, time)
			var cache := cache_for_source(row.source, row.cache_id if row.kind == "cache" else "")
			if cache:
				substituters.fold(row.source, cache.id)
		if pending_substitutions.has(row.build):
			var waiting: Dictionary = pending_substitutions[row.build]
			pending_substitutions.erase(row.build)
			_streak(waiting["evaluation"], waiting["build"], waiting["color"], row)
		elif unnamed_streaks.has(row.build) and row.kind != Substituters.UNRESOLVED:
			var label := str(unnamed_streaks[row.build])
			unnamed_streaks.erase(row.build)
			_reattribute(row, label)
	while substitution_rows.size() > SUBSTITUTIONS_REMEMBERED:
		substitution_rows.erase(substitution_rows.keys()[0])
	if totals is Array:
		substituters.retotal(totals, time)
	_fold_sources()


## A build the feed did not name within the grace streaks in from the unresolved beacon under its
## own label, and is remembered with it so a late row can still name it (as is a build the feed
## named with an unresolved label: a later row that names its source moves the streak). A build
## of the initial state never does: it is forgotten quietly after INITIAL_REMEMBERED seconds.
func _expire_pending_substitutions() -> void:
	for key in pending_substitutions.keys():
		var waiting: Dictionary = pending_substitutions[key]
		if waiting.get("initial", false):
			if time - waiting["since"] >= INITIAL_REMEMBERED:
				pending_substitutions.erase(key)
			continue
		if time - waiting["since"] >= SUBSTITUTION_GRACE:
			pending_substitutions.erase(key)
			_streak(waiting["evaluation"], waiting["build"], waiting["color"], null, true)
			unnamed_streaks[key] = feed_label(waiting["build"])
			while unnamed_streaks.size() > UNNAMED_REMEMBERED:
				unnamed_streaks.erase(unnamed_streaks.keys()[0])


## The label of a build the feed named no source for: identifying, by its substitution key.
static func feed_label(build: Bodies.Build) -> String:
	return "%s feed/%s" % [Substituters.UNRESOLVED, substitution_key(build).left(8)]


static func _note(row: Fleet.Substitution) -> String:
	return Substituters.note_of(row.worker, row.dispatched_job, row.signed_by) if row else ""


## A late row for a build that streaked from the unresolved beacon: the streak moves to the row's
## source (the beacon or the cache body it is folded into lights), the unresolved beacon loses it
## and its label, and the counts follow; the comet has flown, nothing flies again.
func _reattribute(row: Fleet.Substitution, label: String = "") -> void:
	substituters.unstreak(Substituters.UNRESOLVED, label)
	substitutions["unresolved"] = int(substitutions.get("unresolved", 0)) - 1
	if substitutions["unresolved"] <= 0:
		substitutions.erase("unresolved")
	substitutions[row.kind] = int(substitutions.get(row.kind, 0)) + 1
	substituters.streak(row.source, row.kind, row.name, time, _note(row))
	var cache := cache_for_source(row.source, row.cache_id if row.kind == "cache" else "")
	if cache:
		cache.flash = 1.0
		substituters.fold(row.source, cache.id)


## The streak itself: from the cache body when the source is a binary cache the view knows (by the
## feed's id or by name; or, unnamed and without a feed, a cache the evaluation uploads to), in
## the state's colour, the cache lit and the source's count kept on it; else from the source's
## stack in the stack's own colour, which pulses and remembers the name. It lands where the
## download goes (SubstitutionLanding): on the fleet host whose store takes it (its ring bursts
## and it counts the landing), on the worker evaluating it (heated), else on the build's dot.
func _streak(evaluation: Bodies.Evaluation, build: Bodies.Build, color: Color, row: Fleet.Substitution, unnamed: bool = false) -> void:
	var kind := row.kind if row else Substituters.UNRESOLVED
	var source := row.source if row else feed_label(build)
	var name := row.name if row else ""
	var note := _note(row)
	var tint := color
	var from: Callable
	var cache: Bodies.Cache = null
	if row:
		cache = cache_for_source(row.source, row.cache_id if row.kind == "cache" else "")
	if cache == null and row == null and not unnamed:
		var sources := _substitution_caches(evaluation)
		if not sources.is_empty():
			cache = sources.pick_random()
			kind = "cache"
	if cache:
		var body := cache
		from = func() -> Vector3: return body.position
		body.flash = 1.0
		if row:
			substituters.streak(source, kind, name, time, note)
			substituters.fold(source, body.id)
	else:
		var entry := substituters.streak(source, kind, name, time, note)
		tint = entry.color
		from = func() -> Vector3: return entry.position
		if entry.id == Substituters.UNRESOLVED and not unnamed:
			unnamed_streaks[substitution_key(build)] = ("%s · %s" % [name, source]) if name else source
			while unnamed_streaks.size() > UNNAMED_REMEMBERED:
				unnamed_streaks.erase(unnamed_streaks.keys()[0])
	substitutions[kind] = int(substitutions.get(kind, 0)) + 1
	var landing := SubstitutionLanding.resolve(row, evaluation, workers, moons, links)
	var target: Callable
	var land: Callable
	match landing["kind"]:
		"moon":
			var moon: FleetMoons.Moon = moons.moons[landing["id"]]
			target = func() -> Vector3: return moon.position
			land = func() -> void:
				build.incoming = false
				build.flash = pop(build.flash)
				moon.flash = pop(moon.flash)
				moon.landed += 1
		"worker":
			var worker: Bodies.Worker = workers[landing["id"]]
			target = func() -> Vector3: return worker.position
			land = func() -> void:
				build.incoming = false
				build.flash = pop(build.flash)
				worker.heat = pop(worker.heat)
		_:
			target = func() -> Vector3: return build.position
			land = func() -> void:
				build.incoming = false
				build.flash = pop(build.flash)
	if streaks >= MAX_STREAKS:
		land.call()  # the sky is full of streaks: this one lands at once, counted and lit
		return
	streaks += 1
	var arrive := func() -> void:
		streaks = maxi(streaks - 1, 0)
		land.call()
		spawn(Spark.burst(target.call(), tint, 18, 3.8, 0.9))
	var bend := randf_range(-0.3, 0.3)
	spawn([Comet.new(from, target, tint, 0.085, randf_range(1.0, 1.4), bend, arrive)])
	escort([from, target], tint, 0.085, 1.2, bend)


## The caches a substitution for the evaluation may come from: the ones it uploads to, else every cache known.
func _substitution_caches(evaluation: Bodies.Evaluation) -> Array:
	var sources: Array = evaluation.uploads.keys().filter(func(id: String): return caches.has(id)).map(func(id: String): return caches[id])
	return sources if not sources.is_empty() else caches.values()


func _dispatch(dispatch: Effects.JobDispatched) -> void:
	var worker := worker_body(dispatch.worker_id)
	worker.heat = pop(worker.heat)
	if offers.has(worker.id):
		offers[worker.id].score = dispatch.score
	stream(ProxyAsteroids.message_route_points(self, worker), Palette.state("building") if dispatch.derivation_build else Palette.state("evaluating"), 0.085, 0.8)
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
	var orbit := _worker_shell(job, worker.id) if job is Bodies.Evaluation else _worker_orbit(worker.id)
	job.electron.jump(worker_host(worker.id), func() -> Vector3: return worker.position, orbit, 2 * SHOCK_TIME)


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
	if evaluation.entering:
		return
	if evaluation.electron.host != SERVER:
		evaluation.shell = -1
		_take_lane_slot(evaluation, _flight_lane(evaluation.slot))
		evaluation.electron.jump(SERVER, server_position, _server_orbit(evaluation.lane))


## A build returns to its evaluation: a finished one falls to the centre (and is absorbed there), an
## active or a failed one to its orbit (a failed dot fades out there).
func _send_build_home(evaluation: Bodies.Evaluation, build: Bodies.Build) -> void:
	var host := evaluation_host(evaluation.id)
	if build.finished and not build.dying:
		build.electron.jump(host, follow(evaluation.electron), Orbit.new(0.0, 0.0, 0.0, 0.0))
	elif build.electron.host != host:
		build.electron.jump(host, follow(evaluation.electron), _build_orbit(build.index))


func _join(evaluation: Bodies.Evaluation, group: String) -> void:
	if evaluation.group == group:
		return
	var slot := _lane(group)
	evaluation.group = group
	evaluation.slot = slot
	if evaluation.electron.host == SERVER and slot % HOME_LANES != evaluation.lane:
		var lane := _flight_lane(slot)
		if lane != evaluation.lane:
			_take_lane_slot(evaluation, lane)
			evaluation.electron.jump(SERVER, server_position, _server_orbit(lane))


func _pulse(kind: String) -> void:
	core_flash = 1.0
	if kind == "graph":
		_erupt()


static func flare_height() -> float:
	var roll := randf()
	return SUN_RADIUS * (0.02 + 0.08 * roll + 0.5 * pow(roll, 14.0))


func _erupt() -> void:
	var root := Vector3(randfn(0, 1), randfn(0, 1) * 0.6, randfn(0, 1)).normalized()
	var height := flare_height() * sun_size
	spawn([Flare.new(root, sun_radius(), height, FLARE_COLOR, 4.0 + height * 2.0)])


func _store(cache_id: String) -> void:
	var cache := _cache(cache_id)
	var arrive := func() -> void: cache.flash = 1.0
	var at_cache := func() -> Vector3: return cache.position
	var bend := randf_range(-0.2, 0.2)
	spawn([Comet.new(server_position, at_cache, Palette.STORE, 0.1, 1.3, bend, arrive)])
	escort([server_position, at_cache], Palette.STORE, 0.1, 1.3, bend)


func _query_caches() -> void:
	for cache in caches.values():
		var arrive := func() -> void: cache.flash = maxf(cache.flash, 0.4)
		spawn([Echo.new(server_position, func() -> Vector3: return cache.position, Palette.PING, 0.4, ECHO_TIME, arrive)])


func _cache(cache_id: String) -> Bodies.Cache:
	if not caches.has(cache_id):
		caches[cache_id] = Bodies.Cache.new(cache_id, time)
		_place_caches()
		_fold_sources()
	return caches[cache_id]


## The binary cache body a substitution source is: the one the feed names by id, else the one
## whose name is the source's (case aside); null when the view has no such body.
func cache_for_source(source: String, cache_id: String = "") -> Bodies.Cache:
	if cache_id and caches.has(cache_id):
		return caches[cache_id]
	if source.is_empty():
		return null
	for cache in caches.values():
		if cache_label(cache).nocasecmp_to(source) == 0 or names.get(cache.id, "").nocasecmp_to(source) == 0:
			return cache
	return null


## Every source that is a binary cache the view draws is folded into that body (a body or a name
## may come after the source was first seen).
func _fold_sources() -> void:
	for entry in substituters.entries.values():
		if entry.folded:
			continue
		var cache := cache_for_source(entry.display)
		if cache:
			substituters.fold(entry.id, cache.id)


## A new cache appears in its slot of the band; the ones already there ease to theirs
## (_settle_caches), never jump.
func _place_caches() -> void:
	var ids := caches.keys()
	ids.sort()
	for index in ids.size():
		var cache: Bodies.Cache = caches[ids[index]]
		if not cache.placed:
			cache.placed = true
			cache.position = Bodies.band_slot(index, ids.size(), true, band_height)


func _settle_caches(dt: float) -> void:
	var ids := caches.keys()
	ids.sort()
	for index in ids.size():
		var cache: Bodies.Cache = caches[ids[index]]
		cache.position = Spacing.glide(cache._orbit, Bodies.band_slot(index, ids.size(), true, band_height), dt)


func worker_body(worker_id: String) -> Bodies.Worker:
	if not workers.has(worker_id):
		workers[worker_id] = Bodies.Worker.new(worker_id, 0.0, time)
		ProxyAsteroids.assign_orbit_target_angles(self)
		_seat_newcomers()
		workers[worker_id].seated = false
		_place_worker(workers[worker_id])
	return workers[worker_id]


## The ring turns to where the workers already seated on it are closest to their new slots, so
## a worker coming or going moves the others as little as it can.
func _turn_ring() -> void:
	var angles := PackedFloat32Array()
	var slots := PackedFloat32Array()
	for worker in workers.values():
		if worker.seated and not worker.is_proxy_worker:
			angles.append(worker.angle)
			slots.append(worker.target)
	if not angles.is_empty():
		ring_turn = Spacing.ring_turn(angles, slots)


## The workers that just came take their slots: straight into them (they grow in there), never
## sliding round the ring past the others. Workers that come together are seated together, once
## the last of them has its slot.
func _seat_newcomers() -> void:
	_turn_ring()
	for worker in workers.values():
		if not worker.seated:
			worker.angle = worker.target + ring_turn
			_place_worker(worker)
	for worker in workers.values():
		if worker.presence > 0.0:
			worker.seated = true


## The workers on the ring: every one but the proxies (asteroids on a lower orbit).
func ring_workers() -> int:
	var count := 0
	for worker in workers.values():
		if not worker.is_proxy_worker:
			count += 1
	return count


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
	_turn_ring()


func _evaluation(evaluation_id: String, group: String = "") -> Bodies.Evaluation:
	if not evaluations.has(evaluation_id):
		var lane_group := group if group else evaluation_id
		var slot := _lane(lane_group)
		var lane := _flight_lane(slot)
		var electron := Electron.new(SERVER, server_position, _server_orbit(lane), server_position(), 0.0)
		var evaluation := Bodies.Evaluation.new(evaluation_id, names.get(evaluation_id, evaluation_id.substr(0, 8)), slot, lane_group, electron, time)
		_seq += 1
		evaluation.seq = _seq
		_take_lane_slot(evaluation, lane)
		evaluations[evaluation_id] = evaluation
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
		var build := Bodies.Build.new(build_id, index, electron)
		build.evaluation_id = evaluation.id
		evaluation.builds[build_id] = build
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


## The lane an evaluation of the group in `slot` flies in: the group's own (slot by slot round the
## EVAL_LANES), or the emptiest once that one holds LANE_ROOM.
func _flight_lane(slot: int) -> int:
	var counts := PackedInt32Array()
	counts.resize(EVAL_LANES)
	for evaluation in evaluations.values():
		if evaluation.electron.host == SERVER:
			counts[evaluation.lane] += 1
	var home := slot % HOME_LANES
	if counts[home] < LANE_ROOM:
		return home
	var best := home
	for lane in EVAL_LANES:
		if counts[lane] < counts[best]:
			best = lane
	return best


## How fast the lanes turn (radians per second): all of them together, one slow wheel round the
## server, so no evaluation ever passes another and their names do not keep changing hands.
static func lane_speed(_lane: int) -> float:
	return -LANE_TURN


## A lane's orbit around the server: one radius and one plane per lane, so two evaluations of a
## lane can only meet by their turn along it, and the world keeps those apart (_space_lanes).
## The orbit does not advance by itself: its phase is the lane's turn plus the body's offset.
func _server_orbit(lane: int) -> Orbit:
	return Orbit.new(EVAL_ORBIT + EVAL_LANE * lane, 0.08 + 0.04 * lane, lane * GOLDEN_ANGLE, 0.0)


## The evaluations around the server by lane.
func _lanes() -> Array:
	var lanes := []
	for lane in EVAL_LANES:
		lanes.append([])
	for evaluation in evaluations.values():
		if evaluation.electron.host == SERVER:
			lanes[evaluation.lane].append(evaluation)
	return lanes


## The turn between the two closest of `count` evaluations of a lane at worst (their places are
## Spacing.spread of their slots: 1 / the next power of two).
static func lane_gap(count: int) -> float:
	var places := 1
	while places < count:
		places *= 2
	return TAU / places


## The free room an evaluation has for its name (world units): around the server its share of
## its lane, around a worker the worker's own orbits.
func label_room(evaluation: Bodies.Evaluation) -> float:
	if evaluation.electron.host != SERVER:
		return 2.0 * WORKER_ORBIT_MAX
	var count := 0
	for other in evaluations.values():
		if other.electron.host == SERVER and other.lane == evaluation.lane:
			count += 1
	return LABEL_ROOM * lane_gap(count) * (EVAL_ORBIT + EVAL_LANE * evaluation.lane)


## An evaluation takes the lowest free slot of its lane and with it a place on the lane that is
## its own for as long as it flies there (Spacing.spread): nobody moves over when another comes
## or goes, and any few are spread round the whole lane.
func _take_lane_slot(evaluation: Bodies.Evaluation, lane: int) -> void:
	var taken := []
	for other in evaluations.values():
		if other != evaluation and other.electron.host == SERVER and other.lane == lane:
			taken.append(other.lane_slot)
	evaluation.lane = lane
	evaluation.lane_slot = Spacing.free_slot(taken)
	evaluation.offset = _lane_place(lane, evaluation.lane_slot)


func _lane_place(lane: int, slot: int) -> float:
	return -signf(lane_speed(lane)) * Spacing.spread(slot) * TAU


## Every evaluation around the server rides its lane's turn at its own place.
func _space_lanes(dt: float) -> void:
	for evaluation in evaluations.values():
		if evaluation.electron.host != SERVER:
			continue
		evaluation.offset = Spacing.step(evaluation.offset, _lane_place(evaluation.lane, evaluation.lane_slot), dt, Spacing.MAX_TURN)
		evaluation.electron.orbit.phase = lane_speed(evaluation.lane) * Calm.beat(time) + evaluation.offset


func _build_orbit(index: int) -> Orbit:
	var radius := BUILD_ORBIT + 0.17 * sqrt(index)
	return Orbit.new(radius, 0.7, index * GOLDEN_ANGLE, Orbit.kepler_speed(radius, 1) * 1.6, randf() * TAU)


## An evaluation's orbit around a worker: a shell of its own while the worker holds up to
## WORKER_SHELLS of them (radii more than a body apart, so they cannot meet whatever their
## planes), then shells shared evenly: one plane and one speed per shell, WORKER_SHELL_ROOM
## places round it.
func _worker_shell(evaluation: Bodies.Evaluation, worker_id: String) -> Orbit:
	var host := worker_host(worker_id)
	var taken := []
	for other in evaluations.values():
		if other != evaluation and other.electron.host == host and other.shell >= 0:
			taken.append(other.shell)
	evaluation.shell = Spacing.free_slot(taken)
	var shell := evaluation.shell % WORKER_SHELLS
	var place := evaluation.shell / WORKER_SHELLS
	var radius := WORKER_SHELL_BASE + worker_swell(worker_id) + WORKER_SHELL_GAP * shell
	var speed := Orbit.kepler_speed(radius, 1) * 1.3
	var seed := float(absi(hash(worker_id)) % 628) / 100.0
	return Orbit.new(radius, 0.3 + 0.15 * shell, seed + shell * GOLDEN_ANGLE, speed, speed * time + seed + place * TAU / WORKER_SHELL_ROOM)


func _worker_orbit(worker_id: String) -> Orbit:
	var radius := 2.6 + worker_swell(worker_id) + 0.7 * (_electrons_on(worker_host(worker_id)) % 5)
	return Orbit.new(radius, randf_range(0.3, 0.9), randf() * TAU, Orbit.kepler_speed(radius, 1) * 1.3, randf() * TAU)


func _update_workers(dt: float) -> void:
	if workers.values().any(func(worker: Bodies.Worker) -> bool: return not worker.seated):
		_seat_newcomers()
		for worker in workers.values():
			worker.seated = true
	worker_ring = Spacing.step(worker_ring, ring_goal(), dt)
	sun_size = Spacing.step(sun_size, sun_goal, dt)
	for worker in workers.values():
		worker.size = Spacing.step(worker.size, worker.size_goal, dt)
		worker.angle = Spacing.turn(worker.angle, worker.target + ring_turn, dt)
		var leaving: bool = not worker.connected and worker.offline_seconds > offline_visible - Spacing.GROW
		worker.presence = move_toward(worker.presence, 0.0 if leaving else 1.0, dt / Spacing.GROW)
		worker.heat *= pow(0.25, dt)
		worker.smoothed_cpu = lerpf(0.0 if worker.cpu == null else worker.cpu / 100.0, worker.smoothed_cpu, pow(0.3, dt))
		if worker.proxy_worker_id:
			worker.attach_amount = move_toward(worker.attach_amount, 1.0 if worker.connected else 0.0, dt / ProxyAsteroids.WORKER_ATTACH_SECONDS)
		else:
			worker.link = move_toward(worker.link, 1.0 if worker.connected else 0.0, dt / LINK_FADE)
		_place_worker(worker)
		if not worker.connected:
			worker.offline_seconds += dt
			if worker.attach_amount <= 0.0 or worker.offline_seconds > offline_visible:
				_remove_offline_worker(worker)
		if worker.unstable and randf() < dt * UNSTABLE_SPARK_RATE:
			spawn(Spark.burst(worker.position, Palette.cpu(worker.cpu), 8, 3.0, 0.6))


func _update_evaluations(dt: float) -> void:
	_crowd_turn += 1
	_space_lanes(dt)
	for evaluation in evaluations.values().duplicate():
		evaluation.flash *= pow(0.1, dt)
		evaluation.idle += dt
		evaluation.alpha = 1.0 - clampf((evaluation.idle - _get_evaluation_fade_delay(evaluation)) / EVAL_FADE, 0.0, 1.0)
		if evaluation.entering:
			evaluation.alpha = 1.0 - Electron.ease_in_out(clampf(evaluation.electron.hop, 0.0, 1.0)) * 0.85
			if evaluation.electron.hop >= 1.0:
				evaluation.alpha = 0.0
		if evaluation.alpha <= 0.0:
			_retire(evaluation)
			continue
		evaluation.electron.update(dt)
		SplitEvaluation.update(evaluation, dt)
		var turns := maxi(1, ceili(float(evaluation.builds.size()) / CROWD_STEPPED))
		for build in evaluation.builds.values().duplicate():
			var moves: bool = turns == 1 or (build.index + _crowd_turn) % turns == 0
			if build.dying:
				build.alpha = 1.0 - clampf((time - build.dead_at) / DEAD_FADE, 0.0, 1.0)
				if build.alpha <= 0.0:
					_drop_build(evaluation, build)  # it failed and faded out: the dot leaves, the counts stay exact
					continue
			if build.absorbed and not build.stored and (build.state == "substituted" or cached_ids.has(build.derivation_build) or cached_ids.has(build.id)):
				_mark_stored(build, "" if build.state == "substituted" else str(cached_ids.get(build.derivation_build, cached_ids.get(build.id, ""))))
			if build.stored and build.bound:
				if moves:
					build.electron.update(dt * turns)
				if build.electron.hop >= 1.0:
					_land(build)
					evaluation.builds.erase(build.id)  # its output is stored: the dot went into the cache, the counts stay exact
				continue
			if build.stored:
				build.alpha = 1.0 - clampf((time - build.stored_at) / CACHED_FADE, 0.0, 1.0)
				if build.alpha <= 0.0:
					evaluation.builds.erase(build.id)  # its output is stored: the dot leaves, the counts stay exact
					continue
			build.flash *= pow(0.1, dt)
			if moves:
				build.electron.update(dt * turns)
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
	for build_id in evaluation.build_states:
		build_owner.erase(build_id)
	for build in evaluation.builds.values():
		_unlink_derivation(build)
	for derivation_build in assigned_evaluation.keys():
		if assigned_evaluation[derivation_build] == evaluation.id:
			assigned_evaluation.erase(derivation_build)
			dispatched.erase(derivation_build)
	move_body_name_into_logs(evaluation.id)


func _place_worker(worker: Bodies.Worker) -> void:
	var angle := worker.angle + Calm.beat(time) * WORKER_SPIN
	var radius := worker_ring - (WORKER_RING - ProxyAsteroids.PROXY_RING) if worker.is_proxy_worker else worker_ring
	worker.position = Vector3(cos(angle), 0.0, sin(angle)) * radius
	var proxy := ProxyAsteroids.get_worker_proxy_body(self, worker)
	if proxy:
		worker.position = proxy.position.lerp(worker.position, Electron.ease_in_out(worker.attach_amount))

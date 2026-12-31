# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name StarSystem
extends Node3D
## One connection's star system: its world (the server as its sun, the workers, caches, gates
## and moons around it), its own view, its fleet, its controls and the sources that feed them,
## placed in the galaxy by its index (SPACING apart along x, so systems never overlap). The sun
## carries the project's name as a large label (what the fleet feed reports as `project`, else
## the console's title for the first system, else the server's host and port) and a status line
## under it while the link is down, when the whole system dims. The owner (Main) wires the
## sources, switches between systems and keeps the current one at the origin.

const SPACING := 320.0
## How many frames the view's labels keep one sorting of their crowd (LabelPool.sort_every).
const LABELS_SORT_EVERY := 3
const LABEL_LIFT := 1.9
const LABEL_SIZE := 168
const LABEL_PIXEL := 0.022
const LABEL_COLOR := Color("e6dcff")
const STATUS_SIZE := 72
const STATUS_PIXEL := 0.02
const STATUS_DROP := 1.5
const STATUS_COLOR := Color("ff5d5d")
## How dark a system goes while its link is down, and the seconds the dimming takes.
const DIM_MAX := 0.75
## How strong the sun's name is while a body is under it, and the seconds it takes to step back.
const TITLE_COVERED := 0.16
## The room between the system's far edge and the middle of the sun's name (a cache's name and
## half the name's own height fit in it).
const TITLE_CLEAR := 7.0
## The room between the cache band's top as seen and the middle of the sun's name (a cache's
## body, its name over it and half the sun's name).
const BAND_TITLE_CLEAR := 11.0
const TITLE_FADE := 0.5
const DIM_SETTLE := 0.6

## Seconds between two steps of the cost ledger.
const COST_STEP := 1.0

var index := 0
var options: Cli.Connection
var world := World.new()
var transmission := Transmission.new()
var queue_bodies := QueueBodies.new()
var fleet := Fleet.new()
## Whether the connection has a fleet feed, and so whether its fleet layers show (FeedGate).
var feed := FeedGate.new()
var fleet_health := FleetHealth.new()
## The fleet's job queue over time (its depth per partition, sampled from each feed).
var slurm_queue := SlurmQueue.new()
## The merge queues' colours, the evaluations' places in them and the wormhole.
var merge_queues := MergeQueues.new()
## Who the fleet's machines spent their price on while the console ran (the cost view).
var cost_ledger := CostLedger.new()
var _cost_seconds := 0.0
var fleet_moons: FleetMoons:
	set(value):
		fleet_moons = value
		world.moons = value
## The activity links from the evaluations to the fleet hosts building for them (from the fleet feed).
var build_links := BuildLinks.new()
## The node planner's show (from the fleet feed's `solver`).
var solver_show := SolverShow.new()
## How far outside the workers' ring the federation's own nodes stand when there are workers.
const FEDERATION_OUT := 14.0
## The planner's news for the event feed.
var solver_notes := SolverNotes.new()
## The node planner's console: the plans seen and the planner's lines, for the screens at the top right.
var solver_console := SolverConsole.new()
## The healer's show (from the fleet feed's `healer`).
var healer_show := HealerShow.new()
## The federation's show (from the fleet feed's `federation`).
var federation_show := FederationShow.new()
## The queued pull requests' links to their evaluations, workers and hosts (PrLinks).
var pr_links := PrLinks.new()
## What each evaluation builds, from the API (names the evaluations; none with private names hidden).
var details: EvaluationDetails
var controls := Controls.new()
## Whether this system's control server has ever answered.
var control_seen := false
var control_state := {}
var operator_events := OperatorEvents.new()
var effects := BodyEffects.new()
var log_tail := LogTail.new()
## A build's log straight from the API, for a connection without a fleet feed (no bridge to tail it).
var log_stream := BuildLogStream.new()
var view := WorldView.new()
var file_source: FileSource
## The built-in scene of `--demo`, in place of every other source.
var demo: DemoSource
var metrics: MetricsPoll
var directory: NameDirectory
var fleet_poll: FleetPoll
var stream: WebSource
var control_poll: ControlPoll
var events_poll: EventsPoll
var hide_private_names := false
## The system's links seen together: one that answers again has the others try at once.
var link_watch := LinkWatch.new()
var stream_reset := false
var events_primed := false
var parents_tick := 0
## A refused token, in the server's words ("" while the token is good).
var refused := ""
var project := ""
var dim := 0.0
var name_label := Label3D.new()
## How strong the sun's name is drawn now (1, or towards TITLE_COVERED over a body).
var title_strength := 1.0
var status_label := Label3D.new()


func _init(p_index: int = 0, p_options: Cli.Connection = null) -> void:
	index = p_index
	options = p_options if p_options else Cli.Connection.new()
	name = "System%d" % index
	position = offset_of(index)
	view.with_environment = index == 0
	view.build_links = build_links
	view.merge_queues = merge_queues
	view.pr_links = pr_links
	view.solver = solver_show
	view.healer = healer_show
	view.federation = federation_show
	world.links = build_links
	world.title = title_of("", index, options.url)
	add_child(view)
	add_child(log_tail)
	add_child(log_stream)
	_label(name_label, LABEL_SIZE, LABEL_PIXEL, LABEL_COLOR, Vector3(0.0, World.SUN_RADIUS * LABEL_LIFT, 0.0))
	_label(status_label, STATUS_SIZE, STATUS_PIXEL, STATUS_COLOR, Vector3(0.0, -World.SUN_RADIUS * STATUS_DROP, 0.0))
	status_label.visible = false
	name_label.text = world.title


func _label(label: Label3D, size: int, pixel: float, color: Color, at: Vector3) -> void:
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font = Hud.monospace(true)
	label.font_size = size
	label.pixel_size = pixel
	label.outline_size = 16
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.double_sided = true
	label.no_depth_test = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = at
	add_child(label)


## Where the system with this index sits in the galaxy.
static func offset_of(p_index: int) -> Vector3:
	return Vector3(p_index * SPACING, 0.0, 0.0)


## The system's title: the project the feed names, else the console's own title for the first
## system (the single-connection console looks as it always did), else the server's host and
## port as typed.
static func title_of(p_project: String, p_index: int, url: String) -> String:
	if p_project:
		return p_project
	if p_index == 0 or url.is_empty():
		return Header.TITLE
	return url.trim_prefix("https://").trim_prefix("http://").get_slice("/", 0)


## The feed named the project: the sun, the header, the tree's root and the list say it.
func set_project(p_project: String) -> void:
	project = p_project
	world.title = title_of(project, index, options.url)
	name_label.text = world.title


## Whether the link to the server is down: no signal, reconnecting, or the token refused.
func down() -> bool:
	return refused != "" or not transmission.connected or transmission.reconnecting > 0.0


## How each of the system's links stands now ({name: whether it is out}), for LinkWatch: the API
## polls, the event stream, the fleet feed, the control server and the operator's events, those
## the system has (a probe that found nothing there is no link).
func links_out() -> Dictionary:
	var out := {}
	if metrics:
		out["api"] = metrics.failing_for() > 0.0
	if stream:
		out["stream"] = not transmission.connected
	if fleet_poll and not fleet_poll.absent:
		out["fleet"] = fleet_poll.failing_for() > 0.0
	if control_poll and not control_poll.absent:
		out["control"] = control_poll.failing_for() > 0.0
	if events_poll and not events_poll.absent:
		out["events"] = events_poll.failing_for() > 0.0
	return out


## A link of the system answered again after failing: the others that are still out try now
## (each keeps its own growing pause when it fails again). The names of the links tried.
func retry_links() -> PackedStringArray:
	var due := link_watch.observe(links_out(), ApiSource.now())
	for link in due:
		match link:
			"api":
				metrics.retry_now()
				if directory:
					directory.release()
				if details:
					details.release()
			"stream":
				stream.retry_now()
			"fleet":
				fleet_poll.retry_now()
			"control":
				control_poll.retry_now()
			"events":
				events_poll.retry_now()
	return due


## The status line under the sun while the link is down ("" when it is up).
static func status_text(connected: bool, reconnecting: float, p_refused: String) -> String:
	if p_refused:
		return "TOKEN REFUSED"
	if not connected:
		return "NO SIGNAL"
	if reconnecting > 0.0:
		return "RECONNECTING %ds" % int(reconnecting)
	return ""


## The tone of the system's pip on the title card: bad while down, good while up.
func tone() -> String:
	return "bad" if down() else "good"


## Where every worker is now, for the moons that orbit one.
func worker_anchors() -> Dictionary:
	var anchors := {}
	for worker in world.workers.values():
		anchors[worker.id] = worker.position
	return anchors


## The server and every worker take the size of the machine the feed says they run on
## (InstanceSize; a body the feed names no machine for keeps its kind's own size). The fleet's
## hosts take theirs as the feed is observed (FleetMoons.size_of).
func size_bodies() -> void:
	world.sun_goal = InstanceSize.of_sun(fleet.dispatch.instance_type, fleet.dispatch.vcpu) if fleet.dispatch.known else 1.0
	for id in world.workers:
		var type := fleet.machine_types.worker_type(world, fleet, id)
		world.workers[id].size_goal = InstanceSize.of(type, int(fleet.machine_types.spec(type)["vcpu"])) if type else 1.0


func worker_swells() -> Dictionary:
	var swells := {}
	for worker in world.workers.values():
		if worker.size > 1.0:
			swells[worker.id] = world.worker_swell(worker.id)
	return swells


## A frame of the system: the simulation (unless paused), the link readout, the moons, the
## effects' clock, the labels and the dimming.
func tick(delta: float, step: float, paused: bool, parents_every: int) -> void:
	if not paused:
		world.update(step)
		queue_bodies.band = world.band_radius
		merge_queues.update(step, world)
		queue_bodies.tick(step)
	transmission.update(delta)
	if fleet_moons:
		parents_tick += 1
		if parents_tick % parents_every == 0:
			fleet_moons.set_parents(fleet.topology.parents(world))
			size_bodies()
		fleet_moons.worker_ring = world.worker_ring
		fleet_moons.update(step, worker_anchors(), worker_swells())
	_cost_seconds += delta
	if _cost_seconds >= COST_STEP:
		if not FleetHealth.old(fleet):
			cost_ledger.step(fleet.cost, fleet, _cost_seconds)
		_cost_seconds = 0.0
	build_links.update(step)
	solver_show.update(step, world.time)
	healer_show.update(step, world.time)
	federation_show.update(step, world.time)
	if not federation_show.spots.is_empty():
		var hosts := {}
		var workers := 0
		for worker in world.workers.values():
			if not worker.is_proxy_worker:
				workers += 1
		if fleet_moons:
			for moon in fleet_moons.moons.values():
				if moon.alpha > 0.0:
					hosts[moon.name] = [moon.position, WorldView.moon_radius(moon)]
		federation_show.place(hosts, world.worker_ring + (FEDERATION_OUT if workers > 0 else 0.0), World.server_position(), step, world.time)
	if not solver_show.ghosts.is_empty():
		var centre := World.server_position()
		var angles := []
		for worker in world.workers.values():
			if not worker.is_proxy_worker:
				angles.append(atan2(worker.position.z - centre.z, worker.position.x - centre.x))
		solver_show.place(angles, world.worker_ring, centre, step)
	if fleet_moons and not solver_show.host_ghosts.is_empty():
		var spots := {}
		var orbiting := []
		for mark in solver_show.host_marks.values():
			var moon: FleetMoons.Moon = fleet_moons.moons.get(mark.host)
			if moon != null and moon.alpha > 0.0:
				if not spots.has(mark.pool):
					spots[mark.pool] = []
				spots[mark.pool].append(moon.position)
				if not moon.parent.is_empty() and moon.blend >= 1.0:
					orbiting.append([mark.pool, moon.parent, moon.anchor, moon.position])
		solver_show.place_hosts(spots, world.worker_ring, World.server_position(), step, SolverShow.families_of(orbiting))
	pr_links.observe(queue_bodies, fleet, world, build_links, world.time)
	pr_links.update(step)
	if details:
		details.want(world.evaluations.keys())
	effects.tick(ApiSource.now())
	var status := status_text(transmission.connected, transmission.reconnecting, refused)
	if status_label.text != status:
		status_label.text = status
	status_label.visible = status != "" and not view.flat
	name_label.visible = not view.flat
	dim = move_toward(dim, DIM_MAX if down() else 0.0, delta / DIM_SETTLE * DIM_MAX)
	view.set_dim(dim)
	name_label.modulate = Color(LABEL_COLOR, (1.0 - dim * 0.6) * title_strength)
	name_label.outline_modulate = Color(0, 0, 0, 0.85 * title_strength)


## How far the system reaches from its sun in the workers' plane: the workers' ring and everything
## around them.
func reach() -> float:
	return world.band_radius


## How far along the eye's `up` the sun's name stands: above the far edge of the system's
## outermost ring as the eye sees it (a ring of radius `reach_` in the plane rises reach * the
## eye's tilt on screen), TITLE_CLEAR beyond, so no body of the system is ever under the name;
## never lower than just over the sun.
## With a cache band (`band_reach` its circle's radius, negative for none) hanging `band_height`
## above the plane, the name stands above the band's top as the eye sees it too.
static func title_lift(reach_: float, up: Vector3, band_height: float = 0.0, band_reach: float = -1.0) -> float:
	var tilt := Vector2(up.x, up.z).length()
	var lift := maxf(World.SUN_RADIUS * LABEL_LIFT, reach_ * tilt + TITLE_CLEAR)
	if band_reach >= 0.0:
		lift = maxf(lift, band_height * up.y + band_reach * tilt + BAND_TITLE_CLEAR)
	return lift


## The sun's name steps back while a body is under it on screen: it fades to TITLE_COVERED (the
## bodies show through and the header box still names the system) and comes back when the
## space under it is clear.
static func title_fade(strength: float, covered: bool, delta: float) -> float:
	return move_toward(strength, TITLE_COVERED if covered else 1.0, delta / TITLE_FADE)


## Where the sun's name and its status line are on screen (no body's label is drawn under them);
## empty without a camera.
func _title_boxes() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return boxes
	for label in [name_label, status_label]:
		if not label.visible or label.text.is_empty() or camera.is_position_behind(label.global_position):
			continue
		var centre := camera.unproject_position(label.global_position)
		var scale := centre.distance_to(camera.unproject_position(label.global_position + camera.global_basis.x))
		var size: Vector2 = label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) * label.pixel_size * scale
		boxes.append(Rect2(centre - size / 2.0, size))
	return boxes


## Draws the system for an eye at `eye` (in the galaxy's space): the view sees it in its own. The
## sun's name and its status line stand over and under the sun along `up`, the eye's own up, so
## they clear the sun on screen from any pitch (lifted along the world's up they would fall onto
## the far side of the ring as the eye rises).
func draw(eye: Vector3, moons_shown: bool, up: Vector3 = Vector3.UP, covered: Array[Rect2] = [], delta: float = 0.016) -> void:
	name_label.position = up * title_lift(reach(), up, world.band_height, world.band_reach() if not world.caches.is_empty() or not world.substituters.is_empty() else -1.0)
	status_label.position = -up * world.sun_radius() * STATUS_DROP
	view.set_origin(global_position)
	var titles := _title_boxes()
	view.labels.keep_out = covered + titles
	view.labels.delta = delta
	view.labels.sort_every = LABELS_SORT_EVERY
	title_strength = title_fade(title_strength, not titles.is_empty() and view.labels.covered(titles[0]), delta)
	view.draw(world, eye - global_position, fleet_moons if moons_shown else null)
	view.transmit(transmission)

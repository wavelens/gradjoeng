# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Node3D

const TITLE := "Gradjöng Live View"
const MAX_STEP := 0.1
## Seconds of failing polls after which the event stream is dropped and reconnected.
const STREAM_RESET_AFTER := 30.0
## Pixels the pointer may travel between press and release for a click.
const CLICK_SLACK := 6.0
## Builds the view may hold before the pointer stops previewing them (a pick test over a flood of
## dots every frame is not worth it; a click still picks any build).
const HOVER_BUILD_LIMIT := 2000

var world := World.new()
var transmission := Transmission.new()
var focus := Focus.new()
var log_stream: BuildLogStream
var paused := false
var file_source: FileSource
var rig: CameraRig
var view: WorldView
var hud: Hud
var metrics: MetricsPoll
var directory: NameDirectory
var stream: WebSource
var hide_private_names := false
var _stream_reset := false
var _press_at := Vector2.ZERO
var _hover := {}
## The workers' ring the camera was last fitted to (_auto_fit).
var _fit_ring := 0.0


func _ready() -> void:
	var options := Cli.parse(OS.get_cmdline_user_args())
	if options.error:
		_fail("%s\n%s" % [options.error, Cli.USAGE])
		return
	get_window().title = TITLE
	get_window().size = options.size
	if options.fullscreen:
		get_window().mode = Window.MODE_FULLSCREEN
	rig = CameraRig.new()
	view = WorldView.new()
	hud = Hud.new(options.banner, options.dect)
	for child in [rig, view, hud]:
		add_child(child)
	log_stream = BuildLogStream.new()
	log_stream.updated.connect(_on_log)
	add_child(log_stream)
	if options.file:
		_open_file(options)
	else:
		_open_url(options)


func _process(delta: float) -> void:
	if not paused:
		world.update(minf(delta, MAX_STEP))
	transmission.update(delta)
	_keep_focus()
	focus.update(delta, _focused_position())
	rig.anchor = focus.centre
	_auto_fit()
	rig.follow(world.shake, delta)
	view.draw(world, rig.global_position)
	view.transmit(transmission)
	_watch_link()
	_sync_log()
	_hover = _hovered()
	var shown := Focus.highlighted(_hover, focus.kind, focus.id)
	var kind: String = shown.get("kind", "")
	var id: String = shown.get("id", "")
	hud.show_body(_card_of(kind, id, focus.is_on(kind, id)))
	hud.body_panel.set_output_shown(_hover.is_empty() or focus.is_on(kind, id))
	hud.show_selection(_locate(kind, id), world.time)
	hud.draw(world, transmission, rig)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
		elif _press_at.distance_to(event.position) <= CLICK_SLACK:
			_click(event.position)
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE and focus.active():
		focus.release()
		return
	if hud.body_panel.output_key(event.keycode):
		return
	if event.keycode == KEY_Y:
		hud.body_panel.copy_shown()
		return
	match event.keycode:
		KEY_SPACE:
			_set_paused(not paused)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			if file_source:
				file_source.clock.shift_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			if file_source:
				file_source.clock.shift_speed(-1)
		KEY_F11:
			var fullscreen := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if fullscreen else Window.MODE_FULLSCREEN
		KEY_Q, KEY_ESCAPE:
			get_tree().quit()


func _set_paused(value: bool) -> void:
	paused = value
	if file_source:
		file_source.set_process(not paused)
	elif not paused:
		_reload_worker_and_evaluation_state()


func _open_file(options: Cli) -> void:
	var path := Cli.resolve_file_path(options.file)
	if not FileAccess.file_exists(path):
		_fail("cannot read %s" % path)
		return
	file_source = FileSource.new(path, options.speed)
	file_source.event_received.connect(_on_event)
	add_child(file_source)


func _open_url(options: Cli) -> void:
	if options.is_token_sent_unencrypted():
		push_warning("Don't send the API token unencrypted over http://. Use https:// for this host.")
	var permission_check := GradientTokenPermissionCheck.new(options.url, options.token)
	permission_check.gradient_token_refused.connect(_fail)
	add_child(permission_check)
	hide_private_names = options.hide_private_names
	log_stream.base = options.url
	log_stream.token = options.token
	metrics = MetricsPoll.new(options.url, options.token, options.poll)
	directory = NameDirectory.new(options.url, options.token, hide_private_names, world)
	for source: ApiSource in [metrics, directory]:
		_listen_effect_source(source)
	transmission.connected = false
	stream = WebSource.new(options.url, options.token)
	stream.connection_changed.connect(_on_connection_changed)
	stream.event_received.connect(_on_event)
	add_child(stream)


## The telemetry readout shows how long the API polls have failed; a long outage drops the event
## stream so it reconnects as soon as the link is back.
func _watch_link() -> void:
	if not metrics:
		return
	transmission.reconnecting = metrics.failing_for()
	if transmission.reconnecting >= STREAM_RESET_AFTER and not _stream_reset:
		_stream_reset = true
		stream.reset()
	elif transmission.reconnecting == 0.0:
		_stream_reset = false


func _fail(message: String) -> void:
	printerr(message)
	set_process(false)
	get_tree().quit(2)


func _listen_effect_source(source: ApiSource) -> void:
	source.effects_ready.connect(_on_effects)
	add_child(source)


func _on_connection_changed(connected: bool) -> void:
	transmission.connected = connected
	if connected:
		_reload_worker_and_evaluation_state()


func _reload_worker_and_evaluation_state() -> void:
	metrics.poll()
	directory.request_active_evaluations()


func _on_event(event: Dictionary) -> void:
	if paused:
		return
	if hide_private_names:
		event = EventParser.copy_without_name_fields(event)
	_on_effects(EventParser.parse(event))
	if directory:
		directory.observe(event)
		if event.get("event") == "stream.lagged":
			_reload_worker_and_evaluation_state()


func _on_effects(effects: Array) -> void:
	if paused:
		return
	for effect in effects:
		world.apply(effect)
		if effect is Effects.WorkerMessage:
			transmission.receive(effect.size)


## The camera slides out to hold the whole ring whenever the workers' ring takes a new size (a
## crowd widens it, World.ring_for), never while a body is held; the resting ring keeps the
## resting framing, and a wheel or pinch afterwards moves the camera as ever.
func _auto_fit() -> void:
	if focus.active():
		return
	var ring := World.ring_for(world.ring_workers())
	if is_equal_approx(ring, _fit_ring):
		return
	_fit_ring = ring
	rig.fit_ring(ring, World.WORKER_RING)


## A click on the view: the body under the pointer (a worker, a cache, an evaluation or one of its
## builds) is held and its card shows; the same body again releases it.
func _click(point: Vector2) -> void:
	var spot := Focus.nearest(_spots(), point)
	if not spot.is_empty():
		focus.toggle(spot["kind"], spot["id"])


## The body under the pointer ({kind, id}, {} for none): not over the panel or its hover box, and
## the builds only while there are no more than HOVER_BUILD_LIMIT of them.
func _hovered() -> Dictionary:
	var mouse := get_viewport().get_mouse_position()
	if not get_viewport().get_visible_rect().has_point(mouse) or hud.body_panel.covers(mouse):
		return {}
	var spot := Focus.nearest(_spots(_build_count() <= HOVER_BUILD_LIMIT), mouse)
	return {"kind": spot["kind"], "id": spot["id"]} if not spot.is_empty() else {}


func _build_count() -> int:
	var count := 0
	for evaluation in world.evaluations.values():
		count += evaluation.builds.size()
	return count


## Every body on screen as {kind, id, center, radius} in screen pixels.
func _spots(with_builds: bool = true) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	for worker in world.workers.values():
		_spot(spots, "worker", worker.id, worker.position, _radius_of("worker", worker.id))
	for cache in world.caches.values():
		_spot(spots, "cache", cache.id, cache.position, WorldView.CACHE_RADIUS)
	for evaluation in world.evaluations.values():
		_spot(spots, "evaluation", evaluation.id, evaluation.position, WorldView.EVALUATION_RADIUS)
		if not with_builds:
			continue
		for build in evaluation.visible_builds():
			_spot(spots, "build", "%s/%s" % [evaluation.id, build.id], build.position, WorldView.BUILD_RADIUS)
	return spots


func _spot(spots: Array[Dictionary], kind: String, id: String, at: Vector3, radius: float) -> void:
	if rig.is_position_behind(at):
		return
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * radius)
	spots.append({"kind": kind, "id": id, "center": center, "radius": maxf(center.distance_to(edge), 3.0)})


## A body's radius in the world now.
func _radius_of(kind: String, id: String) -> float:
	match kind:
		"worker":
			var worker: Bodies.Worker = world.workers.get(id)
			if worker and worker.is_proxy_worker:
				return WorldView.PROXY_ASTEROID_RADIUS
			return WorldView.WORKER_RADIUS * (worker.attach_amount if worker else 1.0)
		"cache":
			return WorldView.CACHE_RADIUS
		"evaluation":
			return WorldView.EVALUATION_RADIUS
	return WorldView.BUILD_RADIUS


## Whether a body is in the world now.
func _has_body(kind: String, id: String) -> bool:
	return _position_of(kind, id) != null


## Where the held body is now (the server when none is held); a body gone this very frame keeps
## the place it was last seen.
func _focused_position() -> Vector3:
	if not focus.active():
		return World.server_position()
	var at: Variant = _position_of(focus.kind, focus.id)
	return at if at != null else focus.anchor


## Where a body is in the world now; null when it is not there.
func _position_of(kind: String, id: String) -> Variant:
	match kind:
		"worker":
			if world.workers.has(id):
				return world.workers[id].position
		"cache":
			if world.caches.has(id):
				return world.caches[id].position
		"evaluation":
			if world.evaluations.has(id):
				return world.evaluations[id].position
		"build":
			var parts := id.split("/", true, 1)
			if parts.size() == 2 and world.evaluations.has(parts[0]) and world.evaluations[parts[0]].builds.has(parts[1]):
				return world.evaluations[parts[0]].builds[parts[1]].position
	return null


## Where a body is on screen for the marker ({center, radius}); {} when it is gone or behind the
## camera.
func _locate(kind: String, id: String) -> Dictionary:
	var at: Variant = _position_of(kind, id)
	if at == null or rig.is_position_behind(at):
		return {}
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * _radius_of(kind, id))
	return {"center": center, "radius": center.distance_to(edge)}


## A picked body that left the world hands the pick to its parent (a build's evaluation) when
## that is still here, else releases it.
func _keep_focus() -> void:
	if not focus.active() or _has_body(focus.kind, focus.id):
		return
	var parent := Focus.parent_of(focus.kind, focus.id)
	if parent[0] and _has_body(parent[0], parent[1]):
		focus.fall_back(parent[0], parent[1])
	else:
		focus.release()


## The output pane follows the picked build's log straight from the API (a replay has none); any
## other pick, or none, stops it.
func _sync_log() -> void:
	var wanted := BuildLogStream.uuid_of(focus.id) if focus.kind == "build" else ""
	if wanted == "":
		if log_stream.following():
			log_stream.stop()
			hud.body_panel.clear_output()
		return
	if log_stream.follows(wanted):
		return
	log_stream.follow(wanted)
	if log_stream.following():
		hud.body_panel.show_output(_log_caption(), "", "live", "waiting")


func _log_caption() -> String:
	return "log · %s" % BuildFacts.name_of(focus.id.get_slice("/", 1))


func _on_log(state: Dictionary) -> void:
	var error: String = state["error"]
	hud.body_panel.show_output(_log_caption(), state["text"], "error" if error else ("done" if state["done"] else "live"), error)


## The card of a body ({} for none): its facts drawn as rows, SELECTED on the held body's.
func _card_of(kind: String, id: String, selected: bool = false) -> Dictionary:
	match kind:
		"worker":
			return WorkerFacts.card(WorkerFacts.of(world, id), selected)
		"cache":
			return CacheFacts.card(CacheFacts.of(world, id), selected)
		"evaluation":
			return EvaluationFacts.card(EvaluationFacts.of(world, id), selected)
		"build":
			return BuildFacts.card(BuildFacts.of(world, id), selected)
	return {}

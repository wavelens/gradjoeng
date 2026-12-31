# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Node3D

const TITLE := Header.TITLE
const MAX_STEP := 0.1
## The fastest the moons follow the camera round their workers (radians a second).
const HEADING_TURN := 1.5
## Seconds between two reads of the levers while the lever panel shows.
const LEVER_EVERY := 10.0
## Seconds of failing polls after which the event stream is dropped and reconnected.
const STREAM_RESET_AFTER := 30.0

## The star systems, one per connection (StarSystem), in the galaxy node; the current one is at
## the origin (the galaxy slides on a switch: SystemFlight), and the per-system fields below read
## from it, so the console's keys, panels and hit tests work on the current system.
## The galaxy, the tree overlay and the ships' hover box are nodes made on first use (never
## before _ready), so a console freed without starting leaves no orphan node.
## The cost view's key (`$`, by the character typed), how often its tags are made again (frames)
## and how far under each kind of body its tag hangs (pixels, clear of the body's own labels).
const COST_KEY := 36
const COST_EVERY := 20
const COST_DROPS := {"worker": 6.0, "moon": 6.0, "evaluation": 22.0, "cache": 26.0, "ship": 8.0, "build": 6.0}

## The random seed of every paused frame (the same numbers each frame: nothing drawn flickers).
const PAUSE_SEED := 20260101

var galaxy: Node3D:
	get:
		if galaxy == null:
			galaxy = Node3D.new()
		return galaxy
var systems: Array[StarSystem] = []
var current := 0
var flight := SystemFlight.new()
var system: StarSystem:
	get:
		if systems.is_empty():
			_add_system(StarSystem.new())
		return systems[current]
var world: World:
	get:
		return system.world
var transmission: Transmission:
	get:
		return system.transmission
var paused := false
var _pause_ticks := 0
## The shaders' clock (the global `view_clock`): the seconds the console ran unpaused.
const VIEW_CLOCK := &"view_clock"
var _view_clock := 0.0
var file_source: FileSource:
	get:
		return system.file_source
var rig: CameraRig
## How much the screen moves by itself (`--screen-fx`, `--calm`): the lens and the camera's shake.
var screen_fx := Transmission.SCREEN_FX
## `--view-only`: no control server is asked and the controls panel is not offered.
var view_only := false
## `--max-fps`: the most frames a second the console draws (FramePace), 0 for no cap.
var max_fps := FramePace.DEFAULT
var view: WorldView:
	get:
		return system.view
	set(value):
		system.view = value
## The merge queues as bodies in the band (QueueBodies): placed from every fleet feed.
var queue_bodies: QueueBodies:
	get:
		return system.queue_bodies
var hud: Hud
## The startup screen, over everything until the console starts (Startup.ready; freed after).
var startup: StartupScreen
var metrics: MetricsPoll:
	get:
		return system.metrics
var directory: NameDirectory:
	get:
		return system.directory
var fleet_poll: FleetPoll:
	get:
		return system.fleet_poll
var stream: WebSource:
	get:
		return system.stream
var fleet_panel: FleetPanel
## Whether the operator wants the band (b cycles it); it shows only for a system with a feed.
var _band_open := true
var fleet_moons: FleetMoons:
	get:
		return system.fleet_moons
var build_links: BuildLinks:
	get:
		return system.build_links
var moon_overlay: MoonOverlay
## The labels on the activity rings of the moons in focus (RingLabelOverlay, under the tooltip).
var ring_labels: RingLabelOverlay
## The cost view (`$`): what every body costs, worn as tags (CostOverlay).
var cost_overlay: CostOverlay
var _cost_tick := 0
var _cost_system: StarSystem = null
var fleet: Fleet:
	get:
		return system.fleet
var fleet_health: FleetHealth:
	get:
		return system.fleet_health
var selected_host := ""
var control_poll: ControlPoll:
	get:
		return system.control_poll
## The log the controls panel's output pane follows (a highlighted build's).
var log_tail: LogTail:
	get:
		return system.log_tail
## The same log straight from the API when the connection has no bridge to tail it.
var log_stream: BuildLogStream:
	get:
		return system.log_stream
var controls: Controls:
	get:
		return system.controls
var control_state: Dictionary:
	get:
		return system.control_state
	set(value):
		system.control_state = value
var controls_panel: ControlsPanel
var celestial_list: CelestialList
var queue_panel: QueuePanel
var lever_panel: LeverPanel
var _lever_asked := -INF
## The machine the server runs on: the plate under the server and the desk of the request for
## another type, which the list shows and walks (`t`).
var dispatch_overlay: DispatchOverlay
var dispatch_desk: DispatchDesk
## Who sits at this console (`--operator`): sent as `by` with a request for the server's machine.
var operator := ""
## The plates of every other body that runs on a machine (TypePlates) and their numbers
## (MachineTypes.rows), made again when the feed answers and once in a while between.
var type_plates: TypePlates
## The numbers of the node planner's rings, written on the screen.
var ring_numbers: RingNumbers
## The node planner's console at the top right (`p`).
var solver_console: SolverConsolePanel
## The grid a press on the console opens: every page of every screen, large.
var solver_grid: SolverConsolePanel
var _plate_rows: Array[Dictionary] = []
var _plate_tick := 0
## The type plates' pace (_pace_types): the frames and seconds since they were placed, where the
## eye and the galaxy were and how far the tree was folded in the frame before, and the boxes the
## rings' numbers keep clear of as of the last placing.
## How many frames apart the links' health is looked at (_watch_link).
const LINK_EVERY := 6
var _link_frame := -1
const TYPES_EVERY := 2
const REST_STEP := 0.002
var _types_frame := 0
var _types_delta := 0.0
var _types_eye := Vector3.ZERO
var _types_galaxy := Vector3.ZERO
var _types_blend := 0.0
var _plate_hard: Array[Rect2] = []
const PLATE_NAMES := {"worker": "name:", "moon": "moon:", "federation": "federation:"}
var events_poll: EventsPoll:
	get:
		return system.events_poll
var operator_events: OperatorEvents:
	get:
		return system.operator_events
var effects: BodyEffects:
	get:
		return system.effects
var effects_overlay: EffectsOverlay
## The tree view: on by `--flat` (or `--tree`) or as remembered in the settings, toggled with
## `f`; the bodies glide into their rows over TREE_EASE seconds (TreeLayout.blend), the rows are
## laid out again every TREE_EVERY frames and the overlay draws the lines and labels.
var flat := false
var tree_overlay: TreeOverlay:
	get:
		if tree_overlay == null:
			tree_overlay = TreeOverlay.new()
		return tree_overlay
var settings_path := Settings.PATH
## The options on the running console: the settings file, the settings panel (`s`) and what
## puts a change of an option on the console without a restart (SettingsLive).
var settings: SettingsLive
## The music behind the console (`--music-dir`), with its button in the chrome; `z` and `n`.
var music: Music
## The resolve view (`!`): what is wrong now, and the levers.
var toolkit: ToolkitLive
var _tree_tick := 0
var _tree_placed := {}
## Whether the feeds are shown (`g` folds them away or brings them back, in either view); they
## fold away as the tree opens and return with the solar system.
var _feeds_open := true
const TREE_EVERY := 2
const TREE_EASE := 0.9
## The first answer of the event stream (the backlog) only seeds the headlines with its newest
## PRIME_LINES; the lines after it play their effects.
const PRIME_LINES := 3
var focus := Focus.new()
## What the last auto-fit was for (_auto_fit): the moons' fit key (their count's band, their
## dispatchers and their reach), the workers' presence and the fleet band's height.
var _fit_key := []
## Whether the first fit of a fleet has brought the camera home.
var _fit_homed := false
## The open panels in the order they opened: Esc closes the last.
var panels := PanelStack.new()
var _press_at := Vector2.INF
## Pixels a press may travel and still count as a click rather than a drag.
const CLICK_SLACK := 4.0
## Pixels a body's hit box reaches past its drawn extent (room for its screen-sized labels).
const PICK_MARGIN := 10.0
## The highlighted body's facts are read again every this many frames; the ships are hit-tested
## for their hover box every this many.
const FACTS_EVERY := 30
const SHIP_HOVER_EVERY := 4
## Frames between two resolutions of the fleet's dispatchers against the workers (names arrive late).
const PARENTS_EVERY := 30
var _highlight_tick := 0
var _highlight_key := ""
## The ships' hover box (on the HUD) and the ship the pointer has rested on, since when.
var ship_box: HoverBox:
	get:
		if ship_box == null:
			ship_box = HoverBox.new()
		return ship_box
var _ship_hover_key := ""
var _ship_hover_since := 0.0
var _ship_hover_tick := 0
## The evaluation under the pointer (for the activity links): its body in the solar system,
## looked up every SHIP_HOVER_EVERY frames; its row in the tree, looked up every frame, as is
## the moon whose row is under the pointer ("" when none).
var _hovered_evaluation := ""
var _hovered_row_moon := ""
var _link_hover_tick := 0
## Whether the highlight is a picked body (the list's row, the followed one) rather than the server
## the camera rests on when nothing is picked: only a picked body wears the marker.
var _highlight_picked := false
var hide_private_names: bool:
	get:
		return system.hide_private_names
## The systems' link tones as the title card's pips show them: set again when one changes (a
## link is down while its polls fail, which no signal tells of).
var _tones_shown := PackedStringArray()
## The command line the console reads at its start (a test hands it its own).
var arguments := OS.get_cmdline_user_args()


func _ready() -> void:
	settings = SettingsLive.new(self)
	add_child(settings)
	var options := settings.boot(arguments, settings_path)
	if settings.printed:
		set_process(false)
		get_tree().quit(0)
		return
	settings_path = settings.desk.path if settings.desk.enabled else ""
	if options.error:
		_fail("%s\n%s" % [options.error, Cli.USAGE])
		return
	for flag in options.ignored:
		print("%s is ignored: %s" % [flag, Cli.RETIRED[flag]])
	get_window().title = TITLE
	if options.window != "":
		get_window().mode = Cli.WINDOWS[options.window]
	if get_window().mode == Window.MODE_WINDOWED:
		get_window().size = options.size
	if options.splash:
		_show_splash(options)
		return
	rig = CameraRig.new()
	hud = Hud.new(options.banner, options.dect)
	hud.feeds_requested.connect(_toggle_feeds)
	hud.fleet_requested.connect(_on_fleet_requested)
	hud.system_requested.connect(_switch_system)
	for child in [rig, galaxy, hud]:
		add_child(child)
	for index in options.pairs.size():
		_add_system(StarSystem.new(index, options.pairs[index]))
	screen_fx = options.screen_fx
	Calm.on = screen_fx <= 0.0
	if Fonts.width != options.font_width or Fonts.directory != options.font_dir:
		Fonts.width = options.font_width
		Fonts.directory = options.font_dir
		Fonts.reset()
	if not options.font_dir.is_empty() and Fonts.face_used() == "iosevka":
		push_warning("--font-dir %s: no font file of a face the console knows there; drawing in Iosevka" % options.font_dir)
	view_only = options.view_only
	operator = options.operator
	max_fps = options.max_fps
	FramePace.apply(max_fps)
	var sky := SkyLook.from(Settings.load_sky(settings_path), options.sky_given)
	for note in sky.notes:
		print(note)
	for star in systems:
		star.transmission.screen_fx = screen_fx
		star.view.dial_facing = options.solver_dial == "facing"
		star.world.comets = options.comets
		star.view.set_sky(sky)
	moon_overlay = MoonOverlay.new()
	moon_overlay.host_selected.connect(_on_host_selected)
	hud.attach_overlay(moon_overlay)
	ring_labels = RingLabelOverlay.new()
	ring_labels.shields = moon_overlay.shields
	hud.attach_overlay(ring_labels)
	cost_overlay = CostOverlay.new()
	cost_overlay.shields = moon_overlay.shields
	hud.attach_overlay(cost_overlay)
	controls_panel = ControlsPanel.new()
	controls_panel.offered = not view_only
	controls_panel.visible = false
	controls_panel.configured = options.control_url != ""
	controls_panel.requested.connect(_on_control_request)
	controls_panel.toggled.connect(_on_controls_toggled)
	controls_panel.escaped.connect(_escape)
	controls_panel.job_picked.connect(_on_job_picked)
	controls_panel.output.chunk_wanted.connect(_on_chunk_wanted)
	controls_panel.build_of = _job_build_of
	hud.attach_controls(controls_panel)
	controls_panel.set_width(Settings.load_panel_width(ControlsPanel.WIDTH, settings_path))
	controls_panel.width_changed.connect(func(new_width: float) -> void: Settings.save_panel_width(new_width, settings_path))
	moon_overlay.shields.append(controls_panel)
	moon_overlay.shields.append(controls_panel.tab)
	moon_overlay.shields.append(controls_panel.handle)
	music = Music.new()
	add_child(music)
	music.button.beside = controls_panel.tab
	hud.add_child(music.button)
	moon_overlay.shields.append(music.button)
	music.open(options.music_dir, settings_path)
	hud.add_child(ship_box)
	queue_panel = QueuePanel.new()
	queue_panel.closed.connect(func() -> void: hud.flash("w: queue closed"))
	hud.attach_queue(queue_panel)
	moon_overlay.shields.append(queue_panel)
	lever_panel = LeverPanel.new()
	lever_panel.closed.connect(func() -> void: hud.flash("v: lever closed"))
	lever_panel.apply_requested.connect(_on_lever_apply)
	hud.attach_lever(lever_panel)
	moon_overlay.shields.append(lever_panel)
	solver_console = SolverConsolePanel.new()
	hud.attach_console(solver_console)
	solver_grid = SolverConsolePanel.new()
	solver_grid.grid = true
	hud.attach_console_grid(solver_grid)
	solver_console.pressed.connect(func() -> void: solver_grid.open = true)
	solver_grid.pressed.connect(func() -> void: solver_grid.open = false)
	type_plates = TypePlates.new()
	type_plates.fx = screen_fx
	hud.attach_overlay(type_plates)
	ring_numbers = RingNumbers.new()
	hud.attach_overlay(ring_numbers)
	dispatch_overlay = DispatchOverlay.new()
	dispatch_overlay.fx = screen_fx
	dispatch_overlay.shields = moon_overlay.shields
	hud.attach_overlay(dispatch_overlay)
	dispatch_desk = DispatchDesk.new()
	controls_panel.server_type_picked.connect(_open_dispatch)
	celestial_list = CelestialList.new()
	celestial_list.visible = false
	celestial_list.selected.connect(_on_celestial_selected)
	celestial_list.closed.connect(_on_list_closed)
	celestial_list.escaped.connect(_escape)
	celestial_list.desk = dispatch_desk
	celestial_list.dispatch_requested.connect(_on_dispatch_request)
	celestial_list.dispatch_cancelled.connect(_on_dispatch_cancel)
	celestial_list.dispatch_noted.connect(func(text: String) -> void: hud.flash("t: " + text))
	hud.attach_list(celestial_list)
	moon_overlay.shields.append(celestial_list)
	effects_overlay = EffectsOverlay.new()
	hud.attach_overlay(effects_overlay)
	tree_overlay.visible = false
	hud.attach_overlay(tree_overlay, true)
	_set_flat(options.flat or Settings.load_flat(false, settings_path), false)
	for index in systems.size():
		var pair: Cli.Connection = options.pairs[index]
		var star := systems[index]
		star.log_tail.token = pair.token
		star.log_tail.updated.connect(_on_log.bind(star))
		star.log_stream.base = pair.url
		star.log_stream.token = pair.token
		star.log_stream.updated.connect(_on_log_stream.bind(star))
		if pair.events_url:
			_open_events(pair, star)
		if pair.fleet_url:
			_open_fleet(pair, star)
		if pair.control_url:
			if not view_only:
				_open_control(pair, star)
		if pair.url:
			_open_url(pair, star)
		elif options.file:
			_open_file(options, star)
		elif options.demo:
			_open_demo(options, star)
	_apply_system_ui()
	_apply_visibility()
	startup = StartupScreen.cover(self, systems)
	startup.wait = options.startup_wait
	startup.leaving.connect(_start_on_a_live_system)
	settings.attach()
	toolkit = ToolkitLive.new(self)
	add_child(toolkit)
	toolkit.attach()


## `--splash`: the startup screen alone, with the line given; nothing else is built or asked.
func _show_splash(options: Cli) -> void:
	Fonts.width = options.font_width
	Fonts.directory = options.font_dir
	Fonts.reset()
	Calm.on = options.screen_fx <= 0.0
	set_process(false)
	set_process_unhandled_input(false)
	startup = StartupScreen.new()
	startup.only = true
	startup.note = options.splash_note
	add_child(startup)


## A star system joins the galaxy (the first at the origin).
func _add_system(star: StarSystem) -> void:
	systems.append(star)
	galaxy.add_child(star)
	star.view.set_lens(systems.size() == 1)


## The systems' titles and link tones for the title card.
func _system_titles() -> PackedStringArray:
	var titles := PackedStringArray()
	for star in systems:
		titles.append(star.world.title)
	return titles


func _system_tones() -> PackedStringArray:
	var tones := PackedStringArray()
	for star in systems:
		tones.append(star.tone())
	return tones


## `,` and `.`, or the title card's arrows: the previous or next star system (around the ends).
func _switch_system(direction: int) -> void:
	if systems.size() < 2:
		return
	_go_to_system(posmod(current + direction, systems.size()), direction)


## The console goes to system `index`: the one that was lets go of its log and its pick, the
## galaxy flies the new one to the origin (snaps in the tree view), the panels, the list, the
## band and the title card show it (the card sliding the arrow's way), the camera rests on its sun.
func _go_to_system(index: int, direction: int) -> void:
	if index == current or index < 0 or index >= systems.size():
		return
	var was := system
	was.log_tail.stop()
	was.log_stream.stop()
	if controls_panel.desk.pending:
		controls_panel.desk.cancel(ApiSource.now())
	if was.fleet_moons:
		was.fleet_moons.select("")
	selected_host = ""
	focus.release()
	was.view.set_lens(false)
	current = index
	system.view.set_lens(true)
	flight.start(galaxy.position, -system.offset_of(current), 0.0 if flat else SystemFlight.SECONDS)
	galaxy.position = flight.at()
	_apply_visibility()
	_apply_system_ui()
	hud.card_slide(direction)
	hud.flash("system: %s" % world.title)


## The shared panels show the current system: the controls panel its desk and jobs, the list its
## queues, the band its fleet, the output pane starts over, the highlight is looked up again
## and the tree lays its rows again.
func _apply_system_ui() -> void:
	controls_panel.configured = control_poll != null
	controls_panel.desk.answered_before = system.control_seen
	controls_panel.desk.update(controls)
	controls_panel.set_fleet_jobs(fleet.jobs)
	controls_panel.clear_output()
	celestial_list.queues = fleet.queues
	_apply_fleet_visibility()
	if fleet_panel and system.feed.shown():
		fleet_panel.show_fleet(fleet)
	moon_overlay.band = fleet_panel
	ring_labels.band = fleet_panel
	cost_overlay.band = fleet_panel
	_highlight_key = ""
	TreeLayout.clear()
	_tree_placed = {}
	hud.set_systems(_system_titles(), current, _system_tones())
	_sync_dispatch()


## The band and its tab show only for a system with a fleet feed (FeedGate), and the band only
## while the operator has it open.
func _apply_fleet_visibility() -> void:
	var shown := system.feed.shown()
	hud.fleet_available = shown
	if fleet_panel:
		fleet_panel.visible = shown and _band_open


## In the tree view only the current system shows (the tree is its rows); the solar view shows
## every system in the galaxy.
func _apply_visibility() -> void:
	for index in systems.size():
		systems[index].visible = not flat or index == current


## Where the current system's bodies are against the origin: nothing at rest, the galaxy's
## remaining slide while a flight runs (the overlays and hit tests add it).
func _shift() -> Vector3:
	return galaxy.position + StarSystem.offset_of(current)


func _process(delta: float) -> void:
	if paused:
		_paused_frame()
		return
	_view_clock += 0.0 if Calm.on else delta
	RenderingServer.global_shader_parameter_set(VIEW_CLOCK, _view_clock)
	for star in systems:
		star.tick(delta, minf(delta, MAX_STEP), paused, PARENTS_EVERY)
	focus.update(delta, Vector3.ZERO if flat else _focused_position())
	rig.anchor = focus.centre
	rig.lift = flight.lift()
	rig.bottom_cut = 0.0 if flat or TreeLayout.blend > 0.0 else hud.band_inset() / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	_auto_fit()
	rig.follow(world.shake * screen_fx, delta)
	_poll_lever(Time.get_ticks_msec() / 1000.0)
	for star in systems:
		star.world.view_heading = Spacing.turn(star.world.view_heading, rig.heading(), delta, HEADING_TURN)
		star.world.view_pitch = rig.goal_pitch
	galaxy.position = flight.step(delta)
	_tree_step(delta)
	var roll := randi()
	if Calm.on:
		seed(PAUSE_SEED)  # a still screen: what the view draws by lot is the same in every frame
	for star in systems:
		star.draw(rig.global_position, moon_overlay.visible, rig.global_basis.y, hud.occupied(), delta)
	if Calm.on:
		seed(roll)
	moon_overlay.shift = _shift()
	hud.set_shift(_shift())
	moon_overlay.links = build_links
	moon_overlay.world = world
	moon_overlay.track(fleet_moons, fleet, rig, world.substituters)
	queue_panel.fleet = fleet
	queue_panel.queue = system.slurm_queue
	queue_panel.moons = fleet_moons
	if fleet_panel:
		fleet_panel.moons = fleet_moons
		fleet_panel.queue = system.slurm_queue
		fleet_panel.merge_queues = system.merge_queues
		fleet_panel.links = build_links
		fleet_panel.world = world
		fleet_panel.flat = flat
	if fleet_moons:
		fleet_moons.hovered = _hovered_moon()
	_track_link_hover()
	ring_labels.shift = _shift()
	ring_labels.track(fleet_moons, rig, _focused_moons() if moon_overlay.visible else [], delta)
	_track_costs()
	_track_dispatch(delta)
	_pace_types(delta)
	_link_frame += 1
	if _link_frame % LINK_EVERY == 0:
		_watch_link()  # the links' state is counted in seconds: looked at a few times a second
	if control_poll:
		control_state = controls.header(ApiSource.now())
	_update_highlight()
	_track_ship_hover()
	effects_overlay.show_effects(effects, _locate, ApiSource.now())
	effects_overlay.show_selection(_selection_spot(), ApiSource.now())
	if control_poll and controls_panel.desk.wants_poll(ApiSource.now()):
		control_poll.poll()
	_fetch_result()
	if controls_panel.visible:
		controls_panel.refresh(ApiSource.now(), control_poll.failing_for() if control_poll else 0.0)
	if celestial_list.visible and celestial_list.due(ApiSource.now()):
		celestial_list.plates = _plate_rows
		celestial_list.refresh(world, fleet_moons, ApiSource.now())
	hud.set_system_box(_system_box())
	solver_console.console = system.solver_console if system.feed.shown() else null
	solver_grid.console = solver_console.console
	solver_grid.clock = world.time
	solver_grid.wanted = solver_console.wanted
	system.solver_console.aim(SolverConsole.target_rows(system.solver_show.targets(world.time), world, fleet))
	solver_console.clock = world.time
	hud.draw(world, transmission, rig, fleet if system.feed.shown() else null, control_state, system.feed.state(), control_poll != null and not view_only)


## A frame of a paused console. Nothing on screen moves or ages: the worlds do not step, no
## feed, poll or stream answer is taken (the handlers drop them), every clock stands at the
## moment of the pause (ApiSource.frozen_at, the header's clock) and the engine's time stands
## too (the shaders', the timers'). What still answers is the operator: the camera (drag, zoom,
## a pick, eased on the frame's real seconds), the hover boxes, the panels and the list. The
## bodies are drawn again each frame from the standing worlds, for the camera's new place, with
## the same random numbers every time so nothing flickers.
func _paused_frame() -> void:
	var ticks := Time.get_ticks_usec()
	var real := clampf((ticks - _pause_ticks) / 1000000.0, 0.0, MAX_STEP)
	_pause_ticks = ticks
	hud.frame_delta = real
	focus.update(real, Vector3.ZERO if flat else _focused_position())
	rig.anchor = focus.centre
	rig.follow(0.0, real)
	seed(PAUSE_SEED)
	for star in systems:
		star.draw(rig.global_position, moon_overlay.visible, rig.global_basis.y, hud.occupied(), real)
	moon_overlay.shift = _shift()
	hud.set_shift(_shift())
	moon_overlay.track(fleet_moons, fleet, rig, world.substituters)
	if fleet_moons:
		fleet_moons.hovered = _hovered_moon()
	ring_labels.shift = _shift()
	ring_labels.track(fleet_moons, rig, _focused_moons() if moon_overlay.visible else [], 0.0)
	if cost_overlay.visible:
		cost_overlay.tree = TreeLayout.blend > 0.5
		cost_overlay.track(rig, _shift(), _cost_place)
	_track_dispatch(real)
	_track_types(real)
	_update_highlight()
	effects_overlay.show_effects(effects, _locate, ApiSource.now())
	effects_overlay.show_selection(_selection_spot(), ApiSource.now())
	if controls_panel.visible:
		controls_panel.refresh(ApiSource.now(), control_poll.failing_for() if control_poll else 0.0)
	hud.set_system_box(_system_box())
	solver_console.console = system.solver_console if system.feed.shown() else null
	solver_grid.console = solver_console.console
	solver_grid.clock = world.time
	solver_grid.wanted = solver_console.wanted
	solver_console.clock = world.time
	hud.draw(world, transmission, rig, fleet if system.feed.shown() else null, control_state, system.feed.state(), control_poll != null and not view_only)


## The activity links light up for the evaluation or the node under the pointer, the selected
## node and the highlighted body (the list's row, the followed one): the hovered evaluation is
## looked up every SHIP_HOVER_EVERY frames while links exist (in the tree, by its row).
func _track_link_hover() -> void:
	if build_links == null:
		return
	_link_hover_tick += 1
	var any_links := not build_links.links.is_empty()
	var in_tree := TreeLayout.blend >= 0.5
	if in_tree or _link_hover_tick % SHIP_HOVER_EVERY == 0:
		var mouse := get_viewport().get_mouse_position()
		_hovered_evaluation = ""
		_hovered_row_moon = ""
		var row := _row_under(mouse)
		if not row.is_empty():
			if row["kind"] == "evaluation":
				_hovered_evaluation = str(row["id"])
			elif row["kind"] == "moon":
				_hovered_row_moon = str(row["id"])
		elif not in_tree and any_links and not moon_overlay.shielded(mouse):
			var spot := Focus.nearest(_spots(false), mouse)
			if not spot.is_empty() and spot["kind"] == "evaluation":
				_hovered_evaluation = str(spot["id"])
	if not any_links:
		_hovered_evaluation = ""
		if build_links.any_lit():
			build_links.light([], [])
		return
	var lit := _focus_lit()
	build_links.light(lit["evaluations"], lit["nodes"])


## What is in focus this frame (Focus.lit): the hovered moon and evaluation and the held body;
## never a selection the focus has left.
func _focus_lit() -> Dictionary:
	return Focus.lit(fleet_moons.hovered if fleet_moons else "", _hovered_row_moon, _hovered_evaluation, _highlight_key if _highlight_picked else "")


## The held body's key as _update_highlight keeps it, from the focus alone (for a test without
## the panels).
func _update_highlight_key_for_test() -> void:
	_highlight_picked = focus.active()
	_highlight_key = "%s:%s" % [focus.kind, focus.id] if focus.active() else ""


## The moons in focus: the hovered one (its disc, or its row in the tree) and the held body when
## it is a moon (Focus.lit); their activity rings carry labels (RingLabelOverlay).
func _focused_moons() -> Array:
	return _focus_lit()["nodes"]


## The moon under the pointer: its disc or a mote in the view, else its tile in the band ("" when
## none): hovering a tile is hovering the moon (its links light, its ring carries its labels).
func _hovered_moon() -> String:
	if moon_overlay != null and moon_overlay.hover.get("kind", "") == "moon":
		return str(moon_overlay.hover.get("id", ""))
	return fleet_panel.hovered_host() if fleet_panel else ""


## The current system's bodies on screen as one box (an empty rect while the tree is up or
## nothing shows): the sun, the workers, the caches and every moon ring; the HUD's feeds keep
## outside it.
## The camera slides out to hold the whole system when the fleet arrives and whenever its moon
## count crosses a doubling, its dispatchers are learnt, its moons' reach grows past a step
## (FleetMoons.EXTENT_STEP: the families' orbits widen with their shells), its workers appear or
## the fleet band's height or the window's shape changes (so a family on one worker never hangs
## off the edge); never while a body is followed or the tree is up, and a wheel or pinch
## afterwards moves the camera as ever. The sun stays in the middle of the window through every
## fit (CameraRig.framed).
func _auto_fit() -> void:
	if flat or TreeLayout.blend > 0.0 or focus.active() or not rig.is_inside_tree():
		return
	var moon_key: Array = fleet_moons.fit_key() if fleet_moons else [0, 0, 0, 0]
	var band := world.band_goal()
	var key := moon_key + [mini(world.ring_workers(), 2), roundi(hud.band_inset() / 24.0), roundi(world.ring_goal() / FleetMoons.EXTENT_STEP), roundi(band / FleetMoons.EXTENT_STEP), roundi(world.height_goal(band) / FleetMoons.EXTENT_STEP), roundi(system_floor() / FleetMoons.EXTENT_STEP), roundi(system.federation_show.reach(World.server_position()) / FleetMoons.EXTENT_STEP), roundi(get_viewport().get_visible_rect().size.aspect() * 20.0)]
	if key == _fit_key:
		return
	_fit_key = key
	var moonless := fleet_moons == null or fleet_moons.moons.is_empty()
	if moonless and world.ring_workers() < 2 and system.federation_show.spots.is_empty():
		return
	if not moonless and not _fit_homed:
		_fit_homed = true
		rig.home()
	var radius := system_radius()
	var goal := rig.fit_to(radius, rig.bottom_cut, system_crown(), system_floor())
	print_verbose("auto-fit: reach %.1f, camera to %.1f" % [radius, goal])


## How far the system reaches from its centre: the sun, the workers (on the ring they ease to)
## and caches with their glyphs, the moons by their layouts' targets (the biggest family on that
## ring).
func system_radius() -> float:
	var radius := World.SUN_RADIUS * maxf(world.sun_goal, 1.0) * 1.6
	var ring := world.ring_goal()
	for worker in world.workers.values():
		radius = maxf(radius, maxf(Vector3(worker.position).length(), ring) + WorldView.WORKER_RADIUS * maxf(worker.size_goal, 1.0) * 2.5)
	return maxf(radius, system.federation_show.reach(World.server_position()))


## How far above its sun, along the camera's up, the system's highest part reaches: its name over
## the cache band (or over its far edge), with the name's own height.
func system_crown() -> float:
	var tilt := sin(rig.goal_pitch)
	var banded := not world.caches.is_empty() or not world.substituters.is_empty()
	var edge := world.band_goal()
	return StarSystem.title_lift(edge, Vector3(0.0, cos(rig.goal_pitch), -tilt), world.height_goal(), world.band_reach() if banded else -1.0) + StarSystem.LABEL_SIZE * StarSystem.LABEL_PIXEL


## How far under its sun, along the camera's up, the system's lowest part reaches: the wormhole's
## mouth beneath it while it is opening, open or closing (0 while it is dormant: the frame keeps
## to the disc and eases out and back as the wormhole comes and goes).
func system_floor() -> float:
	if system.merge_queues.phase() == MergeQueues.DORMANT and system.merge_queues.waiting.is_empty():
		return 0.0  # room below only while the wormhole is there: a dormant one costs the system no size
	return world.wormhole_goal() * cos(rig.goal_pitch) + MergeQueues.MOUTH * (sin(rig.goal_pitch) + 0.25)


func _system_box() -> Rect2:
	if TreeLayout.blend > 0.0 or not rig.is_inside_tree():
		return Rect2()
	var points: Array[Vector3] = [Vector3.ZERO]
	var radii: Array[float] = [world.sun_radius() * 1.6]
	for worker in world.workers.values():
		points.append(worker.position)
		radii.append(WorldView.worker_radius(worker) * 2.5)
	for cache in world.caches.values():
		points.append(cache.position)
		radii.append(WorldView.CACHE_RADIUS)
	if fleet_moons and moon_overlay.visible:
		for ring in fleet_moons.rings():
			if ring["alpha"] > 0.0:
				points.append(ring["centre"])
				radii.append(ring["radius"] + 1.5)
	return screen_box(points, radii, _shift(), rig)


## The box around bodies at `points` with reaches `radii` (world units) as a camera sees them;
## an empty rect when every one is behind it.
static func screen_box(points: Array[Vector3], radii: Array[float], shift: Vector3, camera: Camera3D) -> Rect2:
	var box := Rect2()
	var first := true
	for index in points.size():
		var at: Vector3 = points[index] + shift
		if camera.is_position_behind(at):
			continue
		var centre := camera.unproject_position(at)
		var edge := camera.unproject_position(at + camera.global_basis.x * radii[index])
		var reach := centre.distance_to(edge)
		var rect := Rect2(centre - Vector2(reach, reach), Vector2(reach * 2.0, reach * 2.0))
		box = rect if first else box.merge(rect)
		first = false
	return box


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if hud.scroll_log(event.position, Hud.WHEEL_LINES if event.button_index == MOUSE_BUTTON_WHEEL_UP else -Hud.WHEEL_LINES):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
		elif _press_at.distance_to(event.position) <= CLICK_SLACK:
			_click(event.position)
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_escape()
		get_viewport().set_input_as_handled()
		return
	if event.unicode in [ToolkitLive.KEY, ToolkitLive.INPUTS_KEY] and not celestial_list.visible:
		toolkit.toggle("inputs" if event.unicode == ToolkitLive.INPUTS_KEY else "")
		get_viewport().set_input_as_handled()
		return
	if event.unicode == COST_KEY and not celestial_list.visible:
		_toggle_costs()
		get_viewport().set_input_as_handled()
		return
	if _lever_typed(event.unicode, event.keycode) or _lever_key(event.keycode) or _queue_key(event.keycode) or hud.log_key(event.keycode, get_viewport().get_mouse_position()) or _list_key(event.keycode) or _control_key(event.keycode) or _dispatch_key(event.keycode):
		get_viewport().set_input_as_handled()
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
		KEY_F:
			_set_flat(not flat)
		KEY_COMMA:
			_switch_system(-1)
		KEY_PERIOD:
			_switch_system(1)
		KEY_G:
			_toggle_feeds()
		KEY_HOME, KEY_0, KEY_KP_0:
			_home_camera()
		KEY_B:
			_on_fleet_requested()
		KEY_P:
			solver_console.wanted = not solver_console.wanted
			if not solver_console.wanted:
				hud.flash("p: planner console off (its lines go to the log)")
			elif system.solver_console.solver == null:
				hud.flash("p: planner console on · this system's feed carries no plan" if system.feed.shown() else "p: planner console on · this system has no fleet feed")
			else:
				hud.flash("p: planner console")
		KEY_M:
			if fleet_moons:
				moon_overlay.visible = not moon_overlay.visible
		KEY_F11:
			settings.toggle_fullscreen()
		KEY_S:
			settings.toggle()
		KEY_Z:
			music.toggle()
			hud.flash("z: " + music.describe())
		KEY_N:
			music.next()
			hud.flash("n: " + music.describe())
		KEY_Q:
			get_tree().quit()


## `$` shows or hides the cost view; without a feed that carries costs it says so.
func _toggle_costs() -> void:
	cost_overlay.visible = not cost_overlay.visible
	cost_overlay.settle()
	_cost_tick = 0
	if not cost_overlay.visible:
		hud.flash("$: cost view off")
	elif fleet.cost.any():
		hud.flash("$: cost view (estimates at %s, not a bill)" % fleet.cost.basis)
	else:
		hud.flash("$: cost view on, but this system's feed carries no costs")


## The cost view's frame: the tags made again from the live fleet on the frame after a feed
## answered (a host that started or stopped, a pool that grew) and every COST_EVERY frames
## between (what each body costs now, the picked body's larger), their places every frame. The
## overlay eases its numbers to the new tags; one that shows another system starts on its own.
func _track_costs() -> void:
	if not cost_overlay.visible:
		return
	if _cost_system != system:
		_cost_system = system
		cost_overlay.settle()
		_cost_tick = 0
	if _cost_tick % COST_EVERY == 0:
		cost_overlay.show_tags(_cost_tags())
	_cost_tick += 1
	cost_overlay.tree = TreeLayout.blend > 0.5
	cost_overlay.track(rig, _shift(), _cost_place)


func _cost_tags() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var cost := fleet.cost
	if not cost.any():
		return rows
	var now := ApiSource.now()
	var zone: Dictionary = Time.get_time_zone_from_system()
	var day_from := Cost.day_start(now, float(zone.get("bias", 0)) * 60.0)
	var bodies: Array = [["sun", "", ""]]
	for id in world.workers:
		bodies.append(["worker", id, ""])
	if fleet_moons and moon_overlay.visible:
		for name in fleet_moons.moons:
			bodies.append(["moon", name, ""])
	for id in world.evaluations:
		bodies.append(["evaluation", id, ""])
	for id in world.caches:
		bodies.append(["cache", id, ""])
	for entry in queue_bodies.ships():
		bodies.append(["ship", entry["id"], str(entry["ship"].evaluation)])
	if focus.active() and focus.kind == "build":
		bodies.append(["build", focus.id, ""])
	for body in bodies:
		var facts := CostFacts.of(body[0], body[1], cost, system.cost_ledger, world, fleet, now, day_from, body[2])
		if facts.is_empty():
			continue
		facts["kind"] = body[0]
		facts["id"] = body[1]
		facts["picked"] = focus.active() and focus.is_on(body[0], body[1])
		facts["drop"] = COST_DROPS.get(body[0], 12.0)
		rows.append(facts)
	return rows


## Where a tag's body is and how large ({} when it is not there).
func _cost_place(kind: String, id: String) -> Dictionary:
	var at: Variant = _position_of(kind, id)
	if at == null:
		return {}
	var radius := 1.0
	match kind:
		"sun":
			radius = world.sun_radius()
		"worker":
			radius = WorldView.worker_radius(world.workers[id]) if world.workers.has(id) else WorldView.WORKER_RADIUS
		"cache":
			radius = WorldView.CACHE_RADIUS
		"evaluation":
			radius = WorldView.EVALUATION_RADIUS
		"moon":
			radius = fleet_moons.moons[id].size if fleet_moons and fleet_moons.moons.has(id) else 1.0
		"build", "ship":
			radius = 0.3
	return {"at": at, "radius": radius, "alpha": TreeLayout.alpha(kind, id)}


## Home (or 0) brings the camera back to the resting framing: the lock back on the server (a
## selected node stays selected), the yaw to the front and the pitch to its gentle tilt
## (CameraRig.home, eased), the distance to hold the whole system (fit_to with its reach).
func _home_camera() -> void:
	if focus.active():
		focus.release()
	rig.home()
	if not flat and TreeLayout.blend <= 0.0:
		rig.fit_to(system_radius(), rig.bottom_cut, system_crown(), system_floor())


## Esc closes what is open, topmost first: a pending arm's confirm box, then the panel opened last
## (the list, the controls panel, the fleet band's details, folded back to the strip). With nothing open it does
## nothing; it never quits (`q` does).
func _escape() -> void:
	if solver_grid.open:
		solver_grid.open = false  # the console's grid is the topmost thing while it is open
		return
	if controls_panel.visible and controls_panel.desk.pending:
		controls_panel.desk.cancel(ApiSource.now())
		return
	match panels.top(_panel_showing):
		"list":
			if not celestial_list.escape():
				celestial_list.close()
		"controls":
			controls_panel.toggle()
		"fleet":
			_set_fleet_details(false)
		"queue":
			if not queue_panel.escape():
				queue_panel.toggle()
		"lever":
			if not lever_panel.escape():
				lever_panel.toggle()


func _panel_showing(name: String) -> bool:
	match name:
		"list":
			return celestial_list.visible
		"controls":
			return controls_panel.visible
		"fleet":
			return fleet_panel != null and fleet_panel.visible and fleet_panel.details
		"queue":
			return queue_panel.visible
		"lever":
			return lever_panel.visible
	return false


func _open_events(pair: Cli.Connection, star: StarSystem) -> void:
	star.events_poll = EventsPoll.new(pair.events_url, 1.0, not pair.events_given)
	star.events_poll.events_ready.connect(_on_events.bind(star))
	star.events_poll.stream_absent.connect(_on_events_absent.bind(star))
	star.add_child(star.events_poll)


## A probed event stream is not there: the poll goes, quietly.
func _on_events_absent(reason: String, star: StarSystem) -> void:
	print_verbose("no event stream at %s (%s)" % [star.options.events_url, reason])
	star.events_poll.queue_free()
	star.events_poll = null


## An answer of the event stream: the new lines join the headline feed (the first answer, the
## backlog, only its newest few) and, after the first answer, each plays its class's effect on
## every body it names that the view has.
func _on_events(answer: Dictionary, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	var fresh := star.operator_events.ingest(answer)
	if not star.events_primed:
		star.events_primed = true
		for event in fresh.slice(maxi(fresh.size() - PRIME_LINES, 0)):
			star.world.note(event.row(), event.cls, event.indent(), event.refs)
		return
	var now := ApiSource.now()
	for event in fresh:
		if event.tag in PLANNER_TAGS:
			_planner_line(star, "%s  %s" % [event.tag, event.text], event.cls, event, event.text)
		else:
			star.world.note(event.row(), event.cls, event.indent(), event.refs)
		for ref in event.refs:
			var body := OperatorEvents.resolve(ref, star.world, star.fleet_moons)
			if not body.is_empty():
				star.effects.play(event.cls, body["kind"], body["id"], now, event.seq)


## The tags of the event stream's lines that are the node planner's.
const PLANNER_TAGS := ["planner", "solver"]


## A line of the node planner's (its own news of a plan, or a line of the event stream under
## one of PLANNER_TAGS): it goes to the console's message screen, and into the headline feed
## only while the console is switched off (`p`), so it is never said twice at once.
func _planner_line(star: StarSystem, text: String, tone: String, event: OperatorEvents.Event = null, short: String = "") -> void:
	star.solver_console.say(short if not short.is_empty() else text, tone)  # every line of that screen is the planner's: its short form, without the tag
	if solver_console.wanted:
		return
	if event:
		star.world.note(event.row(), event.cls, event.indent(), event.refs)
	else:
		star.world.note(text, tone)


## Where a body is on screen for the effects: its centre and projected radius, {} when it is gone
## or behind the camera.
func _locate(kind: String, id: String) -> Dictionary:
	var found: Variant = _position_of(kind, id)
	if found == null or TreeLayout.alpha(kind, id) <= 0.0:
		return {}
	var at: Vector3 = found + _shift()
	if rig.is_position_behind(at):
		return {}
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * _radius_of(kind, id))
	return {"center": center, "radius": center.distance_to(edge)}


## A body's radius in the world now (its kind's, a moon its size; in the tree its row's pixels).
func _radius_of(kind: String, id: String) -> float:
	match kind:
		"sun":
			return TreeLayout.radius("sun", world.sun_radius())
		"worker":
			return TreeLayout.radius("worker", WorldView.worker_radius(world.workers[id]) if world.workers.has(id) else WorldView.WORKER_RADIUS)
		"exec":
			return TreeLayout.radius("vm", WorldView.MOON_RADIUS)
		"cache":
			return TreeLayout.radius("cache", WorldView.CACHE_RADIUS)
		"evaluation":
			return TreeLayout.radius("evaluation", WorldView.EVALUATION_RADIUS)
		"build":
			return TreeLayout.radius("build", WorldView.BUILD_RADIUS)
		"moon":
			var size: float = fleet_moons.moons[id].size if fleet_moons and fleet_moons.moons.has(id) else WorldView.MOON_RADIUS
			return TreeLayout.radius("moon", size, TreeLayout.moon_pixels(size))
		"federation":
			return system.federation_show.spots[id].size if system.federation_show.spots.has(id) else FederationShow.NODE
		"beacon":
			return TreeLayout.radius("beacon", WorldView.SUBSTITUTER_RADIUS)
		"queue":
			return TreeLayout.radius("queue", WorldView.QUEUE_RADIUS)
		"ship":
			return TreeLayout.radius("ship", WorldView.SHIP_RADIUS)
	return 1.0


## The tree view on or off: the view drops its flash at once and the bodies glide into their
## rows (or back to their orbits) over the next frames; the selection stays as it is, the
## camera rests on the server while the tree shows. The state is remembered unless told not
## to (the start-up call).
func _set_flat(on: bool, remember: bool = true) -> void:
	flat = on
	_feeds_open = not on
	if rig:
		rig.fixed = on  # the tree is not turned by a drag
	for star in systems:
		star.view.set_flat(on)
		if star.build_links:
			star.build_links.settle()
			star.pr_links.settle()
	tree_overlay.show_links([])
	if is_inside_tree():
		_apply_visibility()
	if hud:
		hud.flat = on
		hud.set_feeds(on, on)
		hud.flash("f: tree view %s" % ("on" if on else "off"))
	if remember:
		Settings.save_flat(on, settings_path)


## `g` (or the tab) in either view: the feeds fold away, or unfold again (over the tree, or back
## in their corners of the solar system). The tab stands in for folded feeds in both views and
## stays beside them while the tree shows; the solar system starts with the feeds shown, the tree
## with them folded.
func _toggle_feeds() -> void:
	_feeds_open = not _feeds_open
	hud.set_feeds(not _feeds_open, flat or not _feeds_open)
	hud.flash("g: log %s" % ("shown" if _feeds_open else "folded"))


## The tree view's frame: the blend eases toward the view that is on. While any of the tree
## shows, the rows are laid out again every TREE_EVERY frames in the room under the header
## (TreeLayout.place), each row's slot glides to its place, and the slots are projected into
## the world at the camera's depth for the bodies to glide to; the overlay fades with the blend.
func _tree_step(delta: float) -> void:
	var before := TreeLayout.blend
	TreeLayout.blend = move_toward(before, 1.0 if flat else 0.0, delta / TREE_EASE)
	if TreeLayout.blend <= 0.0:
		if before > 0.0:
			TreeLayout.clear()
			_tree_placed = {}
			tree_overlay.show_tree({}, 0.0)
		return
	_tree_tick += 1
	if _tree_tick % TREE_EVERY == 0 or _tree_placed.is_empty():
		var room := hud.tree_room()
		_tree_placed = TreeLayout.place(TreeLayout.rows(world, fleet, fleet_moons if moon_overlay.visible else null, TreeLayout.capacity(room), build_links), room)
		TreeLayout.aim(_tree_placed["slots"])
	TreeLayout.settle(delta)
	var lines: Array[Dictionary] = []
	if flat:
		lines = TreeLayout.link_lines(build_links, fleet_moons if moon_overlay.visible else null)
	tree_overlay.show_links(lines, world.time)
	var depth := rig.global_position.distance_to(rig.look_point())
	TreeLayout.unit = rig.project_position(Vector2.ZERO, depth).distance_to(rig.project_position(Vector2.RIGHT, depth))
	for key in TreeLayout.slots:
		TreeLayout.targets[key] = rig.project_position(TreeLayout.slots[key], depth)
	tree_overlay.show_tree(_tree_placed, TreeLayout.eased())


## `b`, the band's toggle or its tab toggles the band between its two states: the one-line
## strip and the strip with the host tiles (details); the band never hides while the connection
## has a fleet feed (a band the feed left is brought back as the strip).
func _on_fleet_requested() -> void:
	if fleet_panel and system.feed.shown():
		_cycle_fleet_panel()


func _cycle_fleet_panel() -> void:
	if not fleet_panel.visible:
		_show_fleet_panel(true)
		_set_fleet_details(false)
		hud.flash("b: fleet strip")
	elif not fleet_panel.details:
		_set_fleet_details(true)
		hud.flash("b: fleet details")
	else:
		_set_fleet_details(false)
		hud.flash("b: fleet strip")


## The band's details (the host tiles) on or off: with them on the band counts as an open panel
## (Esc folds it back to the strip, topmost first); as the strip it is no panel to close.
func _set_fleet_details(on: bool) -> void:
	fleet_panel.details = on
	if on:
		panels.opened("fleet")
	else:
		panels.closed("fleet")


func _show_fleet_panel(on: bool) -> void:
	_band_open = on
	fleet_panel.visible = on
	if not on:
		panels.closed("fleet")


func _on_controls_toggled(open: bool) -> void:
	if open:
		panels.opened("controls")
	else:
		panels.closed("controls")
	_sync_log()
	hud.flash("c: controls panel %s" % ("open (c again closes it)" if open else "closed"))


func _on_list_closed() -> void:
	panels.closed("list")
	hud.flash("l: list closed")


func _set_paused(value: bool) -> void:
	paused = value
	if paused:
		# the clocks stand first, so the line that says so stands with them
		ApiSource.frozen_at = Time.get_unix_time_from_system()
		hud.frozen_clock = Time.get_time_string_from_system()
		_pause_ticks = Time.get_ticks_usec()
		Engine.time_scale = 0.0
		rig.still = true
		hud.flash("space: paused, nothing moves or updates until space resumes")
	else:
		ApiSource.frozen_at = -1.0
		hud.frozen_clock = ""
		hud.frame_delta = -1.0
		Engine.time_scale = 1.0
		rig.still = false
		randomize()
		hud.flash("space: resumed, reading the current state")
	for star in systems:
		star.transmission.paused = paused
		if star.file_source:
			star.file_source.set_process(not paused)
		elif not paused and star.metrics:
			_reload_worker_and_evaluation_state(star)
		if not paused:
			# what the pause dropped is asked for again: the fleet and the controls as they are now
			if star.fleet_poll:
				star.fleet_poll.poll()
			if star.control_poll:
				star.control_poll.poll()


func _open_file(options: Cli, star: StarSystem) -> void:
	var path := Cli.resolve_file_path(options.file)
	if not FileAccess.file_exists(path):
		_fail("cannot read %s" % path)
		return
	star.file_source = FileSource.new(path, options.speed)
	star.file_source.event_received.connect(_on_event.bind(star))
	star.add_child(star.file_source)


## The built-in scene (`--demo`): one source in place of the stream, the polls, the fleet feed
## and the operator's event stream, wired to the handlers the live sources feed. The fleet
## layers show from the start, the scene's released workers leave soon after they go offline,
## the random numbers the view draws with start from the scene's seed, and nothing is asked of
## a server, a bridge or a control server: there is none.
func _open_demo(options: Cli, star: StarSystem) -> void:
	seed(options.demo_seed)
	star.options.fleet_poll = DemoFeed.FLEET_EVERY / options.demo_speed
	star.feed.configured = true
	star.feed.given = true
	star.world.offline_visible = DemoFeed.OFFLINE_VISIBLE
	star.world.stream_opened()
	_show_fleet_layers(star)
	star.demo = DemoSource.new(options.demo_seed, options.demo_speed, options.demo_federation)
	star.demo.event_received.connect(_on_event.bind(star))
	star.demo.effects_ready.connect(_on_effects.bind(star))
	star.demo.fleet_ready.connect(_on_fleet.bind(star))
	star.demo.events_ready.connect(_on_events.bind(star))
	star.demo.posted.connect(_on_dispatch_posted.bind(star))
	star.add_child(star.demo)


func _open_url(pair: Cli.Connection, star: StarSystem) -> void:
	if pair.is_token_sent_unencrypted():
		push_warning("Don't send the API token unencrypted over http://. Use https:// for this host.")
	var permission_check := GradientTokenPermissionCheck.new(pair.url, pair.token)
	permission_check.gradient_token_refused.connect(_token_refused.bind(star))
	star.add_child(permission_check)
	star.hide_private_names = pair.hide_private_names
	star.metrics = MetricsPoll.new(pair.url, pair.token, pair.poll)
	star.directory = NameDirectory.new(pair.url, pair.token, pair.hide_private_names, star.world)
	for source: ApiSource in [star.metrics, star.directory]:
		_listen_effect_source(source, star)
	if not pair.hide_private_names:
		star.details = EvaluationDetails.new(pair.url, pair.token)
		_listen_effect_source(star.details, star)
	star.transmission.connected = false
	star.stream = WebSource.new(pair.url, pair.token)
	star.stream.connection_changed.connect(_on_connection_changed.bind(star))
	star.stream.event_received.connect(_on_event.bind(star))
	star.add_child(star.stream)


## The fleet feed of a system: polled from the start, but its layers (the moons, the band, the
## bridge's log tail, the wider worker pitch) come only with a feed wanted by flag or one that
## answered (FeedGate); a probe that finds none leaves the system as it is. The band at the
## bottom is one for all, showing the current system's fleet.
func _open_fleet(pair: Cli.Connection, star: StarSystem) -> void:
	star.feed.configured = true
	star.feed.given = pair.fleet_given
	star.fleet_poll = FleetPoll.new(pair.fleet_url, pair.fleet_poll, not pair.fleet_given)
	star.fleet_poll.note_key = pair.dispatch_key
	if pair.is_dispatch_key_sent_unencrypted():
		push_warning("Don't send the dispatch key unencrypted over http://. Use https:// for this host.")
	star.fleet_poll.fleet_ready.connect(_on_fleet.bind(star))
	star.fleet_poll.rows_ready.connect(_on_fleet_rows.bind(star))
	star.fleet_poll.feed_absent.connect(_on_feed_absent.bind(star))
	star.fleet_poll.posted.connect(_on_dispatch_posted.bind(star))
	star.add_child(star.fleet_poll)
	if star.feed.shown():
		_show_fleet_layers(star)


## The fleet layers of a system come up: its moons, the band (one for all), the bridge's log
## tail and the room between the workers for their families.
func _show_fleet_layers(star: StarSystem) -> void:
	if star.fleet_moons == null:
		star.fleet_moons = FleetMoons.new()
	star.log_tail.base = LogTail.bridge_base(star.options.fleet_url)
	star.world.worker_pitch = World.WORKER_PITCH
	if fleet_panel == null:
		_wire_fleet_panel(FleetPanel.new(star.options.fleet_poll))
	if star == system:
		_apply_fleet_visibility()


## A probed feed is not there: the connection is one without a fleet, and nothing says otherwise.
func _on_feed_absent(reason: String, star: StarSystem) -> void:
	star.feed.observe_absent()
	print_verbose("no fleet feed at %s (%s)" % [star.options.fleet_url, reason])
	if star == system:
		_apply_fleet_visibility()


## The band is wired as the moons are: a tile's click goes to the moons' handler (the host is
## selected and followed), its toggle cycles the band, and the overlays keep their clicks and
## labels off it.
func _wire_fleet_panel(panel: FleetPanel) -> void:
	fleet_panel = panel
	if hud:
		hud.attach_fleet(panel)
	panel.host_selected.connect(_on_host_selected)
	panel.cycle_requested.connect(_cycle_fleet_panel)
	panel.queue_requested.connect(_toggle_queue)
	if moon_overlay:
		moon_overlay.band = panel
	if ring_labels:
		ring_labels.band = panel


func _on_fleet(snapshot: Fleet, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	star.feed.observe_answer()
	if star.fleet_moons == null:
		_show_fleet_layers(star)
	star.fleet = snapshot
	if star == system:
		_cost_tick = 0  # the cost view follows the fleet: its tags are made again on the next frame
	star.slurm_queue.observe(snapshot.jobs, Time.get_ticks_msec() / 1000.0)
	if snapshot.project != star.project:
		star.set_project(snapshot.project)
		hud.set_systems(_system_titles(), current, _system_tones())
	for line in star.fleet_health.observe(snapshot, Time.get_unix_time_from_system()):
		star.world.note(line["text"], line["tone"])
	star.fleet_moons.dim = star.fleet_health.dim()
	star.fleet_moons.worker_ring = star.world.worker_ring
	star.fleet_moons.set_parents(snapshot.topology.parents(star.world))
	star.fleet_moons.observe(snapshot, Time.get_unix_time_from_system())
	star.size_bodies()
	star.build_links.observe(snapshot, star.world.evaluations, star.world.time)
	star.solver_show.observe(snapshot.solver, star.world.time, snapshot.hosts)
	star.solver_console.observe(snapshot.solver, star.world.time, Time.get_unix_time_from_system())
	for line in star.solver_notes.observe(snapshot.solver, Time.get_unix_time_from_system()):
		_planner_line(star, line["text"], line["tone"], null, line.get("short", ""))
	star.healer_show.observe(snapshot.healer, star.world.time)
	star.federation_show.observe(snapshot.federation, star.world.time)
	star.world.observe_substitutions(snapshot.substitutions, snapshot.substitution_sources)
	star.world.observe_cached(snapshot.cached)
	star.world.observe_evaluations(snapshot.evaluations)
	star.queue_bodies.place(snapshot.queues, star.world.time)
	star.view.queues = snapshot.queues
	star.merge_queues.observe(snapshot.queues, star.world, star.world.time)
	star.view.queue_bodies = star.queue_bodies
	if star == system:
		_sync_dispatch()
		_plate_tick = 0
		controls_panel.set_fleet_jobs(snapshot.jobs)
		celestial_list.queues = snapshot.queues
		if fleet_panel:
			fleet_panel.show_fleet(snapshot)


## The rows a lean feed serves beside its document: the substitutions and the cached builds.
func _on_fleet_rows(kind: String, rows: Array, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	if kind == "substitutions":
		star.world.observe_substitutions(rows)
	elif kind == "cached":
		star.world.observe_cached(rows)


## The control server: its state feeds the header's ops row and the controls panel (which exists
## without it, and says so), a selected moon becomes its node.
func _open_control(pair: Cli.Connection, star: StarSystem) -> void:
	star.control_poll = ControlPoll.new(pair.control_url, pair.control_poll, not pair.control_given)
	star.control_poll.state_ready.connect(_on_controls.bind(star))
	star.control_poll.answered.connect(_on_control_answer.bind(star))
	star.control_poll.fetched.connect(_on_control_result.bind(star))
	star.control_poll.server_absent.connect(_on_control_absent.bind(star))
	star.add_child(star.control_poll)


## A probed control server is not there: the poll goes and the panel says nothing is configured.
func _on_control_absent(reason: String, star: StarSystem) -> void:
	print_verbose("no control server at %s (%s)" % [star.options.control_url, reason])
	star.control_poll.queue_free()
	star.control_poll = null
	star.controls = Controls.new()
	star.control_state = {}
	if star == system:
		controls_panel.configured = false
		controls_panel.desk.update(star.controls)


func _on_controls(snapshot: Controls, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	star.controls = snapshot
	star.control_seen = star.control_seen or snapshot.known()
	_queue_modes(star)
	if star != system:
		return
	controls_panel.desk.update(snapshot)
	_control_news()


## Each gate's mode from the console (QueueFacts.mode_of), read once per snapshot, never a frame.
func _queue_modes(star: StarSystem) -> void:
	star.view.queue_modes.clear()
	for body in star.queue_bodies.ordered():
		var mode := QueueFacts.mode_of(star.controls.autovon, star.controls.armed, body.id)
		if mode:
			star.view.queue_modes[body.id] = mode


func _on_control_request(path: String, body: Dictionary) -> void:
	if controls_panel.desk.quiet(control_poll != null):
		return  # no control server to speak of: nothing is asked of it and nothing is said
	control_poll.post(path, body)


## An answer lands on the desk (which may hand back the arm that waited for a select: it goes
## out at once) and the panel redraws at once (the ARMED toggle must not wait for the next poll).
func _on_control_answer(path: String, ok: bool, answer: Dictionary, star: StarSystem) -> void:
	if star != system:
		return
	if not ok and controls_panel.desk.quiet(control_poll != null):
		return  # a server that never answered has no errors worth showing
	controls_panel.send(controls_panel.desk.answer(path, ok, answer, ApiSource.now()))
	_control_news()
	if controls_panel.visible:
		controls_panel.refresh(ApiSource.now(), control_poll.failing_for() if control_poll else 0.0)


## Once a fired control is done, its whole answer is read from the server for the output pane
## (the outcome line under the control is its summary).
func _fetch_result() -> void:
	var due := controls_panel.desk.result_due()
	if due.is_empty() or control_poll == null:
		return
	control_poll.fetch("/control/result?control=%s&target=%s&limit=%d" % [str(due["control"]).uri_encode(), str(due["target"]).uri_encode(), OutputPane.WINDOW_MAX / 2])


## The newest window of the answer lands in the output pane (a followed log gives way to it until
## the highlight moves); the pane pages back through the rest (`_on_chunk_wanted`). A read that
## failed changes nothing.
func _on_control_result(_path: String, ok: bool, answer: Dictionary, star: StarSystem) -> void:
	if _path.begins_with(InstanceLever.PLAN_PATH):
		if star == system:
			lever_panel.model.observe_plan(_path, ok, answer)
		return
	if _path.begins_with(InstanceLever.WHATIF_PATH):
		if star == system:
			lever_panel.model.observe_whatif(_path, ok, answer)
		return
	if _path.begins_with(InstanceLever.LEVERS_PATH):
		if star == system:
			lever_panel.model.observe(answer if ok else {"levers": [], "error": str(answer.get("error", "no answer"))})
		return
	if not ok or star != system:
		return
	var source := {"kind": "result", "seq": int(answer.get("seq", 0))}
	if source != controls_panel.output.source:
		log_tail.stop()
	var what := ("%s %s" % [str(answer.get("control", "")), str(answer.get("target", ""))]).strip_edges()
	var at := str(answer.get("at", ""))
	var note := at.get_slice(" ", at.get_slice_count(" ") - 1)  # the clock of a "MM-DD H:MMPM" stamp
	controls_panel.show_window(what, source, answer, "answer" if Controls._flag(answer.get("ok", true)) else "error", note)


## The output pane nears an edge of its window: the chunk beyond it comes from the text's source,
## the bridge for a log (the tail fetches it), the control server for an answer (`from` NEWEST
## asks for the newest window).
func _on_chunk_wanted(from: int, limit: int) -> void:
	var source: Dictionary = controls_panel.output.source
	match str(source.get("kind", "")):
		"log":
			if log_tail.following():
				log_tail.fetch(from, limit)
		"result":
			if control_poll:
				var window := "&limit=%d" % limit if from < 0 else "&from=%d&limit=%d" % [from, limit]
				control_poll.fetch("/control/result?seq=%d%s" % [int(source.get("seq", 0)), window])


## The output pane follows the highlighted build's or exec job's log while the controls panel shows:
## through the bridge that serves the fleet feed when the connection has one, else a build's log
## straight from the API (an exec job's needs the bridge); any other highlight, or the panel
## closing, stops it.
func _sync_log() -> void:
	var kind: String = controls_panel.desk.highlight["kind"]
	var wanted := LogTail.uuid_of(controls_panel.desk.highlight["id"]) if controls_panel.visible and kind in LogTail.KINDS else ""
	var tailed := log_tail.base != ""
	if wanted == "" or (not tailed and kind != "build"):
		if log_tail.following() or log_stream.following():
			log_tail.stop()
			log_stream.stop()
			controls_panel.clear_output()
		return
	if tailed:
		if log_tail.follows(kind, wanted):
			return
		log_tail.follow(kind, wanted)
	else:
		if log_stream.follows(wanted):
			return
		log_stream.follow(wanted)
	if log_tail.following() or log_stream.following():
		controls_panel.show_output(_log_caption(), "", "live", "waiting", _log_source())


func _log_source() -> Dictionary:
	return {"kind": "log", "id": log_tail.id if log_tail.following() else log_stream.id}


func _log_caption() -> String:
	return "log · %s" % controls_panel.desk.highlight["name"]


## A job row clicked in the controls panel: when the fleet feed names a build the job builds now
## that the view knows, the camera follows that build (its card, controls and log then show).
func _on_job_picked(job: Dictionary) -> void:
	var key := _job_build_of(job)
	if key == "":
		return
	if not focus.is_on("build", key):
		focus.toggle("build", key)
	hud.flash("job %s → %s" % [job.get("id", ""), world.names.get(key.get_slice("/", 1), "build")])


## The view's build a job builds now, for the panel's tiles: "" when the feed names none it knows.
func _job_build_of(job: Dictionary) -> String:
	return JobFacts.build_of(world, job)


## The API's stream lands whole each time (the text so far): the window takes it as one document.
func _on_log_stream(state: Dictionary, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	if star != system:
		return
	var error: String = state["error"]
	var done: bool = state["done"]
	var text: String = state["text"]
	var document := {"from": 0, "text": text, "cursor": text.length(), "head": 0, "done": done, "error": error}
	controls_panel.show_window(_log_caption(), _log_source(), document, "error" if error else ("done" if done else "live"), error)


func _on_log(state: Dictionary, star: StarSystem) -> void:
	if paused:
		return  # a paused console takes nothing in; resuming asks again
	if star != system:
		return
	var error: String = LogTail.error_text(state["error"])
	var done: bool = state["done"]
	var document := {"from": state["from"], "text": state["text"], "cursor": maxi(int(state["cursor"]), 0), "head": state["head"],
					 "done": done, "error": state["error"]}
	controls_panel.show_window(_log_caption(), _log_source(), document, "error" if error else ("done" if done else "live"), error)


## What the desk has for the feed: a fire sent, its outcome, a refusal.
func _control_news() -> void:
	for line in controls_panel.desk.take_news():
		world.note(line["text"], line["tone"])


## What the controls follow: the list's row, else the body the camera follows, else the server the
## camera rests on; never the body under the pointer, since a hover must not move what an armed
## key acts on. Its facts are looked up when it changes and again every FACTS_EVERY frames.
func _update_highlight() -> void:
	_highlight_tick += 1
	var row := celestial_list.current() if celestial_list.visible else null
	var list_row := {"kind": row.kind, "id": row.id} if row else {}
	var highlighted := ControlDesk.highlighted(list_row, focus.kind, focus.id, focus.active())
	_highlight_picked = not list_row.is_empty() or focus.active()
	var kind: String = highlighted["kind"]
	var id: String = highlighted["id"]
	var key := "%s:%s" % [kind, id]
	if key == _highlight_key and _highlight_tick % FACTS_EVERY != 0:
		return
	var moved := key != _highlight_key
	_highlight_key = key
	if kind == "ship":
		# a followed ship wears the marker; the panel shows its queue (the card with the entry
		# outlined, the AUTOVON controls on the picked entry)
		kind = "queue"
		id = QueueBodies.repo_of(id)
	var entry := Celestials.describe(world, fleet_moons, kind, id, fleet.queues) if kind else null
	var role: String = fleet.topology.role_of(id, world)["role"] if kind == "worker" else ""
	controls_panel.desk.set_highlight(kind, id, entry.name if entry else id, Celestials.facts(world, entry, fleet, fleet_moons, build_links), role, entry.label if entry else "")
	match kind:
		"moon":
			controls_panel.show_card("moon", HostFacts.of(world, fleet, fleet_moons, id, build_links))
		"worker":
			controls_panel.show_card("worker", WorkerFacts.of(world, fleet, id))
		"sun":
			controls_panel.show_card("sun", ServerFacts.of(world, transmission, fleet.dispatch, Time.get_unix_time_from_system()))
		"exec":
			controls_panel.show_card("exec", ExecFacts.of(world, id))
		"cache":
			controls_panel.show_card("cache", CacheFacts.of(world, fleet, id))
		"evaluation":
			controls_panel.show_card("evaluation", EvaluationFacts.of(world, id, fleet, build_links, fleet_moons))
		"queue":
			controls_panel.show_card("queue", QueueFacts.of(fleet, id, world))
		"build":
			controls_panel.show_card("build", BuildFacts.of(world, id))
		"beacon":
			controls_panel.show_card("beacon", BeaconFacts.of(world, id))
		_:
			controls_panel.show_card("", {})
	if moved:
		_sync_log()


## The highlighted body on screen for the selection marker ({center, radius}); {} when nothing is
## picked, the body is off screen, or the marker has no place: it shows what the controls panel and
## the list are about, and in the tree view it always marks the picked row (the bare solar system
## stays clean).
func _selection_spot() -> Dictionary:
	if not marker_shown(controls_panel.visible, celestial_list.visible, flat):
		return {}
	if not _highlight_picked or _highlight_key.is_empty():
		return {}
	var kind := _highlight_key.get_slice(":", 0)
	var id := _highlight_key.substr(kind.length() + 1)
	return _locate(kind, id)


## Whether the selection marker may show: with the controls panel or the list open, or in the tree
## view, where a click's pick is always marked.
static func marker_shown(controls_open: bool, list_open: bool, tree: bool) -> bool:
	return controls_open or list_open or tree


## The instance-type lever's keys: `v` opens or closes it (with a control server); while it
## shows and the list's filter box does not hold the keys, its own keys go to it.
func _lever_key(keycode: int) -> bool:
	if celestial_list.visible:
		return false
	if keycode == KEY_V:
		if control_poll == null:
			hud.flash("v: no control server, no lever")
			return true
		lever_panel.toggle()
		if lever_panel.visible:
			panels.opened("lever")
			_lever_asked = -INF
			hud.flash("v: instance types (type to filter, tab sorts, enter picks then confirms, esc back)")
		return true
	return lever_panel.visible and lever_panel.key(keycode)


## While the instance-type panel shows (and the list's filter box does not hold the keys), a typed
## character filters its list: true when taken.
func _lever_typed(unicode: int, keycode: int) -> bool:
	if not lever_panel.visible or celestial_list.visible or keycode == KEY_V:
		return false
	return lever_panel.typed(unicode)


## While the lever shows, its levers are read every LEVER_EVERY seconds and a pull's what-if once.
func _poll_lever(real: float) -> void:
	if not lever_panel.visible or control_poll == null:
		return
	if real - _lever_asked >= LEVER_EVERY:
		_lever_asked = real
		control_poll.fetch(InstanceLever.LEVERS_PATH)
	var due := lever_panel.model.whatif_due()
	if due:
		control_poll.fetch(due)
	var plan := lever_panel.model.plan_due(real)
	if plan:
		control_poll.fetch(plan)


## A confirmed pull on a lever the server lets apply. This console has no apply call: the lever
## says so (the server's own answer is "not enabled" on every lever, so this is not reached).
func _on_lever_apply(_lever: String, _type: String) -> void:
	lever_panel.model.observe_apply(false, {"stage": InstanceLever.FAILED})
	hud.flash("lever: apply is not available from this console")


## The machine the current system's server runs on, as its feed says now: the plate under the
## server and the list's dispatch rows follow it. A console that only views (`--view-only`)
## sends no request, so nothing is armed there.
func _sync_dispatch() -> void:
	var dispatch := fleet.dispatch if system.feed.shown() else Dispatch.new()
	if view_only:
		dispatch.requests = false
	elif dispatch.keyed and dispatch.requests and not system.demo and (fleet_poll == null or fleet_poll.note_key.is_empty()):
		dispatch.lock(Dispatch.NO_KEY)
	var busy := 0
	for evaluation in world.evaluations.values():
		busy += 0 if evaluation.finished else 1
	dispatch_desk.observe(dispatch, busy, ApiSource.now())
	dispatch_overlay.show_plate(dispatch.plate(Time.get_unix_time_from_system()))
	celestial_list._dirty = true


## The plate's frame: the server's place on screen (none in the tree's rows) and the pointer.
func _track_dispatch(delta: float) -> void:
	var spot := _locate("sun", "") if TreeLayout.blend < 0.5 else {}
	dispatch_overlay.beside = cost_overlay.visible
	dispatch_overlay.track(spot.get("center", Vector2.ZERO), float(spot.get("radius", 0.0)), 0.0 if spot.is_empty() else 1.0 - clampf(TreeLayout.blend * 2.0, 0.0, 1.0), get_viewport().get_mouse_position(), delta)


## The frame of the other bodies' plates: every worker, fleet host and federation node the
## feed names a machine for, where it is on screen, clear of the names, the panels, the bodies
## and the server's own plate; none in the tree's rows. With the cost view they are its price
## tags too (TypePlates.money).
## The type plates in a frame of the running console. While the view is in hand (the camera
## turns, zooms or flies, the tree folds) the plates are placed in every frame, as their bodies
## are. At rest a body drifts by a fraction of a pixel a frame, and its plate is placed every
## TYPES_EVERY frames (with the seconds since, so its fades run as they did); the rings' numbers
## stand on rings that turn, so they are placed in every frame whatever the plates do.
func _pace_types(delta: float) -> void:
	_types_delta += delta
	_types_frame += 1
	var eye := rig.global_position
	var in_hand := view_in_hand(eye, _types_eye, rig.distance) or galaxy.position != _types_galaxy or TreeLayout.blend != _types_blend
	_types_eye = eye
	_types_galaxy = galaxy.position
	_types_blend = TreeLayout.blend
	if in_hand or _types_frame % TYPES_EVERY == 0:
		_track_types(_types_delta)
		_types_delta = 0.0
	else:
		_track_ring_numbers(_plate_hard)


## Whether the camera moved between two frames by more than its own slow sway: REST_STEP of its
## distance from what it looks at (a drag, a zoom, a fit, a shake).
static func view_in_hand(eye: Vector3, before: Vector3, distance: float) -> bool:
	return eye.distance_to(before) > REST_STEP * maxf(distance, 1.0)


func _track_types(delta: float) -> void:
	if _plate_tick % FACTS_EVERY == 0:
		_plate_rows.assign(fleet.machine_types.rows(world, fleet, fleet_moons if moon_overlay.visible else null, system.federation_show) if system.feed.shown() else [])
	_plate_tick += 1
	type_plates.money = cost_overlay.visible
	var sight := 1.0 - clampf(TreeLayout.blend * 2.0, 0.0, 1.0)
	var spots: Array[Dictionary] = []
	var soft: Array[Rect2] = []
	var hard := hud.solid()
	if sight > 0.0 and not _plate_rows.is_empty():
		var names: Dictionary = view.labels.placed()
		var window := get_viewport().get_visible_rect()
		for row in _plate_rows:
			var kind: String = row["kind"]
			var id: String = row["id"]
			var spot := _locate(kind, id)
			if spot.is_empty() or not window.grow(float(spot["radius"])).has_point(spot["center"]):
				continue  # a body out of the window wears no plate at the window's edge
			var key := TypePlates.key_of(kind, id)
			spots.append({"key": key, "kind": kind, "plate": row["plate"], "centre": spot["center"], "reach": spot["radius"], "name": names.get(PLATE_NAMES[kind] + id, Rect2()),
				"picked": (_highlight_picked and _highlight_key == key) or (kind == "moon" and selected_host == id),
				"alpha": fleet_moons.moons[id].alpha if kind == "moon" and fleet_moons and fleet_moons.moons.has(id) else 1.0})
		soft.assign(names.values())
		for entry in ring_labels.entries():
			soft.append(entry["rect"])
		for disc in view.labels.discs():
			soft.append(disc["box"])
		for box in [dispatch_overlay.rect(), cost_overlay.server_box()]:
			if box.has_area():
				hard.append(box)
		hard.append_array(cost_overlay.tag_boxes())
	type_plates.track(spots, hard, soft, get_viewport().get_mouse_position(), sight, delta)
	_plate_hard = hard
	_track_ring_numbers(hard)
	var priced := {}
	for key in type_plates.shown() if cost_overlay.visible else {}:
		var shown: Dictionary = type_plates.shown()[key]
		if int(shown["level"]) >= TypePlate.BADGE and float(shown["alpha"]) > 0.5 and float(shown["plate"].get("usd_h", 0.0)) > 0.0:
			priced[key] = float(shown["plate"]["usd_h"])
	cost_overlay.plated = priced


## The rings' numbers for this frame: the view's callouts at their places on the screen, with
## the sun's middle, the rings' reach there and the boxes a number may not stand on (the
## panels, the server's plate and cost box).
func _track_ring_numbers(hard: Array[Rect2]) -> void:
	var callouts: Array[Dictionary] = []
	var centre := World.server_position() + _shift()
	var window := get_viewport().get_visible_rect().size
	if view.ring_callouts.is_empty() or rig.is_position_behind(centre):
		ring_numbers.track(callouts, Vector2.ZERO, 0.0, hard, window)
		return
	var sun := rig.unproject_position(centre)
	var reach := sun.distance_to(rig.unproject_position(centre + rig.global_basis.x * world.sun_radius() * WorldView.SOLVER_RINGS[SolverShow.TIME] * WorldView.SOLVER_PIN[1]))
	for callout in view.ring_callouts:
		var at: Vector3 = callout["at"] + _shift()
		if rig.is_position_behind(at):
			continue
		var on_screen := callout.duplicate()
		on_screen["at"] = rig.unproject_position(at)
		callouts.append(on_screen)
	var disc := sun.distance_to(rig.unproject_position(centre + rig.global_basis.x * world.sun_radius()))
	var avoid: Array[Rect2] = hard.duplicate()
	avoid.append(Rect2(sun - Vector2(disc, disc), Vector2(disc, disc) * 2.0))  # no number on the sun's disc
	ring_numbers.track(callouts, sun, reach, avoid, window)


## `t`, a click on the server's plate or on a type badge of its card: the list opens with the
## keys on the types the server could run on (on `type` when one is named, armed); without a
## feed that says what the server runs on a line says so instead.
func _open_dispatch(type: String = "") -> void:
	var was := celestial_list.visible
	if not celestial_list.open_dispatch(type):
		hud.flash("t: this system's feed does not say what the server runs on")
		return
	if not was:
		panels.opened("list")
	hud.flash("t: the server's instance type, in the list (enter arms, enter again requests; del cancels a request)")


## `t` while the list does not show (the list takes it while it does): true when taken.
func _dispatch_key(keycode: int) -> bool:
	if keycode != KEY_T or celestial_list.visible:
		return false
	_open_dispatch()
	return true


## Enter on the armed type in the list: the request for it goes to the feed (the scene's own
## in the demo), which writes it down. Nothing is resized from here.
func _on_dispatch_request(_type: String) -> void:
	var type := dispatch_desk.sending(ApiSource.now())
	if type:
		_post_dispatch(Dispatch.REQUEST_ROUTE, _signed({"type": type}))


## Del on a pending request: the cancellation goes to the feed.
func _on_dispatch_cancel() -> void:
	dispatch_desk.cancelling(ApiSource.now())
	_post_dispatch(Dispatch.CANCEL_ROUTE, _signed({}))


## A note with who sits here (`--operator`), when that was said: the feed keeps it as the
## request's `by` and may write it into its log.
func _signed(body: Dictionary) -> Dictionary:
	if operator:
		body["by"] = operator
	return body


func _post_dispatch(route: String, body: Dictionary) -> void:
	if system.demo:
		system.demo.post(route, body)
	elif fleet_poll and not view_only:
		fleet_poll.post(route, body)
	else:
		_on_dispatch_posted(route, false, {"error": "no fleet feed to ask"}, system)


## The feed's answer to a request or a cancellation: the lever follows it and a line says so.
func _on_dispatch_posted(route: String, ok: bool, answer: Dictionary, star: StarSystem) -> void:
	if star != system or route not in [Dispatch.REQUEST_ROUTE, Dispatch.CANCEL_ROUTE]:
		return
	var line := dispatch_desk.requested(ok, answer, ApiSource.now()) if route == Dispatch.REQUEST_ROUTE else dispatch_desk.cancelled(ok, answer, ApiSource.now())
	hud.flash(line)
	celestial_list._dirty = true
	star.world.note(line, "info" if ok else "bad")


## The queue inspector's keys: `w` opens or closes it (with a fleet feed); while it shows and
## the list's filter box does not hold the keys, its own keys go to it. True when the key was taken.
func _queue_key(keycode: int) -> bool:
	if celestial_list.visible:
		return false
	if keycode == KEY_W:
		_toggle_queue()
		return true
	return queue_panel.visible and queue_panel.key(keycode)


## `w`, or a click on the band's queue strip: the queue inspector opens over the band or closes.
func _toggle_queue() -> void:
	if fleet_moons == null:
		hud.flash("w: no fleet feed, no queue")
		return
	queue_panel.toggle()
	if queue_panel.visible:
		panels.opened("queue")
		hud.flash("w: queue (↑↓ move, enter card, p s r filter, o sort, esc closes)")


## The list's keys: `l` opens or closes it; while it shows, its navigation keys (and Esc)
## go to it. True when the key was taken.
func _list_key(keycode: int) -> bool:
	if keycode == KEY_L:
		celestial_list.toggle()
		if celestial_list.visible:
			panels.opened("list")
			hud.flash("l: list open (type to filter, enter selects, esc closes)")
		return true
	if not celestial_list.visible:
		return false
	return celestial_list.key(keycode)


## A row chosen in the list: the camera locks on that body and it is the highlighted one (a moon
## also becomes the control server's node).
func _on_celestial_selected(kind: String, id: String, name: String) -> void:
	if kind == "moon":
		if not focus.is_on("moon", id):
			_on_host_selected(id)
	elif kind == "ship":
		_pick_ship(id)
	else:
		if focus.kind == "moon" and fleet_moons:
			selected_host = fleet_moons.select("")
		focus.fall_back(kind, id)
	hud.flash("following %s %s" % [kind, name])


## The controls panel's keys: `c` shows or hides it; while it shows, the desk's keys (`a`, the
## controls' own), the page keys (PageUp/PageDown, Home/End scroll it), the output pane's
## (`[` and `]` page it), the job tiles' (Up/Down, Tab, Enter) and `y` (copies the shown card's id)
## go to it. True when the key was taken.
func _control_key(keycode: int) -> bool:
	var key := Controls.key_name(keycode)
	if key == Controls.KEY_PANEL:
		if view_only:
			return false
		controls_panel.toggle()
		return true
	if not controls_panel.visible:
		return false
	if controls_panel.scroll_key(keycode) or controls_panel.output_key(keycode) or controls_panel.job_key(keycode):
		return true
	if key == "Y":
		var what := controls_panel.copy_shown()
		hud.flash("copied %s" % what if what else "nothing to copy")
		return true
	return controls_panel.key_press(key, ApiSource.now())


## A click on a moon (or on the host's tile in the fleet band) selects its host and follows it (and
## names it to the control server); a second click on the same one clears both.
func _on_host_selected(name: String) -> void:
	var on := focus.toggle("moon", name)
	selected_host = fleet_moons.select(name if on else "")
	if on and control_poll:
		controls_panel.send(controls_panel.desk.select_node(name))


func _release_focus() -> void:
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	focus.release()


## A click on the view: the body under the pointer (the server, a worker, a cache, an evaluation or
## one of its builds) becomes the focus; the same body again releases it. Moons are the overlay's.
func _click(point: Vector2) -> void:
	if dispatch_overlay.hit(point):
		_open_dispatch()
		return
	var row := _row_under(point)
	if not row.is_empty():
		_click_body(str(row["kind"]), str(row["id"]))
		return
	var plated := type_plates.body_at(point)
	if plated.get("kind", "") in ["worker", "moon"]:
		# a body's plate stands for the body: a click on it picks the body
		_click_body(plated["kind"], plated["id"])
		return
	var spot := Focus.nearest(_spots(), point)
	if spot.is_empty():
		return
	_click_body(spot["kind"], spot["id"])


## A click on a body (its glyph, or its row's label in the tree): a ship is picked (see
## _pick_ship); a slurm node is selected as from the band; a lit guest's row stands for its exec
## job; anything else is followed, or let go when it was followed already.
func _click_body(kind: String, id: String) -> void:
	if kind == "vm":
		var vm = world.vms.get(id)
		if vm == null or not vm.lit or vm.job_id == "":
			return
		kind = "exec"
		id = vm.job_id
	if kind == "ship":
		_pick_ship(id)
		return
	if kind == "moon":
		_on_host_selected(id)
		return
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	focus.toggle(kind, id)


## The tree row under a point while the tree shows (its glyph or its label), {} otherwise: the
## label counts as the body in the tree, for a click as for a hover.
func _row_under(point: Vector2) -> Dictionary:
	if TreeLayout.blend < 0.5 or not tree_overlay.visible or moon_overlay.shielded(point):
		return {}
	return tree_overlay.row_at(point)


## A click on a ship (or Enter on its row): the entry is picked on the server with its queue, as a
## click on the lane tile does, and the camera follows the pull request's evaluation when the view
## has it, else the ship itself.
func _pick_ship(id: String) -> void:
	var found := queue_bodies.ship_of(id)
	if found.is_empty():
		return
	var ship: QueueBodies.Ship = found["ship"]
	var body: QueueBodies.Body = found["body"]
	if control_poll:
		controls_panel.send(controls_panel.desk.pick_entry(body.id, body.label, ship.entry))
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	if ship.evaluation and world.evaluations.has(ship.evaluation):
		focus.fall_back("evaluation", ship.evaluation)
	else:
		focus.fall_back("ship", id)


## The ships under the pointer: the spots of the ships alone (the hover box's hit test).
func _ship_spots() -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	var radius := _radius_of("ship", "")
	for found in queue_bodies.ships() if TreeLayout.blend > 0.0 else []:
		_spot(spots, "ship", found["id"], TreeLayout.at("ship", found["id"], found["ship"].at), radius)
	return spots


## A ship under the pointer gets a hover box with its entry's facts after HoverBox.DWELL, beside
## it (a click on the box copies them); the box alone, never the highlight: a hover changes nothing
## an action key acts on. The box stays put once shown, and stays while it keeps for the pointer
## (on the box, crossing to it, or its grace, HoverBox.keeps); it goes once the pointer has left
## the ship and the box.
func _track_ship_hover() -> void:
	_ship_hover_tick += 1
	if _ship_hover_tick % SHIP_HOVER_EVERY != 0:
		return
	var mouse := get_viewport().get_mouse_position()
	var now := ApiSource.now()
	if ship_box.keeps(mouse, now):
		return
	var spot := {} if moon_overlay.shielded(mouse) else Focus.nearest(_ship_spots(), mouse)
	var row := _row_under(mouse)
	if not row.is_empty() and str(row["kind"]) == "ship":
		var slot: Vector2 = row["slot"]
		var left: float = slot.x - float(row["radius"])
		spot = {"kind": "ship", "id": str(row["id"]), "center": slot, "radius": float(row["radius"]), "avoid": Rect2(left, slot.y - tree_overlay.pitch / 2.0, float(row["right"]) - left, tree_overlay.pitch)}
	var key: String = spot["id"] if not spot.is_empty() else ""
	if key != _ship_hover_key:
		_ship_hover_key = key
		_ship_hover_since = now
		ship_box.hide_box()
		return
	if key == "" or ship_box.visible or now - _ship_hover_since < HoverBox.DWELL:
		return
	var found := queue_bodies.ship_of(key)
	if found.is_empty():
		return
	var around := Rect2(spot["center"] - Vector2.ONE * spot["radius"], Vector2.ONE * spot["radius"] * 2.0)
	ship_box.show_lines(QueueFacts.tip_of(found["ship"].entry, found["body"].count), around, spot.get("avoid", around), get_viewport().get_visible_rect(), now)


func _spots(with_builds: bool = true) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	_spot(spots, "sun", "", World.server_position(), _radius_of("sun", ""))
	for worker in world.workers.values():
		_spot(spots, "worker", worker.id, worker.position, _radius_of("worker", worker.id))
	var exec_radius := _radius_of("exec", "")
	for moon in world.vms.values():
		if moon.lit and moon.job_id:
			_spot(spots, "exec", moon.job_id, moon.position, exec_radius, "vm", moon.id)
	var cache_radius := _radius_of("cache", "")
	for cache in world.caches.values():
		_spot(spots, "cache", cache.id, cache.position, cache_radius)
	var beacon_radius := _radius_of("beacon", "")
	for beacon in world.substituters.ordered():
		_spot(spots, "beacon", beacon.id, beacon.position, beacon_radius)
	var queue_radius := _radius_of("queue", "")
	var gate_size := WorldView.gate_size(queue_radius, TreeLayout.blend)
	# the gates and their ships are bodies of the tree only (in the solar system a queue is its
	# pull requests' tags and the wormhole)
	for body in queue_bodies.ordered() if TreeLayout.blend > 0.0 else []:
		var index := spots.size()
		_spot(spots, "queue", body.id, body.position, queue_radius)
		if spots.size() > index:
			# the whole gate is the target: its pylons, portal and labels, not the hub's disc alone
			var box := _box_of(WarpGate.extent_points(body.position, gate_size))
			if box.has_area():
				spots[index]["box"] = box
	for found in queue_bodies.ships() if TreeLayout.blend > 0.0 else []:
		_spot(spots, "ship", found["id"], TreeLayout.at("ship", found["id"], found["ship"].at), _radius_of("ship", ""))
	var evaluation_radius := _radius_of("evaluation", "")
	var build_radius := _radius_of("build", "")
	for evaluation in world.evaluations.values():
		_spot(spots, "evaluation", evaluation.id, evaluation.position, evaluation_radius)
		if not with_builds:
			continue
		for build in evaluation.builds.values():
			_spot(spots, "build", "%s/%s" % [evaluation.id, build.id], build.position, build_radius)
	return spots


## The screen box around world `points` (a body that is more than a disc), PICK_MARGIN wider; an
## empty box when any point is behind the eye.
func _box_of(points: PackedVector3Array) -> Rect2:
	var box := Rect2()
	for index in points.size():
		var at: Vector3 = points[index] + _shift()
		if rig.is_position_behind(at):
			return Rect2()
		var on_screen := rig.unproject_position(at)
		box = Rect2(on_screen, Vector2.ZERO) if index == 0 else box.expand(on_screen)
	return box.grow(PICK_MARGIN)


## A body the tree has no row for (faded out with the tree) is not on screen: no hover, no click.
## The tree knows a body by its own row (an exec job by its guest's) when given.
func _spot(spots: Array[Dictionary], kind: String, id: String, p_at: Vector3, radius: float, tree_kind: String = "", tree_id: String = "") -> void:
	var at := p_at + _shift()
	if rig.is_position_behind(at) or TreeLayout.alpha(tree_kind if tree_kind else kind, tree_id if tree_kind else id) <= 0.0:
		return
	var center := rig.unproject_position(at)
	var edge := rig.unproject_position(at + rig.global_basis.x * radius)
	spots.append({"kind": kind, "id": id, "center": center, "radius": maxf(center.distance_to(edge), 3.0)})


## Where the followed body is now; a body that left the world hands the lock to its parent or the
## central body (never empty space), and this frame keeps the last place it was seen.
func _focused_position() -> Vector3:
	if focus.kind == "":
		return Vector3.ZERO
	var at: Variant = _position_of(focus.kind, focus.id)
	if at != null:
		return at
	_fall_back()
	return focus.anchor


## Where a body is in the world now; null when it is not there.
func _position_of(kind: String, id: String) -> Variant:
	match kind:
		"sun":
			return World.server_position()
		"worker":
			if world.workers.has(id):
				return world.workers[id].position
		"exec":
			var guest := VmMoons.moon_of(world, id)
			if guest:
				return guest.position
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
		"moon":
			if fleet_moons and fleet_moons.moons.has(id):
				return fleet_moons.moons[id].position
		"federation":
			if system.federation_show.spots.has(id) and system.federation_show.spots[id].placed:
				return system.federation_show.spots[id].position
		"beacon":
			if world.substituters.entries.has(id):
				return world.substituters.entries[id].position
		"queue":
			if queue_bodies.has(id):
				return queue_bodies.position_of(id)
		"ship":
			var at: Variant = queue_bodies.ship_at(id)
			if at != null:
				return TreeLayout.at("ship", id, at)
	return null


## The followed body is gone: follow its parent (a build's evaluation) when that is still here,
## else the central body, easing over from where the body was.
func _fall_back() -> void:
	if focus.kind == "moon" and fleet_moons:
		selected_host = fleet_moons.select("")
	var parent := Focus.parent_of(focus.kind, focus.id)
	if parent[0] == "evaluation" and not world.evaluations.has(parent[1]):
		parent = Focus.parent_of("", "")
	focus.fall_back(parent[0], parent[1])


## The console starts (the startup screen goes): when the system it stands on turned out to be
## down and another answered, it starts on the first that answered, so a link that is down never
## hides the systems that are up. The operator's own switch (`,` `.`) is left alone after that.
func _start_on_a_live_system() -> void:
	if not is_instance_valid(startup) or systems.size() < 2 or not startup.dark(system):
		return
	for index in systems.size():
		if startup.lit(systems[index]):
			_go_to_system(index, 1)
			return


## The telemetry readout shows how long the API polls have failed; a long outage drops the event
## stream so it reconnects as soon as the link is back, and the fleet band shows its own outage.
## Each system's links are watched together (LinkWatch): when one answers again, the others
## still out try at once, and a fleet feed that stopped answering dims its moons until it is back.
func _watch_link() -> void:
	for star in systems:
		if star.metrics:
			star.transmission.reconnecting = Transmission.outage(star.metrics.failing_for(), star.metrics.arriving())
			star.transmission.round_trip = star.metrics.round_trip()
			if star.transmission.reconnecting >= STREAM_RESET_AFTER and not star.stream_reset:
				star.stream_reset = true
				star.stream.reset()
			elif star.transmission.reconnecting == 0.0:
				star.stream_reset = false
		star.retry_links()
		if star.fleet_poll and star.fleet_moons and not paused:
			for line in star.fleet_health.observe_link(star.fleet_poll.failing_for(), star.fleet_poll.failure(), Time.get_unix_time_from_system()):
				star.world.note(line["text"], line["tone"])
			star.fleet_moons.dim = star.fleet_health.dim()
			star.fleet.unreachable_s = star.fleet_poll.failing_for() if star.fleet_health.out else 0.0
	var tones := _system_tones()
	if tones != _tones_shown:
		_tones_shown = tones
		hud.set_systems(_system_titles(), current, tones)
	if fleet_panel:
		fleet_panel.show_outage(fleet_poll.failing_for() if fleet_poll and system.feed.shown() else 0.0)


func _fail(message: String) -> void:
	printerr(message)
	set_process(false)
	get_tree().quit(2)


## A server refused a token: the sole system quits the console (as it always did); one of
## several goes dark with the refusal under its sun, the others go on.
func _token_refused(message: String, star: StarSystem) -> void:
	if systems.size() == 1 and (settings == null or settings.refusal_ends()):
		_fail(message)
		return
	printerr(message)
	star.refused = message
	hud.set_systems(_system_titles(), current, _system_tones())


func _listen_effect_source(source: ApiSource, star: StarSystem) -> void:
	source.effects_ready.connect(_on_effects.bind(star))
	star.add_child(source)


func _on_connection_changed(connected: bool, star: StarSystem) -> void:
	star.transmission.connected = connected
	hud.set_systems(_system_titles(), current, _system_tones())
	if connected:
		_reload_worker_and_evaluation_state(star)


func _reload_worker_and_evaluation_state(star: StarSystem) -> void:
	star.world.stream_opened()
	star.metrics.poll()
	star.directory.request_active_evaluations()


func _on_event(event: Dictionary, star: StarSystem) -> void:
	if paused:
		return
	if star.hide_private_names:
		event = EventParser.copy_without_name_fields(event)
	_on_effects(EventParser.parse(event), star)
	if star.directory:
		star.directory.observe(event)
		if event.get("event") == "stream.lagged":
			_reload_worker_and_evaluation_state(star)


func _on_effects(effects_: Array, star: StarSystem) -> void:
	if paused:
		return
	for effect in effects_:
		star.world.apply(effect)
		if effect is Effects.WorkerMessage:
			star.transmission.receive(effect.size)

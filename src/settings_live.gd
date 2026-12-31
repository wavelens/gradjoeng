# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SettingsLive
extends Node
## The settings on the running console. It reads the command line and the settings file at the
## start (boot: the console is then built from the options of both, as it always was from the
## command line alone), owns the settings panel and its gear, and puts every change of an option
## on the console at once, without a restart: one `apply_<name>` function per option
## (OptionTable's `apply`), which is also what a new option needs to be live.
##
## The sources (the clusters, the built-in scene, a replay) are star systems: a change of them
## is a new plan (SettingsDesk.plan), and only the systems whose own options changed are taken
## down and opened again; the others, their connections and their bodies stay as they are. A
## cluster's change waits SYNC_AFTER seconds for the next one, so a stepper held down opens the
## connection once.

const SYNC_AFTER := 0.4
const ID := &"settings_source"
const MARK := &"settings_mark"

var main: Node3D
var desk: SettingsDesk
var panel: SettingsPanel
var gear: SettingsGear
## `--print-settings` was asked for and answered: the console is to quit.
var printed := false
var sky := SkyLook.new()
var _sync_at := -1.0
var _parked_banner: Control
var _before_fullscreen := ""


func _init(p_main: Node3D = null) -> void:
	main = p_main
	name = "SettingsLive"


## The options the console starts with: the command line's over the file's. A command line the
## parser refuses is refused as before; one that names no source is none with settings (the
## console starts empty and opens the panel).
func boot(arguments: PackedStringArray, default_path: String) -> Cli:
	desk = SettingsDesk.start(arguments, default_path)
	var typed := Cli.parse(desk.given["arguments"])
	if typed.error != "" and typed.error != SettingsDesk.NO_SOURCE:
		return typed
	if desk.given["print"]:
		for line in desk.lines():
			print(line)
		printed = true
		typed.error = ""
		return typed
	for note in desk.notes:
		print(note)
	var options := Cli.parse(desk.arguments())
	if options.error != "" and options.error != SettingsDesk.NO_SOURCE:
		print("the settings file is left out: %s" % options.error)
		desk.saved_options = {}
		desk.saved_clusters = []
		desk._lay()
		options = Cli.parse(desk.arguments())
	if options.error == SettingsDesk.NO_SOURCE:
		options.error = ""
	return options


## After the console is built: its systems are the plan's, the panel and the gear go on the
## head-up display, and a console with nothing to show opens the panel on the clusters.
func attach() -> void:
	var wanted := desk.plan()
	for index in mini(wanted.size(), main.systems.size()):
		_tag(main.systems[index], wanted[index])
	sky = _sky()
	desk.changed.connect(_on_changed)
	desk.clusters_changed.connect(apply_sources)
	panel = SettingsPanel.new(desk, self)
	gear = SettingsGear.new()
	gear.pressed.connect(toggle)
	main.hud.add_child(panel)
	main.hud.add_child(gear)
	main.moon_overlay.shields.append(panel)
	main.moon_overlay.shields.append(gear)
	if desk.mode() == SettingsDesk.NONE:
		panel.open("clusters")


## The panel's key and the gear.
func toggle() -> void:
	if panel.visible:
		panel.close()
	else:
		panel.open()


## Esc with the panel open: true when the panel took it.
func escape() -> bool:
	if panel == null or not panel.visible:
		return false
	panel.escape()
	return true


## Whether a refused token ends the console, as it did: only for a console whose one server was
## named on the command line and never changed here. One set up in the panel or from the file
## stays up with the refusal under its sun, so the path can be put right.
func refusal_ends() -> bool:
	return desk.clusters_given() and not desk.touched


func _process(_delta: float) -> void:
	if main == null or desk == null:
		return
	_follow()
	FramePace.apply(main.max_fps, _minimized())
	if gear:
		gear.lit = panel.visible
		gear.unsaved = desk.enabled and desk.dirty()
	if _sync_at >= 0.0 and Time.get_ticks_msec() / 1000.0 >= _sync_at:
		sync_sources()


## What the console changed by its own key (`f`) is what stands; the tree view is
## remembered by its key as it always was, so the file has it too.
func _follow() -> void:
	if main.flat != desk.value("flat"):
		desk.options["flat"] = main.flat
		if desk.enabled:
			desk.saved_options["flat"] = main.flat
	if main.music:
		# and so is what the music's button and keys changed (Music remembers it itself)
		for pair in [[MusicMemory.PLAYING, main.music.playing], [MusicMemory.VOLUME, main.music.volume_db]]:
			if desk.value(pair[0]) != pair[1]:
				desk.options[pair[0]] = pair[1]
				if desk.enabled:
					desk.saved_options[pair[0]] = pair[1]


func _on_changed(key: String) -> void:
	apply(key)


## Puts one option's value on the console: its row's apply function.
func apply(key: String) -> void:
	var entry := OptionTable.row(key)
	if not entry.is_empty():
		call("apply_" + entry["apply"])


func _sky() -> SkyLook:
	var look := SkyLook.new()
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		if entry["apply"] == "sky" and desk.value(entry["key"]) != entry["default"]:
			look.put(entry["flag"].trim_prefix("--sky").trim_prefix("-"), OptionTable.word(entry, desk.value(entry["key"])))
	return look


func apply_sky() -> void:
	sky = _sky()
	for star in main.systems:
		star.view.set_sky(sky)


## The face changes under every text: the controls and the labels in space that hold the old
## fonts take the new ones, and everything drawn is drawn again.
func apply_font() -> void:
	var width: String = desk.value("font_width")
	var directory: String = desk.value("font_dir")
	if Fonts.width == width and Fonts.directory == directory:
		return
	var old: Array[Font] = [Fonts.regular(), Fonts.bold(), Fonts.title()]
	Fonts.width = width
	Fonts.directory = directory
	Fonts.reset()
	var new: Array[Font] = [Fonts.regular(), Fonts.bold(), Fonts.title()]
	if main.is_inside_tree():
		_swap_fonts(main, old, new)


func _swap_fonts(node: Node, old: Array[Font], new: Array[Font]) -> void:
	if node is Control and node.has_theme_font_override("font"):
		var at := old.find(node.get_theme_font("font"))
		if at >= 0:
			node.add_theme_font_override("font", new[at])
			node.update_minimum_size()
	elif node is Label3D:
		var at := old.find(node.font)
		if at >= 0:
			node.font = new[at]
	if node is CanvasItem:
		node.queue_redraw()
	for child in node.get_children():
		_swap_fonts(child, old, new)


## The screen's own movement (`--screen-fx`, none with `--calm`), and with it the comets.
func apply_screen_fx() -> void:
	var fx: float = 0.0 if desk.value("calm") else desk.value("screen_fx")
	main.screen_fx = fx
	Calm.on = fx <= 0.0
	for star in main.systems:
		star.transmission.screen_fx = fx
	if main.type_plates:
		main.type_plates.fx = fx
	if main.dispatch_overlay:
		main.dispatch_overlay.fx = fx
	apply_comets()


func _comets() -> float:
	var comets: float = desk.value("comets")
	return 1.0 if desk.value("calm") and comets == Cli.COMETS else comets


func apply_comets() -> void:
	for star in main.systems:
		star.world.comets = _comets()


func apply_solver_dial() -> void:
	for star in main.systems:
		star.view.dial_facing = desk.value("solver_dial") == "facing"


## The tree view, as its key sets it; the file keeps it on a save, not here.
func apply_flat() -> void:
	if main.flat != desk.value("flat"):
		main._set_flat(desk.value("flat"), false)


func apply_operator() -> void:
	main.operator = desk.value("operator")


## The most frames a second (`--max-fps`, FramePace): at once.
func apply_max_fps() -> void:
	main.max_fps = desk.value("max_fps")
	FramePace.apply(main.max_fps, _minimized())


func _minimized() -> bool:
	return main.is_inside_tree() and main.get_window().mode == Window.MODE_MINIMIZED


## How long the startup screen waits for a first answer (`--startup-wait`): for the screen that
## is still up, and kept for the next start.
func apply_startup_wait() -> void:
	if is_instance_valid(main.startup):
		main.startup.wait = desk.value("startup_wait")


## `--view-only`: the control servers are let go (and asked again when it is turned off), and
## the controls panel is offered or not.
func apply_view_only() -> void:
	var only: bool = desk.value("view_only")
	main.view_only = only
	if main.controls_panel:
		if only and main.controls_panel.visible:
			main.controls_panel.toggle()
		main.controls_panel.offered = not only
	for star in main.systems:
		if only and star.control_poll:
			star.control_poll.queue_free()
			star.control_poll = null
			star.controls = Controls.new()
			star.control_state = {}
		elif not only and star.control_poll == null and star.options.control_url != "" and star.is_inside_tree():
			main._open_control(star.options, star)
	if main.controls_panel and main.is_inside_tree():
		main._apply_system_ui()


## The window's mode (windowed, maximized, fullscreen) and, windowed, its size.
func apply_window() -> void:
	if not main.is_inside_tree():
		return
	var window := main.get_window()
	var mode: int = Cli.WINDOWS[desk.value("window_mode")]
	if window.mode != mode:
		window.mode = mode
	var wanted := str(desk.value("size"))
	var size := Vector2i(wanted.get_slice("x", 0).to_int(), wanted.get_slice("x", 1).to_int())
	if mode == Window.MODE_WINDOWED and size.x > 0 and size.y > 0 and window.size != size:
		window.size = size


## F11: into fullscreen, and out of it to the mode the window had before; a console that started
## in fullscreen goes back to the mode the settings file keeps (maximized without one).
func toggle_fullscreen() -> void:
	var now: String = desk.value("window_mode")
	if now != "fullscreen":
		_before_fullscreen = now
		desk.put("window_mode", "fullscreen")
		return
	var back := _before_fullscreen
	if back == "":
		back = str(desk.saved_options.get("window_mode", OptionTable.row("window_mode")["default"]))
	desk.put("window_mode", back if back != "fullscreen" else str(OptionTable.row("window_mode")["default"]))


## The music: its directory (another one starts from its first track), whether it plays, how loud.
func apply_music() -> void:
	var music: Music = main.music
	if music == null:
		return
	if music.directory != desk.value("music_dir"):
		music.set_music_dir(desk.value("music_dir"))
	music.set_playing(desk.value(MusicMemory.PLAYING))
	music.set_volume(desk.value(MusicMemory.VOLUME))


## `--splash` is a start of its own (the startup screen alone, nothing built): it is not in the
## panel and nothing of it changes while the console runs.
func apply_splash() -> void:
	pass


## The banner is built when it is first wanted and set aside (not freed) when it is not.
func apply_banner() -> void:
	var hud: Hud = main.hud
	if hud == null or not hud.is_inside_tree():
		return
	var contact := Hud.contact_line(str(desk.value("banner_dect")))
	if not desk.value("banner"):
		if hud._banner:
			_parked_banner = hud._banner
			_parked_banner.visible = false
			hud._banner = null
		return
	if hud._banner == null and _parked_banner:
		hud._banner = _parked_banner
		_parked_banner = null
	if hud._banner == null:
		hud._banner = VBoxContainer.new()
		hud._contact = contact
		hud._build_banner()
	elif hud._contact != contact:
		hud._contact = contact
		for label in hud._banner.find_children("*", "Label", true, false):
			if label.text.begins_with(Hud.MATRIX):
				label.text = contact


## A source changed: the plan is made again once the changes stop coming.
func apply_sources() -> void:
	_sync_at = Time.get_ticks_msec() / 1000.0 + SYNC_AFTER


func _tag(star: StarSystem, spec: Dictionary) -> void:
	star.set_meta(ID, spec["id"])
	star.set_meta(MARK, spec["mark"])


## The star system of a cluster (null while it has none: blank, faulty, or not shown).
func star_of(cluster: Dictionary) -> StarSystem:
	for star in main.systems:
		if star.get_meta(ID, "") == "cluster %d" % cluster["id"]:
			return star
	return null


## How a cluster stands, for its lamp: blank, fault, waiting (another source is shown, or its
## connections are about to open), refused, down, up, or feeds for the one that gives a replay its feeds.
func state_of(cluster: Dictionary) -> String:
	if SettingsDesk.is_blank(cluster):
		return "blank"
	if desk.cluster_fault(cluster) != "":
		return "fault"
	if desk.is_replay_feeds(cluster):
		return "feeds"
	var star := star_of(cluster)
	if star == null or star.get_meta(MARK, "") != desk._mark(cluster):
		return "waiting"
	if star.refused != "":
		return "refused"
	return "down" if star.down() else "up"


## The scene's systems become the plan's. A system whose source is as it was stays; one whose
## source changed or left is taken down with its connections; a new one is built and wired as
## at the start. The systems keep the plan's order, the console stays on the system it was on
## when that is still there, and the scene's one environment moves to a system that stays.
func sync_sources() -> void:
	_sync_at = -1.0
	var wanted := desk.plan()
	var old: Array[StarSystem] = main.systems.duplicate()
	var by_id := {}
	for star in old:
		by_id[star.get_meta(ID, "")] = star
	var next: Array[StarSystem] = []
	var fresh := {}
	for index in wanted.size():
		var spec := wanted[index]
		var star: StarSystem = by_id.get(spec["id"])
		if star == null or star.get_meta(MARK, "") != spec["mark"]:
			var parsed := Cli.parse(spec["arguments"])
			star = StarSystem.new(index, parsed.pairs[0])
			star.view.with_environment = false
			_tag(star, spec)
			fresh[star] = parsed
		next.append(star)
	if fresh.is_empty() and next == old:
		return
	var was: StarSystem = old[main.current] if main.current < old.size() else null
	if was != null and not next.has(was):
		_let_go(was)
	for star: StarSystem in fresh:
		main.galaxy.add_child(star)
		_dress(star)
	main.systems.assign(next)
	main.current = maxi(next.find(was), 0) if next.has(was) else clampi(main.current, 0, next.size() - 1)
	for star in old:
		if star.view.with_environment and not next.has(star):
			next[0].view.adopt_environment(star.view)
	if not next.any(func(star: StarSystem) -> bool: return star.view.with_environment) and next[0].is_inside_tree():
		push_warning("settings: the scene has no environment")
	for star in old:
		if not next.has(star):
			main.galaxy.remove_child(star)
			if main.is_inside_tree():
				star.queue_free()
			else:
				star.free()
	for index in next.size():
		var star := next[index]
		star.index = index
		star.name = "System%d_%d" % [index, star.get_instance_id()]
		star.position = StarSystem.offset_of(index)
		star.set_project(star.project)
		star.view.set_lens(index == main.current)
	for star: StarSystem in fresh:
		_wire(star, fresh[star])
	main.flight.start(main.galaxy.position, -StarSystem.offset_of(main.current), 0.0)
	main.galaxy.position = main.flight.at()
	main._fit_key = []
	if main.controls_panel:
		main._apply_visibility()
		main._apply_system_ui()


## The console lets go of a system that leaves: its log, a pending arm, its pick.
func _let_go(star: StarSystem) -> void:
	star.log_tail.stop()
	star.log_stream.stop()
	if main.controls_panel and main.controls_panel.desk.pending:
		main.controls_panel.desk.cancel(ApiSource.now())
	if star.fleet_moons:
		star.fleet_moons.select("")
	main.selected_host = ""
	main.focus.release()
	main._cost_system = null
	main._highlight_key = ""


## A new system wears the console's look as the others do.
func _dress(star: StarSystem) -> void:
	star.transmission.screen_fx = main.screen_fx
	star.view.dial_facing = desk.value("solver_dial") == "facing"
	star.world.comets = _comets()
	star.view.set_sky(sky)
	star.view.set_flat(main.flat)
	star.transmission.paused = main.paused


## A new system's sources, as the console wires them at its start.
func _wire(star: StarSystem, options: Cli) -> void:
	var pair := options.pairs[0]
	star.log_tail.token = pair.token
	star.log_tail.updated.connect(main._on_log.bind(star))
	star.log_stream.base = pair.url
	star.log_stream.token = pair.token
	star.log_stream.updated.connect(main._on_log_stream.bind(star))
	if pair.events_url:
		main._open_events(pair, star)
	if pair.fleet_url:
		main._open_fleet(pair, star)
	if pair.control_url and not main.view_only:
		main._open_control(pair, star)
	if pair.url:
		main._open_url(pair, star)
	elif options.file:
		main._open_file(options, star)
	elif options.demo:
		main._open_demo(options, star)

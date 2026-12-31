# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Cli
extends RefCounted

const USAGE := "usage: gradjoeng (--file FILE | --url URL | --demo [federation] [--demo-seed N] [--demo-speed SPEED] | --splash [TEXT]) [--token-file FILE | --token TOKEN] [--hide-private-names] [--dispatch-key-file FILE] [--operator NAME] [--screen-fx 0..1 | --calm] [--solver-dial plane|facing] [--font-width narrow|regular] [--font-dir DIR] [--music-dir DIR] [--comets N] [--max-fps N] [--sky classic|indigo|violet|teal|ember|amber|emerald|silver|plain] [--sky-color RRGGBB] [--sky-accent RRGGBB] [--sky-hue -1..1] [--sky-nebula 0..2] [--sky-band 0..2] [--sky-stars 0..2] [--sky-star-light 0..2] [--sky-twinkle 0..1] [--view-only] [--poll SECONDS] [--startup-wait SECONDS] [--fleet-url URL] [--fleet-poll SECONDS] [--control-url URL] [--control-poll SECONDS] [--events-url URL] [--url URL [--token-file FILE | --token TOKEN] [...]]... [--speed SPEED] [--size WIDTHxHEIGHT] [--banner DECT] [--window windowed|maximized|fullscreen | --fullscreen] [--flat|--tree] [--no-saved-settings] [--print-settings] [--settings-file FILE]"
## The feeds a bridge serves beside the Gradient API, under the one `--url`, unless given on their own.
const FLEET_PATH := "/fleet"
const CONTROL_PATH := "/control"
const EVENTS_PATH := "/events"
const LOCAL_HOSTS := ["localhost", "127.0.0.1", "[::1]"]

var file := ""
var url := ""
var token := ""
var token_file := ""
var hide_private_names := false
var speed := 1.0
var poll := 5.0
var size := Vector2i(1280, 800)
var fullscreen := false
## `--window`: how the window stands, one of WINDOWS ("" when not given: maximized, the
## project's own setting); `--fullscreen` is `--window fullscreen`.
const WINDOWS := {"windowed": Window.MODE_WINDOWED, "maximized": Window.MODE_MAXIMIZED, "fullscreen": Window.MODE_FULLSCREEN}
var window := ""
## `--splash [TEXT]`: only the startup screen, with one short line under the logo when given; no source, no server asked.
var splash := false
var splash_note := ""
var banner := false
var dect := ""
var fleet_url := ""
var fleet_poll := 5.0
var control_url := ""
var control_poll := 5.0
var events_url := ""
var flat := false
## How much the screen moves by itself (the lens's tears, wobble and grain, the camera's shake): 0 a still screen, 1 the strongest.
var screen_fx := Transmission.SCREEN_FX
## `--solver-dial`: the rest plane of the node planner's three hexagons is the orbits' plane (`plane`) or faces the viewer (`facing`).
var solver_dial := "plane"
## `--font-width`: the width of the console's text, `narrow` (the default) or `regular`.
var font_width := "narrow"
## `--font-dir`: the operator's own directory of font files (see Fonts.OWN_FACES).
var font_dir := ""
## `--music-dir`: the operator's own directory of audio files, played behind the console (Music).
var music_dir := ""
## How many comets a flow sends (`--comets`, World.comets): COMETS unless given, and 1 (one
## comet per message, the short trail) with `--calm`.
const COMETS := 4.0
const COMETS_MOST := 16.0
var comets := COMETS
## `--max-fps`: the most frames a second the console draws (FramePace), 0 for no cap.
var max_fps := FramePace.DEFAULT
var _comets_given := false
## The sky's look (`--sky` and the `--sky-*` flags, SkyLook): the flags as typed, in order, for
## the console to lay over the settings file's, and the look they give by themselves. A sky flag
## never stops the launch: a value that cannot be taken is named in `sky.notes` and left out.
var sky_given: Array = []
var sky := SkyLook.new()
## Nothing of a control server: none is asked, and the controls panel is not offered.
var view_only := false
## `--startup-wait`: seconds the startup screen waits for a first answer of any feed before the
## console starts without one (0 starts at once); a feed that is down joins when it answers.
var startup_wait := Startup.WAIT
## `--operator`: who sits at this console, sent as `by` with a request for the server's machine
## and its cancellation (Cli.clean_operator: plain letters, digits, . _ @ - and single spaces,
## at most OPERATOR_MOST characters); "" sends none.
const OPERATOR_MOST := 40
var operator := ""
## The built-in scene instead of a server or a replay (DemoFeed): its seed and its speed.
var demo := false
var demo_seed := 0
## `--demo federation`: the scene's hosts each run an instance of their own (DemoFederation).
var demo_federation := false
var demo_speed := 1.0
var error := ""
## Options of earlier versions that are accepted and do nothing (each named once at start).
var ignored: Array[String] = []
## The connections, in the order typed: each `--url` starts one, and the token, feed and poll
## flags after it belong to it (those before the first `--url`, or with `--file`, to the first).
## The fields above mirror the first connection, so one connection reads as it always did.
var pairs: Array[Connection] = []
## The options gone since, kept as no-ops so a saved command still launches.
const RETIRED := {"--dot-ratio": "every build gets its dot now"}
const URL_FORM := "^https?://[^/?#@]+(/[^?#@]*)?$"
const FEED_FORM := "^https?://[^/?#@]+(/[^#@]*)?$"


## One connection of the console: a Gradient server with its token, and the feeds beside it (the
## fleet feed, the control server, the event stream, derived from the server's URL when not
## given). The first may be a replay instead (no server, feeds allowed).
class Connection:
	var url := ""
	var token := ""
	var token_file := ""
	var hide_private_names := false
	var poll := 5.0
	var fleet_url := ""
	var fleet_poll := 5.0
	var control_url := ""
	var control_poll := 5.0
	var events_url := ""
	## `--dispatch-key-file`: the file with the key the fleet feed wants with a request for the
	## server's machine, and the key read from it at the start. The key goes into one request
	## header (FleetPoll.note_key) and nowhere else: no panel, line or log shows it.
	var dispatch_key_file := ""
	var dispatch_key := ""
	## Whether each feed was given by flag (else derived from the server's URL: a probe, see FeedGate).
	var fleet_given := false
	var control_given := false
	var events_given := false

	func validate() -> String:
		if token and token_file:
			return "--token and --token-file are exclusive"
		if (token or token_file or hide_private_names) and not url:
			return "--token, --token-file and --hide-private-names require --url"
		if url and not RegEx.create_from_string(URL_FORM).search(url):
			return "--url needs http:// or https:// and a host, without user, query and fragment"
		if fleet_url and not RegEx.create_from_string(FEED_FORM).search(fleet_url):
			return "--fleet-url needs http:// or https:// and a host, without user and fragment"
		if control_url and not RegEx.create_from_string(URL_FORM).search(control_url):
			return "--control-url needs http:// or https:// and a host, without user, query and fragment"
		if events_url and not RegEx.create_from_string(URL_FORM).search(events_url):
			return "--events-url needs http:// or https:// and a host, without user, query and fragment"
		if dispatch_key_file and url.is_empty() and fleet_url.is_empty():
			return "--dispatch-key-file needs --url or --fleet-url: the key goes to that connection's fleet feed"
		return ""

	## One port serves everything: with `--url` alone, the fleet feed, the control server and the
	## event feed are that server's `/fleet`, `/control` and `/events` (a flag given on its own wins).
	func derive_feeds() -> void:
		if url.is_empty():
			return
		var base := url.rstrip("/")
		if fleet_url.is_empty():
			fleet_url = base + FLEET_PATH
		if control_url.is_empty():
			control_url = base + CONTROL_PATH
		if events_url.is_empty():
			events_url = base + EVENTS_PATH

	func read_token() -> String:
		token = FileAccess.get_file_as_string(Cli.resolve_file_path(token_file)).strip_edges()
		if token.is_empty():
			return "Cannot read --token-file %s or the file is empty" % token_file
		return "Multiple lines in --token-file %s" % token_file if "\n" in token else ""

	## The key of `--dispatch-key-file`, one line, trimmed. The messages name the file, never
	## what is in it.
	func read_dispatch_key() -> String:
		dispatch_key = FileAccess.get_file_as_string(Cli.resolve_file_path(dispatch_key_file)).strip_edges()
		if dispatch_key.is_empty():
			return "Cannot read --dispatch-key-file %s or the file is empty" % dispatch_key_file
		if "\n" in dispatch_key or "\r" in dispatch_key:
			dispatch_key = ""
			return "Multiple lines in --dispatch-key-file %s" % dispatch_key_file
		return ""

	## Whether the dispatch key would cross the network in the clear: a fleet feed over plain
	## http on a host that is not this machine.
	func is_dispatch_key_sent_unencrypted() -> bool:
		var feed := fleet_url if fleet_url else url
		var host := feed.trim_prefix("http://").get_slice("/", 0)
		if not host.ends_with("]"):
			host = host.left(host.rfind(":")) if ":" in host else host
		return dispatch_key != "" and feed.begins_with("http://") and host not in LOCAL_HOSTS

	func is_token_sent_unencrypted() -> bool:
		var host := url.trim_prefix("http://").get_slice("/", 0)
		if not host.ends_with("]"):
			host = host.left(host.rfind(":")) if ":" in host else host
		return token != "" and url.begins_with("http://") and host not in LOCAL_HOSTS


static func parse(arguments: PackedStringArray) -> Cli:
	var options := Cli.new()
	var pair := Connection.new()
	options.pairs.append(pair)
	var index := 0
	while index < arguments.size() and not options.error:
		var flag := arguments[index]
		index += 1
		if flag == "--fullscreen":
			options.fullscreen = true
			options.window = "fullscreen"
		elif flag == "--flat" or flag == "--tree":
			options.flat = true
		elif flag == "--calm":
			options.screen_fx = 0.0
			if not options._comets_given:
				options.comets = 1.0
		elif flag == "--splash":
			options.splash = true
			if index < arguments.size() and not arguments[index].begins_with("--"):
				options.splash_note = arguments[index]
				index += 1
		elif flag == "--view-only":
			options.view_only = true
		elif flag == "--demo":
			options.demo = true
			if index < arguments.size() and arguments[index] == "federation":
				options.demo_federation = true
				index += 1
		elif flag == "--hide-private-names":
			pair.hide_private_names = true
		elif RETIRED.has(flag.get_slice("=", 0)):
			options.ignored.append(flag.get_slice("=", 0))
			if not flag.contains("=") and index < arguments.size() and not arguments[index].begins_with("--"):
				index += 1
		elif index >= arguments.size() or arguments[index].begins_with("--"):
			options.error = "%s needs a value" % flag.get_slice("=", 0)
		else:
			if flag == "--url" and pair.url:
				pair = Connection.new()
				options.pairs.append(pair)
			options._assign(flag, arguments[index], pair)
			index += 1
	if not options.error:
		options.error = options._validate()
	for connection in options.pairs:
		if options.error:
			break
		connection.derive_feeds()
		if connection.token_file:
			options.error = connection.read_token()
		if connection.dispatch_key_file and not options.error:
			options.error = connection.read_dispatch_key()
	options._mirror()
	return options


## The fields of the first connection, on the options themselves.
func _mirror() -> void:
	var first := pairs[0]
	url = first.url
	token = first.token
	token_file = first.token_file
	hide_private_names = first.hide_private_names
	poll = first.poll
	fleet_url = first.fleet_url
	fleet_poll = first.fleet_poll
	control_url = first.control_url
	control_poll = first.control_poll
	events_url = first.events_url


## A name fit to send as `by` and to stand in a feed's log: plain letters, digits, . _ @ - and
## single spaces, at most OPERATOR_MOST characters; everything else is dropped.
static func clean_operator(name: String) -> String:
	var kept := ""
	for index in mini(name.length(), 512):
		var code := name.unicode_at(index)
		var plain := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
		if plain or code in [46, 95, 64, 45]:
			kept += char(code)
		elif code == 32 or code == 9:
			kept += " "
	while "  " in kept:
		kept = kept.replace("  ", " ")
	return kept.strip_edges().left(OPERATOR_MOST).strip_edges()


## Whether any connection sends its dispatch key over plain http to a host that is not this machine.
func is_dispatch_key_sent_unencrypted() -> bool:
	for connection in pairs:
		if connection.is_dispatch_key_sent_unencrypted():
			return true
	return false


static func resolve_file_path(path: String) -> String:
	return path if path.is_absolute_path() else OS.get_environment("PWD").path_join(path)


## Whether any connection sends its token over plain http to a host that is not this machine.
func is_token_sent_unencrypted() -> bool:
	for connection in pairs:
		if connection.is_token_sent_unencrypted():
			return true
	return false


func _assign(flag: String, value: String, pair: Connection) -> void:
	if flag == "--sky" or flag.begins_with("--sky-"):
		var key := flag.trim_prefix("--sky").trim_prefix("-")
		if key != "" and key != "color" and key != "accent" and not SkyLook.KNOBS.has(key):
			error = "unknown option %s" % flag
			return
		sky_given.append([key, value])
		sky.put(key, value)
		return
	match flag:
		"--file":
			file = value
		"--url":
			pair.url = value
		"--token":
			pair.token = value
		"--token-file":
			pair.token_file = value
		"--dispatch-key-file":
			pair.dispatch_key_file = value
		"--operator":
			operator = Cli.clean_operator(value)
			if operator.is_empty():
				error = "--operator needs a name of plain letters, digits, . _ @ - or spaces"
		"--speed":
			speed = _read_positive_number(flag, value)
		"--demo-seed":
			if not value.is_valid_int():
				error = "--demo-seed needs a whole number"
			demo_seed = value.to_int()
		"--demo-speed":
			demo_speed = _read_positive_number(flag, value)
		"--screen-fx":
			var scale := value.to_float()
			if not value.is_valid_float() or not is_finite(scale) or scale < 0.0 or scale > 1.0:
				error = "--screen-fx needs a number from 0 to 1"
			screen_fx = scale
		"--font-dir":
			font_dir = value
		"--music-dir":
			music_dir = value
		"--font-width":
			if value not in Fonts.WIDTHS:
				error = "--font-width needs narrow or regular"
			else:
				font_width = value
		"--solver-dial":
			if value not in ["plane", "facing"]:
				error = "--solver-dial needs plane or facing"
			else:
				solver_dial = value
		"--comets":
			comets = _read_positive_number(flag, value)
			_comets_given = true
			if comets < 1.0 or comets > COMETS_MOST:
				error = "--comets needs a number from 1 to %d" % int(COMETS_MOST)
		"--max-fps":
			max_fps = value.to_int()
			if not value.is_valid_int() or max_fps < 0 or max_fps > FramePace.MOST:
				error = "--max-fps needs a whole number from 0 (no cap) to %d" % FramePace.MOST
		"--poll":
			pair.poll = _read_positive_number(flag, value)
		"--startup-wait":
			startup_wait = value.to_float()
			if not value.is_valid_float() or not is_finite(startup_wait) or startup_wait < 0.0 or startup_wait > Startup.WAIT_MOST:
				error = "--startup-wait needs a number of seconds from 0 to %d" % int(Startup.WAIT_MOST)
		"--banner":
			banner = true
			dect = value
		"--fleet-url":
			pair.fleet_url = value
			pair.fleet_given = true
		"--fleet-poll":
			pair.fleet_poll = _read_positive_number(flag, value)
		"--control-url":
			pair.control_url = value
			pair.control_given = true
		"--control-poll":
			pair.control_poll = _read_positive_number(flag, value)
		"--events-url":
			pair.events_url = value
			pair.events_given = true
		"--window":
			if not WINDOWS.has(value):
				error = "--window needs windowed, maximized or fullscreen"
			else:
				window = value
				fullscreen = value == "fullscreen"
		"--size":
			size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			if "%dx%d" % [size.x, size.y] != value or size.x < 1 or size.y < 1:
				error = "--size needs WIDTHxHEIGHT, for example 1280x800"
		_:
			error = "unknown option %s" % flag.get_slice("=", 0)


func _read_positive_number(flag: String, value: String) -> float:
	var number := value.to_float()
	if not value.is_valid_float() or not is_finite(number) or number <= 0.0:
		error = "%s needs a number above 0" % flag
	return number


func _validate() -> String:
	if splash:
		return ""
	if demo:
		if file or pairs.size() > 1:
			return "--demo is exclusive with --file and --url"
		var first := pairs[0]
		for given in [first.url, first.token, first.token_file, first.fleet_url, first.control_url, first.events_url, first.dispatch_key_file]:
			if given:
				return "--demo is exclusive with --file and --url: it asks no server, no feed and no control server"
		return "--demo shows every name: --hide-private-names has nothing to hide" if first.hide_private_names else ""
	if file.is_empty() and pairs[0].url.is_empty():
		return "missing --url, --file or --demo"
	if file and pairs[0].url:
		return "--file and --url are exclusive"
	for connection in pairs:
		var problem := connection.validate()
		if problem:
			return problem
	return ""

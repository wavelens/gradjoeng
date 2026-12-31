# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name OptionTable
extends RefCounted
## Every option of the command line, once: its flag, what kind of value it takes, the value
## without it, where it stands in the settings panel and in the settings file, and the name of
## the one function that puts a change of it on the running console (SettingsLive.apply_<apply>).
## The panel, the settings file, the reading of the command line for what was given there and
## the writing of a command line from settings are all driven from these rows, so an option
## added here is in all of them.
##
## A row: `key` (its name in the settings), `flag`, `kind` (BOOL, CHOICE, NUMBER, WHOLE, TEXT,
## FILE, DIRECTORY, COLOR, SECRET), `default`, `scope` (GLOBAL, or CLUSTER for the options that
## repeat with each `--url`), `tab`, `label`, `apply`; for a number `low`, `high`, `step`; for a
## choice `choices`; `section` and `name` when it is kept elsewhere in the file than `[options]`
## under its key; `kept` false for what is never written to the file (a token typed on the
## command line); `break` for a row that starts the panel's next column; `holds_secret` for a path whose file holds a secret (only the path is ever
## kept or shown); `with` for the key that rides on the same flag (`--demo federation`,
## `--banner DECT`, `--splash [TEXT]`); `says` for other flags that are one of a choice's values
## (`--fullscreen` says `--window fullscreen`); `suggest` for a few values offered beside a text.

const BOOL := "bool"
const CHOICE := "choice"
const NUMBER := "number"
const WHOLE := "whole"
const TEXT := "text"
const FILE := "file"
const DIRECTORY := "directory"
const COLOR := "color"
const SECRET := "secret"
const GLOBAL := "global"
const CLUSTER := "cluster"
const OPTIONS := "options"
## The panel's tabs, in order.
const TABS := ["clusters", "look", "console", "source"]
## The flags about the settings themselves: never kept, not in the panel.
const NO_SAVED := "--no-saved-settings"
const PRINT := "--print-settings"
const SETTINGS_FILE := "--settings-file"

static var _rows: Array[Dictionary] = []
static var _by_key := {}
static var _by_flag := {}


static func rows() -> Array[Dictionary]:
	if _rows.is_empty():
		_build()
	return _rows


## The rows of a scope (GLOBAL or CLUSTER), or of a tab.
static func of_scope(scope: String) -> Array[Dictionary]:
	return rows().filter(func(row: Dictionary) -> bool: return row["scope"] == scope)


static func of_tab(tab: String) -> Array[Dictionary]:
	return rows().filter(func(row: Dictionary) -> bool: return row["tab"] == tab and row.get("shown", true))


static func row(key: String) -> Dictionary:
	rows()
	return _by_key.get(key, {})


static func by_flag(flag: String) -> Dictionary:
	rows()
	return _by_flag.get(flag, {})


## The values without any flag: {key: default} of a scope.
static func defaults(scope: String = GLOBAL) -> Dictionary:
	var values := {}
	for entry in of_scope(scope):
		values[entry["key"]] = entry["default"]
	return values


static func _add(key: String, flag: String, kind: String, default: Variant, scope: String, tab: String, label: String, apply: String, more: Dictionary = {}) -> void:
	var entry := {"key": key, "flag": flag, "kind": kind, "default": default, "scope": scope, "tab": tab, "label": label, "apply": apply}
	entry.merge(more)
	_rows.append(entry)
	_by_key[key] = entry
	if flag != "":
		_by_flag[flag] = entry


static func _build() -> void:
	var seconds := {"low": 1.0, "high": 60.0, "step": 1.0}
	_add("url", "--url", TEXT, "", CLUSTER, "clusters", "server", "sources", {"hint": "http(s)://host[:port]"})
	_add("token_file", "--token-file", FILE, "", CLUSTER, "clusters", "token file", "sources", {"holds_secret": true})
	_add("token", "--token", SECRET, "", CLUSTER, "clusters", "token", "sources", {"kept": false, "shown": false})
	_add("fleet_url", "--fleet-url", TEXT, "", CLUSTER, "clusters", "fleet feed", "sources", {"hint": "server/fleet"})
	_add("control_url", "--control-url", TEXT, "", CLUSTER, "clusters", "control", "sources", {"hint": "server/control"})
	_add("events_url", "--events-url", TEXT, "", CLUSTER, "clusters", "events", "sources", {"hint": "server/events"})
	_add("dispatch_key_file", "--dispatch-key-file", FILE, "", CLUSTER, "clusters", "dispatch key", "sources", {"holds_secret": true})
	_add("hide_private_names", "--hide-private-names", BOOL, false, CLUSTER, "clusters", "hide names", "sources")
	_add("poll", "--poll", NUMBER, 5.0, CLUSTER, "clusters", "poll s", "sources", seconds)
	_add("fleet_poll", "--fleet-poll", NUMBER, 5.0, CLUSTER, "clusters", "fleet poll s", "sources", seconds)
	_add("control_poll", "--control-poll", NUMBER, 5.0, CLUSTER, "clusters", "control poll s", "sources", seconds)

	_add("sky", "--sky", CHOICE, SkyLook.DEFAULT, GLOBAL, "look", "sky", "sky", {"choices": Array(SkyLook.names()), "section": "sky", "name": "scheme"})
	_add("sky_color", "--sky-color", COLOR, "", GLOBAL, "look", "sky colour", "sky", {"section": "sky", "name": "color"})
	_add("sky_accent", "--sky-accent", COLOR, "", GLOBAL, "look", "sky accent", "sky", {"section": "sky", "name": "accent"})
	for knob: String in SkyLook.KNOBS:
		var limits: Array = SkyLook.KNOBS[knob]
		var name := knob.replace("-", "_")
		_add("sky_" + name, "--sky-" + knob, NUMBER, limits[2], GLOBAL, "look", knob.replace("-", " "), "sky", {"low": limits[0], "high": limits[1], "step": 0.05, "section": "sky", "name": name})
	_add("font_width", "--font-width", CHOICE, "narrow", GLOBAL, "look", "font width", "font", {"choices": Fonts.WIDTHS, "break": true})
	_add("font_dir", "--font-dir", DIRECTORY, "", GLOBAL, "look", "font dir", "font")
	_add("screen_fx", "--screen-fx", NUMBER, Transmission.SCREEN_FX, GLOBAL, "look", "screen fx", "screen_fx", {"low": 0.0, "high": 1.0, "step": 0.05})
	_add("calm", "--calm", BOOL, false, GLOBAL, "look", "calm", "screen_fx")
	_add("comets", "--comets", NUMBER, Cli.COMETS, GLOBAL, "look", "comets", "comets", {"low": 1.0, "high": Cli.COMETS_MOST, "step": 1.0})
	_add("solver_dial", "--solver-dial", CHOICE, "plane", GLOBAL, "look", "solver dial", "solver_dial", {"choices": ["plane", "facing"]})
	_add("flat", "--flat", BOOL, false, GLOBAL, "look", "tree view", "flat", {"section": "view", "also": ["--tree"]})

	_add("operator", "--operator", TEXT, "", GLOBAL, "console", "operator", "operator")
	_add("view_only", "--view-only", BOOL, false, GLOBAL, "console", "view only", "view_only")
	_add("startup_wait", "--startup-wait", NUMBER, Startup.WAIT, GLOBAL, "console", "startup wait s", "startup_wait", {"low": 0.0, "high": Startup.WAIT_MOST, "step": 0.5})
	_add("window_mode", "--window", CHOICE, "maximized", GLOBAL, "console", "window", "window", {"choices": Cli.WINDOWS.keys(), "says": {"--fullscreen": "fullscreen"}})
	_add("size", "--size", TEXT, "1280x800", GLOBAL, "console", "size", "window", {"suggest": ["1280x800", "1600x900", "1920x1080", "2560x1440"], "form": "^[1-9][0-9]*x[1-9][0-9]*$"})
	_add("max_fps", "--max-fps", WHOLE, FramePace.DEFAULT, GLOBAL, "console", "max fps", "max_fps", {"low": 0.0, "high": float(FramePace.MOST), "step": 10.0})
	_add("banner", "--banner", BOOL, false, GLOBAL, "console", "banner", "banner", {"with": "banner_dect"})
	_add("banner_dect", "", TEXT, "", GLOBAL, "console", "banner dect", "banner")
	_add("music_dir", "--music-dir", DIRECTORY, "", GLOBAL, "console", "music dir", "music")
	_add(MusicMemory.PLAYING, "", BOOL, true, GLOBAL, "console", "music plays", "music")
	_add(MusicMemory.VOLUME, "", NUMBER, Music.VOLUME, GLOBAL, "console", "music dB", "music", {"low": Music.QUIETEST, "high": Music.LOUDEST, "step": Music.STEP})

	_add("splash", "--splash", BOOL, false, GLOBAL, "source", "splash", "splash", {"with": "splash_note", "kept": false, "shown": false})
	_add("splash_note", "", TEXT, "", GLOBAL, "source", "splash line", "splash", {"kept": false, "shown": false})
	_add("demo", "--demo", BOOL, false, GLOBAL, "source", "demo", "sources", {"with": "demo_federation"})
	_add("demo_federation", "", BOOL, false, GLOBAL, "source", "federation", "sources")
	_add("demo_seed", "--demo-seed", WHOLE, 0, GLOBAL, "source", "demo seed", "sources", {"low": 0.0, "high": 9999.0, "step": 1.0})
	_add("demo_speed", "--demo-speed", NUMBER, 1.0, GLOBAL, "source", "demo speed", "sources", {"low": 0.25, "high": 16.0, "step": 0.25})
	_add("file", "--file", FILE, "", GLOBAL, "source", "replay file", "sources")
	_add("speed", "--speed", NUMBER, 1.0, GLOBAL, "source", "replay speed", "sources", {"low": 0.25, "high": 16.0, "step": 0.25})
	for entry in _rows:
		for other: String in entry.get("also", []):
			_by_flag[other] = entry
		for other: String in entry.get("says", {}):
			_by_flag[other] = entry


## A value of a row's kind from text or from a file's value; null when it cannot be one. A
## number is held to the row's range.
static func coerce(entry: Dictionary, value: Variant) -> Variant:
	match entry["kind"]:
		BOOL:
			if value is bool:
				return value
			var word := str(value).to_lower()
			return true if word in ["true", "1", "yes", "on"] else (false if word in ["false", "0", "no", "off"] else null)
		NUMBER, WHOLE:
			var text := str(value)
			if not (value is float or value is int) and not text.is_valid_float():
				return null
			var number := float(value) if (value is float or value is int) else text.to_float()
			if not is_finite(number):
				return null
			if entry.has("low"):
				number = clampf(number, entry["low"], entry["high"])
			return int(round(number)) if entry["kind"] == WHOLE else number
		CHOICE:
			var word := str(value).to_lower()
			if entry["key"] == "sky":
				word = SkyLook.ALIASES.get(word, word)
			return word if word in entry["choices"] else null
		COLOR:
			var text := str(value).strip_edges().trim_prefix("#").to_lower()
			return text if text.is_empty() or (Color.html_is_valid(text) and text.length() in [3, 6]) else null
		_:
			if not (value is String or value is StringName):
				return null
			var text := str(value).strip_edges()
			if entry["key"] == "operator":
				return Cli.clean_operator(text)
			if entry.has("form") and not RegEx.create_from_string(entry["form"]).search(text):
				return null
			return text


## A value as the command line takes it.
static func word(entry: Dictionary, value: Variant) -> String:
	match entry["kind"]:
		WHOLE:
			return str(int(value))
		NUMBER:
			return String.num(float(value), 3)
	return str(value)


## What a command line gives: {options: {key: value} of the global options given, clusters: one
## {key: value} per connection (each `--url` starts one, the flags after it are its own; those
## before the first belong to the first), rest: the arguments this table has no row for, as
## typed (they go to the parser untouched), no_saved, print, settings_file, arguments: the
## command line without the flags about the settings}.
static func scan(arguments: PackedStringArray) -> Dictionary:
	var given := {"options": {}, "clusters": [], "rest": PackedStringArray(), "no_saved": false, "print": false, "settings_file": "", "arguments": PackedStringArray()}
	var cluster := {}
	var index := 0
	while index < arguments.size():
		var flag := arguments[index]
		index += 1
		if flag == NO_SAVED:
			given["no_saved"] = true
			continue
		if flag == PRINT:
			given["print"] = true
			continue
		var next := arguments[index] if index < arguments.size() else "--"
		if flag == SETTINGS_FILE:
			if not next.begins_with("--"):
				given["settings_file"] = next
				index += 1
			continue
		given["arguments"].append(flag)
		var entry := by_flag(flag)
		var said: Variant = entry.get("says", {}).get(flag)
		var takes: bool = not entry.is_empty() and entry["kind"] != BOOL and said == null
		var rides: bool = not entry.is_empty() and entry.has("with") and (next == "federation" or row(entry["with"])["kind"] != BOOL)
		if (takes or rides or entry.is_empty()) and not next.begins_with("--"):
			given["arguments"].append(next)
			index += 1
		else:
			next = ""
			takes = false
			rides = false
		if entry.is_empty():
			given["rest"].append(flag)
			if next != "":
				given["rest"].append(next)
			continue
		var into: Dictionary = given["options"]
		if entry["scope"] == CLUSTER:
			if flag == "--url" and cluster.has("url"):
				given["clusters"].append(cluster)
				cluster = {}
			into = cluster
		if said != null:
			into[entry["key"]] = said
		elif entry["kind"] == BOOL:
			into[entry["key"]] = true
			if rides:
				var rider := row(entry["with"])
				into[rider["key"]] = true if rider["kind"] == BOOL else next
		elif takes:
			var value: Variant = next if entry["kind"] == SECRET else coerce(entry, next)
			if value != null:
				into[entry["key"]] = value
	if not cluster.is_empty():
		given["clusters"].append(cluster)
	# a window size asked for is a window of that size, not the maximized one of the default
	if given["options"].has("size") and not given["options"].has("window_mode"):
		given["options"]["window_mode"] = "windowed"
	return given


## The command line for these settings: every global option that is not at its default, then
## each cluster, its `--url` first. `rest` (arguments without a row) goes in front.
static func arguments(options: Dictionary, clusters: Array, rest: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var line := PackedStringArray(rest)
	for entry in of_scope(GLOBAL):
		var value: Variant = options.get(entry["key"], entry["default"])
		if entry["flag"] == "" or value == entry["default"]:
			continue
		line.append(entry["flag"])
		if entry["kind"] != BOOL:
			line.append(word(entry, value))
		elif entry.has("with"):
			var rider := row(entry["with"])
			var with: Variant = options.get(rider["key"], rider["default"])
			if rider["kind"] == BOOL and with:
				line.append("federation")
			elif rider["kind"] != BOOL:
				line.append(str(with))
	for cluster: Dictionary in clusters:
		line.append_array(cluster_arguments(cluster))
	return line


## One cluster's flags, its `--url` first (none without a server: a replay's feeds).
static func cluster_arguments(cluster: Dictionary) -> PackedStringArray:
	var line := PackedStringArray()
	for entry in of_scope(CLUSTER):
		var value: Variant = cluster.get(entry["key"], entry["default"])
		if value == entry["default"]:
			continue
		line.append(entry["flag"])
		if entry["kind"] != BOOL:
			line.append(word(entry, value))
	return line

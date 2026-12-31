# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Settings
extends RefCounted
## What the console remembers between runs, in a small config file in the user data directory
## (`user://`): whether the flat view was on when it was last toggled, and the controls panel's
## width where it was last dragged to.

const PATH := "user://gradjoeng.cfg"
const SECTION := "view"
const SKY_SECTION := "sky"


## Whether the flat view is remembered on; `default` when nothing was saved yet.
static func load_flat(default: bool, path: String = PATH) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return default
	return bool(config.get_value(SECTION, "flat", default))


## Remembers the flat view's state; false when the file could not be written.
static func save_flat(on: bool, path: String = PATH) -> bool:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(SECTION, "flat", on)
	return config.save(path) == OK


## The controls panel's width as last dragged; `default` when nothing was saved yet.
static func load_panel_width(default: float, path: String = PATH) -> float:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return default
	return float(config.get_value(SECTION, "panel_width", default))


## Remembers the controls panel's width; false when the file could not be written.
static func save_panel_width(width: float, path: String = PATH) -> bool:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(SECTION, "panel_width", width)
	return config.save(path) == OK


## The sky's settings as saved by hand in the file's `[sky]` section (`scheme`, `color`,
## `accent`, `hue`, `nebula`, `band`, `stars`, `star_light`, `twinkle`: SkyLook); the console
## only reads them, and a `--sky` flag wins over each. Empty when there is none.
static func load_sky(path: String = PATH) -> Dictionary:
	var config := ConfigFile.new()
	var saved := {}
	if config.load(path) != OK or not config.has_section(SKY_SECTION):
		return saved
	for key in config.get_section_keys(SKY_SECTION):
		saved[key] = config.get_value(SKY_SECTION, key)
	return saved


static func forget(path: String = PATH) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

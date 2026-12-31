# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SavedSettings
extends RefCounted
## The options as kept between runs, in the console's settings file (Settings.PATH, the file the
## view's own memory is in): `[settings] version`, the global options in `[options]` (the sky's
## in `[sky]`, as they always were, the tree view in `[view]`), and one `[cluster.N]` section
## per connection, in order. Only what differs from the built-in value is written, so a later
## version's better default is not pinned by an old file. A token is never in the file: only the
## path of the file that holds it (rows with `kept` false are never written, and nothing here
## opens a token or key file). The file is written whole to a neighbour and moved over the old
## one, so a crash leaves the old file or the new, never half of one.

const VERSION := 1
const META := "settings"
const CLUSTER := "cluster."


## What the file holds: {found, version, options: {key: value}, clusters: [{key: value}],
## notes: what was there and not taken, one line each}.
static func read(path: String) -> Dictionary:
	var state := {"found": false, "version": 0, "options": {}, "clusters": [], "notes": []}
	var config := ConfigFile.new()
	if path.is_empty() or config.load(path) != OK:
		return state
	state["found"] = true
	state["version"] = int(config.get_value(META, "version", 0))
	if state["version"] > VERSION:
		state["notes"].append("settings file %s is of a later version (%d): taking what this one knows" % [path, state["version"]])
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		_take(config, entry.get("section", OptionTable.OPTIONS), entry, state["options"], state["notes"])
	var numbers: Array[int] = []
	for section in config.get_sections():
		if section.begins_with(CLUSTER) and section.trim_prefix(CLUSTER).is_valid_int():
			numbers.append(section.trim_prefix(CLUSTER).to_int())
	numbers.sort()
	for number in numbers:
		var cluster := {}
		for entry in OptionTable.of_scope(OptionTable.CLUSTER):
			_take(config, CLUSTER + str(number), entry, cluster, state["notes"])
		state["clusters"].append(cluster)
	return state


static func _take(config: ConfigFile, section: String, entry: Dictionary, into: Dictionary, notes: Array) -> void:
	var name: String = entry.get("name", entry["key"])
	if not entry.get("kept", true) or not config.has_section_key(section, name):
		return
	var value: Variant = OptionTable.coerce(entry, config.get_value(section, name))
	if value == null:
		notes.append("settings file: [%s] %s is no %s: left out" % [section, name, entry["kind"]])
	else:
		into[entry["key"]] = value


## The file's text with these options and clusters in it; everything else in the file (the
## view's own memory, keys this version does not know) stays as it is.
static func text(path: String, options: Dictionary, clusters: Array) -> String:
	var config := ConfigFile.new()
	if not path.is_empty():
		config.load(path)
	config.set_value(META, "version", VERSION)
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		_put(config, entry.get("section", OptionTable.OPTIONS), entry, options)
	for section in config.get_sections():
		if section.begins_with(CLUSTER):
			config.erase_section(section)
	for index in clusters.size():
		var section := CLUSTER + str(index + 1)
		for entry in OptionTable.of_scope(OptionTable.CLUSTER):
			_put(config, section, entry, clusters[index])
		if not config.has_section(section):
			config.set_value(section, "url", "")
	return config.encode_to_text()


static func _put(config: ConfigFile, section: String, entry: Dictionary, values: Dictionary) -> void:
	var name: String = entry.get("name", entry["key"])
	var value: Variant = values.get(entry["key"], entry["default"])
	if not entry.get("kept", true) or value == entry["default"]:
		if config.has_section_key(section, name):
			config.erase_section_key(section, name)
		return
	config.set_value(section, name, value)


## Writes the file: whole, to a neighbour, then moved over the old one. False when it could not.
static func write(path: String, options: Dictionary, clusters: Array) -> bool:
	if path.is_empty():
		return false
	var content := text(path, options, clusters)
	var target := ProjectSettings.globalize_path(path)
	var neighbour := target + ".tmp"
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var file := FileAccess.open(neighbour, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.flush()
	var stored := file.get_error() == OK
	file.close()
	if not stored:
		DirAccess.remove_absolute(neighbour)
		return false
	if DirAccess.rename_absolute(neighbour, target) != OK:
		DirAccess.remove_absolute(target)
		if DirAccess.rename_absolute(neighbour, target) != OK:
			DirAccess.remove_absolute(neighbour)
			return false
	return true

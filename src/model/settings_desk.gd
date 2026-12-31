# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SettingsDesk
extends RefCounted
## The console's options as they stand now, and where each came from. Three layers, the later
## over the earlier: the built-in values, the settings file's (SavedSettings), and the command
## line's for this run. A change in the settings panel is live at once and for this run only;
## `save` writes what stands now (a value from the command line too) to the file for the next
## start, `revert` goes back to the file's values with this run's command line over them, as at
## the start, and `reset` puts the global options back to the built-in values.
##
## The clusters (one per `--url`) are a list: the command line's when it names any, else the
## file's. Each is checked by the command line's own parser; one that does not pass (a server
## that is no URL, a token file that cannot be read) carries its fault and is left out of the
## scene, the others go on. What is shown comes from `plan`: the built-in scene with `demo`, a
## replay with `file`, else the clusters.

signal changed(key: String)
signal clusters_changed

## The parser's word for a command line without a server, a replay or the demo: with saved
## settings that is no error, the console starts empty with the settings panel open.
const NO_SOURCE := "missing --url, --file or --demo"
const DEMO := "demo"
const REPLAY := "replay"
const CLUSTERS := "clusters"
const NONE := "none"
## Where a value comes from (origin).
const BUILT_IN := "default"
const SAVED := "saved"
const COMMAND_LINE := "command line"
const EDITED := "edited"

var path := ""
## Whether the settings file is read and written (`--no-saved-settings` turns both off).
var enabled := true
var given := {}
var saved_options := {}
var saved_clusters: Array = []
var options := {}
var clusters: Array[Dictionary] = []
var notes: Array[String] = []
## Whether anything was changed here since the start.
var touched := false
var _next_id := 1
## The faults found, by cluster mark: a cluster is checked again when it changes or is turned,
## not every frame (the check reads its token file).
var _faults := {}


## The desk for a command line: the file read (unless turned off), the layers laid over each other.
static func start(arguments: PackedStringArray, default_path: String) -> SettingsDesk:
	var desk := SettingsDesk.new()
	desk.given = OptionTable.scan(arguments)
	desk.enabled = not desk.given["no_saved"]
	desk.path = desk.given["settings_file"] if desk.given["settings_file"] != "" else default_path
	desk.reload()
	desk.touched = false
	return desk


## Reads the file again and lays the layers: the state of a fresh start with this command line.
func reload() -> void:
	var state := SavedSettings.read(path if enabled else "")
	saved_options = state["options"]
	saved_clusters = state["clusters"]
	notes.assign(state["notes"])
	_lay()


func _lay() -> void:
	options = OptionTable.defaults()
	options.merge(saved_options, true)
	options.merge(given["options"], true)
	# a source typed on the command line is the one shown, whatever source the file keeps
	var typed: Dictionary = given["options"]
	if not typed.has("demo") and (clusters_given() or typed.has("file")):
		options["demo"] = false
	if not typed.has("file") and (clusters_given() or typed.has("demo")):
		options["file"] = ""
	clusters.clear()
	for cluster: Dictionary in (given["clusters"] if clusters_given() else saved_clusters):
		clusters.append(_whole(cluster))


## Whether this run's clusters are the command line's.
func clusters_given() -> bool:
	return not given["clusters"].is_empty()


func _whole(cluster: Dictionary) -> Dictionary:
	var whole := OptionTable.defaults(OptionTable.CLUSTER)
	whole.merge(cluster, true)
	whole["id"] = _next_id
	whole["turn"] = 0
	_next_id += 1
	return whole


func value(key: String) -> Variant:
	return options.get(key, OptionTable.row(key).get("default"))


## Where a global option's value comes from: the command line (while it still is what was typed
## there), the file, the built-in value, or a change made here that is not saved.
func origin(key: String) -> String:
	var now: Variant = value(key)
	if given["options"].has(key) and given["options"][key] == now:
		return COMMAND_LINE
	if saved_options.has(key) and saved_options[key] == now:
		return SAVED
	if not saved_options.has(key) and now == OptionTable.row(key)["default"]:
		return BUILT_IN
	return EDITED


## Where a cluster's value comes from.
func cluster_origin(index: int, key: String) -> String:
	var now: Variant = clusters[index][key]
	if clusters_given() and index < given["clusters"].size() and given["clusters"][index].get(key) == now and not _kept_as(index, key, now):
		return COMMAND_LINE
	if index < saved_clusters.size():
		if _kept_as(index, key, now):
			return SAVED if saved_clusters[index].has(key) else BUILT_IN
		return EDITED
	return BUILT_IN if now == OptionTable.row(key)["default"] else EDITED


func _kept_as(index: int, key: String, now: Variant) -> bool:
	return index < saved_clusters.size() and saved_clusters[index].get(key, OptionTable.row(key)["default"]) == now


## Sets a global option (text is read as the option's kind); false when the value cannot be
## taken or changes nothing.
func put(key: String, wanted: Variant) -> bool:
	var entry := OptionTable.row(key)
	if entry.is_empty():
		return false
	var taken: Variant = OptionTable.coerce(entry, wanted)
	if taken == null or taken == value(key):
		return false
	options[key] = taken
	touched = true
	changed.emit(key)
	return true


func put_cluster(index: int, key: String, wanted: Variant) -> bool:
	var entry := OptionTable.row(key)
	if entry.is_empty() or index < 0 or index >= clusters.size():
		return false
	var taken: Variant = OptionTable.coerce(entry, wanted)
	if taken == null or taken == clusters[index][key]:
		return false
	clusters[index][key] = taken
	touched = true
	clusters_changed.emit()
	return true


## A new, empty cluster at the end; its index.
func add_cluster() -> int:
	clusters.append(_whole({}))
	touched = true
	clusters_changed.emit()
	return clusters.size() - 1


func remove_cluster(index: int) -> void:
	if index < 0 or index >= clusters.size():
		return
	clusters.remove_at(index)
	touched = true
	clusters_changed.emit()


## Moves a cluster one place (`by` -1 or 1); its new index.
func move_cluster(index: int, by: int) -> int:
	var to := index + by
	if index < 0 or index >= clusters.size() or to < 0 or to >= clusters.size():
		return index
	var moved := clusters[index]
	clusters[index] = clusters[to]
	clusters[to] = moved
	touched = true
	clusters_changed.emit()
	return to


## A cluster's connections are to be opened again (its token file was written anew, say).
func turn_cluster(index: int) -> void:
	if index >= 0 and index < clusters.size():
		clusters[index]["turn"] += 1
		clusters_changed.emit()


## Whether a change made here is not saved: some value is neither the file's, nor this run's
## command line's, nor the built-in one (or the list of clusters is not the one it started as).
func dirty() -> bool:
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		if entry.get("kept", true) and origin(entry["key"]) == EDITED:
			return true
	if clusters.size() != (given["clusters"].size() if clusters_given() else saved_clusters.size()):
		return true
	for index in clusters.size():
		for entry in OptionTable.of_scope(OptionTable.CLUSTER):
			if entry.get("kept", true) and cluster_origin(index, entry["key"]) == EDITED:
				return true
	return false


## Whether a save would change the file: what stands now (a value from the command line too)
## is not what the file holds.
func unsaved() -> bool:
	var kept := OptionTable.defaults()
	kept.merge(saved_options, true)
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		if entry.get("kept", true) and value(entry["key"]) != kept[entry["key"]]:
			return true
	if clusters.size() != saved_clusters.size():
		return true
	for index in clusters.size():
		for entry in OptionTable.of_scope(OptionTable.CLUSTER):
			if entry.get("kept", true) and not _kept_as(index, entry["key"], clusters[index][entry["key"]]):
				return true
	return false


## Writes what stands now to the file; false when the file is turned off or cannot be written.
func save() -> bool:
	if not enabled or not SavedSettings.write(path, options, clusters):
		return false
	var state := SavedSettings.read(path)
	saved_options = state["options"]
	saved_clusters = state["clusters"]
	return true


## Back to the file's values with this run's command line over them; says what changed.
func revert() -> void:
	var before := options.duplicate()
	var state := SavedSettings.read(path if enabled else "")
	saved_options = state["options"]
	saved_clusters = state["clusters"]
	var were := clusters.duplicate(true)
	_lay()
	_carry(were)
	_tell(before)
	clusters_changed.emit()


## A cluster that is as it was keeps its identity, so its connections are not opened again.
func _carry(were: Array) -> void:
	for cluster in clusters:
		for old: Dictionary in were:
			if _same(cluster, old):
				cluster["id"] = old["id"]
				cluster["turn"] = old["turn"]
				were.erase(old)
				break


static func _same(one: Dictionary, other: Dictionary) -> bool:
	for entry in OptionTable.of_scope(OptionTable.CLUSTER):
		if one[entry["key"]] != other[entry["key"]]:
			return false
	return true


## The global options back to the built-in values (the clusters stay).
func reset() -> void:
	var before := options.duplicate()
	options = OptionTable.defaults()
	touched = true
	_tell(before)


func _tell(before: Dictionary) -> void:
	for key: String in options:
		if before.get(key) != options[key]:
			changed.emit(key)


## What a cluster cannot be shown for ("" when it can): the parser's own word, which names a
## file and never what is in it.
func cluster_fault(cluster: Dictionary) -> String:
	if is_blank(cluster) or is_replay_feeds(cluster):
		return ""
	var mark := _mark(cluster)
	if not _faults.has(mark):
		if _faults.size() > 64:
			_faults.clear()
		var parsed := Cli.parse(_line(CLUSTERS, cluster))
		_faults[mark] = "needs a server" if parsed.error == NO_SOURCE else parsed.error
	return _faults[mark]


## Whether a cluster has nothing in it yet (a row just added).
static func is_blank(cluster: Dictionary) -> bool:
	for entry in OptionTable.of_scope(OptionTable.CLUSTER):
		if entry["kind"] != OptionTable.NUMBER and cluster[entry["key"]] != entry["default"]:
			return false
	return true


## What is shown: DEMO, REPLAY, CLUSTERS, or NONE when there is nothing to show.
func mode() -> String:
	if value("demo"):
		return DEMO
	if value("file") != "":
		return REPLAY
	for cluster in clusters:
		if not is_blank(cluster) and cluster["url"] != "" and cluster_fault(cluster) == "":
			return CLUSTERS
	return NONE


## The command line of one source: the global options with only that source in them.
func _line(kind: String, cluster: Dictionary = {}) -> PackedStringArray:
	var only := options.duplicate()
	if kind != DEMO:
		only["demo"] = false
	if kind != REPLAY:
		only["file"] = ""
	return OptionTable.arguments(only, [cluster] if not cluster.is_empty() else [], given["rest"])


## Whether this cluster is the one that gives a replay its feeds: the first, naming no server,
## while a replay file is set.
func is_replay_feeds(cluster: Dictionary) -> bool:
	return value("file") != "" and not clusters.is_empty() and clusters[0]["id"] == cluster.get("id") and cluster["url"] == "" and not is_blank(cluster)


## The feeds a replay may have beside it: the first cluster's, when that names no server.
func _replay_feeds() -> Dictionary:
	if clusters.is_empty() or clusters[0]["url"] != "" or is_blank(clusters[0]):
		return {}
	return clusters[0]


## The star systems the scene is to hold, in order: {id, mark, arguments, fault}. `id` stays
## with a source while it is in the list, `mark` changes when it has to be opened again (any of
## its own options changed), `arguments` is its command line for the parser. A replay whose
## file is not there carries a fault and nothing is shown for it.
func plan() -> Array[Dictionary]:
	var wanted: Array[Dictionary] = []
	match mode():
		DEMO:
			var line := _line(DEMO)
			wanted.append({"id": DEMO, "mark": " ".join(line), "arguments": line, "fault": ""})
		REPLAY:
			var line := _line(REPLAY, _replay_feeds())
			var parsed := Cli.parse(line)
			var fault := parsed.error
			if fault == "" and not FileAccess.file_exists(Cli.resolve_file_path(str(value("file")))):
				fault = "cannot read the replay file"
			if fault == "":
				wanted.append({"id": REPLAY, "mark": " ".join(line), "arguments": line, "fault": ""})
		CLUSTERS:
			for cluster in clusters:
				if is_blank(cluster) or cluster["url"] == "" or cluster_fault(cluster) != "":
					continue
				var line := _line(CLUSTERS, cluster)
				wanted.append({"id": "cluster %d" % cluster["id"], "mark": _mark(cluster), "arguments": line, "fault": ""})
	if wanted.is_empty():
		wanted.append({"id": NONE, "mark": "", "arguments": PackedStringArray(), "fault": ""})
	return wanted


## What a replay cannot be shown for ("" when it can, or when there is none).
func replay_fault() -> String:
	if mode() != REPLAY:
		return ""
	var parsed := Cli.parse(_line(REPLAY, _replay_feeds()))
	if parsed.error != "":
		return parsed.error
	return "" if FileAccess.file_exists(Cli.resolve_file_path(str(value("file")))) else "cannot read the replay file"


## A cluster's mark: its own options and its turn, with a token typed on the command line as a
## hash (the mark is compared, never shown).
func _mark(cluster: Dictionary) -> String:
	var parts := PackedStringArray([str(cluster["turn"])])
	for entry in OptionTable.of_scope(OptionTable.CLUSTER):
		var now: Variant = cluster[entry["key"]]
		parts.append(str(str(now).hash()) if entry["kind"] == OptionTable.SECRET else str(now))
	return "|".join(parts)


## The command line of the whole console as it stands: the global options and every source of
## the plan. What a start is parsed from.
func arguments() -> PackedStringArray:
	var kind := mode()
	if kind == DEMO:
		return _line(DEMO)
	if kind == REPLAY:
		return _line(REPLAY, _replay_feeds()) if replay_fault() == "" else _line(NONE)
	var shown: Array = []
	for cluster in clusters:
		if not is_blank(cluster) and cluster["url"] != "" and cluster_fault(cluster) == "":
			shown.append(cluster)
	var only := options.duplicate()
	only["demo"] = false
	only["file"] = ""
	return OptionTable.arguments(only, shown, given["rest"])


## The settings as lines for `--print-settings`: the file, then each option with its value and
## where that comes from. A token is never among them: only the paths of the files.
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("settings file: %s%s" % [ProjectSettings.globalize_path(path), "" if enabled else " (not read: --no-saved-settings)"])
	out.append("shown: %s" % mode())
	for entry in OptionTable.of_scope(OptionTable.GLOBAL):
		out.append("%s = %s  (%s)" % [entry["key"], _shown(entry, value(entry["key"])), origin(entry["key"])])
	for index in clusters.size():
		out.append("cluster %d%s" % [index + 1, "" if cluster_fault(clusters[index]) == "" else "  (not shown: %s)" % cluster_fault(clusters[index])])
		for entry in OptionTable.of_scope(OptionTable.CLUSTER):
			out.append("  %s = %s  (%s)" % [entry["key"], _shown(entry, clusters[index][entry["key"]]), cluster_origin(index, entry["key"])])
	for note in notes:
		out.append(note)
	return out


static func _shown(entry: Dictionary, now: Variant) -> String:
	if entry["kind"] == OptionTable.SECRET:
		return "(given, not shown)" if str(now) != "" else ""
	return OptionTable.word(entry, now) if entry["kind"] != OptionTable.BOOL else str(now).to_lower()

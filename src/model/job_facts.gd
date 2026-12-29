# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name JobFacts
extends RefCounted
## A slurm job on a node (a row of the control server's job list) for its tile and its card: the
## job's short name, the fleet feed's word on what it builds now or does otherwise, its elapsed
## time against the horizon the tiles' bars share, and the build of the view it builds, when the
## names meet. Pure: of() joins, the rest reads or draws.

## Names a tile or a card shows before counting the rest.
const NAMES := 3
## The least horizon of the elapsed bars (no job carries a limit the view can read).
const HOUR := 3600.0
## A state's glyph on its tile.
const GLYPHS := {"running": "▸", "pending": "…", "completing": "▪", "completed": "✓", "failed": "✗", "cancelled": "✗", "timeout": "✗"}


static func of(row: Dictionary, job: Fleet.Job = null) -> Dictionary:
	var name := str(row.get("name", ""))
	var data := {"id": str(row.get("id", "")), "name": name, "short": Fleet.short_name(name), "state": str(row.get("state", "")),
		"elapsed": str(row.get("elapsed", "")), "elapsed_s": 0.0, "node": str(row.get("node", "")), "partition": str(row.get("partition", "")),
		"user": str(row.get("user", "")), "building": [], "building_more": 0, "building_kind": "", "activity": "", "log_bytes": 0}
	if job:
		data["elapsed_s"] = job.elapsed_s
		data["building"] = Array(job.building)
		data["building_more"] = job.building_more
		data["building_kind"] = job.building_kind
		data["activity"] = job.activity
		data["log_bytes"] = job.log_bytes
		if data["partition"] == "":
			data["partition"] = job.partition
	return data


## The seconds of slurm's elapsed text ("1:00", "1:02:03", "1-02:03:04"); 0 when it is not one.
static func seconds_of(text: String) -> float:
	var days := 0.0
	var rest := text.strip_edges()
	if rest == "":
		return 0.0
	if rest.contains("-"):
		days = float(rest.get_slice("-", 0))
		rest = rest.get_slice("-", 1)
	var seconds := 0.0
	for part in rest.split(":"):
		if not part.is_valid_int():
			return 0.0
		seconds = seconds * 60.0 + float(part)
	return days * 86400.0 + seconds


## The job's elapsed seconds: the feed's count when it has one, else the server's text.
static func elapsed_of(data: Dictionary) -> float:
	var feed := float(data.get("elapsed_s", 0.0))
	return feed if feed > 0.0 else seconds_of(str(data.get("elapsed", "")))


## The horizon the elapsed bars are drawn against: the longest elapsed among the jobs shown and
## the feed's, at least an hour.
static func horizon(rows: Array, feed: Dictionary = {}) -> float:
	var longest := HOUR
	for row in rows:
		if row is Dictionary:
			longest = maxf(longest, elapsed_of(row))
	for job in feed.values():
		if job is Fleet.Job:
			longest = maxf(longest, job.elapsed_s)
	return longest


static func glyph(state: String) -> String:
	return GLYPHS.get(state, "·")


## The names shown and the count of the rest.
static func _named(data: Dictionary) -> Array:
	var building: Array = data.get("building", [])
	var shown: Array = building.slice(0, NAMES)
	return [shown, building.size() - shown.size() + int(data.get("building_more", 0))]


## What the job builds now (or built last) or does, when the feed knows; "" otherwise.
static func doing_text(data: Dictionary) -> String:
	var named := _named(data)
	if not named[0].is_empty():
		var word := "built last" if data.get("building_kind", "") == "recent" else "building"
		return "%s %s%s" % [word, " · ".join(named[0]), " +%d" % named[1] if named[1] > 0 else ""]
	return str(data.get("activity", ""))


## The whole name, then the doing line when there is one.
static func row_text(data: Dictionary) -> String:
	var doing := doing_text(data)
	return str(data.get("name", "")) + ("\n" + doing if doing else "")


## The tile's hover lines: the job's line, its whole name, where it runs, what it does, what a
## click does.
static func tip_lines(data: Dictionary, build: String = "") -> PackedStringArray:
	return PackedStringArray(tile_tip(data, build).split("\n", false))


## The tile's hover text: the job's line, its whole name, where it runs, what it does, what a
## click does.
static func tile_tip(data: Dictionary, build: String = "") -> String:
	var lines := PackedStringArray(["job %s · %s · %s" % [data.get("id", ""), data.get("state", ""), data.get("elapsed", "")], str(data.get("name", ""))])
	var where := PackedStringArray()
	for key in ["node", "partition", "user"]:
		if data.get(key, ""):
			where.append(str(data[key]))
	if not where.is_empty():
		lines.append(" · ".join(where))
	var doing := doing_text(data)
	if doing:
		lines.append(doing)
	lines.append("click or enter: select the job" + (" and follow its build" if build else ""))
	return "\n".join(lines)


## The build of the view the job builds now: the first live building name that names a build the
## view knows, as its tree key "<evaluation>/<build>"; "" when none does.
static func build_of(world: World, data: Dictionary) -> String:
	if world == null or data.get("building_kind", "") == "recent":
		return ""
	for name in data.get("building", []):
		var wanted := str(name).trim_suffix(".drv")
		for evaluation in world.evaluations.values():
			for build in evaluation.builds.values():
				var label := str(world.names.get(build.id, ""))
				if label and label.trim_suffix(".drv") == wanted:
					return "%s/%s" % [evaluation.id, build.id]
	return ""


static func state_color(state: String) -> Color:
	match state:
		"running":
			return Palette.fleet("allocated")
		"pending":
			return Palette.state("queued")
		"completing", "completed":
			return Palette.state("completed")
		"failed", "cancelled", "timeout":
			return Palette.state("failed")
	return ControlsPanel.DIM


## The card: the caption (the short name in the state's colour; the id, state and elapsed time;
## SELECTED while the server holds it), then the state as a dot, where it runs as a dot, the user,
## what it builds as badges with the count of the rest, its activity as a dot, its log's size; the
## whole name in the tooltip.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", ""))
	var color := state_color(state)
	var caption := {"name": str(data.get("short", "")), "color": color, "text": "job %s · %s · %s" % [data.get("id", ""), state, data.get("elapsed", "")], "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	rows.append(CardRows.dot("state", color, state))
	var where := str(data.get("node", "")) if data.get("node", "") else "no node yet"
	if data.get("partition", ""):
		where += " · %s" % data["partition"]
	rows.append(CardRows.dot("where", Palette.kind("moon"), where))
	if data.get("user", ""):
		rows.append(CardRows.dot("user", ControlsPanel.DIM, str(data["user"])))
	var named := _named(data)
	if not named[0].is_empty():
		var names: Array[String] = []
		var tips := []
		for name in named[0]:
			names.append(BeaconFacts.clip(str(name)))
			tips.append(PackedStringArray([str(name)]))
		if named[1] > 0:
			names.append("+%d" % named[1])
			tips.append(PackedStringArray(["%d more" % named[1]]))
		rows.append(CardRows.badges("built" if data.get("building_kind", "") == "recent" else "builds", names, Palette.state("building"), tips))
	if data.get("activity", ""):
		rows.append(CardRows.dot("doing", Palette.state("fetching"), str(data["activity"])))
	var log_bytes := int(data.get("log_bytes", 0))
	if log_bytes > 0:
		rows.append(CardRows.dot("log", ControlsPanel.DIM, String.humanize_size(log_bytes)))
	return {"caption": caption, "rows": rows, "tooltip": str(data.get("name", ""))}

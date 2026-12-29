# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BeaconFacts
extends RefCounted
## A substitution source with a stack of its own (a beacon in the cache band) by the numbers for
## its card: its kind, the streaks seen this session against the feed's count over its window,
## the names fetched last, when the last one came. Pure: of() gathers, card() draws.

## Names the recent badges show at most, and the characters each keeps.
const RECENT := 3
const NAME_CHARS := 16


static func of(world: World, id: String) -> Dictionary:
	if world == null or not world.substituters.entries.has(id):
		return {}
	var entry: Substituters.Entry = world.substituters.entries[id]
	var folded: Bodies.Cache = world.caches.get(entry.folded) if entry.folded else null
	return {"id": id, "name": entry.display, "kind": entry.kind, "kind_text": Substituters.kind_text(entry.kind), "color": entry.color,
		"count": entry.count, "total": entry.total, "recent": Array(entry.recent), "notes": entry.notes.duplicate(), "folded": world.cache_label(folded) if folded else "",
		"since_last": world.time - entry.last_streak if entry.count > 0 else -1.0, "unresolved": id == Substituters.UNRESOLVED}


static func clip(name: String) -> String:
	return name if name.length() <= NAME_CHARS else name.left(NAME_CHARS - 1) + "…"


## A fetched name's tooltip: the name, where from, and what the feed said about the row.
static func tip_of(name: String, source: String, notes: Dictionary) -> PackedStringArray:
	var tip := PackedStringArray([name, "fetched from %s" % source])
	if notes.has(name):
		tip.append(str(notes[name]))
	return tip


## The card: the caption (the source's name in its own colour, what kind of source it is), then
## this session's streaks against the feed's count as a bar, a pip per streak, the names fetched
## last as badges, and when the last streak came as a dot; the whole recent list in the tooltip.
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var color: Color = data.get("color", Palette.kind("beacon"))
	var count := int(data.get("count", 0))
	var total := int(data.get("total", 0))
	var caption := {"name": str(data.get("name", "")), "color": color, "text": str(data.get("kind_text", "")), "badge": ""}
	var rows: Array[Dictionary] = []
	var known := maxi(total, count)
	rows.append(CardRows.bar("session", float(count) / float(maxi(known, 1)), color, "%d/%d" % [count, total] if total > 0 else str(count)))
	var recent: Array = data.get("recent", [])
	var source := str(data.get("name", ""))
	var streak_tips := []
	var notes: Dictionary = data.get("notes", {})
	for name in recent:
		streak_tips.append(tip_of(str(name), source, notes))
	rows.append(CardRows.pips("streaks", count, color, str(count), "dot", streak_tips))
	if not recent.is_empty():
		var names: Array[String] = []
		var badge_tips := []
		for name in recent.slice(0, RECENT):
			names.append(clip(str(name)))
			badge_tips.append(tip_of(str(name), source, notes))
		rows.append(CardRows.badges("recent", names, color, badge_tips))
	var since := float(data.get("since_last", -1.0))
	rows.append(CardRows.dot("last", color if since >= 0.0 else ControlsPanel.DIM, "%s ago" % CardRows.age(since) if since >= 0.0 else "none yet"))
	var entry := Substituters.Entry.new()
	entry.display = str(data.get("name", ""))
	entry.kind = str(data.get("kind", ""))
	entry.count = count
	entry.total = total
	entry.recent = PackedStringArray(recent)
	entry.notes = notes
	var tooltip := PackedStringArray()
	for line in Substituters.tooltip(entry):
		tooltip.append(str(line["text"]))
	return {"caption": caption, "rows": rows, "tooltip": "\n".join(tooltip)}

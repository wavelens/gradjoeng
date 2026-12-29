# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Substituters
extends RefCounted
## The sources substituted builds come from, the binary caches, as stacks in the cache band
## beside the instance's own caches (the satellites): there is no fixed list. A source gets its
## body, its colour (from the palette, in order of first appearance) and its glyph the first time
## a substitution from it is seen, keeps them for the session, and the stacks re-space themselves
## along their half of the band as more appear. A source that is a binary cache the view has a
## body for (by the feed's cache id, or by name) is folded into that body: no stack of its own,
## its counts and names kept for the cache's facts, its position the cache's. Pure simulation,
## no nodes.

const PALETTE := [Color("ff9ee0"), Color("7fffb5"), Color("ffd27f"), Color("b5b5ff"), Color("ff9a7a"), Color("7fe7ff"), Color("f0ff7a"), Color("ff7ab8")]
## The one beacon for the substitutions the feed named no source for. Every such row carries an
## identifying label of the feed's own (`unresolved <cluster>/<host>/<build>/<hash>`), a build the
## feed never named gets `unresolved feed/<build>`, and the labels are what the beacon remembers:
## there is no "unknown source".
const UNRESOLVED := "unresolved"
## The unresolved beacon is a notice, not a source: it leaves once every streak it had has been
## named, or after this long without a new one while the feed counts none.
const UNRESOLVED_LINGER := 120.0
## Names a beacon's hover lists, newest first.
const RECENT := 12
## Words a glyph skips: the part of a name that tells the sources apart comes first.
const GENERIC := ["cache", "org", "com", "io", "net", "www", "the", "a", "binary"]


class Entry:
	var id := ""
	var display := ""
	var kind := ""
	var glyph := ""
	var color := Color.WHITE
	var index := 0
	var _orbit := Vector3.ZERO
	var position: Vector3:
		get:
			return TreeLayout.at("beacon", id, _orbit)
		set(value):
			_orbit = value
	var flash := 0.0
	## Streaks seen in this session, and the feed's count over its own window.
	var count := 0
	var total := 0
	var recent: PackedStringArray = []
	## What the feed said about a recent name's row (note_of), by the name.
	var notes := {}
	var born := 0.0
	var last_streak := 0.0
	## The id of the binary cache body this source is folded into ("" for a stack of its own).
	var folded := ""


var entries := {}
var order: Array[String] = []


## The source's entry, made on its first use: the next colour of the palette, its glyph, a slot in
## the band; every stack moves to its new slot when a source is added.
func observe(source: String, kind: String = "", now: float = 0.0) -> Entry:
	var id := id_of(source, kind)
	if entries.has(id):
		var known: Entry = entries[id]
		if kind and not known.kind:
			known.kind = kind
		return known
	var entry := Entry.new()
	entry.id = id
	entry.display = id
	entry.kind = kind
	entry.glyph = glyph_of(id)
	entry.index = order.size()
	entry.color = color_of(entry.index)
	entry.born = now
	entry.flash = 1.0
	entries[id] = entry
	order.append(id)
	_place()
	return entry


## A row's worker, dispatched job (its first eight characters) and signing keys, those it has.
static func note_of(worker: String, dispatched_job: String, signed_by: PackedStringArray) -> String:
	var parts := PackedStringArray()
	if worker:
		parts.append("worker " + worker)
	if dispatched_job:
		parts.append("job " + dispatched_job.left(8))
	if not signed_by.is_empty():
		parts.append("signed by " + ", ".join(signed_by))
	return " · ".join(parts)


## A recent name with what the feed said about its row.
static func noted(entry: Entry, name: String) -> String:
	return "%s · %s" % [name, entry.notes[name]] if entry.notes.has(name) else name


## The beacon a source belongs to: its own, or the unresolved beacon for an empty source, an
## unresolved row (by its kind, or by the label the feed gave it) and the beacon itself.
static func id_of(source: String, kind: String = "") -> String:
	if source.is_empty() or kind == UNRESOLVED or source == UNRESOLVED or source.begins_with(UNRESOLVED + " "):
		return UNRESOLVED
	return source


## A streak leaves the source's stack: the stack lights and remembers the name (on the unresolved
## beacon the row's identifying label, after the name when there is one).
func streak(source: String, kind: String, name: String, now: float, note: String = "") -> Entry:
	var entry := observe(source, kind, now)
	entry.flash = 1.0
	entry.count += 1
	entry.last_streak = now
	if entry.id == UNRESOLVED and source and source != UNRESOLVED:
		name = "%s · %s" % [name, source] if name else source
	if name:
		entry.recent.insert(0, name)
		if entry.recent.size() > RECENT:
			entry.recent.resize(RECENT)
		if note:
			entry.notes[name] = note
		for old in entry.notes.keys():
			if old not in entry.recent:
				entry.notes.erase(old)
	return entry


## A streak credited to the source turns out to be another's: its count drops (never below 0) and
## the name, when given, leaves the recent list.
func unstreak(source: String, name: String = "") -> void:
	var id := id_of(source)
	if not entries.has(id):
		return
	var entry: Entry = entries[id]
	entry.count = maxi(entry.count - 1, 0)
	if name:
		var at := entry.recent.find(name)
		if at >= 0:
			entry.recent.remove_at(at)


## The source leaves the band (the others close ranks, every stack keeps its colour).
func forget(source: String) -> void:
	var id := id_of(source)
	if not entries.has(id):
		return
	entries.erase(id)
	order.erase(id)
	_place()


## The unresolved beacon leaves when it has no streak left, or none for UNRESOLVED_LINGER
## seconds, as long as the feed counts no unresolved substitution of its own.
func expire(now: float) -> void:
	if not entries.has(UNRESOLVED):
		return
	var entry: Entry = entries[UNRESOLVED]
	if entry.total > 0:
		return
	if entry.count <= 0 or now - entry.last_streak >= UNRESOLVED_LINGER:
		forget(UNRESOLVED)


## The feed's count for a source over its window (the source appears if it is new).
func set_total(source: String, kind: String, total: int, now: float = 0.0) -> void:
	observe(source, kind, now).total = maxi(total, 0)


## The feed's totals as a whole: a source it stops listing counts none in its window any more, so
## an unresolved beacon it no longer names can leave.
func retotal(totals: Array, now: float = 0.0) -> void:
	var listed := {}
	for total in totals:
		if not total is Dictionary or not total.get("source"):
			continue
		var source := str(total["source"])
		var kind := str(total.get("kind", ""))
		set_total(source, kind, int(total.get("count", 0)), now)
		listed[id_of(source, kind)] = true
	for id in entries:
		if not listed.has(id):
			entries[id].total = 0


## The source is a binary cache the view draws: it loses its stack (the others close ranks) and
## keeps its counts for that cache's facts.
func fold(source: String, cache_id: String) -> void:
	var id := id_of(source)
	if not entries.has(id) or entries[id].folded == cache_id:
		return
	entries[id].folded = cache_id
	_place()


## The sources folded into a cache body.
func folded_into(cache_id: String) -> Array:
	var result := []
	for id in order:
		if entries[id].folded == cache_id:
			result.append(entries[id])
	return result


## How many substitutions the sources folded into a cache body account for.
func folded_count(cache_id: String) -> int:
	var count := 0
	for entry in folded_into(cache_id):
		count += maxi(entry.count, entry.total)
	return count


func update(dt: float) -> void:
	for entry in entries.values():
		entry.flash *= pow(0.1, dt)


## The entries with a stack of their own, in order of first appearance.
func ordered() -> Array:
	var result := []
	for id in order:
		if not entries[id].folded:
			result.append(entries[id])
	return result


func is_empty() -> bool:
	return entries.is_empty()


static func color_of(index: int) -> Color:
	return PALETTE[maxi(index, 0) % PALETTE.size()]


## The source's slot: the near half of the cache band, the stacks spread evenly along it.
static func position_of(index: int, count: int) -> Vector3:
	return Bodies.band_slot(index, maxi(count, 1), false)


## Two letters that tell a source apart: the first word of its name that is not generic
## (`cache.nixos.org` -> `Ni`, `FlakeHub` -> `Fl`, `our cache` -> `Ou`), `?` for an empty name.
static func glyph_of(display: String) -> String:
	var words := display.replace(".", " ").replace("-", " ").replace("_", " ").replace("/", " ").split(" ", false)
	var picked := ""
	for word in words:
		if word.to_lower() not in GENERIC:
			picked = word
			break
	if picked.is_empty() and not words.is_empty():
		picked = words[0]
	if picked.is_empty():
		return "?"
	return picked.left(2).capitalize() if picked.length() > 1 else picked.to_upper()


## The legend's text: every source with its session count (and the feed's total when it is
## larger); a source folded into a cache body says so.
func legend_text() -> String:
	if entries.is_empty():
		return ""
	var parts := PackedStringArray()
	for id in order:
		var entry: Entry = entries[id]
		var shown: int = maxi(entry.count, entry.total)
		var part: String = "%s ×%d" % [entry.display, shown] if shown > 0 else entry.display
		parts.append(part + " (binary cache)" if entry.folded else part)
	return "substituters: " + " · ".join(parts)


## A beacon's hover: the source, its kind and counts, then what came from it last, newest first.
static func tooltip(entry: Entry) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"text": "%s · %s" % [entry.display, kind_text(entry.kind)], "dim": false}]
	var counts := "%d streaked in this session" % entry.count
	if entry.total > 0:
		counts += " · %d in the feed's window" % entry.total
	lines.append({"text": counts, "dim": true})
	if not entry.recent.is_empty():
		var names := PackedStringArray()
		for name in entry.recent:
			names.append(noted(entry, name))
		lines.append_array(FleetPanel.list_lines("came from here:", names))
	return FleetPanel.bounded(lines)


static func kind_text(kind: String) -> String:
	match kind:
		"upstream":
			return "upstream cache"
		"cache":
			return "cache of the instance"
		"store":
			return "a worker's own store"
		UNRESOLVED:
			return "no source named · each streak carries its label"
		_:
			return "source unresolved"


func _place() -> void:
	var placed := ordered()
	for index in placed.size():
		placed[index].position = position_of(index, placed.size())

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CacheFacts
extends RefCounted
## A binary cache of the instance (a satellite) by the numbers for its card: the builds stored
## here this session and in the feed's window, the substitutions served from here (the sources
## folded into this body), the evaluations uploading here, its activity. Pure: of() gathers,
## card() draws.

const LIT := 0.3


static func of(world: World, fleet: Fleet, id: String) -> Dictionary:
	if world == null or not world.caches.has(id):
		return {}
	var cache: Bodies.Cache = world.caches[id]
	var name := world.cache_label(cache)
	var inbound := 0
	var uploads := 0
	var stored_tips: Array = []
	var upload_tips: Array = []
	for evaluation in world.evaluations.values():
		if evaluation.uploads.has(id):
			uploads += 1
			upload_tips.append(PackedStringArray([Celestials.evaluation_name(world, evaluation), str(evaluation.phase)]))
		for build in evaluation.builds.values():
			if build.stored and build.bound == id:
				inbound += 1
				stored_tips.append(PackedStringArray([str(world.names.get(build.id, "build %s" % build.id.left(8))), "stored here" if build.stored else "flying in"]))
	var window := 0
	var feed_tips: Array = []
	if fleet:
		for row in fleet.cached:
			if row.cache.nocasecmp_to(name) == 0:
				window += 1
				feed_tips.append(PackedStringArray([Fleet.short_name(row.derivation) if row.derivation else row.build.left(8), "stored %s" % row.at if row.at else "in the feed's window"]))
	var fetched_tips: Array = []
	var sources: Array[Dictionary] = []
	for entry in world.substituters.folded_into(id):
		for recent in entry.recent:
			fetched_tips.append(BeaconFacts.tip_of(str(recent), entry.display, entry.notes))
		sources.append({"display": entry.display, "kind": entry.kind, "count": entry.count, "total": entry.total, "recent": Array(entry.recent), "notes": entry.notes.duplicate()})
	return {"id": id, "name": name, "landed": cache.landed, "inbound": inbound, "window": window,
		"fetched": world.substituters.folded_count(id), "sources": sources, "uploads": uploads, "lit": cache.flash > LIT,
		"stored_tips": stored_tips, "feed_tips": feed_tips, "fetched_tips": fetched_tips, "upload_tips": upload_tips}


## The card: the caption (the cache's name in the cache colour, what it stored and served), then
## its activity as a dot, a pip per build stored here this session (the ones still flying in
## counted on), a pip per build the feed's window says is stored here, a pip per substitution
## served from here, a pip per evaluation uploading here; the names fetched from here in the
## tooltip.
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var landed := int(data.get("landed", 0))
	var inbound := int(data.get("inbound", 0))
	var fetched := int(data.get("fetched", 0))
	var caption := {"name": str(data.get("name", "")), "color": Palette.kind("cache"), "text": "%d stored · %d fetched" % [landed, fetched], "badge": ""}
	var rows: Array[Dictionary] = []
	var lit := bool(data.get("lit", false))
	rows.append(CardRows.dot("state", Palette.STORE if lit else ControlsPanel.DIM, "active" if lit else "quiet"))
	rows.append(CardRows.pips("stored", landed + inbound, Palette.STORE, str(landed) if inbound == 0 else "%d +%d" % [landed, inbound], "dot", data.get("stored_tips", [])))
	var window := int(data.get("window", 0))
	rows.append(CardRows.pips("feed", window, Palette.muted(Palette.STORE), str(window), "dot", data.get("feed_tips", [])))
	rows.append(CardRows.pips("fetched", fetched, Palette.state("substituted"), str(fetched), "dot", data.get("fetched_tips", [])))
	var uploads := int(data.get("uploads", 0))
	rows.append(CardRows.pips("uploads", uploads, Palette.kind("evaluation"), str(uploads), "dot", data.get("upload_tips", [])))
	var tooltip := PackedStringArray()
	for source in data.get("sources", []):
		var entry := Substituters.Entry.new()
		entry.display = str(source.get("display", ""))
		entry.kind = str(source.get("kind", ""))
		entry.count = int(source.get("count", 0))
		entry.total = int(source.get("total", 0))
		entry.recent = PackedStringArray(source.get("recent", []))
		entry.notes = source.get("notes", {})
		for line in Substituters.tooltip(entry):
			tooltip.append(str(line["text"]))
	return {"caption": caption, "rows": rows, "tooltip": "\n".join(tooltip)}

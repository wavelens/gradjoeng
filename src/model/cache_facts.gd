# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CacheFacts
extends RefCounted
## A binary cache by the numbers for its card: the paths stored in it this session, the
## evaluations uploading to it, its activity. Pure: of() gathers, card() draws.

## The flash above which a cache counts as active.
const LIT := 0.3


static func of(world: World, id: String) -> Dictionary:
	if world == null or not world.caches.has(id):
		return {}
	var cache: Bodies.Cache = world.caches[id]
	var uploads := 0
	var upload_tips: Array = []
	for evaluation in world.evaluations.values():
		if evaluation.uploads.has(id):
			uploads += 1
			upload_tips.append(PackedStringArray([evaluation.label, evaluation.phase]))
	return {"id": id, "name": world.cache_label(cache), "stored": cache.stored, "uploads": uploads, "lit": cache.flash > LIT, "age": world.time - cache.born, "upload_tips": upload_tips}


## The card: the caption (the cache's name in the cache colour, what it stored and who uploads),
## then its activity as a dot, a pip per path stored here this session, a pip per evaluation
## uploading here. SELECTED marks the held body's card (the pointer previews the others); the
## clipboard glyph copies the cache's id.
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var stored := int(data.get("stored", 0))
	var uploads := int(data.get("uploads", 0))
	var caption := {"name": str(data.get("name", "")), "color": Palette.CACHE, "text": "%d stored · %d uploading" % [stored, uploads], "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var lit := bool(data.get("lit", false))
	rows.append(CardRows.dot("state", Palette.STORE if lit else FactCard.DIM, "active" if lit else "quiet"))
	rows.append(CardRows.pips("stored", stored, Palette.STORE, str(stored)))
	rows.append(CardRows.pips("uploads", uploads, Palette.state("evaluating"), str(uploads), "dot", data.get("upload_tips", [])))
	return {"caption": caption, "rows": rows, "tooltip": "", "copy": {"what": "the cache's id", "text": str(data.get("id", ""))}}

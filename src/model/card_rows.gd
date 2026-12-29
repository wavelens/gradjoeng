# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CardRows
extends RefCounted
## The rows a fact card draws (FactCard), built here from numbers so the models (HostFacts,
## WorkerFacts) describe a body without drawing it: a bar, pips, tiles, badges, or a dot with a
## word; and the rows every slurm gate earns (slots, queue, flags). A row or an item may carry
## `tip`, the short lines its hover box shows (the card finds its own words otherwise).

const COLOR_COMING := Color(1, 1, 1, 0.22)


static func bar(label: String, share: float, color: Color, value: String, tip: PackedStringArray = PackedStringArray()) -> Dictionary:
	return {"label": label, "kind": "bar", "share": clampf(share, 0.0, 1.0), "color": color, "value": value, "tip": tip}


## `count` pips of one colour; a dot each, or a square (shape "square"); `tips` holds the hover
## lines of the first pips, one PackedStringArray each.
static func pips(label: String, count: int, color: Color, value: String, shape: String = "dot", tips: Array = []) -> Dictionary:
	var items: Array[Dictionary] = []
	for index in maxi(count, 0):
		var item := {"shape": shape, "color": color}
		if index < tips.size():
			item["tip"] = PackedStringArray(tips[index])
		items.append(item)
	return pips_of(label, items, value)


static func pips_of(label: String, items: Array[Dictionary], value: String) -> Dictionary:
	return {"label": label, "kind": "pips", "items": items, "value": value}


static func tile(color: Color, fill: bool = true, outline: bool = false, mark: bool = false, tip: PackedStringArray = PackedStringArray()) -> Dictionary:
	var item := {"color": color, "fill": fill, "outline": outline, "mark": mark}
	if not tip.is_empty():
		item["tip"] = tip
	return item


## Tiles in a row; `tick` draws the accent tick after that many tiles (-1 for none).
static func tiles(label: String, items: Array[Dictionary], value: String, tick: int = -1) -> Dictionary:
	return {"label": label, "kind": "tiles", "items": items, "value": value, "tick": tick}


## `tips` holds the hover lines of the first badges, one PackedStringArray each.
static func badges(label: String, items: Array[String], tone: Color, tips: Array = []) -> Dictionary:
	return {"label": label, "kind": "badges", "items": items, "tone": tone, "tips": tips}


## A sparkline of the counts a partition's scaling kept (nodes, busy and target, one sample per
## `step` seconds): the busy count as an area, the nodes as a line, the target as a line in the
## accent.
static func spark(label: String, history: Dictionary, value: String, tip: PackedStringArray = PackedStringArray()) -> Dictionary:
	return {"kind": "spark", "label": label, "nodes": ints(history.get("nodes")), "busy": ints(history.get("busy")), "target": ints(history.get("target")), "value": value, "tip": tip}


static func ints(raw: Variant) -> PackedInt32Array:
	var result := PackedInt32Array()
	if raw is Array:
		for value in raw:
			result.append(int(value) if value is float or value is int else 0)
	return result


## Badges each in its own tone, the `picked` one outlined in the accent; `tips` as for badges();
## `values` what each badge stands for when that is longer than the word drawn.
static func toned_badges(label: String, items: Array[String], tones: Array[Color], tips: Array = [], picked: int = -1, value: String = "", values: Array[String] = []) -> Dictionary:
	var row := {"kind": "badges", "label": label, "items": items, "tone": tones[0] if not tones.is_empty() else Color.WHITE, "tones": tones, "tips": tips, "picked": picked}
	if value:
		row["value"] = value
	if not values.is_empty():
		row["values"] = values
	return row


## A price band against the type in use (the feed's 1 to 5) as a glyph: −− far cheaper, − cheaper,
## = about the same, + dearer, ++ far dearer; "" for no band.
const BANDS := ["", "−−", "−", "=", "+", "++"]
const BAND_WORDS := ["no price known", "far cheaper than now", "cheaper than now", "about the price of now", "dearer than now", "far dearer than now"]


static func band_glyph(band: int) -> String:
	return BANDS[clampi(band, 0, 5)]


static func band_word(band: int) -> String:
	return BAND_WORDS[clampi(band, 0, 5)]


static func dot(label: String, color: Color, text: String, tip: PackedStringArray = PackedStringArray()) -> Dictionary:
	return {"label": label, "kind": "dot", "color": color, "text": text, "tip": tip}


## A span of seconds as a short word: 42s, 10m, 1h02.
static func age(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	if total < 60:
		return "%ds" % total
	if total < 3600:
		return "%dm" % (total / 60)
	return "%dh%02d" % [total / 3600, (total % 3600) / 60]


static func number(gate: Dictionary, key: String) -> int:
	var value: Variant = gate.get(key)
	return int(value) if value is float or value is int else 0


## The badges a gate's flags earn: HOLD with its end, PAUSED.
static func flags_of(gate: Dictionary) -> Array[String]:
	var flags: Array[String] = []
	var hold: Variant = gate.get("hold_until")
	if (hold is float or hold is int) and float(hold) > 0.0:
		flags.append("HOLD until %s" % Topology.clock(float(hold)))
	if gate.get("paused", false) is bool and gate.get("paused", false):
		flags.append("PAUSED")
	return flags


## A slurm partition gate's rows: the slots (busy, idle, coming up to the target tick, the min
## mark; `slot_names` names the hosts holding the first slots), the pending queue (`queue` holds
## the hover lines of the first pending jobs), and the flags when a hold or a pause is on;
## nothing without numbers.
static func slurm_gate(gate: Dictionary, slot_names: PackedStringArray = PackedStringArray(), queue: Array = []) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if gate.is_empty():
		return rows
	var replicas := number(gate, "replicas")
	var target := number(gate, "target")
	var busy := number(gate, "busy")
	var floor_ := number(gate, "min")
	var cap := maxi(number(gate, "max"), maxi(replicas, target))
	var numbers := "target %d · min %d · max %d" % [target, floor_, number(gate, "max")]
	var cells: Array[Dictionary] = []
	for index in cap:
		var cell: Dictionary
		var word: String
		if index < busy:
			cell = tile(Palette.fleet("allocated"))
			word = "busy"
		elif index < replicas:
			cell = tile(Palette.fleet("idle"))
			word = "idle"
		elif index < target:
			cell = tile(COLOR_COMING, false)
			word = "coming up"
		else:
			cell = tile(Color(1, 1, 1, 0.1))
			word = "free"
		cell["mark"] = floor_ > 0 and index == floor_ - 1
		var tip := PackedStringArray(["slot %d of %d · %s" % [index + 1, cap, word]])
		if index < slot_names.size():
			tip.append(slot_names[index])
		tip.append(numbers)
		if cell["mark"]:
			tip.append("the floor's mark")
		cell["tip"] = tip
		cells.append(cell)
	rows.append(tiles("slots", cells, "%d/%d → %d" % [replicas, cap, target], target))
	var pending := number(gate, "pending_jobs")
	var queue_tips := []
	for index in pending:
		var tip := PackedStringArray(["queue %d of %d" % [index + 1, pending]])
		if index < queue.size():
			tip.append_array(PackedStringArray(queue[index]))
		queue_tips.append(tip)
	rows.append(pips("queue", pending, Palette.state("queued"), "%d · %d cpus" % [pending, number(gate, "pending_cpus")] if gate.has("pending_cpus") else str(pending), "dot", queue_tips))
	var flags := flags_of(gate)
	if flags.size() > 0:
		rows.append(badges("", flags, Header.TONES["warn"]))
	return rows

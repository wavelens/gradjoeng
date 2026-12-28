# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CardRows
extends RefCounted
## The rows a fact card draws (FactCard), built here from numbers so the fact models describe a
## body without drawing it: a bar, pips, tiles, badges, or a dot with a word.


static func bar(label: String, share: float, color: Color, value: String) -> Dictionary:
	return {"label": label, "kind": "bar", "share": clampf(share, 0.0, 1.0), "color": color, "value": value}


## `count` pips of one colour; a dot each, or a square (shape "square").
static func pips(label: String, count: int, color: Color, value: String, shape: String = "dot") -> Dictionary:
	var items: Array[Dictionary] = []
	for _index in maxi(count, 0):
		items.append({"shape": shape, "color": color})
	return pips_of(label, items, value)


static func pips_of(label: String, items: Array[Dictionary], value: String) -> Dictionary:
	return {"label": label, "kind": "pips", "items": items, "value": value}


static func tile(color: Color, fill: bool = true, outline: bool = false, mark: bool = false) -> Dictionary:
	return {"color": color, "fill": fill, "outline": outline, "mark": mark}


## Tiles in a row; `tick` draws the accent tick after that many tiles (-1 for none).
static func tiles(label: String, items: Array[Dictionary], value: String, tick: int = -1) -> Dictionary:
	return {"label": label, "kind": "tiles", "items": items, "value": value, "tick": tick}


static func badges(label: String, items: Array[String], tone: Color) -> Dictionary:
	return {"label": label, "kind": "badges", "items": items, "tone": tone}


static func dot(label: String, color: Color, text: String) -> Dictionary:
	return {"label": label, "kind": "dot", "color": color, "text": text}


## A span of seconds as a short word: 42s, 10m, 1h02.
static func age(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	if total < 60:
		return "%ds" % total
	if total < 3600:
		return "%dm" % (total / 60)
	return "%dh%02d" % [total / 3600, (total % 3600) / 60]

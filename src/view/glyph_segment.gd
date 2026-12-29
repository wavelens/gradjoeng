# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name GlyphSegment
extends Control
## A small drawing before a header row's text (a segment's `glyph`): `tiles`, one square per item
## in the item's colour (a pool's hosts by state); `bar`, a stacked bar of shares (the builds by
## state, a disk's fill); `dot`, one disc in a tone (the link); `pips`, one small disc per item (the
## evaluations in flight by phase). An item names a fleet state, a build state or a header tone, and
## the palette gives its colour. Sized to its content, centred on the text's height.

const TILE := 7.0
const GAP := 2.0
const BAR_WIDTH := 44.0
const BAR_HEIGHT := 7.0
const DOT := 3.5
const PIP := 2.5
## The gap after the glyph, before the text.
const TRAIL := 6.0
const MAX_ITEMS := 24
const BAR_BACK := Color(1, 1, 1, 0.12)

var glyph := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func show_glyph(p_glyph: Dictionary) -> void:
	if p_glyph == glyph:
		return
	glyph = p_glyph.duplicate(true)
	custom_minimum_size = measure(glyph)
	queue_redraw()


## The room a glyph takes (its trailing gap included); nothing for an empty one.
static func measure(p_glyph: Dictionary) -> Vector2:
	var count := mini(Array(p_glyph.get("items", [])).size(), MAX_ITEMS)
	match str(p_glyph.get("kind", "")):
		"tiles":
			return Vector2(count * (TILE + GAP) - GAP + TRAIL, TILE) if count > 0 else Vector2.ZERO
		"bar":
			return Vector2(BAR_WIDTH + TRAIL, BAR_HEIGHT)
		"dot":
			return Vector2(DOT * 2.0 + TRAIL, DOT * 2.0)
		"pips":
			return Vector2(count * (PIP * 2.0 + GAP) - GAP + TRAIL, PIP * 2.0) if count > 0 else Vector2.ZERO
	return Vector2.ZERO


## The colour of an item: a fleet state, a build state or a header tone by that name.
static func color_of(name: String) -> Color:
	if Palette.FLEET.has(name):
		return Palette.fleet(name)
	if Palette.STATES.has(name):
		return Palette.state(name)
	return Header.TONES.get(name, Header.TONES["text"])


func _draw() -> void:
	var mid := size.y / 2.0
	match str(glyph.get("kind", "")):
		"tiles":
			var items: Array = glyph.get("items", [])
			for index in mini(items.size(), MAX_ITEMS):
				draw_rect(Rect2(index * (TILE + GAP), mid - TILE / 2.0, TILE, TILE), color_of(str(items[index])))
		"bar":
			draw_rect(Rect2(0.0, mid - BAR_HEIGHT / 2.0, BAR_WIDTH, BAR_HEIGHT), BAR_BACK)
			var x := 0.0
			for part in glyph.get("parts", []):
				var width := BAR_WIDTH * clampf(float(part.get("share", 0.0)), 0.0, 1.0 - x / BAR_WIDTH)
				if width <= 0.0:
					continue
				draw_rect(Rect2(x, mid - BAR_HEIGHT / 2.0, width, BAR_HEIGHT), color_of(str(part.get("state", ""))))
				x += width
		"dot":
			draw_circle(Vector2(DOT, mid), DOT, color_of(str(glyph.get("tone", ""))))
		"pips":
			var items: Array = glyph.get("items", [])
			for index in mini(items.size(), MAX_ITEMS):
				draw_circle(Vector2(PIP + index * (PIP * 2.0 + GAP), mid), PIP, color_of(str(items[index])))

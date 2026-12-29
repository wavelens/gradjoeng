# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BodyEffects
extends RefCounted
## The effect an event plays on the bodies it names, one per class of event: a data table (a new
## class is one row), and what plays now. The overlay draws each effect from its name and
## progress; the body under it keeps its hover and selection. Pure, no nodes.

## class -> {effect, seconds, color}. The effect names are what the overlay knows how to draw.
const TABLE := {
	"drain": {"effect": "dim_shrink", "seconds": 4.0, "color": Color(0.62, 0.62, 0.7)},
	"resume": {"effect": "bloom_ring", "seconds": 3.0, "color": Color(0.55, 0.95, 1.0)},
	"scale-out": {"effect": "bloom_ring", "seconds": 3.5, "color": Color(0.72, 1.0, 0.72)},
	"scale-in": {"effect": "fade_ripple", "seconds": 4.0, "color": Color(0.82, 0.72, 1.0)},
	"retry": {"effect": "orbit_flare", "seconds": 3.0, "color": Color(1.0, 0.85, 0.3)},
	"fail": {"effect": "flash_shake", "seconds": 2.5, "color": Color(1.0, 0.3, 0.3)},
	"ok": {"effect": "pulse", "seconds": 2.5, "color": Color(0.35, 1.0, 0.5)},
	"reload": {"effect": "comet", "seconds": 3.0, "color": Color(1.0, 1.0, 1.0)},
	"info": {"effect": "ping", "seconds": 2.0, "color": Color(0.75, 0.8, 1.0)},
}
## Effects playing at once, at most: the oldest give way.
const MAX_PLAYING := 48


class Playing:
	var kind := ""
	var id := ""
	var cls := "info"
	var effect := "ping"
	var color := Color.WHITE
	var seconds := 2.0
	var started := 0.0
	## The event's seq, so the events panel can light its line while this plays.
	var seq := 0

	func progress(now: float) -> float:
		return clampf((now - started) / seconds, 0.0, 1.0) if seconds > 0.0 else 1.0

	func done(now: float) -> bool:
		return now - started >= seconds


var playing: Array[Playing] = []


static func style_of(cls: String) -> Dictionary:
	return TABLE.get(cls, TABLE["info"])


## Starts the class's effect on a body (replacing one already playing there) and returns it.
func play(cls: String, kind: String, id: String, now: float, seq: int = 0) -> Playing:
	var style := style_of(cls)
	var effect := Playing.new()
	effect.kind = kind
	effect.id = id
	effect.cls = cls if TABLE.has(cls) else "info"
	effect.effect = style["effect"]
	effect.color = style["color"]
	effect.seconds = style["seconds"]
	effect.started = now
	effect.seq = seq
	for index in range(playing.size() - 1, -1, -1):
		if playing[index].kind == kind and playing[index].id == id:
			playing.remove_at(index)
	playing.append(effect)
	while playing.size() > MAX_PLAYING:
		playing.remove_at(0)
	return effect


## Drops what finished.
func tick(now: float) -> void:
	playing = playing.filter(func(effect: Playing) -> bool: return not effect.done(now))


func on(kind: String, id: String) -> Playing:
	for effect in playing:
		if effect.kind == kind and effect.id == id:
			return effect
	return null


## Whether an event's line should be lit: one of its effects still plays.
func line_playing(seq: int) -> bool:
	for effect in playing:
		if effect.seq == seq:
			return true
	return false

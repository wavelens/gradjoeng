# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Palette

const STATES := {
	"created": Color("5a6482"),
	"queued": Color("7882b4"),
	"waiting": Color("7882b4"),
	"evaluating": Color("ffc846"),
	"fetching": Color("ffa03c"),
	"building": Color("3c96ff"),
	"retrying": Color("ff8228"),
	"completed": Color("32f078"),
	"substituted": Color("3ce1eb"),
	"failed": Color("ff3250"),
	"dependency_failed": Color("dc328c"),
	"timeout": Color("ff5a1e"),
	"aborted": Color("8c8c96"),
	"skipped": Color("8c8c96"),
}
const MESSAGES := [
	["log", Color("46ff8c")],
	["cache", Color("5096ff")],
	["known", Color("5096ff")],
	["nar", Color("eb50ff")],
	["job", Color("ffaa32")],
	["credential", Color("ffeb50")],
	["metrics", Color("9696d2")],
]
const TONES := {"good": Color("3cf082"), "bad": Color("ff465a"), "info": Color("aab4dc")}
## The colour of each kind of body where it has no state of its own (the list's glyphs).
const KINDS := {"sun": Color("ff6a3d"), "worker": Color("7fe7ff"), "moon": Color("b5b5ff"), "evaluation": Color("ffc846"), "cache": Color("5096ff"), "beacon": Color("3ce1eb"), "build": Color("aab4dc"), "queue": Color("c8a0ff"), "ship": Color("e2ccff")}
const CPU_GRADIENT := [Color("32f078"), Color("3c96ff"), Color("ff3250")]
const FLEET := {
	"idle": Color("7882b4"),
	"allocated": Color("32f078"),
	"mixed": Color("3ce1eb"),
	"drain": Color("d8f020"),  # yellow-green, apart from the orange of fetching (FleetMoons.DRAIN_COLOR)
	"down": Color("ff3250"),
	"other": Color("8c8c96"),
}

const WORKER := Color("3cdcff")
const CACHE := Color("5a82ff")
const STORE := Color("aa5aff")
const PING := Color("c8e1ff")
const ECHO_GOOD := Color("3cf082")
const ECHO_BAD := Color("ff465a")
const PROGRESS := Color("ffdc78")
const SHARD := Color("ff8cdc")
## The first substituter beacon's colour (the rest of the palette is Substituters.PALETTE).
const SUBSTITUTER := Color("ff9ee0")
const VM_DARK := Color("2a2f45")
const LINK := Color("161e37")
const ATMOSPHERE := Color("4d8cff")
const LINK_PACKET := Color("78c8ff")
## The node planner's lattice and the sun's two rings, a node its plan adds, and one it releases.
const SOLVER := Color("b98cff")
const SOLVER_ADD := Color("5dffb4")
const SOLVER_RELEASE := Color("ffa63d")
## The planner's machinery: its reticle, its wires and the packets on them.
const SOLVER_WIRE := Color("35e0ff")
## The healer's mend, a failure it declined, and its station while it may not act.
const HEALER := Color("9dffd0")
const HEALER_DECLINE := Color("ffb347")
const HEALER_ALARM := Color("ff3d4d")
## The flat view's background and ambient light, and how much saturation and brightness its
## colours keep.
const FLAT_BACKGROUND := Color("14161c")
const FLAT_AMBIENT := Color("c8ccd8")
const FLAT_SATURATION := 0.45
const FLAT_VALUE := 0.8


static func state(name: String) -> Color:
	return STATES.get(name, Color("c8c8d2"))


static func kind(name: String) -> Color:
	return KINDS.get(name, Color("c8c8d2"))


## The flat view's version of a colour: the hue kept for identity, the saturation and the
## brightness cut, the alpha kept.
static func muted(color: Color) -> Color:
	return Color.from_hsv(color.h, color.s * FLAT_SATURATION, clampf(color.v * FLAT_VALUE, 0.0, 1.0), color.a)


static func message(kind: String) -> Color:
	for entry in MESSAGES:
		if kind.contains(entry[0]):
			return entry[1]
	return Color("dcdcff")


## A headline tone: the server's good/bad/info, or an event class's colour (the effects table's).
static func tone(name: String) -> Color:
	if TONES.has(name):
		return TONES[name]
	if BodyEffects.TABLE.has(name):
		return BodyEffects.TABLE[name]["color"]
	return TONES["info"]


## The glyph that leads a headline, for its tone or event class: a tick, a cross, an arrow for a
## drain or a resume, minus and plus for the scaling, a loop for a retry or a reload, a dot
## otherwise.
const MARKERS := {"good": "✓", "ok": "✓", "bad": "✗", "fail": "✗", "drain": "▼", "resume": "▲", "scale-in": "−", "scale-out": "+", "retry": "↻", "reload": "↺", "info": "·"}


static func marker(tone: String) -> String:
	return MARKERS.get(tone, "·")


static func fleet(state: String) -> Color:
	return FLEET.get(state, FLEET["other"])


static func cpu(percent: float) -> Color:
	var position := clampf(percent, 0.0, 100.0) / 100.0 * (CPU_GRADIENT.size() - 1)
	var index := mini(int(position), CPU_GRADIENT.size() - 2)
	return CPU_GRADIENT[index].lerp(CPU_GRADIENT[index + 1], position - index)


static func shade(color: Color, factor: float) -> Color:
	return Color(color.r * factor, color.g * factor, color.b * factor, color.a)

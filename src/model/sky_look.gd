# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SkyLook
extends RefCounted
## How the sky behind the scene looks (`--sky` and the `--sky-*` flags, the `[sky]` section of
## the settings file): a named colour scheme or the user's own colours, and how strong its parts
## are. The same values give the same sky on every run: nothing in it is random.
##
## A scheme is a palette of the celestial sky: the deep `base` everything stands on, the
## nebulae's `accent` and the `edge` of their filaments, the galactic `band` and the `star` tint.
## The colours are the ones meant on the screen; the sky stays far darker than the bodies, the
## comets and the lines in front of it, and the schemes whose hue is one the scene uses for a
## state (red for failures, green for finished builds, amber for evaluations, cyan for workers)
## are darker and greyer than the others so the sky never reads as a state.

## The sky without a flag: the classic one, as it always was. The celestial schemes are asked for
## by name; CELESTIAL is the one whose palette a look falls back on.
const DEFAULT := "classic"
const CELESTIAL := "indigo"
const CLASSIC := "classic"
const PLAIN := "plain"
const SCHEMES := {
	"indigo": {"base": "1c1046", "accent": "5a3cc8", "edge": "b43c96", "band": "98a2e0", "star": "ffffff"},
	"violet": {"base": "22103c", "accent": "8a3cc4", "edge": "c8508c", "band": "c0a4e4", "star": "fff6ff"},
	"teal": {"base": "07222a", "accent": "237a76", "edge": "3c5cb4", "band": "98c8c8", "star": "f2ffff"},
	"ember": {"base": "2a0e10", "accent": "7a2c2a", "edge": "9a5a34", "band": "d8b0a4", "star": "fff4ea"},
	"amber": {"base": "241a08", "accent": "80622e", "edge": "a08a50", "band": "e0d0a8", "star": "fff8e6"},
	"emerald": {"base": "08241a", "accent": "256e54", "edge": "6a9a4a", "band": "a8d4bc", "star": "f2fff6"},
	"silver": {"base": "17181c", "accent": "6c7284", "edge": "9aa0ae", "band": "d0d4e0", "star": "ffffff"},
}
const ALIASES := {"crimson": "ember", "gold": "amber", "mono": "silver", "monochrome": "silver", "none": PLAIN, "flat": PLAIN}
## The plain sky's colour unless `--sky-color` gives one.
const PLAIN_COLOR := "0b0c12"
## The numbers: their flag's key, the range they are held in and the value without a flag.
const KNOBS := {
	"hue": [-1.0, 1.0, 0.0],
	"nebula": [0.0, 2.0, 1.0],
	"band": [0.0, 2.0, 1.0],
	"stars": [0.0, 2.0, 1.0],
	"star-light": [0.0, 2.0, 1.0],
	"twinkle": [0.0, 1.0, 0.5],
}
## How far `hue` 1 turns the palette round the colour wheel (an eighth: indigo to violet-magenta,
## and -1 to blue).
const HUE_TURN := 1.0 / 8.0
## The base stays a background: no brighter and no more vivid than this, whatever colour is given.
const BASE_VALUE := 0.3
const BASE_SATURATION := 0.85
## The twinkle's depth in the shader at `twinkle` 1 and the screen's effects at their strongest.
const TWINKLE_DEPTH := 0.9
const CLASSIC_STARS := 0.4
const CLASSIC_GALAXY := 0.035

var scheme := DEFAULT
## The user's own colours ("" = the scheme's): the base, and the nebulae's accent.
var color := ""
var accent := ""
var hue := 0.0
var nebula := 1.0
var band := 1.0
var stars := 1.0
var star_light := 1.0
var twinkle := 0.5
## What was given and not taken (a name or a colour that is none, a number out of its range),
## one line each, for the console's start-up output.
var notes: Array[String] = []
## Whether a sky was named: a colour given without one asks for a celestial sky to wear it.
var _named := false


## Every name `--sky` takes, the default first.
static func names() -> PackedStringArray:
	return PackedStringArray([CLASSIC] + SCHEMES.keys() + [PLAIN])


## Takes one setting by its key (the flag without `--sky-`; "" or "scheme" for `--sky` itself).
## A value that cannot be taken leaves the setting as it was and adds a note; a number outside
## its range is held to the range, with a note.
func put(key: String, value: String) -> void:
	value = value.strip_edges()
	match key:
		"", "scheme":
			var name := value.to_lower()
			name = ALIASES.get(name, name)
			if SCHEMES.has(name) or name == CLASSIC or name == PLAIN:
				scheme = name
				_named = true
			else:
				notes.append("--sky %s is no sky (%s): keeping %s" % [value, ", ".join(names()), scheme])
		"color", "accent":
			if value.is_empty() or Color.html_is_valid(value) and value.trim_prefix("#").length() in [3, 6]:
				set(key, value.trim_prefix("#").to_lower())
				if value != "" and not _named:
					scheme = CELESTIAL
			else:
				notes.append("--sky-%s %s is no colour (RRGGBB): keeping the scheme's" % [key, value])
		_:
			if not KNOBS.has(key):
				notes.append("--sky-%s is no sky setting" % key)
				return
			var limits: Array = KNOBS[key]
			var number := value.to_float()
			if not value.is_valid_float() or not is_finite(number):
				notes.append("--sky-%s %s is no number (%s to %s): keeping %s" % [key, value, _short(limits[0]), _short(limits[1]), _short(get(key.replace("-", "_")))])
				return
			if number < limits[0] or number > limits[1]:
				notes.append("--sky-%s %s is outside %s to %s: held at %s" % [key, value, _short(limits[0]), _short(limits[1]), _short(clampf(number, limits[0], limits[1]))])
			set(key.replace("-", "_"), clampf(number, limits[0], limits[1]))


## The look from the settings file's values, then the flags' (`[key, value]` pairs in the order
## typed): a flag wins over the file.
static func from(saved: Dictionary, given: Array) -> SkyLook:
	var look := SkyLook.new()
	for key in saved:
		look.put(String(key).replace("_", "-"), str(saved[key]))
	for pair in given:
		look.put(pair[0], pair[1])
	return look


## 0 the celestial sky, 1 the classic one, 2 one plain colour (the shader's `look`).
func kind() -> int:
	return 1 if scheme == CLASSIC else (2 if scheme == PLAIN else 0)


## The colours as meant on the screen: base, accent, edge, band, star. A scheme's own, or
## derived from the user's base (and accent), each turned by `hue`.
func palette() -> Dictionary:
	var named: Dictionary = SCHEMES.get(scheme, SCHEMES[CELESTIAL])
	var colors := {}
	for part in named:
		colors[part] = Color(named[part])
	if color:
		var base := Color(color)
		base = Color.from_hsv(base.h, minf(base.s, BASE_SATURATION), minf(base.v, BASE_VALUE))
		var vivid := clampf(base.s * 1.1, 0.0, 0.7)
		colors["base"] = base
		colors["accent"] = Color.from_hsv(fposmod(base.h + 0.04, 1.0), vivid, 0.72)
		colors["edge"] = Color.from_hsv(fposmod(base.h + 0.14, 1.0), vivid * 0.9, 0.7)
		colors["band"] = Color.from_hsv(base.h, minf(base.s, 0.3), 0.88)
		colors["star"] = Color.WHITE
	if accent:
		var own := Color(accent)
		own = Color.from_hsv(own.h, minf(own.s, 0.8), minf(own.v, 0.8))
		colors["accent"] = own
		colors["edge"] = Color.from_hsv(fposmod(own.h + 0.1, 1.0), own.s * 0.9, minf(own.v * 1.05, 0.8))
	if hue != 0.0:
		for part in ["base", "accent", "edge", "band"]:
			var turned: Color = colors[part]
			colors[part] = Color.from_hsv(fposmod(turned.h + hue * HUE_TURN, 1.0), turned.s, turned.v)
	return colors


## How deep the bright stars breathe with the screen's effects at `screen_fx` (0 with `--calm`).
func twinkle_depth(screen_fx: float) -> float:
	return 0.0 if kind() != 0 else clampf(twinkle * screen_fx, 0.0, 1.0) * TWINKLE_DEPTH


## Whether anything in this sky moves at `screen_fx`: the view then draws it with the shader
## that reads the clock.
func moves(screen_fx: float) -> bool:
	return twinkle_depth(screen_fx) > 0.0 and stars > 0.0 and star_light > 0.0


## The sky shader's parameters for a scene shown at `exposure`: the colours linear and divided
## by the exposure, so the tone mapper lands them near the palette's.
func uniforms(exposure: float, screen_fx: float) -> Dictionary:
	var colors := palette()
	var plain := Color(color if color else PLAIN_COLOR)
	if color:
		plain = Color.from_hsv(plain.h, plain.s, minf(plain.v, BASE_VALUE))
	var base: Color = plain if kind() == 2 else colors["base"]
	return {
		"look": kind(),
		"base_tint": _linear(base, exposure),
		"nebula_tint": _linear(colors["accent"], exposure),
		"edge_tint": _linear(colors["edge"], exposure),
		"band_tint": _linear(colors["band"], exposure),
		"star_tint": Vector3(colors["star"].r, colors["star"].g, colors["star"].b),
		"nebula_gain": nebula,
		"band_gain": band,
		"star_density": stars,
		"star_gain": star_light,
		"twinkle": twinkle_depth(screen_fx),
		"star_light": CLASSIC_STARS * star_light,
		"galaxy_light": CLASSIC_GALAXY * band,
	}


static func _linear(shown: Color, exposure: float) -> Vector3:
	var linear := shown.srgb_to_linear()
	return Vector3(linear.r, linear.g, linear.b) / maxf(exposure, 0.001)


static func _short(number: float) -> String:
	return String.num(number, 2)

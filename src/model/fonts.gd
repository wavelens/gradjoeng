# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Fonts
extends RefCounted
## The console's one typeface: a narrow monospace (Iosevka) when its files are found, else the
## system's monospace. The files are looked for in the directory `GRADJOENG_FONT_DIR` names (the
## Nix package sets it to the upstream release it fetched); the system fallback asks for Iosevka by
## name first, so a machine with it installed gets it without the directory. Loaded once, cached.

const FAMILY := "Iosevka"
const REGULAR := "Iosevka-Regular.ttf"
const BOLD := "Iosevka-Bold.ttf"
## The narrow set of the two faces (the Nix package makes it from them: the same outlines and
## advances at NARROW_WIDTH of their width), drawn with when `width` asks for it and the files
## are there; without them the regular and the bold as they are cut.
const NARROW_REGULAR := "Iosevka-Narrow-Regular.ttf"
const NARROW_BOLD := "Iosevka-Narrow-Bold.ttf"
const NARROW_WIDTH := 0.85
const WIDTHS := ["narrow", "regular"]
const ADVANCE_RUN := 40
const ENV_DIR := "GRADJOENG_FONT_DIR"
## The system faces the fallback asks for, in order.
const FALLBACK := ["Iosevka", "DejaVu Sans Mono", "monospace"]
const SYSTEM_SOURCE := "system monospace"
## How much the regular face is thickened when the bold file is missing.
const EMBOLDEN := 0.8
## The extra glyph spacing of the title face (the panel and band titles).
const TITLE_SPACING := 1

static var _regular: Font
static var _bold: Font
static var _title: Font
static var _source := ""
static var _condensed := false
## The width the console draws its text in (`--font-width`): `narrow`, the default, or
## `regular`. Set before the first text is drawn, or followed by reset().
static var width := "narrow"


## The paths a font file may be at, in the order they are tried.
static func candidates(file: String) -> PackedStringArray:
	var paths := PackedStringArray()
	var directory := OS.get_environment(ENV_DIR)
	if directory:
		paths.append(directory.path_join(file))
	return paths


## The first font file among `paths` that loads: {font, source}, where `source` is its path; with
## none, the system face named by `fallback` and SYSTEM_SOURCE.
static func load_from(paths: PackedStringArray, fallback: PackedStringArray = PackedStringArray(FALLBACK)) -> Dictionary:
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var file := FontFile.new()
		if file.load_dynamic_font(path) == OK and file.get_face_count() > 0:
			return {"font": file, "source": path}
	var system := SystemFont.new()
	system.font_names = fallback
	return {"font": system, "source": SYSTEM_SOURCE}


static func regular() -> Font:
	_load()
	return _regular


static func bold() -> Font:
	_load()
	return _bold


## The title face: bold, letterspaced.
static func title() -> Font:
	_load()
	return _title


## Where the regular face came from: the file's path, or SYSTEM_SOURCE.
static func source() -> String:
	_load()
	return _source


## Whether the narrow face loaded from a file (the layout is measured for it either way).
static func narrow() -> bool:
	return source() != SYSTEM_SOURCE


## What a letter of `font` at `size` advances by in a run of text. One letter measured alone is
## a whole number of pixels, a run is not (the narrow set's letters advance by parts of a
## pixel), so whatever counts letters into a width asks here.
static func advance(font: Font, size: int) -> float:
	return maxf(font.get_string_size("0".repeat(ADVANCE_RUN), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / ADVANCE_RUN, 1.0)


## Whether the faces in use are the narrow set (asked for, and its files found).
static func condensed() -> bool:
	_load()
	return _condensed


## Drops the cache: the next call loads again (tests change the environment between calls).
static func reset() -> void:
	_regular = null
	_bold = null
	_title = null
	_source = ""
	_condensed = false


static func _load() -> void:
	if _regular != null:
		return
	var found := load_from(candidates(NARROW_REGULAR), PackedStringArray()) if width == "narrow" else {"source": SYSTEM_SOURCE}
	_condensed = found["source"] != SYSTEM_SOURCE
	if not _condensed:
		found = load_from(candidates(REGULAR))
	_regular = found["font"]
	_source = found["source"]
	if _source == SYSTEM_SOURCE:
		_bold = _embolden(_regular)
	else:
		var bold_found := load_from(candidates(NARROW_BOLD if _condensed else BOLD), PackedStringArray())
		_bold = bold_found["font"] if bold_found["source"] != SYSTEM_SOURCE else _embolden(_regular)
	var title := FontVariation.new()
	title.base_font = _bold
	title.spacing_glyph = TITLE_SPACING
	_title = title


static func _embolden(base: Font) -> Font:
	var variation := FontVariation.new()
	variation.base_font = base
	variation.variation_embolden = EMBOLDEN
	return variation

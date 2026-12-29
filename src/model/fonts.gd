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


## Drops the cache: the next call loads again (tests change the environment between calls).
static func reset() -> void:
	_regular = null
	_bold = null
	_title = null
	_source = ""


static func _load() -> void:
	if _regular != null:
		return
	var found := load_from(candidates(REGULAR))
	_regular = found["font"]
	_source = found["source"]
	if _source == SYSTEM_SOURCE:
		_bold = _embolden(_regular)
	else:
		var bold_found := load_from(candidates(BOLD), PackedStringArray())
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

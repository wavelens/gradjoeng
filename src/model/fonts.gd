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
## The operator may have files of another face in a directory of their own (`--font-dir`, or
## the directory EXTRA_DIR names): the console then draws every text in that face, as its
## files are cut. It brings none of that face's files and never fetches any. A face is known
## by a word of its files' names (OWN_FACES, in the order they are looked for); among the
## files with that word the regular is the one without a weight's or a slope's word in its
## name (OTHER_CUTS) and the bold the one whose only such word is `bold`, and with the narrow
## width asked for a file with one of CONDENSED_WORDS in its name is taken before one
## without. Without such files the console draws in Iosevka.
const OWN_FACES := ["berkeley"]
const CONDENSED_WORDS := ["condensed", "narrow", "compact"]
const OTHER_CUTS := ["italic", "oblique", "light", "thin", "medium", "semibold", "demibold", "extrabold", "black", "heavy"]
const FACE_FILES := ["ttf", "otf", "woff2", "woff"]
const EXTRA_DIR := "GRADJOENG_EXTRA_FONT_DIR"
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
## The operator's own directory of font files (`--font-dir`; empty: the directory EXTRA_DIR
## names). Set before the first text is drawn, or followed by reset().
static var directory := ""
static var _face_used := "iosevka"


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
			file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_HALF  # a space advances as a letter does at every size, so columns padded with spaces stay aligned (left to itself the engine gives a space whole pixels and a letter parts of one)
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


## The face in use: the operator's own when its files were found (a word of OWN_FACES), else `iosevka`.
static func face_used() -> String:
	_load()
	return _face_used


## The file of the face `wanted` among `names` (the files of a directory): its regular, or its
## bold (`bold`), a condensed one first when `narrow`; "" when there is none. See OWN_FACES.
static func pick(names: PackedStringArray, wanted: String, bold: bool, narrow: bool) -> String:
	var best := ""
	var best_rank := -1
	var sorted := Array(names)
	sorted.sort()
	for file: String in sorted:
		var low := file.to_lower()
		if not low.contains(wanted) or low.get_extension() not in FACE_FILES:
			continue
		var other := false
		for word in OTHER_CUTS:
			other = other or low.contains(word)
		if other or low.contains("bold") != bold:
			continue
		var condensed := false
		for word in CONDENSED_WORDS:
			condensed = condensed or low.contains(word)
		var rank := (2 if condensed == narrow else 0) + (1 if low.get_extension() in ["ttf", "otf"] else 0)
		if rank > best_rank:
			best = file
			best_rank = rank
	return best


## The operator's own directory of font files: the one set, else the one EXTRA_DIR names.
static func extra_directory() -> String:
	return directory if not directory.is_empty() else OS.get_environment(EXTRA_DIR)


## The first face of OWN_FACES the operator's directory has a regular of: {face, regular, bold}
## as loaded fonts (bold null without a bold file), {} when it has none.
static func _own_face() -> Dictionary:
	var from := extra_directory()
	if from.is_empty() or not DirAccess.dir_exists_absolute(from):
		return {}
	var names := DirAccess.get_files_at(from)
	var face := ""
	var regular := ""
	for word: String in OWN_FACES:
		regular = pick(names, word, false, width == "narrow")
		if not regular.is_empty():
			face = word
			break
	if regular.is_empty():
		return {}
	var found := load_from(PackedStringArray([from.path_join(regular)]), PackedStringArray())
	if found["source"] == SYSTEM_SOURCE:
		return {}
	var bold_file := pick(names, face, true, width == "narrow")
	var bold_found := load_from(PackedStringArray([from.path_join(bold_file)]), PackedStringArray()) if not bold_file.is_empty() else {"source": SYSTEM_SOURCE}
	return {"face": face, "regular": found["font"], "source": found["source"], "bold": bold_found["font"] if bold_found["source"] != SYSTEM_SOURCE else null}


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
	_face_used = "iosevka"


static func _load() -> void:
	if _regular != null:
		return
	var own := _own_face()
	if not own.is_empty():
		_face_used = own["face"]
		_regular = own["regular"]
		_source = own["source"]
		_bold = own["bold"] if own["bold"] != null else _embolden(_regular)
		_condensed = true  # the operator's files are drawn as they are cut: nothing narrows them, here or on the planner's screens
		var own_title := FontVariation.new()
		own_title.base_font = _bold
		own_title.spacing_glyph = TITLE_SPACING
		_title = own_title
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

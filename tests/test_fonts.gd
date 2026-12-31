# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const LINE := "12-27 1:05AM  watch    build 123 retried on node-3 after the scheduler lost its lease for a while and came back"


func test_a_missing_file_falls_back_to_the_system_monospace() -> void:
	var found := Fonts.load_from(PackedStringArray(["res://nowhere/%s" % Fonts.REGULAR, "/nonexistent/%s" % Fonts.REGULAR]))
	equal(found["source"], Fonts.SYSTEM_SOURCE)
	check(found["font"] is SystemFont, "the fallback is a system face")
	equal((found["font"] as SystemFont).font_names, PackedStringArray(Fonts.FALLBACK), "asked for by name, the narrow family first")
	check(found["font"].get_height(12) > 0.0, "the fallback measures")


func test_the_narrow_face_loads_from_the_font_directory_when_it_is_there() -> void:
	Fonts.reset()
	if Fonts.face_used() != "iosevka":
		print("  (%s holds a face of the operator's own: the console's own face is not covered in this run)" % Fonts.EXTRA_DIR)
		return
	var paths := Fonts.candidates(Fonts.REGULAR)
	var present := false
	for path in paths:
		present = present or FileAccess.file_exists(path)
	Fonts.reset()
	if not present:
		check(not Fonts.narrow(), "without the files the console draws in the system face")
		equal(Fonts.source(), Fonts.SYSTEM_SOURCE)
		print("  (%s not set to a directory with %s: the file load is not covered here)" % [Fonts.ENV_DIR, Fonts.REGULAR])
		return
	check(Fonts.narrow(), "the file loaded: " + Fonts.source())
	check(Fonts.regular() is FontFile, "the regular face is the file")
	check(Fonts.source().ends_with(Fonts.NARROW_REGULAR if Fonts.condensed() else Fonts.REGULAR), "the source names the file")
	check(Fonts.bold() is FontFile or Fonts.bold() is FontVariation, "the bold face is the bold file or the regular thickened")
	check(Fonts.title() is FontVariation, "the title face is a variation of the bold")
	var regular := Fonts.regular()
	var wide := regular.get_string_size("W", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var narrow := regular.get_string_size("i", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	near(wide, narrow, 0.01, "monospace: every glyph has the same advance")
	check(wide <= 12.0 * 0.55, "narrow: at most 0.55 em wide (%.2f)" % wide)


func test_wrapped_lines_measured_in_the_face_fit_the_width_and_hang_aligned() -> void:
	Fonts.reset()
	var font := Fonts.regular()
	var size := 12
	var measure := func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var indent := 23
	var width := 60.0 * Fonts.advance(font, size)  # sixty letters wide, whatever the face
	var lines := TextWrap.wrap(LINE, width, indent, measure)
	check(lines.size() >= 3, "the line wraps at %.0f px (%d lines)" % [width, lines.size()])
	var column: float = measure.call(" ".repeat(indent))
	var text_column: float = measure.call(LINE.left(indent))
	near(column, text_column, 0.5, "the hanging indent is as wide as the columns it hangs under: a space advances as a letter does")
	for index in lines.size():
		check(measure.call(lines[index]) <= width, "line %d fits the width: '%s'" % [index, lines[index]])
		if index > 0:
			check(lines[index].begins_with(" ".repeat(indent)) and lines[index][indent] != " ", "line %d hangs under the text column" % index)
	var words := PackedStringArray()
	for line in lines:
		for word in line.split(" ", false):
			words.append(word)
	equal(" ".join(words), " ".join(LINE.split(" ", false)), "no word is broken or lost")


func test_the_narrow_set_is_drawn_with_when_asked_for_and_there_and_the_regular_else() -> void:
	var present := false
	for path in Fonts.candidates(Fonts.NARROW_REGULAR):
		present = present or FileAccess.file_exists(path)
	var regular_there := false
	for path in Fonts.candidates(Fonts.REGULAR):
		regular_there = regular_there or FileAccess.file_exists(path)
	equal([Fonts.width, Fonts.WIDTHS], ["narrow", ["narrow", "regular"]], "narrow unless asked")
	Fonts.reset()
	if Fonts.face_used() != "iosevka":
		print("  (%s holds a face of the operator's own: the console's narrow set is not covered in this run)" % Fonts.EXTRA_DIR)
		return
	Fonts.width = "regular"
	Fonts.reset()
	check(not Fonts.condensed() and not Fonts.source().ends_with(Fonts.NARROW_REGULAR), "asked for the regular width: the regular face (%s)" % Fonts.source())
	var regular_advance := Fonts.regular().get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var regular_bold := Fonts.bold().get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	Fonts.width = "narrow"
	Fonts.reset()
	equal(Fonts.condensed(), present, "the narrow set when its files are there")
	if not present:
		print("  (%s holds no %s: the narrow set is not covered here; the console draws the regular width)" % [Fonts.ENV_DIR, Fonts.NARROW_REGULAR])
		return
	check(Fonts.source().ends_with(Fonts.NARROW_REGULAR) and Fonts.bold() is FontFile and Fonts.title() is FontVariation, "regular, bold and title from the narrow set")
	if regular_there:
		near(Fonts.regular().get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x / regular_advance, Fonts.NARROW_WIDTH, 0.03, "the narrow set's advance is NARROW_WIDTH of the regular's")
		near(Fonts.bold().get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x / regular_bold, Fonts.NARROW_WIDTH, 0.03, "and the bold's")
	near(Fonts.regular().get_string_size("W", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, Fonts.regular().get_string_size("i", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 0.01, "still monospace")
	near(Fonts.regular().get_height(12), Fonts.regular().get_height(12), 0.01)


func test_a_face_of_the_operators_own_is_found_by_its_files_names_and_iosevka_stands_in_without_them() -> void:
	var cut := PackedStringArray(["BerkeleyMono-UltraCondensed.ttf", "BerkeleyMono-Bold-UltraCondensed.ttf", "BerkeleyMono-Light-UltraCondensed.ttf", "BerkeleyMono-Oblique-UltraCondensed.ttf",
		"BerkeleyMono-Bold-Oblique-UltraCondensed.ttf", "BerkeleyMono-Light-Oblique-UltraCondensed.ttf", "Other-Regular.ttf", "berkeley-notes.txt"])
	equal([Fonts.pick(cut, "berkeley", false, true), Fonts.pick(cut, "berkeley", true, true)], ["BerkeleyMono-UltraCondensed.ttf", "BerkeleyMono-Bold-UltraCondensed.ttf"], "the regular and the bold, never a light or a slanted cut")
	var names := PackedStringArray(["BerkeleyMono-Regular.woff2", "BerkeleyMono-Bold.woff2", "BerkeleyMono-Italic.woff2", "BerkeleyMono-BoldItalic.woff2", "BerkeleyMonoCondensed-Regular.ttf", "BerkeleyMonoCondensed-Bold.ttf"])
	equal([Fonts.pick(names, "berkeley", false, true), Fonts.pick(names, "berkeley", true, true)], ["BerkeleyMonoCondensed-Regular.ttf", "BerkeleyMonoCondensed-Bold.ttf"], "the narrow width: the condensed files first")
	equal([Fonts.pick(names, "berkeley", false, false), Fonts.pick(names, "berkeley", true, false)], ["BerkeleyMono-Regular.woff2", "BerkeleyMono-Bold.woff2"], "the regular width: the files that are not condensed")
	equal([Fonts.pick(PackedStringArray(["BerkeleyMono-Regular.woff2"]), "berkeley", false, true), Fonts.pick(PackedStringArray(["BerkeleyMono-Regular.woff2"]), "berkeley", true, true)], ["BerkeleyMono-Regular.woff2", ""],
		"only one cut: that one at either width; no bold file: none")
	equal([Fonts.pick(PackedStringArray(), "berkeley", false, true), Fonts.pick(PackedStringArray(["Other-Regular.ttf"]), "berkeley", false, true)], ["", ""], "no file of the face: none")
	Fonts.directory = "/nonexistent/fonts"
	Fonts.reset()
	equal([Fonts.face_used(), Fonts.regular() != null], ["iosevka", true], "a directory without the face's files: Iosevka (or the system's face) stands in")
	Fonts.directory = ""
	Fonts.reset()
	var own := Fonts.extra_directory()
	if own.is_empty() or Fonts.pick(DirAccess.get_files_at(own), "berkeley", false, true).is_empty():
		equal(Fonts.face_used(), "iosevka")
		print("  (%s names no directory with a face of the operator's own: drawing in one is not covered here)" % Fonts.EXTRA_DIR)
		return
	equal([Fonts.face_used(), Fonts.condensed(), Fonts.regular() is FontFile, Fonts.bold() is FontFile], ["berkeley", true, true, true], "the operator's face, as its files are cut")
	near(Fonts.regular().get_string_size("W", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, Fonts.regular().get_string_size("i", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, 0.01, "monospace")

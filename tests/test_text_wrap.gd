# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const LINE := "12-27 1:05AM [watch]   build 123 retried on node-3 after the scheduler lost its lease for a while"


func test_breaks_at_spaces_only_and_hangs_the_rest_under_the_text_column() -> void:
	var lines := TextWrap.wrap(LINE, 44.0, 23)
	check(lines.size() >= 3, "the line wraps")
	equal(lines[0], "12-27 1:05AM [watch]   build 123 retried on", "the column spaces of the first line stay")
	for index in range(1, lines.size()):
		check(lines[index].begins_with(" ".repeat(23)) and lines[index][23] != " ", "line %d hangs under the text column: '%s'" % [index, lines[index]])
		check(lines[index].length() <= 44, "line %d fits: '%s'" % [index, lines[index]])
	var words := PackedStringArray()
	for line in lines:
		for word in line.split(" ", false):
			words.append(word)
	equal(" ".join(words), " ".join(LINE.split(" ", false)), "no word is broken or lost")


func test_a_word_wider_than_the_width_stands_alone_and_short_text_stays_one_line() -> void:
	var lines := TextWrap.wrap("a bbbbbbbbbbbbbbbbbbbb c", 10.0, 2)
	equal(lines, PackedStringArray(["a", "  bbbbbbbbbbbbbbbbbbbb", "  c"]))
	equal(TextWrap.wrap("short line", 40.0, 5), PackedStringArray(["short line"]))
	equal(TextWrap.wrap("", 40.0, 5), PackedStringArray([""]))
	equal(TextWrap.wrap("no width given", 0.0, 5), PackedStringArray(["no width given"]))
	equal(TextWrap.join(PackedStringArray(["a", "b"])), "a\nb")


func test_an_indent_too_wide_for_the_width_is_dropped_and_the_measure_is_the_callers() -> void:
	equal(TextWrap.wrap("one two three four", 9.0, 8), PackedStringArray(["one two", "three", "four"]), "8 of 9 columns of indent would leave no room")
	var wide := func(text: String) -> float: return float(text.length()) * 2.0
	equal(TextWrap.wrap("one two three", 10.0, 0, wide), PackedStringArray(["one", "two", "three"]), "measured in the caller's unit")

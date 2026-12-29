# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TextWrap
extends RefCounted
## Word-wraps a feed line into a width: a line breaks at spaces only, never inside a word (a word
## wider than the width stands alone on its line and overflows), the runs of spaces that align the
## columns of the first line are kept, and every line after the first hangs under the first line's
## text column (`indent` spaces), so a timestamp, tag or kind column stays aligned. `measure(text)`
## gives a text's width in the caller's unit (characters when not given). Pure.

## A hanging indent wider than this share of the width is dropped: the text would not fit under it.
const INDENT_SHARE := 0.6


static func length(text: String) -> float:
	return float(text.length())


static func wrap(text: String, width: float, indent: int = 0, measure: Callable = length) -> PackedStringArray:
	var lines := PackedStringArray()
	if width <= 0.0 or text.is_empty():
		lines.append(text)
		return lines
	var pad := " ".repeat(maxi(indent, 0))
	if pad and measure.call(pad + "x") > width * INDENT_SHARE:
		pad = ""
	var current := ""
	var at := 0
	while at < text.length():
		var start := at
		while at < text.length() and text[at] == " ":
			at += 1
		var spaces := text.substr(start, at - start)
		start = at
		while at < text.length() and text[at] != " ":
			at += 1
		var word := text.substr(start, at - start)
		if word.is_empty():
			break
		if current.is_empty():
			current = (spaces if lines.is_empty() else "") + word
			continue
		var candidate := current + spaces + word
		if measure.call(candidate) <= width:
			current = candidate
		else:
			lines.append(current)
			current = pad + word
	if not current.is_empty() or lines.is_empty():
		lines.append(current)
	return lines


static func join(lines: PackedStringArray) -> String:
	return "\n".join(lines)

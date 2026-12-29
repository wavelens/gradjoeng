# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name TextWindow
extends RefCounted
## A bounded window on a text held elsewhere whole (a log the bridge spools, a control's answer the
## server keeps): the characters `from` .. `from + text.length()` of it, `total` characters long so
## far, the first `head` of them no longer served. Documents land by range: one that carries the
## held text on at either end extends it, one that overlaps it is merged (the document's text
## wins), one apart from it starts the window over. Trimming keeps one end within a size. Pure,
## so the pane's paging logic is testable without a layout.

var from := 0
var text := ""
var total := 0
var head := 0
var done := false
var error := ""


func end() -> int:
	return from + text.length()


func is_empty() -> bool:
	return text.is_empty()


## Whether the text has characters before the window that can still be read.
func has_earlier() -> bool:
	return from > head


## Whether the text goes on after the window.
func has_later() -> bool:
	return end() < total


func reset() -> void:
	from = 0
	text = ""
	total = 0
	head = 0
	done = false
	error = ""


## A document lands: `from` and `text` say where its text sits, `cursor` (a log) or `chars` (an
## answer) how long the whole is, `head` what the server cut from the front. Returns what happened
## to the held text: "append", "prepend", "merge", "reset" (or "none" for an empty document that
## changed nothing but the counts).
func take(document: Dictionary) -> String:
	var start := int(document.get("from", 0))
	var piece := str(document.get("text", ""))
	var stop := start + piece.length()
	total = maxi(int(document.get("cursor", document.get("chars", maxi(total, stop)))), 0)
	head = int(document.get("head", 0))
	done = bool(document.get("done", false))
	error = str(document.get("error", ""))
	if piece.is_empty():
		if text.is_empty():
			from = start
		return "none"
	if text.is_empty() or start > end() or stop < from:
		text = piece
		from = start
		return "reset"
	if start == end():
		text += piece
		return "append"
	if stop == from:
		text = piece + text
		from = start
		return "prepend"
	var left := text.substr(0, start - from) if start > from else ""
	var right := text.substr(stop - from) if stop < end() else ""
	text = left + piece + right
	from = mini(from, start)
	return "merge"


## Keeps the window within `size` characters: the newest when `keep_end`, from a line start when
## one falls inside the first line cut; else the oldest, to a line end. Returns the text cut.
func trim(size: int, keep_end: bool) -> String:
	if text.length() <= size:
		return ""
	var cut := ""
	if keep_end:
		var at := text.length() - size
		var line := text.find("\n", at)
		if line >= 0 and line + 1 < text.length():
			at = line + 1
		cut = text.substr(0, at)
		text = text.substr(at)
		from += at
	else:
		var at := size
		var line := text.rfind("\n", at)
		if line > 0:
			at = line + 1
		cut = text.substr(at)
		text = text.substr(0, at)
	return cut


## The range to ask for before the window: [from - chunk, from) lifted to the head.
func earlier(chunk: int) -> Array:
	var start := maxi(head, from - chunk)
	return [start, from - start]


## The range to ask for after the window: [end, end + chunk) within the total.
func later(chunk: int) -> Array:
	return [end(), mini(chunk, total - end())]

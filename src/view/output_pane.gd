# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name OutputPane
extends VBoxContainer
## The whole text of one thing in a scrolled box of its own under a body's card: a picked build's
## log as it grows. The caption row is a state tile (live, done, error), the name and the line
## count; `[` and `]` page the box, which follows the end while the text grows until paged up.
## Escape codes are stripped; only the newest KEEP characters are laid out (the count says when
## the oldest were cut).

const HEIGHT := 170.0
const PAGE_OVERLAP := 12.0
const TILE := 8.0
## Width kept for the line count beside the caption.
const COUNT_WIDTH := 104.0
## Characters of a text laid out at most (a Label with more gets slow).
const KEEP := 65536
const STATES := {"live": Color("8fd3ff"), "done": Color("7fe08f"), "error": Color("ff5d5d")}
const ANSI := "\\x1b\\[[0-9;?]*[ -/]*[@-~]"

var caption_label := Label.new()
var count_label := Label.new()
var body := Label.new()
var state := ""
var _scroll := ScrollContainer.new()
var _tile := ColorRect.new()
## Whether the box follows the end of a growing text (until paged up).
var _follow := true
## Frames left in which the box is pinned to the end (the layout lands a frame after the text).
var _stick := 0


func _init() -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_tile.custom_minimum_size = Vector2(TILE, TILE)
	_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_tile)
	_style(caption_label, 9, FactCard.ACCENT, true)
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.max_lines_visible = 1
	caption_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(caption_label)
	_style(count_label, 9, FactCard.DIM)
	count_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	count_label.custom_minimum_size = Vector2(COUNT_WIDTH, 0.0)
	row.add_child(count_label)
	add_child(row)
	_scroll.custom_minimum_size = Vector2(0.0, HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_stylebox_override("panel", BodyPanel.box(Color(0.0, 0.0, 0.0, 0.35), Color(1, 1, 1, 0.12)))
	add_child(_scroll)
	_style(body, 9, FactCard.TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)
	visible = false


func _process(_delta: float) -> void:
	if _stick > 0:
		_stick -= 1
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


static func _style(label: Label, size: int, color: Color, bold: bool = false) -> void:
	label.add_theme_font_override("font", Hud.monospace(bold))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## A text without its escape codes and carriage returns.
static func plain(text: String) -> String:
	return RegEx.create_from_string(ANSI).sub(text, "", true).replace("\r", "")


static func line_count(text: String) -> int:
	if text.is_empty():
		return 0
	return text.count("\n") + (0 if text.ends_with("\n") else 1)


## The newest KEEP characters of a text, from a line start; [text, cut].
static func newest(text: String) -> Array:
	if text.length() <= KEEP:
		return [text, false]
	var kept := text.substr(text.length() - KEEP)
	var line := kept.find("\n")
	return [kept.substr(line + 1) if line >= 0 else kept, true]


## Shows a text under a caption: `state_` is live, done or error; `note` joins the count.
func show_text(caption: String, text: String, state_: String, note: String = "") -> void:
	caption_label.text = caption
	caption_label.tooltip_text = caption
	state = state_
	_tile.color = STATES.get(state_, FactCard.TEXT)
	var shown: Array = newest(plain(text))
	body.text = shown[0]
	var lines := line_count(shown[0])
	var words := PackedStringArray(["%d line%s" % [lines, "" if lines == 1 else "s"]])
	if note:
		words.append(note)
	if shown[1]:
		words.append("oldest cut")
	count_label.text = " · ".join(words)
	visible = true
	if _follow:
		_stick = 3


func clear() -> void:
	body.text = ""
	caption_label.text = ""
	count_label.text = ""
	state = ""
	_follow = true
	visible = false


## Pages the box (`[` up, `]` down); paging up stops the box following the end, paging to the end
## resumes it. True when the pane shows.
func page(direction: int) -> bool:
	if not visible:
		return false
	var step := maxf(HEIGHT - PAGE_OVERLAP, PAGE_OVERLAP)
	var bar := _scroll.get_v_scroll_bar()
	var target := clampf(_scroll.scroll_vertical + direction * step, 0.0, maxf(0.0, bar.max_value - bar.page))
	_scroll.scroll_vertical = int(target)
	_follow = direction > 0 and target >= bar.max_value - bar.page - 1.0
	_stick = 0
	return true

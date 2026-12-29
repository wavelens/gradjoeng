# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name OutputPane
extends VBoxContainer
## The whole text of one thing in a scrolled box of its own under a body's card: a picked build's
## log as it grows. The caption row is a state tile (live, done, error), the name, the line count,
## two clipboard glyphs that copy the whole text or the page in view, and the follow toggle
## (FollowButton): lit, the box follows the end as the text grows; scrolling up (the wheel, `[`, a
## page up) holds the view and switches it off, scrolling back to the bottom (the wheel, `]` to
## the end) switches it on again, as does a click on it or its key.
## Escape codes are stripped; only the newest KEEP characters are laid out (the count says when
## the oldest were cut). A held view stays put as lines come in: when the oldest are cut above
## it, the box moves up by exactly their height (a hidden label styled like the body measures
## them at its width), so the line being read does not slide.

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
## The header's copy buttons: the whole text, the visible page.
var copy_all := CopyButton.new()
var copy_page := CopyButton.new()
var follow_button := FollowButton.new()
var state := ""
## Characters of the whole text before the shown one (what `newest` cut), for the held view.
var _from := 0
var _scroll := ScrollContainer.new()
## A hidden label styled like the body, for the height of a text at the body's width.
var _ruler := Label.new()
var _tile := ColorRect.new()
## Whether the box follows the end of a growing text (until scrolled up).
var follow := true
## Frames left in which the box is pinned to the end (the layout lands a frame after the text).
var _stick := 0
## True while the pane itself moves the scroll (pinning), so the move is not read as the user's.
var _pinning := false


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
	copy_all.what = "the whole output"
	copy_all.text_of = func() -> String: return body.text
	copy_all.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy_all)
	copy_page.what = "the visible page"
	copy_page.text_of = page_text
	copy_page.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy_page)
	follow_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	follow_button.toggled.connect(set_follow)
	row.add_child(follow_button)
	add_child(row)
	_scroll.custom_minimum_size = Vector2(0.0, HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_stylebox_override("panel", BodyPanel.box(Color(0.0, 0.0, 0.0, 0.35), Color(1, 1, 1, 0.12)))
	add_child(_scroll)
	_style(body, 9, FactCard.TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)
	_scroll.get_v_scroll_bar().value_changed.connect(scrolled)
	_style(_ruler, 9, FactCard.TEXT)
	_ruler.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_ruler.visible = false
	add_child(_ruler)
	visible = false


func _process(_delta: float) -> void:
	if _stick > 0:
		_stick -= 1
		_pinning = true
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
		_pinning = false


## Whether a scroll at `value` shows the end: within a pixel of the last page (or everything fits).
static func at_end(value: float, max_value: float, page: float) -> bool:
	return value >= max_value - page - 1.0


## The scroll moved (the wheel, the bar, a key): the view follows while it shows the end and
## holds once scrolled up; a move the pane made itself (pinning) is not read. The bar's own
## range unless given.
func scrolled(value: float, max_value: float = -1.0, page: float = -1.0) -> void:
	if _pinning:
		return
	var bar := _scroll.get_v_scroll_bar()
	set_follow(at_end(value, bar.max_value if max_value < 0.0 else max_value, bar.page if page < 0.0 else page), false)


## Follows the end (pinning the box to it when `pin`) or holds the view; the toggle shows it.
func set_follow(on: bool, pin: bool = true) -> void:
	follow = on
	_stick = 3 if on and pin else 0
	follow_button.set_on(on)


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


## The text cut from the top of the shown text between two showings of a growing text: the old
## shown text began `old_from` characters into the whole, the new one `new_from`; "" when
## nothing was cut, or when the new text does not carry the old one on (another text, or one
## that started over), so a held view has nothing to move over.
static func cut_between(old_body: String, old_from: int, new_body: String, new_from: int) -> String:
	var cut := new_from - old_from
	if cut <= 0 or cut > old_body.length() or not new_body.begins_with(old_body.substr(cut)):
		return ""
	return old_body.substr(0, cut)


## The height the body gives a text's wrapped lines at its width (a trailing newline ends the
## last line, it is not one more): the ruler lays the text out with one more line and measures.
func text_height(text: String) -> float:
	if text.is_empty():
		return 0.0
	var measured := text.substr(0, text.length() - 1) if text.ends_with("\n") else text
	return _ruler_height(measured + "\nz") - _ruler_height("z")


func _ruler_height(text: String) -> float:
	_ruler.size = Vector2(maxf(body.size.x, 1.0), 0.0)
	_ruler.text = text
	return _ruler.get_minimum_size().y


## Moves a held view up by `pixels` (the height of the lines cut above it), so that what it
## shows stays put; the move is the pane's own, not read as a scroll.
func hold_over(pixels: float) -> void:
	if pixels <= 0.0:
		return
	_pinning = true
	_scroll.scroll_vertical = maxi(_scroll.scroll_vertical - int(roundf(pixels)), 0)
	_pinning = false


## Shows a text under a caption: `state_` is live, done or error; `note` joins the count. A held
## view moves up by what `newest` cut above it since the last showing.
func show_text(caption: String, text: String, state_: String, note: String = "") -> void:
	caption_label.text = caption
	caption_label.tooltip_text = caption
	state = state_
	_tile.color = STATES.get(state_, FactCard.TEXT)
	var whole := plain(text)
	var shown: Array = newest(whole)
	var text_shown: String = shown[0]
	var from := whole.length() - text_shown.length()
	var cut := cut_between(body.text, _from, text_shown, from) if visible else ""
	body.text = text_shown
	_from = from
	var lines := line_count(shown[0])
	var words := PackedStringArray(["%d line%s" % [lines, "" if lines == 1 else "s"]])
	if note:
		words.append(note)
	if shown[1]:
		words.append("oldest cut")
	count_label.text = " · ".join(words)
	visible = true
	if follow:
		_stick = 3
	elif not cut.is_empty():
		hold_over(text_height(cut))


func clear() -> void:
	body.text = ""
	_from = 0
	caption_label.text = ""
	count_label.text = ""
	state = ""
	set_follow(true, false)
	visible = false


## The lines in view: those whose wrapped height (text_height) meets the box's window from `top`
## (the scroll's place when negative) down HEIGHT; the end of a followed log is its tail.
func page_text(top: float = -1.0) -> String:
	var text := body.text
	if text.is_empty():
		return ""
	if top < 0.0:
		top = float(_scroll.scroll_vertical)
	var bottom := top + HEIGHT
	var y := 0.0
	var kept := PackedStringArray()
	for line in text.split("\n"):
		var height := maxf(text_height(line), 1.0)
		if y + height > top and y < bottom:
			kept.append(line)
		y += height
		if y >= bottom:
			break
	return "\n".join(kept)


## The first line in view (the page's first), as a held view's check.
func top_line() -> String:
	return page_text().get_slice("\n", 0)


## Pages the box (`[` up, `]` down); paging up stops the box following the end, paging to the end
## resumes it. True when the pane shows.
func page(direction: int) -> bool:
	if not visible:
		return false
	var step := maxf(HEIGHT - PAGE_OVERLAP, PAGE_OVERLAP)
	var bar := _scroll.get_v_scroll_bar()
	var target := clampf(_scroll.scroll_vertical + direction * step, 0.0, maxf(0.0, bar.max_value - bar.page))
	_pinning = true
	_scroll.scroll_vertical = int(target)
	_pinning = false
	set_follow(direction > 0 and at_end(target, bar.max_value, bar.page), false)
	return true


## The follow key: follows the end again (pinned), or holds the view when it followed. True when
## the pane shows.
func toggle_follow() -> bool:
	if not visible:
		return false
	set_follow(not follow)
	return true

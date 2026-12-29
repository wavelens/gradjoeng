# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name OutputPane
extends VBoxContainer
## The output pane of the controls panel: one thing's text in a scrolled box of its own, through a
## window on it (TextWindow). A highlighted build's log as it grows (the bridge spools it whole and
## serves windows), or the whole answer of the control fired last (the server keeps it and serves
## windows). The caption row is a state tile (live, done, failed, an answer), the name, the marks
## (▲ more above the window, ▼ more below), the line count, the copy buttons and the follow toggle
## (FollowButton): lit, the box follows the end as the text grows; scrolling up (the wheel, `[`, a
## page up) holds the view and switches it off, scrolling back to the bottom (the wheel, `]` to the
## end) switches it on again, as does a click on it or its key. Escape codes are stripped. Only
## WINDOW_MAX characters are laid out: nearing the top of the window asks the source for the CHUNK
## before it (`chunk_wanted`), which is laid in above and the view moved down by its height, so the
## line being read stays put; nearing the bottom of a window short of the end asks for the chunk
## after it. A held view stays put as lines come in: when the oldest are cut above it, the box moves
## up by exactly their height (a hidden label styled like the body measures them at its width).
## The band beside the box draws the window's place in the whole text and the page's in the window.

signal chunk_wanted(from: int, limit: int)

const HEIGHT := 170.0
const PAGE_OVERLAP := 12.0
const TILE := 8.0
## Width kept for the line count beside the caption.
const COUNT_WIDTH := 104.0
## Characters of a text laid out at most (a Label with more gets slow).
const WINDOW_MAX := 65536
## Characters asked for at a time when the view nears an edge of the window.
const CHUNK := 24576
## Pixels from the window's edge at which the next chunk is asked.
const EDGE := 2.0 * HEIGHT
const BAND_WIDTH := 5.0
const STATES := {"live": Color("8fd3ff"), "done": Color("7fe08f"), "error": Color("ff5d5d"), "answer": Color("e6e6f5")}
const ANSI := "\\x1b\\[[0-9;?]*[ -/]*[@-~]"
## The `from` asked for the newest window (the source serves its end).
const NEWEST := -1

var caption_label := Label.new()
var count_label := Label.new()
var body := Label.new()
## The header's copy buttons: the held text, the visible page.
var copy_all := CopyButton.new()
var copy_page := CopyButton.new()
var follow_button := FollowButton.new()
var state := ""
## The window on the shown text (raw: the body shows it plain).
var window := TextWindow.new()
## What the text is (the console routes `chunk_wanted` by it): {"kind": "log"} or {"kind": "result", "seq"}.
var source := {}
## The marks beside the caption: more above the window, more below.
var above_mark := Label.new()
var below_mark := Label.new()
var _scroll := ScrollContainer.new()
## A hidden label styled like the body, for the height of a text at the body's width.
var _ruler := Label.new()
var _tile := ColorRect.new()
var _band := Control.new()
## Whether the box follows the end of a growing text (until scrolled up).
var follow := true
## Frames left in which the box is pinned to the end (the layout lands a frame after the text).
var _stick := 0
## True while the pane itself moves the scroll (pinning), so the move is not read as the user's.
var _pinning := false
## The `from` of the chunk asked and not landed yet (-2: none in flight).
var _asked := -2
## Pixels the view moves down once the layout holds a chunk laid in above it, and the content
## height that shows it does; frames left to wait for it.
var _shift := 0.0
var _shift_floor := 0.0
var _shift_frames := 0


func _init() -> void:
	add_theme_constant_override("separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_tile.custom_minimum_size = Vector2(TILE, TILE)
	_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_tile)
	ControlsPanel._style(caption_label, 9, DetectionOverlay.ACCENT, true)
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.max_lines_visible = 1
	caption_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(caption_label)
	for mark in [above_mark, below_mark]:
		ControlsPanel._style(mark, 9, DetectionOverlay.ACCENT)
		mark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mark.visible = false
		row.add_child(mark)
	above_mark.text = "▲"
	above_mark.tooltip_text = "more above: scroll up to read it"
	below_mark.text = "▼"
	below_mark.tooltip_text = "more below: scroll down to read it"
	ControlsPanel._style(count_label, 9, ControlsPanel.DIM)
	count_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	count_label.custom_minimum_size = Vector2(COUNT_WIDTH, 0.0)
	row.add_child(count_label)
	copy_all.what = "the held output"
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
	var boxes := HBoxContainer.new()
	boxes.add_theme_constant_override("separation", 2)
	_scroll.custom_minimum_size = Vector2(0.0, HEIGHT)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_stylebox_override("panel", ControlsPanel._box(Color(0.0, 0.0, 0.0, 0.35), Color(1, 1, 1, 0.12)))
	boxes.add_child(_scroll)
	_band.custom_minimum_size = Vector2(BAND_WIDTH, HEIGHT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.draw.connect(_draw_band)
	boxes.add_child(_band)
	add_child(boxes)
	ControlsPanel._style(body, 9, ControlsPanel.TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(body)
	_scroll.get_v_scroll_bar().value_changed.connect(scrolled)
	ControlsPanel._style(_ruler, 9, ControlsPanel.TEXT)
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
		_band.queue_redraw()
	if _shift > 0.0:
		_shift_frames -= 1
		if _scroll.get_v_scroll_bar().max_value >= _shift_floor or _shift_frames <= 0:
			_pinning = true
			_scroll.scroll_vertical = int(roundf(_scroll.scroll_vertical + _shift))
			_pinning = false
			_shift = 0.0
			_band.queue_redraw()


## Whether a scroll at `value` shows the end: within a pixel of the last page (or everything fits).
static func at_end(value: float, max_value: float, page: float) -> bool:
	return value >= max_value - page - 1.0


## The scroll moved (the wheel, the bar, a key): the view follows while it shows the end of the
## whole text and holds once scrolled up; nearing an edge of the window asks for the chunk beyond
## it. A move the pane made itself (pinning) is not read. The bar's own range unless given.
func scrolled(value: float, max_value: float = -1.0, page: float = -1.0) -> void:
	if _pinning:
		return
	var bar := _scroll.get_v_scroll_bar()
	max_value = bar.max_value if max_value < 0.0 else max_value
	page = bar.page if page < 0.0 else page
	var bottom := at_end(value, max_value, page)
	set_follow(bottom and not window.has_later(), false)
	_ask_near(value, max_value, page)
	_band.queue_redraw()


## Asks the source for the chunk before the window when the view is within EDGE of its top, for the
## one after it when within EDGE of its bottom and the text goes on; one ask in flight at a time.
func _ask_near(value: float, max_value: float, page: float) -> void:
	if _asked != -2 or source.is_empty():
		return
	if value <= EDGE and window.has_earlier():
		var range_: Array = window.earlier(CHUNK)
		_ask(range_[0], range_[1])
	elif value >= max_value - page - EDGE and window.has_later():
		var range_: Array = window.later(CHUNK)
		_ask(range_[0], range_[1])


func _ask(from: int, limit: int) -> void:
	if limit <= 0 and from != NEWEST:
		return
	_asked = from
	chunk_wanted.emit(from, limit)


## Follows the end (pinning the box to it when `pin`) or holds the view; the toggle shows it. A
## window short of the end asks for the newest one when following starts.
func set_follow(on: bool, pin: bool = true) -> void:
	var was := follow
	follow = on
	_stick = 3 if on and pin else 0
	follow_button.set_on(on)
	if on and not was and window.has_later() and _asked == -2:
		_ask(NEWEST, WINDOW_MAX / 2)


## A text without its escape codes and carriage returns.
static func plain(text: String) -> String:
	return RegEx.create_from_string(ANSI).sub(text, "", true).replace("\r", "")


static func line_count(text: String) -> int:
	if text.is_empty():
		return 0
	return text.count("\n") + (0 if text.ends_with("\n") else 1)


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


## Moves a held view down by `pixels` (the height of a chunk laid in above it) once the layout
## holds the chunk (the box's content grows a frame after the text).
func shift_down(pixels: float) -> void:
	if pixels <= 0.0:
		return
	_shift += pixels
	_shift_floor = body.get_minimum_size().y - 1.0
	_shift_frames = 5


## Shows a whole text under a caption: `state_` is live, done, error or answer; `note` joins the
## count; `source_` names it for `chunk_wanted` (none: the text is all there is). A held view
## moves up by what was cut above it since the last showing.
func show_text(caption: String, text: String, state_: String, note: String = "", source_: Dictionary = {}) -> void:
	_land(caption, source_, {"from": 0, "text": text, "cursor": text.length(), "head": 0}, state_, note, true)


## A window's document lands (from the bridge or the server): the window takes it (starting over
## when `source_` is another text) and the box shows the window.
func show_window(caption: String, source_: Dictionary, document: Dictionary, state_: String, note: String = "") -> void:
	_land(caption, source_, document, state_, note, source_ != source)


func _land(caption: String, source_: Dictionary, document: Dictionary, state_: String, note: String, restart: bool) -> void:
	caption_label.text = caption
	caption_label.tooltip_text = caption
	state = state_
	_tile.color = STATES.get(state_, ControlsPanel.TEXT)
	var old_from := window.from
	var old_text := window.text
	if restart:
		window.reset()
	source = source_
	var landed := document
	if not follow and not window.is_empty() and int(document.get("from", 0)) > window.end():
		# a held view: the text growing past the window is counted, not laid in (▼ says it is there)
		landed = document.duplicate()
		landed["text"] = ""
	var how := window.take(landed)
	_asked = -2
	var prepended := maxi(old_from - window.from, 0) if how in ["prepend", "merge"] and not restart else 0
	window.trim(WINDOW_MAX, prepended == 0)
	body.text = plain(window.text)
	var lines := line_count(body.text)
	var words := PackedStringArray(["%d line%s" % [lines, "" if lines == 1 else "s"]])
	if note:
		words.append(note)
	if window.head > 0:
		words.append("oldest cut")
	count_label.text = " · ".join(words)
	above_mark.visible = window.has_earlier()
	below_mark.visible = window.has_later()
	visible = true
	if follow:
		_stick = 3
	elif prepended > 0:
		# the view moves down by the height of the lines laid in above the line it began in (which
		# may have gained its start): the joined line's height less the partial one's
		var joined := window.text.find("\n", prepended)
		var head_len := joined + 1 if joined >= 0 else window.text.length()
		shift_down(text_height(plain(window.text.substr(0, head_len))) - text_height(plain(old_text.substr(0, head_len - prepended))))
	else:
		var cut := cut_between(old_text, old_from, window.text, window.from)
		if not cut.is_empty():
			hold_over(text_height(plain(cut)))
	_band.queue_redraw()


func clear() -> void:
	body.text = ""
	window.reset()
	source = {}
	_asked = -2
	_shift = 0.0
	caption_label.text = ""
	count_label.text = ""
	above_mark.visible = false
	below_mark.visible = false
	state = ""
	set_follow(true, false)
	visible = false


## The band's picture: the whole text top to bottom, the window's part of it brighter, the page in
## view brightest (the whole box when everything is there).
func band_segments() -> Array:
	var whole := maxf(float(window.total - window.head), 1.0)
	var window_top := float(window.from - window.head) / whole
	var window_bottom := float(window.end() - window.head) / whole
	var bar := _scroll.get_v_scroll_bar()
	var content := maxf(bar.max_value, 1.0)
	var page_top := window_top + (window_bottom - window_top) * clampf(float(_scroll.scroll_vertical) / content, 0.0, 1.0)
	var page_bottom := window_top + (window_bottom - window_top) * clampf(float(_scroll.scroll_vertical + bar.page) / content, 0.0, 1.0)
	return [window_top, window_bottom, page_top, page_bottom]


func _draw_band() -> void:
	var size_ := _band.size
	_band.draw_rect(Rect2(Vector2.ZERO, size_), Color(1, 1, 1, 0.07))
	if window.is_empty():
		return
	var segments: Array = band_segments()
	_band.draw_rect(Rect2(0.0, segments[0] * size_.y, size_.x, maxf((segments[1] - segments[0]) * size_.y, 1.0)), Color(1, 1, 1, 0.28))
	_band.draw_rect(Rect2(0.0, segments[2] * size_.y, size_.x, maxf((segments[3] - segments[2]) * size_.y, 2.0)), DetectionOverlay.ACCENT)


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
## of the whole text resumes it; nearing an edge of the window asks for more. True when the pane shows.
func page(direction: int) -> bool:
	if not visible:
		return false
	var step := maxf(HEIGHT - PAGE_OVERLAP, PAGE_OVERLAP)
	var bar := _scroll.get_v_scroll_bar()
	var target := clampf(_scroll.scroll_vertical + direction * step, 0.0, maxf(0.0, bar.max_value - bar.page))
	_pinning = true
	_scroll.scroll_vertical = int(target)
	_pinning = false
	set_follow(direction > 0 and at_end(target, bar.max_value, bar.page) and not window.has_later(), false)
	_ask_near(target, bar.max_value, bar.page)
	_band.queue_redraw()
	return true


## The follow key: follows the end again (pinned), or holds the view when it followed. True when
## the pane shows.
func toggle_follow() -> bool:
	if not visible:
		return false
	set_follow(not follow)
	return true

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LeverPanel
extends Control
## The instance-type panel (`v`): a worker class's instance type as a list to pick from. Every
## type the class could run on is a row (the current one marked), with what it would change
## against the current type already worked out in the row: vcpus and memory (the value, the
## change, a small bar), the price per hour for one host and for the whole class at its host
## count (green when cheaper, amber when dearer), and a lamp for whether running work would be
## disturbed. Typing filters the list, Tab changes the sort (price, vcpu, memory, name),
## Up/Down and PageUp/PageDown move, Left/Right change the class. Enter (or a click) picks the
## row: off the current type that arms the what-if beside the list (hosts that would change,
## the price change, the lamp, how an apply would go about it); Enter again asks to confirm and
## once more applies, only where the server lets it: a server that only reads answers LOCKED.
## Esc clears the filter, then steps back, then closes. Rows keep one height and ease (RowSlide).

signal closed
## The second Enter on a lever the server lets apply: the owner sends it.
signal apply_requested(lever: String, type: String)
## Del on a lever that waits for an operator, where the owner lets a pull be taken back
## (`requests`): the owner cancels it.
signal cancel_requested(lever: String, type: String)

const WIDTH := 820.0
const HEIGHT := 430.0
## The least height of a panel of requests: its readout's what-if and plan.
const REQUEST_HEIGHT := 330.0
const MARGIN := 10.0
const PAD := 12.0
const LIST := 540.0
const ROW := 17.0
const BAR := 34.0
const BACK := Color(0.02, 0.03, 0.06, 0.96)
const EDGE := Color(1, 1, 1, 0.16)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.5)
const ACCENT := DetectionOverlay.ACCENT
const STEEL := Color("9aa3b8")
const LIT := Color("7fffb5")
const WARN := Color("ffd27f")
const BAD := Color("ff6b6b")
const BAR_COLORS := {"vcpu": Color("7fe7ff"), "mem": Color("c8a2ff"), "price": Color("ffd27f")}
const LAMPS := {"yes": BAD, "no": LIT, "unknown": WARN}
const HINTS := "v close · ←→ class · type to filter · tab sort · ↑↓ move · ⏎ pick, confirm · esc back"
const REQUEST_HINTS := "t close · type to filter · tab sort · ↑↓ move · ⏎ pick, confirm, request · del cancels a request · esc back"
## Where a row's parts start (pixels from the list's left).
const COLUMNS := {"mark": 2.0, "type": 14.0, "vcpu": 150.0, "mem": 248.0, "host": 352.0, "class": 428.0, "lamp": 520.0}

var model := InstanceLever.new()
## A panel whose apply only writes a request down (the dispatch server's, `t`): its third lamp
## reads REQUESTED, a waiting lever says the request is pending, and Del takes it back.
var requests := false
var slide := RowSlide.new(ROW)
var _inset := 0.0
var _delta := 0.016
var _rows_rect := Rect2()
var _listed: Array[Dictionary] = []
var _sort_rect := Rect2()
var _follow := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func toggle() -> void:
	visible = not visible
	_follow = true
	if not visible:
		closed.emit()


func set_inset(bottom: float) -> void:
	_inset = bottom


func _process(delta: float) -> void:
	if not visible:
		return
	_delta = delta
	model.update(delta)
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * MARGIN), minf(height_for(model.lever().get("allowed", []).size()), screen.y - _inset - 2.0 * MARGIN - 120.0))
	position = Vector2(screen.x - size.x - MARGIN, screen.y - _inset - MARGIN - size.y)
	queue_redraw()


## The panel's height: HEIGHT, and for a panel of requests (one short list) only what its
## `types` rows and the readout beside them need, so less of the view is covered.
func height_for(types: int) -> float:
	return clampf(types * ROW + 150.0, REQUEST_HEIGHT, HEIGHT) if requests else HEIGHT


## A key while the panel shows: true when taken.
func key(keycode: int) -> bool:
	match keycode:
		KEY_LEFT:
			model.next_lever(-1)
		KEY_RIGHT:
			model.next_lever(1)
		KEY_UP:
			model.move(-1)
		KEY_DOWN:
			model.move(1)
		KEY_PAGEUP:
			model.move(-page())
		KEY_PAGEDOWN:
			model.move(page())
		KEY_TAB:
			model.next_sort()
		KEY_BACKSPACE:
			model.erase()
		KEY_ENTER, KEY_KP_ENTER:
			enter()
		KEY_DELETE:
			if not cancel():
				return false
		_:
			return false
	_follow = true
	return true


func page() -> int:
	return maxi(int(_rows_rect.size.y / ROW) - 1, 1)


## A typed character filters the list (letters, digits, `.` and `-`): true when taken.
func typed(unicode: int) -> bool:
	var character := char(unicode) if unicode > 0 else ""
	if character.length() != 1 or not (character.is_valid_identifier() or character.is_valid_int() or character in [".", "-"]) or character == "_":
		return false
	model.type(character)
	_follow = true
	return true


## Enter: the row under the cursor is picked when it is not the one already pulled; on the
## pulled row Enter goes on through the sequence (confirm, then apply or LOCKED).
func enter() -> void:
	var listed := model.rows()
	var under := str(listed[model.cursor]["type"]) if model.cursor < listed.size() else ""
	if under and (model.stage == InstanceLever.REST or under != model.pulled_type()):
		model.choose()
	elif model.press() == "apply":
		apply_requested.emit(str(model.lever().get("id", "")), model.pulled_type())


## Del: a request that waits for an operator is taken back (the owner sends the cancellation);
## false when there is none to take back or this panel's pulls are not requests.
func cancel() -> bool:
	if not requests or model.stage != InstanceLever.AWAITING:
		return false
	cancel_requested.emit(str(model.lever().get("id", "")), model.pulled_type())
	return true


## Esc: the filter clears first, then the sequence steps back; false when there was neither (the
## owner closes the panel).
func escape() -> bool:
	if model.filter:
		model.filter = ""
		model.home()
		_follow = true
		return true
	return model.back()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			slide.wheel(-3.0, _listed.size(), _rows_rect.size.y)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			slide.wheel(3.0, _listed.size(), _rows_rect.size.y)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			click(event.position)
		accept_event()


## A click at `point` (the panel's own coordinates): the sort chip changes the sort, a row takes
## the cursor and is picked.
func click(point: Vector2) -> void:
	if _sort_rect.has_point(point):
		model.next_sort()
		_follow = true
		return
	if not _rows_rect.has_point(point):
		return
	var line := slide.line_at(point.y - _rows_rect.position.y)
	if line < 0 or line >= model.rows().size():
		return
	model.cursor = line
	model.choose()


func _draw() -> void:
	var font := Hud.monospace()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	draw_string(font, Vector2(PAD, PAD + 8.0), REQUEST_HINTS if requests else HINTS, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 9, Color(ACCENT, 0.85))
	_draw_keeper(font)
	if model.levers.is_empty():
		draw_string(font, Vector2(PAD, PAD + 34.0), model.error if model.error else "no levers on this control server", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
		return
	_draw_classes(font)
	var lever := model.lever()
	var top := PAD + 40.0
	_draw_heading(lever, top, font)
	_rows_rect = Rect2(PAD, top + 34.0, minf(LIST, size.x - 2.0 * PAD), size.y - top - 34.0 - PAD - 26.0)
	_listed = model.rows()
	if _follow:
		_follow = false
		slide.reveal(model.cursor, _listed.size(), _rows_rect.size.y)
	_draw_rows(font)
	_draw_readout(lever, Vector2(PAD + LIST + 22.0, top + 6.0), font)
	_draw_lamps(Vector2(PAD, size.y - PAD - 18.0), font)


## The plan state's chip, top right: a lamp and a few words.
func _draw_keeper(font: Font) -> void:
	var chip := InstanceLever.keeper_chip(model.keeper, Time.get_unix_time_from_system())
	if chip.is_empty():
		return
	var color: Color = {"good": LIT, "warn": WARN, "dim": DIM}.get(chip["tone"], DIM)
	var text := str(chip["text"])
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
	var rect := Rect2(size.x - PAD - width, PAD - 3.0, width, 15.0)
	draw_rect(rect, Color(color, 0.08))
	draw_rect(rect, Color(color, 0.45), false, 1.0)
	draw_circle(rect.position + Vector2(9.0, 7.5), 3.0, color)
	draw_string(font, rect.position + Vector2(17.0, 11.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color, 0.95))


func _draw_classes(font: Font) -> void:
	var x := PAD
	for at in model.levers.size():
		var entry: Dictionary = model.levers[at]
		var text: String = entry["label"]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 12.0
		if x + width > size.x - PAD:
			break
		var active := at == model.index
		var rect := Rect2(x, PAD + 16.0, width, 16.0)
		draw_rect(rect, Color(ACCENT, 0.26 if active else 0.06))
		draw_rect(rect, Color(ACCENT, 0.9 if active else 0.3), false, 1.0)
		draw_string(font, Vector2(x + 6.0, PAD + 27.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(TEXT, 1.0 if active else 0.65))
		x += width + 4.0


## The line over the list: the class's hosts, the filter as typed, how many types match, the sort
## chip, and the columns' names.
func _draw_heading(lever: Dictionary, top: float, font: Font) -> void:
	var kind := str(InstanceLever.KINDS.get(lever["kind"], lever["kind"]))
	var hosts := "%d host%s" % [lever["hosts"], "" if lever["hosts"] == 1 else "s"] if lever["hosts"] >= 0 else "hosts ?"
	var busy := " · %d busy" % lever["busy"] if lever["busy"] > 0 else ""
	if lever["awake"] >= 0 and lever["awake"] != lever["hosts"]:
		hosts += " · %d awake" % lever["awake"]
	var all: int = lever["allowed"].size()
	var shown := model.rows().size()
	var count := "%d types" % all if shown == all else "%d of %d types" % [shown, all]
	draw_string(font, Vector2(PAD, top + 8.0), "%s · %s%s · %s" % [kind, hosts, busy, count], HORIZONTAL_ALIGNMENT_LEFT, 300.0, 9, WARN if lever["error"] else DIM)
	var typed_ := "filter: %s▏" % model.filter if model.filter else "type to filter"
	draw_string(font, Vector2(PAD + 310.0, top + 8.0), typed_, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 9, ACCENT if model.filter else Color(DIM, 0.35))
	var chip := "↓ " + model.sort
	var width := font.get_string_size(chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
	_sort_rect = Rect2(PAD + LIST - width, top - 3.0, width, 15.0)
	draw_rect(_sort_rect, Color(ACCENT, 0.08))
	draw_rect(_sort_rect, Color(ACCENT, 0.4), false, 1.0)
	draw_string(font, _sort_rect.position + Vector2(5.0, 11.0), chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ACCENT)
	if lever["error"]:
		draw_string(font, Vector2(PAD, top + 21.0), str(lever["error"]), HORIZONTAL_ALIGNMENT_LEFT, LIST, 9, WARN)
		return
	for column in [["type", "type"], ["vcpu", "vcpu"], ["mem", "memory GB"], ["host", "$/h host"], ["class", "$/h class"], ["lamp", "work"]]:
		draw_string(font, Vector2(PAD + float(COLUMNS[column[0]]), top + 24.0), column[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(BAR_COLORS.get(column[0], DIM), 0.75))


func _draw_rows(font: Font) -> void:
	if _listed.is_empty():
		draw_string(font, _rows_rect.position + Vector2(0.0, 14.0), "no type matches “%s”" % model.filter if model.filter else "no types listed for this class", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	var most := {"vcpu": 1.0, "mem_gb": 0.001}
	for row in model.lever().get("allowed", []):
		most["vcpu"] = maxf(most["vcpu"], float(row["vcpu"]))
		most["mem_gb"] = maxf(most["mem_gb"], float(row["mem_gb"]))
	var by_type := {}
	var keys := []
	for row in _listed:
		by_type[row["type"]] = row
		keys.append(row["type"])
	var pulled := model.pulled_type() if model.stage != InstanceLever.REST else ""
	for place in slide.settle(keys, _delta):
		var y: float = _rows_rect.position.y + float(place["y"])
		if y < _rows_rect.position.y - 0.5 or y + ROW > _rows_rect.end.y + 0.5 or not by_type.has(place["key"]):
			continue
		_draw_row(by_type[place["key"]], y, float(place["alpha"]), keys.find(place["key"]) == model.cursor, place["key"] == pulled, most, font)
	var total := _listed.size() * ROW
	if total > _rows_rect.size.y:
		draw_rect(Rect2(_rows_rect.end.x + 3.0, _rows_rect.position.y + slide.scroll / total * _rows_rect.size.y, 2.0, _rows_rect.size.y * _rows_rect.size.y / total), Color(1, 1, 1, 0.3))


## A row: the current type's mark, the name, vcpus and memory (value, change, bar), the price
## change per hour for one host and for the class, the lamp.
func _draw_row(row: Dictionary, y: float, alpha: float, under_cursor: bool, pulled: bool, most: Dictionary, font: Font) -> void:
	var left := _rows_rect.position.x
	var base := y + 12.0
	if under_cursor:
		draw_rect(Rect2(left, y + 1.0, _rows_rect.size.x, ROW - 2.0), Color(ACCENT, 0.14 * alpha))
		draw_rect(Rect2(left, y + 1.0, 2.0, ROW - 2.0), Color(ACCENT, alpha))
	if pulled:
		draw_rect(Rect2(left, y + 1.0, _rows_rect.size.x, ROW - 2.0), Color(stage_color(), 0.9 * alpha), false, 1.0)
	if row["current"]:
		draw_circle(Vector2(left + float(COLUMNS["mark"]) + 5.0, y + ROW / 2.0), 3.0, Color(LIT, alpha))
	draw_string(font, Vector2(left + float(COLUMNS["type"]), base), str(row["type"]), HORIZONTAL_ALIGNMENT_LEFT, float(COLUMNS["vcpu"]) - float(COLUMNS["type"]) - 6.0, 10, Color(LIT if row["current"] else TEXT, alpha))
	for part in [["vcpu", "vcpu", "d_vcpu"], ["mem", "mem_gb", "d_mem"]]:
		var x := left + float(COLUMNS[part[0]])
		var color: Color = BAR_COLORS[part[0]]
		draw_rect(Rect2(x, y + 6.0, BAR, ROW - 12.0), Color(1, 1, 1, 0.07 * alpha))
		# by the root: a catalogue runs from 2 to hundreds of vcpus, and a plain share would leave most bars empty
		draw_rect(Rect2(x, y + 6.0, BAR * sqrt(float(row[part[1]]) / float(most[part[1]])), ROW - 12.0), Color(color, 0.85 * alpha))
		draw_string(font, Vector2(x + BAR + 4.0, base), "%d" % int(row[part[1]]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(TEXT, 0.85 * alpha))
		if not row["current"]:
			draw_string(font, Vector2(x + BAR + 30.0, base), InstanceLever.delta_text(float(row[part[2]])), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(color, 0.8 * alpha))
	var hosts := float(InstanceLever.paying(model.lever()))
	for part in [["host", "d_usd", 1.0], ["class", "d_class", hosts]]:
		var x := left + float(COLUMNS[part[0]])
		if row["current"]:
			draw_string(font, Vector2(x, base), "$%.2f" % (float(row["usd_h"]) * float(part[2])) if row["priced"] else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(LIT, alpha))
		elif row[part[1]] == null:
			draw_string(font, Vector2(x, base), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(DIM, DIM.a * alpha))
		else:
			var delta := float(row[part[1]])
			draw_string(font, Vector2(x, base), InstanceLever.price_text(delta).trim_suffix("/h"), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(LIT if delta < -0.005 else (WARN if delta > 0.005 else TEXT), alpha))
	draw_circle(Vector2(left + float(COLUMNS["lamp"]) + 5.0, y + ROW / 2.0), 3.5, Color(LAMPS[row["disturbs"]], (0.35 if row["current"] else 0.95) * alpha))


## The colour the picked row's frame and the lit lamp wear for the lever's stage.
func stage_color() -> Color:
	match model.stage:
		"armed":
			return WARN
		"confirm":
			return Color("ff9a3c")
		"applying", InstanceLever.AWAITING:
			return ACCENT
		"done":
			return LIT
		InstanceLever.FAILED, InstanceLever.LOCKED:
			return BAD
	return STEEL


## The what-if beside the list: from and to, a pip per host (lit when it would change), the
## price change, the disturbance lamp and how an apply would go about it.
func _draw_readout(lever: Dictionary, at: Vector2, font: Font) -> void:
	var width := size.x - at.x - PAD
	draw_rect(Rect2(at.x - 8.0, at.y - 14.0, width + 8.0, size.y - at.y - PAD - 12.0), Color(1, 1, 1, 0.04))
	draw_string(Hud.sans(true), at, "WHAT IF", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ACCENT, 0.9))
	if model.stage == InstanceLever.REST:
		draw_string(font, at + Vector2(0, 20.0), "runs %s" % (lever["current"] if lever["current"] else "?"), HORIZONTAL_ALIGNMENT_LEFT, width, 10, LIT)
		draw_string(font, at + Vector2(0, 38.0), "pick a type to see", HORIZONTAL_ALIGNMENT_LEFT, width, 9, DIM)
		return
	# the picked row's own numbers at once, the server's once it has answered: never anything else
	var answer := InstanceLever.readout(model.shown_whatif())
	if answer["error"] or not answer.has("to"):
		draw_string(font, at + Vector2(0, 20.0), str(answer["error"]) if answer["error"] else "asking…", HORIZONTAL_ALIGNMENT_LEFT, width, 9, BAD if answer["error"] else DIM)
		return
	if model.whatif.has("error"):
		draw_string(font, at + Vector2(0, 170.0), "server: %s" % str(model.whatif["error"]), HORIZONTAL_ALIGNMENT_LEFT, width, 8, BAD)
	draw_string(font, at + Vector2(0, 20.0), "%s →" % (answer["from"] if answer["from"] else "?"), HORIZONTAL_ALIGNMENT_LEFT, width, 10, DIM)
	draw_string(font, at + Vector2(0, 35.0), str(answer["to"]), HORIZONTAL_ALIGNMENT_LEFT, width, 11, TEXT)
	var pips: int = mini(maxi(int(answer["hosts"]), 0), 30)
	var awake: int = int(answer["awake"]) if int(answer["awake"]) >= 0 else pips
	for pip in pips:
		# a host that is stopped (not paid for by the hour now) is an outline, an awake one filled
		var box := Rect2(at.x + (pip % 15) * 7.0, at.y + 45.0 + (pip / 15) * 11.0, 5.0, 9.0)
		var tone := Color(WARN if pip < int(answer["affected"]) else STEEL, 0.9 if pip < int(answer["affected"]) else 0.35)
		if pip < awake:
			draw_rect(box, tone)
		else:
			draw_rect(box.grow(-0.5), Color(tone, tone.a * 0.7), false, 1.0)
	draw_string(font, at + Vector2(0, 80.0), "%d of %s change" % [answer["affected"], str(answer["hosts"]) if int(answer["hosts"]) >= 0 else "?"], HORIZONTAL_ALIGNMENT_LEFT, width, 9, DIM)
	draw_string(font, at + Vector2(0, 102.0), str(answer["delta"]), HORIZONTAL_ALIGNMENT_LEFT, width, 13, LIT if answer["cheaper"] else (TEXT if str(answer["delta"]).begins_with("±") else WARN))
	var lamp: Color = LAMPS[answer["disturbs"]]
	draw_circle(at + Vector2(5.0, 119.0), 4.5, lamp)
	draw_string(font, at + Vector2(16.0, 123.0), {"yes": "disturbs running work", "no": "nothing running", "unknown": "running work unknown"}[answer["disturbs"]], HORIZONTAL_ALIGNMENT_LEFT, width - 16.0, 9, lamp)
	_draw_plan(at + Vector2(0, 146.0), width, font)


## The plan under the what-if: its state, this type's own changes, what is pending regardless or
## what is missing, each line wrapped to the box (never a bare error from the server's host).
func _draw_plan(at: Vector2, width: float, font: Font) -> void:
	draw_string(Hud.sans(true), at, "PLAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ACCENT, 0.9))
	var y := at.y + 14.0
	var bottom := size.y - PAD - 30.0
	var measure := func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var lines := InstanceLever.plan_lines(model.plan)
	if lines.is_empty():
		lines = [{"text": "asking…", "tone": "dim"}]
	for line in lines:
		var color: Color = {"good": LIT, "warn": WARN, "dim": DIM, "text": TEXT}.get(line["tone"], TEXT)
		for part in TextWrap.wrap(str(line["text"]), width, 2, measure):
			if y > bottom:
				return
			draw_string(font, Vector2(at.x, y), part, HORIZONTAL_ALIGNMENT_LEFT, width, 8, color)
			y += 11.0


## The sequence as lamps: ARMED, CONFIRM, APPLYING, DONE (the reached ones lit), and the stage's
## own word when it is locked, awaiting an operator or failed.
func _draw_lamps(at: Vector2, font: Font) -> void:
	var x := at.x
	var lit := model.lamp()
	for index in InstanceLever.STAGES.size():
		var on := lit >= index
		var here := lit == index
		var color := stage_color() if here else (LIT if on else STEEL)
		draw_circle(Vector2(x + 5.0, at.y + 8.0), 5.0, Color(color, 1.0 if on else 0.25))
		if here:
			draw_arc(Vector2(x + 5.0, at.y + 8.0), 8.0, 0.0, TAU, 20, Color(color, 0.5), 1.0, true)
		var word: String = lamp_word(index)
		draw_string(font, Vector2(x + 16.0, at.y + 12.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color if on else DIM, 1.0 if on else 0.5))
		x += font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 34.0
	var word := note()
	if word:
		draw_string(font, Vector2(x + 6.0, at.y + 12.0), word, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - PAD, 9, stage_color())


## A stage lamp's word: the stage's own, and REQUESTED for the third where a pull is a request.
func lamp_word(index: int) -> String:
	var word: String = InstanceLever.STAGES[index]
	return "REQUESTED" if requests and word == "applying" else word.to_upper()


## The stage's own word beside the lamps ("" for the plain stages).
func note() -> String:
	match model.stage:
		InstanceLever.LOCKED:
			return "LOCKED · this feed takes no request" if requests else "LOCKED · this server only reads"
		InstanceLever.AWAITING:
			return "PENDING · an operator resizes · del cancels" if requests else "AWAITING OPERATOR"
		InstanceLever.FAILED:
			return "FAILED · the request was not taken" if requests else "FAILED"
		"confirm":
			return "⏎ again requests (nothing is resized from here)" if requests else "⏎ again applies"
		"armed":
			return "⏎ to confirm" if not model.whatif.is_empty() and not model.whatif.has("error") else ""
	return ""

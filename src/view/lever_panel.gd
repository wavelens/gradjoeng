# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LeverPanel
extends Control
## The instance-type lever (`v`): a worker class's lever drawn as a thing to pull. A plate with a
## slot and a detent per allowed type (its name and three small bars: vcpus, memory, price per
## hour, each against the lever's largest), the current type's detent lit, and a handle (a rod
## on a pivot with a knob) that eases to the detent it is pulled to. Beside it the what-if for
## the pull (from and to, a pip per host that would change, the price change per hour, a lamp for
## whether running work would be disturbed, how an apply would go about it) and under it the
## lamps of the sequence: ARMED, CONFIRM, APPLYING, DONE, with LOCKED, AWAITING OPERATOR and FAILED
## as lamps of their own. Left/Right change the class, Up/Down pull, Enter arms the confirm and
## then confirms, Esc steps back. Nothing changes before the second Enter, and only where the
## server lets the lever apply.

signal closed
## The second Enter on a lever the server lets apply: the owner sends it.
signal apply_requested(lever: String, type: String)

const WIDTH := 600.0
const HEIGHT := 330.0
const MARGIN := 10.0
const PAD := 12.0
const PLATE := 300.0
const DETENT := 26.0
const BAR := 44.0
const BACK := Color(0.02, 0.03, 0.06, 0.95)
const EDGE := Color(1, 1, 1, 0.16)
const TEXT := Color("e6e6f5")
const DIM := Color(1, 1, 1, 0.5)
const ACCENT := DetectionOverlay.ACCENT
const STEEL := Color("9aa3b8")
const LIT := Color("7fffb5")
const WARN := Color("ffd27f")
const BAD := Color("ff6b6b")
const BAR_COLORS := {"vcpu": Color("7fe7ff"), "mem": Color("c8a2ff"), "price": Color("ffd27f")}
const HINTS := "v close · ←→ class · ↑↓ pull · ⏎ arm, then confirm · esc back"

var model := InstanceLever.new()
var _inset := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func toggle() -> void:
	visible = not visible
	if not visible:
		closed.emit()


func set_inset(bottom: float) -> void:
	_inset = bottom


func _process(delta: float) -> void:
	if not visible:
		return
	model.update(delta)
	var screen := get_viewport_rect().size
	size = Vector2(minf(WIDTH, screen.x - 2.0 * MARGIN), HEIGHT)
	position = Vector2(screen.x - size.x - MARGIN, screen.y - _inset - MARGIN - size.y)
	queue_redraw()


## A key while the panel shows: true when taken. Returns through `pressed` what the owner is to
## do ("apply") after Enter.
func key(keycode: int) -> bool:
	match keycode:
		KEY_LEFT:
			model.next_lever(-1)
		KEY_RIGHT, KEY_TAB:
			model.next_lever(1)
		KEY_UP, KEY_K:
			model.pull(-1)
		KEY_DOWN, KEY_J:
			model.pull(1)
		KEY_ENTER, KEY_KP_ENTER:
			if model.press() == "apply":
				apply_requested.emit(str(model.lever().get("id", "")), model.pulled_type())
		_:
			return false
	return true


## Where the lever's parts are inside a plate at `origin`: the slot's x, each detent's y and the
## pivot the rod turns on.
static func geometry(origin: Vector2, detents: int) -> Dictionary:
	var top := origin.y + 34.0
	return {"slot_x": origin.x + 26.0, "top": top, "bottom": top + maxi(detents - 1, 0) * DETENT, "pivot": Vector2(origin.x - 34.0, top + maxi(detents - 1, 0) * DETENT / 2.0), "row_x": origin.x + 46.0}


## The y of the handle `at` detents down the slot (a fraction while it travels).
static func handle_y(geometry_: Dictionary, at: float) -> float:
	return float(geometry_["top"]) + at * DETENT


func _draw() -> void:
	var font := Hud.monospace()
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(Vector2.ZERO, size), EDGE, false, 1.0)
	draw_string(font, Vector2(PAD, PAD + 8.0), HINTS, HORIZONTAL_ALIGNMENT_LEFT, size.x - 2.0 * PAD, 9, Color(ACCENT, 0.85))
	if model.levers.is_empty():
		draw_string(font, Vector2(PAD, PAD + 34.0), model.error if model.error else "no levers on this control server", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
		return
	_draw_classes(font)
	var lever := model.lever()
	var origin := Vector2(PAD + 46.0, PAD + 44.0)
	_draw_plate(lever, origin, font)
	_draw_readout(lever, Vector2(PAD + 46.0 + PLATE + 18.0, PAD + 50.0), font)
	_draw_lamps(Vector2(PAD, size.y - PAD - 20.0), font)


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


## The plate: the slot with its detents, each type's row, and the handle.
func _draw_plate(lever: Dictionary, origin: Vector2, font: Font) -> void:
	var allowed: Array = lever["allowed"]
	var layout := geometry(origin, allowed.size())
	var kind := str(InstanceLever.KINDS.get(lever["kind"], lever["kind"]))
	var hosts := "%d host%s" % [lever["hosts"], "" if lever["hosts"] == 1 else "s"] if lever["hosts"] >= 0 else "hosts ?"
	draw_string(font, origin + Vector2(-34.0, 12.0), "%s · %s%s" % [kind, hosts, " · %d busy" % lever["busy"] if lever["busy"] > 0 else ""], HORIZONTAL_ALIGNMENT_LEFT, PLATE + 30.0, 9, DIM)
	if lever["error"]:
		draw_string(font, origin + Vector2(-34.0, 30.0), str(lever["error"]), HORIZONTAL_ALIGNMENT_LEFT, PLATE + 30.0, 10, WARN)
	if allowed.is_empty():
		draw_string(font, origin + Vector2(-34.0, 48.0), "no allowed types listed for this class", HORIZONTAL_ALIGNMENT_LEFT, PLATE + 30.0, 9, DIM)
		return
	var slot_x: float = layout["slot_x"]
	draw_rect(Rect2(slot_x - 9.0, float(layout["top"]) - 12.0, 18.0, float(layout["bottom"]) - float(layout["top"]) + 24.0), Color(STEEL, 0.14))
	draw_rect(Rect2(slot_x - 9.0, float(layout["top"]) - 12.0, 18.0, float(layout["bottom"]) - float(layout["top"]) + 24.0), Color(STEEL, 0.5), false, 1.0)
	draw_line(Vector2(slot_x, float(layout["top"]) - 6.0), Vector2(slot_x, float(layout["bottom"]) + 6.0), Color(0, 0, 0, 0.8), 5.0)
	var current := model.current_detent()
	var rows := InstanceLever.bars(allowed)
	for at in allowed.size():
		var y := handle_y(layout, float(at))
		var is_current := at == current
		var pulled := at == model.detent
		draw_line(Vector2(slot_x - 9.0, y), Vector2(slot_x + 9.0, y), Color(LIT if is_current else STEEL, 0.95 if is_current else 0.6), 2.0)
		if is_current:
			draw_circle(Vector2(slot_x + 16.0, y), 3.0, LIT)
		var row_x: float = layout["row_x"]
		draw_string(font, Vector2(row_x, y + 3.5), str(allowed[at]["type"]), HORIZONTAL_ALIGNMENT_LEFT, 86.0, 10, LIT if is_current else (TEXT if pulled else Color(TEXT, 0.6)))
		var bar_x := row_x + 90.0
		for part in ["vcpu", "mem", "price"]:
			draw_rect(Rect2(bar_x, y - 3.0, BAR, 5.0), Color(1, 1, 1, 0.07))
			draw_rect(Rect2(bar_x, y - 3.0, BAR * float(rows[at][part]), 5.0), Color(BAR_COLORS[part], 0.9 if pulled or is_current else 0.5))
			bar_x += BAR + 6.0
	var legend_y := float(layout["bottom"]) + 22.0
	var legend_x := float(layout["row_x"]) + 90.0
	for part in [["vcpu", "vcpu"], ["mem", "mem"], ["price", "$/h"]]:
		draw_string(font, Vector2(legend_x, legend_y), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(BAR_COLORS[part[0]], 0.85))
		legend_x += BAR + 6.0
	var pivot: Vector2 = layout["pivot"]
	var knob := Vector2(slot_x, handle_y(layout, model.handle))
	draw_circle(pivot, 7.0, Color(STEEL, 0.5))
	draw_circle(pivot, 3.0, Color(0, 0, 0, 0.8))
	draw_line(pivot, knob, Color(0, 0, 0, 0.5), 7.0, true)
	draw_line(pivot, knob, STEEL, 4.0, true)
	draw_line(pivot + Vector2(0, -1), knob + Vector2(0, -1), Color(1, 1, 1, 0.35), 1.0, true)
	var knob_color := stage_color()
	draw_circle(knob, 9.0, Color(0, 0, 0, 0.6))
	draw_circle(knob, 7.5, knob_color)
	draw_circle(knob + Vector2(-2.0, -2.5), 2.5, Color(1, 1, 1, 0.55))


## The colour the knob and the lit lamp wear for the lever's stage.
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


## The what-if: from and to, a pip per host (lit when it would change), the price change, the
## disturbance lamp and how an apply would go about it.
func _draw_readout(lever: Dictionary, at: Vector2, font: Font) -> void:
	var width := size.x - at.x - PAD
	draw_rect(Rect2(at.x - 8.0, at.y - 14.0, width + 8.0, 170.0), Color(1, 1, 1, 0.04))
	draw_string(Hud.sans(true), at, "WHAT IF", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ACCENT, 0.9))
	if model.stage == InstanceLever.REST:
		draw_string(font, at + Vector2(0, 20.0), "runs %s" % (lever["current"] if lever["current"] else "?"), HORIZONTAL_ALIGNMENT_LEFT, width, 10, LIT)
		draw_string(font, at + Vector2(0, 38.0), "pull the handle to see", HORIZONTAL_ALIGNMENT_LEFT, width, 9, DIM)
		return
	var answer := InstanceLever.readout(model.whatif)
	if model.whatif.is_empty():
		draw_string(font, at + Vector2(0, 20.0), "asking…", HORIZONTAL_ALIGNMENT_LEFT, width, 10, DIM)
		return
	if answer["error"]:
		draw_string(font, at + Vector2(0, 20.0), str(answer["error"]), HORIZONTAL_ALIGNMENT_LEFT, width, 9, BAD)
		return
	draw_string(font, at + Vector2(0, 20.0), "%s → %s" % [answer["from"] if answer["from"] else "?", answer["to"]], HORIZONTAL_ALIGNMENT_LEFT, width, 10, TEXT)
	var pips: int = mini(maxi(int(answer["hosts"]), 0), 24)
	for pip in pips:
		draw_rect(Rect2(at.x + pip * 7.0, at.y + 30.0, 5.0, 9.0), Color(WARN if pip < int(answer["affected"]) else STEEL, 0.9 if pip < int(answer["affected"]) else 0.35))
	draw_string(font, at + Vector2(0, 54.0), "%d of %s change" % [answer["affected"], str(answer["hosts"]) if int(answer["hosts"]) >= 0 else "?"], HORIZONTAL_ALIGNMENT_LEFT, width, 9, DIM)
	draw_string(font, at + Vector2(0, 76.0), str(answer["delta"]), HORIZONTAL_ALIGNMENT_LEFT, width, 13, LIT if answer["cheaper"] else (TEXT if str(answer["delta"]).begins_with("±") else WARN))
	var lamp: Color = {"yes": BAD, "no": LIT, "unknown": WARN}[answer["disturbs"]]
	draw_circle(at + Vector2(5.0, 93.0), 4.5, lamp)
	draw_string(font, at + Vector2(16.0, 97.0), {"yes": "disturbs running work", "no": "nothing running", "unknown": "running work unknown"}[answer["disturbs"]], HORIZONTAL_ALIGNMENT_LEFT, width - 16.0, 9, lamp)
	var lines := TextWrap.wrap(str(answer["mechanism"]), width, 0, func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	for row in mini(lines.size(), 3):
		draw_string(font, at + Vector2(0, 116.0 + row * 11.0), lines[row], HORIZONTAL_ALIGNMENT_LEFT, width, 8, DIM)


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
		var word: String = InstanceLever.STAGES[index].to_upper()
		draw_string(font, Vector2(x + 16.0, at.y + 12.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color if on else DIM, 1.0 if on else 0.5))
		x += font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 34.0
	var word := note()
	if word:
		draw_string(font, Vector2(x + 6.0, at.y + 12.0), word, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - PAD, 9, stage_color())


## The stage's own word beside the lamps ("" for the plain stages).
func note() -> String:
	match model.stage:
		InstanceLever.LOCKED:
			return "LOCKED · this server only reads"
		InstanceLever.AWAITING:
			return "AWAITING OPERATOR"
		InstanceLever.FAILED:
			return "FAILED"
		"confirm":
			return "⏎ again applies"
		"armed":
			return "⏎ to confirm" if not model.whatif.is_empty() and not model.whatif.has("error") else ""
	return ""

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SolverInputsPage
extends RefCounted
## The resolve view's page of the node planner's inputs. At the left every input the server
## lists, by group: a mark for where its value comes from (a ring: the default; a disc: an
## override; a diamond: staged here, not applied), its name in two or three words, and its
## control by kind (a switch, chips, a stepper whose track wears a notch at the default), with
## a small arrow that takes it back to its default. Inputs somebody else owns stand beneath,
## with their owner, and cannot be changed.
##
## A change is only staged. The dry run at the right answers for what is staged: for the pool
## and for the workers, the dollars an hour, the nodes (kept, added, released, a tile each) and
## the horizon, each as it is and as it would be. Nothing is applied before a reason is typed
## and enter is held. Beneath the dry run stands the change log.
##
## Keys: up and down a row, left and right change it, backspace back to its default, enter
## the reason and then (held) the apply, ctrl+z stages the undoing of this operator's last
## change, `c` clears what is staged, `k` the switch from acting to advisory.

const ROW := 19.0
const LABEL := 112.0
const SIDE := 268.0
const EDIT := "edit"
const REASON := "reason"
const ARMED := "armed"
const SENDING := "sending"
const DRY_AFTER := 0.35
const PARTS := [["pool", "POOL"], ["workers", "WORKERS"]]
const GROUP_TONES := {"acting": Color("ff6b6b"), "objective": Color("7fd4ff"), "budget": Color("ffd27f"), "floor": Color("7fffb5"), "pool": Color("b59cff"), "base": Color("9aa3b8"), "sizes": Color("9aa3b8"), "solver": Color("9aa3b8")}

var inputs := SolverInputs.new()
var cursor := 0
var phase := EDIT
var reason := ""
var held := 0.0
## The outcome of the last apply, as the foot says it for a while.
var notice := ""
var notice_good := true
var _dry_asked := ""
var _dry_due := 0.0
var _token_wanted := false


## The live inputs in the order they are drawn.
func rows() -> Array[SolverInputs.Knob]:
	var listed: Array[SolverInputs.Knob] = []
	for group: String in SolverInputs.GROUPS:
		listed.append_array(inputs.of_group(group))
	for input in inputs.inputs:
		if input.live and not input.group in SolverInputs.GROUPS:
			listed.append(input)
	return listed


func current() -> SolverInputs.Knob:
	var listed := rows()
	cursor = clampi(cursor, 0, maxi(listed.size() - 1, 0))
	return listed[cursor] if not listed.is_empty() else null


## The request the page wants sent now ({} for none): the dry run of what is staged, a
## moment after the last change.
func due(now: float) -> Dictionary:
	if not inputs.known or inputs.dry_fresh:
		return {}
	var wanted := JSON.stringify(inputs.staged)
	if wanted != _dry_asked:
		_dry_asked = wanted
		_dry_due = now + DRY_AFTER
	if _dry_due > 0.0 and now >= _dry_due:
		_dry_due = 0.0
		return inputs.dry_request()
	return {}


## Whether an answer on `path` is this page's.
func awaits(path: String) -> bool:
	return path == SolverInputs.DRY_RUN or (phase == SENDING and path in [ResolveDesk.PREVIEW, ResolveDesk.APPLY])


## The server's answer; hands back the next request ({} for none).
func answer(path: String, ok: bool, body: Dictionary, operator: String) -> Dictionary:
	if path == SolverInputs.DRY_RUN:
		if JSON.stringify(body.get("asked", inputs.staged)) == JSON.stringify(inputs.staged):
			inputs.take_dry(ok, body)
		return {}
	if path == ResolveDesk.PREVIEW and _token_wanted:
		_token_wanted = false
		if ok and body.has("token"):
			return {"path": ResolveDesk.APPLY, "body": {"token": body["token"], "by": operator, "reason": reason, "typed": ""}}
		_finish(false, str(body.get("error", "refused")))
		return {}
	if path == ResolveDesk.APPLY:
		var good := ok and not body.has("error")
		_finish(good, "applied at the next plan" if good else str(body.get("error", "refused")))
		if good:
			inputs.clear()
			_dry_asked = ""
			reason = ""
	return {}


func _finish(good: bool, text: String) -> void:
	phase = EDIT
	held = 0.0
	notice = text
	notice_good = good


## Enter: from the rows to the reason, from the reason to the hold.
func enter(typed: String) -> void:
	match phase:
		EDIT:
			if inputs.ready():
				phase = REASON
				notice = ""
		REASON:
			reason = typed.strip_edges().left(ResolveDesk.REASON_MOST)
			if not reason.is_empty():
				phase = ARMED


## Esc: a step back; false when there was none to take.
func escape() -> bool:
	if phase in [REASON, ARMED]:
		phase = EDIT
		held = 0.0
		return true
	return false


## Enter held for `delta` more seconds while armed: the apply's request once held long enough.
func hold(delta: float, operator: String) -> Dictionary:
	if phase != ARMED or not inputs.ready():
		return {}
	held += delta
	if held < ResolveLevers.HOLD_SECONDS:
		return {}
	phase = SENDING
	_token_wanted = true
	return inputs.apply_request(operator, reason)


func release() -> void:
	held = 0.0


## A key on the page; true when it took it.
func key(keycode: int, ctrl: bool, operator: String) -> bool:
	if phase != EDIT:
		return false
	var input := current()
	match keycode:
		KEY_UP, KEY_DOWN:
			cursor = clampi(cursor + (-1 if keycode == KEY_UP else 1), 0, maxi(rows().size() - 1, 0))
		KEY_LEFT, KEY_RIGHT:
			if input != null:
				inputs.step(input, -1 if keycode == KEY_LEFT else 1)
		KEY_BACKSPACE, KEY_DELETE:
			if input != null:
				inputs.stage(input, null)
		KEY_Z:
			if ctrl and not inputs.stage_revert(operator):
				notice = "no change of yours in the log"
				notice_good = false
		KEY_C:
			inputs.clear()
		_:
			return false
	return true


## Draws the page on `panel` in `room`; returns whether the reason's line edit is wanted, and
## places it.
func draw(panel: ResolvePanel, room: Rect2, font: Font, bold: Font) -> bool:
	if not inputs.known:
		var centre := room.get_center()
		ResolvePanel.paint_level(panel, panel.levers.by_id(SolverInputs.LEVER), centre - Vector2(0.0, 14.0), ResolvePanel.STEEL)
		panel.draw_string(font, Vector2(room.position.x, centre.y + 8.0), "needs: the planner's inputs on the control server", HORIZONTAL_ALIGNMENT_CENTER, room.size.x, 10, ResolvePanel.STEEL)
		return false
	var why := panel.levers.blocked(panel.levers.by_id(SolverInputs.LEVER), panel.seat)
	var left := Rect2(room.position, Vector2(room.size.x - SIDE - 12.0, room.size.y - 34.0))
	_draw_rows(panel, left, font, bold, why.is_empty())
	panel.draw_line(Vector2(left.end.x + 6.0, room.position.y), Vector2(left.end.x + 6.0, room.end.y - 34.0), ResolvePanel.EDGE, 1.0)
	_draw_dry(panel, Rect2(left.end.x + 12.0, room.position.y, SIDE, room.size.y - 34.0), font, bold)
	return _draw_foot(panel, Rect2(room.position.x, room.end.y - 28.0, room.size.x, 26.0), font, bold, why)


func _draw_rows(panel: ResolvePanel, room: Rect2, font: Font, bold: Font, may: bool) -> void:
	var listed := rows()
	var only := inputs.listed_only()
	var strip := 34.0 if not only.is_empty() else 0.0
	var groups := 0
	var seen := ""
	for input in listed:
		if input.group != seen:
			seen = input.group
			groups += 1
	var per := int(ceil((listed.size() + groups) / 2.0))
	var pitch := minf(ROW, (room.size.y - strip) / maxi(per, 1))
	var width := room.size.x / 2.0
	var slot := 0
	seen = ""
	var selected := current()
	for index in listed.size():
		var input := listed[index]
		if input.group != seen:
			if slot % per == per - 1:
				slot += 1  # no header alone at a column's foot
			seen = input.group
			var at := Vector2(room.position.x + (slot / per) * width, room.position.y + (slot % per) * pitch)
			var tone: Color = GROUP_TONES.get(input.group, ResolvePanel.STEEL)
			panel.draw_rect(Rect2(at + Vector2(0.0, 4.0), Vector2(3.0, 9.0)), tone)
			panel.draw_string(bold, at + Vector2(8.0, 13.0), input.group.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(tone, 0.95))
			slot += 1
		var rect := Rect2(room.position.x + (slot / per) * width, room.position.y + (slot % per) * pitch, width - 8.0, pitch)
		_draw_row(panel, input, rect, font, input == selected, may, index)
		slot += 1
	if not only.is_empty():
		var y := room.end.y - strip + 6.0
		panel.draw_string(bold, Vector2(room.position.x, y + 9.0), "OWNED ELSEWHERE", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(ResolvePanel.STEEL, 0.9))
		var x := room.position.x
		for input in only:
			var text := "%s %s" % [input.label(), input.word(input.value)]
			var chip := Rect2(x, y + 13.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + font.get_string_size(input.owner, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 22.0, 14.0)
			if chip.end.x > room.end.x:
				break
			panel.draw_rect(chip, Color(1, 1, 1, 0.04))
			panel.draw_string(font, chip.position + Vector2(5.0, 10.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(ResolvePanel.TEXT, 0.6))
			panel.draw_string(font, Vector2(chip.end.x - font.get_string_size(input.owner, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x - 5.0, chip.position.y + 10.5), input.owner, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(ResolvePanel.WARN, 0.8))
			x = chip.end.x + 5.0


func _draw_row(panel: ResolvePanel, input: SolverInputs.Knob, rect: Rect2, font: Font, active: bool, may: bool, index: int) -> void:
	var staged := inputs.is_staged(input)
	var value: Variant = inputs.shown(input)
	var ink := ResolvePanel.ACCENT if may else ResolvePanel.STEEL
	if active:
		panel.draw_rect(Rect2(rect.position + Vector2(0.0, 1.0), rect.size - Vector2(0.0, 2.0)), Color(ResolvePanel.ACCENT, 0.12))
		panel.draw_rect(Rect2(rect.position + Vector2(0.0, 1.0), Vector2(2.0, rect.size.y - 2.0)), ResolvePanel.ACCENT)
	panel._hit(rect, func() -> void:
		if phase == EDIT:
			cursor = index)
	var middle := rect.position.y + rect.size.y / 2.0
	var mark := Vector2(rect.position.x + 9.0, middle)
	if staged:
		panel.draw_colored_polygon(PackedVector2Array([mark + Vector2(0.0, -4.0), mark + Vector2(4.0, 0.0), mark + Vector2(0.0, 4.0), mark + Vector2(-4.0, 0.0)]), ResolvePanel.WARN)
	elif input.overridden:
		panel.draw_circle(mark, 3.2, ResolvePanel.ACCENT)
	else:
		panel.draw_arc(mark, 3.0, 0.0, TAU, 12, Color(1, 1, 1, 0.45), 1.0, true)
	panel.draw_string(font, Vector2(rect.position.x + 17.0, middle + 3.5), input.label(), HORIZONTAL_ALIGNMENT_LEFT, LABEL - 18.0, 10, ResolvePanel.WARN if staged else Color(ResolvePanel.TEXT, 0.85))
	var control := Rect2(rect.position.x + LABEL, rect.position.y + 3.0, rect.size.x - LABEL - 16.0, rect.size.y - 6.0)
	var act := func(wanted: Callable) -> void:
		if phase == EDIT and may:
			cursor = index
			wanted.call()
	match input.type:
		SolverInputs.BOOLEAN:
			var on := bool(value)
			var track := Rect2(control.position.x, control.position.y, 28.0, control.size.y)
			var tone := ResolvePanel.LIT if on else ResolvePanel.STEEL
			panel.draw_rect(track, Color(tone, 0.22 if on else 0.07))
			panel.draw_rect(track, Color(tone, 0.9 if on else 0.4), false, 1.0)
			panel.draw_rect(Rect2(track.position.x + (track.size.x - 12.0 if on else 2.0), track.position.y + 2.0, 10.0, track.size.y - 4.0), tone)
			panel._hit(track.grow(3.0), func() -> void: act.call(func() -> void: inputs.step(input, 1)))
		SolverInputs.ENUM:
			var x := control.position.x
			for choice in input.choices:
				var width := font.get_string_size(choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 10.0
				var chip := Rect2(x, control.position.y, width, control.size.y)
				var chosen: bool = choice == str(value)
				panel.draw_rect(chip, Color(ink, 0.26 if chosen else 0.05))
				panel.draw_rect(chip, Color(ink, 0.9 if chosen else 0.25), false, 1.0)
				panel.draw_string(font, chip.position + Vector2(5.0, chip.size.y / 2.0 + 3.5), choice, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ResolvePanel.TEXT, 1.0 if chosen else 0.6))
				panel._hit(chip, func() -> void: act.call(func() -> void: inputs.stage(input, choice)))
				x += width + 3.0
		_:
			var side := control.size.y
			var less := Rect2(control.position, Vector2(side, side))
			var track := Rect2(less.end.x + 3.0, control.position.y + side / 2.0 - 2.5, maxf(control.size.x - 2.0 * side - 56.0, 30.0), 5.0)
			var more := Rect2(track.end.x + 3.0, control.position.y, side, side)
			for button in [[less, -1], [more, 1]]:
				var box: Rect2 = button[0]
				var by: int = button[1]
				panel.draw_rect(box, Color(ink, 0.06))
				panel.draw_rect(box, Color(ink, 0.35), false, 1.0)
				var centre := box.get_center()
				panel.draw_line(centre - Vector2(3.0, 0.0), centre + Vector2(3.0, 0.0), ink, 1.3)
				if by > 0:
					panel.draw_line(centre - Vector2(0.0, 3.0), centre + Vector2(0.0, 3.0), ink, 1.3)
				panel._hit(box, func() -> void: act.call(func() -> void: inputs.step(input, by)))
			var amount := float(value) if value != null else input.low
			panel.draw_rect(track, Color(1, 1, 1, 0.09))
			panel.draw_rect(Rect2(track.position, Vector2(track.size.x * input.share(amount), track.size.y)), Color(ResolvePanel.WARN if staged else ink, 0.85))
			if input.default != null and input.bounded:
				var notch := track.position.x + track.size.x * input.share(float(input.default))
				panel.draw_line(Vector2(notch, track.position.y - 3.0), Vector2(notch, track.end.y + 3.0), Color(1, 1, 1, 0.55), 1.0)
			panel._hit(track.grow_individual(0.0, 5.0, 0.0, 5.0), func() -> void: act.call(func() -> void:
				inputs.stage(input, input.at_share(clampf((panel.get_local_mouse_position().x - track.position.x) / track.size.x, 0.0, 1.0)))))
			panel.draw_string(font, Vector2(more.end.x + 5.0, middle + 3.5), input.word(value), HORIZONTAL_ALIGNMENT_LEFT, control.end.x - more.end.x - 5.0, 10, ResolvePanel.WARN if staged else ResolvePanel.TEXT)
	if (input.overridden or staged) and not (staged and inputs.staged[input.key()] == null):
		var back := Rect2(rect.end.x - 14.0, rect.position.y + 3.0, 13.0, rect.size.y - 6.0)
		var centre := back.get_center()
		panel.draw_arc(centre, 4.0, PI * 0.2, PI * 1.7, 10, Color(ResolvePanel.TEXT, 0.7), 1.1, true)
		panel.draw_line(centre + Vector2(1.5, -5.5), centre + Vector2(3.4, -2.2), Color(ResolvePanel.TEXT, 0.7), 1.1, true)
		panel.draw_line(centre + Vector2(3.4, -2.2), centre + Vector2(-0.4, -1.8), Color(ResolvePanel.TEXT, 0.7), 1.1, true)
		panel._hit(back.grow(2.0), func() -> void: act.call(func() -> void: inputs.stage(input, null)))


## Two bars, the upper as it is and the lower as it would be, on one scale.
func _pair(panel: ResolvePanel, at: Vector2, width: float, label: String, before: float, after: float, text: Callable, font: Font, bold: Font) -> void:
	panel.draw_string(font, at + Vector2(0.0, 11.0), label, HORIZONTAL_ALIGNMENT_LEFT, 50.0, 9, Color(ResolvePanel.TEXT, 0.7))
	var most := maxf(maxf(before, after), 0.0001)
	var track := Rect2(at.x + 54.0, at.y + 2.0, width - 54.0 - 96.0, 5.0)
	panel.draw_rect(Rect2(track.position, Vector2(track.size.x * before / most, 5.0)), Color(1, 1, 1, 0.4))
	var changed := not is_equal_approx(before, after)
	var tone := ResolvePanel.TEXT if not changed else (ResolvePanel.LIT if after < before else ResolvePanel.WARN)
	panel.draw_rect(Rect2(track.position + Vector2(0.0, 7.0), Vector2(track.size.x * after / most, 5.0)), Color(tone, 0.9))
	var words := str(text.call(before)) if not changed else "%s → %s" % [text.call(before), text.call(after)]
	panel.draw_string(bold, Vector2(track.end.x + 6.0, at.y + 11.0), words, HORIZONTAL_ALIGNMENT_RIGHT, 90.0, 10, tone)


func _draw_dry(panel: ResolvePanel, room: Rect2, font: Font, bold: Font) -> void:
	var fresh := inputs.dry_fresh
	panel.draw_string(bold, room.position + Vector2(0.0, 10.0), "DRY RUN", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ResolvePanel.ACCENT, 0.95))
	panel.draw_circle(room.position + Vector2(58.0, 6.5), 3.0, ResolvePanel.LIT if fresh else ResolvePanel.STEEL)
	panel.draw_string(font, room.position + Vector2(66.0, 10.0), ("of %d staged" % inputs.staged.size() if not inputs.staged.is_empty() else "the plan as it is") if fresh else "asking", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, ResolvePanel.DIM)
	var y := room.position.y + 18.0
	if inputs.error:
		panel.draw_string(font, Vector2(room.position.x, y + 10.0), inputs.error, HORIZONTAL_ALIGNMENT_LEFT, room.size.x, 9, ResolvePanel.BAD)
		y += 16.0
	for part in PARTS:
		var now := inputs.plan_of("now", part[0])
		var would := inputs.plan_of("would", part[0])
		if now.is_empty() or would.is_empty():
			continue
		panel.draw_string(bold, Vector2(room.position.x, y + 10.0), part[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ResolvePanel.TEXT, 0.8))
		if int(would["unplaced"]) > 0:
			panel.draw_string(font, Vector2(room.position.x, y + 10.0), "%d jobs no node" % int(would["unplaced"]), HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 9, ResolvePanel.BAD)
		y += 15.0
		_pair(panel, Vector2(room.position.x, y), room.size.x, "$/h", float(now["rate"]), float(would["rate"]), func(amount: float) -> String: return "$%.2f" % amount, font, bold)
		y += 17.0
		_pair(panel, Vector2(room.position.x, y), room.size.x, "horizon", float(now["horizon"]), float(would["horizon"]), func(amount: float) -> String: return SlurmQueue.age_text(amount), font, bold)
		y += 19.0
		for type: String in would["types"]:
			var counts: Dictionary = would["types"][type]
			panel.draw_string(font, Vector2(room.position.x, y + 9.0), type, HORIZONTAL_ALIGNMENT_LEFT, 72.0, 8, Color(ResolvePanel.TEXT, 0.6))
			var x := room.position.x + 76.0
			for kind in [["keep", ResolvePanel.STEEL, true], ["add", ResolvePanel.LIT, false], ["release", ResolvePanel.BAD, false]]:
				for tile in mini(int(counts[kind[0]]), 14):
					var box := Rect2(x, y + 1.0, 8.0, 9.0)
					if kind[2]:
						panel.draw_rect(box, Color(kind[1], 0.8))
					else:
						panel.draw_rect(box, Color(kind[1], 0.18))
						panel.draw_rect(box, kind[1], false, 1.0)
						panel.draw_line(box.get_center() - Vector2(2.0, 0.0), box.get_center() + Vector2(2.0, 0.0), kind[1], 1.0)
						if kind[0] == "add":
							panel.draw_line(box.get_center() - Vector2(0.0, 2.0), box.get_center() + Vector2(0.0, 2.0), kind[1], 1.0)
					x += 10.0
			var before: Dictionary = now["types"].get(type, {"keep": 0, "add": 0, "release": 0})
			var was := int(before["keep"]) + int(before["add"])
			var will := int(counts["keep"]) + int(counts["add"])
			panel.draw_string(bold, Vector2(room.position.x, y + 9.5), str(will) if was == will else "%d → %d" % [was, will], HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 10, ResolvePanel.TEXT if was == will else (ResolvePanel.LIT if will < was else ResolvePanel.WARN))
			y += 13.0
		y += 7.0
	panel.draw_line(Vector2(room.position.x, y), Vector2(room.end.x, y), ResolvePanel.EDGE, 1.0)
	y += 5.0
	panel.draw_string(bold, Vector2(room.position.x, y + 10.0), "CHANGES", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ResolvePanel.ACCENT, 0.95))
	panel.draw_string(font, Vector2(room.position.x, y + 10.0), "r%d%s" % [inputs.revision, "" if inputs.persisted else " · not kept over a restart"], HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 8, ResolvePanel.DIM if inputs.persisted else ResolvePanel.WARN)
	y += 15.0
	var now_at := ApiSource.now()
	for entry in inputs.entries:
		if y + 24.0 > room.end.y or not entry is Dictionary:
			break
		var kill := str(entry.get("kind", "")) == "advisory"
		panel.draw_rect(Rect2(room.position.x, y + 1.0, 2.0, 21.0), ResolvePanel.BAD if kill else ResolvePanel.ACCENT)
		var changes: Array = entry["changes"] if entry.get("changes") is Array else []
		var what := "advisory" if kill else ""
		if not kill and not changes.is_empty():
			var change: Dictionary = changes[0]
			var input := inputs.by_key(str(change.get("name", "")) + ("@" + str(change["scope"]) if change.get("scope") is String and change["scope"] != "" else ""))
			what = "%s %s → %s" % [input.label() if input else str(change.get("name", "")), input.word(change.get("from")) if input else str(change.get("from")), input.word(change.get("to")) if input else str(change.get("to"))]
			if changes.size() > 1:
				what += " +%d" % (changes.size() - 1)
		panel.draw_string(bold, Vector2(room.position.x + 7.0, y + 10.0), what, HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 46.0, 9, ResolvePanel.TEXT)
		panel.draw_string(font, Vector2(room.position.x, y + 10.0), SlurmQueue.age_text(maxf(now_at - Timestamps.parse(str(entry.get("at", ""))), 0.0)), HORIZONTAL_ALIGNMENT_RIGHT, room.size.x, 9, ResolvePanel.DIM)
		panel.draw_string(font, Vector2(room.position.x + 7.0, y + 20.5), "%s · %s" % [str(entry.get("operator", "")), str(entry.get("reason", ""))], HORIZONTAL_ALIGNMENT_LEFT, room.size.x - 8.0, 8, Color(ResolvePanel.TEXT, 0.5))
		y += 25.0


func _draw_foot(panel: ResolvePanel, room: Rect2, font: Font, bold: Font, why: String) -> bool:
	panel.draw_line(Vector2(room.position.x, room.position.y - 3.0), Vector2(room.end.x, room.position.y - 3.0), ResolvePanel.EDGE, 1.0)
	var count := inputs.staged.size()
	var chip := Rect2(room.position.x, room.position.y + 3.0, 74.0, 18.0)
	panel.draw_rect(chip, Color(ResolvePanel.WARN, 0.16 if count > 0 else 0.03))
	panel.draw_rect(chip, Color(ResolvePanel.WARN, 0.8 if count > 0 else 0.25), false, 1.0)
	var mark := chip.position + Vector2(10.0, 9.0)
	panel.draw_colored_polygon(PackedVector2Array([mark + Vector2(0.0, -4.0), mark + Vector2(4.0, 0.0), mark + Vector2(0.0, 4.0), mark + Vector2(-4.0, 0.0)]), Color(ResolvePanel.WARN, 1.0 if count > 0 else 0.35))
	panel.draw_string(bold, chip.position + Vector2(20.0, 13.0), "%d staged" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(ResolvePanel.WARN, 1.0 if count > 0 else 0.4))
	var x := chip.end.x + 8.0
	var wanted := false
	var right := room.end.x
	for button in [["clear", func() -> void: inputs.clear(), count > 0 and phase == EDIT], ["↶ mine", func() -> void: key(KEY_Z, true, str(panel.seat.get("operator", ""))), phase == EDIT and why.is_empty()]]:
		var width := font.get_string_size(button[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 16.0
		panel._button(Rect2(right - width, room.position.y + 3.0, width, 18.0), button[0], ResolvePanel.STEEL, button[2], font, button[1])
		right -= width + 5.0
	var bar := Rect2(x, room.position.y + 2.0, right - x - 4.0, 20.0)
	if not why.is_empty():
		ResolvePanel.paint_level(panel, panel.levers.by_id(SolverInputs.LEVER), bar.position + Vector2(8.0, 10.0), ResolvePanel.STEEL)
		panel.draw_string(font, bar.position + Vector2(20.0, 14.0), why, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x - 20.0, 10, ResolvePanel.STEEL)
		return false
	match phase:
		EDIT:
			if notice != "" and count == 0:
				panel.draw_string(font, bar.position + Vector2(0.0, 14.0), notice, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x, 10, ResolvePanel.LIT if notice_good else ResolvePanel.BAD)
			elif count == 0:
				var input := current()
				if input != null:
					var said := input.meaning
					if input.overridden:
						said = "%s · %s ago · %s" % [input.changed_by, SlurmQueue.age_text(maxf(ApiSource.now() - Timestamps.parse(input.changed_at), 0.0)), input.reason]
					panel.draw_string(font, bar.position + Vector2(0.0, 14.0), said, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x, 9, ResolvePanel.ACCENT if input.overridden else Color(ResolvePanel.TEXT, 0.55))
			else:
				panel._button(bar, "⏎ reason, then apply" if inputs.ready() else ("dry run…" if inputs.error.is_empty() else inputs.error), ResolvePanel.WARN if inputs.error.is_empty() else ResolvePanel.BAD, inputs.ready(), font, func() -> void: enter(""))
		REASON:
			panel.draw_string(font, bar.position + Vector2(0.0, 14.0), "reason", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ResolvePanel.TEXT, 0.7))
			panel._edit.position = bar.position + Vector2(44.0, 0.0)
			panel._edit.size = Vector2(bar.size.x - 44.0, 20.0)
			wanted = true
		ARMED:
			var share := clampf(held / ResolveLevers.HOLD_SECONDS, 0.0, 1.0)
			panel.draw_rect(bar, Color(ResolvePanel.WARN, 0.08))
			panel.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(ResolvePanel.WARN, 0.55))
			panel.draw_rect(bar, Color(ResolvePanel.WARN, 0.9), false, 1.0)
			panel.draw_string(bold, bar.position + Vector2(0.0, 14.0), "hold ⏎ to apply %d · %s" % [count, reason], HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 10, ResolvePanel.TEXT)
			panel._hit(bar, func() -> void: panel._mouse_hold = true)
		SENDING:
			panel.draw_string(font, bar.position + Vector2(0.0, 14.0), "sent", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ResolvePanel.TEXT, 0.7))
	return wanted

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name AutovonFacts
extends RefCounted
## The AUTOVON controls on a merge queue by the numbers, for their card in the AUTOVON group on the
## queue's panel: the control server's `autovon` object (see README) says the repository it holds,
## whether its writes are paused, what runs, the entry the operator picked, the direct merge's
## plan for it (read when it was picked: the merge the server would run, the branch-rule changes a
## bypass needs, or why it cannot run) and the tail of the bump log. Pure: parse() reads the
## snapshot's object, card() draws it.

const DIM := Color(1, 1, 1, 0.35)


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _int(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


static func _text(value: Variant) -> String:
	return str(value) if value is String or value is int or value is float else ""


static func _lines(value: Variant) -> PackedStringArray:
	var lines := PackedStringArray()
	for line in (value if value is Array else []):
		if str(line).strip_edges():
			lines.append(str(line))
	return lines


## The snapshot's `autovon` object, normalised ({} without one; {"enabled": false} when the server
## serves no AUTOVON): the repository and branch held, the allowed repositories, paused, what runs,
## the picked entry {number, title, state, position}, the plan {ready, resolving, error, verb, admin,
## changes, merge, mss, review, base, head}, the last bump line and the log tail.
static func parse(raw: Variant) -> Dictionary:
	var data := _dict(raw)
	if data.is_empty():
		return {}
	if not data.get("enabled", false):
		return {"enabled": false}
	var target := _dict(data.get("target"))
	var plan := _dict(data.get("plan"))
	var picked := {}
	if _int(target.get("number")) > 0:
		picked = {"number": _int(target.get("number")), "title": _text(target.get("title")), "state": _text(target.get("state")), "position": _int(target.get("position"))}
	return {"enabled": true, "repo": _text(data.get("repo")), "branch": _text(data.get("branch")), "repos": _lines(data.get("repos")),
		"paused": bool(data.get("paused", false)), "busy": _text(data.get("busy")), "target": picked,
		"plan": {"ready": bool(plan.get("ready", false)), "resolving": bool(plan.get("resolving", false)), "error": _text(plan.get("error")), "verb": _text(plan.get("verb")),
			"admin": bool(plan.get("admin", false)), "changes": _lines(plan.get("changes")), "merge": _text(plan.get("merge")), "mss": _text(plan.get("mss")),
			"review": _text(plan.get("review")), "base": _text(plan.get("base")), "head": _text(plan.get("head"))},
		"last": _text(data.get("last")), "log": _lines(data.get("log"))}


## The caption's colour: paused amber, running in the accent, off dim, else green.
static func state_color(data: Dictionary) -> Color:
	if not data.get("enabled", false):
		return DIM
	if data.get("paused", false):
		return Header.TONES["warn"]
	if str(data.get("busy", "")):
		return DetectionOverlay.ACCENT
	return Palette.TONES["good"]


static func badge_of(data: Dictionary) -> String:
	if not data.get("enabled", false):
		return "OFF"
	if data.get("paused", false):
		return "PAUSED"
	if str(data.get("busy", "")):
		return "RUNNING"
	return "LIVE"


## The picked entry's words: `#42 fix the thing` ("" without one).
static func target_words(data: Dictionary) -> String:
	var target: Dictionary = data.get("target", {})
	if target.is_empty():
		return ""
	return ("#%d %s" % [int(target.get("number", 0)), str(target.get("title", ""))]).strip_edges()


## The direct merge's plan as a dot: green a plain rebase, red a bypass of the branch rules too
## (--admin, the rules changed and put back), amber while the server reads the PR, dim when it
## cannot run (the server's reason); the exact merge and every change in the hover box.
static func merge_row(data: Dictionary) -> Dictionary:
	var plan: Dictionary = data.get("plan", {})
	var changes: PackedStringArray = plan.get("changes", PackedStringArray())
	var tip := PackedStringArray()
	if str(plan.get("merge", "")):
		tip.append(str(plan["merge"]))
	for change in changes:
		tip.append("sets %s" % str(change))
	if not changes.is_empty():
		tip.append("reverts every change after")
	if plan.get("ready", false):
		var count := " · %d changes" % changes.size() if changes.size() > 0 else ""
		if plan.get("admin", false):
			return CardRows.dot("merge", Palette.TONES["bad"], "%s · bypasses the queue and the rules%s" % [str(plan.get("verb", "")), count], tip)
		return CardRows.dot("merge", Palette.TONES["good"], "%s · bypasses the queue%s" % [str(plan.get("verb", "")), count], tip)
	if plan.get("resolving", false):
		return CardRows.dot("merge", Header.TONES["warn"], "reading the PR…", tip)
	var error := str(plan.get("error", ""))
	if error:
		return CardRows.dot("merge", DIM, "not possible: %s" % error.left(60), PackedStringArray([error]))
	return CardRows.dot("merge", DIM, "no plan yet", tip)


## The card: AUTOVON in its state's colour with the repository and branch held and the state as
## the badge (LIVE, PAUSED, RUNNING, OFF), the picked entry as badges in its state's colour (or that
## none is picked), the direct merge's plan as a dot, what runs, the last bump line as a dot; the
## bump log's tail is the tooltip.
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var repo := str(data.get("repo", ""))
	var text := "%s · %s" % [repo, str(data.get("branch", ""))] if repo else ("no queue selected" if data.get("enabled", false) else "no controls served")
	var caption := {"name": "AUTOVON", "color": state_color(data), "text": text, "badge": badge_of(data), "badge_color": state_color(data)}
	var rows: Array[Dictionary] = []
	if not data.get("enabled", false):
		return {"caption": caption, "rows": rows, "tooltip": ""}
	var target: Dictionary = data.get("target", {})
	if target.is_empty():
		rows.append(CardRows.dot("target", DIM, "none picked: click an entry on the lane"))
	else:
		var tip := PackedStringArray([target_words(data), "%s · position %d" % [str(target.get("state", "")), int(target.get("position", 0))]])
		rows.append(CardRows.badges("target", ["#%d" % int(target.get("number", 0)), str(target.get("title", "")).left(28)], QueueFacts.color_of(str(target.get("state", ""))), [tip, tip]))
		rows.append(merge_row(data))
	var busy := str(data.get("busy", ""))
	if busy:
		rows.append(CardRows.dot("runs", DetectionOverlay.ACCENT, busy.left(50)))
	var last := str(data.get("last", ""))
	var log: PackedStringArray = data.get("log", PackedStringArray())
	rows.append(CardRows.dot("last", Palette.TONES["good"] if last else DIM, last.left(60) if last else "no bump yet", log))
	return {"caption": caption, "rows": rows, "tooltip": "\n".join(log)}

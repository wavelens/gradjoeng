# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HealFacts
extends RefCounted
## The smart-retry healer by the numbers, for its card in the HEAL group on the server's panel: the
## control server's `heal` object (see README) says the mode, the retry budget used this hour, the
## breaker, the last pass, the recent decisions and the verdict it reached on each failed build or
## exec job. Pure: parse() reads the snapshot's object, card() draws it, verdict_row() gives a
## build's or an exec job's card its heal pip.

## The pip colour of each decision: retried green, a failed retry red, an observed (would retry)
## one in the accent, skipped amber, noted in the info tone, not infra dim, denied in the store's
## purple.
const ACTION_TONES := {"retried": "good", "retry-failed": "bad", "observed": "accent", "observe": "accent", "skipped": "warn",
	"noted": "info", "not-infra": "dim", "denied": "deny"}
## The words a verdict pip carries on a build's or an exec job's card.
const ACTION_TEXTS := {"retried": "infra · retried", "retry-failed": "infra · retry failed", "observed": "infra · would retry",
	"observe": "infra · would retry", "skipped": "infra · skipped", "noted": "transient · server retries", "not-infra": "not infra",
	"denied": "denied"}
const DIM_PIP := Color(1, 1, 1, 0.35)
## A pass older than this many seconds (two polls) reads as stale.
const STALE_SECONDS := 360.0


static func tone(action: String) -> Color:
	match ACTION_TONES.get(action, "info"):
		"good":
			return Palette.TONES["good"]
		"bad":
			return Palette.TONES["bad"]
		"accent":
			return DetectionOverlay.ACCENT
		"warn":
			return Header.TONES["warn"]
		"dim":
			return DIM_PIP
		"deny":
			return Palette.STORE
	return Palette.TONES["info"]


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _int(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


static func _float(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


static func _text(value: Variant) -> String:
	return str(value) if value is String or value is int or value is float else ""


## The snapshot's `heal` object, normalised ({} without one): the mode, the budget, the breaker, the
## last hour's counts, the last pass, the recent decisions (oldest first) and the verdicts by
## `<kind>:<id>`. Unknown fields are ignored.
static func parse(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var budget := _dict(raw.get("budget"))
	var breaker := _dict(raw.get("breaker"))
	var counts := _dict(raw.get("counts"))
	var decisions: Array[Dictionary] = []
	for row in (raw.get("decisions") if raw.get("decisions") is Array else []):
		if row is Dictionary:
			decisions.append({"kind": _text(row.get("kind")), "id": _text(row.get("id")), "name": _text(row.get("name")),
				"verdict": _text(row.get("verdict")), "sig": _text(row.get("sig")), "action": _text(row.get("action")),
				"why": _text(row.get("why")), "at": _text(row.get("at")), "by": _text(row.get("by")), "outcome": _text(row.get("outcome"))})
	var verdicts := {}
	var raw_verdicts := _dict(raw.get("verdicts"))
	for key in raw_verdicts:
		var entry := _dict(raw_verdicts[key])
		if not entry.is_empty():
			verdicts[str(key)] = {"verdict": _text(entry.get("verdict")), "action": _text(entry.get("action")), "sig": _text(entry.get("sig")), "at": _text(entry.get("at"))}
	return {"present": bool(raw.get("present", false)), "enabled": bool(raw.get("enabled", false)), "mode": _text(raw.get("mode")),
		"used": _int(budget.get("used")), "per_hour": _int(budget.get("per_hour")), "left": _int(budget.get("left")),
		"breaker_open": bool(breaker.get("open", false)), "breaker_until": _float(breaker.get("until")),
		"consecutive": _int(breaker.get("consecutive")), "threshold": _int(breaker.get("threshold")),
		"counts": {"retried": _int(counts.get("retried")), "skipped": _int(counts.get("skipped")), "noted": _int(counts.get("noted")), "denied": _int(counts.get("denied"))},
		"pass_age": _float(raw.get("pass_age")), "pass_error": _text(raw.get("pass_error")), "watch": _int(raw.get("watch")),
		"rules": _int(raw.get("rules")), "deny": _int(raw.get("deny")), "busy": _text(raw.get("busy")),
		"decisions": decisions, "verdicts": verdicts}


## The healer's verdict on a body ({} without one): the first of `ids` (a build's derivation build,
## then its build id; an exec job's id) the verdicts know, as `<kind>:<id>`.
static func verdict_of(heal: Dictionary, kind: String, ids: Array) -> Dictionary:
	var verdicts: Dictionary = heal.get("verdicts", {})
	for id in ids:
		var key := "%s:%s" % [kind, str(id).trim_prefix("exec:")]
		if verdicts.has(key):
			return verdicts[key]
	return {}


## A build's or an exec job's heal row: one pip in the decision's colour (a square when the operator
## fired it) with the verdict's words; the signature in the row's value stays short.
static func verdict_row(verdict: Dictionary) -> Dictionary:
	if verdict.is_empty():
		return {}
	var action := str(verdict.get("action", ""))
	var text: String = ACTION_TEXTS.get(action, action if action else "no verdict")
	var pip := {"shape": "dot", "color": tone(action), "tip": PackedStringArray([text, str(verdict.get("sig", "")), str(verdict.get("at", "")).substr(11, 5)])}
	return CardRows.pips_of("heal", [pip], text)


static func badge_of(data: Dictionary) -> String:
	if not data.get("present", false):
		return "NO STATE"
	if data.get("breaker_open", false):
		return "BREAKER OPEN"
	if not data.get("enabled", true):
		return "OFF"
	return str(data.get("mode", "")).to_upper()


static func mode_color(data: Dictionary) -> Color:
	if not data.get("present", false) or not data.get("enabled", true):
		return Palette.TONES["bad"]
	if data.get("breaker_open", false):
		return Palette.TONES["bad"]
	return Palette.TONES["good"] if data.get("mode", "") == "live" else Header.TONES["warn"]


## The card: the caption (HEAL in the mode's colour: green live, amber observe, red off or open;
## the rule and blacklist counts; the mode as the badge), then the hour's retry budget as a bar (green,
## amber past half, red when spent), the breaker as a dot with its count or its end, a pip per
## recent decision in its action's colour (a square for an operator's), and the last pass as a
## dot: fresh, stale, or in error. The decisions' words are the tooltip.
static func card(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	var rules := int(data.get("rules", 0))
	var deny := int(data.get("deny", 0))
	var caption := {"name": "HEAL", "color": mode_color(data), "text": "%s · %d rules · %d blacklisted" % [str(data.get("mode", "")) if data.get("mode", "") else "no mode", rules, deny], "badge": badge_of(data)}
	var rows: Array[Dictionary] = []
	var used := int(data.get("used", 0))
	var per_hour := int(data.get("per_hour", 0))
	var share := float(used) / float(maxi(per_hour, 1))
	var budget_color: Color = Palette.TONES["good"] if share < 0.5 else (Header.TONES["warn"] if share < 1.0 else Palette.TONES["bad"])
	rows.append(CardRows.bar("budget", share, budget_color, "%d/%d this hour" % [used, per_hour]))
	if data.get("breaker_open", false):
		var until := float(data.get("breaker_until", 0.0))
		rows.append(CardRows.dot("breaker", Palette.TONES["bad"], "open until %s" % Topology.clock(until) if until > 0.0 else "open"))
	else:
		rows.append(CardRows.dot("breaker", Palette.TONES["good"], "ok · %d/%d" % [int(data.get("consecutive", 0)), int(data.get("threshold", 0))]))
	var pips: Array[Dictionary] = []
	var decisions: Array = data.get("decisions", [])
	var words := PackedStringArray()
	for decision in decisions:
		var action := str(decision.get("action", ""))
		var by := str(decision.get("by", "daemon"))
		pips.append({"shape": "square" if by not in ["", "daemon"] else "dot", "color": tone(action),
			"tip": PackedStringArray([str(decision.get("name", "")), "%s · %s" % [ACTION_TEXTS.get(action, action if action else "no verdict"), str(decision.get("sig", ""))], "%s by %s" % [str(decision.get("at", "")).substr(11, 5), by if by else "daemon"]])})
		words.append("%s %s %s: %s (%s)" % [str(decision.get("at", "")).substr(11, 5), Palette.MARKERS.get("retry" if action == "retried" else ("bad" if action == "retry-failed" else "info")), str(decision.get("name", "")), action, str(decision.get("sig", ""))])
	var counts: Dictionary = data.get("counts", {})
	var value := "none yet" if pips.is_empty() else "%d retried · %d skipped" % [int(counts.get("retried", 0)), int(counts.get("skipped", 0))]
	rows.append(CardRows.pips_of("verdicts", pips, value))
	var age := float(data.get("pass_age", 0.0))
	var error := str(data.get("pass_error", ""))
	var watch := int(data.get("watch", 0))
	if not data.get("present", false):
		rows.append(CardRows.dot("pass", Palette.TONES["bad"], "no healer state"))
	elif error:
		rows.append(CardRows.dot("pass", Palette.TONES["bad"], "error: %s" % error))
	else:
		var fresh := age <= STALE_SECONDS
		var text := "%s ago" % CardRows.age(age) if fresh else "stale · %s ago" % CardRows.age(age)
		if watch > 0:
			text += " · %d watched" % watch
		rows.append(CardRows.dot("pass", Palette.TONES["good"] if fresh else Header.TONES["warn"], text))
	var busy := str(data.get("busy", ""))
	if busy:
		rows.append(CardRows.badges("", ["RUNNING %s" % busy], DetectionOverlay.ACCENT))
	return {"caption": caption, "rows": rows, "tooltip": "\n".join(words)}

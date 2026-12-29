# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name QueueFacts
extends RefCounted
## A GitHub merge queue by the numbers, for its card: the fleet feed's `merge_queues` rows (one per
## GitHub-connected project: the repository, the branch, the entries in queue order with their
## state, checks, estimate and the task and evaluation each pull request ties to; see README),
## drawn as a lane of entry tiles, a bar per entry at the head, the head's checks as pips and the
## feed's age as a dot; the words live in the hover boxes and the tooltip. Pure: of() gathers,
## card() draws, link_of() finds the entry an evaluation stands for, pip_row() gives that
## evaluation's card its queue pip.

## Entries at the head of the queue with a bar of their own.
const ENTRY_ROWS := 6
## A queue read older than this many seconds (three polls) reads as stale.
const STALE_SECONDS := 100.0
## Failing check names a hover box lists at most.
const CHECK_NAMES := 4
const DIM := Color(1, 1, 1, 0.35)
## The share of the bar each state fills when nothing finer is known.
const SHARES := {"LOCKED": 1.0, "MERGEABLE": 0.95, "AWAITING_CHECKS": 0.3, "QUEUED": 0.08, "UNMERGEABLE": 0.0}


## The entry state's colour: merging in the build blue, ready green, checks amber, queued the
## queue tone, stuck red; unknown dim.
static func color_of(state: String) -> Color:
	match state:
		"LOCKED":
			return Palette.state("building")
		"MERGEABLE":
			return Palette.state("completed")
		"AWAITING_CHECKS":
			return Header.TONES["warn"]
		"QUEUED":
			return Palette.state("queued")
		"UNMERGEABLE":
			return Palette.state("failed")
	return DIM


## The evaluation an entry stands for: the task's last evaluation when the view knows it, else the
## newest evaluation of the entry's task; null without one.
static func evaluation_of(world: World, entry: Dictionary) -> Bodies.Evaluation:
	if world == null:
		return null
	var id := str(entry.get("evaluation", ""))
	if id and world.evaluations.has(id):
		return world.evaluations[id]
	var task := str(entry.get("task_id", ""))
	if task.is_empty():
		return null
	var newest: Bodies.Evaluation = null
	for evaluation in world.evaluations.values():
		if evaluation.group == task and (newest == null or evaluation.born > newest.born):
			newest = evaluation
	return newest


## A queue's numbers for its card ({} when the feed has no such queue): the feed's row with each
## entry joined to the evaluation it stands for (its id, name and phase).
static func of(fleet: Fleet, repo: String, world: World = null) -> Dictionary:
	var queue := fleet.queue_of(repo) if fleet else null
	if queue == null:
		return {}
	var entries: Array[Dictionary] = []
	for entry in queue.entries:
		var row: Dictionary = entry.duplicate(true)
		var evaluation := evaluation_of(world, entry)
		row["evaluation_id"] = evaluation.id if evaluation else ""
		row["evaluation_name"] = Celestials.evaluation_name(world, evaluation) if evaluation else ""
		row["evaluation_phase"] = evaluation.phase if evaluation else ""
		entries.append(row)
	return {"id": queue.repo, "repo": queue.repo, "label": queue.label, "project": queue.project, "branch": queue.branch,
		"entries": entries, "total": queue.total, "known": queue.known, "age_s": queue.age_s, "error": queue.error, "tasks": queue.tasks}


## The queue entry an evaluation stands for ({} without one): the entry naming it as the task's
## last evaluation, else one whose task the evaluation belongs to; with the queue's card data.
static func link_of(fleet: Fleet, world: World, evaluation_id: String) -> Dictionary:
	if fleet == null or world == null or not world.evaluations.has(evaluation_id):
		return {}
	var evaluation: Bodies.Evaluation = world.evaluations[evaluation_id]
	for queue in fleet.queues:
		for entry in queue.entries:
			var by_id: bool = entry.get("evaluation", "") == evaluation_id
			var by_task: bool = entry.get("task_id", "") != "" and evaluation.group == entry.get("task_id", "")
			if by_id or by_task:
				return {"queue": of(fleet, queue.repo, world), "entry": entry}
	return {}


## The share of an entry's bar: merging full, ready nearly, checks by the checks that ended (else
## by the time queued against the estimate), queued a sliver, stuck none.
static func share_of(entry: Dictionary) -> float:
	var state := str(entry.get("state", ""))
	if state == "AWAITING_CHECKS":
		var checks: Dictionary = entry.get("checks", {})
		var total := int(checks.get("total", 0))
		if total > 0:
			return clampf(float(int(checks.get("passed", 0)) + checks.get("failed", []).size()) / float(total), 0.05, 0.95)
		var age := float(entry.get("age_s", -1))
		var eta := float(entry.get("eta_s", -1))
		if age >= 0.0 and eta > 0.0:
			return clampf(age / (age + eta), 0.05, 0.95)
	return float(SHARES.get(state, 0.0))


## The hover lines behind an entry's tile, bar and pip: the pull request, its place and state, how
## long it has queued and the estimate, its checks, who and from where, and the task or evaluation
## it stands for.
static func tip_of(entry: Dictionary, total: int = 0) -> PackedStringArray:
	var lines := PackedStringArray(["#%d %s" % [int(entry.get("number", 0)), str(entry.get("title", "")).left(60)]])
	var place := "%d of %d" % [int(entry.get("position", 0)), maxi(total, int(entry.get("position", 0)))]
	var flags := PackedStringArray()
	if entry.get("jump", false):
		flags.append("jump")
	if entry.get("solo", false):
		flags.append("solo")
	if str(entry.get("stack", "")):
		flags.append("stack %s" % str(entry["stack"]))
	if entry.get("draft", false):
		flags.append("draft")
	lines.append("%s · %s%s" % [place, str(entry.get("word", "")), "" if flags.is_empty() else " · " + " · ".join(flags)])
	var age := int(entry.get("age_s", -1))
	var eta := int(entry.get("eta_s", -1))
	if age >= 0 or eta >= 0:
		lines.append(("queued %s ago" % CardRows.age(age) if age >= 0 else "queued") + (" · eta %s" % CardRows.age(eta) if eta >= 0 else ""))
	var checks: Dictionary = entry.get("checks", {})
	if int(checks.get("total", 0)) > 0:
		var failed: Array = checks.get("failed", [])
		lines.append("checks: %d failing · %d running · %d ok" % [failed.size(), int(checks.get("pending", 0)), int(checks.get("passed", 0))])
		for index in mini(failed.size(), CHECK_NAMES):
			lines.append("  ✗ %s" % str(failed[index]).left(48))
		if failed.size() > CHECK_NAMES:
			lines.append("  +%d more failing" % (failed.size() - CHECK_NAMES))
	var who := str(entry.get("author", ""))
	var branch := str(entry.get("branch", ""))
	if who or branch:
		lines.append(("by %s" % who if who else "") + (" · " if who and branch else "") + (branch.left(40) if branch else ""))
	if str(entry.get("evaluation_name", "")):
		lines.append("evaluation: %s · %s" % [str(entry["evaluation_name"]).left(40), str(entry.get("evaluation_phase", ""))])
	elif str(entry.get("task", "")):
		lines.append("task: %s" % str(entry["task"]).left(48))
	return lines


## One line per entry for the card's tooltip: `3 #42 checks · the title`.
static func words_of(entries: Array) -> String:
	var words := PackedStringArray()
	for entry in entries:
		words.append("%d #%d %s · %s" % [int(entry.get("position", 0)), int(entry.get("number", 0)), str(entry.get("word", "")), str(entry.get("title", "")).left(50)])
	return "\n".join(words)


static func badge_of(data: Dictionary, selected: bool, autovon: Dictionary) -> Array:
	if autovon.get("paused", false):
		return ["PAUSED", Header.TONES["warn"]]
	if str(autovon.get("busy", "")):
		return ["BUMPING", DetectionOverlay.ACCENT]
	if selected:
		return ["SELECTED", DetectionOverlay.ACCENT]
	if not data.get("known", false):
		return ["NO READ", Palette.TONES["bad"]]
	return ["", DetectionOverlay.ACCENT]


## The card: the caption (the project in the head entry's colour, the depth and the branch, a
## badge: PAUSED or BUMPING from the AUTOVON controls, SELECTED while the server holds it, NO READ
## before the feed read it), then the lane: a tile per entry in queue order in its state's colour
## (a stacked entry marked, the one `outlined` outlined), a bar per entry at the head (its share
## by state, checks or estimate, the state's word and the estimate as the value), the head's
## checks as pips (red failing, amber running), the feed's read as a dot (fresh, stale, or the
## error), and the AUTOVON controls' state as a dot when the control server reports them. The
## entries' words are the tooltip; every glyph's hover box carries the entry's facts. A click on
## a lane tile picks that entry for the AUTOVON controls (the panel maps the tile to `entries`).
static func card(data: Dictionary, selected: bool = false, autovon: Dictionary = {}, outlined: int = 0) -> Dictionary:
	if data.is_empty():
		return {}
	var entries: Array = data.get("entries", [])
	var total := maxi(int(data.get("total", 0)), entries.size())
	var head: Dictionary = entries[0] if not entries.is_empty() else {}
	var color := color_of(str(head.get("state", ""))) if not head.is_empty() else (Palette.kind("queue") if data.get("known", false) else Palette.TONES["bad"])
	var badge: Array = badge_of(data, selected, autovon)
	var caption := {"name": str(data.get("label", data.get("repo", ""))), "color": color, "text": "%d queued · %s" % [total, str(data.get("branch", ""))], "badge": badge[0], "badge_color": badge[1]}
	var rows: Array[Dictionary] = []
	var tiles: Array[Dictionary] = []
	for entry in entries:
		var number := int(entry.get("number", 0))
		tiles.append(CardRows.tile(color_of(str(entry.get("state", ""))), true, outlined > 0 and number == outlined, str(entry.get("stack", "")) != "", tip_of(entry, total)))
	rows.append(CardRows.tiles("lane", tiles, "head #%d" % int(head.get("number", 0)) if not head.is_empty() else "empty"))
	for index in mini(entries.size(), ENTRY_ROWS):
		var entry: Dictionary = entries[index]
		var eta := int(entry.get("eta_s", -1))
		var value := str(entry.get("word", "")) + (" %s" % CardRows.age(eta) if eta >= 0 and str(entry.get("state", "")) != "LOCKED" else "")
		rows.append(CardRows.bar("#%d" % int(entry.get("number", 0)), share_of(entry), color_of(str(entry.get("state", ""))), value, tip_of(entry, total)))
	var checks: Dictionary = head.get("checks", {}) if not head.is_empty() else {}
	if int(checks.get("total", 0)) > 0:
		var pips: Array[Dictionary] = []
		for name in checks.get("failed", []):
			pips.append({"shape": "square", "color": Palette.state("failed"), "tip": PackedStringArray(["✗ %s" % str(name).left(48), "#%d" % int(head.get("number", 0))])})
		for _index in int(checks.get("pending", 0)):
			pips.append({"shape": "dot", "color": Header.TONES["warn"], "tip": PackedStringArray(["running", "#%d" % int(head.get("number", 0))])})
		var failed: int = checks.get("failed", []).size()
		var value := "%d failing" % failed if failed > 0 else ("%d running" % int(checks.get("pending", 0)) if int(checks.get("pending", 0)) > 0 else "all ok")
		rows.append(CardRows.pips_of("checks", pips, value))
	var age := float(data.get("age_s", -1))
	var error := str(data.get("error", ""))
	if not data.get("known", false):
		rows.append(CardRows.dot("feed", Palette.TONES["bad"], error if error else "not read yet"))
	elif error:
		rows.append(CardRows.dot("feed", Palette.TONES["bad"], "last read %s ago · %s" % [CardRows.age(age), error], PackedStringArray([error])))
	elif age > STALE_SECONDS:
		rows.append(CardRows.dot("feed", Header.TONES["warn"], "stale · %s ago" % CardRows.age(age)))
	else:
		rows.append(CardRows.dot("feed", Palette.TONES["good"], "read %s ago" % CardRows.age(maxf(age, 0.0))))
	if not autovon.is_empty():
		rows.append(autovon_row(autovon))
	return {"caption": caption, "rows": rows, "tooltip": words_of(entries)}


## The AUTOVON controls' state as a dot (the server's `autovon` object, AutovonFacts.parse): paused
## amber, a write running in the accent, no controls dim, else green with the picked entry or the
## last bump's words (the bump log's tail in the hover box).
static func autovon_row(autovon: Dictionary) -> Dictionary:
	var last := str(autovon.get("last", ""))
	var tip: PackedStringArray = autovon.get("log", PackedStringArray())
	if tip.is_empty() and last:
		tip = PackedStringArray([last.left(120)])
	var picked := AutovonFacts.target_words(autovon)
	if not autovon.get("enabled", true):
		return CardRows.dot("autovon", DIM, "no controls", tip)
	if autovon.get("paused", false):
		return CardRows.dot("autovon", Header.TONES["warn"], "paused · writes refused", tip)
	if str(autovon.get("busy", "")):
		return CardRows.dot("autovon", DetectionOverlay.ACCENT, str(autovon["busy"]).left(40), tip)
	if picked:
		return CardRows.dot("autovon", Palette.TONES["good"], "live · picked %s" % picked.left(30), tip)
	return CardRows.dot("autovon", Palette.TONES["good"], ("live · " + last.left(36)) if last else "live · no bump yet", tip)


## An evaluation's queue row: one pip in the entry's state colour (a square for a stacked entry)
## with the pull request, its place and its state; the entry's facts in the hover box.
static func pip_row(link: Dictionary) -> Dictionary:
	if link.is_empty():
		return {}
	var entry: Dictionary = link.get("entry", {})
	var total := int(link.get("queue", {}).get("total", 0))
	var pip := {"shape": "square" if str(entry.get("stack", "")) else "dot", "color": color_of(str(entry.get("state", ""))), "tip": tip_of(entry, total)}
	return CardRows.pips_of("queue", [pip], "#%d %d/%d" % [int(entry.get("number", 0)), int(entry.get("position", 0)), maxi(total, int(entry.get("position", 0)))])


## The gate's mode from the console's AUTOVON state (Controls.autovon) for its repository: ""
## (the gate follows its entries) without AUTOVON or for another repository; "override" while a
## flash override runs; "direct" while the console is armed with a direct merge ready to run;
## "paused" while AUTOVON is paused.
static func mode_of(autovon: Dictionary, armed: bool, repo: String) -> String:
	if not autovon.get("enabled", false) or str(autovon.get("repo", "")) != repo:
		return ""
	if str(autovon.get("busy", "")) == "mq_bump":
		return "override"
	var plan: Dictionary = autovon.get("plan", {})
	if armed and plan.get("ready", false):
		return "direct"
	if autovon.get("paused", false):
		return "paused"
	return ""

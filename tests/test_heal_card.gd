# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const DB := "0000aaaa-1111-7bbb-8ccc-00000000dddd"
const JOB := "exec:0000eeee-2222-7fff-8000-0000eeee1111"


static func heal(mode: String = "live") -> Dictionary:
	return {"enabled": true, "mode": mode, "present": true, "budget": {"used": 3, "per_hour": 12, "left": 9},
		"breaker": {"open": false, "until": 0.0, "consecutive": 1, "threshold": 3},
		"counts": {"retried": 3, "skipped": 1, "noted": 2, "denied": 1}, "hourly": {}, "last_pass": 1000.0, "pass_age": 48, "pass_error": "",
		"watch": 2, "rules": 26, "deny": 5, "busy": "",
		"decisions": [
			{"kind": "build", "id": DB, "name": "zlib-1.3", "task": "t", "verdict": "infra", "sig": "copy-back cut", "action": "retried", "why": "", "at": "2026-12-27T23:56:48Z", "by": "daemon", "outcome": ""},
			{"kind": "exec", "id": JOB.trim_prefix("exec:"), "name": "ci-tests", "task": "t", "verdict": "not-infra", "sig": "cargo test failure", "action": "not-infra", "why": "", "at": "2026-12-27T23:57:10Z", "by": "daemon", "outcome": ""},
			{"kind": "build", "id": "db-2", "name": "cuda-lib", "task": "t", "verdict": "infra", "sig": "nsh ssh transport", "action": "denied", "why": "deny-list", "at": "2026-12-27T23:58:00Z", "by": "daemon", "outcome": ""},
			{"kind": "build", "id": "db-3", "name": "manual", "task": "t", "verdict": "infra", "sig": "collateral", "action": "skipped", "why": "budget", "at": "2026-12-27T23:59:00Z", "by": "operator", "outcome": ""}],
		"verdicts": {"build:%s" % DB: {"verdict": "infra", "action": "retried", "sig": "copy-back cut", "at": "2026-12-27T23:56:48Z"},
			JOB: {"verdict": "not-infra", "action": "not-infra", "sig": "cargo test failure", "at": "2026-12-27T23:57:10Z"}}}


static func group() -> Dictionary:
	return {"id": "heal", "title": "HEAL", "kind": "sun", "lines": ["mode live · budget 3/12 used this hour · breaker ok (1/3)"], "controls": [
		{"id": "heal_status", "key": "H", "label": "heal status", "needs": "heal", "two_press": false, "mutates": false, "enabled": true, "hint": ""},
		{"id": "heal_pause", "key": "O", "label": "pause (observe)", "needs": "heal", "two_press": false, "mutates": true, "enabled": false, "hint": "ARMED off"}]}


func test_parse_reads_the_heal_object() -> void:
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["heal"] = heal()
	var controls := Controls.parse(snapshot)
	equal([controls.heal["mode"], controls.heal["used"], controls.heal["per_hour"], controls.heal["rules"], controls.heal["deny"]], ["live", 3, 12, 26, 5])
	equal([controls.heal["breaker_open"], controls.heal["consecutive"], controls.heal["threshold"], controls.heal["watch"]], [false, 1, 3, 2])
	equal(controls.heal["decisions"].size(), 4)
	equal(controls.heal["decisions"][0]["action"], "retried")
	equal(controls.heal["verdicts"]["build:%s" % DB]["sig"], "copy-back cut")
	equal(Controls.parse(script.snapshot()).heal, {}, "no heal object: nothing")
	equal(HealFacts.parse("junk"), {})
	equal(HealFacts.parse({"decisions": "no", "verdicts": 3, "budget": null})["decisions"], [], "junk fields read as nothing")


func test_verdicts_are_looked_up_by_kind_and_id() -> void:
	var data := HealFacts.parse(heal())
	equal(HealFacts.verdict_of(data, "build", ["", DB])["action"], "retried", "a build by its derivation build")
	equal(HealFacts.verdict_of(data, "exec", [JOB])["action"], "not-infra", "an exec job by its id, the exec: prefix kept")
	equal(HealFacts.verdict_of(data, "exec", [JOB.trim_prefix("exec:")])["action"], "not-infra", "or bare")
	equal(HealFacts.verdict_of(data, "build", ["nope"]), {})
	equal(HealFacts.verdict_of({}, "build", [DB]), {})
	var row := HealFacts.verdict_row(HealFacts.verdict_of(data, "build", [DB]))
	equal([row["label"], row["kind"], row["items"].size(), row["value"]], ["heal", "pips", 1, "infra · retried"])
	equal(row["items"][0]["color"], Palette.TONES["good"])
	equal(HealFacts.verdict_row({"action": "denied"})["items"][0]["color"], Palette.STORE)
	equal(HealFacts.verdict_row({"action": "observed"})["value"], "infra · would retry")
	equal(HealFacts.verdict_row({}), {})


func test_heal_card_rows_are_budget_breaker_verdicts_and_pass() -> void:
	var card := HealFacts.card(HealFacts.parse(heal()))
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"]], ["HEAL", "live · 26 rules · 5 blacklisted", "LIVE"])
	equal(card["caption"]["color"], Palette.TONES["good"])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["budget", "breaker", "verdicts", "pass"])
	near(card["rows"][0]["share"], 0.25)
	equal([card["rows"][0]["color"], card["rows"][0]["value"]], [Palette.TONES["good"], "3/12 this hour"])
	equal([card["rows"][1]["color"], card["rows"][1]["text"]], [Palette.TONES["good"], "ok · 1/3"])
	equal(card["rows"][2]["items"].size(), 4, "a pip per recent decision")
	equal(card["rows"][2]["items"].map(func(pip: Dictionary) -> Color: return pip["color"]), [Palette.TONES["good"], HealFacts.DIM_PIP, Palette.STORE, Header.TONES["warn"]])
	equal(card["rows"][2]["items"].map(func(pip: Dictionary) -> String: return pip["shape"]), ["dot", "dot", "dot", "square"], "an operator's decision is a square")
	equal(card["rows"][2]["value"], "3 retried · 1 skipped")
	equal([card["rows"][3]["color"], card["rows"][3]["text"]], [Palette.TONES["good"], "48s ago · 2 watched"])
	check(card["tooltip"].begins_with("23:56 ↻ zlib-1.3: retried (copy-back cut)"), "the decisions' words are the tooltip: %s" % card["tooltip"])
	equal(FactCard.rows_of(card), 5)
	equal(HealFacts.card({}), {})


func test_heal_card_shows_observe_a_spent_budget_an_open_breaker_and_trouble() -> void:
	var observing := heal("observe")
	observing["budget"] = {"used": 12, "per_hour": 12, "left": 0}
	observing["decisions"] = []
	var card := HealFacts.card(HealFacts.parse(observing))
	equal([card["caption"]["badge"], card["caption"]["color"]], ["OBSERVE", Header.TONES["warn"]])
	equal([card["rows"][0]["share"], card["rows"][0]["color"]], [1.0, Palette.TONES["bad"]], "a spent budget is red")
	equal(card["rows"][2]["value"], "none yet")
	var open := heal()
	open["breaker"] = {"open": true, "until": 0.0, "consecutive": 3, "threshold": 3}
	open["pass_age"] = 900
	card = HealFacts.card(HealFacts.parse(open))
	equal([card["caption"]["badge"], card["caption"]["color"]], ["BREAKER OPEN", Palette.TONES["bad"]])
	equal([card["rows"][1]["color"], card["rows"][1]["text"]], [Palette.TONES["bad"], "open"])
	equal([card["rows"][3]["color"], card["rows"][3]["text"]], [Header.TONES["warn"], "stale · 15m ago · 2 watched"], "a pass older than two polls is stale")
	var half := heal()
	half["budget"] = {"used": 7, "per_hour": 12, "left": 5}
	equal(HealFacts.card(HealFacts.parse(half))["rows"][0]["color"], Header.TONES["warn"], "past half the budget is amber")
	var broken := heal()
	broken["pass_error"] = "db timeout"
	broken["busy"] = "heal_build"
	card = HealFacts.card(HealFacts.parse(broken))
	equal([card["rows"][3]["color"], card["rows"][3]["text"]], [Palette.TONES["bad"], "error: db timeout"])
	equal([card["rows"][4]["kind"], card["rows"][4]["items"]], ["badges", ["RUNNING heal_build"]], "a running smart retry is a badge")
	var absent := heal()
	absent["present"] = false
	card = HealFacts.card(HealFacts.parse(absent))
	equal([card["caption"]["badge"], card["rows"][3]["text"]], ["NO STATE", "no healer state"])
	var off := heal()
	off["enabled"] = false
	equal(HealFacts.card(HealFacts.parse(off))["caption"]["badge"], "OFF")


func test_build_and_exec_cards_carry_the_heal_pip_once_a_verdict_exists() -> void:
	var build_script: GDScript = load("res://tests/test_build_card.gd")
	var build_suite = build_script.new()
	var data := HealFacts.parse(heal())
	var facts: Dictionary = BuildFacts.of(build_suite.world(), "e1/b1")
	equal(BuildFacts.card(facts)["rows"].size(), 4, "no verdict: the four rows")
	var card := BuildFacts.card(facts, false, HealFacts.verdict_of(data, "build", [DB]))
	equal(card["rows"].size(), 5)
	equal([card["rows"][4]["label"], card["rows"][4]["value"], card["tooltip"]], ["heal", "infra · retried", "copy-back cut"])
	var exec_script: GDScript = load("res://tests/test_exec_card.gd")
	var exec_suite = exec_script.new()
	var exec_facts: Dictionary = ExecFacts.of(exec_suite.world(), exec_script.JOB)
	equal(ExecFacts.card(exec_facts)["rows"].size(), 4)
	var exec_card := ExecFacts.card(exec_facts, true, HealFacts.verdict_of(data, "exec", [JOB]))
	equal([exec_card["rows"].size(), exec_card["rows"][4]["value"], exec_card["rows"][4]["items"][0]["color"]], [5, "not infra", HealFacts.DIM_PIP])


func test_the_panel_draws_the_heal_group_as_a_card_on_the_server() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["groups"].append({"id": "server", "title": "SERVER", "kind": "sun", "lines": ["3 workers"], "controls": [
		{"id": "server_status", "key": "I", "label": "status", "needs": "", "two_press": false, "mutates": false, "enabled": true, "hint": ""}]})
	snapshot["groups"].append(group())
	snapshot["heal"] = heal()
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("sun", "", "Gradient")
	panel_.refresh(100.0)
	equal(panel_.button_captions(), PackedStringArray(["I  status", "H  heal status", "O  pause (observe)"]), "the server's groups: SERVER then HEAL")
	check(panel_.group_cards.has("heal"), "the HEAL group gets a card")
	var heal_card: FactCard = panel_.group_cards["heal"]
	check(heal_card.visible, "drawn")
	equal(heal_card.card["caption"]["badge"], "LIVE")
	near(heal_card.custom_minimum_size.y, 5 * FactCard.ROW + 2.0, 0.01)
	check(not panel_._group_lines[1].visible, "the card stands in for the HEAL group's lines")
	check(panel_._group_lines[0].visible, "the SERVER group keeps its lines")
	equal(panel_._groups.get_children().find(heal_card), panel_._groups.get_children().find(panel_._group_titles[1]) + 2, "the card sits right under the HEAL title")
	equal(panel_.desk.action_by_key("H").id, "heal_status")
	snapshot.erase("heal")
	controls = Controls.parse(snapshot)
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.refresh(100.0)
	check(not heal_card.visible and panel_._group_lines[1].visible, "no heal object: the lines show")
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.refresh(100.0)
	check(not panel_.group_cards.has("heal"), "a fleet host: no HEAL group, no card")
	panel_.tab.free()
	panel_.free()

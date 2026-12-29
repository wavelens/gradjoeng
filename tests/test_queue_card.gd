# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const TASK_42 := "11111111-0000-7000-8000-000000000042"
const TASK_43 := "11111111-0000-7000-8000-000000000043"
const EVAL_42 := "22222222-0000-7000-8000-000000000042"


static func feed(more: Dictionary = {}) -> Dictionary:
	var queue := {"project": "proj-a", "project_display": "Project A", "repo": "org-a/repo-a", "repository": "https://github.com/org-a/repo-a",
		"branch": "main", "label": "proj-a", "tasks": ["ci"], "known": true, "total": 3, "polled_at": "2026-01-01T00:30:00Z", "age_s": 4, "error": "",
		"entries": [
			{"id": "MQE_2", "position": 2, "number": 43, "title": "add a thing", "url": "", "author": "dev-b", "branch": "feat/thing", "draft": false,
				"state": "AWAITING_CHECKS", "word": "checks", "enqueued_at": "", "age_s": 1200, "eta_s": 1800, "jump": false, "solo": false, "stack": "2/3", "head": "abc1234",
				"checks": {"state": "pending", "failed": ["ci/pipeline"], "pending": 1, "passed": 1, "total": 3}, "task": "proj-a-pr-43", "task_id": TASK_43, "evaluation": ""},
			{"id": "MQE_1", "position": 1, "number": 42, "title": "fix the thing", "url": "", "author": "dev-a", "branch": "fix/thing", "draft": false,
				"state": "LOCKED", "word": "merging", "enqueued_at": "", "age_s": 1800, "eta_s": -1, "jump": true, "solo": false, "stack": "", "head": "def5678",
				"checks": {}, "task": "proj-a-pr-42", "task_id": TASK_42, "evaluation": EVAL_42},
			{"id": "MQE_3", "position": 3, "number": 99, "title": "a PR with no task", "url": "", "author": "", "branch": "x", "draft": true,
				"state": "UNMERGEABLE", "word": "stuck", "enqueued_at": "", "age_s": -1, "eta_s": 60, "jump": false, "solo": true, "stack": "", "head": "",
				"checks": {}, "task": "", "task_id": "", "evaluation": ""}]}
	queue.merge(more, true)
	return {"polled_at": "2026-01-01T00:30:00Z", "label": "lab", "nodes": [], "jobs": [], "merge_queues": [queue]}


static func world() -> World:
	var world_ := World.new()
	world_.apply(Effects.EvaluationChanged.new(EVAL_42, "building", "PR 42 - fix the thing", TASK_42))
	world_.time = 5.0
	world_.apply(Effects.EvaluationChanged.new("e-old-43", "completed", "PR 43 - add a thing", TASK_43))
	world_.time = 10.0
	world_.apply(Effects.EvaluationChanged.new("e-new-43", "building", "PR 43 - add a thing", TASK_43))
	world_.apply(Effects.EvaluationChanged.new("e-other", "queued", "unrelated", "task-z"))
	return world_


func test_the_feed_s_queues_parse_typed_and_in_queue_order() -> void:
	var fleet := Fleet.parse(feed())
	equal(fleet.queues.size(), 1)
	var queue := fleet.queue_of("org-a/repo-a")
	check(queue != null, "the queue by its repository")
	equal([queue.project, queue.repo, queue.branch, queue.label, queue.total, queue.known, queue.age_s, queue.error], ["proj-a", "org-a/repo-a", "main", "proj-a", 3, true, 4.0, ""])
	equal(queue.tasks, PackedStringArray(["ci"]))
	equal(queue.entries.map(func(e: Dictionary) -> int: return e["number"]), [42, 43, 99], "sorted by position")
	var second: Dictionary = queue.entries[1]
	equal([second["state"], second["word"], second["age_s"], second["eta_s"], second["stack"], second["task_id"]], ["AWAITING_CHECKS", "checks", 1200, 1800, "2/3", TASK_43])
	equal(second["checks"], {"state": "pending", "failed": PackedStringArray(["ci/pipeline"]), "pending": 1, "passed": 1, "total": 3})
	equal([queue.entries[2]["age_s"], queue.entries[2]["draft"], queue.entries[2]["solo"]], [-1, true, true])
	equal(Fleet.parse({"nodes": []}).queues, [], "no queues in the feed: none")
	equal(Fleet.parse(feed({"repo": ""})).queues, [], "a queue without a repository is dropped")
	equal(Fleet.parse({"merge_queues": [{"repo": "x/y", "entries": "junk", "total": "3"}]}).queues[0].entries, [], "junk entries read as none")
	check(fleet.queue_of("nope") == null)


func test_of_joins_each_entry_to_the_evaluation_it_stands_for() -> void:
	var data := QueueFacts.of(Fleet.parse(feed()), "org-a/repo-a", world())
	equal([data["id"], data["label"], data["total"], data["known"]], ["org-a/repo-a", "proj-a", 3, true])
	var entries: Array = data["entries"]
	equal([entries[0]["evaluation_id"], entries[0]["evaluation_name"], entries[0]["evaluation_phase"]], [EVAL_42, "PR 42 - fix the thing", "building"], "by the task's last evaluation")
	equal([entries[1]["evaluation_id"], entries[1]["evaluation_phase"]], ["e-new-43", "building"], "else the newest evaluation of the task")
	equal(entries[2]["evaluation_id"], "", "no task: no evaluation")
	equal(QueueFacts.of(Fleet.parse(feed()), "nope", world()), {})
	equal(QueueFacts.of(null, "org-a/repo-a", world()), {})
	equal(QueueFacts.of(Fleet.parse(feed()), "org-a/repo-a", null)["entries"][0]["evaluation_id"], "", "without a world the entries stand alone")


func test_an_evaluation_links_to_its_entry_and_its_card_gets_the_queue_pip() -> void:
	var fleet := Fleet.parse(feed())
	var world_ := world()
	var link := QueueFacts.link_of(fleet, world_, EVAL_42)
	equal(link["entry"]["number"], 42, "by evaluation id")
	equal(link["queue"]["repo"], "org-a/repo-a")
	equal(QueueFacts.link_of(fleet, world_, "e-old-43")["entry"]["number"], 43, "an older evaluation of the task links too")
	equal(QueueFacts.link_of(fleet, world_, "e-other"), {})
	equal(QueueFacts.link_of(fleet, world_, "nope"), {})
	equal(QueueFacts.link_of(null, world_, EVAL_42), {})
	var row := QueueFacts.pip_row(link)
	equal([row["label"], row["kind"], row["items"].size(), row["value"]], ["queue", "pips", 1, "#42 1/3"])
	equal(row["items"][0]["color"], Palette.state("building"), "merging in the build blue")
	equal(row["items"][0]["tip"][0], "#42 fix the thing")
	equal(row["items"][0]["tip"][1], "1 of 3 · merging · jump")
	var stacked := QueueFacts.pip_row(QueueFacts.link_of(fleet, world_, "e-new-43"))
	equal([stacked["items"][0]["shape"], stacked["value"]], ["square", "#43 2/3"], "a stacked entry is a square")
	equal(QueueFacts.pip_row({}), {})
	var facts := EvaluationFacts.of(world_, EVAL_42, fleet)
	equal(facts["queue"]["entry"]["number"], 42)
	var card := EvaluationFacts.card(facts)
	var labels: Array = card["rows"].map(func(r: Dictionary) -> String: return r["label"])
	check("queue" in labels, "the evaluation card carries the queue row: %s" % str(labels))
	equal(labels[labels.find("queue") + 1], "quiet", "right before the quiet bar")
	check(not "queue" in EvaluationFacts.card(EvaluationFacts.of(world_, "e-other", fleet))["rows"].map(func(r: Dictionary) -> String: return r["label"]), "no entry: no row")
	check(not "queue" in EvaluationFacts.card(EvaluationFacts.of(world_, EVAL_42))["rows"].map(func(r: Dictionary) -> String: return r["label"]), "no feed: no row")


func test_the_card_draws_the_lane_the_bars_the_checks_and_the_feed() -> void:
	var data := QueueFacts.of(Fleet.parse(feed()), "org-a/repo-a", world())
	var card := QueueFacts.card(data, true, {}, 43)
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"]], ["proj-a", "3 queued · main", "SELECTED"])
	equal(card["caption"]["color"], Palette.state("building"), "the head entry's colour")
	var rows: Array = card["rows"]
	equal(rows.map(func(r: Dictionary) -> String: return r["label"]), ["lane", "#42", "#43", "#99", "feed"], "a merging head has no checks row")
	var lane: Dictionary = rows[0]
	equal([lane["kind"], lane["items"].size(), lane["value"]], ["tiles", 3, "head #42"])
	equal([lane["items"][0]["color"], lane["items"][1]["color"], lane["items"][2]["color"]], [Palette.state("building"), Header.TONES["warn"], Palette.state("failed")])
	equal([lane["items"][0]["outline"], lane["items"][1]["outline"], lane["items"][1]["mark"]], [false, true, true], "the outlined entry, the stacked mark")
	equal(lane["items"][1]["tip"][2], "queued 20m ago · eta 30m")
	equal(lane["items"][1]["tip"][3], "checks: 1 failing · 1 running · 1 ok")
	equal(lane["items"][1]["tip"][4], "  ✗ ci/pipeline")
	equal(lane["items"][1]["tip"][5], "by dev-b · feat/thing")
	equal(lane["items"][1]["tip"][6], "evaluation: PR 43 - add a thing · building")
	equal(lane["items"][2]["tip"][1], "3 of 3 · stuck · solo · draft")
	near(rows[1]["share"], 1.0, 1e-6, "merging: full")
	equal(rows[1]["value"], "merging")
	near(rows[2]["share"], 2.0 / 3.0, 1e-6, "checks: the share that ended")
	equal(rows[2]["value"], "checks 30m")
	near(rows[3]["share"], 0.0, 1e-6, "stuck: none")
	equal([rows[4]["kind"], rows[4]["color"], rows[4]["text"]], ["dot", Palette.TONES["good"], "read 4s ago"])
	equal(card["tooltip"].split("\n")[0], "1 #42 merging · fix the thing")
	# the checks row belongs to the head: a head awaiting checks shows its failing checks as squares
	var swapped := feed()
	swapped["merge_queues"][0]["entries"][1]["position"] = 5
	var head_checks := QueueFacts.card(QueueFacts.of(Fleet.parse(swapped), "org-a/repo-a", null))
	var checks: Dictionary = head_checks["rows"][head_checks["rows"].size() - 2]
	equal([checks["label"], checks["items"].size(), checks["items"][0]["shape"], checks["value"]], ["checks", 2, "square", "1 failing"])
	equal(checks["items"][0]["tip"][0], "✗ ci/pipeline")
	equal(head_checks["caption"]["badge"], "", "not selected, read: no badge")
	# stale, in error, not read, empty
	equal(QueueFacts.card(QueueFacts.of(Fleet.parse(feed({"age_s": 400})), "org-a/repo-a", null))["rows"].back()["color"], Header.TONES["warn"])
	var errored := QueueFacts.card(QueueFacts.of(Fleet.parse(feed({"error": "HTTP 502"})), "org-a/repo-a", null))
	equal([errored["rows"].back()["color"], errored["rows"].back()["text"]], [Palette.TONES["bad"], "last read 4s ago · HTTP 502"])
	var unread := QueueFacts.card(QueueFacts.of(Fleet.parse(feed({"known": false, "entries": [], "total": 0})), "org-a/repo-a", null))
	equal([unread["caption"]["badge"], unread["caption"]["color"], unread["rows"][0]["value"], unread["rows"].back()["text"]], ["NO READ", Palette.TONES["bad"], "empty", "not read yet"])
	var empty := QueueFacts.card(QueueFacts.of(Fleet.parse(feed({"entries": [], "total": 0})), "org-a/repo-a", null))
	equal([empty["caption"]["text"], empty["caption"]["color"], empty["rows"].size()], ["0 queued · main", Palette.kind("queue"), 2])
	equal(QueueFacts.card({}), {})
	# the AUTOVON dot when the control server reports it
	var paused := QueueFacts.card(data, false, {"enabled": true, "paused": true, "busy": "", "last": "#42 first in line (jump)"})
	equal([paused["caption"]["badge"], paused["rows"].back()["label"], paused["rows"].back()["text"]], ["PAUSED", "autovon", "paused · writes refused"])
	var busy := QueueFacts.card(data, false, {"enabled": true, "paused": false, "busy": "bump #43"})
	equal([busy["caption"]["badge"], busy["rows"].back()["color"]], ["BUMPING", DetectionOverlay.ACCENT])
	var live := QueueFacts.card(data, false, {"enabled": true, "paused": false, "busy": "", "last": "#42 first in line (jump)"})
	equal([live["rows"].back()["color"], live["rows"].back()["text"]], [Palette.TONES["good"], "live · #42 first in line (jump)"])


func test_the_list_has_a_row_per_queue_and_describes_it() -> void:
	var fleet := Fleet.parse(feed())
	var listing := Celestials.list(world(), null, "", fleet.queues)
	var rows: Array = listing.rows.filter(func(e: Celestials.Entry) -> bool: return e.kind == "queue")
	equal(rows.size(), 1)
	var row: Celestials.Entry = rows[0]
	equal([row.id, row.name, row.label, row.state, row.detail], ["org-a/repo-a", "proj-a", "merge queue", "3 queued", "main · head #42 merging · fix the thing"])
	equal(row.color, Palette.state("building"))
	var kinds: Array = listing.rows.map(func(e: Celestials.Entry) -> String: return e.kind)
	check(kinds.find("evaluation") < kinds.find("queue"), "after the evaluations")
	equal(Celestials.list(world(), null, "kind:queue", fleet.queues).rows.size(), 1)
	equal(Celestials.list(world(), null, "", []).rows.filter(func(e: Celestials.Entry) -> bool: return e.kind == "queue").size(), 0, "no feed: no rows")
	var described := Celestials.describe(world(), null, "queue", "org-a/repo-a", fleet.queues)
	equal([described.kind, described.name], ["queue", "proj-a"])
	check(Celestials.describe(world(), null, "queue", "nope", fleet.queues) == null)
	equal(Celestials.facts(world(), described)[0], "merge queue proj-a")
	var empty := Celestials.describe(world(), null, "queue", "org-a/repo-a", Fleet.parse(feed({"entries": [], "total": 0})).queues)
	equal([empty.state, empty.detail], ["empty", "main · no entry"])
	var unread := Celestials.describe(world(), null, "queue", "org-a/repo-a", Fleet.parse(feed({"known": false, "entries": [], "error": "gh: HTTP 401"})).queues)
	equal([unread.state, unread.detail, unread.color], ["error", "main · gh: HTTP 401", Palette.TONES["bad"]])
	equal(Celestials.label_of("queue"), "merge queue")


func test_the_panel_draws_the_queue_card_and_a_linked_evaluation_gets_it_under_its_own() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	var fleet := Fleet.parse(feed())
	var world_ := world()
	panel_.desk.set_highlight("queue", "org-a/repo-a", "proj-a")
	panel_.show_card("queue", QueueFacts.of(fleet, "org-a/repo-a", world_))
	panel_.refresh(100.0)
	check(panel_.card.visible, "the queue's card shows")
	equal(panel_.card.card["caption"]["name"], "proj-a")
	check(not panel_.queue_card.visible, "the queue body has no second card")
	check(not panel_.highlight_label.visible, "the card stands in for the header")
	var cells := FactCard.cells_of(panel_.card.card, 276.0)
	check(cells.any(func(c: Dictionary) -> bool: return c["lines"].size() > 0 and c["lines"][0] == "#43 add a thing"), "the lane's tiles carry the entries' facts")
	panel_.desk.set_highlight("evaluation", EVAL_42, "PR 42 - fix the thing")
	panel_.show_card("evaluation", EvaluationFacts.of(world_, EVAL_42, fleet))
	panel_.refresh(100.0)
	check(panel_.card.visible and panel_.queue_card.visible, "an evaluation in the queue gets the queue card under its own")
	equal(panel_.queue_card.card["rows"][0]["items"][0]["outline"], true, "its entry outlined")
	check(panel_.card.card["rows"].any(func(r: Dictionary) -> bool: return r["label"] == "queue"), "and the queue pip on its card")
	panel_.desk.set_highlight("evaluation", "e-other", "unrelated")
	panel_.show_card("evaluation", EvaluationFacts.of(world_, "e-other", fleet))
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.queue_card.visible, "an evaluation outside the queue has no second card")
	panel_.tab.free()
	panel_.free()

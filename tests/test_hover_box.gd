# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_box_clips_its_lines_and_sits_beside_the_panel() -> void:
	var lines := PackedStringArray(["", "a".repeat(60), "two", "", "three", "4", "5", "6", "7", "8", "9"])
	var kept := HoverBox.clip(lines)
	equal(kept.size(), HoverBox.MAX_LINES, "at most MAX_LINES lines, the empty ones dropped")
	equal(kept[0].length(), HoverBox.MAX_CHARS, "a long line is cut to MAX_CHARS with an ellipsis")
	check(kept[0].ends_with("…"))
	var box := HoverBox.size_of(PackedStringArray(["abc", "a longer line"]))
	check(box.x > 2.0 * HoverBox.PAD and box.y == 2.0 * HoverBox.LINE + 2.0 * HoverBox.PAD - 2.0)
	var bounds := Rect2(0.0, 0.0, 1152.0, 648.0)
	var panel := Rect2(846.0, 10.0, 296.0, 600.0)
	var at := HoverBox.position_of(Vector2(100.0, 40.0), Rect2(900.0, 300.0, 8.0, 8.0), panel, bounds)
	equal(at, Vector2(846.0 - HoverBox.GAP - 100.0, 304.0 - 20.0), "left of the panel, level with the glyph")
	at = HoverBox.position_of(Vector2(100.0, 40.0), Rect2(900.0, 5.0, 8.0, 8.0), panel, bounds)
	equal(at.y, 2.0, "kept inside the window at the top")
	at = HoverBox.position_of(Vector2(100.0, 40.0), Rect2(900.0, 640.0, 8.0, 8.0), panel, bounds)
	equal(at.y, 648.0 - 40.0 - 2.0, "and at the bottom")
	at = HoverBox.position_of(Vector2(100.0, 40.0), Rect2(20.0, 300.0, 8.0, 8.0), Rect2(0.0, 10.0, 60.0, 600.0), bounds)
	equal(at.x, 60.0 + HoverBox.GAP, "right of a panel at the left edge")
	var hover := HoverBox.new()
	hover.show_lines(PackedStringArray(["one", "two"]), Rect2(900.0, 300.0, 8.0, 8.0), panel, bounds)
	check(hover.visible and hover.lines.size() == 2)
	hover.show_lines(PackedStringArray(["", ""]), Rect2(900.0, 300.0, 8.0, 8.0), panel, bounds)
	check(not hover.visible, "nothing to say: no box")
	hover.free()


func test_every_drawn_cell_of_a_card_has_hover_lines() -> void:
	var rows: Array[Dictionary] = []
	rows.append(CardRows.bar("cpu", 0.5, Color.WHITE, "4/8", PackedStringArray(["cpu 4 of 8 allocated"])))
	rows.append(CardRows.pips("jobs", 2, Color.WHITE, "2", "dot", [PackedStringArray(["job 7 · running · 1:00", "hello-2.12.1"])]))
	rows.append(CardRows.tiles("pool", [CardRows.tile(Color.WHITE, true, true, false, PackedStringArray(["n2", "mixed · 4/16 cpus · 1 job"])), CardRows.tile(Color.WHITE)], "2 hosts"))
	rows.append(CardRows.badges("recent", ["zlib-1.3", "+2"] as Array[String], Color.WHITE, [PackedStringArray(["zlib-1.3", "fetched from mirror"])]))
	rows.append(CardRows.dot("gate", Color.WHITE, "a long word of trouble"))
	var card := {"caption": {"name": "n2", "color": Color.WHITE, "text": "mixed · x86", "badge": "SELECTED"}, "rows": rows, "tooltip": "pod w-n2: Running\nnix-daemon up"}
	var cells := FactCard.cells_of(card, 280.0)
	var keys: Array = cells.map(func(cell: Dictionary) -> String: return cell["key"])
	equal(keys, ["caption", "0", "1:0", "1:1", "2:0", "2:1", "3:0", "3:1", "4"], "a cell per caption, bar, pip, tile, badge and dot")
	equal(Array(cells[0]["lines"]), ["n2", "mixed · x86", "SELECTED", "pod w-n2: Running", "nix-daemon up"], "the caption carries the card's tooltip lines")
	equal(Array(cells[1]["lines"]), ["cpu 4 of 8 allocated"], "a row's own tip")
	equal(Array(cells[2]["lines"]), ["job 7 · running · 1:00", "hello-2.12.1"], "a pip's own tip")
	equal(Array(cells[3]["lines"]), ["jobs 2 of 2", "2"], "a pip without one gets the card's words")
	equal(Array(cells[4]["lines"]), ["n2", "mixed · 4/16 cpus · 1 job"])
	equal(Array(cells[5]["lines"]), ["pool 2 of 2", "2 hosts"])
	equal(Array(cells[6]["lines"]), ["zlib-1.3", "fetched from mirror"])
	equal(Array(cells[7]["lines"]), ["recent +2"], "a badge without a tip names itself")
	equal(Array(cells[8]["lines"]), ["gate a long word of trouble"], "a dot's whole text")
	check(cells[2]["rect"].position.x == FactCard.LABEL_WIDTH and cells[3]["rect"].position.x > cells[2]["rect"].position.x, "pips sit left to right after the label")
	equal(cells[0]["rect"], Rect2(0.0, 0.0, 280.0, FactCard.ROW))
	var card_ := FactCard.new()
	card_.show_card(card)
	card_.size = Vector2(280.0, FactCard.height_of(card))
	equal(card_.cell_at(Vector2(2.0, 2.0))["key"], "caption")
	equal(card_.cell_at(Vector2(FactCard.LABEL_WIDTH + 1.0, FactCard.ROW * 2 + 5.0))["key"], "1:0", "the first jobs pip")
	equal(card_.cell_at(Vector2(2.0, FactCard.ROW * 2 + 5.0)), {}, "the label column is not a cell")
	equal(FactCard.cells_of({}, 280.0).size(), 0)
	card_.free()


func test_the_gate_rows_and_the_host_tips_name_what_is_behind_the_glyphs() -> void:
	var gate := {"replicas": 2, "target": 3, "busy": 1, "min": 1, "max": 4, "pending_jobs": 2, "pending_cpus": 8}
	var rows := CardRows.slurm_gate(gate, PackedStringArray(["n2", "n1"]), [PackedStringArray(["job 9 · pending", "hello-2.12.2"])])
	var slots: Array = rows[0]["items"]
	equal(Array(slots[0]["tip"]), ["slot 1 of 4 · busy", "n2", "target 3 · min 1 · max 4", "the floor's mark"])
	equal(Array(slots[1]["tip"]), ["slot 2 of 4 · idle", "n1", "target 3 · min 1 · max 4"])
	equal(Array(slots[2]["tip"]), ["slot 3 of 4 · coming up", "target 3 · min 1 · max 4"])
	equal(Array(slots[3]["tip"]), ["slot 4 of 4 · free", "target 3 · min 1 · max 4"])
	var queue: Array = rows[1]["items"]
	equal(Array(queue[0]["tip"]), ["queue 1 of 2", "job 9 · pending", "hello-2.12.2"])
	equal(Array(queue[1]["tip"]), ["queue 2 of 2"], "a pending job the feed does not name")
	var fleet := Fleet.new()
	var job := Fleet.Job.new()
	job.id = "7"
	job.name = "Nix Build - jbh3nsn4jivx9cb22x3w3w2d603k34p5-hello-2.12.1.drv"
	job.state = "running"
	job.elapsed_s = 90.0
	job.partition = "x86"
	job.building = PackedStringArray(["zlib-1.3"])
	job.building_kind = "live"
	var waiting := Fleet.Job.new()
	waiting.id = "9"
	waiting.name = "Nix Build - 00000000000000000000000000000000-hello-2.12.2.drv"
	waiting.state = "pending"
	waiting.partition = "x86"
	waiting.user = "u"
	fleet.jobs = [job, waiting]
	equal(Array(HostFacts.job_tips(fleet, ["7", "8"])[0]), ["job 7 · running · %s" % Fleet.elapsed_text(90.0), "hello-2.12.1", "building zlib-1.3"])
	equal(Array(HostFacts.job_tips(fleet, ["7", "8"])[1]), ["job 8"], "a job the feed does not know")
	equal(Array(HostFacts.queue_tips(fleet, "x86")[0]), ["job 9 · pending · u", "hello-2.12.2"])
	equal(HostFacts.queue_tips(fleet, "arm").size(), 0, "another partition's queue")


func test_the_panel_shows_the_box_after_a_dwell_on_the_cursor_tile() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.refresh(100.0)
	var away := Vector2(-1.0, -1.0)
	equal(panel_.hover_target(away), {}, "nothing under the pointer, no cursor: no target")
	check(panel_.job_key(KEY_DOWN), "the keyboard cursor lands on the tile")
	var target := panel_.hover_target(away)
	equal(target["key"], "cursor:7")
	check(Array(target["lines"])[0] == "job 7 · running · 1:00" and "job7" in Array(target["lines"]), "the tile's lines")
	panel_.refresh(100.0)
	check(not panel_.hover_box.visible, "the first frame on a target: not yet")
	panel_.refresh(100.0 + 2.0 * HoverBox.DWELL)
	check(panel_.hover_box.visible, "after the dwell: the box")
	equal(Array(panel_.hover_box.lines)[0], "job 7 · running · 1:00")
	panel_.desk.set_highlight("sun", "server", "server")
	panel_.refresh(101.0)
	check(not panel_.hover_box.visible, "the tiles left with the node, no pointer to reach the box with: the box goes")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(12.0, 34.0)
	panel_._input(motion)
	equal(panel_._pointer, Vector2(12.0, 34.0), "the panel keeps the pointer's place from its motion events")
	panel_.visible = true
	panel_.visible = false
	check(not panel_.hover_box.visible)
	panel_.hover_box.free()
	panel_.tab.free()
	panel_.free()


func test_the_heal_card_and_its_pips_have_hover_lines_too() -> void:
	var heal_script: GDScript = load("res://tests/test_heal_card.gd")
	var heal: Dictionary = HealFacts.parse(heal_script.heal())
	var cells := FactCard.cells_of(HealFacts.card(heal), 280.0)
	var verdicts: Array = cells.filter(func(cell: Dictionary) -> bool: return str(cell["key"]).begins_with("2:"))
	equal(verdicts.size(), 4, "a cell per decision pip")
	equal(Array(verdicts[0]["lines"]), ["zlib-1.3", "infra · retried · copy-back cut", "23:56 by daemon"])
	equal(Array(verdicts[3]["lines"])[2], "23:59 by operator")
	var verdict_cells := FactCard.cells_of({"caption": {"name": "x", "color": Color.WHITE, "text": "", "badge": ""}, "rows": [HealFacts.verdict_row(heal["verdicts"].values()[0])], "tooltip": ""}, 280.0)
	equal(Array(verdict_cells[1]["lines"]), ["infra · retried", "copy-back cut", "23:56"], "a card's heal pip names the verdict, its signature and when")
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["groups"].append({"id": "server", "title": "SERVER", "kind": "sun", "lines": ["3 workers"], "controls": [
		{"id": "server_status", "key": "I", "label": "status", "needs": "", "two_press": false, "mutates": false, "enabled": true, "hint": ""}]})
	snapshot["groups"].append(heal_script.group())
	snapshot["heal"] = heal_script.heal()
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("sun", "", "Gradient")
	panel_.refresh(100.0)
	var heal_card: FactCard = panel_.group_cards["heal"]
	heal_card.size = Vector2(280.0, heal_card.custom_minimum_size.y)
	var pip := Vector2(FactCard.LABEL_WIDTH + FactCard.PIP, 3.0 * FactCard.ROW + FactCard.ROW / 2.0)
	var target := panel_.hover_target(heal_card.global_position + pip)
	check(str(target.get("key", "")).ends_with(":2:0"), "the HEAL card's first verdict pip is a hover target: %s" % str(target.get("key", "")))
	equal(Array(target["lines"])[0], "zlib-1.3")
	panel_.hover_box.free()
	panel_.tab.free()
	panel_.free()


func test_a_shown_box_keeps_for_the_pointer_on_it_crossing_to_it_or_within_its_grace() -> void:
	var hover := HoverBox.new()
	var glyph := Rect2(900.0, 300.0, 8.0, 8.0)
	var panel := Rect2(846.0, 10.0, 296.0, 600.0)
	check(not hover.keeps(Vector2(100.0, 100.0), 0.0), "hidden: nothing to keep")
	hover.show_lines(PackedStringArray(["one", "two"]), glyph, panel, Rect2(0.0, 0.0, 1152.0, 648.0), 10.0)
	var box := hover.get_global_rect()
	equal(hover.anchor, glyph, "the box remembers its glyph")
	check(hover.keeps(box.get_center(), 11.0), "on the box")
	check(hover.keeps(box.position - Vector2.ONE * (HoverBox.REACH - 1.0), 12.0), "within REACH of the box")
	check(hover.corridor().has_point(Vector2(box.end.x + 20.0, glyph.get_center().y)), "the corridor spans the glyph and the box")
	hover.keeps(box.end + Vector2(30.0, 0.0), 13.0)
	var later := 13.0 + HoverBox.GRACE + 0.1
	check(hover.keeps(box.end + Vector2(20.0, -10.0), later), "crossing the corridor toward the box, after the grace: kept")
	check(hover.keeps(box.end + Vector2(20.0, -10.0), later + HoverBox.GRACE - 0.1), "resting in the corridor: kept through the grace")
	check(not hover.keeps(box.end + Vector2(20.0, -10.0), later + HoverBox.GRACE + 0.1), "resting past the grace: not kept")
	check(not hover.keeps(box.end + Vector2(25.0, -10.0), later + HoverBox.GRACE + 0.2), "backing away in the corridor: not kept")
	hover.show_lines(PackedStringArray(["one"]), glyph, panel, Rect2(0.0, 0.0, 1152.0, 648.0), 20.0)
	check(hover.keeps(Vector2(100.0, 600.0), 20.0 + HoverBox.GRACE - 0.1), "far away, within the grace of the showing: kept")
	check(not hover.keeps(Vector2(100.0, 600.0), 20.0 + HoverBox.GRACE + 0.1), "far away past it: not kept")
	hover.hide_box()
	check(not hover.keeps(box.get_center(), 21.0), "hidden again: nothing to keep")
	equal(HoverBox.gap_to(Rect2(10.0, 10.0, 20.0, 20.0), Vector2(15.0, 15.0)), 0.0)
	equal(HoverBox.gap_to(Rect2(10.0, 10.0, 20.0, 20.0), Vector2(40.0, 20.0)), 10.0)
	hover.free()

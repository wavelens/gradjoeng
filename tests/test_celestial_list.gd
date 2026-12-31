# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fixtures() -> Array:
	var script: GDScript = load("res://tests/test_celestials.gd")
	return [script.world_with_bodies(), script.moons_with_hosts()]


func shown(panel: CelestialList) -> Array:
	return Array(panel.rows.texts())


func test_rows_follow_the_query_and_the_cursor() -> void:
	var panel := CelestialList.new()
	var parts := fixtures()
	panel.refresh(parts[0], parts[1])
	var rows := shown(panel)
	equal(rows.size(), 7)
	check(rows[0].begins_with("▸ server"), rows[0])
	check(rows[1].begins_with("  worker") and rows[1].contains("worker one") and rows[1].contains("connected"), rows[1])
	equal(panel.count_label.text, "7 listed")
	equal(panel.note_label.text, "builds appear once you type a filter")
	check(panel.key(KEY_DOWN) and panel.model.cursor == 1)
	check(panel.key(KEY_J) and panel.model.cursor == 2)
	check(panel.key(KEY_K) and panel.model.cursor == 1)
	panel.refresh(parts[0], parts[1])
	check(shown(panel)[1].begins_with("▸ worker"), "the cursor row is marked")
	panel.set_query("kind:build")
	equal([panel.model.query, panel.model.cursor, panel.search.text], ["kind:build", 0, "kind:build"])
	panel.refresh(parts[0], parts[1])
	equal(shown(panel).size(), 3)
	equal(panel.count_label.text, "3 listed · 3 builds behind the filter")
	check(not panel.note_label.visible)
	check(not panel.key(KEY_Z), "other keys pass")
	panel.free()


func test_enter_selects_the_row_and_esc_closes() -> void:
	var panel := CelestialList.new()
	var picked: Array = []
	var closed := [0]
	panel.selected.connect(func(kind: String, id: String, name: String) -> void: picked.append([kind, id, name]))
	panel.closed.connect(func() -> void: closed[0] += 1)
	var parts := fixtures()
	panel.refresh(parts[0], parts[1])
	panel.key(KEY_DOWN)
	panel.key(KEY_DOWN)
	check(panel.key(KEY_ENTER))
	equal(picked, [["moon", "arm-0", "arm-0"]])
	panel.rows.picked.emit(4)
	equal(picked.back(), ["evaluation", "e1", "gobgp.nix"], "a click on a row selects it")
	equal(panel.model.cursor, 4)
	panel.visible = true
	check(panel.key(KEY_ESCAPE))
	equal([panel.visible, closed[0]], [false, 1])
	var escaped := [0]
	panel.escaped.connect(func() -> void: escaped[0] += 1)
	panel.open()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	panel._on_search_input(esc)
	equal([panel.visible, escaped[0]], [true, 1], "Esc in the box asks the owner, who closes the topmost panel")
	panel.close()
	panel.toggle()
	check(panel.visible)
	panel.free()


func test_layout_at_the_left_edge_under_the_header() -> void:
	var panel := CelestialList.new()
	equal([panel.offset_left, panel.offset_right, panel.offset_top], [CelestialList.MARGIN, CelestialList.MARGIN + CelestialList.WIDTH, CelestialList.TOP])
	panel.set_inset(100.0)
	equal(panel.offset_bottom, -100.0 - CelestialList.MARGIN)
	equal(ListRows.fit("a-very-long-name-indeed-yes", 10), "a-very-lo…")
	equal(ListRows.fit("ab", 4), "ab  ")
	panel.free()


func test_rows_carry_their_kinds_glyph_in_the_bodys_colour() -> void:
	var panel := CelestialList.new()
	var parts := fixtures()
	panel.refresh(parts[0], parts[1])
	equal(panel.rows.rows.size(), 7)
	equal(panel.rows.rows[0]["kind"], "sun")
	equal(panel.rows.rows[0]["color"], Palette.kind("sun"))
	equal(panel.rows.rows[1]["cells"][0], "worker")
	equal(panel.rows.rows[2]["color"], parts[1].color_of(parts[1].moons["arm-0"]), "a slurm node in its pool's colour")
	equal(panel.rows.rows[4]["cells"], ["evaluation", "gobgp.nix", "queued", "3 builds · 1 building · 2 queued"])
	equal(panel.rows.rows[4]["color"], Palette.state("queued"), "an evaluation in its phase's colour")
	equal(panel.rows.cursor, 0)
	equal(panel.rows.custom_minimum_size.y, ListRows.ROW_HEIGHT * 8, "a header row and seven rows")
	equal(ListRows.HEADERS, ["kind", "name", "state", "detail"])
	var crescent := KindIcon.crescent(Vector2.ZERO, 10.0)
	check(crescent.size() > 30 and crescent[0].x > 0.0 and crescent[0].x < 3.0, "the crescent's horns meet right of the centre")
	panel.free()


func test_the_list_is_due_when_asked_or_every_half_second_and_the_grid_redraws_on_change() -> void:
	var panel := CelestialList.new()
	check(panel.due(100.0), "a new list: due")
	var parts := fixtures()
	panel.refresh(parts[0], parts[1], 100.0)
	check(not panel.due(100.1), "just listed: not due")
	check(panel.due(100.0 + CelestialList.REFRESH_EVERY), "half a second on: due again")
	panel.key(KEY_DOWN)
	check(panel.due(100.1), "a key: due at once")
	panel.refresh(parts[0], parts[1], 100.1)
	panel.set_query("n")
	check(panel.due(100.2), "typing: due at once")
	panel.refresh(parts[0], parts[1], 100.2)
	panel.open()
	check(panel.due(100.3), "opened: due at once")
	var grid := ListRows.new()
	var rows: Array[Dictionary] = [{"kind": "moon", "color": Color.WHITE, "cells": ["slurm node", "n1", "idle", "x86"]}]
	check(grid.set_rows(rows, 0), "the first rows: drawn")
	check(not grid.set_rows(rows.duplicate(true), 0), "the same rows again: nothing to draw")
	check(grid.set_rows(rows, -1), "the cursor moved: drawn")
	var changed: Array[Dictionary] = [{"kind": "moon", "color": Color.WHITE, "cells": ["slurm node", "n1", "mixed", "x86"]}]
	check(grid.set_rows(changed, -1), "a cell changed: drawn")
	equal(ListRows.cut("abcdefgh", 5), "abcd…")
	equal(ListRows.cut("abc", 5), "abc")
	equal(ListRows.cut("abc", 0), "")
	grid.free()
	panel.free()


func test_a_body_on_a_machine_wears_its_types_chip_in_its_row_and_is_found_by_it() -> void:
	var panel := CelestialList.new()
	var parts := fixtures()
	panel.refresh(parts[0], parts[1])
	check(panel.rows.rows.all(func(row: Dictionary) -> bool: return row["chip"].is_empty()), "no feed names a type: no chip, the cell stays empty")
	var worker_id: String = panel.listing.rows[1].id
	panel.plates = [{"kind": "worker", "id": worker_id, "plate": {"type": "m8i.xlarge", "vcpu": 4}}, {"kind": "moon", "id": "arm-0", "plate": {"type": "r8g.metal", "vcpu": 96}},
		{"kind": "federation", "id": "f1", "plate": {"type": "c8i.large", "vcpu": 2}}, {"kind": "moon", "id": "gone", "plate": {"type": ""}}]
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse({"instance_type": "c8i.2xlarge", "vcpu": 8}), 0, 0.0)
	panel.desk = desk
	equal(panel.machines_of(), {"worker/" + worker_id: {"type": "m8i.xlarge", "vcpu": 4}, "moon/arm-0": {"type": "r8g.metal", "vcpu": 96}, "sun": {"type": "c8i.2xlarge", "vcpu": 8}})
	panel.refresh(parts[0], parts[1])
	equal(panel.rows.rows.map(func(row: Dictionary) -> Dictionary: return row["chip"]).slice(0, 4),
		[{"tone": MachineTypes.tone("c8i.2xlarge"), "size_class": 1}, {"tone": MachineTypes.tone("m8i.xlarge"), "size_class": 1}, {"tone": MachineTypes.tone("r8g.metal"), "size_class": 4}, {}], "the server, a worker and a host wear theirs; a host without a type none")
	equal(shown(panel).size(), 7, "the rows' text is as it was")
	var before := ListRows.signature_of(panel.rows.rows, 0)
	panel.plates = []
	panel.refresh(parts[0], parts[1])
	check(ListRows.signature_of(panel.rows.rows, 0) != before, "a chip that goes is a change of the grid")
	var machines := {"sun": {"type": "c8i.2xlarge", "vcpu": 8}, "worker/" + worker_id: {"type": "m8i.xlarge"}, "moon/arm-0": {"type": "r8g.metal"}}
	var kinds := func(query: String) -> Array: return Array(Celestials.list(parts[0], parts[1], query, [], machines).rows.map(func(entry: Celestials.Entry) -> String: return entry.kind))
	equal([kinds.call("m8i"), kinds.call("r8g.metal"), kinds.call("compute"), kinds.call("arm memory"), kinds.call("c8i.2xl"), kinds.call("kind:moon metal")], [["worker"], ["moon"], ["sun"], ["moon"], ["sun"], ["moon"]], "a type, a family, its word or the short type keeps the rows of that type")
	equal(Celestials.list(parts[0], parts[1], "m8i").rows.size(), 0, "without machines nothing matches a type")
	panel.free()

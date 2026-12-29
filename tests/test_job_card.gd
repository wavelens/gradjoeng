# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func row() -> Dictionary:
	return {"id": "7", "name": "Nix Build - jbh3nsn4jivx9cb22x3w3w2d603k34p5-hello-2.12.1.drv", "state": "running", "elapsed": "1:02:03", "node": "n2", "partition": "x86", "user": "u"}


func fleet_job() -> Fleet.Job:
	var job := Fleet.Job.new()
	job.id = "7"
	job.building = PackedStringArray(["zlib-1.3", "onnxruntime-1.24.4"])
	job.building_more = 2
	job.building_kind = "live"
	job.log_bytes = 2048
	return job


func test_job_facts_join_the_servers_row_with_the_fleets_word() -> void:
	var facts := JobFacts.of(row(), fleet_job())
	equal([facts["id"], facts["short"], facts["state"], facts["elapsed"]], ["7", "hello-2.12.1", "running", "1:02:03"])
	equal([facts["building"], facts["building_more"], facts["log_bytes"]], [["zlib-1.3", "onnxruntime-1.24.4"], 2, 2048])
	var bare := JobFacts.of(row())
	equal([bare["building"], bare["log_bytes"], bare["partition"]], [[], 0, "x86"])
	equal(JobFacts.row_text(facts), "Nix Build - jbh3nsn4jivx9cb22x3w3w2d603k34p5-hello-2.12.1.drv\nbuilding zlib-1.3 · onnxruntime-1.24.4 +2", "the whole name, then what it builds")
	equal(JobFacts.row_text(bare), row()["name"], "nothing known: the name alone")
	var recent := fleet_job()
	recent.building_kind = "recent"
	recent.building_more = 0
	check(JobFacts.row_text(JobFacts.of(row(), recent)).ends_with("built last zlib-1.3 · onnxruntime-1.24.4"))


func test_the_job_card_rows_and_the_build_it_leads_to() -> void:
	var card := JobFacts.card(JobFacts.of(row(), fleet_job()), true)
	equal(card["caption"]["name"], "hello-2.12.1")
	equal(card["caption"]["text"], "job 7 · running · 1:02:03")
	equal(card["caption"]["badge"], "SELECTED")
	equal(card["caption"]["color"], Palette.fleet("allocated"))
	var labels: Array = card["rows"].map(func(row_: Dictionary) -> String: return row_["label"])
	equal(labels, ["state", "where", "user", "builds", "log"])
	equal(FactCard.rows_of(card), 6)
	equal(card["rows"][1]["text"], "n2 · x86")
	equal(card["rows"][3]["items"], ["zlib-1.3", "onnxruntime-1.2…", "+2"], "names clipped as badges; the row under the button carries them whole")
	check(str(card["rows"][4]["text"]).ends_with("KiB"), "the log size in units")
	equal(card["tooltip"], row()["name"])
	equal(JobFacts.card({}), {})
	var world_ := World.new()
	world_.apply(Effects.Names.new({"b1": "onnxruntime-1.24.4"}))
	var evaluation := world_._evaluation("e1")
	world_._build(evaluation, "b1")
	world_._build(evaluation, "b2")
	equal(JobFacts.build_of(world_, JobFacts.of(row(), fleet_job())), "e1/b1", "the live building name that the view knows")
	equal(JobFacts.build_of(world_, JobFacts.of(row())), "", "no building names: no build")
	var recent := fleet_job()
	recent.building_kind = "recent"
	equal(JobFacts.build_of(world_, JobFacts.of(row(), recent)), "", "names built last are not followed")
	equal(JobFacts.build_of(null, {}), "")


func test_elapsed_seconds_the_horizon_and_the_glyphs() -> void:
	equal([JobFacts.seconds_of("1:00"), JobFacts.seconds_of("1:02:03"), JobFacts.seconds_of("1-02:03:04"), JobFacts.seconds_of("n/a"), JobFacts.seconds_of("")], [60.0, 3723.0, 93784.0, 0.0, 0.0])
	var facts := JobFacts.of(row(), fleet_job())
	equal(JobFacts.elapsed_of(facts), 3723.0, "the server's text when the feed has no count")
	var long := fleet_job()
	long.elapsed_s = 7200.0
	equal(JobFacts.elapsed_of(JobFacts.of(row(), long)), 7200.0, "the feed's count first")
	equal(JobFacts.horizon([]), JobFacts.HOUR, "at least an hour")
	equal(JobFacts.horizon([facts]), 3723.0, "the longest job shown")
	equal(JobFacts.horizon([facts], {"9": long}), 7200.0, "the longest job in the feed")
	equal([JobFacts.glyph("running"), JobFacts.glyph("pending"), JobFacts.glyph("failed"), JobFacts.glyph("odd")], ["▸", "…", "✗", "·"])
	equal(JobFacts.doing_text(JobFacts.of(row())), "", "nothing known: no doing line")
	check(JobFacts.tile_tip(facts, "e1/b1").ends_with("select the job and follow its build"))
	check(JobFacts.tile_tip(facts).ends_with("select the job"))


func test_the_panel_draws_job_tiles_and_a_click_or_enter_picks_one() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.set_fleet_jobs([fleet_job()])
	panel_.build_of = func(job: Dictionary) -> String: return "e1/b1" if "zlib-1.3" in job.get("building", []) else ""
	panel_.refresh(100.0)
	equal(panel_.job_tiles.size(), 1)
	var tile := panel_.job_tiles[0]
	equal([tile.facts["id"], tile.selected, tile.build], ["7", true, "e1/b1"], "the server holds job 7; the feed names a build the view knows")
	check(tile.custom_minimum_size.y > JobTile.ROW * 3, "the tile is tall enough for its wrapped name and its doing line")
	check("job7" in Array(tile.tip) and "building zlib-1.3 · onnxruntime-1.24.4 +2" in Array(tile.tip), "the whole name and what it builds in the hover lines")
	near(tile.share, 60.0 / JobFacts.HOUR, 0.001, "a minute against the hour horizon")
	equal(tile.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND)
	check(panel_.job_card.visible, "the server holds job 7: its card shows under the tiles")
	equal(panel_.job_card.card["caption"]["badge"], "SELECTED")
	var picked := []
	panel_.job_picked.connect(func(job: Dictionary) -> void: picked.append(job["id"]))
	var sent := []
	panel_.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	tile.pressed.emit()
	equal(picked, ["7"], "a click hands the job to the owner")
	equal(sent, [["/control/select", {"job": "7"}]], "and asks the server to select it")
	check(not panel_.job_key(KEY_F), "other keys are not the tiles'")
	check(panel_.job_key(KEY_DOWN) and panel_.job_cursor == 0 and tile.cursor, "Down puts the cursor on the first tile")
	check(panel_.job_key(KEY_DOWN) and panel_.job_cursor == 0, "and wraps")
	check(panel_.job_key(KEY_UP) and panel_.job_cursor == 0, "Up wraps too")
	check(panel_.job_key(KEY_ENTER))
	equal(picked, ["7", "7"], "Enter picks the tile under the cursor")
	panel_.desk.answer("/control/select", true, {"node": "n2", "job": "", "kind": "node", "id": "n2", "name": "n2", "role": ""}, 100.0)
	panel_.refresh(100.0)
	check(not panel_.job_card.visible and not tile.selected, "no job held: no card, no outline")
	panel_.desk.set_highlight("sun", "server", "server")
	panel_.refresh(100.0)
	check(not tile.visible and not panel_.job_key(KEY_DOWN), "no tiles on a body without jobs: the keys are not taken")
	panel_.tab.free()
	panel_.free()

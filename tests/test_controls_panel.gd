# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const ARM := {"control": "drain", "target": "n1", "confirm": "lab: D drains n1", "runs": "scontrol update nodename=n1 state=drain", "seconds": 10.0}


func panel() -> ControlsPanel:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n1", "n1")
	return panel_


func test_the_handle_drags_the_panels_width_within_the_windows_bounds() -> void:
	equal([ControlsPanel.clamp_width(100.0, 1152.0), ControlsPanel.clamp_width(400.0, 1152.0), ControlsPanel.clamp_width(2000.0, 1152.0)], [ControlsPanel.MIN_WIDTH, 400.0, 1152.0 * ControlsPanel.MAX_SHARE], "never narrower than MIN_WIDTH nor wider than MAX_SHARE of the window")
	var panel_ := panel()
	panel_.visible = true
	equal([panel_.width, panel_.custom_minimum_size.x, panel_.offset_left], [ControlsPanel.WIDTH, ControlsPanel.WIDTH, -ControlsPanel.WIDTH - ControlsPanel.MARGIN], "WIDTH to start with")
	panel_.set_width(400.0)
	equal([panel_.width, panel_.custom_minimum_size.x, panel_.offset_left, panel_.offset_right], [400.0, 400.0, -400.0 - ControlsPanel.MARGIN, -ControlsPanel.MARGIN], "a remembered width lays the panel out again")
	equal(panel_.tab.offset_right, panel_.offset_left - 2.0, "the tab follows the edge")
	equal([panel_.handle.offset_left, panel_.handle.offset_right, panel_.handle.visible], [panel_.offset_left - ControlsPanel.HANDLE / 2.0, panel_.offset_left + ControlsPanel.HANDLE / 2.0, true], "the handle sits on the edge")
	var told: Array[float] = []
	panel_.width_changed.connect(func(new_width: float) -> void: told.append(new_width))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = Vector2(700.0, 300.0)
	panel_._on_handle_input(press)
	var motion := InputEventMouseMotion.new()
	motion.global_position = Vector2(600.0, 310.0)
	panel_._on_handle_input(motion)
	equal(panel_.width, 500.0, "a pull to the left widens the panel by the distance")
	motion.global_position = Vector2(900.0, 310.0)
	panel_._on_handle_input(motion)
	equal(panel_.width, ControlsPanel.MIN_WIDTH, "a push past the right edge stops at MIN_WIDTH")
	motion.global_position = Vector2(650.0, 310.0)
	panel_._on_handle_input(motion)
	equal(panel_.width, 450.0)
	equal(told, [], "nothing told while the drag goes on")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.global_position = Vector2(650.0, 310.0)
	panel_._on_handle_input(release)
	equal(told, [450.0], "the release tells the owner the width")
	motion.global_position = Vector2(100.0, 310.0)
	panel_._on_handle_input(motion)
	equal(panel_.width, 450.0, "motion without a press moves nothing")
	panel_.visible = false
	panel_._on_visibility_changed()
	check(not panel_.handle.visible, "the handle hides with the panel")
	panel_.tab.free()
	panel_.handle.free()
	panel_.free()


func test_panel_shows_badges_selection_and_a_button_per_control() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	equal(panel_.badge_texts(), PackedStringArray(["ARMED 170s"]))
	equal(panel_.button_captions(), PackedStringArray(["D  drain node", "U  resume node", "I  inspect pod", "X  delete pod", "K  cancel job", "H  cluster hold"]))
	check(panel_.action_buttons["cancel"].disabled, "a control the server disables")
	equal(panel_.action_buttons["cancel"].tooltip_text, "select a job", "with the reason as its tooltip")
	check(not panel_.action_buttons["drain"].disabled)
	check(not panel_.confirm_box.visible, "no confirm box without an arm")
	equal(panel_.job_tiles.size(), 0, "n1 runs no job")
	equal(panel_._column.get_child(1).text, ControlsPanel.FOOTER, "the key hints sit right under the title row")
	check(panel_.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.text.begins_with("11:01PM")).is_empty(), "no results section: the outcomes sit under their controls")
	check(not panel_.status_label.visible)
	panel_.refresh(100.0, 9.0)
	equal([panel_.status_label.visible, panel_.status_label.text], [true, "control server unreachable for 9 s"])
	panel_.tab.free()
	panel_.free()


func test_panel_shows_the_confirm_box_while_an_arm_is_pending() -> void:
	var panel_ := panel()
	var sent: Array = []
	panel_.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	check(panel_.key_press("D", 100.0), "a control's key is taken")
	equal(sent, [["/control/arm", {"control": "drain"}]])
	check(not panel_.key_press("Z", 100.0), "an unknown key is not")
	panel_.desk.answer("/control/arm", true, ARM, 100.0)
	panel_.refresh(102.0)
	check(panel_.confirm_box.visible)
	equal(panel_.confirm_label.text, ARM["confirm"])
	equal(panel_.runs_label.text, "runs: " + ARM["runs"])
	equal(panel_.countdown_label.text, "FIRE within 8 s: D again, or the button")
	check(panel_.reason_edit.visible, "the drain takes a reason")
	equal(panel_.fire_button.text, "FIRE")
	equal(panel_.action_buttons["drain"].text, "D  FIRE drain node (8 s)")
	panel_.desk.cancel(103.0)
	panel_.refresh(103.0)
	check(not panel_.confirm_box.visible)
	equal(panel_.notice_label.text, "drain cancelled")
	panel_.tab.free()
	panel_.free()


func test_disarming_dims_the_buttons_in_the_same_refresh() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	check(not panel_.action_buttons["drain"].disabled)
	panel_.desk.answer("/control/armed", true, {"armed": false, "armed_for": 0.0}, 100.0)
	panel_.refresh(100.0)
	check(panel_.action_buttons["drain"].disabled and panel_.action_buttons["delete"].disabled, "held back at once")
	equal(panel_.action_buttons["drain"].tooltip_text, "ARMED off")
	check(not panel_.action_buttons["inspect"].disabled)
	equal(panel_.badge_texts(), PackedStringArray(["SAFE"]))
	panel_.desk.answer("/control/armed", true, {"armed": true, "armed_for": 180.0}, 100.0)
	panel_.refresh(100.0)
	check(not panel_.action_buttons["drain"].disabled)
	equal(panel_.badge_texts(), PackedStringArray(["ARMED 180s"]))
	panel_.tab.free()
	panel_.free()


func test_panel_shows_only_the_highlighted_kind() -> void:
	var panel_ := panel()
	panel_.desk.set_highlight("", "")
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 0, "nothing highlighted: no controls, whatever the server holds selected")
	equal(panel_.highlight_label.text, ControlDesk.NOTHING_HIGHLIGHTED)
	check(not panel_.facts_label.visible and not panel_._jobs_title.visible, "the server's own selection is not shown")
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 6, "a fleet host: the fleet's six")
	equal(panel_.highlight_label.text, "highlighted: slurm node n1")
	check(panel_._jobs_title.visible, "a fleet host: its jobs")
	equal(panel_._jobs_title.text, "jobs on n1")
	panel_.desk.set_highlight("evaluation", "e1", "gobgp.nix", PackedStringArray(["evaluation: gobgp.nix", "state: queued", "3 builds · 1 building"]))
	panel_.refresh(100.0)
	equal(panel_.button_captions(), PackedStringArray(), "no fleet buttons on an evaluation")
	equal(panel_.highlight_label.text, "highlighted: evaluation gobgp.nix")
	equal([panel_.facts_label.visible, panel_.facts_label.text], [true, "evaluation: gobgp.nix\nstate: queued\n3 builds · 1 building"])
	equal([panel_._group_titles[0].text, panel_._group_lines[0].text], ["EVALUATION", ControlDesk.NO_ACTIONS])
	check(not panel_._jobs_title.visible, "the node's jobs belong to the fleet kind")
	panel_.desk.set_highlight("moon", "n2", "n2", PackedStringArray(["slurm node: n2", "state: idle"]))
	panel_.refresh(100.0)
	equal(panel_.button_captions().size(), 6)
	equal(panel_.highlight_label.text, "highlighted: slurm node n2")
	equal([panel_._jobs_title.visible, panel_._jobs_title.text], [true, "jobs on n2"], "the highlighted host's own jobs, whatever the server holds")
	panel_.tab.free()
	panel_.free()


func test_panel_lists_the_jobs_on_the_highlighted_host_and_marks_the_servers_job() -> void:
	var panel_ := panel()
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.refresh(100.0)
	equal(panel_.job_tiles.size(), 1)
	equal([panel_.job_tiles[0].facts["id"], panel_.job_tiles[0].selected], ["7", true], "the server holds job 7: its tile is outlined")
	panel_.desk.answer("/control/select", true, {"node": "n2", "job": "", "kind": "node", "id": "n2", "name": "n2", "role": ""}, 100.0)
	panel_.refresh(100.0)
	check(panel_.job_tiles[0].visible and not panel_.job_tiles[0].selected, "the node replaced the job: no outline, the tile stays")
	panel_.tab.free()
	panel_.free()


func test_inset_and_width() -> void:
	var panel_ := ControlsPanel.new()
	panel_.set_inset(120.0)
	equal(panel_._inset, 120.0, "the band's height is kept for the fit")
	equal(ControlsPanel.fit_height(2000.0, 648.0, 120.0), 648.0 - 120.0 - 2.0 * ControlsPanel.MARGIN, "the panel stops above the band")
	equal([panel_.offset_left, panel_.offset_right, panel_.offset_top], [-ControlsPanel.WIDTH - ControlsPanel.MARGIN, -ControlsPanel.MARGIN, ControlsPanel.MARGIN])
	panel_.tab.free()
	panel_.free()


func test_tab_names_the_keys_and_opens_the_panel() -> void:
	var panel_ := ControlsPanel.new()
	var opened: Array = []
	panel_.toggled.connect(func(open: bool) -> void: opened.append(open))
	panel_.visible = false
	check(panel_.tab != null and panel_.tab.get_parent() == null, "the tab is a sibling, not a child, so it shows while the panel hides")
	equal(panel_.tab.text, ControlsPanel.TAB_CLOSED)
	equal(panel_.tab.offset_right, -ControlsPanel.MARGIN, "closed: at the window's right edge")
	equal(panel_.tab.offset_top, ControlsPanel.MARGIN)
	panel_.tab.pressed.emit()
	check(panel_.visible, "a click on the tab opens the panel")
	equal(opened, [true])
	equal(panel_.tab.text, ControlsPanel.TAB_OPEN)
	equal(panel_.tab.offset_right, panel_.offset_left - 2.0, "open: the tab is the panel's left edge")
	equal(panel_.tab.offset_left, panel_.tab.offset_right - ControlsPanel.TAB_SIZE.x)
	panel_.toggle()
	check(not panel_.visible and opened == [true, false])
	equal(panel_.tab.text, ControlsPanel.TAB_CLOSED)
	panel_.tab.free()
	panel_.free()


func test_panel_opens_without_a_server_and_says_so_once_and_quietly() -> void:
	var panel_ := ControlsPanel.new()
	panel_.configured = false
	panel_.refresh(0.0)
	equal(panel_.badge_texts(), PackedStringArray(["view only"]), "no control server: the header says so, dimly")
	equal([panel_.status_label.visible, panel_.status_label.text], [true, ControlDesk.VIEW_ONLY])
	equal(panel_.button_captions(), PackedStringArray(), "nothing to press")
	check(not panel_.key_press("D", 0.0), "the controls' keys mean nothing yet")
	check(panel_.key_press("A", 0.0), "the ARMED key is still taken")
	panel_.configured = true
	for failing in [0.0, 7.0, 122.0]:  # a server that is configured (or probed) but has never answered
		panel_.refresh(0.0, failing)
		equal(panel_.badge_texts(), PackedStringArray(["view only"]))
		equal(panel_.status_label.text, ControlDesk.VIEW_ONLY, "no error, no address, no seconds")
		equal(panel_.status_label.get_theme_color("font_color"), ControlsPanel.TONES["dim"])
	panel_.desk.update(Controls.parse({"cluster": "demo", "groups": []}))
	panel_.desk.update(Controls.new())  # it answered once and went away: that is an error
	panel_.refresh(0.0, 7.0)
	equal(panel_.badge_texts(), PackedStringArray(["control: unreachable"]))
	equal(panel_.status_label.text, "control server unreachable for 7 s")
	equal(panel_.status_label.get_theme_color("font_color"), ControlsPanel.TONES["error"])
	panel_.tab.free()
	panel_.free()


func test_a_panel_that_is_not_offered_does_not_open() -> void:
	var panel_ := ControlsPanel.new()
	panel_.visible = false
	panel_.offered = false
	panel_.toggle()
	check(not panel_.visible, "its key and its tab do nothing")
	equal(panel_.tab.text, ControlsPanel.TAB_VIEW_ONLY, "the tab offers the list only")
	check(not ControlsPanel.TAB_VIEW_ONLY.contains("controls"))
	panel_.offered = true
	panel_.toggle()
	check(panel_.visible)
	panel_.tab.free()
	panel_.free()


func test_the_outcome_line_sits_under_the_fired_control() -> void:
	var panel_ := panel()
	panel_.desk.press("i", 100.0)
	panel_.desk.answer("/control/arm", true, {"control": "inspect", "target": "n1", "confirm": "lab: I inspects n1", "runs": "kubectl get pod w-n1", "seconds": 10.0}, 100.5)
	panel_.desk.answer("/control/fire", true, {"control": "inspect", "target": "n1", "started": true}, 101.5)
	panel_.refresh(103.5)
	equal(panel_.outcome_labels["inspect"].text, "↳ running… 2 s")
	check(panel_.outcome_labels["inspect"].visible and not panel_.outcome_labels["drain"].visible, "under the fired control only")
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["log_seq"] = 8
	snapshot["results"] = [{"seq": 7, "at": "11:02PM", "text": "FIRE inspect n1: kubectl get pod w-n1"}, {"seq": 8, "at": "11:02PM", "text": "RESULT inspect n1: ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon"}]
	panel_.desk.update(Controls.parse(snapshot))
	panel_.refresh(104.0)
	equal(panel_.outcome_labels["inspect"].text, "↳ ✓ n1: Running · 0 restarts · 3h 2m · has nix-daemon")
	panel_.desk.press("k", 105.0)
	panel_.refresh(105.0)
	equal(panel_.outcome_labels["cancel"].text, "↳ select a job", "a held-back control says why under itself")
	check(not panel_.outcome_labels["inspect"].visible, "one outcome line at a time")


func test_every_line_wraps_and_every_button_clips_so_nothing_runs_past_the_panel() -> void:
	var panel_ := panel()
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["jobs"] = [{"id": "7", "node": "n1", "state": "RUNNING", "elapsed": "1:02:03", "name": "a-job-whose-name-runs-on-and-on-and-on-well-past-the-panel-edge"}]
	snapshot["results"] = [{"seq": 9, "at": "11:02PM", "text": "RESULT inspect n1: ✓ n1: Running · 0 restarts · 3h 2m · image 5f0555654816 · has nix-daemon · last event: Normal Started: Started container slurmd (3h ago)"}]
	panel_.desk.update(Controls.parse(snapshot))
	panel_.desk.fired = {"id": "inspect", "target": "n1", "since_seq": 0, "at": 100.0, "outcome": "✓ n1: Running · 0 restarts · 3h 2m · image 5f0555654816 · has nix-daemon · last event: Normal Started: Started container slurmd (3h ago)", "ok": true, "done": true}
	panel_.refresh(101.0)
	var plain := PackedStringArray()
	for label in panel_.find_children("*", "Label", true, false):
		if label.autowrap_mode == TextServer.AUTOWRAP_OFF and label.get_parent() != panel_._title_row:
			plain.append(label.text)
	equal(plain, PackedStringArray(), "every line but the title row wraps")
	for button in panel_.find_children("*", "Button", true, false):
		if button != panel_.tab:
			check(button.clip_text, "a button clips its caption: %s" % button.text)
	check("a-job-whose-name-runs-on" in "\n".join(panel_.job_tiles[0].tip), "the whole job name is in the tile's hover lines")
	var outcome: Label = panel_.outcome_labels["inspect"]
	equal([outcome.max_lines_visible, outcome.text_overrun_behavior, outcome.autowrap_mode], [ControlsPanel.OUTCOME_LINES, TextServer.OVERRUN_TRIM_ELLIPSIS, TextServer.AUTOWRAP_WORD_SMART], "an outcome wraps and stops at a few lines")
	check(outcome.text.begins_with("↳ ✓ n1: Running"))
	panel_.tab.free()
	panel_.free()


func test_the_panel_is_as_tall_as_its_content_within_the_window_and_scrolls_within_it() -> void:
	equal(ControlsPanel.fit_height(400.0, 648.0, 0.0), 400.0, "short content: the panel ends with it")
	equal(ControlsPanel.fit_height(900.0, 648.0, 89.0), 648.0 - 89.0 - 2.0 * ControlsPanel.MARGIN, "1280x720 (a 1152x648 canvas) with the band: the window's height above it")
	equal(ControlsPanel.fit_height(1200.0, 1080.0, 89.0), 1080.0 - 89.0 - 2.0 * ControlsPanel.MARGIN, "1920x1080 with the band")
	equal(ControlsPanel.fit_height(1000.0, 1080.0, 0.0), 1000.0, "1920x1080 without the band: room enough")
	for window in [648.0, 1080.0]:
		for content in [500.0, 900.0, 1300.0]:
			check(ControlsPanel.fit_height(content, window, 89.0) <= window - 89.0 - 2.0 * ControlsPanel.MARGIN, "the panel never runs past the window (%s in %s)" % [content, window])
	equal(ControlsPanel.scroll_clamp(-50.0, 900.0, 600.0), 0.0, "never above the top")
	equal(ControlsPanel.scroll_clamp(250.0, 900.0, 600.0), 250.0)
	equal(ControlsPanel.scroll_clamp(1000.0, 900.0, 600.0), 300.0, "never past the end")
	equal(ControlsPanel.scroll_clamp(100.0, 400.0, 600.0), 0.0, "content that fits does not scroll")
	var panel_ := panel()
	panel_.refresh(100.0)
	equal(panel_.scroll_key(KEY_A), false, "a letter is not a scroll key")
	check(panel_.scroll_key(KEY_PAGEDOWN) and panel_.scroll_key(KEY_PAGEUP) and panel_.scroll_key(KEY_HOME) and panel_.scroll_key(KEY_END), "the page keys are the panel's")
	check(panel_.FOOTER.contains("pgup/pgdn"), "the footer names the scroll keys")
	panel_.tab.free()
	panel_.free()


func test_the_output_pane_shows_a_whole_text_under_the_controls_and_the_brackets_page_it() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	check(not panel_.output.visible, "nothing to show: no pane")
	check(not panel_.output_key(KEY_BRACKETRIGHT), "the brackets mean nothing without the pane")
	panel_.show_output("log · hello.drv", "\u001b[0mone\r\ntwo\nthree", "live")
	panel_.refresh(100.0)
	check(panel_.output.visible)
	equal(panel_.output.caption_label.text, "log · hello.drv")
	equal(panel_.output.body.text, "one\ntwo\nthree", "escape codes and carriage returns stripped")
	equal(panel_.output.count_label.text, "3 lines")
	equal(panel_.output.state, "live")
	equal(panel_._column.get_child(panel_._column.get_children().find(panel_._groups) + 1), panel_.output, "the pane sits right under the controls")
	check(panel_.output_key(KEY_BRACKETRIGHT) and panel_.output_key(KEY_BRACKETLEFT), "the brackets page the pane")
	check(not panel_.output_key(KEY_A))
	check(panel_.FOOTER.contains("[ ] output") and panel_.FOOTER.contains("\\ follows"), "the footer names the pane's keys")
	panel_.show_output("drain n1", "written", "answer", "4:20PM")
	equal(panel_.output.count_label.text, "1 line · 4:20PM")
	var long := ""
	for i in 9000:
		long += "line %d of a long log\n" % i
	panel_.show_output("worker_metrics w-1", long, "answer")
	check(panel_.output.body.text.length() <= OutputPane.WINDOW_MAX and panel_.output.body.text.begins_with("line "), "only the newest characters are laid out, from a line start")
	check(panel_.output.window.from > 0 and panel_.output.above_mark.visible and not panel_.output.below_mark.visible, "the window starts into the text and the mark says there is more above")
	check(not panel_.output.count_label.text.contains("oldest cut"), "nothing was lost: the text is all there, above the window")
	equal(OutputPane.line_count(""), 0)
	equal(OutputPane.line_count("a\nb\n"), 2)
	panel_.clear_output()
	check(not panel_.output.visible)
	panel_.tab.free()
	panel_.free()


func test_the_output_pane_follows_the_newest_line_until_scrolled_up_and_again_at_the_bottom() -> void:
	var panel_ := panel()
	panel_.refresh(100.0)
	check(not panel_.output_key(KEY_BACKSLASH), "no pane: the follow key means nothing")
	panel_.show_output("log · hello.drv", "one\ntwo", "live")
	var pane: OutputPane = panel_.output
	check(pane.follow and pane.follow_button.on and pane._stick > 0, "a shown log follows its end, the toggle lit, the box pinned")
	check(pane.follow_button.get_parent() == pane.caption_label.get_parent(), "the toggle sits in the caption row")
	check(OutputPane.at_end(830.0, 1000.0, 170.0) and OutputPane.at_end(829.5, 1000.0, 170.0) and not OutputPane.at_end(500.0, 1000.0, 170.0) and OutputPane.at_end(0.0, 100.0, 170.0), "at the end: within a pixel of the last page, or everything fits")
	pane.scrolled(500.0, 1000.0, 170.0)
	check(not pane.follow and not pane.follow_button.on and pane._stick == 0, "scrolled up: the view holds, the toggle goes off")
	panel_.show_output("log · hello.drv", "one\ntwo\nthree", "live")
	equal(pane._stick, 0, "new lines do not move a held view")
	pane.scrolled(830.0, 1000.0, 170.0)
	check(pane.follow and pane.follow_button.on, "back at the bottom: it follows again")
	pane._pinning = true
	pane.scrolled(200.0, 1000.0, 170.0)
	pane._pinning = false
	check(pane.follow, "the pane's own pinning move is not read as a scroll")
	check(pane.page(-1) and not pane.follow, "a page up holds too")
	check(panel_.output_key(KEY_BACKSLASH) and pane.follow and pane._stick > 0, "the key follows again and pins the end")
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		pane.follow_button._gui_input(click)
	check(not pane.follow and not pane.follow_button.on, "a click on the toggle holds the view")
	check(pane.follow_button.tip()[0].begins_with("holding"), "its tip says so")
	pane.set_follow(true)
	check(pane.follow_button.tip()[0].begins_with("following"))
	pane.set_follow(false)
	pane.clear()
	check(pane.follow, "cleared: the next output follows again")
	panel_.tab.free()
	panel_.free()


static func _log_lines(count: int, start: int = 0) -> String:
	var text := ""
	for index in count:
		text += "line %05d of the build log, %s\n" % [start + index, "x".repeat(20 + (index * 7) % 90)]
	return text


func test_the_cut_above_a_held_view_is_what_the_new_text_no_longer_shows() -> void:
	equal(OutputPane.cut_between("one\ntwo\n", 0, "one\ntwo\nthree\n", 0), "", "nothing cut: nothing to move over")
	equal(OutputPane.cut_between("one\ntwo\n", 0, "two\nthree\n", 4), "one\n", "the oldest line cut above the view")
	equal(OutputPane.cut_between("one\ntwo\n", 0, "other\n", 4), "", "a text that does not carry the old one on")
	equal(OutputPane.cut_between("one\ntwo\n", 8, "one\ntwo\n", 0), "", "a text that started over")
	var pane := OutputPane.new()
	pane.body.size = Vector2(260.0, 0.0)
	equal(pane.text_height(""), 0.0)
	var one := pane.text_height("a")
	check(one > 0.0, "a line has a height")
	equal(pane.text_height("a\n"), one, "a trailing newline ends the line, it is not one more")
	equal(pane.text_height("a\nb"), 2.0 * one, "two lines")
	equal(pane.text_height("a\n\n"), 2.0 * one, "an empty line counts")
	check(pane.text_height("x".repeat(300)) > one, "a long line wraps at the body's width")
	pane.free()


## The pane in the live tree (the headless layout is real): a long log shown, the view scrolled
## up, lines coming in leave the top line where it is, with and without the oldest cut above it.
func test_a_held_view_keeps_its_top_line_as_lines_come_in_even_as_the_oldest_are_cut() -> void:
	var tree: SceneTree = Engine.get_main_loop()
	var pane := OutputPane.new()
	pane.size = Vector2(420.0, 220.0)
	tree.root.add_child(pane)
	var text := _log_lines(300)
	pane.show_text("log · hello.drv", text, "live")
	for frame in 4:
		await tree.process_frame
	var bar := pane._scroll.get_v_scroll_bar()
	check(bar.max_value > 3000.0, "a long log laid out: %.0f px" % bar.max_value)
	check(pane.follow and OutputPane.at_end(pane._scroll.scroll_vertical, bar.max_value, bar.page), "followed to the end")
	pane._scroll.scroll_vertical = 1500
	await tree.process_frame
	check(not pane.follow, "scrolled up: held")
	var top := pane.top_line()
	check(top.begins_with("line 00"), "a line of the log in view: %s" % top)
	for round in 4:
		text += _log_lines(30, 300 + round * 30)
		pane.show_text("log · hello.drv", text, "live")
		await tree.process_frame
	equal(pane.top_line(), top, "no cut: the top line stays as 120 lines come in")
	equal(pane._scroll.scroll_vertical, 1500, "and the scroll with it")
	text = _log_lines(1500)
	pane.show_text("log · hello.drv", text, "live")
	for frame in 3:
		await tree.process_frame
	check(pane.above_mark.visible and pane.window.from > 0, "a log past WINDOW_MAX: the window starts into it")
	pane._scroll.scroll_vertical = 9000
	await tree.process_frame
	top = pane.top_line()
	var cut_before: int = pane.window.from
	for round in 4:
		text += _log_lines(30, 1500 + round * 30)
		pane.show_text("log · hello.drv", text, "live")
		await tree.process_frame
	check(pane.window.from > cut_before and pane.body.text.contains(top), "more cut above as lines came in, the line in view still there")
	equal(pane.top_line(), top, "the top line stays as the oldest are cut above it")
	check(pane._scroll.scroll_vertical > 0 and pane._scroll.scroll_vertical < 9000, "the box moved up by the cut: %d" % pane._scroll.scroll_vertical)
	pane.set_follow(true)
	for frame in 4:
		await tree.process_frame
	check(OutputPane.at_end(pane._scroll.scroll_vertical, bar.max_value, bar.page), "following again: pinned to the end")
	tree.root.remove_child(pane)
	pane.free()


func test_a_button_whose_selection_the_console_makes_is_not_greyed() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	snapshot["groups"].append({"id": "evaluation", "title": "EVALUATION", "kind": "evaluation", "lines": [], "controls": [
		{"id": "eval_summary", "key": "I", "label": "summary", "needs": "evaluation", "two_press": false, "mutates": false, "enabled": false, "hint": "select an evaluation"},
		{"id": "eval_abort", "key": "K", "label": "abort", "needs": "evaluation", "two_press": true, "mutates": true, "enabled": false, "hint": "select an evaluation"}]})
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("evaluation", "e1", "gobgp.nix")
	panel_.refresh(100.0)
	check(not panel_.action_buttons["eval_summary"].disabled, "the console selects the evaluation on the press: not greyed")
	check(not panel_.action_buttons["eval_abort"].disabled, "armed: the abort too")
	equal(panel_.action_buttons["eval_abort"].tooltip_text, "selects gobgp.nix first, then arms")
	panel_.desk.answer("/control/armed", true, {"armed": false, "armed_for": 0.0}, 100.0)
	panel_.refresh(100.0)
	check(panel_.action_buttons["eval_abort"].disabled, "ARMED off: a change is held back")
	check(not panel_.action_buttons["eval_summary"].disabled, "a read still runs")
	panel_.desk.answer("/control/armed", true, {"armed": true, "armed_for": 180.0}, 100.0)
	panel_.refresh(100.0)
	check(not panel_.action_buttons["eval_abort"].disabled, "armed again: free again")
	var request := panel_.desk.activate("eval_abort", 100.0)
	equal(request.get("path"), ControlDesk.PATH_SELECT, "the press selects the evaluation first")
	panel_.tab.free()
	panel_.free()


func test_the_hover_box_can_be_reached_and_clicked_after_the_pointer_leaves_the_glyph() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("moon", "n2", "n2")
	panel_.refresh(100.0)
	# a box shown for a glyph at `glyph` (the geometry the panel's own layout would give it in a window)
	var glyph := Rect2(900.0, 120.0, 8.0, 8.0)
	var bounds := Rect2(0.0, 0.0, 1152.0, 648.0)
	var target := {"key": "tile:7", "lines": PackedStringArray(["job 7 · running", "job7"]), "rect": glyph}
	panel_._hover_key = "tile:7"
	panel_._hover_since = 100.0
	panel_._hover_last = target
	panel_.hover_box.show_lines(target["lines"], glyph, Rect2(840.0, 10.0, 296.0, 600.0), bounds, 100.6)
	check(panel_.hover_box.visible)
	var shown_at: Vector2 = panel_.hover_box.global_position
	var box := panel_.hover_box.get_global_rect()
	check(box.end.x < glyph.position.x, "the box sits left of the glyph")
	var halfway := Vector2((box.end.x + glyph.position.x) / 2.0, glyph.get_center().y)
	panel_._track_hover(101.0, halfway)
	check(panel_.hover_box.visible, "halfway across the corridor toward the box: the box stays")
	equal(panel_.hover_box.global_position, shown_at, "and stays put")
	panel_._track_hover(102.0, box.get_center())
	check(panel_.hover_box.visible, "on the box: it stays as long as the pointer does")
	panel_._track_hover(105.0, box.get_center())
	check(panel_.hover_box.visible)
	var copied := []
	panel_.hover_box.clipboard = func(text: String) -> void: copied.append(text)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	panel_.hover_box._gui_input(click)
	equal(copied, ["job 7 · running\njob7"], "a click on the box copies its lines")
	panel_._track_hover(105.1, Vector2(700.0, 500.0))
	check(panel_.hover_box.visible, "gone far from the box and the glyph: it lingers its grace")
	panel_._track_hover(105.1 + HoverBox.GRACE + 0.1, Vector2(700.0, 500.0))
	check(not panel_.hover_box.visible, "then goes")
	panel_.hover_box.free()
	panel_.tab.free()
	panel_.free()

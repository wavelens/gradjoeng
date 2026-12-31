# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func plan(planned_at: String, release: int = 0, add: int = 0, extra: Dictionary = {}) -> Solver:
	var solver := {"known": true, "planned_at": planned_at, "method": "exact", "actual_per_hour": 58.2, "planned_per_hour": 58.2 - 4.6 * release,
		"types": [{"instance_type": "big.a", "existing": 9, "keep": 9 - release, "add": 0, "release": release, "price_per_hour": 4.0},
			{"instance_type": "mid.b", "existing": 2, "keep": 2, "add": add, "release": 0, "price_per_hour": 2.0}], "nodes": []}
	solver.merge(extra, true)
	return Fleet.parse({"polled_at": "x", "solver": solver}).solver


static func texts(news: Array[Dictionary]) -> Array:
	var out := []
	for line in news:
		out.append(line["text"])
	return out


func test_the_first_plan_is_a_line_and_the_same_plan_again_is_none() -> void:
	var notes := SolverNotes.new()
	equal(texts(notes.observe(plan("a"), 0.0)), ["solver  plan  keep 11 · release 0 · add 0   $58 → $58/h"])
	for step in 20:
		check(notes.observe(plan("p%d" % step), 30.0 * (step + 1)).is_empty(), "a plan every 30 s that keeps everything says nothing")


func test_a_plan_that_differs_is_a_line_and_a_flapping_plan_is_held_to_the_rate() -> void:
	var notes := SolverNotes.new()
	notes.observe(plan("a"), 0.0)
	equal(texts(notes.observe(plan("b", 2), 200.0)), ["solver  plan  keep 9 · release 2 · add 0   $58 → $49/h"])
	var lines := 0
	for step in 8:  # it flips every 30 s for four minutes
		lines += notes.observe(plan("f%d" % step, 0 if step % 2 == 0 else 2), 230.0 + step * 30.0).size()
	check(lines <= 2, "at most one plan line in PLAN_EVERY")
	equal(texts(notes.observe(plan("z", 1), 1000.0)), ["solver  plan  keep 10 · release 1 · add 0   $58 → $54/h"])


func test_a_resize_is_told_once_until_it_is_gone() -> void:
	var notes := SolverNotes.new()
	notes.observe(plan("a"), 0.0)
	var replace := {"types": [{"instance_type": "big.a", "existing": 2, "keep": 0, "add": 0, "release": 2, "price_per_hour": 4.0},
		{"instance_type": "mid.b", "existing": 0, "keep": 0, "add": 2, "release": 0, "price_per_hour": 2.0}]}
	var first := texts(notes.observe(plan("b", 0, 0, replace), 200.0))
	check(first.has("solver  resize  big.a → mid.b  downgrade"))
	equal(first.size(), 2, "the plan's line and the resize")
	check(notes.observe(plan("c", 0, 0, replace), 230.0).is_empty())
	notes.observe(plan("d"), 400.0)
	check(texts(notes.observe(plan("e", 0, 0, replace), 600.0)).has("solver  resize  big.a → mid.b  downgrade"), "told again once it came back")


func test_the_ceiling_unplaced_work_the_method_and_the_feed_each_say_their_change_once() -> void:
	var notes := SolverNotes.new()
	notes.observe(plan("a"), 0.0)
	equal(texts(notes.observe(plan("b", 0, 0, {"ceiling_binds": true}), 30.0)), ["solver  spend ceiling binds the plan"])
	check(notes.observe(plan("c", 0, 0, {"ceiling_binds": true}), 60.0).is_empty())
	equal(texts(notes.observe(plan("d"), 90.0)), ["solver  spend ceiling no longer binds"])
	var stuck := {"unplaced_work": [{"architecture": "x", "cpus_milli": 1, "memory_mb": 1, "secs": 1.0, "jobs": 3}]}
	equal(texts(notes.observe(plan("e", 0, 0, stuck), 120.0)), ["solver  3 jobs without a node"])
	check(notes.observe(plan("f", 0, 0, stuck), 150.0).is_empty())
	equal(texts(notes.observe(plan("g"), 180.0)), ["solver  all work placed again"])
	equal(texts(notes.observe(plan("h", 0, 0, {"method": "greedy"}), 210.0)), ["solver  method exact → greedy"])
	equal(texts(notes.observe(plan("i"), 240.0)), ["solver  method greedy → exact"])
	equal(texts(notes.observe(Fleet.parse({"polled_at": "x"}).solver, 270.0)), ["solver  gone from the feed"])
	check(notes.observe(Fleet.parse({"polled_at": "x"}).solver, 300.0).is_empty())
	equal(texts(notes.observe(plan("j"), 330.0)), ["solver  back in the feed"])
	check(SolverNotes.new().observe(Fleet.parse({"polled_at": "x"}).solver, 0.0).is_empty(), "a feed that never had a planner says nothing")


## Every line the planner's news can say, in its short form, with numbers and names as long as
## they get: [text, the lines it may take on the message screen].
static func every_short() -> Array:
	var out := []
	var notes := SolverNotes.new()
	var big := {"actual_per_hour": 1234.0, "planned_per_hour": 1180.0, "types": [{"instance_type": "c7i-flex.12xlarge", "existing": 480, "keep": 480, "add": 24, "release": 0, "price_per_hour": 4.0},
		{"instance_type": "r8gd.metal-48xl", "existing": 36, "keep": 0, "add": 0, "release": 36, "price_per_hour": 2.0}]}
	for line in notes.observe(plan("a"), 0.0):
		out.append([line.get("short", ""), 1])  # a plan of an ordinary size: one line
	for line in notes.observe(plan("b", 0, 0, big), 200.0):
		out.append([line.get("short", ""), 2])  # the largest plan and the longest type names: two
	var stuck := {"unplaced_work": [{"architecture": "x", "cpus_milli": 1, "memory_mb": 1, "secs": 1.0, "jobs": 12345}]}
	var steps := [plan("c", 0, 0, {"ceiling_binds": true}), plan("d"), plan("e", 0, 0, stuck), plan("f"), plan("g", 0, 0, {"method": "greedy"}), plan("h"), Fleet.parse({"polled_at": "x"}).solver, plan("i")]
	for index in steps.size():
		for line in notes.observe(steps[index], 400.0 + 30.0 * index):
			out.append([line.get("short", ""), 1])
	return out


func test_every_line_has_a_short_form_that_fits_the_message_screen_whole() -> void:
	var shorts := every_short()
	equal(shorts.map(func(pair: Array) -> String: return pair[0]), ["plan =11 +0 -0 $58→$58", "plan =480 +24 -36 $1234→$1180", "r8gd.metal-48xl → c7i-flex.12xlarge up", "plan =11 +0 -0 $58→$58", "ceiling binds", "ceiling free", "12345 jobs no node", "all placed",
		"exact → greedy", "greedy → exact", "feed gone", "feed back"], "every kind of line, none without a short form")
	var columns := SolverConsolePanel.message_columns()
	var room := SolverConsolePanel.body_size().x - SolverConsolePanel.MESSAGE_GUTTER
	for pair: Array in shorts:
		var parts := SolverConsolePanel.fold(pair[0], columns)
		check(parts.size() <= pair[1], "'%s' takes %d lines of %d letters on the message screen, %d at most" % [pair[0], parts.size(), columns, pair[1]])
		for part in parts:
			check(SolverConsolePanel.wide(part, SolverConsolePanel.MESSAGE_TEXT) <= room + 0.01, "'%s' is %.1f wide in a room of %.1f" % [part, SolverConsolePanel.wide(part, SolverConsolePanel.MESSAGE_TEXT), room])
	var all := PackedStringArray(shorts.map(func(pair: Array) -> String: return pair[0]))
	var laid := SolverConsolePanel.lay_messages(all.slice(4), columns, SolverConsolePanel.body_size().y)
	equal(laid.size(), 5, "five messages of a line stand on the screen at once")
	var whole := SolverConsolePanel.lay_messages(all, columns, SolverConsolePanel.body_size().y)
	var lines := 0
	for index in whole.size():
		equal(Array(whole[index]), Array(SolverConsolePanel.fold(all[index], columns)), "what stands there is the whole message, in order")
		lines += whole[index].size()
	check(whole.size() >= 3 and whole.size() < all.size() and SolverConsolePanel.MESSAGE_TEXT + (lines - 1) * (SolverConsolePanel.MESSAGE_TEXT + 1.0) + (whole.size() - 1) * SolverConsolePanel.MESSAGE_GAP <= SolverConsolePanel.body_size().y + 0.5,
		"the newest stand whole inside the screen (%d messages, %d lines) and the rest wait" % [whole.size(), lines])
	print("message screen: %d letters a line, %.1f wide; " % [columns, room], shorts.map(func(pair: Array) -> String: return "%s=%.1f" % [pair[0], SolverConsolePanel.wide(pair[0], SolverConsolePanel.MESSAGE_TEXT)]))


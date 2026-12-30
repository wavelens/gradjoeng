# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The fleet's job queue: its depth over time, its rows grouped, sorted and filtered, the
## inspector's keys and clicks, and rows that ease as jobs come and go.

const FRAME := 1.0 / 60.0


func job(id: String, name: String, partition: String, state: String, wait: float, extra: Dictionary = {}) -> Dictionary:
	var row := {"id": id, "name": name, "partition": partition, "state": state, "node": "", "elapsed_s": 0, "user": "runner", "cpus": 4, "mem_mb": 8192, "reason": "", "wait_s": wait, "submitted": "2026-01-02T03:00:00", "priority": 100}
	row.merge(extra, true)
	return row


func feed(pending: int = 6, running: int = 4) -> Dictionary:
	var jobs := []
	for index in pending:
		jobs.append(job(str(100 + index), "build-%02d" % index, "x86" if index % 3 else "arm", "PENDING", 60.0 * (index + 1), {"reason": "Resources" if index % 2 else "Priority", "cpus": 2 + index}))
	for index in running:
		jobs.append(job(str(200 + index), "test-%02d" % index, "x86" if index % 2 else "arm", "RUNNING", 30.0, {"node": "node-%d" % index, "elapsed_s": 100 * (index + 1)}))
	return {"polled_at": "2026-01-02T03:15:00Z", "nodes": [{"name": "node-0", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16}], "jobs": jobs}


func test_a_job_carries_what_the_feed_says_of_its_place_in_the_queue() -> void:
	var fleet := Fleet.parse(feed())
	var first: Fleet.Job = fleet.jobs[0]
	equal([first.state, first.reason, first.cpus, first.mem_mb, first.wait_s, first.priority, first.queued], ["pending", "Priority", 2, 8192, 60.0, 100, true])
	var bare := Fleet.parse({"jobs": [{"id": "1", "name": "a", "partition": "x86", "state": "RUNNING"}]}).jobs[0]
	equal([bare.reason, bare.cpus, bare.wait_s, bare.queued], ["", 0, 0.0, false], "a feed without the queue fields still parses")


func test_the_depth_history_samples_each_feed_and_keeps_a_bounded_window() -> void:
	var queue := SlurmQueue.new()
	var fleet := Fleet.parse(feed())
	equal(SlurmQueue.depth_of(fleet.jobs), {"arm": [2, 2], "x86": [4, 2]})
	queue.observe(fleet.jobs, 0.0)
	queue.observe(fleet.jobs, 1.0)
	equal(queue.samples.size(), 1, "a second answer within the sampling gap adds no sample")
	for index in SlurmQueue.HISTORY + 20:
		queue.observe(Fleet.parse(feed(index % 9, 3)).jobs, 5.0 * (index + 1))
	equal(queue.samples.size(), SlurmQueue.HISTORY, "the oldest samples leave")
	equal(Array(queue.partitions), ["arm", "x86"], "arm, x86, then the others by name")
	equal(Array(SlurmQueue.ordered(["zeta", "x86", "gpu", "arm"])), ["arm", "x86", "gpu", "zeta"])
	equal(queue.series("x86").size(), SlurmQueue.HISTORY)
	equal(queue.series("gpu")[0], [0, 0], "a partition without jobs is a flat line")
	check(queue.peak() >= 5, "the charts share the deepest sample as their scale: %d" % queue.peak())
	near(SlurmQueue.oldest_wait(fleet.jobs), 360.0, 1e-6, "the longest any pending job has waited")
	near(SlurmQueue.oldest_wait(fleet.jobs, "arm"), 240.0, 1e-6)


func test_rows_group_by_partition_and_state_and_sort_and_filter() -> void:
	var fleet := Fleet.parse(feed())
	var rows := SlurmQueue.rows(fleet.jobs)
	equal(rows.map(func(row: Fleet.Job) -> String: return row.id), ["103", "100", "202", "200", "105", "104", "102", "101", "203", "201"], "arm before x86, pending before running, the longest wait first")
	equal(SlurmQueue.rows(fleet.jobs, {"partition": "arm", "state": "pending"}).map(func(row: Fleet.Job) -> String: return row.id), ["103", "100"])
	equal(SlurmQueue.rows(fleet.jobs, {"reason": "Resources"}).size(), 3)
	equal(SlurmQueue.rows(fleet.jobs, {"state": "pending"}, "cpus")[0].id, "103", "the largest ask first inside its group")
	equal(SlurmQueue.rows(fleet.jobs, {"partition": "x86", "state": "pending"}, "name").map(func(row: Fleet.Job) -> String: return row.name), ["build-01", "build-02", "build-04", "build-05"])
	var listed := SlurmQueue.listing(rows)
	var headings := listed.filter(func(row: Dictionary) -> bool: return row["heading"])
	equal(headings.map(func(row: Dictionary) -> Array: return [row["partition"], row["state"], row["count"]]), [["arm", "pending", 2], ["arm", "running", 2], ["x86", "pending", 4], ["x86", "running", 2]])
	equal(listed.size(), 14, "a heading before each group, then its jobs")
	var facets := SlurmQueue.facets(fleet.jobs)
	equal([facets["partition"], facets["state"], facets["reason"]], [{"arm": 4, "x86": 6}, {"pending": 6, "running": 4}, {"Priority": 3, "Resources": 3}])
	equal([SlurmQueue.cycle("", ["arm", "x86"]), SlurmQueue.cycle("arm", ["arm", "x86"]), SlurmQueue.cycle("x86", ["arm", "x86"]), SlurmQueue.cycle("gone", ["arm"]), SlurmQueue.cycle("", [])], ["arm", "x86", "", "arm", ""])


func test_a_job_is_drawn_from_short_facts() -> void:
	equal([SlurmQueue.age_text(45.0), SlurmQueue.age_text(720.0), SlurmQueue.age_text(3.2 * 3600.0), SlurmQueue.age_text(2.5 * 86400.0)], ["45s", "12m", "3h", "2d"])
	equal([SlurmQueue.memory_text(512), SlurmQueue.memory_text(8192), SlurmQueue.memory_text(1536 * 1024), SlurmQueue.memory_text(0)], ["512M", "8G", "1.5T", ""])
	equal([SlurmQueue.reason_chip("Resources"), SlurmQueue.reason_chip("Priority"), SlurmQueue.reason_chip("AssocGrpCpuLimit"), SlurmQueue.reason_chip("licenses"), SlurmQueue.reason_chip("")], ["RES", "PRI", "AGCL", "LICE", ""])
	equal(SlurmQueue.wait_color(10.0), SlurmQueue.WAITING, "a fresh wait")
	equal(SlurmQueue.wait_color(7200.0), SlurmQueue.STUCK, "a long one")
	var fleet := Fleet.parse(feed())
	near(SlurmQueue.bar_of(fleet.jobs[5], 360.0, 400.0), 1.0, 1e-6, "the longest wait fills its bar")
	near(SlurmQueue.bar_of(fleet.jobs[0], 360.0, 400.0), 60.0 / 360.0, 1e-6)
	near(SlurmQueue.bar_of(fleet.jobs[6], 360.0, 400.0), 0.25, 1e-6, "a running job by its run")
	var card := SlurmQueue.card(fleet.jobs[1])
	equal(card.map(func(line: Dictionary) -> String: return line["label"]), ["job", "state", "waiting", "reason", "partition", "cpus", "memory", "priority", "submitted", "user"])
	equal(SlurmQueue.card(fleet.jobs[6]).map(func(line: Dictionary) -> String: return line["label"]).slice(0, 5), ["job", "state", "running", "waited", "node"])
	equal([FleetPanel.queue_text(0, 0.0), FleetPanel.queue_text(7, 720.0)], ["0", "7 ▲12m"], "the band's strip: how many wait and how long the oldest has")


func test_the_depth_chart_stacks_pending_on_running_with_the_newest_at_the_right() -> void:
	var box := Rect2(10.0, 20.0, 119.0, 30.0)
	equal(QueuePanel.depth_areas([[1, 1]], 4.0, box), [] as Array[Dictionary], "one sample draws nothing")
	var areas := QueuePanel.depth_areas([[0, 2], [2, 2], [4, 0]], 4.0, box)
	equal(areas.map(func(area: Dictionary) -> String: return area["state"]), ["running", "pending"])
	var pending: PackedVector2Array = areas[1]["points"]
	var tops := Array(pending).filter(func(point: Vector2) -> bool: return is_equal_approx(point.x, box.end.x))
	check(tops.any(func(point: Vector2) -> bool: return is_equal_approx(point.y, box.position.y)), "the newest sample is at the right edge, four pending to the top: %s" % str(tops))
	for area in areas:
		for point in area["points"]:
			check(box.grow(0.01).has_point(point), "inside the chart: %s" % point)
	equal(QueuePanel.depth_areas([[0, 0], [0, 0]], 4.0, box), [] as Array[Dictionary], "an empty queue is an empty chart")


func panel() -> QueuePanel:
	var inspector := QueuePanel.new()
	inspector.fleet = Fleet.parse(feed())
	inspector.queue = SlurmQueue.new()
	inspector.queue.observe(inspector.fleet.jobs, 0.0)
	inspector.size = Vector2(QueuePanel.WIDTH, QueuePanel.HEIGHT)
	inspector._rows_rect = Rect2(10.0, 100.0, 640.0, 290.0)
	inspector._listing = inspector.listing()
	return inspector


func test_the_inspector_moves_filters_sorts_and_opens_a_card_by_keys() -> void:
	var inspector := panel()
	check(inspector.key(KEY_DOWN), "down is taken")
	equal(inspector.cursor, "103", "the cursor starts on the first job")
	inspector.key(KEY_J)
	inspector.key(KEY_J)
	equal(inspector.cursor, "202", "and steps over the headings")
	inspector.key(KEY_K)
	equal(inspector.cursor, "100")
	inspector.key(KEY_ENTER)
	check(inspector.card_open, "enter opens the card")
	check(inspector.escape() and not inspector.card_open, "esc closes the card first")
	check(not inspector.escape(), "then it is the owner's to close the panel")
	inspector.key(KEY_P)
	equal(inspector.filter["partition"], "arm")
	equal(inspector.job_ids(), ["103", "100", "202", "200"])
	inspector.key(KEY_S)
	equal(inspector.filter["state"], "pending")
	inspector.key(KEY_R)
	equal(inspector.filter["reason"], "Priority")
	equal(inspector.job_ids(), ["100"], "arm, pending, for priority")
	inspector.key(KEY_P)
	inspector.key(KEY_P)
	equal(inspector.filter["partition"], "", "a filter cycles back to all")
	inspector.filter = {"partition": "", "state": "", "reason": ""}
	inspector.key(KEY_O)
	equal(inspector.sort, "cpus")
	check(not inspector.key(KEY_F), "a key that is not the inspector's is left alone")
	for step in 40:
		inspector.key(KEY_PAGEDOWN)
	equal(inspector.cursor, inspector.job_ids().back(), "paging stops at the last job")
	inspector.free()


func test_a_click_picks_a_chip_or_a_row_and_its_card_stands_in_front_beside_the_panel() -> void:
	var inspector := panel()
	inspector._chips = [{"rect": Rect2(10, 70, 50, 16), "which": "partition", "value": "x86"}, {"rect": Rect2(600, 70, 50, 16), "which": "sort", "value": "wait"}]
	inspector.click(Vector2(20.0, 75.0))
	equal(inspector.filter["partition"], "x86", "a chip picks its value")
	inspector.click(Vector2(20.0, 75.0))
	equal(inspector.filter["partition"], "", "again lets it go")
	inspector.click(Vector2(610.0, 75.0))
	equal(inspector.sort, "cpus")
	inspector.sort = "wait"
	inspector._listing = inspector.listing()
	inspector.click(Vector2(100.0, 100.0 + QueuePanel.ROW * 1.5))
	equal([inspector.cursor, inspector.card_open], ["103", true], "a click on a row takes the cursor and opens its card")
	inspector.click(Vector2(100.0, 100.0 + QueuePanel.ROW * 0.5))
	equal(inspector.cursor, "103", "a heading is not a job")
	inspector.click(Vector2(100.0, 100.0 + QueuePanel.ROW * 1.5))
	check(not inspector.card_open, "a click on the chosen row closes it")
	var screen := Vector2(1152.0, 720.0)
	var beside := Rect2(246.0, 200.0, 660.0, 400.0)
	var card := QueuePanel.card_place(150.0, Vector2(230.0, 180.0), beside, screen)
	check(card.position.x >= beside.end.x, "the card stands right of the panel, off its rows: %s" % card)
	check(Rect2(Vector2.ZERO, screen).encloses(card), "inside the screen")
	var tight := QueuePanel.card_place(150.0, Vector2(230.0, 180.0), Rect2(700.0, 200.0, 440.0, 400.0), screen)
	check(tight.end.x <= 700.0, "without room on the right it stands on the left: %s" % tight)
	check(QueuePanel.card_place(390.0, Vector2(230.0, 300.0), beside, screen).end.y <= screen.y, "and never off the bottom")
	var wide := Rect2(86.0, 200.0, 980.0, 440.0)
	var inside := QueuePanel.card_place(60.0, Vector2(380.0, 180.0), wide, screen)
	check(inside.end.x <= wide.end.x and inside.position.x >= wide.position.x, "a panel as wide as the screen keeps the card inside its right edge")
	check(inside.position.y >= wide.position.y + 60.0 + QueuePanel.ROW, "under the chosen row, which stays in sight: %s" % inside)
	var low := QueuePanel.card_place(400.0, Vector2(380.0, 180.0), wide, screen)
	check(low.end.y <= wide.position.y + 400.0, "or over it when the screen ends first: %s" % low)
	var columns := QueuePanel.columns(640.0)
	var order := ["name", "bar", "age", "reason", "cpus", "memory", "node"]
	for index in range(1, order.size()):
		check(columns[order[index]] > columns[order[index - 1]], "%s is right of %s" % [order[index], order[index - 1]])
	inspector.free()


func test_rows_keep_one_height_and_ease_as_jobs_come_and_go() -> void:
	var slide := RowSlide.new(18.0)
	var first := slide.settle(["a", "b", "c"], FRAME)
	equal(first.map(func(place: Dictionary) -> float: return place["y"]), [0.0, 18.0, 36.0], "a row every pitch, whatever it says")
	check(first.all(func(place: Dictionary) -> bool: return place["alpha"] == 0.0), "new rows fade in")
	for frame in 30:
		slide.settle(["a", "b", "c"], FRAME)
	var widest := 0.0
	var before := {"c": 36.0}
	var seen_gone := false
	for frame in 60:
		for place in slide.settle(["a", "new", "c"], FRAME):
			if place["key"] == "c":
				widest = maxf(widest, absf(place["y"] - before["c"]))
				before["c"] = place["y"]
			if place["key"] == "b":
				seen_gone = seen_gone or (place["gone"] and place["alpha"] < 1.0)
	check(seen_gone, "a row that left fades out where it was")
	check(not slide.places.has("b"), "and is gone")
	near(slide.places["c"]["y"], 36.0, 0.01)
	slide.settle(["new", "c"], FRAME)
	var step: float = absf(slide.places["c"]["y"] - 36.0)
	check(step > 0.0 and step <= RowSlide.SPEED * FRAME + 0.01, "the rows under a row that left move up by a step, not at once: %.2f" % step)
	equal(RowSlide.reordered(["a", "b", "c", "d"], ["a", "c", "d"]), {}, "rows that only close ranks did not change places")
	equal(RowSlide.reordered(["a", "b", "c", "d"], ["a", "x", "b", "c", "d"]), {}, "nor rows that make room")
	equal(RowSlide.reordered(["a", "b", "c", "d"], ["d", "a", "b", "c"]).keys(), ["d"], "the one row that jumped past the others did")
	var jumped := RowSlide.new(18.0)
	for frame in 30:
		jumped.settle(["a", "b", "c", "d"], FRAME)
	jumped.settle(["d", "a", "b", "c"], FRAME)
	equal([jumped.places["d"]["y"], jumped.places["d"]["alpha"] < 0.2], [0.0, true], "it fades in at its new line instead of sliding through the rows between")
	slide.reveal(40, 100, 180.0)
	near(slide.goal, 41 * 18.0 - 180.0, 1e-6, "the scroll goal brings a far row to the window's bottom")
	slide.reveal(60, 100, 185.0)
	near(fmod(slide.goal, 18.0), 0.0, 1e-6, "on a whole line: the first row shown is flush with the window's top")
	check(60 * 18.0 + 18.0 <= slide.goal + 185.0 + 18.0, "and the row asked for is in the window")
	slide.settle(["new", "c"], FRAME)
	check(slide.scroll > 0.0 and slide.scroll < slide.goal, "and the scroll eases there")
	slide.wheel(-1000.0, 100, 180.0)
	equal(slide.goal, 0.0, "never past the top")
	equal(slide.line_at(20.0), floori((20.0 + slide.scroll) / 18.0))


func test_a_burst_of_one_kind_from_one_worker_is_one_traffic_line() -> void:
	var world := World.new()
	for index in 5:
		world.apply(Effects.WorkerMessage.new("w1", false, "log_chunk", 1000))
		world.update(0.05)
	equal(world.messages.size(), 1, "five log chunks in a quarter of a second are one line")
	equal([world.messages[0].count, world.messages[0].bytes], [5, 5000])
	check(world.messages[0].text.contains("×5") and world.messages[0].text.contains(World.byte_size(5000)), "that counts them and their bytes: " + world.messages[0].text)
	world.apply(Effects.WorkerMessage.new("w1", true, "log_chunk", 10))
	world.apply(Effects.WorkerMessage.new("w2", false, "log_chunk", 10))
	world.update(0.05)
	world.apply(Effects.WorkerMessage.new("w2", false, "nar_push", 10))
	world.update(0.05)
	equal(world.messages.size(), 4, "another direction, another worker or another kind is a line of its own")
	for frame in 30:
		world.update(0.05)
	world.apply(Effects.WorkerMessage.new("w2", false, "nar_push", 10))
	world.update(0.05)
	equal(world.messages.size(), 5, "and so is the same again once the burst is over")
	equal(World.message_line(true, "assign_job", 0, 1), "{0}  ->  assign_job")


func test_a_long_job_name_shows_whole_where_it_fits_and_the_keys_say_what_they_do() -> void:
	var font := Hud.monospace()
	var long_name := "Nix Build - abcdefghijklmnopqrstuvwxyz012345-ci-portal-e2e-shard-03-of-12-x86_64-linux.drv"
	equal(QueuePanel.shown_name(long_name), "ci-portal-e2e-shard-03-of-12-x86_64-linux", "what it builds, without the prefix, the hash and the suffix")
	equal(QueuePanel.shown_name("plain job"), "plain job")
	var columns := QueuePanel.columns(QueuePanel.WIDTH - 2.0 * QueuePanel.PAD)
	check(columns["name_width"] >= 440.0, "the name has the room the fixed parts leave: %.0f px" % columns["name_width"])
	equal(QueuePanel.name_in(QueuePanel.shown_name(long_name), columns["name_width"], font, 10), "ci-portal-e2e-shard-03-of-12-x86_64-linux", "shown whole")
	var huge := "tests-" + "very-long-segment-".repeat(12) + "end"
	var cut := QueuePanel.name_in(huge, columns["name_width"], font, 10)
	check(cut.contains("…") and cut.begins_with("tests-") and cut.ends_with("end"), "only a name wider than the column is cut, by its middle: " + cut)
	check(font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x <= columns["name_width"] + 8.0, "to the column's width")
	equal(QueuePanel.KEYS.map(func(key: Array) -> String: return key[0]), ["p", "s", "o", "r"], "every filter and sort key is drawn with its cap")
	equal(QueuePanel.KEYS.map(func(key: Array) -> String: return key[2]), ["partition", "state", "sort", "pending because"], "and what it cycles")
	equal(QueuePanel.reason_color("Resources"), QueuePanel.reason_color("Resources"), "a reason keeps its colour")
	check(QueuePanel.REASON_COLORS.has(QueuePanel.reason_color("Priority")))
	check(QueuePanel.CARD_WIDTH >= 360.0, "the card is wide enough for a long name on a few lines")

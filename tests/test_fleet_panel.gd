# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_height_grows_per_row() -> void:
	near(FleetPanel.height_for(0), FleetPanel.MARGIN.y * 2.0 + FleetPanel.HEADER)
	near(FleetPanel.height_for(2) - FleetPanel.height_for(1), FleetPanel.ROW_HEIGHT)


func test_the_band_is_a_strip_until_its_details_open() -> void:
	var panel := FleetPanel.new(5.0)
	panel.show_fleet(Fleet.parse({"nodes": [{"name": "a1", "arch": "aarch64", "state": "idle"}, {"name": "x1", "arch": "x86_64", "state": "mixed"}, {"name": "x2", "arch": "x86_64", "state": "idle"}], "jobs": [{"id": 1, "node": "x1", "state": "RUNNING"}, {"id": 2, "state": "PENDING"}]}))
	near(panel.height(), FleetPanel.height_for(0), 1e-4, "closed: the strip alone, whatever the rows")
	panel.details = true
	near(panel.height(), FleetPanel.height_for(2), 1e-4, "open: a row per architecture")
	var badges := FleetPanel.pool_badges(panel.fleet())
	equal(badges.map(func(badge: Dictionary) -> Array: return [badge["pool"], badge["count"]]), [["arm", 1], ["x86", 2]], "a badge per pool present, in the rows' order")
	equal(badges[1]["color"], FleetMoons.POOL_COLORS["x86"], "in the pool's ring colour")
	equal(FleetPanel.meter_short(2, 3), "+2 −3")
	equal([FleetPanel.toggle_text(false), FleetPanel.toggle_text(true)], ["▸ b details", "▾ b strip"], "the toggle names the key and what it does next")
	var lines := panel.strip_tooltip(panel.fleet().received)
	equal(lines[0]["text"], panel.fleet().summary(), "the strip's hover says the counts in words")
	equal(lines.size(), 5, "the summary, the fleet's two arcs, the meter, the age")
	equal([lines[1]["text"], lines[1]["color"]], ["idle 83%", FleetMoons.ACTIVITY_COLORS["idle"]], "the fleet's ring: two idle hosts and a running one, a host each")
	equal([lines[2]["text"], lines[2]["color"]], ["running (nothing reported) 17%", FleetMoons.ACTIVITY_COLORS["running"]])
	check(panel.healthy(panel.fleet().received), "a fresh feed with nodes is healthy: the dot alone")
	panel.show_outage(3.0)
	check(not panel.healthy(panel.fleet().received), "an outage is trouble: the words come back")
	panel.free()


func test_tile_width_fills_then_clamps() -> void:
	near(FleetPanel.tile_width(1000.0, 4), FleetPanel.TILE.x)
	near(FleetPanel.tile_width(400.0, 10), (400.0 + FleetPanel.GAP) / 10 - FleetPanel.GAP)
	near(FleetPanel.tile_width(100.0, 50), FleetPanel.TILE_FLOOR, 1e-6, "never narrower than the floor")
	near(FleetPanel.tile_width(100.0, 0), FleetPanel.TILE.x)


func test_fit_text_keeps_short_and_trims_long() -> void:
	var font := Hud.monospace()
	equal(FleetPanel.fit_text("ab", font, 10, 1000.0), "ab")
	if font.get_string_size("abc", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > 0.0:
		var trimmed := FleetPanel.fit_text("a-very-long-host-name-indeed", font, 10, 40.0)
		check(trimmed.ends_with("…") and trimmed.length() < 28, "trimmed: %s" % trimmed)


func test_panel_tracks_the_latest_fleet() -> void:
	var panel := FleetPanel.new(5.0)
	check(panel.stale(), "no feed yet is stale")
	equal(panel.age_text(), "waiting for feed")
	panel.show_fleet(Fleet.parse({"nodes": [{"name": "n1", "arch": "x86_64", "state": "idle"}]}))
	check(not panel.stale(), "fresh feed is not stale")
	equal(panel.fleet().hosts.size(), 1)
	near(panel.height(), FleetPanel.height_for(0), 1e-4, "the strip alone until the details open")
	panel.details = true
	near(panel.height(), FleetPanel.height_for(1))
	panel.free()


func test_meter_and_sparkline() -> void:
	equal(FleetPanel.meter_text(3, 2, 28), "+3/-2 per min · 28 running")
	equal(FleetPanel.sparkline(PackedInt32Array([5]), Vector2(10, 10)).size(), 0)
	var points := FleetPanel.sparkline(PackedInt32Array([0, 2, 4]), Vector2(10, 10))
	equal(points, PackedVector2Array([Vector2(0, 10), Vector2(5, 5), Vector2(10, 0)]))


func test_panel_counts_activity_between_polls() -> void:
	var panel := FleetPanel.new(5.0)
	panel.show_fleet(Fleet.parse({"jobs": [{"id": "1", "state": "running"}]}))
	panel.show_fleet(Fleet.parse({"jobs": [{"id": "1", "state": "running"}, {"id": "2", "state": "running"}]}))
	equal(panel.activity().started_per_minute(Time.get_unix_time_from_system()), 1)
	panel.free()


func test_a_feed_outage_reads_reconnecting() -> void:
	var panel := FleetPanel.new(5.0)
	panel.show_outage(7.6)
	equal(panel.age_text(), "reconnecting 7s")
	panel.show_outage(0.0)
	equal(panel.age_text(), "waiting for feed")


func test_a_puck_tooltip_lists_the_builds_the_feed_knows() -> void:
	var job := Fleet.Job.new()
	job.name = "Nix Build - 0123456789abcdef0123456789abcdef-graph-690.drv"
	job.node = "arm-3"
	job.elapsed_s = 9060.0
	equal(FleetPanel.job_tooltip(job).map(func(line: Dictionary) -> String: return line["text"]), ["graph-690 · arm-3 · 2h 31m"], "an older feed: the job line only")
	job.building_kind = "none"
	job.log_bytes = 22472354
	equal(FleetPanel.job_tooltip(job)[1], {"text": "no build running · log 22.5 MB", "dim": true})
	job.building = PackedStringArray(["pybind11-2.13", "zlib-1.3"])
	job.building_kind = "live"
	job.building_more = 4
	var lines := FleetPanel.job_tooltip(job)
	equal(lines.map(func(line: Dictionary) -> String: return line["text"]), ["graph-690 · arm-3 · 2h 31m", "building now:", "pybind11-2.13", "zlib-1.3", "+4 more"])
	equal(lines.map(func(line: Dictionary) -> bool: return line["dim"]), [false, true, false, false, true])
	job.building_kind = "recent"
	equal(FleetPanel.job_tooltip(job)[1]["text"], "last started:")


func test_a_puck_tooltip_says_what_the_job_does_when_nothing_builds() -> void:
	var job := Fleet.Job.new()
	job.name = "Nix Build - 0123456789abcdef0123456789abcdef-graph-691.drv"
	job.node = "x86-0"
	job.elapsed_s = 3.0
	job.activity = "copying in: zlib-1.3, openssl-3.0 (+8) · 2 derivations"
	job.activity_kind = "copying"
	equal(FleetPanel.job_tooltip(job).map(func(line: Dictionary) -> String: return line["text"]), ["graph-691 · x86-0 · <1m", "copying in:", "zlib-1.3", "openssl-3.0", "+8 more", "2 derivations"], "activity alone, even from a feed without building")
	job.building_kind = "none"
	job.log_bytes = 2494
	var lines := FleetPanel.job_tooltip(job)
	equal(lines.map(func(line: Dictionary) -> String: return line["text"]), ["graph-691 · x86-0 · <1m", "copying in:", "zlib-1.3", "openssl-3.0", "+8 more", "2 derivations"], "the activity replaces 'no build running'")
	equal(lines[1]["dim"], true, "the heading is dim")
	equal(lines[2]["dim"], false, "an item is not")
	job.building = PackedStringArray(["pybind11-2.13"])
	job.building_kind = "recent"
	equal(FleetPanel.job_tooltip(job).map(func(line: Dictionary) -> String: return line["text"]), ["graph-691 · x86-0 · <1m", "copying in:", "zlib-1.3", "openssl-3.0", "+8 more", "2 derivations", "last started:", "pybind11-2.13"])
	job.building_kind = "live"
	equal(FleetPanel.job_tooltip(job).map(func(line: Dictionary) -> String: return line["text"]), ["graph-691 · x86-0 · <1m", "building now:", "pybind11-2.13"], "a live build hides the activity")


func test_a_tile_tooltip_lists_what_the_host_built() -> void:
	var host := Fleet.Host.new()
	host.name = "x86-0"
	host.state = "allocated"
	host.cpus_alloc = 16
	host.cpus_total = 16
	equal(FleetPanel.host_tooltip(host, 1).map(func(line: Dictionary) -> String: return line["text"]), ["x86-0 · allocated · 16/16 cpus · 1 jobs"], "a feed without the field: the host line only")
	host.building = PackedStringArray(["zlib-1.3", "openssl-3.0"])
	host.building_kind = "recent"
	host.building_more = 1
	var lines := FleetPanel.host_tooltip(host, 0)
	equal(lines.map(func(line: Dictionary) -> String: return line["text"]), ["x86-0 · allocated · 16/16 cpus · 0 jobs", "built last:", "zlib-1.3", "openssl-3.0", "+1 more"])
	equal(lines.map(func(line: Dictionary) -> bool: return line["dim"]), [false, true, false, false, true])
	host.building_kind = "live"
	equal(FleetPanel.host_tooltip(host, 2)[1]["text"], "building now:")
	host.activity = "waiting for its output · 2 remote store sessions"
	equal(FleetPanel.host_tooltip(host, 2)[1]["text"], "building now:", "a live build hides the activity")
	host.building_kind = "recent"
	equal(FleetPanel.host_tooltip(host, 2).map(func(line: Dictionary) -> String: return line["text"]), ["x86-0 · allocated · 16/16 cpus · 2 jobs", "waiting for its output · 2 remote store sessions", "built last:", "zlib-1.3", "openssl-3.0", "+1 more"])
	host.building = PackedStringArray()
	equal(FleetPanel.host_tooltip(host, 2).map(func(line: Dictionary) -> String: return line["text"]), ["x86-0 · allocated · 16/16 cpus · 2 jobs", "waiting for its output · 2 remote store sessions"])
	equal(FleetPanel.size_text(999), "999 B")
	equal(FleetPanel.size_text(4868506), "4.9 MB")


func test_an_activity_line_becomes_a_list_one_item_per_row() -> void:
	var texts := func(lines: Array[Dictionary]) -> Array: return lines.map(func(line: Dictionary) -> String: return line["text"])
	var lines := FleetPanel.activity_lines("copying in: zlib-1.3, openssl-3.0, perl-5.40.0 (+8) · 2 derivations", "copying")
	equal(texts.call(lines), ["copying in:", "zlib-1.3", "openssl-3.0", "perl-5.40.0", "+8 more", "2 derivations"])
	equal(lines.map(func(line: Dictionary) -> bool: return line["dim"]), [true, false, false, false, true, true], "heading, tail and suffix are dim")
	equal(texts.call(FleetPanel.activity_lines("substituting: foo-1.2", "substituting")), ["substituting:", "foo-1.2"], "a single item is still a list")
	equal(texts.call(FleetPanel.activity_lines("copying in", "copying")), ["copying in"], "no items: one row")
	equal(texts.call(FleetPanel.activity_lines("waiting for its output · 2 remote store sessions", "waiting")), ["waiting for its output · 2 remote store sessions"])
	var long := "error: builder for '/nix/store/abc-foo.drv' failed with exit code 1: last 10 log lines: cannot find the thing, really"
	var rows: Array = texts.call(FleetPanel.activity_lines(long, "error"))
	check(rows.size() > 1, "a long error wraps")
	for row in rows:
		check(row.length() <= FleetPanel.WRAP_COLUMNS, "every row fits the wrap width")
	equal(" ".join(rows), long, "wrapping loses nothing")


func test_lists_and_tooltips_are_bounded() -> void:
	var names := PackedStringArray()
	for index in 30:
		names.append("drv-%d" % index)
	var lines := FleetPanel.list_lines("building now:", names, 5)
	equal(lines.size(), FleetPanel.LIST_ROWS + 2, "heading, LIST_ROWS items, the tail")
	equal(lines.back()["text"], "+%d more" % (30 - FleetPanel.LIST_ROWS + 5), "the tail counts the folded rows and the feed's own rest")
	equal(FleetPanel.list_lines("built last:", PackedStringArray(["a"]), 0).size(), 2, "no tail without a rest")
	var tall: Array[Dictionary] = []
	for index in FleetPanel.TOOLTIP_ROWS + 7:
		tall.append({"text": "row %d" % index, "dim": false})
	var kept := FleetPanel.bounded(tall)
	equal(kept.size(), FleetPanel.TOOLTIP_ROWS)
	equal(kept.back(), {"text": "+8 more", "dim": true})
	equal(FleetPanel.bounded(tall.slice(0, 3)).size(), 3, "a short tooltip is untouched")
	var job := Fleet.Job.new()
	job.name = "graph-700"
	job.node = "x86-1"
	job.building = names
	job.building_more = 3
	job.building_kind = "live"
	var tooltip := FleetPanel.job_tooltip(job)
	equal(tooltip.size(), FleetPanel.LIST_ROWS + 3, "the job line, the heading, LIST_ROWS rows, the tail")
	equal(tooltip.back()["text"], "+21 more")


func test_the_band_lays_its_tiles_out_in_rows_and_names_the_host_under_a_point() -> void:
	var fleet := Fleet.parse({"nodes": [{"name": "a1", "arch": "aarch64", "state": "idle"}, {"name": "x1", "arch": "x86_64", "state": "mixed"}, {"name": "x2", "arch": "x86_64", "state": "idle"}]})
	var tiles := FleetPanel.tiles_of(fleet, 1280.0, 600.0)
	var expected := PackedStringArray()
	for group in fleet.groups():
		for host in group["hosts"]:
			expected.append(host.name)
	equal(PackedStringArray(tiles.map(func(tile: Dictionary) -> String: return tile["host"].name)), expected, "row by row, the band's own order")
	var first: Rect2 = tiles[0]["rect"]
	equal(first.position, Vector2(FleetPanel.MARGIN.x + FleetPanel.ROW_LABEL, 600.0 + FleetPanel.MARGIN.y + FleetPanel.HEADER))
	equal(first.size.y, FleetPanel.TILE.y)
	equal(tiles[2]["rect"].position.y, tiles[1]["rect"].position.y, "the same row")
	check(tiles[2]["rect"].position.x > tiles[1]["rect"].end.x, "tiles follow each other across the row with a gap")
	equal(tiles[1]["rect"].position.y, first.position.y + FleetPanel.ROW_HEIGHT, "the next architecture on the next row")
	equal(FleetPanel.host_in(tiles, first.get_center()), tiles[0]["host"].name)
	equal(FleetPanel.host_in(tiles, tiles[2]["rect"].get_center()), tiles[2]["host"].name)
	equal(FleetPanel.host_in(tiles, Vector2(2.0, 2.0)), "")


func test_a_stale_feed_reads_calm_and_dims_while_a_feed_error_stays_red() -> void:
	var panel := FleetPanel.new(5.0)
	var now := Time.get_unix_time_from_system()
	panel.show_fleet(Fleet.parse({"nodes": [{"name": "x86-1", "arch": "x86_64", "state": "idle"}], "stale": true, "stale_s": 73.0, "last_error": "fleet poll timed out after 90s"}))
	var line := panel.status_line(now)
	equal(line["text"], "fleet stale 73s")
	check(line["color"] == FleetPanel.CALM and line["color"] != FleetPanel.STALE, "calm, not red")
	equal(panel.fleet().hosts.size(), 1, "the last known host is still drawn")
	panel.show_fleet(Fleet.parse({"nodes": [], "error": "kubectl exit 1: boom"}))
	line = panel.status_line(now)
	check(line["text"].begins_with("feed error: kubectl exit 1") and line["color"] == FleetPanel.STALE, "a feed with nothing to show is still red")
	panel.show_fleet(Fleet.parse({"nodes": [{"name": "x86-1", "arch": "x86_64", "state": "idle"}]}))
	check(panel.status_line(now)["text"].begins_with("polled "), "live again")
	panel.free()


func many_hosts(count: int, prefix: String, arch: String) -> Array:
	var nodes := []
	for index in count:
		nodes.append({"name": "%s-%d" % [prefix, index], "arch": arch, "state": "idle"})
	return nodes


func test_a_big_fleet_wraps_its_tiles_onto_more_rows_so_every_name_reads() -> void:
	equal(FleetPanel.columns_for(1920.0, 10), 10, "ten fit one row")
	var most := floori((1920.0 + FleetPanel.GAP) / (FleetPanel.TILE_MIN_WIDTH + FleetPanel.GAP))
	equal(FleetPanel.columns_for(1920.0, most), most, "as many as keep the narrowest tile")
	equal(FleetPanel.rows_for(1920.0, 64), 2, "sixty-four take two rows at 1920")
	equal(FleetPanel.columns_for(1920.0, 64), 32, "spread evenly over them")
	equal(FleetPanel.rows_for(1200.0, 64), 3)
	equal(FleetPanel.rows_for(1200.0, 128), FleetPanel.MAX_ROWS, "128 hosts: the rows stop at the cap")
	var narrow := FleetPanel.columns_for(1200.0, 128)
	equal(narrow, 43, "and the tiles narrow to fit")
	check(FleetPanel.tile_width(1200.0, narrow) < FleetPanel.TILE_MIN_WIDTH and FleetPanel.tile_width(1200.0, narrow) >= FleetPanel.TILE_FLOOR, "nameless tiles above the floor")
	equal(FleetPanel.rows_for(1200.0, 400), 9, "past what the floor holds in three rows (48 a row), more rows")
	equal(FleetPanel.columns_for(100.0, 0), 0)
	var fleet := Fleet.parse({"nodes": many_hosts(64, "x86", "x86_64") + many_hosts(1, "arm", "aarch64")})
	equal(FleetPanel.rows_of(fleet, 1280.0), 1 + FleetPanel.rows_for(1280.0 - FleetPanel.MARGIN.x - FleetPanel.ROW_LABEL - FleetPanel.MARGIN.x, 64))
	var tiles := FleetPanel.tiles_of(fleet, 1280.0, 600.0)
	equal(tiles.size(), 65)
	var first: Rect2 = tiles[1]["rect"]
	var columns := FleetPanel.columns_for(1280.0 - FleetPanel.MARGIN.x - FleetPanel.ROW_LABEL - FleetPanel.MARGIN.x, 64)
	equal(tiles[1 + columns]["rect"].position.y, first.position.y + FleetPanel.ROW_HEIGHT, "the next row of the same architecture")
	equal(tiles[1 + columns]["rect"].position.x, first.position.x, "back at the left")
	for tile in tiles:
		check(tile["rect"].end.x <= 1280.0 - FleetPanel.MARGIN.x + 0.01, "%s stays inside the window" % tile["host"].name)
		check(tile["rect"].size.x >= FleetPanel.TILE_MIN_WIDTH - 0.01, "%s keeps a readable tile" % tile["host"].name)
	var x86_rows := FleetPanel.rows_for(1280.0 - FleetPanel.MARGIN.x - FleetPanel.ROW_LABEL - FleetPanel.MARGIN.x, 64)
	check(x86_rows >= 2)
	equal(tiles[0]["host"].name, "arm-0", "the arm row first")
	equal(tiles[1]["rect"].position.y, tiles[0]["rect"].position.y + FleetPanel.ROW_HEIGHT, "x86 on the next row")
	var panel := FleetPanel.new(5.0)
	panel.show_fleet(fleet)
	panel.details = true
	near(panel.height(), FleetPanel.height_for(FleetPanel.rows_of(fleet, 1152.0)), 1e-4, "the band grows by the wrapped rows")


func test_a_host_tooltip_names_its_rings_arcs_with_swatches() -> void:
	var fleet := Fleet.parse({"nodes": [{"name": "a", "arch": "x86_64", "state": "mixed", "cpus_alloc": 8, "cpus_total": 16}],
		"jobs": [{"id": "1", "state": "running", "node": "a", "building": ["zlib-1.3"], "building_kind": "live"}]})
	var host := fleet.hosts[0]
	var lines := FleetPanel.host_tooltip(host, 1, FleetMoons.activity_shares(host, fleet.jobs_on(host)))
	equal(lines[1]["text"], "building 50%")
	equal(lines[1]["color"], FleetMoons.ACTIVITY_COLORS["building"])
	equal(lines[2]["text"], "idle 50%")
	equal(lines[2]["color"], FleetMoons.ACTIVITY_COLORS["idle"])
	check(FleetPanel.swatch_width(lines) > 0.0)
	equal(FleetPanel.swatch_width(FleetPanel.host_tooltip(host, 1)), 0.0, "no shares, no swatches")
	var legend := FleetPanel.legend()
	equal(legend.size(), FleetMoons.ACTIVITY_ORDER.size() - 1, "down and failed share a swatch")
	equal(legend[0]["word"], "building")


func test_a_tile_twins_its_moon_ring_for_ring() -> void:
	var fleet := Fleet.parse({"nodes": [
		{"name": "x86-0", "arch": "x86_64", "state": "mixed", "cpus_alloc": 8, "cpus_total": 16},
		{"name": "x86-1", "arch": "x86_64", "state": "down", "cpus_total": 16},
		{"name": "arm-0", "arch": "aarch64", "state": "drain", "cpus_alloc": 4, "cpus_total": 8}],
		"jobs": [{"id": "1", "state": "running", "node": "x86-0", "building": ["zlib-1.3"], "building_kind": "live"},
			{"id": "2", "state": "running", "node": "x86-0", "activity": "copying in: a", "activity_kind": "copying"},
			{"id": "3", "state": "running", "node": "arm-0", "activity": "fetching: b", "activity_kind": "fetching"}]})
	var moons := FleetMoons.new()
	moons.observe(fleet, 100.0)
	moons.update(0.5)
	moons.moons["x86-0"].flash = 0.4
	moons.moons["x86-0"].landed = 5
	var panel := FleetPanel.new(5.0)
	panel.show_fleet(fleet)
	panel.moons = moons
	var states := func(arcs: Array[Dictionary]) -> Array: return arcs.map(func(arc: Dictionary) -> String: return arc["state"])
	for host in fleet.hosts:
		var moon: FleetMoons.Moon = moons.moons[host.name]
		check(panel.moon_of(host) == moon, "%s: the tile reads its own moon" % host.name)
		var facts := FleetPanel.tile_facts(host, fleet.jobs_on(host), panel.moon_of(host))
		equal(facts["shares"], moon.shares, "%s: the tile's shares are the moon's" % host.name)
		var arcs := FleetPanel.ring_arcs(facts["shares"])
		equal(states.call(arcs), states.call(RingLabels.arcs_of(moon.shares, host.cpus_total)), "%s: the same arcs as the moon's ring labels" % host.name)
		var row := FleetMoons.packed_of(moon)
		var total := 0
		for index in FleetMoons.ACTIVITY_ORDER.size():
			total += row[index]
		var cumulative := 0
		for arc in arcs:
			near(arc["from"], float(cumulative) / total, 1e-6, "%s: %s starts where the shader's bytes put it" % [host.name, arc["state"]])
			cumulative += row[FleetMoons.ACTIVITY_ORDER.find(arc["state"])]
			near(arc["to"], float(cumulative) / total, 1e-6, "%s: %s ends where the shader's bytes put it" % [host.name, arc["state"]])
			equal(arc["color"], FleetMoons.ACTIVITY_COLORS[arc["state"]], "in the ring's colour")
		equal(cumulative, total, "%s: the arcs cover the ring" % host.name)
		equal(panel.tile_color(host), moons.color_of(moon), "%s: the tile is in the moon's pool colour" % host.name)
		equal([facts["lit"], facts["flash"], facts["landed"], facts["phase"], facts["dark"], facts["cracked"]],
			[moon.lit, moon.flash, moon.landed, moon.phase, moon.dark, moon.cracked], "%s: light, burst, landed count, phase, dark and cracked are the moon's" % host.name)
	equal(states.call(FleetPanel.ring_arcs(moons.moons["x86-0"].shares)), ["building", "copying", "idle"], "building, copying in, idle: clockwise from the top")
	equal(FleetPanel.ring_arcs(moons.moons["x86-1"].shares), [{"state": "down", "from": 0.0, "to": 1.0, "color": FleetMoons.ACTIVITY_COLORS["down"]}], "a down host is one red arc")
	equal(states.call(FleetPanel.ring_arcs(moons.moons["arm-0"].shares)), ["fetching", "drain"], "a drained host's rest is draining")
	equal(FleetPanel.ring_arcs(PackedFloat32Array()), [{"state": "idle", "from": 0.0, "to": 1.0, "color": FleetMoons.ACTIVITY_COLORS["idle"]}], "no shares: one idle ring, as the shader draws")
	equal(FleetPanel.tile_facts(fleet.hosts[0], [])["landed"], 0, "without a moon: nothing landed yet")
	panel.moons = null
	for host in fleet.hosts:
		equal(FleetPanel.tile_facts(host, fleet.jobs_on(host))["shares"], moons.moons[host.name].shares, "%s: without a moon the tile derives the moon's shares" % host.name)
	var arm: Fleet.Host = fleet.hosts.filter(func(host: Fleet.Host) -> bool: return host.name == "arm-0")[0]
	equal(panel.tile_color(arm), FleetMoons.POOL_COLORS["arm"], "without a moon the pool's own colour")
	equal(FleetPanel.tile_facts(arm, [])["dark"], true, "a drained host is dark")
	panel.free()


func test_the_tiles_palette_is_the_ring_shaders() -> void:
	var source := FileAccess.get_file_as_string("res://src/shaders/activity.gdshader")
	var colors := RegEx.create_from_string("vec3\\(([0-9.]+), ([0-9.]+), ([0-9.]+)\\),?\\s*// (\\w+)")
	var shader := {}
	for found in colors.search_all(source):
		shader[found.get_string(4)] = Color(float(found.get_string(1)), float(found.get_string(2)), float(found.get_string(3)))
	equal(PackedStringArray(shader.keys()), PackedStringArray(FleetMoons.ACTIVITY_ORDER), "the shader's colours come in the ring's order")
	for state in FleetMoons.ACTIVITY_ORDER:
		var ring: Color = FleetMoons.ACTIVITY_COLORS[state]
		var shown: Color = shader[state]
		check(absf(shown.r - ring.r) < 0.002 and absf(shown.g - ring.g) < 0.002 and absf(shown.b - ring.b) < 0.002, "%s: the shader's colour is the palette's" % state)
		var shares := PackedFloat32Array()
		shares.resize(FleetMoons.ACTIVITY_ORDER.size())
		shares.fill(0.0)
		shares[FleetMoons.ACTIVITY_ORDER.find(state)] = 1.0
		equal(FleetPanel.ring_arcs(shares)[0]["color"], ring, "%s: the tile's arc is the ring's colour" % state)
	for entry in FleetPanel.legend():
		equal(entry["color"], FleetMoons.ACTIVITY_COLORS[entry["state"]], "the legend's swatch is the ring's colour")
	var seam := RegEx.create_from_string("SEAM_PIXELS = ([0-9.]+)").search(source)
	check(seam != null, "the shader names its seam width")
	if seam:
		near(FleetPanel.SEAM_PIXELS, float(seam.get_string(1)), 1e-6, "the tile's seam is the shader's")
	near(FleetPanel.SEAM_FLOOR, 0.35, 1e-6, "and keeps the shader's share of the colour in it")


func test_the_legend_and_the_strips_bar_run_in_the_rings_order() -> void:
	var legend := FleetPanel.legend()
	var expected := PackedStringArray()
	for state in FleetMoons.ACTIVITY_ORDER:
		if state != "failed":
			expected.append(state)
	equal(PackedStringArray(legend.map(func(entry: Dictionary) -> String: return entry["state"])), expected, "the legend in the ring's order, down and failed on one swatch")
	var fleet := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64", "state": "allocated", "cpus_alloc": 16, "cpus_total": 16}, {"name": "arm-0", "arch": "aarch64", "state": "idle", "cpus_total": 8}],
		"jobs": [{"id": "1", "state": "running", "node": "x86-0", "building": ["zlib-1.3"], "building_kind": "live"}]})
	var shares := FleetPanel.fleet_shares(fleet)
	near(shares[FleetMoons.ACTIVITY_ORDER.find("building")], 16.0 / 24.0, 1e-6, "the fleet's ring weighs the hosts by their CPUs")
	near(shares[FleetMoons.ACTIVITY_ORDER.find("idle")], 8.0 / 24.0, 1e-6)
	var bar := FleetPanel.ring_arcs(shares)
	equal(bar.map(func(arc: Dictionary) -> String: return arc["state"]), ["building", "idle"], "the bar runs left to right as the ring runs clockwise")
	near(bar[0]["to"], 170.0 / 255.0, 1e-6, "quantised to the shader's bytes")
	equal(FleetPanel.fleet_shares(Fleet.new()), PackedFloat32Array(), "no hosts, no ring")
	var moons := FleetMoons.new()
	moons.observe(fleet, 100.0)
	equal(FleetPanel.fleet_shares(fleet, moons), shares, "the moons' shares sum to the same ring")
	equal(FleetPanel.pool_badges(fleet, moons).map(func(badge: Dictionary) -> Array: return [badge["pool"], badge["count"], badge["color"]]),
		[["arm", 1, moons.color_of(moons.moons["arm-0"])], ["x86", 1, moons.color_of(moons.moons["x86-0"])]], "a badge per pool in the moons' colours")


func test_the_discs_terminator_follows_the_moons_phase() -> void:
	equal(FleetPanel.terminator_polygon(0.0, 8.0).size(), 0, "dark: nothing lit")
	var half := FleetPanel.terminator_polygon(0.5, 8.0)
	check(half.size() >= 3, "half: a polygon")
	for point in half:
		check(point.x >= -1e-3, "half: the right half is lit, %s" % point)
	var leftmost := 0.0
	for point in FleetPanel.terminator_polygon(1.0, 8.0):
		leftmost = minf(leftmost, point.x)
	near(leftmost, -8.0, 1e-3, "full: the whole disc")
	near(FleetPanel.tile_radius(Rect2(0, 0, FleetPanel.TILE.x, FleetPanel.TILE.y)), FleetPanel.TILE.y * 0.5 - 1.0, 1e-6, "the ring fills the tile's height")
	near(FleetPanel.tile_radius(Rect2(0, 0, FleetPanel.TILE_FLOOR, FleetPanel.TILE.y)), FleetPanel.TILE_FLOOR * 0.5 - 1.0, 1e-6, "a narrow tile shrinks its ring")


func test_a_tiles_click_and_hover_are_the_moons() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.systems.append(StarSystem.new(0))
	main.system.fleet_moons = FleetMoons.new()
	var fleet := Fleet.parse({"nodes": [{"name": "x86-1", "arch": "x86_64", "state": "mixed", "cpus_alloc": 4, "cpus_total": 8}],
		"jobs": [{"id": "1", "state": "running", "node": "x86-1", "evaluations": [{"id": "e1", "name": "graph-1"}]}]})
	main.fleet_moons.observe(fleet, 100.0)
	main.moon_overlay = MoonOverlay.new()
	var panel := FleetPanel.new(5.0)
	panel.show_fleet(fleet)
	main._wire_fleet_panel(panel)
	panel.moons = main.fleet_moons
	check(main.fleet_panel == panel and main.moon_overlay.band == panel, "the band is the owner's and the overlay keeps off it")
	check(panel.host_selected.is_connected(main._on_host_selected), "a tile's click goes to the moons' handler")
	panel.host_selected.emit("x86-1")
	check(main.focus.is_on("moon", "x86-1"), "a tile's click follows the moon")
	equal([main.selected_host, main.fleet_moons.selected], ["x86-1", "x86-1"], "and selects the host, as a click on the moon does")
	equal(panel.focused(), [], "the selected tile wears the marker; its ring carries its labels while hovered")
	main._on_host_selected("x86-1")
	check(not main.focus.active() and main.selected_host == "" and main.fleet_moons.selected == "", "the moon's click on the same host clears it, as a second click on the tile does")
	panel.host_selected.emit("x86-1")
	panel.host_selected.emit("x86-1")
	check(not main.focus.active() and main.selected_host == "", "two clicks on the tile: selected, then cleared")
	panel._hover = "x86-1"
	equal(main._hovered_moon(), "x86-1", "a hovered tile is the hovered moon")
	equal(panel.focused(), ["x86-1"], "and its ring carries its labels")
	main.fleet_moons.hovered = main._hovered_moon()
	equal(main._focused_moons(), ["x86-1"], "the moon's ring carries its labels")
	main.build_links.observe(fleet, {"e1": true}, 100.0)
	main._link_hover_tick = 1
	main._track_link_hover()
	check(main.build_links.lit_nodes.has("x86-1"), "its activity links light")
	main.moon_overlay.hover = {"kind": "moon", "id": "x86-2"}
	equal(main._hovered_moon(), "x86-2", "the view's own hover comes first")
	panel._hover = ""
	main.moon_overlay.hover = {}
	equal(main._hovered_moon(), "", "nothing hovered")
	main.moon_overlay.free()
	panel.free()
	main.free()

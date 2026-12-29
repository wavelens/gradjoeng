# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [
		{"name": "arm-0", "arch": "aarch64", "state": "allocated"},
		{"name": "arm-1", "arch": "aarch64", "state": "idle"},
		{"name": "arm-2", "arch": "aarch64", "state": "draining"},
		{"name": "x86-0", "arch": "x86_64", "state": "mixed"},
		{"name": "x86-1", "arch": "x86_64", "state": "down"},
	]})


func labels(rows: Array[Dictionary]) -> Array:
	return rows.map(func(entry: Dictionary) -> String: return entry["label"])


func value(rows: Array[Dictionary], label: String) -> String:
	for entry in rows:
		if entry["label"] == label:
			return Header.join(entry["segments"])
	return ""


func test_title_is_the_instance_name_alone() -> void:
	equal(Header.TITLE, "Gradjöng")
	equal(Header.title_line(), [{"text": "Gradjöng", "tone": "title"}])
	equal(Header.title_line("proj-a"), [{"text": "proj-a", "tone": "title"}], "a system's title is the project its feed names")
	check(Header.KEYS_HINT.contains(", . systems"), "the keys name the systems' pair")


func test_ops_row_carries_the_control_badges() -> void:
	equal(Header.ops_segments({}), [], "no control server: no ops row")
	var parts := Header.ops_segments({"armed_for": 42.7, "hold": true, "alerts": 2})
	equal(Header.join(parts), "ARMED 42s · HOLD · ALERT ×2")
	equal(parts.map(func(part: Dictionary) -> String: return part["tone"]), ["bad", "bad", "bad"])
	equal(Header.ops_segments({"armed_for": 0.0, "hold": false}), [], "nothing on: no row")
	equal(Header.join(Header.ops_segments({"hold": true})), "HOLD", "no leading separator on the first segment")


func test_pool_counts_per_pool() -> void:
	var pools := Header.pool_counts(fleet())
	equal(pools.keys(), ["arm", "x86"])
	equal(pools["arm"], {"up": 3, "busy": 1, "idle": 1, "drained": 1, "down": 0})
	equal(pools["x86"], {"up": 1, "busy": 1, "idle": 0, "drained": 0, "down": 1})
	equal(Header.pool_text("arm", pools["arm"]), "arm 3 up · 1 busy · 1 idle · 1 drained")
	equal(Header.count_text(pools["x86"]), "1 up · 1 busy · 0 idle · 1 down")


func test_evaluation_rows_count_the_newest_active_evaluation() -> void:
	var world := World.new()
	equal(labels(Header.evaluation_rows(world)), ["evals"])
	equal(value(Header.evaluation_rows(world), "evals"), "none in flight")
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(1.0)
	world.apply(Effects.EvaluationChanged.new("e2", "building"))
	for i in 3:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e2", "building"))
	world.apply(Effects.BuildChanged.new("b9", "e2", "queued"))
	world.apply(Effects.BuildChanged.new("b8", "e2", "failed"))
	world.apply(Effects.BuildChanged.new("b7", "e2", "dependency_failed"))
	var rows := Header.evaluation_rows(world)
	equal(labels(rows), ["evals", "builds"])
	equal(value(rows, "evals"), "2 in flight")
	equal(value(rows, "builds"), "3 building · 1 queued · 2 failed")
	equal(rows[1]["segments"].back()["tone"], "bad")
	world.apply(Effects.EvaluationChanged.new("e2", "completed"))
	world.apply(Effects.EvaluationChanged.new("e1", "failed"))
	equal(value(Header.evaluation_rows(world), "evals"), "none in flight")


func test_rows_make_a_compact_box_of_label_and_value() -> void:
	var transmission := Transmission.new()
	var rows := Header.rows("10:15:00 PM", fleet(), World.new(), transmission, {})
	equal(labels(rows), ["arm", "x86", "feed", "evals", "link", "clock"], "no ops row without a control server")
	equal(value(rows, "feed"), "live", "the feed row says the feed's state")
	equal(value(rows, "arm"), "3 up · 1 busy · 1 drained", "the tiles show busy against idle, the text the rest")
	equal(value(rows, "x86"), "1 up · 1 busy · 1 down")
	equal(value(rows, "link"), "LINK OK")
	equal(value(rows, "clock"), "10:15:00 PM")
	equal(Header.status_line(rows), "arm 3 up · 1 busy · 1 drained   x86 1 up · 1 busy · 1 down   feed live   evals none in flight   link LINK OK   clock 10:15:00 PM")
	var full := Header.rows("t", Fleet.new(), World.new(), transmission, {"armed_for": 12.0, "mq_depth": 4, "main_tip": "abcdef0123", "disk_worst": "x86-3", "disk_pct": 81})
	equal(labels(full), ["ops", "fleet", "feed", "evals", "mq", "disk", "link", "clock"])
	equal(value(full, "ops"), "ARMED 12s")
	equal(value(full, "fleet"), "waiting for feed")
	equal(value(full, "mq"), "4 deep · main abcdef0")
	equal(value(full, "disk"), "worst x86-3 81%")
	equal(full[5]["segments"][0]["tone"], "warn", "a disk past 75% is amber")
	for entry in full:
		check(Header.join(entry["segments"]).length() <= 40, "every value stays short: " + Header.join(entry["segments"]))
		check(entry["label"].length() <= 6, "every label stays short")
	transmission.reconnecting = 7.9
	equal([Header.link_text(transmission)["text"], Header.link_text(transmission)["tone"]], ["RECONNECTING 7s", "bad"])
	transmission.reconnecting = 0.0
	transmission.connected = false
	equal(Header.link_text(transmission)["text"], "NO SIGNAL")
	transmission.connected = true
	transmission.glitch = 0.9
	equal([Header.link_text(transmission)["text"], Header.link_text(transmission)["tone"]], ["LINK BUSY", "warn"])


func test_rows_carry_glyphs_before_their_text() -> void:
	var transmission := Transmission.new()
	var rows := Header.rows("t", fleet(), World.new(), transmission, {"disk_worst": "x86-3", "disk_pct": 81})
	var arm: Dictionary = rows[0]["segments"][0]["glyph"]
	equal(arm["kind"], "tiles", "a pool row shows one tile per host")
	equal(arm["items"].size(), 3)
	var x86: Dictionary = rows[1]["segments"][0]["glyph"]
	equal(x86["items"].size(), 2)
	check("down" in x86["items"], "a down host is a tile too")
	for entry in rows:
		if entry["label"] == "link":
			equal(entry["segments"][0]["glyph"], {"kind": "dot", "tone": "good"}, "the link is a dot in its tone")
		if entry["label"] == "disk":
			equal(entry["segments"][0]["glyph"]["kind"], "bar")
			near(entry["segments"][0]["glyph"]["parts"][0]["share"], 0.81, 1e-6, "the bar is the disk's fill")
	equal(Header.segment("plain")["glyph"] if Header.segment("plain").has("glyph") else null, null, "no glyph, no key")
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e2", "building"))
	for i in 3:
		world.apply(Effects.BuildChanged.new("b%d" % i, "e2", "building"))
	world.apply(Effects.BuildChanged.new("b9", "e2", "queued"))
	var built := Header.evaluation_rows(world)
	equal(built[0]["segments"][0]["glyph"], {"kind": "pips", "items": ["building"]}, "a pip per evaluation in flight")
	var bar: Dictionary = built[1]["segments"][0]["glyph"]
	equal(bar["kind"], "bar")
	near(bar["parts"][0]["share"], 0.75, 1e-6, "three of four builds building")
	near(bar["parts"][1]["share"], 0.25, 1e-6, "one queued")
	equal(GlyphSegment.measure({"kind": "tiles", "items": ["idle", "mixed", "down"]}), Vector2(3 * 9.0 - 2.0 + 6.0, 7.0))
	equal(GlyphSegment.measure({"kind": "dot", "tone": "good"}), Vector2(13.0, 7.0))
	equal(GlyphSegment.measure({}), Vector2.ZERO)
	equal(GlyphSegment.color_of("idle"), Palette.fleet("idle"))
	equal(GlyphSegment.color_of("building"), Palette.state("building"))
	equal(GlyphSegment.color_of("bad"), Header.TONES["bad"])


func test_legend_explains_the_moons_and_the_keys() -> void:
	var world := World.new()
	check(Header.legend(world).begins_with("moon = "), "every build has its dot: the legend starts with the moons")
	check(Header.legend(world).contains("moon"), "the moons are explained")
	check(Header.legend(world).ends_with(Header.KEYS_HINT) and Header.KEYS_HINT.contains("c controls") and not Header.KEYS_HINT.contains("events"), "the keys are listed, the controls panel among them and no key without a panel")


func test_the_legend_says_so_in_the_tree_view_and_the_keys_name_tree_and_the_band() -> void:
	var world := World.new()
	check(Header.legend(world, true).begins_with(Header.FLAT_LEGEND), "the tree view is named first")
	check(not Header.legend(world).contains(Header.FLAT_LEGEND), "not otherwise")
	check(Header.KEYS_HINT.contains("f tree") and Header.KEYS_HINT.contains("b fleet"), "f is the tree view, b the fleet band")


func test_a_feed_that_answered_with_no_nodes_says_so_instead_of_waiting() -> void:
	equal(Header.empty_fleet_text(null), "waiting for feed")
	equal(Header.empty_fleet_text(Fleet.new()), "waiting for feed", "nothing answered yet")
	var empty := Fleet.parse({"polled_at": "2026-01-01T12:00:00Z", "nodes": []})
	equal(Header.empty_fleet_text(empty), "no nodes in the fleet")
	var received := Fleet.parse({"nodes": []})
	received.received = 5.0
	equal(Header.empty_fleet_text(received), "no nodes in the fleet", "an answer without a time counts too")
	var scaled := Fleet.parse({"polled_at": "2026-01-01T12:00:00Z", "nodes": [], "autoscale": {"slurm": {"known": true, "stale": false, "age_s": 3, "error": "", "entries": {"x86": {"target": 0, "replicas": 0}, "arm": {"target": 0, "replicas": 0}}}}})
	equal(Header.empty_fleet_text(scaled), "no nodes in the fleet (pools scaled to 0)")
	var scaling := Fleet.parse({"polled_at": "2026-01-01T12:00:00Z", "nodes": [], "autoscale": {"slurm": {"known": true, "stale": false, "age_s": 3, "error": "", "entries": {"x86": {"target": 2, "replicas": 0}}}}})
	equal(Header.empty_fleet_text(scaling), "no nodes in the fleet", "a target above 0: nodes are on their way")
	var rows := Header.rows("t", empty, World.new(), Transmission.new(), {})
	equal(value(rows, "fleet"), "no nodes in the fleet")
	equal(empty.summary(), "no nodes in the fleet", "the band's line agrees")
	equal(Fleet.parse({"nodes": [], "jobs": [{"id": "1", "state": "PENDING"}, {"id": "2", "state": "PENDING"}]}).summary(), "no nodes in the fleet · 2 pending")


func test_a_stale_feed_gets_a_calm_feed_row() -> void:
	var fleet_ := Fleet.parse({"nodes": [{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle"}], "stale": true, "stale_s": 73.0})
	var rows := Header.rows("t", fleet_, World.new(), Transmission.new(), {})
	equal(labels(rows), ["x86", "feed", "evals", "link", "clock"])
	equal(value(rows, "feed"), "fleet stale 73s", "a live feed's row carries its own staleness")
	equal(rows[1]["segments"][0]["tone"], "warn", "calm amber, not an error")


func test_a_paused_console_says_so_on_the_link_row() -> void:
	var transmission := Transmission.new()
	transmission.paused = true
	equal([Header.link_text(transmission)["text"], Header.link_text(transmission)["tone"]], ["PAUSED · space resumes", "warn"])
	transmission.paused = false
	check(Header.link_text(transmission)["text"] != "PAUSED · space resumes", "and not once resumed")

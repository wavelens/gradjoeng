# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func event(at: String, name: String = "graph.requeued") -> Dictionary:
	return {"event": name, "at": at, "content": {}}


func names(events: Array) -> Array:
	return events.map(func(e): return e["event"])


func test_parse_timestamp_handles_nanoseconds_and_zulu() -> void:
	var earlier := Timestamps.parse("2026-09-26T23:22:44.842033933Z")
	var later := Timestamps.parse("2026-09-26T23:22:45.342033933Z")
	near(later - earlier, 0.5)


func test_decode_skips_malformed_lines() -> void:
	equal(EventDecoder.decode("not json"), null)
	equal(EventDecoder.decode("[1, 2]"), null)
	equal(EventDecoder.decode('{"event": "ok"}'), {"event": "ok"})


func test_replay_waits_scaled_and_capped_gaps() -> void:
	var replay := ReplayClock.new([
		event("2026-01-01T00:00:00Z", "a"),
		event("2026-01-01T00:00:02Z", "b"),
		event("2026-01-01T00:01:00Z", "c"),
		{"event": "d", "content": {}},
	], 2.0, 5.0)
	equal(names(replay.advance(0.0)), ["a"])
	equal(names(replay.advance(0.9)), [])
	equal(names(replay.advance(0.2)), ["b"])
	equal(names(replay.advance(4.8)), [])
	equal(names(replay.advance(0.2)), ["c", "d"])
	check(replay.finished, "replay finished")


func test_replay_speed_changes_apply_to_following_gaps() -> void:
	var replay := ReplayClock.new([event("2026-01-01T00:00:00Z", "a"), event("2026-01-01T00:00:01Z", "b"), event("2026-01-01T00:00:02Z", "c")], 1.0)
	replay.advance(0.0)
	replay.speed = 4.0
	equal(names(replay.advance(1.0)), ["b"])
	equal(names(replay.advance(0.25)), ["c"])


func test_replay_speed_steps_walk_and_clamp() -> void:
	var replay := ReplayClock.new([], 1.0)
	replay.shift_speed(1)
	equal(replay.speed, 2.0)
	for i in 20:
		replay.shift_speed(-1)
	equal(replay.speed, 0.25)


func test_events_url_maps_base_url_to_websocket_endpoint() -> void:
	check(Endpoints.events_url("https://gradient.example").begins_with("wss://gradient.example/api/v1/metrics/events?events=proto.*,evaluation.*,"), Endpoints.events_url("https://gradient.example"))
	check(Endpoints.events_url("http://127.0.0.1:3000/").begins_with("ws://127.0.0.1:3000/api/v1/metrics/events?events="), Endpoints.events_url("http://127.0.0.1:3000/"))


func test_bearer_header_only_with_token() -> void:
	equal(Endpoints.bearer("secret"), PackedStringArray(["Authorization: Bearer secret"]))
	equal(Endpoints.bearer(""), PackedStringArray())


func test_permission_error_message_for_403_401_426_and_fallback() -> void:
	var refused := JSON.stringify({"code": "superuser_required", "missing_permissions": ["readSuperuser"]})
	var message := GradientTokenPermissionCheck.api_key_permission_error_message(403, refused)
	check(message.contains("readSuperuser permission") and message.contains("superuser"), message)
	var forbidden_body_with_non_superuser_error_code := JSON.stringify({"code": "forbidden", "message": "key is pinned to a project"})
	message = GradientTokenPermissionCheck.api_key_permission_error_message(403, forbidden_body_with_non_superuser_error_code)
	check(message.contains("key is pinned to a project") and not message.contains("readSuperuser"), message)
	check(GradientTokenPermissionCheck.api_key_permission_error_message(403, "garbage").contains("garbage"))
	check(GradientTokenPermissionCheck.api_key_permission_error_message(401, "").contains("--token"))
	equal(GradientTokenPermissionCheck.api_key_permission_error_message(426, ""), "")


func test_long_server_errors_are_cut() -> void:
	var message := GradientTokenPermissionCheck.api_key_permission_error_message(403, "x".repeat(5000))
	check(message.length() < 300, "%d characters" % message.length())


func test_answers_without_a_message_are_null() -> void:
	equal(ApiSource.message('{"error": false, "message": [1]}'), [1.0])
	equal(ApiSource.message("garbage"), null)
	equal(ApiSource.message("[1]"), null)


func test_board_workers_become_the_connected_workers() -> void:
	var effects := MetricsPoll.workers_connected([
		{"id": "w1", "cpu_usage_pct": 42.5},
		{"id": null, "cpu_usage_pct": 10.0},
		{"id": "w2", "cpu_usage_pct": null},
	])
	equal(effects[0].cpu_loads, {"w1": 42.5, "w2": null})
	equal(MetricsPoll.workers_connected([])[0].cpu_loads, {})
	equal(MetricsPoll.workers_connected(null), [])


func test_board_workers_say_what_each_worker_offers() -> void:
	var effects := MetricsPoll.workers_connected([
		{"id": "w1", "cpu_usage_pct": 42.5, "architectures": ["x86_64-linux", "i686-linux", 3.0, ""], "assigned_jobs": 3.0, "max_concurrent_builds": 16.0},
		{"id": "w2", "cpu_usage_pct": null, "architectures": [], "max_concurrent_builds": 4.0},
		{"id": "w3", "cpu_usage_pct": 1.0},
	])
	equal(effects[0].offers, {"w1": {"systems": PackedStringArray(["x86_64-linux", "i686-linux"]), "assigned": 3, "slots": 16}, "w2": {"slots": 4}})
	var world := World.new()
	world.apply(effects[0])
	equal([Array(world.workers["w1"].systems), world.workers["w1"].assigned, world.workers["w1"].slots], [["x86_64-linux", "i686-linux"], 3, 16])
	equal([Array(world.workers["w2"].systems), world.workers["w2"].assigned, world.workers["w2"].slots], [[], -1, 4])
	equal([Array(world.workers["w3"].systems), world.workers["w3"].assigned, world.workers["w3"].slots], [[], -1, -1])
	world.apply(Effects.WorkersConnected.new({"w1": 10.0}))
	equal([Array(world.workers["w1"].systems), world.workers["w1"].slots], [["x86_64-linux", "i686-linux"], 16], "a list without the offer keeps what was known")


func test_worker_network_is_upload_plus_download() -> void:
	var effects := MetricsPoll.worker_networks({"workers": [
		{"worker_id": "w1", "upload_speed_mbps": 80.5, "download_speed_mbps": 8.0, "disk_speed_mbps": 3.0},
		{"worker_id": null, "upload_speed_mbps": 1.0},
		{"worker_id": "w2", "upload_speed_mbps": null, "download_speed_mbps": null},
		{"worker_id": "w3", "download_speed_mbps": 2.0},
	]})
	equal(effects.map(func(effect): return [effect.worker_id, effect.mbps]), [["w1", 88.5], ["w2", null], ["w3", 2.0]])
	equal(MetricsPoll.worker_networks("garbage"), [])

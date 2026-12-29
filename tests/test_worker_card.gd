# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const DISPATCHER := "0123456789abcdef"
const EXEC := "fedcba9876543210"
const PLAIN := "aaaa1111bbbb2222"


func fleet() -> Fleet:
	return Fleet.parse({"nodes": [
		{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "mixed", "cpus_alloc": 2, "cpus_total": 16, "jobs": ["15"]},
		{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle"},
		{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "drain"}],
		"topology": {"dispatchers": {"x86": {"worker": "^dispatcher-x"}}, "exec_hosts": {"host-a": {"worker": "fedcba98"}}},
		"autoscale": {
			"slurm": {"known": true, "stale": false, "entries": {"x86": {"target": 4, "replicas": 3, "busy": 1, "pending_jobs": 2, "pending_cpus": 8, "min": 1, "max": 6, "hold_until": 0, "paused": true}}},
			"exec": {"known": true, "stale": false, "entries": {"host-a": {"state": "running", "want": 1, "open_attempts": 2, "queued": 1, "running": 3, "evals_in_flight": 1, "hold_until": 0, "unsatisfiable": ""}}}}})


func world() -> World:
	var world_ := World.new()
	world_.names[DISPATCHER] = "dispatcher-x-0"
	world_.names[EXEC] = "exec-a"
	for id in [DISPATCHER, EXEC, PLAIN]:
		world_.worker_body(id)
	world_.workers[DISPATCHER].cpu = 42.0
	world_.workers[DISPATCHER].network = 120.0
	world_.workers[EXEC].cpu = 95.0
	world_.workers[PLAIN].connected = false
	world_.workers[PLAIN].offline_seconds = 12.0
	return world_


func test_worker_facts_are_numbers_for_the_card() -> void:
	var facts := WorkerFacts.of(world(), fleet(), DISPATCHER)
	equal([facts["name"], facts["state"], facts["role"], facts["which"], facts["cpu"], facts["network"]], ["dispatcher-x-0", "connected", "dispatcher", "x86", 42.0, 120.0])
	equal([facts["pool"], facts["gate_kind"], int(facts["gate"]["target"]), facts["builds"], facts["guests"]], [["mixed", "idle"], "slurm", 4, [], 0])
	var exec := WorkerFacts.of(world(), fleet(), EXEC)
	equal([exec["state"], exec["role"], exec["which"], exec["gate_kind"], exec["gate"]["state"]], ["unstable", "exec_host", "host-a", "exec", "running"])
	var plain := WorkerFacts.of(world(), fleet(), PLAIN)
	equal([plain["state"], plain["role"], plain["gate_kind"], plain["offline_seconds"]], ["offline", "", "", 12.0])
	equal(WorkerFacts.of(world(), fleet(), "nope"), {}, "an unknown worker has no card")
	equal(WorkerFacts.of(null, fleet(), DISPATCHER), {}, "no world, no card")


func test_the_worker_card_draws_its_place_in_the_fleet() -> void:
	var card := WorkerFacts.card(WorkerFacts.of(world(), fleet(), DISPATCHER), true)
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"]], ["dispatcher-x-0", "connected · dispatches to x86", "SELECTED"])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "cpu", "net", "builds", "exec", "pool", "slots", "queue", ""], "the link, the bars, the pips, the partition and its gate, the PAUSED badge")
	equal(card["rows"][8]["items"], ["PAUSED"])
	equal(card["rows"][6]["tick"], 4)
	equal(FactCard.rows_of(card), 10)
	var exec := WorkerFacts.card(WorkerFacts.of(world(), fleet(), EXEC))
	equal(exec["caption"]["text"], "unstable · exec host host-a")
	equal(exec["caption"]["color"], Header.TONES["warn"])
	var exec_labels: Array = exec["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(exec_labels, ["link", "cpu", "builds", "exec", "host", "work", "evals", "tries"], "no network sample: no net bar; the exec gate's rows")
	equal([exec["rows"][0]["text"], exec["rows"][4]["text"], exec["rows"][5]["value"], exec["rows"][5]["items"].size()], ["unstable · cpu 95%", "running · wants 1", "3 run · 1 queued", 4])
	var plain := WorkerFacts.card(WorkerFacts.of(world(), fleet(), PLAIN))
	equal(plain["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["link", "builds", "exec"], "offline: no bars, no gate")
	equal([plain["rows"][0]["text"], plain["caption"]["color"]], ["offline 12 s", Header.TONES["bad"]])
	equal(WorkerFacts.card({}), {})


func test_the_panel_draws_the_worker_card_in_place_of_the_lines() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var controls := Controls.parse(script.snapshot())
	controls.received = 100.0
	panel_.desk.update(controls)
	panel_.desk.set_highlight("worker", DISPATCHER, "dispatcher-x-0", PackedStringArray(["worker dispatcher-x-0", "state: connected"]), "dispatcher")
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.facts_label.visible, "no numbers yet: the lines")
	var before := panel_.button_captions().size()
	check(before > 0, "the worker's groups have buttons")
	panel_.show_card("worker", WorkerFacts.of(world(), fleet(), DISPATCHER))
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.facts_label.visible and not panel_.highlight_label.visible, "the card in place of the lines")
	check(not panel_._group_lines[0].visible, "the groups' text lines give way")
	equal(panel_.button_captions().size(), before, "the buttons stay")
	equal(panel_.card.card["caption"]["badge"], "", "the server holds no worker")
	panel_.desk.answer("/control/select", true, {"node": "", "job": "", "kind": "worker", "id": DISPATCHER, "name": "dispatcher-x-0", "role": "dispatcher"}, 100.0)
	panel_.refresh(100.0)
	equal(panel_.card.card["caption"]["badge"], "SELECTED")
	panel_.desk.set_highlight("moon", "n1", "n1")
	panel_.refresh(100.0)
	check(not panel_.card.visible and panel_.highlight_label.visible, "a node without numbers: the lines")
	panel_.tab.free()
	panel_.free()


func scaled_fleet(with_gate: bool = true) -> Fleet:
	var snapshot := {"nodes": [
		{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "mixed", "cpus_alloc": 2, "cpus_total": 16, "jobs": ["15"]},
		{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle"}],
		"jobs": [{"id": "15", "state": "running", "node": "x86-0", "partition": "x86"}, {"id": "16", "state": "pending", "partition": "x86"}, {"id": "17", "state": "pending", "partition": "arm"}],
		"topology": {"dispatchers": {"x86": {"worker": "^dispatcher-x"}}},
		"scaling": {"known": true, "error": "", "entries": {"x86": {
			"driver": "keda", "replicas": 2, "ready": 2, "nodes": 2, "busy": 1, "target": 3, "min": 0, "max": 8, "paused": false, "nodegroup": "x86-workers", "capacity_type": "ON_DEMAND",
			"instance_type": "m7i.2xlarge", "last_scale": "2026-01-01T00:00:00Z",
			"instance_options": [
				{"type": "m7i.xlarge", "vcpu": 4, "ram_gib": 16, "band": 2, "current": false},
				{"type": "m7i.2xlarge", "vcpu": 8, "ram_gib": 32, "band": 3, "current": true},
				{"type": "m7i.4xlarge", "vcpu": 16, "ram_gib": 64, "band": 4, "current": false},
				{"type": "c7i.2xlarge", "vcpu": 8, "ram_gib": 16, "band": 2, "current": false},
				{"type": "r7i.2xlarge", "vcpu": 8, "ram_gib": 64, "band": 4, "current": false},
				{"type": "m7i.8xlarge", "vcpu": 32, "ram_gib": 128, "band": 5, "current": false}],
			"history": {"step": 30.0, "at": [1, 2, 3], "nodes": [1, 2, 2], "busy": [1, 1, 1], "target": [2, 2, 3]}}}}}
	if with_gate:
		snapshot["autoscale"] = {"slurm": {"known": true, "stale": false, "entries": {"x86": {"target": 3, "replicas": 2, "busy": 1, "pending_jobs": 1, "pending_cpus": 4, "min": 0, "max": 8, "hold_until": 0, "paused": false}}}}
	return Fleet.parse(snapshot)


func test_a_dispatchers_card_carries_its_partitions_scaling() -> void:
	var facts := WorkerFacts.of(world(), scaled_fleet(), DISPATCHER)
	equal([facts["scaling"]["driver"], facts["pool_names"]], ["keda", PackedStringArray(["x86-0", "x86-1"])])
	var card := WorkerFacts.card(facts)
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "cpu", "net", "builds", "exec", "pool", "slots", "queue", "drive", "trend", "type", "vcpu", "ram"], "the gate's rows, then what drives the fleet, its trend, the types and the type in use")
	var drive: Dictionary = card["rows"][8]
	equal([drive["text"], drive["color"]], ["keda · 2 nodes", Header.TONES["good"]])
	check("node group x86-workers · on_demand" in drive["tip"], "the node group in the hover")
	var trend: Dictionary = card["rows"][9]
	equal([trend["kind"], trend["nodes"], trend["target"], trend["value"]], ["spark", PackedInt32Array([1, 2, 2]), PackedInt32Array([2, 2, 3]), "1m"])
	var types: Dictionary = card["rows"][10]
	equal(types["items"], ["m7i.xl", "m7i.2xl", "m7i.4xl", "c7i.2xl", "r7i.2xl"], "five badges at most, each the type's short name")
	equal(types["values"], ["m7i.xlarge", "m7i.2xlarge", "m7i.4xlarge", "c7i.2xlarge", "r7i.2xlarge"], "standing for the whole names")
	equal([WorkerFacts.short_type("m7i.large"), WorkerFacts.short_type("c8g.metal-24xl"), WorkerFacts.short_type("r7i.12xlarge")], ["m7i.l", "c8g.metal-24xl", "r7i.12xl"])
	equal([types["value"], types["picked"]], ["+1", -1])
	equal([types["tones"][1], types["tones"][0], types["tones"][2]], [DetectionOverlay.ACCENT, Header.TONES["good"], Header.TONES["warn"]], "in use in the accent, cheaper good, dearer warn")
	check("= about the price of now" in types["tips"][1] and "− cheaper than now" in types["tips"][0], "the price band as a glyph and words")
	equal([card["rows"][11]["value"], card["rows"][12]["value"]], ["8 =", "32 GiB"], "the type in use: its vcpus with its band, its memory")
	near(card["rows"][11]["share"], 8.0 / 32.0, 0.001, "against the largest option")
	var picked := WorkerFacts.card(facts, false, "x86-1", "m7i.4xlarge")
	equal(picked["rows"][5]["items"][1]["outline"], true, "the picked node's tile is outlined")
	equal(picked["rows"][5]["items"][0]["outline"], false)
	equal([picked["rows"][10]["picked"], picked["rows"][11]["value"], picked["rows"][12]["value"]], [2, "16 +", "64 GiB"], "the picked type outlined, its bars shown")
	check("picked for the instance-type control" in picked["rows"][10]["tips"][2])
	equal(FactCard.cells_of(picked, 276.0).filter(func(c: Dictionary) -> bool: return c["key"] == "9").size(), 1, "the trend is one hover cell")


func test_the_scaling_objects_stand_in_for_a_gate_that_has_not_spoken() -> void:
	var facts := WorkerFacts.of(world(), scaled_fleet(false), DISPATCHER)
	equal([int(facts["gate"]["target"]), int(facts["gate"]["replicas"]), int(facts["gate"]["busy"]), int(facts["gate"]["max"]), int(facts["gate"]["pending_jobs"]), facts["gate_status"]], [3, 2, 1, 8, 1, ""], "target, replicas, busy and the cap from the scaling objects; the partition's pending jobs from the feed")
	var card := WorkerFacts.card(facts)
	equal([card["rows"][6]["value"], card["rows"][6]["tick"], card["rows"][7]["value"]], ["2/8 → 3", 3, "1"], "the slots and the queue without cpus")
	var bare := WorkerFacts.of(world(), fleet(), DISPATCHER)
	equal(WorkerFacts.card(bare)["rows"].size(), 9, "no scaling objects: no scaling rows")
	equal(WorkerFacts.scaling_rows({}), [])
	equal(WorkerFacts.scaling_rows({"driver": "", "nodes": 0, "replicas": 1, "instance_type": "m7i.large"}).map(func(row: Dictionary) -> String: return row["label"]), ["drive", "type"], "a bare type is one badge; no history, no trend")


func test_spark_points_span_the_box_and_a_short_series_ends_early() -> void:
	var box := Rect2(10.0, 0.0, 100.0, 10.0)
	var points := FactCard.spark_points(PackedInt32Array([0, 2, 4]), box, 3, 4)
	equal(points, PackedVector2Array([Vector2(10.0, 10.0), Vector2(60.0, 5.0), Vector2(110.0, 0.0)]))
	equal(FactCard.spark_points(PackedInt32Array([4]), box, 3, 4), PackedVector2Array([Vector2(110.0, 0.0)]), "the last sample on the right edge")
	equal(FactCard.spark_points(PackedInt32Array(), box, 3, 4), PackedVector2Array())
	equal(FactCard.spark_points(PackedInt32Array([1, 2]), box, 1, 4), PackedVector2Array(), "one sample draws nothing")
	equal([CardRows.band_glyph(1), CardRows.band_glyph(3), CardRows.band_glyph(5), CardRows.band_glyph(0), CardRows.band_glyph(9)], ["−−", "=", "++", "", "++"])


func test_the_panel_picks_a_node_from_the_pool_tiles_and_a_type_from_the_badges() -> void:
	var panel_ := ControlsPanel.new()
	var script: GDScript = load("res://tests/test_controls.gd")
	var snapshot: Dictionary = script.snapshot()
	for group in snapshot["groups"]:
		if group["id"] == "scale":
			group["controls"].append({"id": "set_instance_type", "key": "T", "label": "set instance type", "needs": "partition", "two_press": false, "mutates": true, "reason": true, "prompt": "instance type", "enabled": true})
	var controls := Controls.parse(snapshot)
	controls.received = 100.0
	panel_.desk.update(controls)
	var sent: Array = []
	panel_.requested.connect(func(path: String, body: Dictionary) -> void: sent.append([path, body]))
	panel_.desk.set_highlight("worker", DISPATCHER, "dispatcher-x-0", PackedStringArray(), "dispatcher")
	panel_.show_card("worker", WorkerFacts.of(world(), scaled_fleet(), DISPATCHER))
	panel_.refresh(100.0)
	panel_._on_card_cell("5:1")
	equal(sent, [["/control/select", {"node": "x86-1"}]], "a pool tile picks its host as the server's node")
	panel_.desk.answer("/control/select", true, {"node": "x86-1", "job": "", "kind": "worker", "id": DISPATCHER, "name": "dispatcher-x-0", "role": "dispatcher"}, 100.0)
	panel_.refresh(100.0)
	equal(panel_.card.card["rows"][5]["items"][1]["outline"], true, "the server's node outlined on the card")
	panel_._on_card_cell("10:2")
	equal(panel_.picked_type, "m7i.4xlarge")
	panel_.refresh(100.0)
	equal(panel_.card.card["rows"][10]["picked"], 2, "the picked type outlined")
	panel_._on_card_cell("10:2")
	equal(panel_.picked_type, "", "a second click unpicks")
	panel_._on_card_cell("10:0")
	panel_.desk.answer("/control/arm", true, {"control": "set_instance_type", "target": "x86", "confirm": "set the type", "runs": "edit tfvars", "seconds": 10.0}, 101.0)
	panel_.refresh(101.0)
	check(panel_.confirm_box.visible and panel_.reason_edit.visible, "the arm's box is open")
	equal([panel_.reason_edit.text, panel_.desk.reason], ["m7i.xlarge", "m7i.xlarge"], "the box takes the picked type")
	panel_._on_card_cell("10:3", 101.0)
	equal([panel_.reason_edit.text, panel_.desk.reason], ["c7i.2xlarge", "c7i.2xlarge"], "a pick while the arm is open lands at once")
	panel_._on_card_cell("1:0")
	panel_._on_card_cell("caption")
	equal(sent.size(), 1, "other cells send nothing")
	panel_.desk.cancel(102.0)
	panel_.refresh(102.0)
	equal(panel_.reason_edit.text, "", "cancelled: the box empties")
	panel_.tab.free()
	panel_.free()

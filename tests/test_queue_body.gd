# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

## The least of the tree's blend: the gates show, all but at their solar places and sizes.
const GATES_SHOWN := 1e-6


static func fleet(queues: Array = []) -> Fleet:
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var data: Dictionary = script.feed()
	if not queues.is_empty():
		data["merge_queues"] = queues
	return Fleet.parse(data)


func test_a_body_per_queue_sits_on_an_arc_beyond_the_caches_and_flashes_on_change() -> void:
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 10.0)
	equal(bodies.order, ["org-a/repo-a"], "one body per queue, by repository")
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	equal([body.label, body.head, body.count, body.flash, body.born], ["proj-a", 42, 3, 1.0, 10.0], "the head is the entry at position 1")
	var slot := QueueBodies.slot(0, 1)
	equal(body.position, slot)
	near(slot.y, 0.0, 1e-6, "in the workers' plane (the caches hang above the system, the gates stand at its edge)")
	near(Vector2(slot.x, slot.z).length(), Bodies.GATE_RING + QueueBodies.QUEUE_STEP, 1e-4, "QUEUE_STEP outside the system's edge")
	check(slot.z < 0.0, "on the far side")
	check(QueueBodies.slot(0, 2).distance_to(QueueBodies.slot(1, 2)) >= Bodies.GATE_SPACING * 0.95, "two gates keep their room")
	bodies.tick(1.0)
	check(body.flash < 1.0 and body.flash > 0.0, "the flash fades")
	bodies.tick(10.0)
	equal(body.flash, 0.0)
	# the same feed again: no flash; a new head flashes
	bodies.place(fleet_.queues, 11.0)
	equal(body.flash, 0.0, "nothing changed")
	var merged := fleet()
	merged.queues[0].entries = merged.queues[0].entries.slice(1)
	bodies.place(merged.queues, 12.0)
	equal([body.flash, body.head, body.count], [1.0, 43, 2], "the head merged: the body flashes")
	check(bodies.bodies["org-a/repo-a"] == body, "the body is kept")
	# two queues spread along the arc in label order; a queue gone from the feed leaves
	var two := fleet([{"project": "zed", "repo": "org-z/zed", "label": "zed", "branch": "main", "known": true, "entries": [], "total": 0},
		{"project": "proj-a", "repo": "org-a/repo-a", "label": "proj-a", "branch": "main", "known": true, "entries": [], "total": 0}])
	bodies.place(two.queues, 13.0)
	equal(bodies.order, ["org-a/repo-a", "org-z/zed"], "label order")
	equal([bodies.bodies["org-a/repo-a"].position, bodies.bodies["org-z/zed"].position], [QueueBodies.slot(0, 2), QueueBodies.slot(1, 2)])
	check(bodies.has("org-z/zed") and bodies.position_of("org-z/zed") == QueueBodies.slot(1, 2))
	bodies.place(fleet().queues, 14.0)
	equal(bodies.order, ["org-a/repo-a"], "the queue that left the feed is gone")
	check(not bodies.has("org-z/zed"))


func test_the_tree_has_a_row_per_queue_after_the_substituters() -> void:
	var world := World.new()
	world.substituters.observe("a.example", "upstream", 0.0)
	var rows := TreeLayout.rows(world, fleet(), null, 100)
	var kinds := rows.map(func(row: Dictionary) -> String: return row["kind"])
	equal(kinds, ["sun", "beacon", "queue", "ship", "ship", "ship"])
	var row: Dictionary = rows[2]
	equal([row["id"], row["name"], row["depth"], row["parent"], row["facts"]], ["org-a/repo-a", "proj-a", 1, TreeLayout.ROOT, "merge queue · 3 queued · main"])
	equal(row["color"], Palette.kind("queue"))
	equal(TreeLayout.PIXELS["queue"], 5.5)


func test_the_queued_pull_requests_wait_in_line_behind_the_gate_in_queue_order() -> void:
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 0.0)
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	var numbers := []
	for entry in fleet_.queues[0].entries:
		numbers.append(int(entry["number"]))
	equal(Array(body.line), numbers, "the line is the queue order")
	equal(body.ships.size(), 3)
	var gate: Vector3 = body._orbit
	var outward := body.outward()
	check(is_zero_approx(outward.y) and is_equal_approx(outward.length(), 1.0), "the line runs level")
	check(outward.dot(gate) > 0.0, "away from the sun")
	var lane := (QueueBodies.ship_slot(gate, outward, 1) - QueueBodies.ship_slot(gate, outward, 0)).normalized()
	check(lane.is_equal_approx(outward), "the line runs straight along the gate's axis, so every ship points at the hub")
	check(is_equal_approx(QueueBodies.ship_slot(gate, outward, 0).distance_to(gate), QueueBodies.SHIP_FIRST) and QueueBodies.SHIP_FIRST * sin(CameraRig.PITCH) > WarpGate.RING_RADIUS * WarpGate.SIZE, "the first slot clears the ring as seen from the resting tilt")
	var first: QueueBodies.Ship = body.ships[numbers[0]]
	var second: QueueBodies.Ship = body.ships[numbers[1]]
	equal([first.slot, second.slot, first.state, first.word, first.title, first.task, first.age_s], [0, 1, "LOCKED", "merging", "fix the thing", "proj-a-pr-42", 1800])
	check(first.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 0)) and second.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 1)))
	check(first.home.distance_to(gate) < second.home.distance_to(gate), "the head waits nearest the gate")
	check(is_equal_approx(second.home.distance_to(first.home), QueueBodies.SHIP_GAP))
	check(first.at.distance_to(gate) > first.home.distance_to(gate), "a new ship comes from further down the line")
	for _i in 200:
		bodies.tick(0.05)
	check(first.at.distance_to(first.home) < 0.05, "and eases into its place")
	var id := QueueBodies.ship_id("org-a/repo-a", numbers[0])
	equal([bodies.ship_of(id)["ship"], bodies.ship_at(id), bodies.ship_of("nope#1"), bodies.ship_at("org-a/repo-a#777")], [first, first.at, {}, null])
	equal([QueueBodies.ship_id("org-a/repo-a", 42), QueueBodies.repo_of("org-a/repo-a#42"), QueueBodies.number_of("org-a/repo-a#42"), QueueBodies.repo_of("plain")], ["org-a/repo-a#42", "org-a/repo-a", 42, ""])
	equal(bodies.ships().map(func(s: Dictionary) -> String: return s["id"]), numbers.map(func(n: int) -> String: return "org-a/repo-a#%d" % n))
	equal(Focus.parent_of("ship", "org-a/repo-a#42"), PackedStringArray(["queue", "org-a/repo-a"]), "a ship's gate is its parent")


func test_a_merged_entry_warps_through_the_gate_a_removed_one_drops_out_and_an_unknown_one_fades() -> void:
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var data: Dictionary = script.feed()
	var entries: Array = data["merge_queues"][0]["entries"]
	var numbers := entries.map(func(e: Dictionary) -> int: return int(e["number"]))
	var bodies := QueueBodies.new()
	bodies.place(Fleet.parse(data).queues, 0.0)
	for _i in 100:
		bodies.tick(0.05)
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	var gate: Vector3 = body._orbit
	var outward := body.outward()
	var later: Dictionary = script.feed()
	later["merge_queues"][0]["entries"] = [entries[1]]
	later["merge_queues"][0]["total"] = 1
	later["merge_queues"][0]["left"] = [
		{"number": numbers[0], "title": "x", "state": "LOCKED", "word": "merging", "position": 1, "left_at": "2026-01-01T01:00:05Z", "merged": true, "pr_state": "merged", "merged_at": "2026-01-01T01:00:00Z", "error": ""},
		{"number": numbers[2], "state": "UNMERGEABLE", "position": 3, "merged": false, "pr_state": "open"}]
	var fleet_ := Fleet.parse(later)
	var left := fleet_.queues[0].left
	equal(left.size(), 2)
	equal([left[0]["merged"], left[0]["pr_state"], left[0]["merged_at"], left[0]["number"], left[1]["merged"], left[1]["pr_state"], left[1]["title"], left[1]["error"]], [true, "merged", "2026-01-01T01:00:00Z", numbers[0], false, "open", "", ""], "the feed's word on what became of them")
	bodies.place(fleet_.queues, 10.0)
	var merged: QueueBodies.Ship = body.ships[numbers[0]]
	var removed: QueueBodies.Ship = body.ships[numbers[2]]
	var stays: QueueBodies.Ship = body.ships[numbers[1]]
	equal([merged.fate, removed.fate, stays.fate, Array(body.line), stays.slot, body.pulse, body.sputter, body.warped, body.dropped], ["warp", "drop", "", [numbers[1]], 0, 1.0, 1.0, 1, 1])
	equal([merged.pr_state, merged.merged_at, removed.pr_state], ["merged", "2026-01-01T01:00:00Z", "open"])
	var merged_from := merged.at
	var removed_from := removed.at
	bodies.tick(0.5)
	check(merged.at.distance_to(gate) < merged_from.distance_to(gate), "the merged ship flies toward the gate")
	check(is_equal_approx(merged.alpha(), 1.0), "whole as it goes")
	var slid := removed.at - removed_from
	check(absf(slid.dot(outward)) < 0.01 and Vector2(slid.x, slid.z).length() > 0.5, "the removed ship slides out sideways")
	check(removed.alpha() < 1.0 and removed.at.y < removed_from.y, "fading and sinking")
	check(body.pulse < 1.0 and body.sputter < 1.0, "the gate's pulse and sputter fade")
	var through := QueueBodies.fate_position(merged_from, gate, outward, "warp", 1.0)
	var ring := QueueBodies.ring_of(gate)
	check((through - ring).dot(outward) < 0.0 and is_equal_approx(through.distance_to(ring), QueueBodies.WARP_REACH), "a warp ends past the ring, toward the sun")
	equal(WarpGate.RING_AT, 0.0, "the gate's origin is its hub: the body's position is the portal's centre")
	equal(QueueBodies.ring_of(gate), gate, "the line starts at the ring the view draws, the body's own position")
	for _i in 60:
		bodies.tick(0.05)
	equal(body.ships.keys(), [numbers[1]], "both are gone once their leaving is done")
	check(stays.at.distance_to(stays.home) < 0.1 and stays.home.is_equal_approx(QueueBodies.ship_slot(gate, outward, 0)), "the one that stays moved up to the head")
	var silent: Dictionary = script.feed()
	silent["merge_queues"][0]["entries"] = []
	silent["merge_queues"][0]["total"] = 0
	bodies.place(Fleet.parse(silent).queues, 20.0)
	equal([stays.fate, stays.pr_state, body.pulse, body.warped, body.dropped], ["fade", "unknown", 0.0, 1, 1], "a departure the feed says nothing about fades where it is")
	var fade_from := stays.at
	bodies.tick(0.9)
	check(stays.at.is_equal_approx(fade_from) and stays.alpha() < 1.0 and stays.alpha() > 0.0)
	bodies.place(Fleet.parse(data).queues, 30.0)
	var again: QueueBodies.Ship = body.ships[numbers[1]]
	equal([again.fate, again.born, again != stays], ["", 30.0, true], "the same number queued again is a new ship")


func test_a_ship_is_a_body_of_the_list_and_a_row_of_the_tree_under_its_gate() -> void:
	var world := World.new()
	var fleet_ := fleet()
	var queue := fleet_.queues[0]
	var head: Dictionary = queue.entries[0]
	var id := QueueBodies.ship_id(queue.repo, int(head["number"]))
	var ships := Celestials.entries(world, null, false, fleet_.queues).filter(func(e: Celestials.Entry) -> bool: return e.kind == "ship")
	equal(ships.size(), 3, "a body per queued pull request")
	equal([ships[0].id, ships[0].name, ships[0].state, ships[0].label, ships[0].color], [id, "#%d %s" % [int(head["number"]), str(head["title"])], str(head["word"]), "pull request", QueueFacts.color_of(str(head["state"]))])
	check(ships[0].detail.begins_with("proj-a · 1/3"), ships[0].detail)
	var described := Celestials.describe(world, null, "ship", id, fleet_.queues)
	equal([described.kind, described.id, described.name], ["ship", id, ships[0].name])
	equal(Celestials.describe(world, null, "ship", "org-a/repo-a#777", fleet_.queues), null)
	var rows := TreeLayout.rows(world, fleet_, null, 100)
	var kinds := rows.map(func(row: Dictionary) -> String: return row["kind"])
	equal(kinds, ["sun", "queue", "ship", "ship", "ship"])
	equal([rows[2]["id"], rows[2]["depth"], rows[2]["parent"], rows[2]["name"], rows[2]["color"]], [id, 2, rows[1]["key"], ships[0].name, ships[0].color])
	equal(TreeLayout.PIXELS["ship"], 3.5)
	check(Palette.kind("ship") != Palette.kind("nope"), "a ship has a colour of its kind")


func test_the_view_draws_a_lane_per_queue_and_hides_the_lane_of_a_queue_that_left() -> void:
	TreeLayout.blend = GATES_SHOWN  # the gates are the tree's glyphs for the queues: they are not drawn in the solar system
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 0.0)
	view.queues = fleet_.queues
	view.queue_bodies = bodies
	view.draw(world, Vector3(0, 0, 80))
	equal(view.gates.keys(), ["org-a/repo-a"], "a gate per queue")
	var lane: WarpGate = view.gates["org-a/repo-a"]
	check(lane.visible)
	equal(lane.position, bodies.position_of("org-a/repo-a"))
	equal(lane._ring.emission, Color(QueueFacts.color_of("LOCKED"), 1.0), "the hub lights in the head's state colour")
	equal(lane._gate.albedo_color, Color(WarpGate.RAIL, 1.0), "the frame bare metal while something is queued")
	equal(view.ship_nodes.size(), 3, "a ship per queued pull request")
	var head: Dictionary = fleet_.queues[0].entries[0]
	var head_id := QueueBodies.ship_id("org-a/repo-a", int(head["number"]))
	var ship_node: QueueShip = view.ship_nodes[head_id]
	check(ship_node.visible and ship_node.get_node("Hull").mesh is CylinderMesh, "a ship with a hull")
	equal(ship_node.position, bodies.bodies["org-a/repo-a"].ships[int(head["number"])].at, "where the model puts it")
	equal(ship_node._hull.emission, Color(QueueFacts.color_of("LOCKED"), 1.0), "in its state's colour")
	var outward: Vector3 = bodies.bodies["org-a/repo-a"].outward()
	check((ship_node.basis * Vector3.FORWARD).normalized().is_equal_approx(-outward), "nose at the hub along the gate's axis")
	check(ship_node.basis.y.normalized().is_equal_approx(Vector3.UP), "level, no roll")
	var number_label: Label3D = null
	for label in view.labels._labels:
		if label.visible and label.text == "#%d" % int(head["number"]):
			number_label = label
	check(number_label != null, "its number beneath")
	bodies.bodies["org-a/repo-a"].pulse = 1.0
	view.draw(world, Vector3(0, 0, 80))
	check(lane._ring.emission_energy_multiplier > WarpGate.presence(3, 0.0) + WarpGate.PULSE_LIGHT - 0.01 and lane._hub.scale.x > 1.3, "the hub lights and swells on a warp")
	check(lane._burst_node.visible and is_equal_approx(float(lane._portal.get_shader_parameter("pulse")), 1.0), "the shock ring shows and the portal flares")
	equal(lane._portal.get_shader_parameter("activity"), WarpGate.activity_of("merging", 3), "the head is merging: the gate at full activity")
	check(lane.get_node("Hub") != null and lane.get_node("Portal") != null and lane.get_node("Segments") != null, "a hub ring, a portal and segments between the pylons")
	view.queue_modes["org-a/repo-a"] = "paused"
	view.draw(world, Vector3(0, 0, 80))
	equal(lane._portal.get_shader_parameter("tint"), WarpGate.WARN, "the console's mode wins: paused is amber")
	bodies.place([], 1.0)
	view.queues = []
	view.draw(world, Vector3(0, 0, 80))
	check(not lane.visible, "the lane of a queue that left the feed is hidden")
	equal(view.ship_nodes.size(), 0, "its ships go with it")
	view.free()
	TreeLayout.blend = 0.0


func test_an_empty_queue_is_a_lit_gate_with_its_name_on_the_plate_at_the_caches_label_size() -> void:
	TreeLayout.blend = GATES_SHOWN  # the gates are the tree's glyphs for the queues: they are not drawn in the solar system
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var queue: Dictionary = script.feed()["merge_queues"][0]
	queue["entries"] = []
	queue["total"] = 0
	var view := WorldView.new()
	view._ready()
	var world := World.new()
	var bodies := QueueBodies.new()
	var fleet_ := fleet([queue])
	bodies.place(fleet_.queues, 0.0)
	view.queues = fleet_.queues
	view.queue_bodies = bodies
	view.draw(world, Vector3(0, 0, 80))
	var lane: WarpGate = view.gates["org-a/repo-a"]
	check(WarpGate.presence(0, 0.0) > WarpGate.presence(3, 0.0), "an empty gate carries a steady light, a filled one rests")
	check(WarpGate.presence(3, 1.0) > WarpGate.presence(3, 0.0), "the flash adds")
	equal(lane._gate.emission, Color(Palette.kind("queue"), 1.0), "the gate glows in the queue's colour")
	check(lane._gate.emission_energy_multiplier >= WarpGate.PRESENCE_EMPTY, "lit while empty")
	check(lane.get_node("PylonL") != null and lane.get_node("PylonR") != null and lane.get_node("Hub") != null, "two pylons and the hub")
	equal(lane._portal.get_shader_parameter("activity"), WarpGate.activity_of("idle", 0), "nothing queued: idle")
	var name_label: Label3D = null
	var depth_label: Label3D = null
	for label in view.labels._labels:
		if label.visible and label.text == "proj-a":
			name_label = label
		if label.visible and label.text == "0 queued":
			depth_label = label
	check(name_label != null, "the project's name is drawn")
	check(depth_label != null, "and the depth")
	equal(name_label.modulate.a, 1.0, "the name at full strength")
	var expected := LabelPool.PIXEL_SIZE * WorldView.CACHE_TEXT * LabelPool.scale_for(name_label.position.distance_to(view.labels.eye), view.labels.reference)
	check(is_equal_approx(LabelPool.pixel_of(name_label), expected), "at the caches' label size")
	var under: Vector3 = lane.transform * Vector3(0, WarpGate.NAME_AT, 0)
	check(name_label.position.distance_to(under) < 0.5, "under the gate: %s vs %s" % [name_label.position, under])
	check(depth_label.position.y > lane.position.y, "the depth over the gate")
	check(depth_label.modulate.a >= 0.85, "the depth at full strength")
	var hub: Vector3 = lane.transform * Vector3(0, WarpGate.RING_AT, 0)
	var body_at: Vector3 = bodies.position_of("org-a/repo-a")
	check(hub.distance_to(body_at) < 1e-4, "the hub hangs on the body's position: %s vs %s" % [hub, body_at])
	check((lane.transform * Vector3(0, WarpGate.FOOT_AT, 0)).y < body_at.y, "the feet hang under it")
	var glow_on_hub := false
	for index in view.glows._count:
		var i := index * SpriteBatch.STRIDE
		if Vector3(view.glows._buffer[i + 3], view.glows._buffer[i + 7], view.glows._buffer[i + 11]).distance_to(hub) < 1e-3:
			glow_on_hub = true
	check(glow_on_hub, "the gate's glow sits on the hub's centre, the portal's disc")
	view.free()
	TreeLayout.blend = 0.0


func test_the_gate_is_built_of_pylons_rings_a_portal_emitters_and_lights_that_move_with_the_mode_and_no_box() -> void:
	var gate := WarpGate.new()
	var at := Vector3(12.0, 17.0, -38.0)
	for part in ["PylonL", "PylonR", "CapL", "CapR", "StrutL", "BraceR", "Hub", "Segments", "Counter", "Running", "Portal", "Burst", "PortalLight", "LampL", "LampR"]:
		check(gate.get_node(part) != null, "the gate has a %s" % part)
	for index in WarpGate.EMITTERS:
		check(gate.get_node("Emitter%d" % index) != null and gate.get_node("Spoke%d" % index) != null)
	for name in ["Rail", "Plate", "Cell0", "Marker0"]:
		check(not gate.has_node(name), "no %s: no sill, cells, plate or lane markers" % name)
	equal(_boxes(gate), [], "nothing on the gate is a box")
	var arc: ArrayMesh = gate.get_node("Segments").get_child(0).mesh
	var arrays := arc.surface_get_arrays(0)
	equal(arrays[Mesh.ARRAY_VERTEX].size(), (WarpGate.ARC_STEPS + 1) * (WarpGate.ARC_SIDES + 1), "a segment is an arc tube")
	equal(arrays[Mesh.ARRAY_INDEX].size(), WarpGate.ARC_STEPS * WarpGate.ARC_SIDES * 6)
	var tube_ok := true
	for index in arrays[Mesh.ARRAY_VERTEX].size():
		var vertex: Vector3 = arrays[Mesh.ARRAY_VERTEX][index]
		var level := Vector3(vertex.x, vertex.y, 0.0)
		var spine := level.normalized() * WarpGate.SEGMENT_RADIUS
		tube_ok = tube_ok and absf(level.length() - WarpGate.SEGMENT_RADIUS) <= WarpGate.SEGMENT_THICK + 1e-4 and absf(vertex.z) <= WarpGate.SEGMENT_DEEP + 1e-4 and arrays[Mesh.ARRAY_NORMAL][index].dot(vertex - spine) > 0.0
	check(tube_ok, "the arc hugs the segment circle, no deeper than its section, its normals out of the tube")
	equal(gate.get_node("Segments").get_child_count(), WarpGate.SEGMENTS)
	equal(gate.get_node("Counter").get_child_count(), WarpGate.COUNTER_SEGMENTS)
	equal(gate.get_node("Running").get_child_count(), WarpGate.RUNNING)
	equal(gate._lights.size(), WarpGate.MAX_LIGHTS, "the lights are capped")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "idle", 10.0)
	check(gate._portal_light.visible and gate.get_node("Segments").visible, "near: the lights and the small parts are on")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "idle", WarpGate.LOD_LIGHTS + 1.0)
	check(not gate._portal_light.visible and not gate._lamp_l.visible and gate.get_node("Segments").visible and gate.get_node("Emitter0").visible and gate.get_node("Running").visible, "past the lights' reach: the lights switch off, the moving parts stay")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 1.0, 0.0, 0.0, "idle", WarpGate.LOD_LIGHTS + 1.0)
	check(gate.get_node("Segments").rotation.z != 0.0, "and keep moving")
	check(WarpGate.LOD_DETAIL > CameraRig.DISTANCE_RANGE.y * 1.25, "the moving parts outlast the camera's farthest zoom (a gate sits off the look point)")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "idle", WarpGate.LOD_DETAIL + 1.0)
	check(not gate._portal_light.visible and not gate.get_node("Segments").visible and not gate.get_node("Emitter0").visible, "beyond the detail reach (the tree): the moving parts switch off too")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "idle", INF)
	check(not gate.get_node("Segments").visible, "INF (the tree) counts as beyond")
	equal(WarpGate.burst_growth(50.0), 1.0, "a burst is as drawn near the eye")
	equal(WarpGate.burst_growth(WarpGate.BURST_NEAR * 3.0), 3.0, "and grows with the distance past BURST_NEAR")
	equal(WarpGate.burst_growth(1e6), WarpGate.BURST_GROWTH, "up to a limit")
	equal(WarpGate.burst_growth(INF), 1.0, "never for INF")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.5, 0.0, "merging", 10.0)
	var near_burst := gate._burst_node.scale.x
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.5, 0.0, "merging", 480.0)
	check(gate._burst_node.visible and gate._burst_node.scale.x > near_burst * 4.0, "a warp bursts at the farthest zoom, grown with the distance: %s vs %s" % [gate._burst_node.scale.x, near_burst])
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "idle", 10.0)
	var idle := gate._portal_light.light_energy
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "queued", 10.0)
	var queued := gate._portal_light.light_energy
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "merging", 10.0)
	var merging := gate._portal_light.light_energy
	check(idle < queued and queued < merging, "the portal's light comes up with the mode: %s %s %s" % [idle, queued, merging])
	check(WarpGate.activity_of("idle", 0) < WarpGate.activity_of("queued", 1) and WarpGate.activity_of("queued", 1) < WarpGate.activity_of("merging", 1))
	check(WarpGate.spin_of(1.0) > WarpGate.spin_of(0.0) and WarpGate.chase_of(1.0) > WarpGate.chase_of(0.0), "faster turn and chase at full activity")
	equal([WarpGate.mode_color("paused", Color.RED), WarpGate.mode_color("override", Color.RED), WarpGate.mode_color("direct", Color.RED), WarpGate.mode_color("queued", Color.RED)], [WarpGate.WARN, WarpGate.ALERT, WarpGate.ACCENT, Color.RED])
	check(WarpGate.blink_of("idle", 0.3) == 1.0 and WarpGate.blink_of("paused", 0.3) != WarpGate.blink_of("paused", 1.1), "paused blinks, idle is steady")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "merging", 10.0)
	var turn_0: float = gate._segments_node.rotation.z
	var counter_0: float = gate._counter_node.rotation.z
	var bulb_0 := _brightest(gate._running)
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.5, 0.0, 0.0, "merging", 10.0)
	check(gate._segments_node.rotation.z > turn_0 and gate._counter_node.rotation.z < counter_0, "the segment rings turn, against each other")
	check(_brightest(gate._running) != bulb_0, "the running lights chase")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.5, 1.0, 0.0, "merging", 10.0)
	check(gate._burst_node.visible and is_equal_approx(gate._burst_node.scale.x, 1.0), "a burst starts at the hub")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.5, 0.5, 0.0, "merging", 10.0)
	check(gate._burst_node.visible and gate._burst_node.scale.x > 1.5, "and the shock ring widens as the pulse fades")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.5, 0.0, 0.7, "merging", 10.0)
	check(not gate._burst_node.visible and is_equal_approx(float(gate._portal.get_shader_parameter("sputter")), 0.7), "no pulse: no ring; a drop-out's sputter reaches the portal")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.5, 0.0, 0.0, "paused", 10.0)
	equal(gate._portal_light.light_color, WarpGate.WARN, "paused: the lights amber")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.0, 0.0, 0.0, "override", 10.0)
	var left_0: float = gate._lamp_l.light_energy
	var right_0: float = gate._lamp_r.light_energy
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.16, 0.0, 0.0, "override", 10.0)
	check((left_0 < right_0) != (gate._lamp_l.light_energy < gate._lamp_r.light_energy), "override: the lamps alternate")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 0.3, 0.0, 0.7, "merging", 10.0)
	equal(gate._running[0].emission, Color(WarpGate.ALERT, 1.0), "a drop-out: the running lights blink red")
	gate.free()


func test_the_portal_rests_in_indigo_when_the_gate_is_idle_and_wakes_for_work_a_warp_or_a_drop_out() -> void:
	TreeLayout.blend = GATES_SHOWN  # the gates are the tree's glyphs for the queues: they are not drawn in the solar system
	equal([WarpGate.rest_of("idle", 0.0, 0.0), WarpGate.rest_of("queued", 0.0, 0.0), WarpGate.rest_of("merging", 0.0, 0.0), WarpGate.rest_of("paused", 0.0, 0.0)], [1.0, 0.0, 0.0, 0.0], "at rest only in idle")
	check(is_equal_approx(WarpGate.rest_of("idle", 0.5, 0.0), 0.5) and is_equal_approx(WarpGate.rest_of("idle", 0.0, 0.25), 0.75), "a warp's pulse and a drop-out's sputter wake it while they last")
	var gate := WarpGate.new()
	var at := Vector3(0.0, 17.0, -27.0)
	equal(gate._portal.get_shader_parameter("idle_tint"), WarpGate.IDLE_TINT, "the rest look's indigo is the gate's constant")
	equal(gate._portal.get_shader_parameter("idle_core"), WarpGate.IDLE_CORE)
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 10.0, 0.0, 0.0, "idle", 10.0)
	equal(float(gate._portal.get_shader_parameter("rest")), 1.0, "first placed idle: at rest at once")
	gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 10.1, 0.0, 0.0, "queued", 10.0)
	var waking := float(gate._portal.get_shader_parameter("rest"))
	check(waking < 1.0 and waking > 0.5, "something queued: the portal starts to wake, eased: %s" % waking)
	for step in 40:
		gate.place(at, 0.0, [Color.RED], WarpGate.SIZE, Color.WHITE, 10.2 + step * 0.1, 0.0, 0.0, "queued", 10.0)
	check(float(gate._portal.get_shader_parameter("rest")) < 0.01, "and is at work a few seconds later")
	for step in 60:
		gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 14.3 + step * 0.1, 0.0, 0.0, "idle", 10.0)
	check(float(gate._portal.get_shader_parameter("rest")) > 0.99, "the queue emptied: back at rest")
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 20.4, 0.6, 0.0, "idle", 10.0)
	check(absf(float(gate._portal.get_shader_parameter("rest")) - 0.4) < 0.01, "a warp wakes it at once by its pulse: %s" % gate._portal.get_shader_parameter("rest"))
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE, 20.5, 0.0, 1.0, "idle", 10.0)
	equal(float(gate._portal.get_shader_parameter("rest")), 0.0, "a drop-out's sputter too")
	gate.set_flat(false, 5.2)
	equal([float(gate._portal.get_shader_parameter("exposure")), float(gate._portal.get_shader_parameter("flatness"))], [5.2, 0.0], "the show: the portal undoes the tonemap exposure")
	gate.set_flat(true, 5.2)
	equal([float(gate._portal.get_shader_parameter("exposure")), float(gate._portal.get_shader_parameter("flatness"))], [1.0, 1.0], "the flat view: no exposure, muted")
	gate.free()
	var view := WorldView.new()
	view._ready()
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var fleet_ := Fleet.parse(script.feed())
	var bodies := QueueBodies.new()
	bodies.place(fleet_.queues, 0.0)
	view.queues = fleet_.queues
	view.queue_bodies = bodies
	view.draw(World.new(), Vector3(0, 0, 80))
	var lane: WarpGate = view.gates["org-a/repo-a"]
	equal(float(lane._portal.get_shader_parameter("exposure")), WorldView.SHOW_EXPOSURE, "the view hands its gates the show's exposure")
	view.set_flat(true)
	equal([float(lane._portal.get_shader_parameter("exposure")), lane.flat], [1.0, true], "and flattens them with itself")
	view.free()

	TreeLayout.blend = 0.0


func test_the_gate_shrinks_to_one_glyph_among_the_rows_in_the_tree() -> void:
	check(is_equal_approx(WorldView.gate_size(WorldView.QUEUE_RADIUS, 0.0), WarpGate.SIZE), "the solar system: the gate at its full size")
	var row_radius := 0.5
	var tree := WorldView.gate_size(row_radius, 1.0)
	check(is_equal_approx(tree * WarpGate.EXTENT, row_radius), "the tree: the gate's half-width is the row's glyph radius: %s" % tree)
	check(tree < WarpGate.SIZE * row_radius / WorldView.QUEUE_RADIUS, "smaller than the radius' own blend alone would make it")
	var half := WorldView.gate_size(row_radius, 0.5)
	check(half > tree and half < WorldView.gate_size(row_radius, 0.0), "between, it is between")


func test_the_whole_gate_is_the_pick_target_its_pylons_portal_and_labels() -> void:
	TreeLayout.blend = GATES_SHOWN  # the gates are the tree's glyphs for the queues: they are not drawn in the solar system
	var at := QueueBodies.slot(0, 1)
	var frame := WarpGate.frame_at(at, WarpGate.SIZE)
	var gate := WarpGate.new()
	gate.place(at, 0.0, [], WarpGate.SIZE, Color.WHITE)
	check(gate.transform.is_equal_approx(frame), "frame_at is the frame place gives the gate")
	var points := WarpGate.extent_points(at, WarpGate.SIZE)
	var lowest := INF
	var highest := -INF
	var widest := 0.0
	for point in points:
		lowest = minf(lowest, point.y)
		highest = maxf(highest, point.y)
		widest = maxf(widest, absf((frame.affine_inverse() * point).x))
	check(is_equal_approx(lowest, at.y + WarpGate.NAME_AT * WarpGate.SIZE), "the box reaches down to the name: %s" % lowest)
	check(is_equal_approx(highest, at.y + WarpGate.TOP * WarpGate.SIZE + WarpGate.DEPTH_LIFT), "and up to the depth over the pylons: %s" % highest)
	check(widest >= WarpGate.PYLON_X, "and out to the pylons: %s" % widest)
	gate.free()
	# on screen: the spot of a queue carries a box that takes in the pylon caps and both labels
	var main: Node3D = load("res://src/main.gd").new()
	var rig := CameraRig.new()
	var root: Window = Engine.get_main_loop().root
	root.add_child(rig)
	var script: GDScript = load("res://tests/test_queue_card.gd")
	var fleet_ := Fleet.parse(script.feed())
	main.rig = rig
	main.queue_bodies.place(fleet_.queues, 0.0)
	var body: QueueBodies.Body = main.queue_bodies.bodies["org-a/repo-a"]
	var ring: Vector3 = body.position
	var outward := QueueBodies.outward_of(ring)
	rig.look_at_from_position(ring - outward * 40.0 + Vector3.UP * 6.0, ring, Vector3.UP)
	var spots: Array[Dictionary] = main._spots(false)
	var spot := {}
	for candidate in spots:
		if candidate["kind"] == "queue":
			spot = candidate
	check(spot.has("box"), "the queue's spot carries a box")
	var cap := rig.unproject_position(frame * Vector3(WarpGate.PYLON_X, WarpGate.TOP, 0.0))
	var name_at := rig.unproject_position(frame * Vector3(0.0, WarpGate.NAME_AT, 0.0))
	var depth_at := rig.unproject_position(frame * WarpGate.DEPTH_AT + Vector3.UP * WarpGate.DEPTH_LIFT)
	var hub: Vector2 = spot["center"]
	check(cap.distance_to(hub) > float(spot["radius"]) + Focus.REACH, "a pylon cap lies outside the hub's disc: %s vs %s r%s" % [cap, hub, spot["radius"]])
	for probe in [cap, name_at, depth_at, hub]:
		var hit := Focus.nearest(spots, probe)
		equal([hit.get("kind", ""), hit.get("id", "")], ["queue", "org-a/repo-a"], "a click at %s lands on the gate" % probe)
	var ship_spot := {}
	for candidate in spots:
		if candidate["kind"] == "ship" and candidate["id"] == "org-a/repo-a#43":
			ship_spot = candidate
	check(not ship_spot.is_empty() and Focus.nearest(spots, ship_spot["center"])["kind"] == "ship", "a ship in line is still its own target")
	equal(Focus.nearest(spots, Vector2(-500, -500)), {}, "off the gate: nothing")
	root.remove_child(rig)
	rig.free()
	main.free()


## The names of the box meshes under `node`, through every child.
static func _boxes(node: Node) -> Array:
	var found := []
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			found.append(child.name)
		found.append_array(_boxes(child))
	return found


static func _brightest(materials: Array[StandardMaterial3D]) -> int:
	var best := 0
	for index in materials.size():
		if materials[index].emission_energy_multiplier > materials[best].emission_energy_multiplier:
			best = index
	return best
	TreeLayout.blend = 0.0


func test_the_gates_mode_comes_from_the_consoles_autovon_state_for_its_repository() -> void:
	equal(QueueFacts.mode_of({}, true, "org-a/repo-a"), "", "no AUTOVON: the gate follows its entries")
	var autovon := {"enabled": true, "repo": "org-a/repo-a", "paused": false, "busy": "", "plan": {"ready": false}}
	equal(QueueFacts.mode_of(autovon, true, "org-a/repo-a"), "")
	equal(QueueFacts.mode_of(autovon, true, "org-b/repo-b"), "", "another repository's gate: untouched")
	autovon["paused"] = true
	equal(QueueFacts.mode_of(autovon, false, "org-a/repo-a"), "paused")
	autovon["plan"] = {"ready": true}
	equal(QueueFacts.mode_of(autovon, false, "org-a/repo-a"), "paused", "a plan ready while SAFE is not armed")
	equal(QueueFacts.mode_of(autovon, true, "org-a/repo-a"), "direct", "armed with a direct merge ready")
	autovon["busy"] = "mq_bump"
	equal(QueueFacts.mode_of(autovon, true, "org-a/repo-a"), "override", "a flash override running wins")


func test_a_ship_knows_its_speed_easing_in_warping_and_at_rest() -> void:
	var bodies := QueueBodies.new()
	var fleet_ := fleet()
	bodies.place(fleet_.queues, 0.0)
	var body: QueueBodies.Body = bodies.bodies["org-a/repo-a"]
	var head: QueueBodies.Ship = body.ships[int(fleet_.queues[0].entries[0]["number"])]
	bodies.tick(0.05)
	check(head.speed > 0.0, "easing into its slot: %s" % head.speed)
	for _i in 200:
		bodies.tick(0.05)
	check(head.speed < 0.01, "at rest in its slot: %s" % head.speed)
	head.fate = "warp"
	head.from = head.at
	head.progress = 0.0
	bodies.tick(0.05)
	bodies.tick(0.05)
	check(head.speed > 1.0, "a warp moves it: %s" % head.speed)
	var outward := body.outward()
	var along := (head.at - head.from).normalized()
	check(along.is_equal_approx(-outward), "straight at the hub along the gate's axis")


func test_the_depth_label_hangs_over_the_right_pylon_clear_of_the_lane() -> void:
	equal(WarpGate.DEPTH_AT, Vector3(WarpGate.PYLON_X, WarpGate.TOP, 0.0))
	var points := WarpGate.extent_points(Vector3(0.0, 17.0, -27.0), WarpGate.SIZE)
	var frame := WarpGate.frame_at(Vector3(0.0, 17.0, -27.0), WarpGate.SIZE)
	check(points[5].is_equal_approx(frame * WarpGate.DEPTH_AT + Vector3.UP * WarpGate.DEPTH_LIFT), "the hit box reaches the depth label where it hangs")

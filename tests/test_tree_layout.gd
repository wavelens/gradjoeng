# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func _reset() -> void:
	TreeLayout.clear()
	TreeLayout.blend = 0.0
	TreeLayout.unit = 0.08


func test_a_body_glides_between_its_orbit_and_its_row_and_one_without_a_row_fades() -> void:
	_reset()
	var orbit := Vector3(40.0, 0.0, 0.0)
	equal(TreeLayout.at("worker", "w1", orbit), orbit, "no tree: the orbit")
	TreeLayout.targets["worker:w1"] = Vector3(10.0, 2.0, 0.0)
	TreeLayout.blend = 1.0
	equal(TreeLayout.at("worker", "w1", orbit), Vector3(10.0, 2.0, 0.0), "the tree: the row's place")
	equal(TreeLayout.at("worker", "w2", orbit), orbit, "a body without a row keeps its orbit")
	equal(TreeLayout.alpha("worker", "w1"), 1.0)
	equal(TreeLayout.alpha("build", "e1/b1"), 0.0, "and fades out with the tree")
	equal(TreeLayout.dressing(), 0.0, "the rings and links are gone")
	TreeLayout.blend = 0.5
	equal(TreeLayout.at("worker", "w1", orbit), Vector3(25.0, 1.0, 0.0), "halfway: halfway (smoothstep is 0.5 at 0.5)")
	near(TreeLayout.alpha("build", "e1/b1"), 0.5)
	near(TreeLayout.radius("worker", 1.2), lerpf(1.2, 6.0 * 0.08, 0.5), 1e-6, "the radius glides from its own to its row's pixels")
	TreeLayout.blend = 0.25
	near(TreeLayout.eased(), 0.15625, 1e-6, "eased in")
	_reset()
	equal(TreeLayout.radius("evaluation", 0.36), 0.36, "no tree: its own radius")


func test_rows_glide_to_their_new_places_when_the_tree_reflows() -> void:
	_reset()
	TreeLayout.aim({"sun:": Vector2(40.0, 100.0), "worker:w1": Vector2(60.0, 115.0)})
	equal(TreeLayout.slots["sun:"], Vector2(40.0, 100.0), "a new row starts in its place")
	TreeLayout.aim({"sun:": Vector2(40.0, 100.0), "worker:w1": Vector2(60.0, 145.0)})
	equal(TreeLayout.slots["worker:w1"], Vector2(60.0, 115.0), "a known row is still where it was")
	TreeLayout.settle(TreeLayout.REFLOW * 10.0)
	near(TreeLayout.slots["worker:w1"].y, 145.0, 0.01, "and glides over")
	TreeLayout.aim({"sun:": Vector2(40.0, 100.0)})
	check(not TreeLayout.slots.has("worker:w1"), "a row that left is forgotten")
	_reset()


func test_the_rows_sit_at_a_fixed_pitch_indented_by_depth_with_an_edge_per_parent_and_child() -> void:
	var rows: Array[Dictionary] = [
		{"key": "sun:", "kind": "sun", "id": "", "depth": 0, "parent": "", "name": "s", "color": Color.WHITE, "facts": ""},
		{"key": "worker:w1", "kind": "worker", "id": "w1", "depth": 1, "parent": "sun:", "name": "w", "color": Color.WHITE, "facts": ""},
		{"key": "moon:m1", "kind": "moon", "id": "m1", "depth": 2, "parent": "worker:w1", "name": "m", "color": Color.WHITE, "facts": "", "size": FleetMoons.SIZE * InstanceSize.most()},
	]
	var placed := TreeLayout.place(rows, Rect2(0.0, 100.0, 600.0, 300.0))
	equal([placed["pitch"], placed["columns"], placed["dropped"]], [TreeLayout.PITCH_MAX, 1, 0])
	var left := 0.0
	equal(placed["slots"]["sun:"], Vector2(left + TreeLayout.LEFT + 7.0, 107.5), "the root's body at the top")
	equal(placed["slots"]["worker:w1"], Vector2(left + TreeLayout.LEFT + TreeLayout.INDENT + 6.0, 122.5), "indented once")
	equal(placed["slots"]["moon:m1"], Vector2(left + TreeLayout.LEFT + 2.0 * TreeLayout.INDENT + 5.5, 137.5), "twice, a big moon's radius")
	var edges: Array = placed["edges"]
	equal(edges.map(func(e: Dictionary) -> Array: return [e["parent"], e["child"], e["column"], e["local"]]), [["sun:", "worker:w1", 0, true], ["worker:w1", "moon:m1", 0, true]])
	equal([edges[0]["x"], edges[1]["x"]], [placed["slots"]["sun:"].x, placed["slots"]["worker:w1"].x], "each rail at its parent's body")
	equal(placed["top"], 100.0, "the room's top, where a continuing rail starts")
	equal(placed["rows"][1]["room"], left + TreeLayout.COLUMN_MAX - placed["slots"]["worker:w1"].x - 6.0 - TreeLayout.LABEL_GAP, "the label gets the rest of the column")


func test_a_row_whose_parent_is_in_an_earlier_column_keeps_its_edge_with_the_rail_coming_down_from_the_top() -> void:
	var rows: Array[Dictionary] = [{"key": "sun:", "kind": "sun", "id": "", "depth": 0, "parent": "", "name": "s", "color": Color.WHITE, "facts": ""}]
	for index in 40:
		rows.append({"key": "worker:w%d" % index, "kind": "worker", "id": "w%d" % index, "depth": 1, "parent": "sun:", "name": "w", "color": Color.WHITE, "facts": ""})
		rows.append({"key": "vm:v%d" % index, "kind": "vm", "id": "v%d" % index, "depth": 2, "parent": "worker:w%d" % index, "name": "v", "color": Color.WHITE, "facts": ""})
	var placed := TreeLayout.place(rows, Rect2(0.0, 50.0, 900.0, 300.0))
	equal([placed["columns"], placed["dropped"]], [3, 0], "81 rows in 300 px: three columns of 27")
	var edges: Array = placed["edges"]
	equal(edges.size(), 80, "every row but the root has its edge, whatever its column")
	var spilled: Dictionary = edges.filter(func(e: Dictionary) -> bool: return e["child"] == "worker:w13")[0]
	equal([spilled["column"], spilled["local"]], [1, false], "the first row of the second column hangs off the root in the first")
	equal(spilled["x"], 300.0 + TreeLayout.LEFT + 7.0, "its rail where the root would sit in that column")
	var within: Dictionary = edges.filter(func(e: Dictionary) -> bool: return e["child"] == "vm:v13")[0]
	equal([within["column"], within["local"], within["x"]], [1, true, placed["slots"]["worker:w13"].x], "its guest's edge is local to the column")
	equal(placed["top"], 50.0)
	var slots: Dictionary = placed["slots"]
	var radii := {}
	for row in placed["rows"]:
		radii[row["key"]] = row["radius"]
	var rails := TreeOverlay.rails_of(placed["edges"], slots, radii, placed["top"])
	equal(rails["sun:|0"], {"x": slots["sun:"].x, "from": slots["sun:"].y + 7.0 + TreeOverlay.EDGE_GAP, "to": slots["worker:w12"].y}, "in the root's column its rail runs from under it to its last child there")
	equal(rails["sun:|1"], {"x": 300.0 + TreeLayout.LEFT + 7.0, "from": 50.0, "to": slots["worker:w26"].y}, "in the next column the rail comes down from the top to the last child there")
	equal(rails["sun:|2"], {"x": 600.0 + TreeLayout.LEFT + 7.0, "from": 50.0, "to": slots["worker:w39"].y}, "and in the third")
	equal(rails["worker:w13|1"], {"x": slots["worker:w13"].x, "from": slots["worker:w13"].y + 6.0 + TreeOverlay.EDGE_GAP, "to": slots["vm:v13"].y}, "a parent in the column rails from under its body")
	check(not rails.has("worker:w13|0"), "no rail where a parent has no child")


func test_too_many_rows_tighten_the_pitch_then_open_columns_then_drop_the_tail() -> void:
	var rows: Array[Dictionary] = []
	for index in 30:
		rows.append({"key": "build:%d" % index, "kind": "build", "id": str(index), "depth": 1, "parent": "", "name": "b", "color": Color.WHITE, "facts": ""})
	var placed := TreeLayout.place(rows, Rect2(0.0, 0.0, 900.0, 360.0))
	equal([placed["pitch"], placed["columns"], placed["dropped"]], [12.0, 1, 0], "30 rows in 360 px: the pitch tightens to 12")
	for index in 70:
		rows.append({"key": "build:%d" % (30 + index), "kind": "build", "id": str(30 + index), "depth": 1, "parent": "", "name": "b", "color": Color.WHITE, "facts": ""})
	placed = TreeLayout.place(rows, Rect2(0.0, 0.0, 900.0, 300.0))
	equal([placed["pitch"], placed["columns"], placed["dropped"]], [TreeLayout.PITCH_MIN, 3, 19], "100 rows in 300 px: three columns of 27 at the tightest pitch, 19 dropped")
	equal(placed["slots"]["build:27"].x, placed["slots"]["build:0"].x + 300.0, "the second column starts a column's width over")
	equal(placed["slots"]["build:27"].y, placed["slots"]["build:0"].y, "at the top")
	equal(TreeLayout.capacity(Rect2(0.0, 0.0, 900.0, 300.0)), 81)


func test_the_rows_of_a_world_in_tree_order_with_the_builds_while_they_fit() -> void:
	_reset()
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.apply(Effects.EvaluationChanged.new("e1", "queued"))
	world.update(0.1)
	world.apply(Effects.EvaluationChanged.new("e2", "building"))
	for build in ["b1", "b2", "b3"]:
		world.apply(Effects.BuildChanged.new(build, "e2", "building"))
	world.update(0.1)
	var keys := func(rows: Array[Dictionary]) -> Array: return rows.map(func(row: Dictionary) -> String: return row["key"])
	var rows := TreeLayout.rows(world, Fleet.new(), null, 100)
	equal(keys.call(rows), ["sun:", "worker:w1", "evaluation:e2", "build:e2/b1", "build:e2/b2", "build:e2/b3", "evaluation:e1"], "the server, the worker, the evaluations newest first with their builds")
	equal(rows.map(func(row: Dictionary) -> int: return row["depth"]), [0, 1, 1, 2, 2, 2, 1])
	equal([rows[1]["parent"], rows[3]["parent"], rows[6]["parent"]], ["sun:", "evaluation:e2", "sun:"])
	equal(rows[0]["name"], Header.TITLE)
	equal(rows[2]["facts"], "building · 3 builds · 3 building")
	equal(rows[3]["facts"], "building")
	rows = TreeLayout.rows(world, Fleet.new(), null, 6)
	equal(keys.call(rows), ["sun:", "worker:w1", "evaluation:e2", "evaluation:e1"], "with room for six rows the builds go without")


func test_a_workers_facts_name_its_role_state_cpu_and_jobs() -> void:
	var worker := Bodies.Worker.new("w1", 0.0, 0.0)
	worker.cpu = 37.4
	equal(TreeLayout.worker_facts(worker, {"role": Topology.ROLE_DISPATCHER, "which": "x86"}, 3), "dispatches to x86 · cpu 37% · 3 jobs")
	equal(TreeLayout.worker_facts(worker, {"role": Topology.ROLE_EXEC_HOST, "which": ""}, 1), "exec host · cpu 37% · 1 job")
	worker.connected = false
	equal(TreeLayout.worker_facts(worker, {"role": "", "which": ""}, 0), "offline")


func test_a_label_cuts_its_facts_first_then_its_name() -> void:
	equal(TreeOverlay.fit("name", "facts here", 20), {"name": "name", "facts": "facts here"})
	equal(TreeOverlay.fit("name", "facts here and more", 14), {"name": "name", "facts": "facts h…"})
	equal(TreeOverlay.fit("name", "facts", 8), {"name": "name", "facts": ""}, "fewer than four glyphs left: no facts")
	equal(TreeOverlay.fit("longername", "facts", 6), {"name": "longe…", "facts": ""})
	equal(TreeOverlay.fit("name", "facts", 0), {"name": "", "facts": ""})


func test_a_rows_label_is_the_body_under_the_pointer_in_the_tree() -> void:
	_reset()
	var rows: Array[Dictionary] = [
		{"key": "sun:", "kind": "sun", "id": "", "depth": 0, "parent": "", "name": "Server", "color": Color.WHITE, "facts": "2 evaluations", "size": 0.0},
		{"key": "ship:org-a/repo-a#7", "kind": "ship", "id": "org-a/repo-a#7", "depth": 2, "parent": "sun:", "name": "#7 a title", "color": Color.WHITE, "facts": "merging · someone", "size": 0.0},
	]
	var placed := TreeLayout.place(rows, Rect2(0.0, 40.0, 600.0, 300.0))
	TreeLayout.aim(placed["slots"])
	var overlay := TreeOverlay.new()
	overlay.show_tree(placed, 0.0)
	var slot: Vector2 = placed["slots"]["ship:org-a/repo-a#7"]
	equal(overlay.row_at(slot), {}, "the tree not showing: nothing under the pointer")
	overlay.show_tree(placed, 1.0)
	equal(overlay.row_at(slot).get("id"), "org-a/repo-a#7", "the glyph")
	var on_label := slot + Vector2(float(TreeLayout.PIXELS["ship"]) + TreeLayout.LABEL_GAP + 30.0, 3.0)
	equal(overlay.row_at(on_label).get("id"), "org-a/repo-a#7", "the label, a little below the line")
	equal(overlay.row_at(on_label)["slot"], slot, "with the glyph's place")
	var right: float = overlay.row_at(on_label)["right"]
	check(right > on_label.x and right < slot.x + 400.0, "and where its text ends: %s" % right)
	var row_rect := Rect2(slot.x - 6.0, slot.y - 7.0, right - slot.x + 6.0, 14.0)
	var box := HoverBox.position_of(Vector2(120.0, 60.0), Rect2(slot - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), row_rect, Rect2(0.0, 0.0, 1280.0, 800.0))
	check(box.x >= right + HoverBox.GAP, "a box kept off the row lands past its text, so a click on the label still reaches it: %s" % box)
	equal(overlay.row_at(slot + Vector2(500.0, 0.0)), {}, "past the text: nothing")
	equal(overlay.row_at(Vector2(on_label.x, slot.y - float(placed["pitch"]))).get("id"), "", "the empty line above: nothing (the server's row is short)")
	var sun: Vector2 = placed["slots"]["sun:"]
	equal(overlay.row_at(sun + Vector2(20.0, 0.0)).get("kind"), "sun", "the server's label")
	overlay.free()
	_reset()


func test_the_fleet_hosts_nest_under_the_workers_they_orbit_and_the_rest_under_the_server() -> void:
	_reset()
	var world := World.new()
	for id in ["w1", "w2"]:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 320))
	world.apply(Effects.Names.new({"w1": "builder-x86-0", "w2": "builder-x86-1"}))
	var nodes := []
	for index in 3:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	nodes.append({"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "idle", "cpus_total": 16})
	var fleet := Fleet.parse({"nodes": nodes, "topology": {"dispatchers": {"x86": {"worker": "^builder-x86-"}}}})
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	moons.set_parents(fleet.topology.parents(world))
	moons.update(0.05, {"w1": Vector3(40, 0, 0), "w2": Vector3(-40, 0, 0)})
	var rows := TreeLayout.rows(world, fleet, moons, 100)
	equal(rows.map(func(row: Dictionary) -> String: return row["key"]), ["sun:", "worker:w1", "moon:x86-0", "moon:x86-2", "worker:w2", "moon:x86-1", "moon:arm-0"], "each worker with its share of the partition, the host without a worker under the server")
	equal(rows.map(func(row: Dictionary) -> int: return row["depth"]), [0, 1, 2, 2, 1, 2, 1])
	equal([rows[2]["parent"], rows[5]["parent"], rows[6]["parent"]], ["worker:w1", "worker:w2", "sun:"])
	check(str(rows[1]["facts"]).begins_with("dispatches to x86"), "%s" % rows[1]["facts"])
	equal(rows[6]["facts"], "idle · arm", "a host under the server names its partition")
	equal(rows[2]["facts"], "idle")


func test_the_rows_tell_the_nodes_an_evaluation_builds_on_and_the_overlay_gets_the_lit_links() -> void:
	_reset()
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320))
	world.apply(Effects.Names.new({"w1": "builder-x86-0"}))
	world.apply(Effects.EvaluationChanged.new("e1", "building"))
	world.update(0.1)
	var nodes := []
	for index in 5:
		nodes.append({"name": "x86-%d" % index, "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	var jobs := []
	for index in 5:
		jobs.append({"id": str(index), "name": "Nix Build - %d.drv" % index, "state": "running", "node": "x86-%d" % index, "evaluations": [{"id": "e1", "build": "b%d" % index, "name": "thing-%d" % index}]})
	var fleet := Fleet.parse({"nodes": nodes, "jobs": jobs, "topology": {"dispatchers": {"x86": {"worker": "^builder-x86-"}}}})
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	moons.set_parents(fleet.topology.parents(world))
	moons.update(0.05, {"w1": Vector3(40, 0, 0)})
	var links := BuildLinks.new()
	links.observe(fleet, world.evaluations, 0.0)
	var rows := TreeLayout.rows(world, fleet, moons, 100, links)
	var by_key := {}
	for row in rows:
		by_key[row["key"]] = row
	equal(by_key["evaluation:e1"]["facts"], "building · 0 builds · on x86-0, x86-1, x86-2 +2", "three nodes named, the rest counted")
	equal(by_key["moon:x86-0"]["facts"], "idle · 1 job · for 1 evaluation")
	equal(TreeLayout.rows(world, fleet, moons, 100)[2]["facts"], "idle · 1 job", "without links the facts are as before")
	equal(TreeLayout.on_nodes(PackedStringArray()), "")
	equal(TreeLayout.on_nodes(PackedStringArray(["a", "b"])), " · on a, b")
	equal(TreeLayout.link_lines(links, moons), [], "nothing lit: no lines")
	links.light(["e1"], [])
	var lines := TreeLayout.link_lines(links, moons)
	equal(lines.size(), 5)
	equal([lines[0]["from"], lines[0]["to"], lines[0]["color"]], ["evaluation:e1", "moon:x86-0", moons.color_of(moons.moons["x86-0"])])
	links.light([], ["x86-3"])
	equal(TreeLayout.link_lines(links, moons).map(func(line: Dictionary) -> String: return line["to"]), ["moon:x86-3"], "a lit node: its links alone")
	equal(TreeLayout.link_lines(null, moons), [])
	var overlay := TreeOverlay.new()
	overlay.show_links(lines)
	equal(overlay.links.size(), 5)
	overlay.free()
	_reset()

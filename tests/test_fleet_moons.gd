# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet(nodes: Array, jobs: Array = []) -> Fleet:
	return Fleet.parse({"nodes": nodes, "jobs": jobs})


func node(name: String, arch: String, state: String = "idle", cpus_alloc: int = 0, cpus_total: int = 16) -> Dictionary:
	return {"name": name, "arch": arch, "state": state, "cpus_alloc": cpus_alloc, "cpus_total": cpus_total}


func step(moons: FleetMoons, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		moons.update(dt)


func test_one_moon_per_host_on_its_pool_ring() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64"), node("arm-1", "aarch64"), node("arm-0", "aarch64")]), 0.0)
	equal(moons.moons.keys().size(), 3)
	equal(moons.pools, ["arm", "x86"], "named pools in alphabetical order")
	equal([moons.moons["arm-0"].ring, moons.moons["arm-1"].ring, moons.moons["x86-0"].ring], [0, 0, 1])
	near(absf(moons.moons["arm-1"].target - moons.moons["arm-0"].target), PI, 1e-4, "two moons share a ring half a turn apart")
	equal(moons.ordered().map(func(moon: FleetMoons.Moon) -> String: return moon.name), ["arm-0", "arm-1", "x86-0"])


func test_pool_rings_keep_their_order_once_seen() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64")]), 0.0)
	moons.observe(fleet([node("x86-0", "x86_64"), node("arm-0", "aarch64"), node("n1", "")]), 1.0)
	equal(moons.pools, ["x86", "arm", ""], "the first pool keeps the inner ring; the unknown pool goes last")
	equal(FleetMoons.pool_label("aarch64"), "arm")
	equal(FleetMoons.pool_label("x86_64"), "x86")
	equal(FleetMoons.pool_label("riscv"), "riscv")


func test_moons_glow_while_building_and_dim_when_idle() -> void:
	var moons := FleetMoons.new()
	var snapshot := fleet([node("arm-0", "aarch64", "allocated", 4), node("arm-1", "aarch64")], [{"id": "1", "state": "running", "node": "arm-0"}])
	moons.observe(snapshot, 0.0)
	equal(moons.moons["arm-0"].target_lit, 1.0, "a running job lights the moon")
	equal(moons.moons["arm-0"].jobs, 1)
	equal(moons.moons["arm-1"].target_lit, FleetMoons.IDLE_LIT, "an idle host is dim")
	equal(moons.lit_count(), 1)
	step(moons, 20.0)
	near(moons.moons["arm-0"].lit, 1.0, 1e-3)
	near(moons.moons["arm-1"].lit, FleetMoons.IDLE_LIT, 1e-3)
	var building := fleet([{"name": "arm-1", "arch": "aarch64", "state": "allocated", "building": ["zlib-1.3"], "building_kind": "live"}])
	moons.observe(building, 1.0)
	equal(moons.moons["arm-1"].target_lit, 1.0, "a live build lights the moon without a job in the feed")


func test_drained_moons_go_dark_and_down_moons_crack() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64", "draining"), node("x86-1", "x86_64", "down*"), node("x86-2", "x86_64", "idle")]), 0.0)
	equal([moons.moons["x86-0"].dark, moons.moons["x86-0"].cracked], [true, false])
	equal([moons.moons["x86-1"].dark, moons.moons["x86-1"].cracked], [false, true])
	equal([moons.moons["x86-2"].dark, moons.moons["x86-2"].cracked], [false, false])


func test_phase_is_the_allocated_share_unless_the_feed_reports_disk() -> void:
	var host := Fleet.Host.new()
	host.cpus_alloc = 4
	host.cpus_total = 16
	near(FleetMoons.phase_of(host), 0.25)
	host.disk_pct = 71
	near(FleetMoons.phase_of(host), 0.71, 1e-4, "the disk wins")
	host.cpus_total = 0
	host.disk_pct = -1
	near(FleetMoons.phase_of(host), 0.0)
	var parsed := Fleet.parse({"nodes": [{"name": "a", "disk_pct": 55}, {"name": "b"}, {"name": "c", "disk_pct": 140}]})
	equal([parsed.hosts[0].disk_pct, parsed.hosts[1].disk_pct, parsed.hosts[2].disk_pct], [55, -1, 100])


func test_moon_size_grows_with_cpus_within_bounds() -> void:
	near(FleetMoons.size_for(0), FleetMoons.SIZE, 1e-6, "a host that says no cpus: the moons' own size")
	check(FleetMoons.size_for(64) > FleetMoons.size_for(16) and FleetMoons.size_for(16) > FleetMoons.size_for(8), "more cpus, bigger moon")
	near(FleetMoons.size_for(100000), FleetMoons.SIZE * InstanceSize.most(), 1e-6)
	near(FleetMoons.size_for(1), FleetMoons.SIZE * InstanceSize.least(), 1e-6)


func test_a_host_gone_from_the_feed_fades_out() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("x86-0", "x86_64"), node("x86-1", "x86_64")]), 0.0)
	step(moons, FleetMoons.FADE + 0.5)
	near(moons.moons["x86-0"].alpha, 1.0)
	moons.select("x86-1")
	moons.observe(fleet([node("x86-0", "x86_64")]), 1.0)
	check(moons.moons["x86-1"].gone, "marked gone")
	equal(moons.selected, "x86-1", "the selection holds while the moon fades")
	step(moons, FleetMoons.FADE + 0.5)
	check(not moons.moons.has("x86-1"), "faded moon removed")
	equal(moons.selected, "", "the selection clears with the moon")
	moons.observe(fleet([node("x86-0", "x86_64"), node("x86-1", "x86_64")]), 2.0)
	check(moons.moons.has("x86-1") and not moons.moons["x86-1"].gone, "a returning host gets its moon back")


func test_moons_settle_onto_their_rings() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64"), node("x86-0", "x86_64")]), 0.0)
	step(moons, 10.0)
	var inner: FleetMoons.Moon = moons.moons["arm-0"]
	var outer: FleetMoons.Moon = moons.moons["x86-0"]
	near(inner.position.length(), FleetMoons.ring_radius(0), 1e-3, "the inner ring")
	near(outer.position.length(), FleetMoons.ring_radius(1), 1e-3, "the outer ring")
	check(absf(outer.position.y) > absf(inner.position.y) or absf(outer.position.y) < 1e-6 and absf(inner.position.y) < 1e-6, "the outer ring tilts more")
	check(FleetMoons.ring_radius(0) > World.SUN_RADIUS + 13.0 and FleetMoons.ring_radius(3) < World.WORKER_RING, "rings sit between the evaluation orbits and the worker ring")
	near(FleetMoons.place(0, 0.0, 0.0).x, FleetMoons.ring_radius(0))


func test_motes_circle_a_moon_per_running_job() -> void:
	var moon := FleetMoons.Moon.new()
	moon.size = 1.0
	moon.position = Vector3(5, 0, 0)
	equal(FleetMoons.motes(moon, 0.0).size(), 0)
	moon.jobs = 3
	var motes := FleetMoons.motes(moon, 0.0)
	equal(motes.size(), 3)
	for mote in motes:
		near(Vector2(mote.x - 5.0, mote.z).length(), 1.7, 1e-3, "a mote rides at 1.7 radii")
	moon.jobs = 50
	equal(FleetMoons.motes(moon, 0.0).size(), FleetMoons.MAX_MOTES)


func test_pool_colours_are_stable_and_distinct() -> void:
	equal(FleetMoons.pool_color("arm", 0), FleetMoons.POOL_COLORS["arm"])
	check(FleetMoons.pool_color("arm", 0) != FleetMoons.pool_color("x86", 1), "the two pools differ")
	equal(FleetMoons.pool_color("", 2), FleetMoons.UNKNOWN_COLOR)
	equal(FleetMoons.pool_color("riscv", 1), FleetMoons.SPARE_COLORS[1])
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64")]), 0.0)
	equal(moons.color_of(moons.moons["arm-0"]), FleetMoons.POOL_COLORS["arm"])


func test_select_by_name() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("arm-0", "aarch64")]), 0.0)
	equal(moons.select("arm-0"), "arm-0")
	equal(moons.select("nope"), "", "an unknown name clears the selection")


func test_the_nearest_mote_wins_over_its_moon() -> void:
	var spots: Array[Dictionary] = [
		{"center": Vector2(100, 100), "radius": 20.0, "moon": null, "job": null},
		{"center": Vector2(108, 100), "radius": 7.0, "moon": null, "job": "j1"},
		{"center": Vector2(300, 300), "radius": 7.0, "moon": null, "job": "j2"},
	]
	equal(MoonOverlay.nearest_spot(spots, Vector2(106, 100))["job"], "j1")
	equal(MoonOverlay.nearest_spot(spots, Vector2(90, 100))["job"], null, "the moon where no mote reaches")
	equal(MoonOverlay.nearest_spot(spots, Vector2(500, 500)), {})


func step_with(moons: FleetMoons, seconds: float, anchors: Dictionary, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		moons.update(dt, anchors)


func test_a_moon_orbits_the_worker_that_dispatches_into_its_partition() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": [
		{"name": "a-0", "arch": "x86_64", "partition": "pool-a", "state": "idle", "cpus_total": 4},
		{"name": "a-1", "arch": "x86_64", "partition": "pool-a", "state": "idle", "cpus_total": 4},
		{"name": "b-0", "arch": "aarch64", "partition": "pool-b", "state": "idle", "cpus_total": 4}]}), 0.0)
	moons.set_parents({"pool-a": "w1"})
	var anchor := Vector3(40.0, 0.0, 0.0)
	step_with(moons, FleetMoons.REPARENT + 2.0, {"w1": anchor})
	var a0: FleetMoons.Moon = moons.moons["a-0"]
	var a1: FleetMoons.Moon = moons.moons["a-1"]
	var b0: FleetMoons.Moon = moons.moons["b-0"]
	equal([a0.parent, a1.parent, b0.parent], ["w1", "w1", ""], "the partition's moons orbit its dispatcher, the other pool stays")
	equal([a0.blend, a1.blend, b0.blend], [1.0, 1.0, 0.0])
	equal([a0.slot, a1.slot, a0.siblings], [0, 1, 2])
	near(a0.position.distance_to(anchor), FleetMoons.local_radius(2), 0.05, "on the worker's orbit")
	near(a1.position.distance_to(anchor), FleetMoons.local_radius(2), 0.05)
	near((a0.position - anchor).angle_to(a1.position - anchor), PI, 0.05, "two moons share the orbit half a turn apart")
	near(b0.position.length(), FleetMoons.ring_radius(b0.ring), 0.05, "the pool ring at the centre")
	var rings := moons.rings()
	equal(rings.size(), 3, "a ring per pool and one around the worker")
	equal([rings[0]["alpha"], rings[1]["alpha"]], [1.0, 0.0], "the pool ring the moons left has faded")
	equal([rings[2]["centre"], rings[2]["radius"], rings[2]["alpha"]], [anchor, FleetMoons.local_radius(2), 1.0])
	moons.set_parents({"pool-a": "missing"})
	step_with(moons, FleetMoons.REPARENT + 2.0, {"w1": anchor})
	equal([a0.parent, a0.blend], ["", 0.0], "a dispatcher the view has no body for: back to the pool ring")
	near(a0.position.length(), FleetMoons.ring_radius(a0.ring), 0.05)
	equal(moons.rings().size(), 2)
	moons.set_parents({"x86": "w1"})
	moons.update(0.05, {"w1": anchor})
	equal(a0.parent, "w1", "a pool's dispatcher stands in when the partition has none")
	moons.update(0.05, {})
	equal(a0.parent, "", "no anchor, no orbit")


func test_a_workers_orbit_is_wide_grows_with_its_moons_and_keeps_clear_of_the_next_worker() -> void:
	near(FleetMoons.local_radius(1), FleetMoons.LOCAL_BASE + FleetMoons.LOCAL_GAP, 1e-6, "one moon: the base plus a gap")
	near(FleetMoons.local_radius(12), FleetMoons.LOCAL_BASE + 12.0 * FleetMoons.LOCAL_GAP, 1e-6, "twelve moons: wider")
	check(FleetMoons.local_radius(12) >= 14.0, "a twelve-node orbit is clearly larger than the old 5-unit one")
	near(FleetMoons.local_radius(12, 20.0), 20.0 * FleetMoons.LOCAL_ROOM, 1e-6, "a neighbour 20 away caps the orbit at its share of the gap")
	check(FleetMoons.local_radius(12, 20.0) < FleetMoons.local_radius(12), "the cap bites")
	equal(FleetMoons.nearest_other({"w-a": Vector3(40, 0, 0), "w-b": Vector3(40, 0, 20), "w-c": Vector3(-40, 0, 0)}, "w-a"), 20.0)
	equal(FleetMoons.nearest_other({"w-a": Vector3(40, 0, 0)}, "w-a"), INF, "alone: no cap")
	var nodes := []
	for index in 12:
		nodes.append({"name": "a-%d" % index, "arch": "aarch64", "partition": "arm", "state": "idle", "cpus_total": 4})
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes}), 0.0)
	moons.set_parents({"arm": "w-a"})
	var anchors := {"w-a": Vector3(40, 0, 0), "w-b": Vector3(40, 0, 20)}
	step_with(moons, FleetMoons.REPARENT + 2.0, anchors)
	var expected := FleetMoons.local_radius(12, 20.0)
	for index in 12:
		var moon: FleetMoons.Moon = moons.moons["a-%d" % index]
		equal([moon.parent, moon.siblings], ["w-a", 12])
		near(moon.room, 20.0, 1e-6)
		near(moon.position.distance_to(anchors["w-a"]), expected, 0.05, "a-%d on the capped orbit" % index)
		check(moon.position.distance_to(anchors["w-b"]) > expected, "a-%d stays clear of the next worker" % index)
	var family := moons.rings().filter(func(ring: Dictionary) -> bool: return ring["centre"] == anchors["w-a"])
	equal(family.size(), 1)
	near(family[0]["radius"], expected, 1e-6, "the drawn ring matches")


func test_moons_dim_to_the_feeds_dim_while_it_is_stale_and_come_back() -> void:
	var moons := FleetMoons.new()
	moons.observe(fleet([node("a", "x86_64")]), 0.0)
	step(moons, 4.0)
	near(moons.moons["a"].alpha, 1.0, 0.01)
	moons.dim = FleetHealth.DIM
	step(moons, 4.0)
	near(moons.moons["a"].alpha, FleetHealth.DIM, 0.01, "the moon settles at the dim")
	moons.dim = 1.0
	step(moons, 4.0)
	near(moons.moons["a"].alpha, 1.0, 0.01, "and comes back")


func test_a_crowd_shares_its_ring_in_shells_and_shrinks_when_its_room_runs_out() -> void:
	var one := FleetMoons.shells(1, 24.0, 35.0)
	equal([one["scale"], one["radii"], one["counts"]], [1.0, [24.0], PackedInt32Array([1])], "one moon, one shell at the base")
	equal(FleetMoons.shells(0, 24.0, 35.0)["radii"], [], "no moon, no shell")
	var sixteen := FleetMoons.shells(16, 24.0, 35.0)
	equal([sixteen["radii"].size(), sixteen["scale"]], [1, 1.0], "sixteen fit one ring of radius 24")
	var sixty_four := FleetMoons.shells(64, 24.0, 35.0)
	equal([sixty_four["radii"].size(), sixty_four["scale"]], [2, 1.0], "sixty-four take two shells at full size")
	near(sixty_four["radii"][1], 24.0 + FleetMoons.SHELL_GAP, 1e-5, "the next shell a gap out")
	equal(sixty_four["counts"][0], floori(TAU * 24.0 / FleetMoons.SPACING), "the inner shell is filled first")
	equal(sixty_four["counts"][0] + sixty_four["counts"][1], 64)
	var many := FleetMoons.shells(128, 24.0, 35.0)
	check(many["radii"].size() >= 3 and many["radii"][many["radii"].size() - 1] <= 35.0, "128 stay inside the pool limit")
	var total := 0
	for count in many["counts"]:
		total += count
	equal(total, 128)
	equal(FleetMoons.shell_of(sixty_four, 0), [0, 0, sixty_four["counts"][0]])
	equal(FleetMoons.shell_of(sixty_four, 63), [1, 63 - sixty_four["counts"][0], sixty_four["counts"][1]])
	near(FleetMoons.outer_radius(sixty_four, 24.0), sixty_four["radii"][1])
	near(FleetMoons.outer_radius(FleetMoons.shells(0, 24.0), 24.0), 24.0)
	var tight := FleetMoons.shells(64, 24.0, 25.0)
	check(tight["scale"] < 1.0, "a crowd with no room shrinks")
	check(tight["scale"] >= FleetMoons.SCALE_MIN)
	var hopeless := FleetMoons.shells(400, 8.0, 8.4)
	near(hopeless["scale"], FleetMoons.SCALE_MIN, 1e-6, "never below the floor: the shells overflow instead")
	total = 0
	for count in hopeless["counts"]:
		total += count
	equal(total, 400)


func test_a_workers_orbit_keeps_one_shell_while_it_fits_and_shells_up_in_a_crowd() -> void:
	var twelve := FleetMoons.local_shells(12, 20.0)
	equal(twelve["radii"].size(), 1, "twelve moons: the one capped orbit as before")
	near(twelve["radii"][0], FleetMoons.local_radius(12, 20.0), 1e-6)
	var two := FleetMoons.local_shells(2)
	near(two["radii"][0], FleetMoons.local_radius(2), 1e-6, "alone: the base plus a gap per moon")
	var crowd := FleetMoons.local_shells(62, 40.0)
	var limit := 40.0 * FleetMoons.LOCAL_ROOM
	check(crowd["radii"].size() > 1, "sixty-two moons take several shells")
	near(crowd["radii"][0], FleetMoons.LOCAL_BASE, 1e-6, "from the base out")
	check(crowd["radii"][crowd["radii"].size() - 1] <= limit + 1e-6, "inside the worker's share of the room")
	check(crowd["scale"] < 1.0 and crowd["scale"] > FleetMoons.SCALE_MIN, "shrunk a little, not to the floor: scale %.2f" % crowd["scale"])
	var total := 0
	for count in crowd["counts"]:
		total += count
	equal(total, 62)
	var huge := FleetMoons.local_shells(128, 40.0)
	check(huge["radii"][huge["radii"].size() - 1] <= limit + 1e-6, "128 moons still inside the room")
	check(huge["scale"] >= FleetMoons.SCALE_MIN)


func nodes_named(count: int, prefix: String, arch: String, partition: String) -> Array:
	var nodes := []
	for index in count:
		nodes.append({"name": "%s-%d" % [prefix, index], "arch": arch, "partition": partition, "state": "idle", "cpus_total": 16})
	return nodes


func closest_pair(positions: Array) -> float:
	var closest := INF
	for a in positions.size():
		for b in range(a + 1, positions.size()):
			closest = minf(closest, positions[a].distance_to(positions[b]))
	return closest


func test_sixty_four_moons_on_a_pool_ring_keep_apart_on_two_shells() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(64, "x86", "x86_64", "x86") + nodes_named(1, "arm", "aarch64", "arm")}), 0.0)
	step(moons, 12.0)
	equal(moons.pools, ["arm", "x86"])
	equal(moons.pool_shells[1]["radii"].size(), 2, "the x86 pool takes two shells")
	near(moons.pool_shells[1]["base"], FleetMoons.ring_radius(1), 1e-6, "after the arm ring")
	var positions := []
	var radii := {}
	for index in 64:
		var moon: FleetMoons.Moon = moons.moons["x86-%d" % index]
		positions.append(moon.position)
		radii[moon.pool_shell] = moon.pool_radius
		near(moon.position.length(), moon.pool_radius, 0.05, "x86-%d rides its shell" % index)
	equal(radii.keys().size(), 2)
	check(closest_pair(positions) > 2.4, "no two moons closer than 2.4 units: %.2f" % closest_pair(positions))
	var rings := moons.rings().filter(func(ring: Dictionary) -> bool: return ring["centre"] == Vector3.ZERO)
	equal(rings.size(), 3, "a drawn ring per pool shell")


func test_a_crowd_around_a_worker_takes_shells_inside_its_room_and_shrinks() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(64, "x86", "x86_64", "x86")}), 0.0)
	moons.set_parents({"x86": "w-a"})
	var anchors := {"w-a": Vector3(40, 0, 0), "w-b": Vector3(40, 0, 40)}
	step_with(moons, FleetMoons.REPARENT + 4.0, anchors)
	var limit := 40.0 * FleetMoons.LOCAL_ROOM
	var positions := []
	var shells := {}
	for index in 64:
		var moon: FleetMoons.Moon = moons.moons["x86-%d" % index]
		positions.append(moon.position)
		shells[moon.shell] = true
		check(moon.position.distance_to(anchors["w-a"]) <= limit + 0.1, "x86-%d inside the room" % index)
		check(moon.position.distance_to(anchors["w-b"]) > limit, "x86-%d clear of the next worker" % index)
		near(moon.scale, moon.target_scale, 0.02, "the scale settled")
		check(moon.scale < 1.0 and moon.scale > FleetMoons.SCALE_MIN, "a smaller moon in the crowd")
	check(shells.size() > 1, "several shells")
	check(closest_pair(positions) > 1.5, "the shells keep the moons apart: %.2f" % closest_pair(positions))
	var family := moons.rings().filter(func(ring: Dictionary) -> bool: return ring["centre"] == anchors["w-a"])
	equal(family.size(), shells.size(), "a drawn ring per shell")
	check(FleetMoons.motes(moons.moons["x86-0"], 0.0).is_empty())


func test_names_show_in_a_small_crowd_and_only_for_the_busy_hovered_or_selected_in_a_big_one() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(3, "a", "aarch64", "arm")}), 0.0)
	check(moons.labelled(moons.moons["a-0"]), "three moons: every name")
	equal(moons.crowd_of(moons.moons["a-0"]), 3)
	var big := FleetMoons.new()
	var nodes := nodes_named(40, "x86", "x86_64", "x86")
	nodes[5]["state"] = "allocated"
	nodes[5]["cpus_alloc"] = 16
	big.observe(Fleet.parse({"nodes": nodes, "jobs": [{"id": "1", "state": "running", "node": "x86-5"}]}), 0.0)
	step(big, 10.0)
	check(not big.labelled(big.moons["x86-0"]), "forty moons: an idle one is nameless")
	check(big.labelled(big.moons["x86-5"]), "the busy one keeps its name")
	big.hovered = "x86-0"
	check(big.labelled(big.moons["x86-0"]), "hovered: named")
	big.hovered = ""
	big.select("x86-1")
	check(big.labelled(big.moons["x86-1"]), "selected: named")
	check(not big.labelled(big.moons["x86-2"]))


func job_dict(id: String, node: String, extra: Dictionary = {}) -> Dictionary:
	var job := {"id": id, "state": "running", "node": node}
	job.merge(extra)
	return job


func share_of(shares: PackedFloat32Array, state: String) -> float:
	return shares[FleetMoons.ACTIVITY_ORDER.find(state)]


func test_the_activity_ring_splits_a_host_by_what_its_jobs_do() -> void:
	var idle := Fleet.parse({"nodes": [node("a", "x86_64")]})
	var shares := FleetMoons.activity_shares(idle.hosts[0], [])
	equal(shares.size(), FleetMoons.ACTIVITY_ORDER.size())
	near(share_of(shares, "idle"), 1.0, 1e-6, "an idle host: all idle")
	var down := Fleet.parse({"nodes": [node("a", "x86_64", "down*")]})
	near(share_of(FleetMoons.activity_shares(down.hosts[0], []), "down"), 1.0, 1e-6, "a down host: all down")
	var drained := Fleet.parse({"nodes": [node("a", "x86_64", "drained")]})
	near(share_of(FleetMoons.activity_shares(drained.hosts[0], []), "drain"), 1.0, 1e-6, "a drained host: all draining")
	var busy := Fleet.parse({"nodes": [node("a", "x86_64", "mixed", 8, 16)], "jobs": [
		job_dict("1", "a", {"building": ["zlib-1.3"], "building_kind": "live"}),
		job_dict("2", "a", {"activity": "fetching: foo", "activity_kind": "fetching"})]})
	shares = FleetMoons.activity_shares(busy.hosts[0], busy.jobs_on(busy.hosts[0]))
	near(share_of(shares, "building"), 0.25, 1e-6, "half the cpus, two jobs: a quarter each")
	near(share_of(shares, "fetching"), 0.25, 1e-6)
	near(share_of(shares, "idle"), 0.5, 1e-6)
	var total := 0.0
	for share in shares:
		total += share
	near(total, 1.0, 1e-6, "the arcs close the ring")
	var kinds := Fleet.parse({"nodes": [node("a", "x86_64", "allocated", 16, 16)], "jobs": [
		job_dict("1", "a", {"activity_kind": "uploading", "activity": "copying path: x"}), job_dict("2", "a", {"activity_kind": "copying", "activity": "copying in: y"}),
		job_dict("3", "a", {"activity_kind": "waiting", "activity": "waiting for its output"}), job_dict("4", "a", {"activity_kind": "error", "activity": "error: boom"}),
		job_dict("5", "a", {"activity_kind": "substituting", "activity": "substituting: z"}), job_dict("6", "a", {})]})
	shares = FleetMoons.activity_shares(kinds.hosts[0], kinds.jobs_on(kinds.hosts[0]))
	for state in ["uploading", "copying", "waiting", "failed", "fetching", "running"]:
		near(share_of(shares, state), 1.0 / 6.0, 1e-6, "%s takes a sixth" % state)
	near(share_of(shares, "idle"), 0.0, 1e-6)
	var unattributed := Fleet.parse({"nodes": [{"name": "a", "arch": "x86_64", "state": "allocated", "cpus_alloc": 4, "cpus_total": 16, "building": ["zlib-1.3"], "building_kind": "live"}]})
	shares = FleetMoons.activity_shares(unattributed.hosts[0], [])
	near(share_of(shares, "building"), 0.5, 1e-6, "a live build without a job in the feed: building, half at the least")
	var quiet := Fleet.parse({"nodes": [node("a", "x86_64", "allocated", 0, 16)], "jobs": [job_dict("1", "a")]})
	shares = FleetMoons.activity_shares(quiet.hosts[0], quiet.jobs_on(quiet.hosts[0]))
	near(share_of(shares, "running"), 0.5, 1e-6, "a job with no allocation reported: running, half")
	var moons := FleetMoons.new()
	moons.observe(busy, 0.0)
	near(share_of(moons.moons["a"].shares, "building"), 0.25, 1e-6, "the moon carries its host's shares")


func test_the_ring_shader_reads_the_shares_as_a_row_of_bytes() -> void:
	var shares := PackedFloat32Array([0.25, 0.0, 0.25, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0])
	var row := FleetMoons.pack_activity(shares, 0.5)
	equal(row.size(), FleetMoons.ROW_BYTES, "one row of the facts texture")
	equal(Array(row.slice(0, 10)), [64, 0, 64, 0, 0, 0, 128, 0, 0, 0], "the ten shares as bytes: building and fetching a quarter each, idle a half")
	equal(row[FleetMoons.FLASH_BYTE], 128, "then the flash as a byte")
	equal(Array(row.slice(11)), [0, 0, 0, 0, 0], "the rest spare")
	equal(Array(FleetMoons.pack_activity(PackedFloat32Array([2.0, -1.0]), 3.0).slice(0, 11)), [255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255], "short shares padded, every byte clamped")
	var legend := FleetMoons.activity_legend(shares)
	equal(legend.map(func(arc: Dictionary) -> String: return arc["state"]), ["idle", "building", "fetching"], "by share, ties in the ring's order, the empty ones left out")
	equal(legend[0]["word"], "idle")
	equal(legend[1]["color"], FleetMoons.ACTIVITY_COLORS["building"])
	equal(FleetMoons.activity_legend(PackedFloat32Array()), [])
	check(FleetMoons.ACTIVITY_COLORS.keys().size() == FleetMoons.ACTIVITY_ORDER.size() and FleetMoons.ACTIVITY_WORDS.keys().size() == FleetMoons.ACTIVITY_ORDER.size())


func test_the_crowd_and_the_packed_ring_are_kept_per_moon() -> void:
	var moons := FleetMoons.new()
	var nodes := nodes_named(20, "x86", "x86_64", "x86")
	nodes[3]["state"] = "allocated"
	nodes[3]["cpus_alloc"] = 16
	moons.observe(Fleet.parse({"nodes": nodes, "jobs": [{"id": "1", "state": "running", "node": "x86-3"}]}), 0.0)
	equal(moons.crowd_of(moons.moons["x86-0"]), 20, "after observe: the pool's count")
	var busy: FleetMoons.Moon = moons.moons["x86-3"]
	equal(FleetMoons.packed_of(busy), FleetMoons.pack_activity(busy.shares, busy.flash), "packed_of is pack_activity with the flash")
	check(not busy.packed.is_empty(), "and the shares stay packed")
	busy.flash = 0.0
	equal(FleetMoons.packed_of(busy), FleetMoons.pack_activity(busy.shares, 0.0), "the flash byte follows the flash")
	moons.set_parents({"x86": "w-a"})
	step_with(moons, 10.0, {"w-a": Vector3(30, 0, 0)})
	equal(moons.crowd_of(moons.moons["x86-0"]), 20, "orbiting one worker: the family's count")
	moons.observe(Fleet.parse({"nodes": nodes.slice(0, 5)}), 20.0)
	step_with(moons, 10.0, {"w-a": Vector3(30, 0, 0)})
	equal(moons.crowd_of(moons.moons["x86-0"]), 5, "the crowd follows the fleet")
	check(moons.moons["x86-3"].packed.is_empty(), "a changed ring (the job is gone) is packed again on the next ask")
	equal(moons.rings(), moons.rings(), "rings() answers the same between updates")


func test_the_moons_extent_follows_their_layouts_targets() -> void:
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(8, "x86", "x86_64", "x86")}), 0.0)
	near(moons.extent(), FleetMoons.RING_BASE + 1.5, 1e-5, "one pool ring: its radius plus the reach")
	moons.set_parents({"x86": "w-a"})
	var anchors := {"w-a": Vector3(40.0, 0.0, 0.0), "w-b": Vector3(-40.0, 0.0, 0.0)}
	step_with(moons, 1.0, anchors)
	var orbit: float = moons.moons["x86-0"].radius
	near(moons.extent(), 40.0 + orbit + 1.5, 1e-5, "orbiting a worker: its anchor plus the orbit shell, before the moons have moved there")
	equal(FleetMoons.new().extent(), 0.0, "no moons, no reach")


func test_several_workers_of_one_partition_share_its_moons_by_their_numbers() -> void:
	var moons := FleetMoons.new()
	var nodes := nodes_named(10, "x86", "x86_64", "x86")
	nodes.append({"name": "spare", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	nodes.append({"name": "extra", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_total": 16})
	moons.observe(Fleet.parse({"nodes": nodes}), 0.0)
	equal([FleetMoons.ordinal_of("x86-12"), FleetMoons.ordinal_of("node7"), FleetMoons.ordinal_of("spare"), FleetMoons.ordinal_of("")], [12, 7, -1, -1])
	moons.set_parents({"x86": ["w-0", "w-1", "w-2"]})
	equal(moons.parent_count(), 3)
	equal(moons.dispatchers_of(moons.moons["x86-0"]), ["w-0", "w-1", "w-2"])
	var anchors := {"w-0": Vector3(40, 0, 0), "w-1": Vector3(-20, 0, 34.64), "w-2": Vector3(-20, 0, -34.64)}
	step_with(moons, FleetMoons.REPARENT + 2.0, anchors)
	var parents := func(names: Array) -> Array: return names.map(func(name: String) -> String: return moons.moons[name].parent)
	equal(parents.call(["x86-0", "x86-1", "x86-2", "x86-3", "x86-9"]), ["w-0", "w-1", "w-2", "w-0", "w-0"], "a host keeps the worker its number picks")
	equal(parents.call(["extra", "spare"]), ["w-0", "w-1"], "the hosts without a number take their turns in name order")
	equal([moons.moons["x86-0"].siblings, moons.moons["x86-1"].siblings, moons.moons["x86-2"].siblings], [5, 4, 3], "the shares: 0 3 6 9 extra · 1 4 7 spare · 2 5 8")
	equal(moons.dispatcher_of(moons.moons["x86-4"]), "w-1")
	for name in ["x86-4", "spare"]:
		var moon: FleetMoons.Moon = moons.moons[name]
		near(moon.position.distance_to(anchors["w-1"]), moon.radius, 0.05, "%s on its worker's orbit" % name)
		equal(moon.blend, 1.0)
	var families := moons.rings().filter(func(ring: Dictionary) -> bool: return ring["centre"] != Vector3.ZERO)
	equal(families.size(), 3, "a drawn orbit per worker")
	moons.set_parents({"x86": ["w-0", "w-2"]})
	step_with(moons, FleetMoons.REPARENT + 2.0, {"w-0": anchors["w-0"], "w-2": anchors["w-2"]})
	equal(parents.call(["x86-1", "x86-4", "x86-2"]), ["w-2", "w-0", "w-0"], "a worker gone: the rest share its moons")
	moons.set_parents({"x86": ["w-0", "w-1", "w-2"]})
	moons.update(0.05, {"w-0": anchors["w-0"], "w-2": anchors["w-2"]})
	equal(parents.call(["x86-1", "x86-4"]), ["w-2", "w-0"], "a worker the view has no body for yet: the others take its share")
	moons.set_parents({})
	step_with(moons, FleetMoons.REPARENT + 2.0, anchors)
	equal([moons.moons["x86-0"].parent, moons.moons["x86-0"].blend, moons.parent_count()], ["", 0.0, 0], "no worker: the pool ring around the server")
	near(moons.moons["x86-0"].position.length(), moons.moons["x86-0"].pool_radius, 0.05)
	moons.set_parents({"x86": "w-1"})
	moons.update(0.05, anchors)
	equal(parents.call(["x86-0", "x86-1"]), ["w-1", "w-1"], "one id still reads as a list of one")


func test_a_large_fleet_nests_under_its_workers_inside_the_cameras_reach() -> void:
	var anchors := {}
	var x86_workers: Array[String] = []
	for index in 12:
		var a := index * TAU / 12.0
		anchors["w-%d" % index] = Vector3(cos(a), 0.0, sin(a)) * World.WORKER_RING
		if index < 10:
			x86_workers.append("w-%d" % index)
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(100, "x86", "x86_64", "x86") + nodes_named(8, "arm", "aarch64", "arm") + nodes_named(4, "gpu", "x86_64", "gpu")}), 0.0)
	moons.set_parents({"x86": x86_workers, "arm": ["w-10"], "gpu": ["w-11"]})
	step_with(moons, FleetMoons.REPARENT + 4.0, anchors)
	var families := {}
	var positions := []
	var room := FleetMoons.nearest_other(anchors, "w-0")
	var limit := room * FleetMoons.LOCAL_ROOM
	for moon in moons.moons.values():
		families[moon.parent] = families.get(moon.parent, 0) + 1
		positions.append(moon.position)
		check(moon.position.distance_to(anchors[moon.parent]) <= limit + 0.1, "%s inside its worker's room" % moon.name)
		for other in anchors:
			if other != moon.parent:
				check(moon.position.distance_to(anchors[other]) > limit, "%s clear of %s" % [moon.name, other])
	equal(families.size(), 12, "every worker holds a family")
	for index in 10:
		equal(families["w-%d" % index], 10, "ten x86 nodes on each x86 worker")
	equal([families["w-10"], families["w-11"]], [8, 4])
	equal(moons.crowd_of(moons.moons["x86-0"]), 10, "a family of ten: every name shows")
	check(moons.labelled(moons.moons["x86-0"]))
	check(closest_pair(positions) > 1.5, "no two moons on top of each other: %.2f" % closest_pair(positions))
	near(moons.extent(), World.WORKER_RING + limit + 1.5, 0.5, "the reach: the worker ring plus a family's capped orbit")
	check(moons.extent() < World.WORKER_RING * 1.5, "well inside the camera's reach")
	for ring in moons.rings():
		if ring["centre"] == Vector3.ZERO:
			near(ring["alpha"], 0.0, 1e-6, "the pool rings at the centre have faded")
	equal(moons.fit_key().slice(0, 3), [FleetMoons.count_band(112), 3, 12], "the fit key: the band, three labels, twelve workers")


func reach_of(moon: FleetMoons.Moon) -> float:
	return moon.size * moon.scale * WorldView.ACTIVITY_REACH


func test_at_the_production_scale_the_families_keep_clear_of_each_other_and_of_the_evaluations() -> void:
	var workers := 12
	var ring := World.ring_for(workers)
	var anchors := {}
	var x86_workers: Array[String] = []
	for index in workers:
		var a := index * TAU / workers
		anchors["w-%d" % index] = Vector3(cos(a), 0.0, sin(a)) * ring
		if index < 10:
			x86_workers.append("w-%d" % index)
	var moons := FleetMoons.new()
	moons.worker_ring = ring
	moons.observe(Fleet.parse({"nodes": nodes_named(100, "x86", "x86_64", "x86") + nodes_named(8, "arm", "aarch64", "arm") + nodes_named(4, "gpu", "x86_64", "gpu")}), 0.0)
	moons.set_parents({"x86": x86_workers, "arm": ["w-10"], "gpu": ["w-11"]})
	step_with(moons, FleetMoons.REPARENT + 4.0, anchors)
	var room := FleetMoons.room_of(ring, workers)
	near(room, World.WORKER_PITCH, 1e-6, "the room between neighbours is the pitch")
	var list := moons.moons.values()
	for moon in list:
		near(moon.scale, 1.0, 1e-6, "%s keeps its size: a family of ten fits one shell" % moon.name)
		check(moon.position.distance_to(anchors[moon.parent]) <= FleetMoons.family_reach(ring, workers, moon.siblings) + 0.1, "%s on its family's orbit" % moon.name)
		check(moon.position.distance_to(anchors[moon.parent]) > World.WORKER_ORBIT_MAX + reach_of(moon), "%s clear of its worker's own satellites" % moon.name)
		check(moon.position.length() > World.EVAL_ORBIT + World.EVAL_LANE * (World.EVAL_LANES - 1) + World.BUILD_ORBIT + 2.0, "%s clear of the evaluation orbits" % moon.name)
	var closest := INF
	for a in list.size():
		for b in range(a + 1, list.size()):
			if list[a].parent != list[b].parent:
				closest = minf(closest, list[a].position.distance_to(list[b].position) - reach_of(list[a]) - reach_of(list[b]))
	check(closest > 0.5, "no two activity rings of different families touch: %.2f to spare" % closest)
	near(moons.extent_at(ring, workers), ring + FleetMoons.family_reach(ring, workers, 10) + 1.5, 1e-4, "the reach for the camera: the ring plus the biggest family's orbit")
	near(moons.extent(), moons.extent_at(ring, workers), 0.5, "which is where the moons are once settled")
	equal(moons.biggest_family(), 10)


func test_at_the_small_scale_a_handful_of_moons_sit_wide_of_their_workers() -> void:
	var anchors := {"w-x86": Vector3(World.WORKER_RING, 0, 0), "w-arm": Vector3(-World.WORKER_RING, 0, 0)}
	var moons := FleetMoons.new()
	moons.observe(Fleet.parse({"nodes": nodes_named(2, "x86", "x86_64", "x86") + nodes_named(2, "arm", "aarch64", "arm")}), 0.0)
	moons.set_parents({"x86": ["w-x86"], "arm": ["w-arm"]})
	step_with(moons, FleetMoons.REPARENT + 2.0, anchors)
	for moon in moons.moons.values():
		near(moon.position.distance_to(anchors[moon.parent]), FleetMoons.local_radius(2), 0.05, "%s on a wide orbit of two" % moon.name)
		check(moon.position.distance_to(anchors[moon.parent]) > World.WORKER_ORBIT_MAX + reach_of(moon) + 1.0, "%s well clear of its worker" % moon.name)
	near((moons.moons["x86-0"].position - anchors["w-x86"]).angle_to(moons.moons["x86-1"].position - anchors["w-x86"]), PI, 0.05, "the pair half a turn apart")
	equal(FleetMoons.room_of(World.WORKER_RING, 1), INF, "one worker: no neighbour to make room for")
	near(FleetMoons.family_reach(World.WORKER_RING, 2, 2), FleetMoons.local_radius(2), 1e-6)
	near(moons.extent_at(World.WORKER_RING, 2), World.WORKER_RING + FleetMoons.local_radius(2) + 1.5, 1e-4)
	moons.worker_ring = 60.0
	near(moons.pool_limit(), 60.0 - FleetMoons.POOL_MARGIN, 1e-6, "the pool rings stay inside the workers' ring")
	equal(FleetMoons.new().extent_at(World.WORKER_RING, 2), 0.0, "no moons, no reach")


func test_draining_is_told_from_fetching_by_hue_and_by_its_hatch() -> void:
	var drain: Color = FleetMoons.ACTIVITY_COLORS["drain"]
	var fetching: Color = FleetMoons.ACTIVITY_COLORS["fetching"]
	check(absf(drain.h - fetching.h) * 360.0 >= 30.0, "draining and fetching are a clear hue apart: %.0f against %.0f degrees" % [drain.h * 360.0, fetching.h * 360.0])
	equal(Palette.FLEET["drain"], drain, "a draining node's tile wears the same colour as its ring")
	check(Palette.FLEET["drain"] != Palette.STATES.get("fetching", Color.BLACK), "and no longer the very orange of fetching")
	for state in FleetMoons.ACTIVITY_ORDER:
		if state in ["drain", "down", "failed", "idle", "waiting"]:
			continue
		var other: Color = FleetMoons.ACTIVITY_COLORS[state]
		check(absf(wrapf(drain.h - other.h, -0.5, 0.5)) * 360.0 >= 30.0, "draining is a clear hue from %s too" % state)
	check(FleetMoons.HATCH >= 24, "and it is hatched, so it reads apart even washed out by the scene's light")

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## Bodies that stand for machines are drawn by the machines' sizes, compressed: the largest
## SPREAD times the smallest, an unknown one at its kind's own size.


func fleet(nodes: Array, extra: Dictionary = {}) -> Fleet:
	var document := {"nodes": nodes, "jobs": []}
	document.merge(extra)
	return Fleet.parse(document)


func node(name: String, cpus_total: int, arch: String = "x86_64") -> Dictionary:
	return {"name": name, "arch": arch, "state": "idle", "cpus_alloc": 0, "cpus_total": cpus_total}


func test_the_factor_grows_with_the_vcpus_and_the_spread_is_clamped() -> void:
	near(InstanceSize.factor(InstanceSize.NORMAL), 1.0, 1e-6, "the normal machine at its kind's own size")
	near(InstanceSize.factor(0), 1.0, 1e-6, "an unknown one too")
	near(InstanceSize.most() / InstanceSize.least(), InstanceSize.SPREAD, 1e-5, "the largest over the smallest is the spread")
	near(InstanceSize.factor(2), InstanceSize.least(), 1e-6, "nothing under the smallest")
	near(InstanceSize.factor(4096), InstanceSize.most(), 1e-6, "nothing over the largest")
	var last := 0.0
	for vcpus in [8, 16, 32, 64, 96, 128]:
		check(InstanceSize.factor(vcpus) > last, "%d vcpus are drawn larger than fewer" % vcpus)
		last = InstanceSize.factor(vcpus)
	near(InstanceSize.factor(64) / InstanceSize.factor(16), InstanceSize.factor(32) / InstanceSize.factor(8), 1e-5, "four times the vcpus, the same step anywhere on the scale")


func test_the_vcpus_come_from_the_feed_else_from_the_types_name() -> void:
	equal(["t4g.small", "m8i.large", "m8i.xlarge", "m8i.2xlarge", "m8g.4xlarge", "r8i.16xlarge", "m8i.32xlarge", "c7i.metal-24xl", "m8i.metal-48xl", "r8g.metal"].map(func(type: String) -> int: return InstanceSize.vcpus_of(type)),
		[2, 2, 4, 8, 16, 64, 128, 96, 192, InstanceSize.METAL])
	equal(InstanceSize.vcpus_of("r8g.metal", 64), 64, "the feed's number before the name's")
	equal([InstanceSize.vcpus_of(""), InstanceSize.vcpus_of("builder"), InstanceSize.vcpus_of("m8i.odd")], [0, 0, 0], "a name that says no size says none")
	near(InstanceSize.of("builder"), 1.0, 1e-6, "and its body keeps its kind's own size")
	check(InstanceSize.of("m8i.32xlarge") > InstanceSize.of("m8i.2xlarge"))
	near(InstanceSize.of_sun("m8i.32xlarge"), InstanceSize.SUN_MOST, 1e-6, "the server's body grows no further than its dial has room")
	near(InstanceSize.of_sun("m8i.2xlarge"), InstanceSize.least(), 1e-6)


func test_a_host_is_sized_by_its_machine_else_by_its_own_cpus() -> void:
	var plain := fleet([node("a-0", 8), node("a-1", 16), node("a-2", 128), node("a-3", 0)])
	var moons := FleetMoons.new()
	moons.observe(plain, 0.0)
	near(moons.moons["a-1"].size, FleetMoons.SIZE, 1e-6)
	near(moons.moons["a-3"].size, FleetMoons.SIZE, 1e-6, "a host that says no cpus keeps the moons' own size")
	near(moons.moons["a-2"].size / moons.moons["a-0"].size, InstanceSize.SPREAD, 1e-5)
	var typed := fleet([node("a-0", 16)], {"instance_types": {"hosts": {"a-0": "m8i.16xlarge"}}})
	moons = FleetMoons.new()
	moons.observe(typed, 0.0)
	near(moons.moons["a-0"].size, FleetMoons.SIZE * InstanceSize.factor(64), 1e-6, "the machine's type before the host's own count")


func test_large_moons_take_more_room_on_their_ring_and_small_ones_none() -> void:
	near(FleetMoons.girth_of([FleetMoons.size_for(8), FleetMoons.size_for(16)]), 1.0, 1e-6, "moons up to the layout's own keep its spacing")
	var girth := FleetMoons.girth_of([FleetMoons.size_for(16), FleetMoons.size_for(128)])
	check(girth > 1.4, "a ring with a large moon is spaced for it")
	var plain := FleetMoons.shells(60, 26.0)
	var wide := FleetMoons.shells(60, 26.0, INF, girth)
	check(wide["radii"].size() > plain["radii"].size(), "fewer large moons share a shell")
	near(wide["radii"][1] - wide["radii"][0], FleetMoons.SHELL_GAP * girth, 1e-5, "and the shells stand farther apart")
	var moons := FleetMoons.new()
	var nodes := []
	for index in 24:
		nodes.append(node("big-%d" % index, 128))
	moons.observe(fleet(nodes), 0.0)
	for step in 40:
		moons.update(0.05)
	var placed: Array = moons.moons.values()
	for a in placed.size():
		for b in range(a + 1, placed.size()):
			var apart: float = Vector3(placed[a].position).distance_to(placed[b].position)
			check(apart >= (WorldView.moon_ring_radius(placed[a]) + WorldView.moon_ring_radius(placed[b])) * WorldView.ACTIVITY_OUTER - 1e-3, "%s and %s keep their rings apart (%.2f)" % [placed[a].name, placed[b].name, apart])


func test_a_worker_and_the_server_ease_to_the_size_of_their_machines() -> void:
	var world := World.new()
	world.apply(Effects.WorkersConnected.new({"w-big": 10.0, "w-plain": 10.0}))
	world.workers["w-big"].size_goal = InstanceSize.of("m8i.32xlarge")
	world.sun_goal = InstanceSize.of_sun("m8i.2xlarge")
	for step in 200:
		world.update(0.05)
	near(world.workers["w-big"].size, InstanceSize.most(), 1e-3)
	near(world.workers["w-plain"].size, 1.0, 1e-6, "a worker no feed sizes keeps its kind's own size")
	near(WorldView.worker_radius(world.workers["w-big"]), WorldView.WORKER_RADIUS * InstanceSize.most(), 1e-3)
	near(world.sun_radius(), World.SUN_RADIUS * InstanceSize.least(), 1e-3)
	near(world.worker_swell("w-big"), WorldView.WORKER_RADIUS * (InstanceSize.most() - 1.0), 1e-3, "what stands around a large worker stands that much farther out")
	near(world.worker_swell("w-plain"), 0.0, 1e-6)

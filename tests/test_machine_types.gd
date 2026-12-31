# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The machines the bodies run on: the types a feed names for its workers, hosts and a
## federation's nodes, their plates at every size, what the node planner decides for a body on
## its plate, how the plates give way in a crowd, and the prices they share with the cost view.

const T0 := 1767225600.0


## A feed with two partitions: x86 (two hosts on machines of their own, one more only its
## partition's scaling names a type for) and arm (a host only the plan's pool names a type for),
## a host of no known type, a plan with two nodes, and the sizes of some types.
static func feed() -> Dictionary:
	return {
		"polled_at": "2026-01-01T00:00:00Z",
		"nodes": [
			{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "allocated", "cpus_alloc": 8, "cpus_total": 8, "jobs": ["7"]},
			{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 8, "jobs": []},
			{"name": "x86-2", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 8, "jobs": []},
			{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "idle", "cpus_alloc": 0, "cpus_total": 4, "jobs": []},
			{"name": "odd-0", "arch": "riscv64", "partition": "odd", "state": "idle", "cpus_alloc": 0, "cpus_total": 2, "jobs": []},
		],
		"jobs": [{"id": "7", "name": "job seven", "partition": "x86", "node": "x86-0", "state": "running", "elapsed_s": 0}],
		"topology": {"dispatchers": {"x86": {"worker": "^graph-x86"}}, "exec_hosts": {"metal-0": {"worker": "^exec-0$"}}},
		"scaling": {"known": true, "entries": {"x86": {"instance_type": "c1.2xlarge", "instance_options": [{"type": "c1.2xlarge", "vcpu": 8, "ram_gib": 16}, {"type": "c1.4xlarge", "vcpu": 16, "ram_gib": 32}]}}},
		"cost": {"known": true, "currency": "USD", "basis": "list price",
			"prices": {"instances": {"c1.2xlarge": 0.4, "c1.4xlarge": 0.8, "m1.metal": 4.0, "m1.large": 0.1}, "storage_gb_month": 0.0},
			"machines": [
				{"group": "x86", "kind": "x86", "instance_type": "c1.2xlarge", "capacity": "spot", "launched_at": T0 - 3600.0, "ended_at": 0, "hosts": ["x86-0"]},
				{"group": "x86", "kind": "x86", "instance_type": "c1.2xlarge", "capacity": "spot", "launched_at": T0 - 3600.0, "ended_at": 0, "hosts": ["x86-1"]},
				{"group": "exec", "kind": "exec", "instance_type": "m1.metal", "capacity": "on-demand", "launched_at": T0 - 3600.0, "ended_at": 0, "hosts": ["metal-0"]},
				{"group": "workers", "kind": "system", "instance_type": "m1.large", "capacity": "on-demand", "launched_at": T0 - 3600.0, "ended_at": 0, "hosts": []},
				{"group": "workers", "kind": "system", "instance_type": "m1.large", "capacity": "on-demand", "launched_at": T0 - 3600.0, "ended_at": 0, "hosts": []},
				{"group": "old", "kind": "x86", "instance_type": "c1.4xlarge", "capacity": "spot", "launched_at": T0 - 7200.0, "ended_at": T0 - 3600.0, "hosts": []},
			]},
		"solver": {"known": true, "planned_at": "2026-01-01T00:00:00Z", "method": "exact", "objective": "cost",
			"types": [{"instance_type": "m1.large", "existing": 2, "keep": 1, "add": 0, "release": 1, "price_per_hour": 0.1}],
			"nodes": [{"worker_id": "w-keep", "instance_type": "m1.large", "release": false}, {"worker_id": "w-go", "instance_type": "m1.large", "release": true}],
			"pools": [{"name": "workers", "architecture": "", "nodes_now": 2, "nodes_planned": 1, "release": 1},
				{"name": "slurm/x86_64-linux", "architecture": "x86_64-linux", "instance_type": "c1.2xlarge", "nodes_now": 3, "nodes_planned": 2, "add": 0, "release": 1},
				{"name": "slurm/aarch64-linux", "architecture": "aarch64-linux", "instance_type": "c1g.xlarge", "nodes_now": 1, "nodes_planned": 1}]},
		"instance_types": {"types": {"m1.large": {"vcpu": 2, "mem_gb": 8.0}, "m1.metal": {"vcpu": 96, "mem_gb": 384.0}, "t1.small": {"vcpu": 2, "mem_gb": 2.0, "usd_h": 0.02}, "c1.2xlarge": {"usd_h": 99.0}, "junk": 3},
			"workers": {"Graph-X86-a": "m1.xlarge", "w-named": "t1.small", "none": ""}, "hosts": {"odd-9": "t1.small"}},
	}


static func world_of(names: Dictionary) -> World:
	var world := World.new()
	for id in names:
		world.apply(Effects.WorkerMessage.new(id, true, "assign_job", 1))
	world.apply(Effects.Names.new(names))
	return world


static func moons_of(fleet: Fleet) -> FleetMoons:
	var moons := FleetMoons.new()
	moons.observe(fleet, 0.0)
	return moons


static func plate_of(rows: Array[Dictionary], kind: String, id: String) -> Dictionary:
	for row in rows:
		if row["kind"] == kind and row["id"] == id:
			return row["plate"]
	return {}


func test_a_types_size_and_price_are_read_from_every_place_the_feed_gives_them() -> void:
	var fleet := Fleet.parse(feed())
	var types := fleet.machine_types
	equal(types.spec("m1.large"), {"vcpu": 2, "mem_gb": 8.0, "usd_h": 0.1}, "its size from the object, its price from the price list")
	equal(types.spec("c1.4xlarge"), {"vcpu": 16, "mem_gb": 32.0, "usd_h": 0.8}, "its size from the partition's options")
	equal(types.spec("c1.2xlarge")["usd_h"], 0.4, "the price list's price over any other word")
	equal(types.spec("nowhere"), {"vcpu": 0, "mem_gb": 0.0, "usd_h": 0.0})
	equal([types.price("t1.small"), fleet.cost.prices.get("t1.small")], [0.02, 0.02], "a price learnt elsewhere joins the price list: one price for a type")
	var served := Fleet.parse({"polled_at": "x", "dispatch": {"instance_type": "m1.2xlarge", "vcpu": 8, "mem_gb": 32.0, "usd_h": 0.4, "options": [{"type": "m1.4xlarge", "vcpu": 16, "mem_gb": 64.0, "usd_h": 0.8}]}})
	equal(served.machine_types.spec("m1.4xlarge"), {"vcpu": 16, "mem_gb": 64.0, "usd_h": 0.8}, "the server's options count too")
	check(Fleet.parse({"polled_at": "x"}).machine_types.specs.is_empty(), "a feed that says nothing of types")
	for nothing in [null, "text", {"types": "x", "workers": []}]:
		check(MachineTypes.parse(nothing).specs.is_empty(), "nothing in %s" % var_to_str(nothing))


func test_a_family_has_a_tone_and_a_size_a_class() -> void:
	equal(MachineTypes.family("m8i.2xlarge"), "m8i")
	equal(MachineTypes.tone("m8i.2xlarge"), MachineTypes.tone("m7g.large"), "types of one family letter read alike")
	check(MachineTypes.tone("m8i.2xlarge") != MachineTypes.tone("c8i.2xlarge") and MachineTypes.tone("c8i.large") != MachineTypes.tone("r8i.large"), "and families apart")
	equal(MachineTypes.tone("standard-4"), MachineTypes.tone("standard-4"), "a name of another shape keeps one tone")
	equal(["t4g.small", "m8i.large", "m8i.xlarge", "m8i.2xlarge", "m8i.4xlarge", "m8i.8xlarge", "m8i.12xlarge", "m8i.metal-24xl", "c7i.metal"].map(func(type: String) -> int: return MachineTypes.size_class(type)), [0, 0, 1, 1, 2, 2, 3, 4, 4])
	equal([MachineTypes.size_class("standard", 2), MachineTypes.size_class("standard", 8), MachineTypes.size_class("standard", 32), MachineTypes.size_class("standard", 64)], [0, 1, 2, 3], "by its vcpus without a size word")
	for amber in [TypePlate.PENDING, TypePlate.PRICE]:
		for family in MachineTypes.FAMILY_TONES:
			check(MachineTypes.FAMILY_TONES[family] != amber, "no family wears the amber of what is pending")


func test_a_legend_names_the_families_and_the_shapes_in_sight() -> void:
	equal([MachineTypes.family_word("m8i.xlarge"), MachineTypes.family_word("c8i.large"), MachineTypes.family_word("r8g.4xlarge"), MachineTypes.family_word("c7gn.large"), MachineTypes.family_word("g6.xlarge"), MachineTypes.family_word("t3.micro"), MachineTypes.family_word("i4i.metal")],
		["general", "compute", "memory arm", "compute arm", "gpu", "burst", "storage"])
	equal([MachineTypes.family_word("standard-8"), MachineTypes.family_word("q9.large"), MachineTypes.family_word("")], ["", "", ""], "a name that says nothing gets no word")
	var legend := MachineTypes.legend([{"type": "c8i.2xlarge", "vcpu": 8}, {"type": "m8i.xlarge"}, {"type": "c8i.2xlarge"}, {"type": "r8g.metal"}, {"type": ""}, {"type": MachineTypes.RELEASED}, {"type": "c8i.12xlarge"}])
	equal(legend["families"].map(func(cell: Dictionary) -> Array: return [cell["family"], cell["word"], cell["count"]]), [["c8i", "compute", 3], ["m8i", "general", 1], ["r8g", "memory arm", 1]], "the most worn first")
	equal(legend["families"][0]["tone"], MachineTypes.tone("c8i.large"))
	equal(legend["shapes"].map(func(cell: Dictionary) -> Array: return [cell["size_class"], cell["word"], cell["count"]]), [[1, "xl 2xl", 3], [3, "> 8xl", 1], [4, "metal", 1]], "only the shapes in sight, by size")
	equal(legend["more"], 0)
	var many := []
	for index in 9:
		many.append({"type": "f%d.large" % index})
	var cut := MachineTypes.legend(many)
	equal([cut["families"].size(), cut["more"], cut["shapes"].size()], [MachineTypes.LEGEND_FAMILIES, 3, 1])
	equal(MachineTypes.legend([]), {"families": [], "more": 0, "shapes": []})
	var section := MachineSection.new()
	check(not section.set_state({}, MachineTypes.legend([]), false, 8) or not section.visible, "no type in sight: no legend")
	check(section.set_state({}, legend, false, 8) and section.visible, "a legend without the server's machine")
	equal([Array(section.texts()), section.custom_minimum_size.y], [["family: c8i compute ×3, m8i general ×1, r8g memory arm ×1", "size: xl 2xl, > 8xl, metal", "plate: vcpu, memory, planned · asked, per hour"], 3 * MachineSection.LEGEND_ROW + 2 * MachineSection.LEGEND_PAD])
	check(not section.set_state({}, legend, false, 8), "the same again is not drawn again")
	check(not section.press(Vector2(10.0, 10.0)), "nothing to press in a legend")
	check(section.set_state({}, cut, false, 8))
	equal([MachineSection.legend_lines(cut), section.texts()[0].get_slice(", ", 6)], [5, "+3"], "the families a line of three, the rest counted")
	section.free()


func test_a_worker_runs_on_its_planned_node_its_named_type_or_its_exec_hosts_machine() -> void:
	var fleet := Fleet.parse(feed())
	var world := world_of({"w-keep": "builder-0", "w-go": "builder-1", "w-x": "graph-x86-a", "w-named": "relay", "w-exec": "exec-0", "w-plain": "plain"})
	var types := fleet.machine_types
	equal(["w-keep", "w-go", "w-x", "w-named", "w-exec", "w-plain", "gone"].map(func(id: String) -> String: return types.worker_type(world, fleet, id)),
		["m1.large", "m1.large", "m1.xlarge", "t1.small", "m1.metal", "", ""], "the plan's node, a name (case aside), an id, the exec host's machine, and none")


func test_a_host_runs_on_its_machine_its_partitions_type_or_its_pools() -> void:
	var fleet := Fleet.parse(feed())
	var types := fleet.machine_types
	var by_name := {}
	for host in fleet.hosts:
		by_name[host.name] = types.host_type(fleet, host)
	equal(by_name, {"x86-0": "c1.2xlarge", "x86-1": "c1.2xlarge", "x86-2": "c1.2xlarge", "arm-0": "c1g.xlarge", "odd-0": ""}, "its machine, its partition's scaling, its pool; a host no one names a type for has none")
	equal(types.host_type(fleet, null), "")
	equal(types.named_host_type(fleet, "odd-9"), "t1.small", "the object's hosts name one too")


func test_every_body_with_a_type_gets_a_plate_and_one_without_gets_none() -> void:
	var fleet := Fleet.parse(feed())
	var world := world_of({"w-keep": "builder-0", "w-go": "builder-1", "w-x": "graph-x86-a", "w-exec": "exec-0", "w-plain": "plain"})
	var rows := fleet.machine_types.rows(world, fleet, moons_of(fleet))
	var keys := rows.map(func(row: Dictionary) -> String: return "%s:%s" % [row["kind"], row["id"]])
	keys.sort()
	equal(keys, ["moon:arm-0", "moon:x86-0", "moon:x86-1", "moon:x86-2", "worker:w-exec", "worker:w-go", "worker:w-keep", "worker:w-x"], "no plate for the plain worker or the host of no known type")
	var keep := plate_of(rows, "worker", "w-keep")
	equal([keep["type"], keep["short"], keep["vcpu"], keep["pips"], keep["mem_gb"], keep["price"], keep["requested"], keep["size_class"]], ["m1.large", "m1.l", 2, 2, 8.0, "$0.10/h", "", 0])
	equal(Array(keep["tip"]), ["builder-0 runs on m1.large", "2 vcpu · 8 GiB · $0.10/h"])
	var metal := plate_of(rows, "worker", "w-exec")
	equal([metal["pip_share"], metal["pips"], metal["size_class"], Array(metal["tip"])[2]], [8, 12, 4, "exec host metal-0"], "96 vcpus are 12 pips of 8")
	var dispatcher := plate_of(rows, "worker", "w-x")
	equal([dispatcher["vcpu"], dispatcher["pips"], dispatcher["mem_gb"], dispatcher["price"], Array(dispatcher["tip"])], [0, 0, 0.0, "", ["graph-x86-a runs on m1.xlarge", "dispatches into x86"]], "a type of unknown size is a name alone: no pips, no bar, no price")
	var host := plate_of(rows, "moon", "x86-0")
	equal([host["type"], host["vcpu"], host["mem_gb"], host["price"], Array(host["tip"])], ["c1.2xlarge", 8, 16.0, "$0.40/h", ["x86-0 runs on c1.2xlarge", "8 vcpu · 16 GiB · $0.40/h", "x86 · spot"]])
	var arm := plate_of(rows, "moon", "arm-0")
	equal([arm["type"], arm["vcpu"], arm["pips"], arm["mem_gb"]], ["c1g.xlarge", 4, 4, 0.0], "a host's own cpus stand in for a type of unknown size")
	equal(fleet.machine_types.rows(world, fleet), rows.filter(func(row: Dictionary) -> bool: return row["kind"] == "worker"), "without the moons in sight, the workers alone")
	equal(fleet.machine_types.rows(null, fleet), [] as Array[Dictionary])
	equal(fleet.machine_types.plate(""), {}, "no type, no plate")


func test_what_the_plan_decides_is_pending_on_the_plate() -> void:
	var fleet := Fleet.parse(feed())
	var world := world_of({"w-keep": "builder-0", "w-go": "builder-1"})
	var rows := fleet.machine_types.rows(world, fleet, moons_of(fleet))
	var going := plate_of(rows, "worker", "w-go")
	equal([going["requested"], going["release"], going["requested_type"], going["delta"], going["cheaper"]], [MachineTypes.RELEASED, true, "", "-$0.10/h", true], "a released node only leaves: all of its price goes")
	check("the plan releases it" in Array(going["tip"]))
	equal(plate_of(rows, "worker", "w-keep")["requested"], "")
	equal([plate_of(rows, "moon", "x86-2")["requested"], plate_of(rows, "moon", "x86-1")["requested"], plate_of(rows, "moon", "x86-0")["requested"]], [MachineTypes.RELEASED, "", ""], "the pool's release takes its last idle host, as the planner's picture does")
	equal(MachineTypes.released_hosts(fleet).keys(), ["x86-2"])
	# a replacement: the plan releases every node of one type and adds another
	var document := feed()
	document["solver"]["types"] = [{"instance_type": "m1.large", "existing": 2, "keep": 0, "add": 0, "release": 2, "price_per_hour": 0.1}, {"instance_type": "c1.4xlarge", "existing": 0, "keep": 0, "add": 1, "release": 0, "price_per_hour": 0.8}]
	document["solver"]["nodes"][0]["release"] = true
	document["solver"]["pools"][1]["instance_type"] = "c1.4xlarge"
	document["solver"]["pools"][1]["release"] = 0
	var replaced := Fleet.parse(document)
	var resized := plate_of(replaced.machine_types.rows(world, replaced, moons_of(replaced)), "worker", "w-go")
	equal([resized["requested"], resized["requested_type"], resized["release"], resized["delta"], resized["cheaper"], resized["requested_vcpu"], resized["requested_mem_gb"]], ["c1.4xl", "c1.4xlarge", true, "+$0.70/h", false, 16, 32.0], "the type that takes its place, and what that changes per hour")
	equal(resized["pip_share"], 1, "the pips fit the larger of the two")
	var moved := plate_of(replaced.machine_types.rows(world, replaced, moons_of(replaced)), "moon", "x86-0")
	equal([moved["requested"], moved["release"], moved["delta"]], ["c1.4xl", false, "+$0.40/h"], "a host of a pool that moved to another type is on its way to it")
	check("its pool moved to c1.4xlarge" in Array(moved["tip"]))
	document["solver"]["known"] = false
	var blind := Fleet.parse(document)
	equal(plate_of(blind.machine_types.rows(world, blind, moons_of(blind)), "moon", "x86-0")["requested"], "", "no plan, nothing pending")


func test_a_federations_node_runs_on_its_own_type_or_its_hosts() -> void:
	var document := feed()
	document["federation"] = {"dispatcher": {"id": "dispatcher", "state": "up"}, "instances": [
		{"id": "a", "node": "node-1", "instance_type": "t1.small"}, {"id": "b", "node": "x86-0"}, {"id": "c", "node": "node-3"}, {"id": "d", "node": "odd-9", "instance_type": 7}]}
	var fleet := Fleet.parse(document)
	equal(fleet.federation.instances.map(func(instance: Federation.Instance) -> String: return fleet.machine_types.instance_type(fleet, instance)), ["t1.small", "c1.2xlarge", "", "t1.small"])
	var show := FederationShow.new()
	show.observe(fleet.federation, 0.0)
	var rows := fleet.machine_types.rows(World.new(), fleet, null, show)
	equal(rows.map(func(row: Dictionary) -> String: return "%s:%s:%s" % [row["kind"], row["id"], row["plate"]["type"]]), ["federation:a:t1.small", "federation:b:c1.2xlarge", "federation:d:t1.small"], "a node of no known type has no plate")
	show.spots["b"].hosted = true
	var with_moons := fleet.machine_types.rows(World.new(), fleet, moons_of(fleet), show)
	check(plate_of(with_moons, "federation", "b").is_empty() and not plate_of(with_moons, "moon", "x86-0").is_empty(), "a node that stands on a fleet host wears that host's plate, once")


func test_a_plate_grows_with_its_body_and_carries_only_what_it_knows() -> void:
	equal([0.0, 2.5, 5.0, 13.0, 40.0, 400.0].map(func(reach: float) -> int: return TypePlates.level_of("worker", reach)), [TypePlates.NONE, TypePlate.GLYPH, TypePlate.BADGE, TypePlate.REST, TypePlate.OPEN, TypePlate.OPEN])
	equal([TypePlates.level_of("moon", 1.0), TypePlates.level_of("moon", 3.0), TypePlates.level_of("moon", 1.0, true)], [TypePlates.NONE, TypePlate.GLYPH, TypePlate.OPEN], "the picked and the pointed body's plate is whole")
	var fleet := Fleet.parse(feed())
	var types := fleet.machine_types
	var whole := types.plate("m1.large", "builder-0")
	var sizes := [TypePlate.GLYPH, TypePlate.BADGE, TypePlate.REST, TypePlate.OPEN].map(func(level: int) -> Vector2: return TypePlate.size_of(whole, level))
	for index in range(1, sizes.size()):
		check(sizes[index].y > sizes[index - 1].y or sizes[index].x > sizes[index - 1].x, "each size is larger than the one before: %s" % [sizes])
	var bare := types.plate("m1.xlarge", "graph")
	equal(TypePlate.size_of(bare, TypePlate.REST).y, TypePlate.PAD.y * 2.0 + TypePlate.ROW, "no pips and no bar: no second line")
	equal(TypePlate.size_of(bare, TypePlate.OPEN).y, TypePlate.PAD.y * 2.0 + TypePlate.ROW, "nor their lines when open")
	var going := types.plate("m1.large", "builder-1", 0, {"release": true, "to": ""})
	check(TypePlate.size_of(going, TypePlate.BADGE).x > TypePlate.size_of(whole, TypePlate.BADGE).x, "what is pending stands beside the type at the badge's size already")
	check(TypePlate.size_of(going, TypePlate.OPEN).y > TypePlate.size_of(whole, TypePlate.OPEN).y, "and has its line on the whole plate")
	equal(TypePlate.size_of({}, TypePlate.OPEN), Vector2.ZERO)


func test_the_cost_view_makes_the_plates_price_tags() -> void:
	var fleet := Fleet.parse(feed())
	var types := fleet.machine_types
	var whole := types.plate("m1.large", "builder-0")
	check(TypePlate.size_of(whole, TypePlate.BADGE, true).x > TypePlate.size_of(whole, TypePlate.BADGE).x, "the price stands beside the type with the cost view, and not without")
	equal(TypePlate.size_of(whole, TypePlate.GLYPH, true), TypePlate.size_of(whole, TypePlate.GLYPH), "the glyph stays a glyph")
	var going := types.plate("m1.large", "builder-1", 0, {"release": true, "to": ""})
	check(TypePlate.size_of(going, TypePlate.BADGE, true).x > TypePlate.size_of(going, TypePlate.BADGE).x + TypePlate.size_of(whole, TypePlate.BADGE, true).x - TypePlate.size_of(whole, TypePlate.BADGE).x, "and what the plan's decision changes per hour beside its arrow")
	var bare := types.plate("m1.xlarge", "graph")
	equal(TypePlate.size_of(bare, TypePlate.BADGE, true), TypePlate.size_of(bare, TypePlate.BADGE), "a type without a price says none")
	check(not bare.has("price_tone") and whole.has("price_tone"))
	equal([MachineTypes.price_tone(0.0), MachineTypes.price_tone(0.25), MachineTypes.price_tone(1.0)], [CostOverlay.FALLING, CostOverlay.MONEY, CostOverlay.RISING], "the tone of a price runs over the cost view's colours")
	equal(types.dearest(fleet), 4.0, "against the dearest type the fleet runs on now (an ended machine's and an unused option's do not count)")
	var world := world_of({"w-keep": "builder-0", "w-exec": "exec-0"})
	var rows := types.rows(world, fleet, moons_of(fleet))
	equal(plate_of(rows, "worker", "w-exec")["price_tone"], CostOverlay.RISING, "the dearest body is the warmest")
	equal(plate_of(rows, "moon", "x86-0")["price_tone"], MachineTypes.price_tone(0.4 / 4.0))


func test_the_cost_view_counts_what_the_plates_say() -> void:
	var fleet := Fleet.parse(feed())
	var world := world_of({"w-keep": "builder-0", "w-exec": "exec-0", "w-x": "graph-x86-a", "w-named": "relay", "w-plain": "plain"})
	var rows := fleet.machine_types.rows(world, fleet, moons_of(fleet))
	var ledger := CostLedger.new()
	# a body's cost tag and its plate say one price
	for pair in [["moon", "x86-0"], ["moon", "x86-1"], ["worker", "w-keep"], ["worker", "w-exec"], ["worker", "w-named"]]:
		var tag := CostFacts.of(pair[0], pair[1], fleet.cost, ledger, world, fleet, T0, T0)
		var plate := plate_of(rows, pair[0], pair[1])
		equal([pair[1], Dispatch.price_text(float(tag.get("rate", 0.0)))], [pair[1], plate["price"]], "the tag's price is the plate's")
	equal(CostFacts.of("worker", "w-keep", fleet.cost, ledger, world, fleet, T0, T0)["detail"], "m1.large", "a worker that is its own machine names its type")
	equal(CostFacts.of("worker", "w-plain", fleet.cost, ledger, world, fleet, T0, T0), {}, "a worker of no known type costs nothing known")
	equal(CostFacts.of("worker", "w-x", fleet.cost, ledger, world, fleet, T0, T0)["amount"], "$0.80/h", "a dispatcher still wears its partition's machines")
	# a body whose plate says its price wears no second mark for it
	var host_tag := CostFacts.of("moon", "x86-0", fleet.cost, ledger, world, fleet, T0, T0)
	host_tag["kind"] = "moon"
	host_tag["id"] = "x86-0"
	check(CostOverlay.repeats(host_tag, {"moon:x86-0": 0.4}) and not CostOverlay.repeats(host_tag, {}) and not CostOverlay.repeats(host_tag, {"moon:x86-0": 0.8}), "the tag gives way to a plate that says the same price")
	host_tag["picked"] = true
	check(not CostOverlay.repeats(host_tag, {"moon:x86-0": 0.4}), "the picked body keeps its tag and its detail")
	var pool_tag := CostFacts.of("worker", "w-x", fleet.cost, ledger, world, fleet, T0, T0)
	pool_tag["kind"] = "worker"
	pool_tag["id"] = "w-x"
	check(not CostOverlay.repeats(pool_tag, {"worker:w-x": 0.2}), "a dispatcher's tag is its partition's machines, not its plate's price")
	# the server's burn, told by type, sums to the burn
	var by_type := fleet.cost.by_type()
	equal(by_type.map(func(row: Dictionary) -> Array: return [row["type"], row["count"], snappedf(row["rate"], 0.001), row["each"]]), [["m1.metal", 1, 4.0, 4.0], ["c1.2xlarge", 2, 0.8, 0.4], ["m1.large", 2, 0.2, 0.1]], "the running machines by type, the dearest first; the ended one left out")
	var sum := 0.0
	for row in by_type:
		sum += float(row["rate"])
	near(sum + fleet.cost.storage_rate(), float(fleet.cost.burn()["total"]), 1e-9, "the types' rates are the burn")
	var server := CostFacts.of("sun", "", fleet.cost, ledger, world, fleet, T0, T0)
	equal([server["amount"], server["types"].size(), server["dearest"]], ["$5.00/h", 3, 4.0])
	var lines := CostOverlay.type_rows(server["types"], server["dearest"])
	equal(lines.map(func(line: Dictionary) -> String: return "%s %s" % [line["text"], line["amount"]]), ["1 × m1.metal $4.00/h", "2 × c1.2xl $0.80/h", "2 × m1.l $0.20/h"])
	equal([lines[0]["tone"], lines[0]["size_class"], lines[1]["tone"]], [CostOverlay.RISING, 4, plate_of(rows, "moon", "x86-0")["price_tone"]], "a line's chip is the chip the type's bodies wear")
	var many: Array = []
	for index in 8:
		many.append({"type": "m1.%dxlarge" % (index + 1), "count": 1, "rate": 8.0 - index, "each": 8.0 - index})
	var folded := CostOverlay.type_rows(many)
	equal([folded.size(), folded[-1]["text"], folded[-1]["amount"]], [CostOverlay.TYPE_ROWS, "4 × other types", "$10.00/h"], "more types than lines: the rest in one")
	equal(CostOverlay.type_rows([]), [] as Array[Dictionary])


func test_plates_stand_under_their_bodies_and_give_way_in_a_crowd() -> void:
	var fleet := Fleet.parse(feed())
	var plate := fleet.machine_types.plate("m1.large", "builder-0")
	var bounds := Vector2(1152, 720)
	var none: Array[Rect2] = []
	var far := Vector2(-900, -900)
	var one: Array[Dictionary] = [{"key": "worker:a", "kind": "worker", "plate": plate, "centre": Vector2(500, 300), "reach": 14.0}]
	var alone := TypePlates.arrange(one, none, none, far, bounds)
	equal([alone.size(), alone[0]["level"], alone[0]["hovered"]], [1, TypePlate.REST, false])
	check(absf(alone[0]["rect"].get_center().x - 500.0) <= 1.0 and alone[0]["rect"].position.y == 300.0 + 14.0 + TypePlates.GAP, "under its body, centred: %s" % alone[0]["rect"])
	# its own name stands under the body: the plate stands under the name
	var named: Array[Dictionary] = [one[0].duplicate()]
	named[0]["name"] = Rect2(480, 316, 40, 10)
	var under: Array[Rect2] = [named[0]["name"]]
	var below := TypePlates.arrange(named, none, under, far, bounds)
	equal([below[0]["level"], below[0]["rect"].position.y], [TypePlate.REST, 327.0], "under its own name, its size kept")
	# another body's name in the way: the plate takes the next smaller size until it fits, or goes
	var other: Array[Rect2] = [Rect2(440, 331, 120, 10)]
	equal(TypePlates.arrange(one, none, other, far, bounds)[0]["level"], TypePlate.GLYPH, "smaller until it fits")
	var wall: Array[Rect2] = [Rect2(400, 310, 200, 60)]
	equal(TypePlates.arrange(one, none, wall, far, bounds).size(), 0, "and gone when nothing fits")
	var room: Array[Rect2] = [Rect2(0, 0, 1152, 720)]
	equal(TypePlates.arrange(one, room, none, Vector2(500, 300), bounds).size(), 0, "a panel is never stood on, not by the pointed body's either")
	var pointed := TypePlates.arrange(one, wall, none, Vector2(505, 302), bounds)
	equal([pointed[0]["level"], pointed[0]["hovered"]], [TypePlate.OPEN, true], "the body under the pointer wears the whole plate")
	check(pointed[0]["rect"].end.y <= 300.0 - 14.0 and not pointed[0]["rect"].intersects(wall[0]), "on another side of it when a panel has the room under it: %s" % pointed[0]["rect"])
	check(not pointed[0]["rect"].intersects(Rect2(Vector2(505, 302) + TypePlates.HOVER_AT, TypePlates.HOVER_ROOM)), "and clear of where the body's own hover box opens")
	var free := TypePlates.arrange(one, none, none, Vector2(505, 302), bounds)
	check(not free[0]["on_plate"] and not free[0]["rect"].intersects(Rect2(Vector2(505, 302) + TypePlates.HOVER_AT, TypePlates.HOVER_ROOM)), "with room all round too: %s" % free[0]["rect"])
	var crowded: Array[Rect2] = [Rect2(400, 200, 200, 85), Rect2(400, 315, 200, 85), Rect2(400, 285, 85, 30), Rect2(515, 285, 85, 30)]
	var chosen: Array[Dictionary] = [one[0].duplicate()]
	chosen[0]["picked"] = true
	var over := TypePlates.arrange(chosen, none, crowded, far, bounds)
	equal([over[0]["level"], over[0]["rect"].position.y], [TypePlate.OPEN, 300.0 + 14.0 + TypePlates.GAP], "and on a name before it shrinks, when no side is clear")
	var hemmed: Array[Rect2] = [Rect2(470, 270, 60, 62), Rect2(514, 270, 30, 60), Rect2(456, 270, 30, 60)]
	var off := TypePlates.arrange(chosen, hemmed, none, far, bounds)
	check(off.size() == 1 and off[0]["level"] == TypePlate.OPEN and off[0]["rect"].position.y >= 332.0, "hemmed in by panels at its body, it stands a little way off: %s" % [off])
	var picked: Array[Dictionary] = [one[0].duplicate()]
	picked[0]["picked"] = true
	picked[0]["reach"] = 3.0
	equal(TypePlates.arrange(picked, none, none, far, bounds)[0]["level"], TypePlate.OPEN, "and so does the picked one, however small")
	# a ring of small hosts: every one keeps a mark, none stands on another
	var crowd: Array[Dictionary] = []
	for index in 48:
		crowd.append({"key": "moon:n-%02d" % index, "kind": "moon", "plate": plate, "centre": Vector2(300.0 + (index % 12) * 24.0, 200.0 + (index / 12) * 30.0), "reach": 6.0})
	var packed := TypePlates.arrange(crowd, none, none, far, bounds)
	check(packed.size() >= 40, "a crowd keeps its marks: %d of 48" % packed.size())
	for index in packed.size():
		for other_index in range(index + 1, packed.size()):
			check(not packed[index]["rect"].intersects(packed[other_index]["rect"]), "no plate stands on another: %s %s" % [packed[index], packed[other_index]])
	var small := packed.filter(func(entry: Dictionary) -> bool: return entry["level"] == TypePlate.GLYPH).size()
	check(small >= packed.size() / 2, "most of a crowd wears the chip alone: %d of %d" % [small, packed.size()])
	# a neighbour's disc is kept clear of as a name is
	var pair: Array[Dictionary] = [one[0].duplicate(), {"key": "moon:n", "kind": "moon", "plate": plate, "centre": Vector2(500, 345), "reach": 20.0}]
	var beside_disc := TypePlates.arrange(pair, none, none, far, bounds)
	for entry in beside_disc:
		if entry["key"] == "worker:a":
			check(not entry["rect"].intersects(Rect2(484, 329, 32, 32)), "a plate does not stand on the body next to it: %s" % entry)
	# with the cost view the plates stand right of their bodies, clear of the tags under them
	var beside := TypePlates.arrange(one, none, none, far, bounds, true)
	check(beside[0]["rect"].position.x >= 500.0 + 14.0 and absf(beside[0]["rect"].get_center().y - 300.0) <= 1.0, "right of the body, level with it: %s" % beside[0]["rect"])
	equal([TypePlates.place(Vector2(60, 30), Vector2(500, 300), 10.0, TypePlate.REST, bounds, TypePlates.LEFT).end.x, TypePlates.place(Vector2(60, 30), Vector2(500, 300), 10.0, TypePlate.REST, bounds, TypePlates.OVER).end.y], [486.0, 286.0])
	var edge := TypePlates.place(Vector2(60, 30), Vector2(1150, 715), 10.0, TypePlate.REST, bounds)
	check(edge.end.x <= bounds.x and edge.end.y <= bounds.y, "inside the window: %s" % edge)


func test_the_overlay_follows_the_bodies_and_fades_what_left() -> void:
	var fleet := Fleet.parse(feed())
	var plate := fleet.machine_types.plate("m1.large", "builder-0")
	var overlay := TypePlates.new()
	var none: Array[Rect2] = []
	var spots: Array[Dictionary] = [{"key": "worker:a", "kind": "worker", "plate": plate, "centre": Vector2(500, 300), "reach": 14.0}]
	overlay.track(spots, none, none, Vector2(-900, -900), 1.0, 0.1)
	equal([overlay.shown().keys(), overlay.shown()["worker:a"]["level"]], [["worker:a"], TypePlate.REST])
	check(overlay.shown()["worker:a"]["alpha"] > 0.0 and overlay.shown()["worker:a"]["alpha"] < 1.0, "it fades in")
	overlay.track(spots, none, none, Vector2(-900, -900), 1.0, 1.0)
	equal(overlay.body_at(overlay.shown()["worker:a"]["rect"].get_center()), {"kind": "worker", "id": "a"}, "a plate stands for its body")
	equal(overlay.body_at(Vector2(5, 5)), {})
	# between two arrangements a plate goes with its body
	var was: Rect2 = overlay.shown()["worker:a"]["rect"]
	spots[0]["centre"] = Vector2(510, 304)
	overlay.track(spots, none, none, Vector2(-900, -900), 1.0, 0.016)
	equal(overlay.shown()["worker:a"]["rect"].position, was.position + Vector2(10, 4))
	# the pointer on the plate keeps it open (the plate stands where the pointer is)
	var on_plate: Vector2 = overlay.shown()["worker:a"]["rect"].get_center()
	for frame in TypePlates.EVERY:
		overlay.track(spots, none, none, on_plate, 1.0, 0.1)
	equal(overlay.shown()["worker:a"]["level"], TypePlate.OPEN)
	var gone: Array[Dictionary] = []
	overlay.track(gone, none, none, Vector2(-900, -900), 1.0, 0.05)
	check(overlay.shown().has("worker:a"), "a plate whose body left fades")
	overlay.track(gone, none, none, Vector2(-900, -900), 1.0, 1.0)
	check(overlay.shown().is_empty(), "and is gone")
	overlay.track(spots, none, none, Vector2(-900, -900), 0.0, 1.0)
	check(overlay.shown().is_empty(), "none in the tree's rows")
	overlay.free()


func test_the_built_in_scene_names_a_type_for_every_machine() -> void:
	var demo := DemoFeed.new(7)
	var document := {}
	for item in demo.advance(40.0):
		if item["kind"] == DemoFeed.FLEET:
			document = item["document"]
	var fleet := Fleet.parse(document)
	var named: Dictionary = document["instance_types"]["workers"]
	check(named.size() >= DemoFeed.FIXED.size(), "every worker that is up is named: %d" % named.size())
	for name in named:
		var spec := fleet.machine_types.spec(named[name])
		check(spec["vcpu"] > 0 and spec["mem_gb"] > 0.0 and spec["usd_h"] > 0.0, "%s on %s has a size and a price: %s" % [name, named[name], spec])
	for host in fleet.hosts:
		var type := fleet.machine_types.host_type(fleet, host)
		check(not type.is_empty() and fleet.machine_types.spec(type)["mem_gb"] > 0.0, "%s runs on a type of a known size: %s" % [host.name, type])
	var act := DemoFederation.new(7)
	act.advance(1.0, [])
	for instance in Fleet.parse({"federation": act.document()}).federation.instances:
		equal(instance.instance_type, DemoFederation.OWN_TYPE, "the federated act's own nodes name theirs")

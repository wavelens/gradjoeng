# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MachineTypes
extends RefCounted
## The machines the bodies run on, by instance type, from what a fleet feed already says and
## from its optional `instance_types` object ({types: {type: {vcpu, mem_gb, usd_h}}, workers:
## {worker id or name: type}, hosts: {host name: type}}). A type's size and price are read
## from every place the feed gives them: that object, the server's own options (`dispatch`), a
## partition's options (`scaling`), the price list (`cost`) and the plan's types (`solver`).
## What a body runs on:
## - a worker: its node of the plan (`solver.nodes`), else the object's `workers`, else, for an
##   exec host, that host's machine;
## - a fleet host: its machine (`cost.machines`), else the object's `hosts`, else its
##   partition's type (`scaling`), else its pool's (`solver.pools`);
## - a federation's node: its own `instance_type`, else the fleet host of its name.
## A body the feed names no type for has none: no plate, never a guess. What the node planner
## decides for a body shows on its plate as the server's request does: a released node is on
## its way out (to the type that replaces it when the plan makes that plain, Solver.replacements),
## a host of a pool that moved to another type is on its way to that one.
## The prices are the cost view's: a type's price is the feed's price list's (`cost.prices`)
## before any other word, and a price learnt elsewhere joins that list (`gather`), so a plate
## and the cost view never say two prices for one type. Pure.

## How a type's family is toned: the letters its name starts with (`m8i.xlarge` is of `m`).
## Types of one family read alike on every body; a name without such letters gets a tone of
## its own by its family's name.
const FAMILY_TONES := {"m": Color("6fc3ff"), "a": Color("6fc3ff"), "t": Color("5fe0c0"), "c": Color("b6f26b"), "r": Color("c8a2ff"), "x": Color("c8a2ff"), "z": Color("c8a2ff"),
	"g": Color("ff8cdc"), "p": Color("ff8cdc"), "i": Color("d8dcea"), "d": Color("d8dcea"), "h": Color("d8dcea")}
const OTHER_TONES := [Color("6fc3ff"), Color("5fe0c0"), Color("b6f26b"), Color("c8a2ff"), Color("ff8cdc"), Color("d8dcea")]
## The size classes a chip glyph shows, from a type's size word: 0 up to `large`, 1 up to
## `2xlarge`, 2 up to `8xlarge`, 3 beyond, 4 bare metal.
const SMALL_SIZES := ["nano", "micro", "small", "medium", "large"]
const CLASSES := 5
## What stands for the type on the plate of a node that only leaves.
const RELEASED := "×"

## Type -> {vcpu, mem_gb, usd_h} (0 for what the feed does not say).
var specs := {}
## Worker id or name (lower case) -> type; host name -> type.
var workers := {}
var hosts := {}


static func parse(document: Variant) -> MachineTypes:
	var machines := MachineTypes.new()
	if not document is Dictionary:
		return machines
	var types: Variant = document.get("types")
	if types is Dictionary:
		for type in types:
			if types[type] is Dictionary:
				machines.learn(str(type), _number(types[type].get("vcpu")), _number(types[type].get("mem_gb")), _number(types[type].get("usd_h")))
	for pair in [["workers", machines.workers], ["hosts", machines.hosts]]:
		var named: Variant = document.get(pair[0])
		if named is Dictionary:
			for name in named:
				if named[name] is String and named[name]:
					pair[1][str(name).to_lower() if pair[0] == "workers" else str(name)] = named[name]
	return machines


## What the rest of a feed says about the types' sizes and prices (never over what is known,
## but the price list's price over any other), and the price list takes the prices it lacked.
func gather(fleet: Fleet) -> void:
	for type in fleet.cost.prices:
		learn(str(type), 0.0, 0.0, 0.0)
		specs[str(type)]["usd_h"] = float(fleet.cost.prices[type])
	if fleet.dispatch.known:
		for row in fleet.dispatch.options:
			learn(str(row["type"]), float(row["vcpu"]), float(row["mem_gb"]), float(row["usd_h"]))
	var entries: Dictionary = fleet.topology.scaling.get("entries", {})
	for which in entries:
		var options: Variant = entries[which].get("instance_options")
		for option in options if options is Array else []:
			if option is Dictionary and str(option.get("type", "")):
				learn(str(option["type"]), _number(option.get("vcpu")), _number(option.get("ram_gib")), 0.0)
	for type in fleet.solver.types:
		learn(type.instance_type, 0.0, 0.0, type.price)
	for type in specs:
		if float(specs[type]["usd_h"]) > 0.0 and not fleet.cost.prices.has(type):
			fleet.cost.prices[type] = float(specs[type]["usd_h"])


## The dearest price per hour among the types the fleet runs on now (the running machines of
## the cost view, the plan's nodes, the partitions' types; never 0): what a price's tone is a
## share of, on the plates and in the cost view's list of types alike.
func dearest(fleet: Fleet) -> float:
	var top := 0.0001
	for machine in fleet.cost.machines:
		if machine.running():
			top = maxf(top, price(machine.instance_type))
	for node in fleet.solver.nodes:
		top = maxf(top, price(node.instance_type))
	var entries: Dictionary = fleet.topology.scaling.get("entries", {})
	for which in entries:
		top = maxf(top, price(str(entries[which].get("instance_type", ""))))
	return top


## A type's price per hour (0 unknown): the one number the plates and the cost view share.
func price(type: String) -> float:
	return float(spec(type)["usd_h"])


## The tone of a price on the cost view's scale: its share of the dearest known type's, from
## the tint of a falling number through the money's to the tint of a rising one.
static func price_tone(share: float) -> Color:
	var at := sqrt(clampf(share, 0.0, 1.0))
	return CostOverlay.FALLING.lerp(CostOverlay.MONEY, at * 2.0) if at < 0.5 else CostOverlay.MONEY.lerp(CostOverlay.RISING, at * 2.0 - 1.0)


## Notes a type's size and price; a number already known stays.
func learn(type: String, vcpu: float, mem_gb: float, usd_h: float) -> void:
	if type.is_empty():
		return
	var spec: Dictionary = specs.get(type, {"vcpu": 0, "mem_gb": 0.0, "usd_h": 0.0})
	if int(spec["vcpu"]) <= 0 and vcpu > 0.0:
		spec["vcpu"] = int(vcpu)
	if float(spec["mem_gb"]) <= 0.0 and mem_gb > 0.0:
		spec["mem_gb"] = mem_gb
	if float(spec["usd_h"]) <= 0.0 and usd_h > 0.0:
		spec["usd_h"] = usd_h
	specs[type] = spec


## A type's {vcpu, mem_gb, usd_h}, 0 for what is not known.
func spec(type: String) -> Dictionary:
	return specs.get(type, {"vcpu": 0, "mem_gb": 0.0, "usd_h": 0.0})


## The largest memory and price among the known types (never 0): what the bars are shares of.
func most() -> Dictionary:
	var top := {"mem_gb": 0.001, "usd_h": 0.0001}
	for type in specs:
		for key in top:
			top[key] = maxf(top[key], float(specs[type][key]))
	return top


## The family of a type: what stands before its first dot (`m8i` of `m8i.xlarge`; the whole
## name without a dot).
static func family(type: String) -> String:
	return type.get_slice(".", 0).to_lower()


## The tone a type's chip wears: its family's, the same on every body.
static func tone(type: String) -> Color:
	var name := family(type)
	if name.is_empty():
		return OTHER_TONES[0]
	if "." in type and FAMILY_TONES.has(name[0]):
		return FAMILY_TONES[name[0]]
	return OTHER_TONES[absi(hash(name)) % OTHER_TONES.size()]


## What a family is for, in a word, from the letters its name starts with ("" for a name that
## says nothing), and `arm` after it for a family whose letters after the generation's digits
## carry a `g` (`r8g`, `c7gn`).
const FAMILY_WORDS := {"m": "general", "a": "general", "t": "burst", "c": "compute", "r": "memory", "x": "memory", "z": "memory", "g": "gpu", "p": "gpu", "i": "storage", "d": "storage", "h": "storage"}
## The sizes a chip's shape stands for, by size class.
const CLASS_WORDS := ["≤ large", "xl 2xl", "4xl 8xl", "> 8xl", "metal"]
## The most families a legend names; the rest are counted.
const LEGEND_FAMILIES := 6


static func family_word(type: String) -> String:
	var name := family(type)
	if name.is_empty() or not "." in type or not FAMILY_WORDS.has(name[0]):
		return ""
	var word: String = FAMILY_WORDS[name[0]]
	var digits := false
	for index in range(1, name.length()):
		if name[index].is_valid_int():
			digits = true
		elif digits and name[index] == "g":
			return word + " arm"
	return word


## What the chips in sight mean: {families: [{family, tone, word, count}] (the most worn first,
## LEGEND_FAMILIES at most), more (families left out), shapes: [{size_class, word, count}] (by
## size)} for `types`, an array of {type, vcpu} (a type once per body that wears it). Empty
## lists without types.
static func legend(types: Array) -> Dictionary:
	var families := {}
	var shapes := {}
	for entry in types:
		var type := str(entry.get("type", ""))
		if type.is_empty() or type == RELEASED:
			continue
		var name := family(type)
		if not families.has(name):
			families[name] = {"family": name, "tone": tone(type), "word": family_word(type), "count": 0}
		families[name]["count"] += 1
		var shape := size_class(type, int(entry.get("vcpu", 0)))
		if not shapes.has(shape):
			shapes[shape] = {"size_class": shape, "word": CLASS_WORDS[shape], "count": 0}
		shapes[shape]["count"] += 1
	var named: Array = families.values()
	named.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["count"] > b["count"] if a["count"] != b["count"] else str(a["family"]).naturalnocasecmp_to(str(b["family"])) < 0)
	var sizes: Array = shapes.values()
	sizes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["size_class"] < b["size_class"])
	return {"families": named.slice(0, LEGEND_FAMILIES), "more": maxi(named.size() - LEGEND_FAMILIES, 0), "shapes": sizes}


## The size class of a type (0..CLASSES-1) from its size word, else from its vcpus.
static func size_class(type: String, vcpu: int = 0) -> int:
	var size := type.get_slice(".", 1).to_lower() if "." in type else ""
	if size.begins_with("metal"):
		return 4
	if size in SMALL_SIZES:
		return 0
	if size.ends_with("xlarge"):
		var times := maxi(size.trim_suffix("xlarge").to_int(), 1)
		return 1 if times <= 2 else 2 if times <= 8 else 3
	return 0 if vcpu <= 2 else 1 if vcpu <= 8 else 2 if vcpu <= 32 else 3


## The type a worker runs on ("" when the feed names none).
func worker_type(world: World, fleet: Fleet, id: String) -> String:
	for node in fleet.solver.nodes:
		if node.worker_id == id and node.instance_type:
			return node.instance_type
	if workers.has(id.to_lower()):
		return workers[id.to_lower()]
	if world == null or not world.workers.has(id):
		return ""
	var name := world.worker_label(world.workers[id]).to_lower()
	if workers.has(name):
		return workers[name]
	var role := fleet.topology.role_of(id, world)
	if role["role"] == Topology.ROLE_EXEC_HOST:
		return named_host_type(fleet, str(role["which"]))
	return ""


## The type a fleet host runs on ("" when the feed names none).
func host_type(fleet: Fleet, host: Fleet.Host) -> String:
	if host == null:
		return ""
	var named := named_host_type(fleet, host.name)
	if named:
		return named
	var scaled := str(fleet.topology.scaling_of(host.partition).get("instance_type", "")) if host.partition else ""
	if scaled:
		return scaled
	for pool in fleet.solver.pools:
		if pool.holds(host.arch) and pool.instance_type:
			return pool.instance_type
	return ""


## The type of the machine the feed names for a host by its name alone.
func named_host_type(fleet: Fleet, name: String) -> String:
	var machine := fleet.cost.machine_of(name)
	if machine and machine.instance_type:
		return machine.instance_type
	return str(hosts.get(name, ""))


## The type a federation's node runs on: its own word, else the fleet host of its name.
func instance_type(fleet: Fleet, instance: Federation.Instance) -> String:
	if instance == null:
		return ""
	if instance.instance_type:
		return instance.instance_type
	for host in fleet.hosts:
		if host.name == instance.node:
			return host_type(fleet, host)
	return named_host_type(fleet, instance.node)


## What the plan decides for a worker: {} for nothing, else {release: true, to: the type that
## replaces its type ("" when it only leaves)}.
static func worker_decision(solver: Solver, id: String) -> Dictionary:
	if not solver.known:
		return {}
	for node in solver.nodes:
		if node.worker_id == id and node.release:
			for pair in solver.replacements():
				if pair["from"] == node.instance_type:
					return {"release": true, "to": str(pair["to"])}
			return {"release": true, "to": ""}
	return {}


## The hosts the plan's pools release, by name (Solver.released_hosts).
static func released_hosts(fleet: Fleet) -> Dictionary:
	var names := {}
	if fleet.solver.known:
		for pool in fleet.solver.host_pools():
			if pool.release > 0:
				for name in Solver.released_hosts(pool, fleet.hosts):
					names[name] = true
	return names


## What the plan decides for a host that runs on `type`: released ({release: true, to: ""}),
## or its pool has moved to another type ({release: false, to: that type}); {} for nothing.
static func host_decision(fleet: Fleet, host: Fleet.Host, type: String, released: Dictionary) -> Dictionary:
	if not fleet.solver.known or host == null:
		return {}
	if released.has(host.name):
		return {"release": true, "to": ""}
	for pool in fleet.solver.host_pools():
		if pool.holds(host.arch) and pool.instance_type and type and pool.instance_type != type:
			return {"release": false, "to": pool.instance_type}
	return {}


## A body's plate in numbers, in the shape of the server's (Dispatch.plate) so one drawing
## serves both: {type, short, tone, size_class, vcpu, pips, pip_share, mem_gb, mem_share,
## price ("" unknown), price_share, requested (short; RELEASED for a node that only leaves; ""
## for none), requested_type, release, delta, cheaper, requested_vcpu, requested_mem_gb,
## requested_mem_share, usd_h, price_tone (with a price: its tone on the cost view's scale), tip
## (lines)}; {} without a type. `delta` is what the decision changes per hour: the price of the
## type it is on its way to less its own, all of its own for a node that only leaves. `vcpu` stands in when the type's size
## is not known (a host's own count of cpus); `decision` is worker_decision's or
## host_decision's; `words` are extra lines for the hover.
func plate(type: String, name: String = "", vcpu: int = 0, decision: Dictionary = {}, words: PackedStringArray = PackedStringArray()) -> Dictionary:
	if type.is_empty():
		return {}
	var own := spec(type)
	var cpus := int(own["vcpu"]) if int(own["vcpu"]) > 0 else vcpu
	var memory := float(own["mem_gb"])
	var price := float(own["usd_h"])
	var top := most()
	var to := str(decision.get("to", ""))
	var release: bool = decision.get("release", false)
	var pending := not decision.is_empty() and (release or (to and to != type))
	var asked := spec(to) if to else {"vcpu": 0, "mem_gb": 0.0, "usd_h": 0.0}
	var share := Dispatch.pip_share(maxi(cpus, int(asked["vcpu"])))
	var priced := pending and price > 0.0 and (float(asked["usd_h"]) > 0.0 if to else release)
	var delta := (float(asked["usd_h"]) if to else 0.0) - price
	var tip := PackedStringArray(["%s runs on %s" % [name, type] if name else type])
	var numbers := PackedStringArray()
	if cpus > 0:
		numbers.append("%d vcpu" % cpus)
	if memory > 0.0:
		numbers.append("%s GiB" % String.num(memory, 1).trim_suffix(".0"))
	if price > 0.0:
		numbers.append(Dispatch.price_text(price))
	if not numbers.is_empty():
		tip.append(" · ".join(numbers))
	tip.append_array(words)
	if pending:
		tip.append("the plan releases it%s" % (", %s takes its place" % to if to else "") if release else "its pool moved to %s" % to)
	var result := {"type": type, "short": WorkerFacts.short_type(type), "tone": tone(type), "usd_h": price, "size_class": size_class(type, cpus), "vcpu": cpus,
		"pips": ceili(float(cpus) / share) if cpus > 0 else 0, "pip_share": share, "mem_gb": memory, "mem_share": sqrt(clampf(memory / float(top["mem_gb"]), 0.0, 1.0)),
		"price": Dispatch.price_text(price) if price > 0.0 else "", "price_share": clampf(price / float(top["usd_h"]), 0.0, 1.0),
		"requested": "" if not pending else WorkerFacts.short_type(to) if to else RELEASED, "requested_type": to if pending else "", "release": pending and release,
		"delta": InstanceLever.price_text(delta) if priced else "", "cheaper": priced and delta < 0.0,
		"requested_vcpu": int(asked["vcpu"]) if pending else 0, "requested_mem_gb": float(asked["mem_gb"]) if pending else 0.0,
		"requested_mem_share": sqrt(clampf(float(asked["mem_gb"]) / float(top["mem_gb"]), 0.0, 1.0)) if pending else 0.0, "tip": tip}
	if price > 0.0:
		result["price_tone"] = price_tone(price / float(top["usd_h"]))  # rows() tones it against the dearest type in use
	return result


## The plates of a system's bodies: [{kind, id, plate}] for every worker, fleet host (with
## `moons`, the hosts in sight) and federation node (`federation`, FederationShow) the feed
## names a type for. A federation's node that stands on a fleet host is that host's plate.
func rows(world: World, fleet: Fleet, moons: FleetMoons = null, federation: FederationShow = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null or fleet == null:
		return result
	for id in world.workers:
		var type := worker_type(world, fleet, id)
		if type.is_empty():
			continue
		var role := fleet.topology.role_of(id, world)
		var words := PackedStringArray()
		if role["role"] == Topology.ROLE_DISPATCHER:
			words.append("dispatches into %s" % role["which"])
		elif role["role"] == Topology.ROLE_EXEC_HOST:
			words.append("exec host %s" % role["which"])
		result.append({"kind": "worker", "id": id, "plate": plate(type, world.worker_label(world.workers[id]), 0, worker_decision(fleet.solver, id), words)})
	var plated := {}
	if moons:
		var released := released_hosts(fleet)
		for name in moons.moons:
			var host: Fleet.Host = moons.moons[name].host
			var type := host_type(fleet, host)
			if type.is_empty():
				continue
			var machine := fleet.cost.machine_of(name)
			var words := PackedStringArray()
			if host.partition:
				words.append(host.partition)
			if machine and machine.capacity:
				words.append(machine.capacity)
			if words.size() == 2:
				words = PackedStringArray([" · ".join(words)])
			plated[name] = true
			result.append({"kind": "moon", "id": name, "plate": plate(type, name, host.cpus_total, host_decision(fleet, host, type, released), words)})
	for id in federation.spots if federation else {}:
		var spot: FederationShow.Spot = federation.spots[id]
		if spot.gone or (spot.hosted and plated.has(spot.node)):
			continue
		var type := instance_type(fleet, spot.instance)
		if type:
			result.append({"kind": "federation", "id": id, "plate": plate(type, spot.node if spot.node else id, 0, {}, PackedStringArray(["an instance and its worker"]))})
	var top := dearest(fleet)
	for row in result:
		if float(row["plate"]["usd_h"]) > 0.0:
			row["plate"]["price_tone"] = price_tone(float(row["plate"]["usd_h"]) / top)
	return result


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0

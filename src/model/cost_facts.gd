# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CostFacts
extends RefCounted
## What one body costs, for the cost view (`of`): {amount, detail, rate, kinds}. The server stands
## for everything (the burn per hour, the day so far, the split by kind); a fleet host is its
## machine (its price, what it cost since it launched); a dispatching worker is its partition's
## machines and an exec host its own, any other worker the machine its plate names (the type
## and price of MachineTypes, the plates' own source); the server's `types` tell its burn by
## instance type (Cost.by_type); an evaluation and a build are what the ledger charged them;
## a cache is its stored bytes at the storage price; a queued pull request is its evaluation. A
## body nothing is known about gets {} and shows nothing, never a zero. Estimates on the feed's
## prices (Cost.basis), not a bill. Pure.


## `amount` is the number the body wears (`value` with its `unit`: "/h", "/mo" or "" for money
## spent, so the view can show the number on its way to a new one), `detail` the second line a
## picked body adds, `rate` the body's price per hour (0 when it has none; the bars compare it),
## `kinds` the server's split, each part with the `count` of machines running in it.
static func of(kind: String, id: String, cost: Cost, ledger: CostLedger, world: World, fleet: Fleet, now: float, day_from: float, ship_evaluation: String = "") -> Dictionary:
	if cost == null or not cost.any():
		return {}
	match kind:
		"sun":
			var burn := server(cost, ledger, now, day_from)
			if fleet and not burn.is_empty():
				burn["dearest"] = fleet.machine_types.dearest(fleet)
			return burn
		"moon":
			return host(cost, id, now)
		"worker":
			return worker(cost, world, fleet, id, now)
		"evaluation":
			return charged(ledger.evaluation(id), ledger.rate_of(id)) if ledger else {}
		"build":
			return build(ledger, world, id)
		"cache":
			return cache(cost, world, id)
		"ship":
			return charged(ledger.evaluation(ship_evaluation), ledger.rate_of(ship_evaluation)) if ledger and ship_evaluation else {}
	return {}


static func server(cost: Cost, ledger: CostLedger, now: float, day_from: float) -> Dictionary:
	var burn := cost.burn()
	if burn["total"] <= 0.0:
		return {}
	var today := cost.spent(day_from, now)
	var day := cost.spent(now - Cost.DAY, now)
	var kinds: Array[Dictionary] = []
	for kind in Cost.KINDS + ["storage"]:
		if burn["kinds"].get(kind, 0.0) > 0.0:
			kinds.append({"kind": kind, "rate": burn["kinds"][kind], "share": burn["kinds"][kind] / burn["total"], "count": int(burn["counts"].get(kind, 0)), "color": Cost.color_of(kind)})
	var detail := "%s today · %s in 24 h" % [Cost.money(today["total"]), Cost.money(day["total"])]
	if burn["unpriced"] > 0:
		detail += " · %d unpriced" % burn["unpriced"]
	return {"amount": Cost.per_hour(burn["total"]), "value": burn["total"], "unit": "/h", "detail": detail, "rate": burn["total"], "kinds": kinds, "basis": cost.basis,
		"today": today["total"], "day": day["total"], "idle": ledger.idle if ledger else 0.0, "machines": burn["machines"], "types": cost.by_type()}


static func host(cost: Cost, name: String, now: float) -> Dictionary:
	var machine := cost.machine_of(name)
	if machine == null or not cost.priced(machine):
		return {}
	var parts := maxi(machine.hosts.size(), 1)
	var rate := cost.rate_of(machine) / parts
	var since := cost.spent_since_launch(machine, now) / parts
	var detail := machine.instance_type
	if machine.capacity:
		detail += " · " + machine.capacity
	if since > 0.0:
		detail += " · %s since launch" % Cost.money(since)
	return {"amount": Cost.per_hour(rate), "value": rate, "unit": "/h", "detail": detail, "rate": rate}


static func worker(cost: Cost, world: World, fleet: Fleet, id: String, now: float) -> Dictionary:
	if world == null or fleet == null or not world.workers.has(id):
		return {}
	var role := fleet.topology.role_of(id, world)
	match role["role"]:
		Topology.ROLE_EXEC_HOST:
			return host(cost, str(role["which"]), now)
		Topology.ROLE_DISPATCHER:
			var names := []
			for candidate in fleet.hosts:
				if (candidate.partition if candidate.partition else FleetMoons.pool_label(candidate.arch)) == role["which"]:
					names.append(candidate.name)
			var pool := cost.pool(names, now)
			if pool["rate"] <= 0.0:
				return {}
			return {"amount": Cost.per_hour(pool["rate"]), "value": pool["rate"], "unit": "/h", "detail": "%d machines · %s since launch" % [pool["machines"], Cost.money(pool["spent"])], "rate": pool["rate"]}
	# any other worker is its own machine, by the type and the price its plate shows (MachineTypes)
	var type := fleet.machine_types.worker_type(world, fleet, id)
	var rate := fleet.machine_types.price(type) if type else 0.0
	if rate <= 0.0:
		return {}
	return {"amount": Cost.per_hour(rate), "value": rate, "unit": "/h", "detail": type, "rate": rate}


## What the ledger charged (`amount`), with the share of the burn it takes now.
static func charged(amount: float, rate: float) -> Dictionary:
	if amount <= 0.0:
		return {}
	return {"amount": Cost.money(amount), "value": amount, "unit": "", "detail": "%s now" % Cost.per_hour(rate) if rate > 0.0 else "so far", "rate": rate}


## A build by the console's id (`<evaluation>/<build>`): the ledger knows it by its own id or by
## its derivation build.
static func build(ledger: CostLedger, world: World, id: String) -> Dictionary:
	if ledger == null or world == null:
		return {}
	var parts := id.split("/", true, 1)
	if parts.size() != 2 or not world.evaluations.has(parts[0]) or not world.evaluations[parts[0]].builds.has(parts[1]):
		return {}
	var body: Bodies.Build = world.evaluations[parts[0]].builds[parts[1]]
	return charged(maxf(ledger.build(body.id), ledger.build(body.derivation_build)), 0.0)


static func cache(cost: Cost, world: World, id: String) -> Dictionary:
	if world == null or not world.caches.has(id):
		return {}
	var name := world.whole_name(id, world.cache_label(world.caches[id]))
	var month := cost.cache_month(name)
	if month <= 0.0:
		return {}
	return {"amount": "%s/mo" % Cost.money(month), "value": month, "unit": "/mo", "detail": "%s stored" % Cost.size_text(cost.cache_bytes(name)), "rate": month / Cost.MONTH_HOURS}


## A number as a body wears it: the money with its unit ("" for nothing).
static func amount_text(value: float, unit: String) -> String:
	var text := Cost.money(value)
	return text + unit if text else ""

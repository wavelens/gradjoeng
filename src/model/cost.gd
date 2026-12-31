# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Cost
extends RefCounted
## What the fleet's machines cost, from the feed's `cost` object (see README): every machine with
## its kind, instance type, launch time and the fleet hosts on it, the hourly price of each
## instance type, the price of a stored GB-month and the bytes each cache stores. Every number
## made from it is an estimate: the feed's prices times time, on the basis the feed names (`list
## price` by default), never a bill. A machine without a price counts nothing and is counted as
## `unpriced`. Pure.

const HOUR := 3600.0
const DAY := 86400.0
const GB := 1073741824.0
## Hours in the month a GB-month is priced for.
const MONTH_HOURS := 730.0
## The kinds the split shows, in order; another kind falls under the last.
const KINDS := ["x86", "arm", "gpu", "exec", "system"]
const KIND_COLORS := {"x86": Color("3c96ff"), "arm": Color("32f078"), "gpu": Color("ff8cdc"), "exec": Color("ffc846"), "system": Color("9696d2"), "storage": Color("aa5aff")}


class Machine:
	var group := ""
	var kind := "system"
	var instance_type := ""
	var capacity := ""
	## Unix seconds it launched (0 unknown) and ended (0 while it runs).
	var launched_at := 0.0
	var ended_at := 0.0
	var hosts: PackedStringArray = []

	func running() -> bool:
		return ended_at <= 0.0


var known := false
var currency := "USD"
var basis := "list price"
var error := ""
## Instance type -> price per hour.
var prices := {}
var storage_gb_month := 0.0
var machines: Array[Machine] = []
## Cache name (lower case) -> {name, stored_bytes, sent_bytes}.
var caches := {}
var _by_host := {}


static func parse(raw: Variant) -> Cost:
	var cost := Cost.new()
	if not raw is Dictionary:
		return cost
	cost.known = raw.get("known", true) is bool and raw.get("known", true)
	cost.currency = str(raw.get("currency", "USD"))
	cost.basis = str(raw.get("basis", "list price"))
	cost.error = str(raw.get("error", ""))
	var prices_: Variant = raw.get("prices")
	if prices_ is Dictionary:
		var instances: Variant = prices_.get("instances")
		if instances is Dictionary:
			for type in instances:
				if _is_number(instances[type]) and float(instances[type]) > 0.0:
					cost.prices[str(type)] = float(instances[type])
		cost.storage_gb_month = _number(prices_.get("storage_gb_month"))
	for row in raw.get("machines") if raw.get("machines") is Array else []:
		if not row is Dictionary:
			continue
		var machine := Machine.new()
		machine.group = str(row.get("group", ""))
		var kind := str(row.get("kind", "")).to_lower()
		machine.kind = kind if kind in KINDS else "system"
		machine.instance_type = str(row.get("instance_type", ""))
		machine.capacity = str(row.get("capacity", ""))
		machine.launched_at = _number(row.get("launched_at"))
		machine.ended_at = _number(row.get("ended_at"))
		for host in row.get("hosts") if row.get("hosts") is Array else []:
			machine.hosts.append(str(host))
			if machine.running():
				cost._by_host[str(host)] = machine
		cost.machines.append(machine)
	for row in raw.get("caches") if raw.get("caches") is Array else []:
		if row is Dictionary and str(row.get("name", "")):
			cost.caches[str(row["name"]).to_lower()] = {"name": str(row["name"]), "stored_bytes": _number(row.get("stored_bytes")), "sent_bytes": _number(row.get("sent_bytes_24h"))}
	return cost


## Whether there is anything to show: a feed that said what the machines or the caches are.
func any() -> bool:
	return known and (not machines.is_empty() or not caches.is_empty())


## A machine's price per hour (0 without a price for its type).
func rate_of(machine: Machine) -> float:
	return float(prices.get(machine.instance_type, 0.0)) if machine else 0.0


func priced(machine: Machine) -> bool:
	return machine != null and prices.has(machine.instance_type)


## The machine a fleet host runs on (null when the feed names none).
func machine_of(host: String) -> Machine:
	return _by_host.get(host)


## What a machine cost between two times: its price times the part of [from, to] it ran in (from
## its launch, or `from` when the launch is unknown, to its end or `to`).
func spent_by(machine: Machine, from: float, to: float) -> float:
	var start := maxf(from, machine.launched_at)
	var end := to if machine.running() else minf(to, machine.ended_at)
	return rate_of(machine) * maxf(0.0, end - start) / HOUR


## What a running machine has cost since it launched (0 with the launch unknown).
func spent_since_launch(machine: Machine, now: float) -> float:
	if machine == null or machine.launched_at <= 0.0:
		return 0.0
	return spent_by(machine, machine.launched_at, now)


## The burn now: {total, kinds: {kind: per hour}, counts: {kind: priced machines running},
## machines, unpriced} over the running machines, the caches' storage as the kind `storage`.
func burn() -> Dictionary:
	var kinds := {}
	var counts := {}
	var total := 0.0
	var count := 0
	var unpriced := 0
	for machine in machines:
		if not machine.running():
			continue
		count += 1
		if not priced(machine):
			unpriced += 1
			continue
		kinds[machine.kind] = kinds.get(machine.kind, 0.0) + rate_of(machine)
		counts[machine.kind] = counts.get(machine.kind, 0) + 1
		total += rate_of(machine)
	var storage := storage_rate()
	if storage > 0.0:
		kinds["storage"] = storage
		total += storage
	return {"total": total, "kinds": kinds, "counts": counts, "machines": count, "unpriced": unpriced}


## The running, priced machines by instance type: [{type, count, rate (all of them, per hour),
## each (one, per hour), kinds}], the dearest type first. Their rates and the storage's sum to
## the burn's total: the burn, told by type.
func by_type() -> Array[Dictionary]:
	var found := {}
	for machine in machines:
		if not machine.running() or not priced(machine):
			continue
		if not found.has(machine.instance_type):
			found[machine.instance_type] = {"type": machine.instance_type, "count": 0, "rate": 0.0, "each": rate_of(machine), "kinds": {}}
		var row: Dictionary = found[machine.instance_type]
		row["count"] += 1
		row["rate"] += rate_of(machine)
		row["kinds"][machine.kind] = true
	var rows: Array[Dictionary] = []
	rows.assign(found.values())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["rate"] > b["rate"] if a["rate"] != b["rate"] else str(a["type"]) < str(b["type"]))
	return rows


## What everything cost between two times: {total, kinds}; the machines that came and went in
## between count for the time they ran, the storage for the whole span at today's size.
func spent(from: float, to: float) -> Dictionary:
	var kinds := {}
	var total := 0.0
	for machine in machines:
		var amount := spent_by(machine, from, to)
		if amount > 0.0:
			kinds[machine.kind] = kinds.get(machine.kind, 0.0) + amount
			total += amount
	var storage := storage_rate() * maxf(0.0, to - from) / HOUR
	if storage > 0.0:
		kinds["storage"] = storage
		total += storage
	return {"total": total, "kinds": kinds}


## The running machines of a set of fleet hosts as one: {rate, spent (since each launched),
## machines, hosts}; a machine with several of the hosts counts once.
func pool(hosts: Array, now: float) -> Dictionary:
	var seen := {}
	var rate := 0.0
	var spent_ := 0.0
	for host in hosts:
		var machine := machine_of(str(host))
		if machine == null or seen.has(machine) or not priced(machine):
			continue
		seen[machine] = true
		rate += rate_of(machine)
		spent_ += spent_since_launch(machine, now)
	return {"rate": rate, "spent": spent_, "machines": seen.size(), "hosts": hosts.size()}


## What a cache's stored bytes cost a month (0 when the feed has no size or no price for it).
func cache_month(name: String) -> float:
	var entry: Dictionary = caches.get(name.to_lower(), {})
	return float(entry.get("stored_bytes", 0.0)) / GB * storage_gb_month


func cache_bytes(name: String) -> float:
	return float(caches.get(name.to_lower(), {}).get("stored_bytes", 0.0))


## Every cache's storage per hour.
func storage_rate() -> float:
	var total := 0.0
	for name in caches:
		total += cache_month(name)
	return total / MONTH_HOURS


## The start of the day `now` falls in, in the clock `offset` seconds from UTC.
static func day_start(now: float, offset: float = 0.0) -> float:
	return floorf((now + offset) / DAY) * DAY - offset


## An amount as money: `$0.42`, `$12.30`, `$1,234`, `<$0.01` for a trace; "" for nothing.
static func money(amount: float) -> String:
	if amount <= 0.0:
		return ""
	if amount < 0.005:
		return "<$0.01"
	if amount < 100.0:
		return "$%.2f" % amount
	var whole := str(roundi(amount))
	var grouped := ""
	for index in whole.length():
		if index > 0 and (whole.length() - index) % 3 == 0:
			grouped += ","
		grouped += whole[index]
	return "$" + grouped


## A rate as money per hour (`$1.07/h`); "" for nothing.
static func per_hour(rate: float) -> String:
	var text := money(rate)
	return "%s/h" % text if text else ""


## Bytes in a readable unit (`415 GB`, `1.2 TB`).
static func size_text(bytes: float) -> String:
	if bytes >= GB * 1024.0:
		return "%.1f TB" % (bytes / GB / 1024.0)
	if bytes >= GB:
		return "%d GB" % roundi(bytes / GB)
	return "%d MB" % roundi(bytes / 1048576.0)


static func color_of(kind: String) -> Color:
	return KIND_COLORS.get(kind, KIND_COLORS["system"])


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0

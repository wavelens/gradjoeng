# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const T0 := 1000000.0
const HOUR := 3600.0


## A feed with two x86 hosts on a machine each, an arm host, a system machine no host is on, a
## machine of an unpriced type, one that ended an hour ago, and a cache of 100 GB.
static func feed() -> Dictionary:
	return {
		"polled_at": "2026-01-01T00:00:00Z",
		"nodes": [
			{"name": "x86-0", "arch": "x86_64", "partition": "x86", "state": "allocated", "cpus_alloc": 16, "cpus_total": 16, "jobs": ["7", "8"]},
			{"name": "x86-1", "arch": "x86_64", "partition": "x86", "state": "idle", "cpus_alloc": 0, "cpus_total": 16, "jobs": []},
			{"name": "arm-0", "arch": "aarch64", "partition": "arm", "state": "allocated", "cpus_alloc": 16, "cpus_total": 16, "jobs": ["9"]},
		],
		"jobs": [
			{"id": "7", "name": "job seven", "partition": "x86", "node": "x86-0", "state": "running", "elapsed_s": 0, "evaluations": [{"id": "e1", "build": "b1"}, {"id": "e2", "build": "b2", "shared": true}]},
			{"id": "8", "name": "job eight", "partition": "x86", "node": "x86-0", "state": "running", "elapsed_s": 1800, "evaluations": [{"id": "e1", "build": "b3"}]},
			{"id": "9", "name": "job nine", "partition": "arm", "node": "arm-0", "state": "running", "elapsed_s": 0},
		],
		"cost": {"known": true, "currency": "USD", "basis": "list price",
			"prices": {"instances": {"big.x86": 2.0, "big.arm": 1.0, "small.sys": 0.5}, "storage_gb_month": 0.073},
			"machines": [
				{"group": "x86", "kind": "x86", "instance_type": "big.x86", "capacity": "on-demand", "launched_at": T0 - 2.0 * HOUR, "ended_at": 0, "hosts": ["x86-0"]},
				{"group": "x86", "kind": "x86", "instance_type": "big.x86", "capacity": "spot", "launched_at": T0 - 10.0 * HOUR, "ended_at": 0, "hosts": ["x86-1"]},
				{"group": "arm", "kind": "arm", "instance_type": "big.arm", "capacity": "on-demand", "launched_at": T0 - 1.0 * HOUR, "ended_at": 0, "hosts": ["arm-0"]},
				{"group": "system", "kind": "system", "instance_type": "small.sys", "capacity": "on-demand", "launched_at": T0 - 100.0 * HOUR, "ended_at": 0, "hosts": []},
				{"group": "odd", "kind": "weird", "instance_type": "no.price", "capacity": "", "launched_at": T0 - HOUR, "ended_at": 0, "hosts": []},
				{"group": "x86", "kind": "x86", "instance_type": "big.x86", "capacity": "on-demand", "launched_at": T0 - 5.0 * HOUR, "ended_at": T0 - HOUR, "hosts": []},
			],
			"caches": [{"name": "Main", "stored_bytes": 100.0 * Cost.GB, "sent_bytes_24h": 5.0 * Cost.GB}]},
	}


func test_the_feed_parses_into_machines_prices_and_caches() -> void:
	var cost := Fleet.parse(feed()).cost
	check(cost.any() and cost.known, "known")
	equal([cost.machines.size(), cost.prices.size(), cost.basis, cost.currency], [6, 3, "list price", "USD"])
	equal([cost.machine_of("x86-0").instance_type, cost.machine_of("x86-1").capacity, cost.machine_of("nowhere")], ["big.x86", "spot", null])
	equal(cost.machines[4].kind, "system", "a kind the console does not know falls under system")
	check(not Cost.parse(null).any() and not Cost.parse({}).any() and not Fleet.parse({"nodes": []}).cost.any(), "no cost object, nothing to show")
	check(not Cost.parse({"known": false, "machines": [{"instance_type": "big.x86"}]}).any(), "a feed that has not read yet shows nothing")


func test_the_burn_sums_the_running_priced_machines_by_kind() -> void:
	var burn := Fleet.parse(feed()).cost.burn()
	near(burn["kinds"]["x86"], 4.0)
	near(burn["kinds"]["arm"], 1.0)
	near(burn["kinds"]["system"], 0.5)
	near(burn["kinds"]["storage"], 7.3 / Cost.MONTH_HOURS)
	near(burn["total"], 5.5 + 0.01)
	equal([burn["machines"], burn["unpriced"]], [5, 1], "the ended machine burns nothing, the unpriced one is counted as such")


func test_spend_counts_each_machine_for_the_time_it_ran_in_the_span() -> void:
	var cost := Fleet.parse(feed()).cost
	var day := cost.spent(T0 - 24.0 * HOUR, T0)
	# x86: 2 h + 10 h + the ended one's 4 h, at 2.0; arm: 1 h at 1.0; system: 24 h at 0.5
	near(day["kinds"]["x86"], 32.0)
	near(day["kinds"]["arm"], 1.0)
	near(day["kinds"]["system"], 12.0)
	near(day["total"], 45.0 + 24.0 * 0.01)
	var last_hour := cost.spent(T0 - HOUR, T0)
	near(last_hour["kinds"]["x86"], 4.0, 1e-4, "the machine that ended an hour ago is outside the last hour")
	near(cost.spent_since_launch(cost.machine_of("x86-1"), T0), 20.0)
	near(cost.spent(T0, T0)["total"], 0.0)


func test_a_pool_counts_each_machine_once() -> void:
	var cost := Fleet.parse(feed()).cost
	var pool := cost.pool(["x86-0", "x86-1", "x86-0", "gone-9"], T0)
	near(pool["rate"], 4.0)
	near(pool["spent"], 24.0)
	equal(pool["machines"], 2)
	near(cost.pool([], T0)["rate"], 0.0)


func test_a_cache_costs_its_stored_bytes_a_month() -> void:
	var cost := Fleet.parse(feed()).cost
	near(cost.cache_month("main"), 7.3, 1e-4, "the name's case aside")
	near(cost.cache_month("other"), 0.0)
	equal(Cost.size_text(cost.cache_bytes("MAIN")), "100 GB")


func test_money_reads_as_money() -> void:
	equal([Cost.money(0.0), Cost.money(-1.0), Cost.money(0.001), Cost.money(0.42), Cost.money(12.3), Cost.money(1234.4), Cost.money(1234567.0)],
		["", "", "<$0.01", "$0.42", "$12.30", "$1,234", "$1,234,567"])
	equal([Cost.per_hour(1.0672), Cost.per_hour(0.0)], ["$1.07/h", ""])
	equal([Cost.size_text(1.5 * 1024.0 * Cost.GB), Cost.size_text(512.0 * 1048576.0)], ["1.5 TB", "512 MB"])
	near(Cost.day_start(86400.0 * 3.0 + 5000.0), 86400.0 * 3.0)
	near(Cost.day_start(86400.0 * 3.0 + 5000.0, -7200.0), 86400.0 * 2.0 + 7200.0, 1e-4, "two hours behind UTC the day started two hours later")


func test_a_shared_host_splits_its_price_among_its_jobs_and_their_evaluations() -> void:
	var fleet := Fleet.parse(feed())
	var ledger := CostLedger.new()
	ledger.step(fleet.cost, fleet, HOUR)
	# x86-0 at 2.0/h runs jobs 7 and 8: 1.0 each for the hour; job 8 ran 30 min before: +0.5
	near(ledger.job("7"), 1.0)
	near(ledger.job("8"), 1.5)
	# job 7 builds for e1 and e2 (0.5 each); job 8 for e1 alone
	near(ledger.evaluation("e1"), 2.0)
	near(ledger.evaluation("e2"), 0.5)
	near(ledger.build("b1"), 0.5)
	near(ledger.build("b3"), 1.5)
	near(ledger.rate_of("e1"), 1.5, 1e-4, "half of one job's dollar an hour and all of the other's")
	near(ledger.rate_of("e2"), 0.5)
	# the arm job names no evaluation: it keeps its hour
	near(ledger.job("9"), 1.0)
	near(ledger.attributed(), 3.5)
	ledger.step(fleet.cost, fleet, HOUR)
	near(ledger.job("8"), 2.5, 1e-4, "the time before the console is charged once")


func test_a_host_that_outlives_its_jobs_spends_on_idle() -> void:
	var fleet := Fleet.parse(feed())
	var ledger := CostLedger.new()
	ledger.step(fleet.cost, fleet, HOUR)
	near(ledger.idle, 2.0, 1e-4, "x86-1 ran the hour with no job")
	var later := feed()
	later["jobs"] = []
	for node in later["nodes"]:
		node["jobs"] = []
	var emptied := Fleet.parse(later)
	ledger.step(emptied.cost, emptied, HOUR)
	near(ledger.idle, 2.0 + 5.0, 1e-4, "every host idles now: 2 + 2 + 1")
	near(ledger.evaluation("e1"), 2.0, 1e-4, "what the evaluation was charged stays")
	near(ledger.rate_of("e1"), 0.0, 1e-4, "and it takes nothing of the burn now")


func test_nothing_known_charges_nothing() -> void:
	var ledger := CostLedger.new()
	var bare := Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64", "state": "allocated", "jobs": ["7"]}], "jobs": [{"id": "7", "node": "x86-0", "state": "running"}]})
	ledger.step(bare.cost, bare, HOUR)
	ledger.step(null, null, HOUR)
	equal([ledger.jobs.size(), ledger.evaluations.size(), ledger.idle], [0, 0, 0.0])
	var unpriced := feed()
	unpriced["cost"]["prices"]["instances"] = {}
	var fleet := Fleet.parse(unpriced)
	ledger.step(fleet.cost, fleet, HOUR)
	equal([ledger.jobs.size(), ledger.idle], [0, 0.0], "machines without a price spend nothing")


func test_every_body_wears_its_own_number_and_an_unknown_one_none() -> void:
	var fleet := Fleet.parse(feed())
	var cost := fleet.cost
	var ledger := CostLedger.new()
	ledger.step(cost, fleet, HOUR)
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building", "ci-smoke"))
	world.apply(Effects.EvaluationChanged.new("e9", "queued", "ci-docs"))
	world.apply(Effects.CachesListed.new({"c1": "main", "c2": "mirror"}))
	world.apply(Effects.WorkerMessage.new("w-plain", true, "assign_job", 1))
	var server := CostFacts.of("sun", "", cost, ledger, world, fleet, T0, T0 - 2.0 * HOUR)
	equal([server["amount"], server["basis"], server["kinds"].map(func(part: Dictionary) -> String: return part["kind"])], ["$5.51/h", "list price", ["x86", "arm", "system", "storage"]])
	check(server["detail"].begins_with("$12.02 today · $45.24 in 24 h") and server["detail"].ends_with("1 unpriced"), "the day so far, the last 24 h, the unpriced machines: %s" % server["detail"])
	var host := CostFacts.of("moon", "x86-1", cost, ledger, world, fleet, T0, T0)
	equal([host["amount"], host["detail"]], ["$2.00/h", "big.x86 · spot · $20.00 since launch"])
	equal(CostFacts.of("moon", "gone-9", cost, ledger, world, fleet, T0, T0), {})
	var evaluation := CostFacts.of("evaluation", "e1", cost, ledger, world, fleet, T0, T0)
	equal([evaluation["amount"], evaluation["detail"]], ["$2.00", "$1.50/h now"])
	equal(CostFacts.of("evaluation", "e9", cost, ledger, world, fleet, T0, T0), {}, "an evaluation nothing was charged to shows nothing, not $0.00")
	equal(CostFacts.of("ship", "org-a/repo-a#42", cost, ledger, world, fleet, T0, T0, "e2")["amount"], "$0.50", "a queued pull request wears its evaluation's")
	equal(CostFacts.of("ship", "org-a/repo-a#43", cost, ledger, world, fleet, T0, T0, ""), {})
	var cache := CostFacts.of("cache", "c1", cost, ledger, world, fleet, T0, T0)
	equal([cache["amount"], cache["detail"]], ["$7.30/mo", "100 GB stored"])
	equal(CostFacts.of("cache", "c2", cost, ledger, world, fleet, T0, T0), {})
	equal(CostFacts.of("worker", "w-plain", cost, ledger, world, fleet, T0, T0), {}, "a worker with no role in the fleet has no machine to cost")
	equal(CostFacts.of("beacon", "x", cost, ledger, world, fleet, T0, T0), {})
	equal(CostFacts.of("sun", "", Cost.new(), ledger, world, fleet, T0, T0), {}, "no cost feed, no cost view numbers")


func test_a_dispatching_worker_wears_its_partitions_machines() -> void:
	var document := feed()
	document["topology"] = {"dispatchers": {"x86": {"worker": "^w-x86"}}}
	var fleet := Fleet.parse(document)
	var world := World.new()
	world.apply(Effects.WorkerMessage.new("w-x86-1", true, "assign_job", 1))
	world.apply(Effects.Names.new({"w-x86-1": "w-x86-1"}))
	var facts := CostFacts.of("worker", "w-x86-1", fleet.cost, CostLedger.new(), world, fleet, T0, T0)
	equal([facts["amount"], facts["detail"]], ["$4.00/h", "2 machines · $24.00 since launch"])


func test_the_bar_compares_a_rate_with_the_dearest_body() -> void:
	var rows: Array[Dictionary] = [{"kind": "sun", "rate": 100.0}, {"kind": "moon", "rate": 2.0}, {"kind": "worker", "rate": 4.0}, {"kind": "evaluation", "rate": 0.0}]
	near(CostOverlay.share_of(2.0, rows), 0.5, 1e-4, "the server's own burn is not the yardstick")
	near(CostOverlay.share_of(4.0, rows), 1.0)
	near(CostOverlay.share_of(0.0, rows), 0.0)
	near(CostOverlay.share_of(1.0, [] as Array[Dictionary]), 0.0)

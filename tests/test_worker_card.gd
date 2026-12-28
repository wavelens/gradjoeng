# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const BUSY := "0123456789abcdef"
const PROXY := "fedcba9876543210"
const PLAIN := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.apply(Effects.Names.new({BUSY: "builder-x", PROXY: "relay-1"}))
	for id in [BUSY, PROXY, PLAIN]:
		world_.worker_body(id)
	world_.workers[BUSY].cpu = 42.0
	world_.workers[BUSY].network = 120.0
	world_.workers[BUSY].proxy_worker_id = PROXY
	world_.workers[PROXY].is_proxy_worker = true
	world_.workers[PROXY].cpu = 95.0
	world_.workers[PLAIN].connected = false
	world_.workers[PLAIN].offline_seconds = 12.0
	var evaluation := world_._evaluation("e1")
	evaluation.phase = "building"
	evaluation.electron.host = World.worker_host(BUSY)
	for pair in [["b1", "building"], ["b2", "building"], ["b3", "completed"]]:
		var build := world_._build(evaluation, pair[0])
		build.state = pair[1]
		build.electron.host = World.worker_host(BUSY)
	world_.vms["vm1"] = Bodies.Vm.new("vm1", BUSY, evaluation.electron)
	world_.vms["vm1"].lit = true
	world_.vms["vm2"] = Bodies.Vm.new("vm2", BUSY, evaluation.electron)
	return world_


func test_worker_facts_are_numbers_for_the_card() -> void:
	var facts := WorkerFacts.of(world(), BUSY)
	equal([facts["name"], facts["state"], facts["cpu"], facts["network"]], ["builder-x", "connected", 42.0, 120.0])
	equal([facts["evaluations"], facts["builds"], facts["guests"], facts["guests_lit"]], [1, ["building", "building", "completed"], 2, 1])
	equal([facts["is_proxy"], facts["proxy"], facts["relayed"]], [false, "relay-1", 0])
	var proxy := WorkerFacts.of(world(), PROXY)
	equal([proxy["state"], proxy["is_proxy"], proxy["relayed"], proxy["proxy"]], ["unstable", true, 1, ""])
	var plain := WorkerFacts.of(world(), PLAIN)
	equal([plain["state"], plain["offline_seconds"], plain["builds"]], ["offline", 12.0, []])
	equal(WorkerFacts.of(world(), "nope"), {}, "an unknown worker has no card")
	equal(WorkerFacts.of(null, BUSY), {}, "no world, no card")


func test_the_worker_card_draws_its_link_load_and_work() -> void:
	var card := WorkerFacts.card(WorkerFacts.of(world(), BUSY))
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["color"]], ["builder-x", "connected", Palette.WORKER])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "cpu", "net", "evals", "builds", "exec", "proxy"], "the link, the bars, the evaluations, the builds, the guests, the proxy")
	equal(FactCard.rows_of(card), 8)
	near(card["rows"][1]["share"], 0.42, 0.001)
	equal(card["rows"][1]["value"], "42%")
	equal(card["rows"][2]["value"], "120 Mb/s")
	equal(card["rows"][4]["items"].map(func(item: Dictionary) -> Color: return item["color"]), [Palette.state("building"), Palette.state("building"), Palette.state("completed")])
	equal([card["rows"][5]["value"], card["rows"][5]["items"][0]["color"], card["rows"][5]["items"][0]["shape"]], ["2 · 1 live", FactCard.ACCENT, "square"])
	equal(card["rows"][6]["text"], "via relay-1")
	var proxy := WorkerFacts.card(WorkerFacts.of(world(), PROXY))
	equal(proxy["caption"]["text"], "proxy · unstable")
	equal(proxy["caption"]["color"], Palette.state("retrying"))
	equal(proxy["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["link", "cpu", "builds", "relays"], "no network sample: no net bar; a proxy's relayed workers")
	equal([proxy["rows"][0]["text"], proxy["rows"][3]["value"]], ["unstable · cpu 95%", "1"])
	var plain := WorkerFacts.card(WorkerFacts.of(world(), PLAIN))
	equal(plain["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["link", "builds"], "offline: no bars, nothing on it")
	equal([plain["rows"][0]["text"], plain["caption"]["color"]], ["offline 12s", Palette.TONES["bad"]])
	equal(WorkerFacts.card(WorkerFacts.of(world(), PLAIN), true)["caption"]["badge"], "SELECTED")
	equal(card["copy"], {"what": "the worker's id", "text": BUSY}, "the clipboard glyph copies the worker's id")
	equal(Array(card["rows"][1]["tip"]), ["cpu 42% busy"])
	equal(Array(card["rows"][2]["tip"]), ["network 120 Mb/s"])
	equal(Array(card["rows"][3]["items"][0]["tip"]), ["e1", "building"], "the evaluation pip names the evaluation")
	equal(Array(card["rows"][4]["items"][2]["tip"]), ["build b3", "completed", "e1"], "a build pip names the build, its state and its evaluation")
	equal([Array(card["rows"][5]["items"][0]["tip"]), Array(card["rows"][5]["items"][1]["tip"])], [["guest vm1", "live"], ["guest vm2", "warm"]], "the lit guests first")
	equal(Array(proxy["rows"][3]["items"][0]["tip"]), ["builder-x", "connected"], "a relay pip names the worker it relays")
	equal(WorkerFacts.card({}), {})

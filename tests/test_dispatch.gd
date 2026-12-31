# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The machine the Gradient server runs on: the feed's `dispatch` object read, its plate, its
## rows on the server's card, its lever in the instance-type panel, and a request for another
## type from the pick to pending, cancelled or carried out.


static func document(requested: Variant = null, requests: bool = true) -> Dictionary:
	return {"known": true, "polled_at": "2026-01-01T00:00:00Z", "error": "", "pod": "server-0", "node": "system-1", "nodegroup": "system", "instance_type": "m1.2xlarge", "arch": "x86_64",
		"capacity": "on-demand", "zone": "zone-a", "launched_at": 1767000000, "vcpu": 8, "mem_gb": 32.0, "usd_h": 0.4, "currency": "USD", "basis": "list price",
		"options": [{"type": "m1.4xlarge", "vcpu": 16, "mem_gb": 64.0, "usd_h": 0.8}, {"type": "m1.xlarge", "vcpu": 4, "mem_gb": 16.0, "usd_h": 0.2}, {"type": "m1.2xlarge", "vcpu": 8, "mem_gb": 32.0, "usd_h": 0.4, "current": true},
			{"type": "r1.2xlarge", "vcpu": 8, "mem_gb": 64.0, "usd_h": 0.0}, {"type": "m1.16xlarge", "vcpu": 64, "mem_gb": 256.0, "usd_h": 3.2}, {"type": "m1.xlarge", "vcpu": 4, "mem_gb": 16.0, "usd_h": 0.2}, "junk", {"vcpu": 2}],
		"requests": requests, "requested": requested}


static func asked(type: String = "m1.4xlarge") -> Dictionary:
	return {"type": type, "from": "m1.2xlarge", "at": 1767225600}


func test_the_feeds_object_is_read_with_its_options_the_smallest_first() -> void:
	var dispatch := Dispatch.parse(document())
	equal([dispatch.known, dispatch.instance_type, dispatch.vcpu, dispatch.mem_gb, dispatch.usd_h], [true, "m1.2xlarge", 8, 32.0, 0.4])
	equal([dispatch.node, dispatch.nodegroup, dispatch.arch, dispatch.capacity, dispatch.zone, dispatch.basis], ["system-1", "system", "x86_64", "on-demand", "zone-a", "list price"])
	equal(dispatch.options.map(func(row: Dictionary) -> String: return row["type"]), ["m1.xlarge", "m1.2xlarge", "r1.2xlarge", "m1.4xlarge", "m1.16xlarge"], "a type once, junk left out, by size")
	equal([dispatch.requests, dispatch.requested, dispatch.pending()], [true, "", false])
	equal(dispatch.most(), {"vcpu": 64.0, "mem_gb": 256.0, "usd_h": 3.2})
	equal([dispatch.band("m1.xlarge"), dispatch.band("m1.2xlarge"), dispatch.band("m1.4xlarge"), dispatch.band("m1.16xlarge"), dispatch.band("r1.2xlarge"), dispatch.band("none")], [2, 3, 4, 5, 0, 0], "the price against the current type's")
	for nothing in [null, "text", {}, {"known": true}, {"instance_type": ""}]:
		check(not Dispatch.parse(nothing).known, "no machine in %s" % var_to_str(nothing))
	check(not Dispatch.parse({"instance_type": "m1.large", "known": false}).known, "the feed's own word that it does not know")
	var alone := Dispatch.parse({"instance_type": "x9.odd", "vcpu": 2, "mem_gb": 7.5})
	equal(alone.options, [{"type": "x9.odd", "vcpu": 2, "mem_gb": 7.5, "usd_h": 0.0}] as Array[Dictionary], "the current type is always an option")
	equal(Fleet.parse({"polled_at": "x", "dispatch": document()}).dispatch.instance_type, "m1.2xlarge", "the fleet carries it")
	check(not Fleet.parse({"polled_at": "x"}).dispatch.known, "a feed without the object")


func test_a_request_is_pending_until_it_is_the_type_the_server_runs_on() -> void:
	var dispatch := Dispatch.parse(document(asked()))
	equal([dispatch.pending(), dispatch.requested, dispatch.requested_from, dispatch.requested_at], [true, "m1.4xlarge", "m1.2xlarge", 1767225600.0])
	check(not Dispatch.parse(document(asked("m1.2xlarge"))).pending(), "a request for the type it runs on is none")
	check(not Dispatch.parse(document({"type": ""})).pending())
	check(not Dispatch.parse(document("m1.4xlarge")).pending(), "a request is an object")


func test_the_plate_shows_the_type_its_pips_its_memory_and_its_price() -> void:
	var plate := Dispatch.parse(document()).plate(1767225700.0)
	equal([plate["type"], plate["short"], plate["vcpu"], plate["pips"], plate["pip_share"], plate["price"], plate["requested"]], ["m1.2xlarge", "m1.2xl", 8, 8, 1, "$0.40/h", ""])
	near(plate["mem_share"], sqrt(32.0 / 256.0), 1e-6, "by the root of its share of the largest option")
	equal(Array(plate["tip"]), ["the Gradient server runs on m1.2xlarge", "8 vcpu · 32 GiB · $0.40/h list price", "system-1 · node group system · x86_64 · on-demand · zone-a", "t: the types it could run on, in the list"])
	equal(Dispatch.parse(null).plate(), {}, "nothing without a machine")
	var pending := Dispatch.parse(document(asked())).plate(1767225600.0 + 190.0)
	equal([pending["requested"], pending["requested_type"], pending["delta"], pending["cheaper"], pending["requested_vcpu"], pending["requested_mem_gb"], pending["age"]], ["m1.4xl", "m1.4xlarge", "+$0.40/h", false, 16, 64.0, 190.0])
	check("m1.4xlarge requested 3m ago: pending, nothing is resized from here" in Array(pending["tip"]), "the tip says it is a request: %s" % pending["tip"])
	var cheaper := Dispatch.parse(document(asked("m1.xlarge"))).plate()
	equal([cheaper["delta"], cheaper["cheaper"]], ["-$0.20/h", true])
	equal(Dispatch.parse(document(asked("r1.2xlarge"))).plate()["delta"], "", "no price, no change named")
	var big := Dispatch.parse(document(asked("m1.16xlarge"))).plate()
	equal([big["pip_share"], big["pips"]], [4, 2], "the pips fit the larger of the two types: 64 vcpus are 16 pips of 4")
	check(Array(Dispatch.parse(document(null, false)).plate()["tip"])[-1].contains("takes no request"), "a feed that only reads says so")
	equal([Dispatch.pip_share(1), Dispatch.pip_share(16), Dispatch.pip_share(17), Dispatch.pip_share(96)], [1, 1, 2, 8])
	equal([Dispatch.price_text(0.0), Dispatch.price_text(0.5336), Dispatch.price_text(12.345)], ["?", "$0.53/h", "$12.3/h"])
	equal([Dispatch.memory_text(32.0), Dispatch.memory_text(30.8)], ["32G", "30.8G"])


func test_the_plate_stands_under_the_server_inside_the_window() -> void:
	var plate := Dispatch.parse(document()).plate()
	var bounds := Vector2(1152, 720)
	var rest := DispatchOverlay.rect_of(plate, Vector2(576, 360), 30.0, false, bounds)
	near(rest.get_center().x, 576.0, 1.0, "centred on the server")
	equal(rest.position.y, 360.0 + 30.0 + DispatchOverlay.GAP, "under its disc")
	var open := DispatchOverlay.rect_of(plate, Vector2(576, 360), 30.0, true, bounds)
	check(open.size.y > rest.size.y and open.size.x >= rest.size.x, "open, it holds the numbers too: %s over %s" % [open.size, rest.size])
	var pending := Dispatch.parse(document(asked())).plate()
	check(DispatchOverlay.size_of(pending, true).y > open.size.y, "a request adds its line")
	check(DispatchOverlay.size_of(pending, false).x > rest.size.x, "and at rest the type asked for stands beside the type")
	var huge := DispatchOverlay.rect_of(plate, Vector2(576, 360), 900.0, true, bounds)
	check(huge.end.y <= bounds.y * DispatchOverlay.LOWEST + 0.5 and huge.position.y > 0.0, "a server that fills the window keeps its plate in sight: %s" % huge)
	var edge := DispatchOverlay.rect_of(plate, Vector2(5, 360), 10.0, true, bounds)
	check(edge.position.x >= 2.0, "never off the left edge")
	equal(DispatchOverlay.rect_of({}, Vector2(576, 360), 30.0, true, bounds), Rect2(), "no machine, no plate")
	var side := DispatchOverlay.rect_of(plate, Vector2(576, 360), 30.0, true, bounds, true)
	check(side.position.x >= 576.0 + 30.0 * DispatchOverlay.BESIDE_REACH and absf(side.get_center().y - 360.0) <= 1.0, "beside the server while the cost view holds the room under it: %s" % side)
	equal([DispatchOverlay.pips_shown(plate), DispatchOverlay.pips_shown(pending)], [8, 16], "a request for more shows the pips it adds")
	equal([DispatchOverlay.pips_text(plate), DispatchOverlay.pips_text(pending), DispatchOverlay.memory_text(pending)], ["8", "8→16", "32G→64G"])
	var overlay := DispatchOverlay.new()
	overlay.show_plate(plate)
	overlay.track(Vector2(576, 360), 30.0, 1.0, Vector2(-50, -50), 0.016)
	check(overlay.hit(overlay.rect().get_center()) and not overlay.hit(Vector2(5, 5)), "a click on the plate is the plate's")
	check(not overlay.is_open(), "small at rest")
	overlay.track(Vector2(576, 360), DispatchOverlay.OPEN_REACH, 1.0, Vector2(-50, -50), 0.016)
	check(overlay.is_open(), "open with the camera near the server")
	overlay.track(Vector2(576, 360), 30.0, 0.0, Vector2(-50, -50), 0.016)
	check(not overlay.hit(Vector2(576, 400)), "hidden (the tree's rows): nothing to click")
	overlay.free()


func test_the_servers_card_wears_the_machine() -> void:
	var world := World.new()
	var card := ServerFacts.card(ServerFacts.of(world, null, Dispatch.parse(document()), 1767225700.0))
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["link", "workers", "evals", "builds", "caches", "type", "vcpu", "ram", "$/h"])
	var types: Dictionary = card["rows"][5]
	equal(types["items"], ["m1.xl", "m1.2xl", "r1.2xl", "m1.4xl", "m1.16xl"] as Array[String])
	equal(types["values"], ["m1.xlarge", "m1.2xlarge", "r1.2xlarge", "m1.4xlarge", "m1.16xlarge"] as Array[String], "a click reads the whole name")
	equal([types["tones"][1], types["tones"][0], types["tones"][3], types["picked"]], [DetectionOverlay.ACCENT, Header.TONES["good"], Header.TONES["warn"], -1], "in use in the accent, cheaper green, dearer amber")
	equal(Array(types["tips"][3]), ["m1.4xlarge", "16 vcpu · 64 GiB · $0.80/h", "+ dearer than now", "click: show it in the list"])
	equal([card["rows"][6]["value"], card["rows"][7]["value"], card["rows"][8]["value"]], ["8", "32 GiB", "$0.40"])
	near(card["rows"][6]["share"], 8.0 / 64.0)
	var pending := ServerFacts.card(ServerFacts.of(world, null, Dispatch.parse(document(asked())), 1767225600.0 + 61.0))
	equal(pending["rows"].map(func(row: Dictionary) -> String: return row["label"]), ["link", "workers", "evals", "builds", "caches", "type", "vcpu", "ram", "$/h", "ask"])
	equal([pending["rows"][5]["picked"], pending["rows"][6]["value"], pending["rows"][6]["color"], pending["rows"][9]["text"]], [3, "16", Header.TONES["warn"], "m1.2xl → m1.4xl · 1m"], "the bars show the type asked for")
	equal(ServerFacts.machine_rows(null), [] as Array[Dictionary])
	equal(ServerFacts.machine_rows(Dispatch.new()), [] as Array[Dictionary], "nothing without the feed's object")


func test_the_cards_badges_are_a_window_that_holds_the_current_and_the_asked_for_type() -> void:
	var wide := document()
	wide["options"] = []
	for size in 9:
		wide["options"].append({"type": "m1.s%d" % size, "vcpu": 2 + size, "mem_gb": 8.0 + size, "usd_h": 0.1 * (size + 1)})
	wide["instance_type"] = "m1.s4"
	var names := func(dispatch: Dispatch) -> Array: return ServerFacts.badge_window(dispatch).map(func(row: Dictionary) -> String: return row["type"])
	equal(names.call(Dispatch.parse(wide)), ["m1.s2", "m1.s3", "m1.s4", "m1.s5", "m1.s6"], "round the current type")
	wide["requested"] = {"type": "m1.s8", "from": "m1.s4", "at": 1}
	equal(names.call(Dispatch.parse(wide)), ["m1.s4", "m1.s5", "m1.s6", "m1.s7", "m1.s8"], "both in the window")
	wide["instance_type"] = "m1.s0"
	equal(names.call(Dispatch.parse(wide)), ["m1.s0", "m1.s1", "m1.s2", "m1.s3", "m1.s8"], "too far apart: the farther one takes the last badge")
	wide["instance_type"] = "m1.s8"
	wide["requested"] = {"type": "m1.s0", "from": "m1.s8", "at": 1}
	equal(names.call(Dispatch.parse(wide)), ["m1.s0", "m1.s1", "m1.s2", "m1.s3", "m1.s8"], "whichever way the request goes")
	var rows := ServerFacts.machine_rows(Dispatch.parse(wide))
	equal(rows[0]["value"], "+4", "the rest as a count")


func test_the_desk_walks_a_request_from_the_pick_to_pending_and_back() -> void:
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse(document()), 2, 100.0)
	equal([desk.stage, desk.cursor_type, desk.cursor(), desk.open()], ["rest", "m1.2xlarge", 1, true], "at rest on the type it runs on")
	equal([desk.enter(), desk.stage, desk.cancel()], ["", "rest", ""], "the current type is nothing to ask for, and there is nothing to cancel")
	desk.move(2)
	equal([desk.cursor_type, desk.enter(), desk.stage, desk.asked], ["m1.4xlarge", "", "armed", "m1.4xlarge"], "enter arms the type under the cursor")
	desk.move(-3)
	equal([desk.cursor_type, desk.enter(), desk.asked], ["m1.xlarge", "", "m1.xlarge"], "another row is armed in its place")
	check(desk.back() and desk.stage == "rest" and not desk.back(), "esc lets it go")
	check(desk.point("m1.4xlarge") and not desk.point("none"))
	desk.enter()
	equal(desk.enter(), DispatchDesk.ASK_REQUEST, "enter on the armed type asks the owner to send it")
	equal([desk.sending(101.0), desk.stage, desk.open()], ["m1.4xlarge", "sending", false])
	equal([desk.enter(), desk.sending(101.0)], ["", ""], "nothing more goes out meanwhile")
	desk.observe(Dispatch.parse(document()), 2, 101.5)
	equal(desk.stage, "sending", "a feed that has not heard yet changes nothing")
	equal(desk.requested(true, {"ok": true, "stage": "awaiting"}, 102.0), "m1.4xlarge requested for the dispatch server: pending, nothing is resized from here")
	equal([desk.stage, desk.own], ["pending", true])
	desk.observe(Dispatch.parse(document()), 2, 103.0)
	equal(desk.stage, "pending", "the feed's next answer may still be the old one: the request stays")
	desk.observe(Dispatch.parse(document(asked())), 2, 106.0)
	equal([desk.stage, desk.asked, desk.own], ["pending", "m1.4xlarge", true])
	var facts := desk.facts(1767225600.0 + 190.0)
	equal([facts["stage"], facts["asked"], facts["from"], facts["age"], facts["by"], facts["delta"], facts["cheaper"]], ["pending", "m1.4xlarge", "m1.2xlarge", "3m", "here", "+$0.40/h", false])
	equal(desk.cancel(), DispatchDesk.ASK_CANCEL, "del takes the request back")
	desk.cancelling(107.0)
	equal(desk.cancelled(true, {"ok": true}, 107.5), "request for m1.4xlarge cancelled")
	equal([desk.stage, desk.asked], ["rest", ""])
	desk.observe(Dispatch.parse(document(asked())), 2, 108.0)
	equal(desk.stage, "rest", "a feed that still shows it right after the cancellation is not believed")
	desk.observe(Dispatch.parse(document()), 2, 111.0)
	equal(desk.stage, "rest")


func test_the_desk_follows_what_the_feed_says() -> void:
	var desk := DispatchDesk.new()
	var elsewhere := asked()
	elsewhere["by"] = "ops"
	desk.observe(Dispatch.parse(document(elsewhere)), 0, 0.0)
	equal([desk.stage, desk.asked, desk.own, desk.cursor_type], ["pending", "m1.4xlarge", false, "m1.4xlarge"], "a request made elsewhere (or before this console started) shows as pending")
	equal(desk.facts(0.0)["by"], "ops", "by whom, when the feed says")
	var moved := document()
	moved["instance_type"] = "m1.4xlarge"
	moved["vcpu"] = 16
	desk.observe(Dispatch.parse(moved), 0, 60.0)
	equal([desk.stage, desk.dispatch.instance_type, desk.cursor_type], ["rest", "m1.4xlarge", "m1.4xlarge"], "carried out: the server runs on it and nothing is asked")
	desk.observe(Dispatch.parse(document(asked("m1.xlarge"))), 0, 120.0)
	desk.observe(Dispatch.parse(document()), 0, 180.0)
	equal(desk.stage, "rest", "cancelled elsewhere: at rest again")
	desk.observe(null, -1, 200.0)
	equal([desk.dispatch.known, desk.facts(), desk.enter(), desk.cursor_type], [false, {}, "", ""], "a feed without the machine: nothing to show or ask")
	var refused := DispatchDesk.new()
	refused.observe(Dispatch.parse(document()), 0, 0.0)
	refused.point("m1.4xlarge")
	refused.enter()
	refused.enter()
	refused.sending(0.5)
	equal(refused.requested(false, {"error": "this feed only reads: requests are off"}, 1.0), "request not taken: this feed only reads: requests are off")
	equal([refused.stage, refused.own, refused.open()], ["failed", false, true])
	equal(refused.cancelled(false, {}, 2.0), "request not cancelled: no answer from the feed")
	equal([refused.enter(), refused.stage], ["", "armed"], "enter arms it again")
	var gone := document()
	gone["options"] = []
	refused.observe(Dispatch.parse(gone), 0, 3.0)
	equal([refused.stage, refused.cursor_type], ["rest", "m1.2xlarge"], "an armed type the feed no longer lists is let go")
	var locked := DispatchDesk.new()
	locked.observe(Dispatch.parse(document(null, false)), 0, 0.0)
	locked.point("m1.4xlarge")
	equal([locked.enter(), locked.stage, locked.open(), locked.facts()["locked"]], [DispatchDesk.ASK_LOCKED, "rest", false, true], "a feed that takes no request arms nothing")


func test_the_desks_rows_are_the_types_with_their_change_against_the_current_one() -> void:
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse(document()), 0, 0.0)
	desk.point("m1.4xlarge")
	desk.enter()
	var facts := desk.facts()
	equal([facts["plate"]["short"], facts["vcpu"], facts["memory"], facts["price"], facts["locked"], facts["cursor"]], ["m1.2xl", "8", "32G", "$0.40/h", false, 3])
	var rows: Array = facts["rows"]
	equal(rows.map(func(row: Dictionary) -> String: return row["type"]), ["m1.xlarge", "m1.2xlarge", "r1.2xlarge", "m1.4xlarge", "m1.16xlarge"])
	equal(rows.map(func(row: Dictionary) -> String: return row["mark"]), ["", "current", "", "armed", ""])
	equal(rows.map(func(row: Dictionary) -> String: return row["delta"]), ["-$0.20", "", "", "+$0.40", "+$2.80"], "none for the current type or a type without a price")
	equal(rows.map(func(row: Dictionary) -> bool: return row["cheaper"]), [true, false, false, false, false])
	equal([rows[0]["vcpu"], rows[0]["memory"], rows[0]["price"], rows[2]["price"], rows[4]["vcpu_share"], rows[1]["mem_share"]], ["4", "16G", "$0.20", "?", 1.0, sqrt(32.0 / 256.0)])
	equal([rows[0]["tone"], rows[0]["size_class"], rows[4]["size_class"]], [MachineTypes.tone("m1.xlarge"), 1, 3], "the chip every body of that type wears")


static func listed(desk: DispatchDesk) -> CelestialList:
	var panel := CelestialList.new()
	panel.desk = desk
	panel.refresh(World.new(), null)
	return panel


func test_a_list_without_the_servers_machine_shows_no_section() -> void:
	var panel := listed(DispatchDesk.new())
	equal([panel.machines.visible, panel.machines.custom_minimum_size.y, Array(panel.machines.texts()), panel.hint_label.text], [false, 0.0, [], CelestialList.HINT])
	panel.visible = false
	check(not panel.key(KEY_T) and not panel.open_dispatch() and not panel.visible, "t has nowhere to go")
	check(panel.key(KEY_UP) and panel.zone == CelestialList.BODIES)
	panel.desk = null
	panel.refresh(World.new(), null)
	check(not panel.machines.visible and not panel.has_dispatch())
	panel.free()


func test_the_list_carries_the_servers_machine_and_its_types() -> void:
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse(document()), 0, 0.0)
	var panel := listed(desk)
	var asked_for := []
	panel.dispatch_requested.connect(func(type: String) -> void: asked_for.append(type))
	panel.dispatch_cancelled.connect(func() -> void: asked_for.append("cancel"))
	equal(Array(panel.machines.texts()), ["▸ DISPATCH SERVER m1.2xl · 8 vcpu · 32G · $0.40/h", "family: m1 general ×1", "size: xl 2xl", "plate: vcpu, memory, planned · asked, per hour"], "folded: the machine in one line, and the legend of its chip")
	equal([panel.zone, panel.hint_label.text, panel.machines.custom_minimum_size.y], [CelestialList.BODIES, CelestialList.HINT_TYPES, MachineSection.HEAD + 3 * MachineSection.LEGEND_ROW + 2 * MachineSection.LEGEND_PAD])
	check(panel.key(KEY_UP), "up from the first body goes to the types")
	panel.refresh(World.new(), null)
	equal([panel.zone, panel.hint_label.text, panel.rows.cursor], [CelestialList.DISPATCH, CelestialList.HINT_DISPATCH, -1])
	equal(Array(panel.machines.texts()).slice(0, 7), ["▾ DISPATCH SERVER m1.2xl · 8 vcpu · 32G · $0.40/h",
		"   m1.xlarge      4   16G   $0.20  -$0.20", "▸● m1.2xlarge     8   32G   $0.40  ", "   r1.2xlarge     8   64G   ?      ", "   m1.4xlarge     16  64G   $0.80  +$0.40", "   m1.16xlarge    64  256G  $3.20  +$2.80",
		"a request is a note · nothing is resized from here"])
	equal(panel.machines.texts()[7], "family: m1 general ×4, r1 memory ×1", "open, the legend covers the types' chips too")
	panel.key(KEY_J)
	panel.key(KEY_DOWN)
	check(panel.key(KEY_ENTER))
	panel.refresh(World.new(), null)
	equal([desk.stage, desk.asked, panel.machines.texts()[4], panel.machines.texts()[6], asked_for], ["armed", "m1.4xlarge", "▸◇ m1.4xlarge     16  64G   $0.80  +$0.40", "m1.2xl → m1.4xl  +$0.40/h [request]", []])
	check(panel.escape() and desk.stage == "rest" and not panel.escape(), "esc lets the armed type go before it closes the list")
	panel.key(KEY_ENTER)
	panel.key(KEY_ENTER)
	equal(asked_for, ["m1.4xlarge"], "enter on the armed type asks the owner to send it")
	desk.sending(1.0)
	desk.requested(true, {}, 2.0)
	check(panel.key(KEY_DELETE))
	equal(asked_for, ["m1.4xlarge", "cancel"], "del asks the owner to cancel the pending one")
	panel.refresh(World.new(), null)
	equal([panel.machines.texts()[4], panel.machines.texts()[6]], ["▸◆ m1.4xlarge     16  64G   $0.80  +$0.40", "m1.2xl → m1.4xl  +$0.40/h  by here [cancel]"])
	panel.key(KEY_END)
	check(panel.key(KEY_DOWN) and panel.zone == CelestialList.BODIES, "down past the last type goes back to the bodies")
	panel.visible = true
	check(panel.key(KEY_T) and panel.zone == CelestialList.DISPATCH and panel.visible, "t goes to the types")
	check(panel.key(KEY_T) and not panel.visible, "and t there closes the list")
	check(panel.open_dispatch("m1.xlarge") and panel.visible and panel.zone == CelestialList.DISPATCH)
	equal([desk.stage, desk.cursor_type], ["pending", "m1.xlarge"], "a named type takes the cursor; nothing is armed over a pending request")
	panel.set_query("worker")
	equal(panel.zone, CelestialList.BODIES, "typing a filter is for the bodies")
	panel.open()
	equal(panel.zone, CelestialList.BODIES, "l opens on the bodies")
	panel.free()


func test_the_section_takes_presses_and_names_a_type_from_the_card() -> void:
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse(document()), 0, 0.0)
	var panel := listed(desk)
	var asked_for := []
	var notes := []
	panel.dispatch_requested.connect(func(type: String) -> void: asked_for.append(type))
	panel.dispatch_cancelled.connect(func() -> void: asked_for.append("cancel"))
	panel.dispatch_noted.connect(func(text: String) -> void: notes.append(text))
	var section := panel.machines
	section.size = Vector2(540.0, section.custom_minimum_size.y)
	check(section.press(Vector2(40.0, 10.0)) and panel.zone == CelestialList.DISPATCH, "a press on the server's line unfolds its types")
	panel.refresh(World.new(), null)
	section.size = Vector2(540.0, section.custom_minimum_size.y)
	var first := MachineSection.HEAD + MachineSection.COLUMN_HEAD
	check(section.press(Vector2(60.0, first + 3.5 * MachineSection.ROW)))
	equal([desk.stage, desk.asked, asked_for], ["armed", "m1.4xlarge", []], "a press on a row arms it")
	panel.refresh(World.new(), null)
	check(not section.press(Vector2(60.0, first + 5.0 * MachineSection.ROW + 4.0)), "the request line itself is no button")
	check(section.press(Vector2(535.0, first + 5.0 * MachineSection.ROW + 8.0)))
	equal(asked_for, ["m1.4xlarge"], "a press on the request button sends it")
	desk.sending(1.0)
	desk.requested(true, {}, 2.0)
	panel.refresh(World.new(), null)
	check(section.press(Vector2(535.0, first + 5.0 * MachineSection.ROW + 8.0)))
	equal(asked_for, ["m1.4xlarge", "cancel"], "and on the cancel button of a pending one")
	check(section.press(Vector2(40.0, 10.0)) and panel.zone == CelestialList.BODIES, "the line folds them again")
	panel.close()
	var fresh := DispatchDesk.new()
	fresh.observe(Dispatch.parse(document()), 0, 0.0)
	panel.desk = fresh
	check(panel.open_dispatch("m1.16xlarge"))
	equal([fresh.stage, fresh.asked], ["armed", "m1.16xlarge"], "a type named from the card is armed")
	var locked := DispatchDesk.new()
	locked.observe(Dispatch.parse(document(null, false)), 0, 0.0)
	panel.desk = locked
	panel.open_dispatch()
	panel.key(KEY_DOWN)
	panel.key(KEY_ENTER)
	panel.refresh(World.new(), null)
	equal([notes, locked.stage, section.status()["text"]], [["this feed takes no request for another type"], "rest", "locked · this feed takes no request"])
	notes.clear()
	var keyless := DispatchDesk.new()
	var wants := Dispatch.parse(keyed())
	wants.lock(Dispatch.NO_KEY)
	keyless.observe(wants, 0, 0.0)
	panel.desk = keyless
	panel.open_dispatch()
	panel.key(KEY_DOWN)
	panel.key(KEY_ENTER)
	panel.refresh(World.new(), null)
	equal([notes, keyless.stage, section.status()], [["locked: " + Dispatch.NO_KEY], "rest", {"text": "locked · " + Dispatch.NO_KEY, "tone": MachineSection.DIM, "button": ""}],
		"a console without the key the feed wants arms nothing and says why")
	panel.free()


func test_the_rows_share_the_height_the_window_leaves() -> void:
	equal(CelestialList.fit(INF, 8, false), [CelestialList.ROWS, 0] as Array[int])
	equal(CelestialList.fit(INF, 12, true), [CelestialList.ROWS, 8] as Array[int], "eight types at the most")
	equal(CelestialList.fit(15.0 * 20.0, 5, false), [19, 0] as Array[int], "a heading row and the bodies")
	equal(CelestialList.fit(15.0 * 20.0, 5, true), [14, 5] as Array[int])
	equal(CelestialList.fit(15.0 * 10.0, 8, true), [4, 5] as Array[int], "the types give way before the bodies have fewer than four")
	equal(CelestialList.fit(15.0 * 6.0, 8, true), [4, 1] as Array[int], "down to one")
	equal(CelestialList.fit(15.0 * 7.0, 2, true), [4, 2] as Array[int])
	equal(CelestialList.fit(15.0 * 3.0, 8, true), [4, 1] as Array[int], "the floors hold in a window too low for both")
	equal(CelestialList.fit(0.0, 0, false), [4, 0] as Array[int])
	var desk := DispatchDesk.new()
	var many := document()
	for index in 12:
		many["options"].append({"type": "m1.s%d" % index, "vcpu": 100 + index, "mem_gb": 1.0, "usd_h": 1.0})
	desk.observe(Dispatch.parse(many), 0, 0.0)
	var panel := listed(desk)
	panel.open_dispatch()
	desk.point("m1.s9")
	panel.refresh(World.new(), null)
	var lines := Array(panel.machines.texts())
	equal([panel.machines.shown_rows(), lines[1].substr(3, 6), lines[6].substr(0, 9), lines[8].substr(3, 6)], [8, "m1.s4 ", "▸  m1.s9 ", "m1.s11"], "a window of the types that holds the cursor")
	panel.free()


static func keyed(requests: bool = true, locked: Variant = "") -> Dictionary:
	var feed := document(null, requests)
	feed["key"] = true
	feed["locked"] = locked
	return feed


func test_a_feed_that_wants_a_key_is_locked_for_a_console_without_one() -> void:
	var open := Dispatch.parse(keyed())
	equal([open.requests, open.keyed, open.locked_why], [true, true, ""], "the feed takes a request, with a key")
	var plain := Dispatch.parse(document())
	equal([plain.requests, plain.keyed, plain.locked_why], [true, false, ""], "a feed that says nothing of a key wants none")
	var shut := Dispatch.parse(keyed(false, "the key file is absent"))
	equal([shut.requests, shut.keyed, shut.locked_why], [false, true, "the key file is absent"], "the feed's own word why it takes none")
	equal(Dispatch.parse(keyed(false, "x".repeat(300))).locked_why.length(), Dispatch.LOCKED_MOST, "a long word is cut")
	equal([Dispatch.parse(keyed(false, 7)).locked_why, Dispatch.parse(keyed(true, "stale word")).locked_why], ["", ""], "not text, or a feed that takes requests")
	var desk := DispatchDesk.new()
	desk.observe(shut, 0, 0.0)
	desk.point("m1.4xlarge")
	equal([desk.enter(), desk.stage, desk.open(), desk.facts()["locked"], desk.facts()["locked_why"]], [DispatchDesk.ASK_LOCKED, "rest", false, true, "the key file is absent"])
	open.lock(Dispatch.NO_KEY)
	var keyless := DispatchDesk.new()
	keyless.observe(open, 0, 0.0)
	keyless.point("m1.4xlarge")
	equal([keyless.enter(), keyless.stage, keyless.open(), keyless.facts()["locked"], keyless.facts()["locked_why"]], [DispatchDesk.ASK_LOCKED, "rest", false, true, Dispatch.NO_KEY],
		"nothing is armed without the key")
	var free := DispatchDesk.new()
	free.observe(plain, 0, 0.0)
	equal([free.facts()["locked"], free.facts()["locked_why"]], [false, ""])


func test_a_note_carries_the_key_in_a_header_only_when_there_is_one() -> void:
	equal(FleetPoll.note_headers(""), PackedStringArray(["Content-Type: application/json"]), "no key, no header")
	equal(FleetPoll.note_headers("a-key-of-no-value"), PackedStringArray(["Content-Type: application/json", "X-Dispatch-Key: a-key-of-no-value"]))
	var poll := FleetPoll.new("http://127.0.0.1:8081/fleet", 5.0)
	equal(poll.note_key, "", "none unless given")
	poll.note_key = "a-key-of-no-value"
	check(not poll.route_url(Dispatch.REQUEST_ROUTE).contains("a-key-of-no-value"), "never in a URL")
	poll.free()


func test_a_posted_note_is_taken_only_on_the_feeds_own_yes() -> void:
	check(FleetPoll.post_ok(HTTPRequest.RESULT_SUCCESS, 200, {"ok": true, "stage": "awaiting"}))
	check(FleetPoll.post_ok(HTTPRequest.RESULT_SUCCESS, 200, {"requested": null}), "a document without `ok` is a yes")
	check(not FleetPoll.post_ok(HTTPRequest.RESULT_SUCCESS, 200, {"ok": false, "error": "no"}))
	check(not FleetPoll.post_ok(HTTPRequest.RESULT_SUCCESS, 403, {"ok": false}))
	check(not FleetPoll.post_ok(HTTPRequest.RESULT_SUCCESS, 200, "a page"))
	check(not FleetPoll.post_ok(HTTPRequest.RESULT_CANT_CONNECT, 0, null))
	equal(Fleet.sibling_url("http://127.0.0.1:8081/fleet", Dispatch.REQUEST_ROUTE), "http://127.0.0.1:8081/dispatch/request", "beside the feed")


func test_the_demo_takes_a_request_shows_it_pending_and_its_operator_carries_it_out() -> void:
	var feed := DemoFeed.new(0)
	var first := TestDemoFeedHelper.documents(feed.advance(1.0))
	var machine: Dictionary = first[-1]["dispatch"]
	equal([machine["instance_type"], machine["vcpu"], machine["mem_gb"], machine["requests"], machine["requested"]], [DemoFeed.SERVER_TYPE, 8, 32.0, true, null])
	check(Dispatch.parse(machine).known and Dispatch.parse(machine).options.size() == DemoFeed.SERVER_OPTIONS.size())
	equal(feed.request_server(DemoFeed.SERVER_TYPE)["ok"], false, "the type it runs on")
	equal(feed.request_server("p9.huge")["ok"], false, "not an option")
	var answer := feed.request_server("m8i.4xlarge")
	equal([answer["ok"], answer["stage"], answer["applies"], answer["requested"]["type"]], [true, "awaiting", false, "m8i.4xlarge"])
	var soon := TestDemoFeedHelper.documents(feed.advance(DemoFeed.STEP))
	equal(soon.size(), 1, "the next step answers with a document")
	equal([soon[0]["dispatch"]["instance_type"], soon[0]["dispatch"]["requested"]["type"], soon[0]["dispatch"]["requested"]["from"]], [DemoFeed.SERVER_TYPE, "m8i.4xlarge", DemoFeed.SERVER_TYPE], "pending: the server has not moved")
	equal(feed.cancel_server()["cancelled"], true)
	equal(TestDemoFeedHelper.documents(feed.advance(DemoFeed.STEP))[0]["dispatch"]["requested"], null, "cancelled")
	equal(feed.cancel_server()["cancelled"], false, "nothing left to cancel")
	feed.request_server("m8i.xlarge")
	var later := TestDemoFeedHelper.documents(feed.advance(DemoFeed.SERVER_MOVE + DemoFeed.FLEET_EVERY + 1.0))
	equal([later[-1]["dispatch"]["instance_type"], later[-1]["dispatch"]["vcpu"], later[-1]["dispatch"]["requested"]], ["m8i.xlarge", 4, null], "the scene's operator carried it out")
	equal(feed.server_type, "m8i.xlarge")


func test_the_demos_source_answers_a_post_as_a_feed_does() -> void:
	var source := DemoSource.new(0)
	var answers := []
	source.posted.connect(func(route: String, ok: bool, answer: Dictionary) -> void: answers.append([route, ok, answer.get("stage", answer.get("error", ""))]))
	source.post(Dispatch.REQUEST_ROUTE, {"type": "m8i.8xlarge"})
	source.post("nothing/here")
	equal(source.feed.server_request["type"], "m8i.8xlarge", "the scene keeps it")
	await Engine.get_main_loop().process_frame
	equal(answers, [[Dispatch.REQUEST_ROUTE, true, "awaiting"], ["nothing/here", false, "the scene has no such route"]], "answered on the next frame")
	source.post(Dispatch.CANCEL_ROUTE)
	await Engine.get_main_loop().process_frame
	equal([answers[-1], source.feed.server_request], [[Dispatch.CANCEL_ROUTE, true, "rest"], {}])
	source.free()


func test_the_servers_facts_name_what_it_runs_on() -> void:
	var world := World.new()
	var fleet := Fleet.parse({"polled_at": "x", "dispatch": document(asked())})
	var lines := Celestials.facts(world, Celestials.describe(world, null, "sun", ""), fleet)
	check("runs on: m1.2xlarge · 8 vcpu · 32 GiB · $0.40/h" in Array(lines), "the machine: %s" % lines)
	check("requested: m1.4xlarge (pending)" in Array(lines), "and the request: %s" % lines)
	equal(TreeLayout.rows(world, fleet, null, 10)[0]["facts"], "0 evaluations · 0 workers · on m1.2xl → m1.4xl requested", "the tree's row says it in a few words")
	equal(TreeLayout.rows(world, Fleet.parse({"polled_at": "x"}), null, 10)[0]["facts"], "0 evaluations · 0 workers")
	var bare := Celestials.facts(world, Celestials.describe(world, null, "sun", ""), Fleet.parse({"polled_at": "x"}))
	check(Array(bare).filter(func(line: String) -> bool: return line.begins_with("runs on")).is_empty(), "nothing without the object")


## The fleet documents among a feed's outputs.
class TestDemoFeedHelper:
	static func documents(items: Array[Dictionary]) -> Array[Dictionary]:
		var found: Array[Dictionary] = []
		for item in items:
			if item["kind"] == DemoFeed.FLEET:
				found.append(item["document"])
		return found

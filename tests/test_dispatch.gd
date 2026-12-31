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
	equal(Array(plate["tip"]), ["the Gradient server runs on m1.2xlarge", "8 vcpu · 32 GiB · $0.40/h list price", "system-1 · node group system · x86_64 · on-demand · zone-a", "t: pick another type"])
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
	equal(Array(types["tips"][3]), ["m1.4xlarge", "16 vcpu · 64 GiB · $0.80/h", "+ dearer than now", "click: open the instance-type panel on it"])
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


func test_the_machine_is_a_lever_of_the_instance_type_panel() -> void:
	var dispatch := Dispatch.parse(document())
	var model := InstanceLever.new()
	model.observe(dispatch.levers(3))
	equal([model.levers.size(), model.lever()["id"], model.lever()["kind"], model.lever()["current"], model.lever()["hosts"], model.lever()["busy"], model.lever()["apply"]], [1, "dispatch", "dispatch", "m1.2xlarge", 1, 3, "enabled"])
	equal(InstanceLever.KINDS["dispatch"], "dispatch server")
	var by_type := {}
	for row in model.rows():
		by_type[row["type"]] = row
	equal([by_type["m1.4xlarge"]["d_vcpu"], by_type["m1.4xlarge"]["d_class"], by_type["m1.4xlarge"]["disturbs"], by_type["m1.2xlarge"]["current"]], [8, 0.4, "yes", true], "one host: the class's price change is the host's")
	equal(Dispatch.parse(document(null, false)).lever()["apply"], "not enabled", "a feed that takes no request locks the lever")
	equal(Dispatch.new().levers(), {"levers": [], "error": "the feed does not say what the server runs on"})
	var whatif := dispatch.whatif("m1.4xlarge", 3)
	equal([whatif["from"], whatif["to"], whatif["affected"], whatif["disturbs"], whatif["usd_h_delta"], whatif["mechanism"]], ["m1.2xlarge", "m1.4xlarge", 1, true, 0.4, Dispatch.MECHANISM])
	equal([dispatch.whatif("m1.4xlarge", 0)["disturbs"], dispatch.whatif("m1.4xlarge")["disturbs"], dispatch.whatif("r1.2xlarge", 0)["usd_h_delta"]], [false, null, null])
	check(dispatch.whatif("none").has("error"))
	var plan := InstanceLever.plan_lines(dispatch.plan("m1.4xlarge"))
	equal([plan[0]["text"], plan[0]["tone"]], ["a request, not a resize", "good"])
	check(plan[1]["text"].contains("m1.2xl → m1.4xl"), "the plan names the move: %s" % plan[1]["text"])


func test_a_lever_holds_a_pull_the_server_reports_and_lets_it_go() -> void:
	var model := InstanceLever.new()
	model.observe(Dispatch.parse(document()).levers(0))
	model.hold("m1.4xlarge")
	equal([model.stage, model.pulled_type(), model.lamp()], [InstanceLever.AWAITING, "m1.4xlarge", 2])
	model.pull(1)
	model.choose()
	equal(model.pulled_type(), "m1.4xlarge", "a held lever is not pulled elsewhere")
	model.hold("not-a-type")
	equal(model.pulled_type(), "m1.4xlarge")
	model.release()
	equal([model.stage, model.pulled_type()], [InstanceLever.REST, "m1.2xlarge"])
	model.release()
	equal(model.stage, InstanceLever.REST, "nothing held, nothing let go")
	model.filter = "zzz"
	check(model.pick("m1.xlarge") and not model.pick("none"), "a type is picked by its name")
	equal([model.stage, model.pulled_type(), model.filter, model.rows()[model.cursor]["type"]], ["armed", "m1.xlarge", "", "m1.xlarge"])
	check(model.pick("m1.2xlarge"))
	equal(model.stage, InstanceLever.REST, "the current type is no pull")


func test_the_desk_walks_a_request_from_the_pick_to_pending_and_back() -> void:
	var panel := LeverPanel.new()
	panel.requests = true
	var desk := DispatchDesk.new(panel.model)
	var sent := []
	panel.apply_requested.connect(func(lever: String, type: String) -> void: sent.append(["request", lever, type]))
	panel.cancel_requested.connect(func(lever: String, type: String) -> void: sent.append(["cancel", lever, type]))
	desk.observe(Dispatch.parse(document()), 2, 100.0)
	equal([panel.model.stage, panel.model.pulled_type()], ["rest", "m1.2xlarge"])
	check(not panel.key(KEY_DELETE), "nothing to cancel at rest")
	check(panel.model.pick("m1.4xlarge"))
	desk.answer(100.1)
	equal(InstanceLever.readout(panel.model.shown_whatif())["mechanism"], Dispatch.MECHANISM, "the what-if is answered from the feed's own numbers at once")
	equal(panel.model.plan["summary"], "a request, not a resize")
	panel.key(KEY_ENTER)
	equal([panel.model.stage, panel.note()], ["confirm", "⏎ again requests (nothing is resized from here)"])
	panel.key(KEY_ENTER)
	equal(sent, [["request", "dispatch", "m1.4xlarge"]], "the second enter asks the owner to send it")
	equal(desk.sending(101.0), "m1.4xlarge")
	equal(panel.model.stage, "applying")
	desk.observe(Dispatch.parse(document()), 2, 101.5)
	equal(panel.model.stage, "applying", "a feed that has not heard yet changes nothing")
	equal(desk.requested(true, {"ok": true, "stage": "awaiting"}, 102.0), "m1.4xlarge requested for the dispatch server: pending, nothing is resized from here")
	equal([panel.model.stage, panel.lamp_word(2), panel.note()], [InstanceLever.AWAITING, "REQUESTED", "PENDING · an operator resizes · del cancels"])
	desk.observe(Dispatch.parse(document()), 2, 103.0)
	equal(panel.model.stage, InstanceLever.AWAITING, "the feed's next answer may still be the old one: the request stays")
	desk.observe(Dispatch.parse(document(asked())), 2, 106.0)
	equal([panel.model.stage, panel.model.pulled_type()], [InstanceLever.AWAITING, "m1.4xlarge"])
	check(panel.key(KEY_DELETE), "del takes the request back")
	equal(sent[-1], ["cancel", "dispatch", "m1.4xlarge"])
	desk.cancelling(107.0)
	equal(desk.cancelled(true, {"ok": true}, 107.5), "request for m1.4xlarge cancelled")
	equal([panel.model.stage, panel.model.pulled_type()], ["rest", "m1.2xlarge"])
	desk.observe(Dispatch.parse(document(asked())), 2, 108.0)
	equal(panel.model.stage, "rest", "a feed that still shows it right after the cancellation is not believed")
	desk.observe(Dispatch.parse(document()), 2, 111.0)
	equal(panel.model.stage, "rest")
	panel.free()


func test_the_desk_follows_what_the_feed_says() -> void:
	var desk := DispatchDesk.new()
	desk.observe(Dispatch.parse(document(asked())), 0, 0.0)
	equal([desk.model.stage, desk.model.pulled_type()], [InstanceLever.AWAITING, "m1.4xlarge"], "a request made elsewhere (or before this console started) shows as pending")
	equal(desk.model.plan["summary"], "a request, not a resize", "with its plan")
	var moved := document()
	moved["instance_type"] = "m1.4xlarge"
	moved["vcpu"] = 16
	desk.observe(Dispatch.parse(moved), 0, 60.0)
	equal([desk.model.stage, desk.model.lever()["current"], desk.model.pulled_type()], ["rest", "m1.4xlarge", "m1.4xlarge"], "carried out: the server runs on it and the lever rests there")
	desk.observe(Dispatch.parse(document(asked("m1.xlarge"))), 0, 120.0)
	desk.observe(Dispatch.parse(document()), 0, 180.0)
	equal(desk.model.stage, "rest", "cancelled elsewhere: at rest again")
	desk.observe(null, -1, 200.0)
	equal([desk.model.levers.size(), desk.model.error], [0, "the feed does not say what the server runs on"])
	var refused := DispatchDesk.new()
	refused.observe(Dispatch.parse(document()), 0, 0.0)
	refused.model.pick("m1.4xlarge")
	refused.answer(0.1)
	refused.model.press()
	refused.model.press()
	equal(refused.requested(false, {"error": "this feed only reads: requests are off"}, 1.0), "request not taken: this feed only reads: requests are off")
	equal(refused.model.stage, InstanceLever.FAILED)
	equal(refused.cancelled(false, {}, 2.0), "request not cancelled: no answer from the feed")
	var locked := LeverPanel.new()
	locked.requests = true
	var reads := DispatchDesk.new(locked.model)
	reads.observe(Dispatch.parse(document(null, false)), 0, 0.0)
	locked.model.pick("m1.4xlarge")
	reads.answer(0.1)
	locked.key(KEY_ENTER)
	locked.key(KEY_ENTER)
	equal([locked.model.stage, locked.note()], [InstanceLever.LOCKED, "LOCKED · this feed takes no request"], "a feed that takes no request: the lever is locked")
	var plain := LeverPanel.new()
	equal([plain.lamp_word(2), plain.cancel()], ["APPLYING", false], "the worker classes' panel keeps its own words and has nothing to cancel")
	equal([plain.height_for(8), locked.height_for(8), locked.height_for(14), locked.height_for(400)], [LeverPanel.HEIGHT, LeverPanel.REQUEST_HEIGHT, 14 * LeverPanel.ROW + 150.0, LeverPanel.HEIGHT], "a short list of requests takes a lower panel")
	locked.free()
	plain.free()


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

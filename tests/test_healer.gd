# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const NOW := 1767225600.0


static func feed(actions: Array, now: float = NOW, breaker: bool = false, used: int = 0) -> Dictionary:
	return {"polled_at": "2026-01-01T00:00:00Z",
		"healer": {"known": true, "mode": "live", "now": now, "last_pass": now - 30.0,
			"breaker": {"open": breaker, "open_until": now + 1800.0 if breaker else 0, "consecutive": 3 if breaker else 0},
			"budget": {"per_hour": 12, "used": used, "left": 12 - used}, "actions": actions}}


static func action(kind: String, at: float, evaluation: String = "e1", id: String = "b1") -> Dictionary:
	return {"at": at, "kind": kind, "target": "build", "evaluation": evaluation, "id": id, "class": "a rule"}


func test_the_feed_parses_and_a_feed_without_a_healer_is_unknown() -> void:
	var healer := Fleet.parse(feed([action("retry", NOW - 5.0)], NOW, false, 3)).healer
	check(healer.known)
	equal(healer.mode, "live")
	equal(healer.used, 3)
	equal(healer.left, 9)
	check(not healer.spent() and not healer.breaker_open)
	equal(healer.actions[0].kind, Healer.RETRY)
	equal(healer.actions[0].evaluation, "e1")
	check(Fleet.parse(feed([], NOW, true, 12)).healer.spent())
	check(Fleet.parse(feed([], NOW, true)).healer.breaker_open)
	check(not Fleet.parse({"polled_at": "x"}).healer.known)
	check(not Fleet.parse({"healer": "nonsense"}).healer.known)


func test_a_live_shaped_idle_feed_shows_a_station_that_only_watches() -> void:
	var show := HealerShow.new()
	show.observe(Fleet.parse(feed([])).healer, 0.0)
	for step in 20:
		show.update(0.1, step * 0.1)
	near(show.presence, 1.0)
	check(show.events.is_empty())
	near(show.station(2.0), HealerShow.WATCHING)
	near(show.alarm, 0.0)


func test_a_new_retry_is_one_mend_and_an_old_one_plays_nothing() -> void:
	var show := HealerShow.new()
	show.observe(Fleet.parse(feed([action("retry", NOW - 600.0, "e0", "old")])).healer, 0.0)
	check(show.events.is_empty(), "what a console finds when it connects is history")
	var rows := [action("retry", NOW - 600.0, "e0", "old"), action("retry", NOW + 4.0, "e1", "new")]
	show.observe(Fleet.parse(feed(rows, NOW + 5.0)).healer, 10.0)
	equal(show.events.size(), 1)
	equal(show.events[0].evaluation, "e1")
	show.observe(Fleet.parse(feed(rows, NOW + 10.0)).healer, 15.0)
	equal(show.events.size(), 1, "the same action again is not a second mend")
	equal(show.mends, 1)
	show.update(0.1, 10.5)
	check(show.station(10.5) > 0.9, "the station is lit while it acts")
	show.update(0.1, 10.0 + HealerShow.MEND + 0.1)
	check(show.events.is_empty())


func test_a_mend_travels_then_stitches_then_glows() -> void:
	near(HealerShow.travel(0.0), 0.0)
	near(HealerShow.travel(HealerShow.TRAVEL), 1.0)
	near(HealerShow.stitch(HealerShow.TRAVEL * 0.5), 0.0)
	near(HealerShow.stitch(HealerShow.TRAVEL * 0.85 + HealerShow.STITCH), 1.0)
	near(HealerShow.glow(HealerShow.TRAVEL + HealerShow.STITCH * 0.5), 0.0)
	check(HealerShow.glow(HealerShow.TRAVEL + HealerShow.STITCH * 0.9 + 0.35) > 0.6)
	near(HealerShow.glow(HealerShow.MEND), 0.0)
	var before := 0.0
	for step in 100:  # no step in the stitches
		var closed := HealerShow.stitch(step * HealerShow.MEND / 100.0)
		check(closed >= before and closed - before < 0.06)
		before = closed


func test_a_decline_shakes_and_dims_without_a_mend() -> void:
	var show := HealerShow.new()
	show.observe(Fleet.parse(feed([])).healer, 0.0)
	show.observe(Fleet.parse(feed([action("declined", NOW + 1.0), action("denied", NOW + 2.0, "e2", "b2"), action("noted", NOW + 2.0, "e3", "b3")], NOW + 3.0)).healer, 5.0)
	equal(show.events.size(), 2, "what the server retries itself is no cue")
	equal(show.mends, 0)
	equal(show.declines, 2)
	near(HealerShow.fade(0.0), 0.0)
	check(HealerShow.fade(0.3) > 0.8)
	near(HealerShow.fade(HealerShow.DECLINE), 0.0)
	check(absf(HealerShow.shake(0.07)) > 0.5)
	near(HealerShow.shake(HealerShow.DECLINE), 0.0)


func test_an_open_breaker_and_a_spent_budget_light_the_station() -> void:
	var show := HealerShow.new()
	show.observe(Fleet.parse(feed([], NOW, true)).healer, 0.0)
	for step in 20:
		show.update(0.1, step * 0.1)
	near(show.alarm, 1.0)
	check(show.station(2.0) >= 0.85)
	show.observe(Fleet.parse(feed([], NOW, false, 12)).healer, 2.0)
	for step in 20:
		show.update(0.1, 2.0 + step * 0.1)
	near(show.alarm, 0.0)
	near(show.spent, 1.0)
	check(show.station(4.0) >= 0.85)
	show.observe(Fleet.parse({"polled_at": "x"}).healer, 4.0)
	for step in 20:
		show.update(0.1, 4.0 + step * 0.1)
	check(not show.any())


func test_the_view_draws_the_station_and_a_mend_on_the_evaluation() -> void:
	var view := WorldView.new()
	view.with_environment = false
	view.eye = Vector3(0.0, 120.0, 180.0)
	var world := World.new()
	view.ribbons.begin()
	view.glows.begin()
	view._healer(world)
	equal(view.glows._count, 0)
	var show := HealerShow.new()
	view.healer = show
	show.observe(Fleet.parse(feed([])).healer, world.time)
	for step in 20:
		show.update(0.1, world.time)
	view._healer(world)
	var idle_glows: int = view.glows._count
	var idle_ribbons: int = view.ribbons._count
	check(idle_glows >= 2 and idle_ribbons >= 2, "the station: a ring, a halo, a cross")
	show.observe(Fleet.parse(feed([action("retry", NOW + 1.0)], NOW + 2.0)).healer, world.time)
	world.time += HealerShow.TRAVEL + HealerShow.STITCH * 0.5
	view.ribbons.begin()
	view.glows.begin()
	view._healer(world)
	check(view.ribbons._count > idle_ribbons + 4, "stitches round the target")
	check(WorldView.healer_unit(240.0) > WorldView.healer_unit(10.0), "the station keeps its size on the screen")
	view.free()

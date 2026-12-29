# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_systems_sit_apart_in_the_galaxy_by_their_index() -> void:
	equal(StarSystem.offset_of(0), Vector3.ZERO, "the first at the origin")
	equal(StarSystem.offset_of(1), Vector3(StarSystem.SPACING, 0.0, 0.0))
	equal(StarSystem.offset_of(2), Vector3(2.0 * StarSystem.SPACING, 0.0, 0.0))
	check(StarSystem.SPACING > 2.0 * maxf(World.WORKER_RING, World.CACHE_ARC) * 2.0, "wider than two systems' reach: they never overlap")
	check(StarSystem.SPACING > 2.0 * (World.ring_for(16) + FleetMoons.family_reach(World.ring_for(16), 16, 12) + 4.0), "even with sixteen crowded workers each")


func test_the_title_is_the_project_the_feed_names_else_the_consoles_own_else_the_host() -> void:
	equal(StarSystem.title_of("proj-a", 0, "http://127.0.0.1:8080"), "proj-a", "the feed's project wins")
	equal(StarSystem.title_of("proj-b", 2, ""), "proj-b")
	equal(StarSystem.title_of("", 0, "http://127.0.0.1:8080"), Header.TITLE, "the first system without a project reads as the console always did")
	equal(StarSystem.title_of("", 1, "http://127.0.0.1:8081/"), "127.0.0.1:8081", "another system without a project: its server as typed")
	equal(StarSystem.title_of("", 1, ""), Header.TITLE, "a replay has no host")


func test_a_system_carries_its_own_world_view_and_labels_and_says_when_its_link_is_down() -> void:
	var pair := Cli.Connection.new()
	pair.url = "http://127.0.0.1:8081"
	var star := StarSystem.new(1, pair)
	equal(star.position, StarSystem.offset_of(1))
	equal(star.world.title, "127.0.0.1:8081")
	equal(star.name_label.text, "127.0.0.1:8081", "the sun's label says the title")
	check(star.view.get_parent() == star and star.log_tail.get_parent() == star, "its view and its log tail are its own")
	check(not star.view.with_environment, "only the first system brings the scene's environment")
	check(not star.down(), "a fresh link is up")
	star.set_project("proj-c")
	equal([star.world.title, star.name_label.text], ["proj-c", "proj-c"], "the feed's project renames the sun")
	star.transmission.connected = false
	check(star.down() and star.tone() == "bad")
	equal(StarSystem.status_text(false, 0.0, ""), "NO SIGNAL")
	equal(StarSystem.status_text(true, 12.4, ""), "RECONNECTING 12s")
	equal(StarSystem.status_text(true, 0.0, ""), "", "an up link has no status line")
	equal(StarSystem.status_text(false, 3.0, "HTTP 403"), "TOKEN REFUSED", "a refused token outranks the rest")
	star.refused = "HTTP 403"
	star.transmission.connected = true
	check(star.down(), "a refused token keeps the system down")
	var first := StarSystem.new()
	equal([first.index, first.world.title, first.view.with_environment], [0, Header.TITLE, true])
	star.free()
	first.free()


func test_the_flight_eases_the_galaxy_to_the_chosen_system_and_lifts_the_camera_midway() -> void:
	var flight := SystemFlight.new()
	equal(flight.at(), Vector3.ZERO, "at rest the galaxy sits where it is")
	equal(flight.lift(), 0.0)
	flight.start(Vector3.ZERO, Vector3(-240.0, 0.0, 0.0), 1.0)
	check(flight.flying)
	equal(flight.step(0.0), Vector3.ZERO, "it starts where it was")
	var half := flight.step(0.5)
	near(half.x, -120.0, 0.01, "halfway in at mid-flight (smoothstep is symmetric)")
	near(flight.lift(), SystemFlight.LIFT, 0.01, "the camera is lifted most at mid-flight")
	var early := SystemFlight.eased(0.25)
	check(early < 0.25 and SystemFlight.eased(0.75) > 0.75, "eased: slow out, slow in")
	var done := flight.step(0.6)
	equal(done, Vector3(-240.0, 0.0, 0.0), "lands exactly")
	check(not flight.flying and flight.lift() == 0.0, "and rests")
	flight.start(Vector3(-240.0, 0.0, 0.0), Vector3.ZERO, 0.0)
	check(not flight.flying and flight.at() == Vector3.ZERO, "no seconds: it snaps (the tree view)")
	flight.start(Vector3.ZERO, Vector3.ZERO)
	check(not flight.flying, "nowhere to go: no flight")


func test_the_card_slides_out_the_way_the_arrow_points_away_from_and_the_new_one_in_from_its_side() -> void:
	var slide := CardSlide.new()
	check(not slide.running and slide.new_offset(300.0) == 0.0 and slide.new_alpha() == 1.0, "at rest the card sits in place")
	slide.start(1)
	check(slide.running)
	equal([slide.old_offset(300.0), slide.new_offset(300.0), slide.old_alpha(), slide.new_alpha()], [0.0, 300.0, 1.0, 0.0], "next: the old card in place, the new one a width to the right")
	slide.step(CardSlide.SECONDS / 2.0)
	near(slide.old_offset(300.0), -150.0, 0.01, "halfway the old card has gone half a width left")
	near(slide.new_offset(300.0), 150.0, 0.01, "and the new one is half a width right")
	near(slide.old_alpha(), 0.5, 0.01)
	check(not slide.step(CardSlide.SECONDS), "it ends")
	equal([slide.old_offset(300.0), slide.new_offset(300.0)], [-300.0, 0.0], "the old card is a width left and gone, the new in place")
	slide.start(-1)
	equal([slide.old_offset(300.0), slide.new_offset(300.0)], [0.0, -300.0], "previous: the new card comes from the left")
	slide.step(CardSlide.SECONDS / 2.0)
	near(slide.old_offset(300.0), 150.0, 0.01, "and the old one leaves to the right")


func test_the_arrows_and_the_pips_draw_the_systems_on_the_title_card() -> void:
	var left := SystemArrow.new(-1)
	var right := SystemArrow.new(1)
	equal([left.direction, right.direction], [-1, 1])
	var points := SystemArrow.points(14.0, 1)
	check(points.size() == 3 and points[1].x > points[0].x and points[1].x > points[2].x, "▶ points right")
	points = SystemArrow.points(14.0, -1)
	check(points[1].x < points[0].x and points[1].x < points[2].x, "◀ points left")
	check(left.tooltip_text.contains(",") and right.tooltip_text.contains("."), "the tips name the keys")
	var pressed := []
	right.pressed.connect(func(direction: int) -> void: pressed.append(direction))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	right._gui_input(click)
	equal(pressed, [1], "a click asks for the next system")
	var pips := SystemPips.new()
	pips.set_pips(3, 1, PackedStringArray(["good", "bad", "good"]))
	equal([pips.count, pips.current], [3, 1])
	equal(pips.custom_minimum_size.x, 3.0 * SystemPips.PITCH, "room for one pip per system")
	equal(SystemPips.color_of("good", true), SystemPips.TONES["good"], "the current pip at full strength")
	check(SystemPips.color_of("bad", false).a < 1.0, "the others fainter, in their link's tone")
	left.free()
	right.free()
	pips.free()

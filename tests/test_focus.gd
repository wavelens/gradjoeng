# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_toggle_picks_a_body_and_a_second_click_releases_it() -> void:
	var focus := Focus.new()
	check(not focus.active())
	check(focus.toggle("evaluation", "e1"), "the first click picks")
	check(focus.is_on("evaluation", "e1"))
	check(focus.toggle("worker", "w1"), "another body moves the pick")
	equal(focus.kind, "worker")
	check(not focus.toggle("worker", "w1"), "the same body again releases")
	check(not focus.active())
	focus.toggle("cache", "c1")
	focus.release()
	equal([focus.kind, focus.id], ["", ""])


func test_a_vanished_body_hands_the_pick_to_its_parent_or_nothing() -> void:
	equal(Focus.parent_of("build", "e1/b1"), PackedStringArray(["evaluation", "e1"]), "a build's evaluation")
	equal(Focus.parent_of("evaluation", "e1"), PackedStringArray(["", ""]), "an evaluation has no parent")
	equal(Focus.parent_of("worker", "w1"), PackedStringArray(["", ""]))
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	focus.fall_back("evaluation", "e1")
	check(focus.is_on("evaluation", "e1") and focus.active(), "picked the parent now")
	focus.fall_back("", "")
	check(not focus.active(), "nothing is the fallback of last resort")


func test_the_centre_eases_to_the_held_body_and_keeps_following_it() -> void:
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	focus.update(0.1, Vector3(10, 0, 0))
	check(focus.centre.x > 0.0 and focus.centre.x < 10.0, "part of the way after a short step")
	for i in 60:
		focus.update(0.1, Vector3(10, 0, 0))
	near(focus.centre.x, 10.0, 0.01)
	for i in 60:
		focus.update(0.1, Vector3(0, 0, 12))
	near(focus.centre.z, 12.0, 0.01, "the centre follows the body as it orbits")
	focus.release()
	for i in 60:
		focus.update(0.1, Vector3(99, 99, 99))
	near(focus.centre.length(), 0.0, 0.01, "released, the centre returns to the server and ignores the body")


func test_a_vanished_body_glides_the_centre_over_to_its_parent() -> void:
	var focus := Focus.new()
	focus.toggle("build", "e1/b1")
	for i in 60:
		focus.update(0.1, Vector3(10, 0, 0))
	focus.fall_back("evaluation", "e1")
	var before := focus.centre
	focus.update(0.016, Vector3(-10, 0, 0))
	check(before.distance_to(focus.centre) < 1.0, "the centre glides over, it does not jump")
	for i in 60:
		focus.update(0.1, Vector3(-10, 0, 0))
	near(focus.centre.x, -10.0, 0.01, "and settles on the parent")


func test_the_pointer_highlights_ahead_of_the_held_body_and_there_is_one_highlight() -> void:
	equal(Focus.highlighted({}, "", ""), {}, "nothing hovered, nothing held")
	equal(Focus.highlighted({}, "worker", "w1"), {"kind": "worker", "id": "w1"}, "the held body")
	equal(Focus.highlighted({"kind": "build", "id": "e1/b1", "center": Vector2.ZERO, "radius": 3.0}, "worker", "w1"), {"kind": "build", "id": "e1/b1"}, "the pointer's body first")


func test_nearest_picks_the_body_under_the_pointer_and_prefers_the_smaller_one() -> void:
	var spots: Array[Dictionary] = [
		{"kind": "evaluation", "id": "e1", "center": Vector2(100, 100), "radius": 40.0},
		{"kind": "build", "id": "e1/b1", "center": Vector2(110, 100), "radius": 4.0},
		{"kind": "worker", "id": "w1", "center": Vector2(300, 100), "radius": 12.0},
	]
	equal(Focus.nearest(spots, Vector2(111, 101))["kind"], "build", "a build over its evaluation wins")
	equal(Focus.nearest(spots, Vector2(80, 100))["kind"], "evaluation")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH - 1))["kind"], "worker", "within reach of the edge")
	equal(Focus.nearest(spots, Vector2(300, 100 + 12 + Focus.REACH + 1)), {}, "past the reach")
	equal(Focus.nearest([], Vector2.ZERO), {})

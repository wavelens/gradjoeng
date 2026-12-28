# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_marker_is_a_glow_a_ring_and_four_turning_ticks() -> void:
	var shapes := SelectionOverlay.shapes(20.0, 0.0)
	equal(shapes.size(), 2 + SelectionOverlay.TICKS)
	equal([shapes[0]["kind"], shapes[1]["kind"], shapes[2]["kind"]], ["glow", "ring", "arc"])
	near(shapes[2]["radius"], 32.0, 1e-6, "the ticks ring a body at 1.6 times its radius")
	check(shapes[1]["radius"] < shapes[2]["radius"] and shapes[0]["radius"] > shapes[2]["radius"], "the ring inside the ticks, the glow outside")
	near(SelectionOverlay.shapes(2.0, 0.0)[2]["radius"], 10.0, 1e-6, "never smaller than a dot the eye can find")
	var later := SelectionOverlay.shapes(20.0, 1.0)
	near(later[2]["from"] - shapes[2]["from"], SelectionOverlay.TURN, 1e-6, "the ticks turn with time")
	check(later[1]["alpha"] != shapes[1]["alpha"], "the ring breathes")


func test_the_overlay_keeps_the_located_body_and_forgets_it_when_none_is_highlighted() -> void:
	var overlay := SelectionOverlay.new()
	overlay.show_selection({"center": Vector2(10, 20), "radius": 2.0}, 3.0)
	equal([overlay.selection["center"], overlay.selection["radius"], overlay.selection["now"]], [Vector2(10, 20), 6.0, 3.0], "a tiny body gets a marker of a visible size")
	overlay.show_selection({}, 4.0)
	equal(overlay.selection, {})
	overlay.free()

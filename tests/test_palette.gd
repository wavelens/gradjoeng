# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_cpu_color_runs_green_blue_red() -> void:
	var green := Palette.cpu(0)
	var blue := Palette.cpu(50)
	var red := Palette.cpu(100)
	check(green.g == maxf(green.r, maxf(green.g, green.b)), "0% is green")
	check(blue.b == maxf(blue.r, maxf(blue.g, blue.b)), "50% is blue")
	check(red.r == maxf(red.r, maxf(red.g, red.b)), "100% is red")
	equal(Palette.cpu(150), red)


func test_message_color_matches_kind_fragment() -> void:
	equal(Palette.message("log_chunk"), Color("46ff8c"))
	equal(Palette.message("mystery"), Color("dcdcff"))


func test_fleet_states_have_distinct_colors() -> void:
	var colors := Fleet.STATES.map(Palette.fleet)
	for i in colors.size():
		for j in colors.size():
			check(i == j or colors[i] != colors[j], "%s and %s share a color" % [Fleet.STATES[i], Fleet.STATES[j]])
	equal(Palette.fleet("bogus"), Palette.FLEET["other"])


func test_a_marker_glyph_per_tone_and_event_class() -> void:
	equal([Palette.marker("good"), Palette.marker("ok"), Palette.marker("bad"), Palette.marker("fail")], ["✓", "✓", "✗", "✗"])
	equal([Palette.marker("drain"), Palette.marker("resume"), Palette.marker("scale-in"), Palette.marker("scale-out")], ["▼", "▲", "−", "+"])
	equal([Palette.marker("retry"), Palette.marker("reload"), Palette.marker("info"), Palette.marker("nonsense")], ["↻", "↺", "·", "·"])
	for cls in OperatorEvents.CLASSES:
		check(Palette.MARKERS.has(cls), "every event class has its glyph: " + cls)


func test_a_muted_color_keeps_its_hue_and_loses_saturation() -> void:
	for name in Palette.KINDS:
		var color: Color = Palette.KINDS[name]
		var muted := Palette.muted(color)
		near(muted.h, color.h, 0.02, "%s keeps its hue" % name)
		check(muted.s < color.s, "%s is less saturated" % name)
		check(muted.v <= color.v, "%s is no brighter" % name)
	equal(Palette.muted(Color(1, 0, 0, 0.5)).a, 0.5, "the alpha is kept")

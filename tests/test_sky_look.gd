# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test_sky_look.cfg"


func _sky(arguments: Array) -> SkyLook:
	return Cli.parse(PackedStringArray(["--file", "x"] + arguments)).sky


func test_the_default_sky_is_the_classic_one() -> void:
	var options := Cli.parse(["--file", "x"])
	equal([options.sky.scheme, options.sky.kind(), options.sky.notes, options.error], ["classic", 1, [], ""])
	equal(SkyLook.from({}, []).scheme, "classic", "and with no settings file")
	check(not options.sky.moves(1.0), "nothing in it moves")
	var defaults := options.sky.uniforms(5.2, 0.4)
	equal([defaults["look"], defaults["star_light"], defaults["galaxy_light"]], [1, 0.4, 0.035], "the old sky's own lights")


func test_indigo_is_a_celestial_sky_by_name() -> void:
	var sky := _sky(["--sky", "indigo"])
	equal([sky.scheme, sky.kind(), sky.notes], ["indigo", 0, []])
	var base: Color = sky.palette()["base"]
	check(base.b > base.r and base.r > base.g, "indigo: blue over red over green")
	check(base.v <= SkyLook.BASE_VALUE + 0.001, "the base stays dark")


func test_sky_takes_every_scheme_name_and_its_aliases() -> void:
	for name in SkyLook.names():
		var sky := _sky(["--sky", name])
		equal([sky.scheme, sky.notes], [name, []], name)
		check(Cli.USAGE.contains(name), "%s is in the usage line" % name)
	equal(_sky(["--sky", "Crimson"]).scheme, "ember")
	equal(_sky(["--sky", "gold"]).scheme, "amber")
	equal([_sky(["--sky", "classic"]).kind(), _sky(["--sky", "plain"]).kind()], [1, 2])


func test_an_unknown_sky_keeps_the_default_and_says_so() -> void:
	var options := Cli.parse(["--file", "x", "--sky", "plaid"])
	equal([options.error, options.sky.scheme, options.sky.notes.size()], ["", "classic", 1])
	check(options.sky.notes[0].contains("plaid") and options.sky.notes[0].contains("keeping classic"), options.sky.notes[0])
	equal(_sky(["--sky", "teal", "--sky", "plaid"]).scheme, "teal", "what was set stays")
	check(Cli.parse(["--file", "x", "--sky"]).error != "", "a flag without a value is still an error")
	check(Cli.parse(["--file", "x", "--sky-bogus", "1"]).error.contains("unknown option"), "an unknown sky flag")


func test_sky_colours_are_hex_and_a_bad_one_keeps_the_scheme() -> void:
	var sky := _sky(["--sky-color", "#203060", "--sky-accent", "FF8800"])
	equal([sky.color, sky.accent, sky.notes], ["203060", "ff8800", []])
	equal([sky.scheme, sky.kind()], ["indigo", 0], "a colour without a named sky asks for a celestial one")
	equal(_sky(["--sky-accent", "ff8800"]).kind(), 0)
	equal(_sky(["--sky", "classic", "--sky-color", "203060"]).kind(), 1, "a named sky stays")
	equal(_sky(["--sky-color", "203060", "--sky", "classic"]).kind(), 1, "in either order")
	var colors := sky.palette()
	near(colors["base"].h, Color("203060").h, 0.01)
	near(colors["accent"].h, Color("ff8800").h, 0.01)
	check(colors["accent"].v <= 0.801 and colors["accent"].s <= 0.801, "the accent is held under the bodies' strength")
	var bright := _sky(["--sky-color", "ff00ff"]).palette()
	check(bright["base"].v <= SkyLook.BASE_VALUE + 0.001 and bright["base"].s <= SkyLook.BASE_SATURATION + 0.001, "a loud base is darkened")
	check(not bright["accent"].is_equal_approx(SkyLook.new().palette()["accent"]), "the rest follows the base")
	for bad in ["purple", "12345", "gggggg", "11223344"]:
		var kept := _sky(["--sky-color", bad, "--sky-accent", bad])
		equal([kept.color, kept.accent, kept.notes.size()], ["", "", 2], bad)
		check(kept.palette()["base"].is_equal_approx(SkyLook.new().palette()["base"]), "the scheme's base stays")


func test_sky_numbers_are_held_in_their_ranges() -> void:
	var sky := _sky(["--sky-hue", "-0.5", "--sky-nebula", "1.5", "--sky-band", "0", "--sky-stars", "2", "--sky-star-light", "0.25", "--sky-twinkle", "1"])
	equal([sky.hue, sky.nebula, sky.band, sky.stars, sky.star_light, sky.twinkle, sky.notes], [-0.5, 1.5, 0.0, 2.0, 0.25, 1.0, []])
	var far := _sky(["--sky-hue", "3", "--sky-nebula", "9", "--sky-stars", "-1", "--sky-twinkle", "7"])
	equal([far.hue, far.nebula, far.stars, far.twinkle, far.notes.size()], [1.0, 2.0, 0.0, 1.0, 4])
	var bad := _sky(["--sky-band", "lots", "--sky-star-light", "nan"])
	equal([bad.band, bad.star_light, bad.notes.size()], [1.0, 1.0, 2])
	for key in SkyLook.KNOBS:
		check(Cli.USAGE.contains("--sky-%s " % key), "--sky-%s is in the usage line" % key)
		near(SkyLook.new().get(key.replace("-", "_")), SkyLook.KNOBS[key][2])


func test_hue_turns_the_palette_and_keeps_its_depth() -> void:
	var still := SkyLook.new().palette()
	var blue := _sky(["--sky-hue", "-1"]).palette()
	var violet := _sky(["--sky-hue", "1"]).palette()
	near(fposmod(still["base"].h - blue["base"].h, 1.0), SkyLook.HUE_TURN, 0.01)
	near(fposmod(violet["base"].h - still["base"].h, 1.0), SkyLook.HUE_TURN, 0.01)
	near(blue["base"].v, still["base"].v, 0.01)


func test_the_same_values_give_the_same_sky() -> void:
	var one := _sky(["--sky", "teal", "--sky-hue", "0.3", "--sky-stars", "1.4"])
	var two := _sky(["--sky", "teal", "--sky-hue", "0.3", "--sky-stars", "1.4"])
	equal(one.uniforms(5.2, 0.4), two.uniforms(5.2, 0.4))
	check(one.uniforms(5.2, 0.4) != SkyLook.new().uniforms(5.2, 0.4), "and another sky than the default")


func test_every_scheme_stays_behind_the_scene() -> void:
	for name in SkyLook.SCHEMES:
		var colors := _sky(["--sky", name]).palette()
		check(colors["base"].v <= SkyLook.BASE_VALUE, "%s: a dark base" % name)
		check(colors["accent"].v <= 0.8 and colors["edge"].v <= 0.8, "%s: nebulae under the bodies' strength" % name)
	# The hues the scene uses for a state: failed (red), completed (green), evaluating (amber),
	# worker (cyan). The sky's schemes in those hues are greyer and darker than the state's colour.
	for pair in [["ember", "failed"], ["emerald", "completed"], ["amber", "evaluating"], ["teal", "substituted"]]:
		var accent: Color = _sky(["--sky", pair[0]]).palette()["accent"]
		var state := Palette.state(pair[1])
		check(accent.s < state.s and accent.v <= state.v * 0.6, "%s against %s" % pair)


func test_twinkle_follows_the_screen_fx_and_stops_when_calm() -> void:
	var sky := _sky(["--sky", "indigo"])
	check(sky.moves(Transmission.SCREEN_FX), "a celestial sky twinkles")
	check(not sky.moves(0.0), "not with --calm")
	near(sky.uniforms(5.2, 0.0)["twinkle"], 0.0)
	check(sky.twinkle_depth(1.0) > sky.twinkle_depth(0.4), "deeper with stronger effects")
	check(sky.twinkle_depth(1.0) <= SkyLook.TWINKLE_DEPTH, "never past the depth")
	check(not _sky(["--sky-twinkle", "0"]).moves(1.0), "off by its own flag")
	check(not _sky(["--sky", "classic"]).moves(1.0) and not _sky(["--sky", "plain"]).moves(1.0), "the classic and the plain sky stand still")


func test_classic_keeps_the_old_lights_and_plain_takes_a_colour() -> void:
	var classic := _sky(["--sky", "classic"]).uniforms(5.2, 0.4)
	equal([classic["look"], classic["star_light"], classic["galaxy_light"]], [1, 0.4, 0.035])
	var plain := _sky(["--sky", "plain"]).uniforms(1.0, 0.4)
	equal(plain["look"], 2)
	var own := _sky(["--sky", "plain", "--sky-color", "101820"]).uniforms(1.0, 0.4)
	check(own["base_tint"] != plain["base_tint"], "the plain sky takes --sky-color")


func test_the_settings_file_sets_the_sky_and_a_flag_wins() -> void:
	Settings.forget(PATH)
	equal(Settings.load_sky(PATH), {})
	var config := ConfigFile.new()
	config.set_value("sky", "scheme", "emerald")
	config.set_value("sky", "star_light", 1.5)
	config.set_value("sky", "nebula", "much")
	config.save(PATH)
	var saved := SkyLook.from(Settings.load_sky(PATH), [])
	equal([saved.scheme, saved.star_light, saved.nebula, saved.notes.size()], ["emerald", 1.5, 1.0, 1])
	var flagged := SkyLook.from(Settings.load_sky(PATH), Cli.parse(["--file", "x", "--sky", "silver"]).sky_given)
	equal([flagged.scheme, flagged.star_light], ["silver", 1.5])
	Settings.forget(PATH)


func test_the_view_draws_a_still_sky_with_the_still_shader() -> void:
	var view := WorldView.new()
	view._environment().free()
	view._screen_fx = 0.4
	view._apply_sky()
	equal(view._sky_material.shader, WorldView.SKY_SHADER, "the classic sky stands still")
	equal(view._sky_material.get_shader_parameter("look"), 1)
	var indigo := SkyLook.new()
	indigo.put("", "indigo")
	view.set_sky(indigo)
	equal(view._sky_material.shader, WorldView.SKY_TWINKLE_SHADER)
	check(view._sky_material.get_shader_parameter("twinkle") > 0.0, "twinkle set")
	view._screen_fx = 0.0
	view._apply_sky()
	equal(view._sky_material.shader, WorldView.SKY_SHADER, "calm: the shader without the clock")
	var look := SkyLook.new()
	look.put("", "ember")
	view._screen_fx = 0.4
	view.set_sky(look)
	equal(view._sky_material.get_shader_parameter("base_tint"), look.uniforms(WorldView.SHOW_EXPOSURE, 0.4)["base_tint"])
	view.free()

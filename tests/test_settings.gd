# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const PATH := "user://test-settings.cfg"


func test_the_controls_panels_width_is_remembered_across_runs() -> void:
	Settings.forget(PATH)
	equal(Settings.load_panel_width(296.0, PATH), 296.0, "nothing saved: the default")
	check(Settings.save_panel_width(420.0, PATH), "saved")
	equal(Settings.load_panel_width(296.0, PATH), 420.0, "remembered")
	check(Settings.save_flat(true, PATH), "the flat state in the same file")
	equal([Settings.load_panel_width(296.0, PATH), Settings.load_flat(false, PATH)], [420.0, true], "neither clobbers the other")
	Settings.forget(PATH)
	equal(Settings.load_panel_width(296.0, PATH), 296.0, "forgotten")


func test_the_flat_view_is_remembered_across_runs() -> void:
	Settings.forget(PATH)
	equal(Settings.load_flat(false, PATH), false, "nothing saved: the default")
	equal(Settings.load_flat(true, PATH), true, "nothing saved: the default")
	check(Settings.save_flat(true, PATH), "saved")
	equal(Settings.load_flat(false, PATH), true, "remembered on")
	check(Settings.save_flat(false, PATH), "saved again")
	equal(Settings.load_flat(true, PATH), false, "remembered off")
	Settings.forget(PATH)
	equal(Settings.load_flat(true, PATH), true, "forgotten")

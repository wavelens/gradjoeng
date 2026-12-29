# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The fleet band's toggle (`b`, the strip's own toggle, the tab): two states, the strip and the
## details, never hidden while the feed is there; the details count as an open panel for Esc.


func test_b_toggles_the_band_between_the_strip_and_the_details_and_never_hides_it() -> void:
	var main: Node3D = load("res://src/main.gd").new()
	main.hud = Hud.new(false, "")
	var band := FleetPanel.new(5.0)
	main.fleet_panel = band
	main._show_fleet_panel(true)
	main._set_fleet_details(false)
	check(band.visible and not band.details, "the strip to start with")
	equal(main.panels.top(main._panel_showing), "", "the strip is no panel to close")
	main._cycle_fleet_panel()
	check(band.visible and band.details, "b: the details")
	equal(main.panels.top(main._panel_showing), "fleet", "the details count as an open panel (Esc folds them)")
	main._cycle_fleet_panel()
	check(band.visible and not band.details, "b again: back to the strip, never hidden")
	main._cycle_fleet_panel()
	check(band.details, "and round again")
	main._set_fleet_details(false)
	check(band.visible and not band.details, "Esc on the details folds them back to the strip")
	main._show_fleet_panel(false)
	main._cycle_fleet_panel()
	check(band.visible and not band.details, "a band the feed had taken away comes back as the strip")
	main.hud.free()
	band.free()
	main.free()

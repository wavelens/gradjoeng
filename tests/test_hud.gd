# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_contact_line_lists_dect_only_when_given() -> void:
	equal(Hud.contact_line("1234"), "Matrix: @derdennisop:matrix.org   Dect: 1234")
	equal(Hud.contact_line(""), "Matrix: @derdennisop:matrix.org")


func test_quiet_text_counts_seconds_minutes_and_hours() -> void:
	equal(Hud.quiet_text(42.9), "42s")
	equal(Hud.quiet_text(185.0), "3m")
	equal(Hud.quiet_text(3600.0 * 2 + 65.0), "2h01m")

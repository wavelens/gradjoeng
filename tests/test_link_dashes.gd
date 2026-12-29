# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func rounded(values: PackedFloat32Array) -> Array:
	return Array(values).map(func(value: float) -> float: return snappedf(value, 0.001))


func test_the_period_follows_the_ring_and_a_dash_fills_half_of_it() -> void:
	near(LinkDashes.period_for(1.0), LinkDashes.DASH / LinkDashes.FILL)
	near(LinkDashes.period_for(2.0), 2.0 * LinkDashes.period_for(1.0), 1e-6, "twice the ring, twice the dash")
	check(LinkDashes.period_for(0.0) > 0.0, "never a zero period")
	equal(rounded(LinkDashes.segments(10.0, 2.0, 0.0)), [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0], "dashes as long as their gaps, from the start")


func test_the_dashes_march_a_dash_length_every_half_second_toward_the_end() -> void:
	near(LinkDashes.phase(0.0), 0.0)
	near(LinkDashes.phase(LinkDashes.DASH_SECONDS), LinkDashes.FILL, 1e-6, "half a second on, the pattern has moved a dash length (FILL of a period)")
	near(LinkDashes.phase(2.0 * LinkDashes.DASH_SECONDS), 0.0, 1e-6, "a whole period on, it wraps")
	near(LinkDashes.phase(2.3 * LinkDashes.DASH_SECONDS), 0.15, 1e-6)
	var before := LinkDashes.segments(10.0, 2.0, LinkDashes.phase(0.0))
	var after := LinkDashes.segments(10.0, 2.0, LinkDashes.phase(0.1))
	near(after[2] - before[2], 0.1 / LinkDashes.DASH_SECONDS * LinkDashes.FILL * 2.0, 1e-4, "a dash's start moved toward the line's end by the time's share of a period")
	check(after[2] > before[2], "forward, from the evaluation to the node")


func test_the_dashes_are_clipped_to_the_line() -> void:
	equal(rounded(LinkDashes.segments(2.5, 2.0, 0.75)), [0.0, 0.5, 1.5, 2.5], "the dash entering from before the start and the one leaving past the end are cut")
	equal(LinkDashes.segments(0.0, 2.0, 0.0).size(), 0, "no line, no dashes")
	equal(LinkDashes.segments(5.0, 0.0, 0.0).size(), 0, "no period, no dashes")
	equal(rounded(LinkDashes.segments(0.4, 2.0, 0.5)), [], "a gap over the whole line")

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_a_source_appears_the_first_time_it_is_used() -> void:
	var sources := Substituters.new()
	check(sources.is_empty())
	var entry := sources.streak("cache.nixos.org", "upstream", "hello-2.12", 3.0)
	equal(sources.order, ["cache.nixos.org"])
	equal([entry.display, entry.kind, entry.index, entry.born], ["cache.nixos.org", "upstream", 0, 3.0])
	equal(entry.color, Substituters.PALETTE[0], "the first colour of the palette")
	equal([entry.count, Array(entry.recent), entry.flash], [1, ["hello-2.12"], 1.0])
	near(Vector2(entry.position.x, entry.position.z).length(), Bodies.CACHE_BAND_RADIUS, 0.001, "its stack sits on the cache band's circle")
	equal(entry.position.y, Bodies.CACHE_BAND_CENTER.y, "at the band's height, with the instance's satellites")
	equal(entry.position, Substituters.position_of(0, 1), "alone, at the middle of its half")
	check(entry.position.z > 0.0 and Bodies.band_slot(0, 1, true).z < 0.0, "on the near half; the instance's caches take the far one")


func test_a_second_source_gets_the_next_colour_and_both_move_to_their_slots() -> void:
	var sources := Substituters.new()
	var first := sources.observe("cache.nixos.org", "upstream")
	var second := sources.observe("FlakeHub", "upstream")
	equal(sources.order, ["cache.nixos.org", "FlakeHub"])
	equal([first.index, second.index], [0, 1])
	equal(second.color, Substituters.PALETTE[1])
	check(first.color != second.color, "a different colour")
	equal(second.position, Substituters.position_of(1, 2), "the newcomer appears in its slot")
	var step := first.position.distance_to(Substituters.position_of(0, 1))
	equal(step, 0.0, "the first beacon is still where it was")
	sources.update(1.0 / 60.0)
	check(first.position.distance_to(Substituters.position_of(0, 1)) > 0.0 and first.position.distance_to(Substituters.position_of(0, 1)) < 1.0, "and moves over to make room by a step, not at once")
	for frame in 240:
		sources.update(1.0 / 60.0)
	check(first.position.distance_to(Substituters.position_of(0, 2)) < 0.05, "until it is in its slot")
	check(first.position.distance_to(second.position) > 1.0, "the stacks do not overlap")
	for index in 2:
		check(Substituters.position_of(index, 2).distance_to(Bodies.band_slot(index, 2, true)) > 10.0, "never in a satellite's slot")


func test_a_repeat_uses_the_existing_entry() -> void:
	var sources := Substituters.new()
	var entry := sources.streak("our cache", "cache", "bash-5.3", 1.0)
	entry.flash = 0.0
	var again := sources.streak("our cache", "cache", "zlib-1.3", 2.0)
	check(again == entry, "the same entry")
	equal(sources.order, ["our cache"], "no second beacon")
	equal([again.count, Array(again.recent), again.flash, again.born], [2, ["zlib-1.3", "bash-5.3"], 1.0, 1.0])
	equal(sources.observe("our cache").color, entry.color, "and the same colour")


func test_an_empty_source_is_the_unresolved_beacon_and_the_palette_wraps() -> void:
	var sources := Substituters.new()
	equal(sources.observe("").id, Substituters.UNRESOLVED)
	for i in Substituters.PALETTE.size() + 1:
		sources.observe("source %d" % i)
	equal(sources.ordered().size(), Substituters.PALETTE.size() + 2)
	equal(Substituters.color_of(Substituters.PALETTE.size()), Substituters.PALETTE[0], "the palette wraps")


func test_the_unresolved_beacon_leaves_once_named_or_long_quiet_unless_the_feed_counts_it() -> void:
	var sources := Substituters.new()
	sources.streak("FlakeHub", "upstream", "zlib-1.3", 10.0)
	sources.streak("", "unresolved", "", 10.0)
	equal(sources.order, ["FlakeHub", Substituters.UNRESOLVED])
	sources.expire(10.0)
	equal(sources.order, ["FlakeHub", Substituters.UNRESOLVED], "a fresh streak keeps the beacon")
	sources.unstreak(Substituters.UNRESOLVED)
	equal(sources.entries[Substituters.UNRESOLVED].count, 0)
	sources.unstreak(Substituters.UNRESOLVED)
	equal(sources.entries[Substituters.UNRESOLVED].count, 0, "never below 0")
	sources.expire(10.0)
	equal(sources.order, ["FlakeHub"], "named: the beacon leaves and FlakeHub keeps its slot")
	equal(sources.entries["FlakeHub"].position, Substituters.position_of(0, 1), "the stacks close ranks")
	sources.streak("", "unresolved", "", 20.0)
	sources.expire(20.0 + Substituters.UNRESOLVED_LINGER - 1.0)
	equal(sources.order, ["FlakeHub", Substituters.UNRESOLVED], "quiet, but not yet long enough")
	sources.expire(20.0 + Substituters.UNRESOLVED_LINGER)
	equal(sources.order, ["FlakeHub"], "long quiet: the beacon leaves")
	sources.streak("", "unresolved", "", 30.0)
	sources.set_total(Substituters.UNRESOLVED, "unresolved", 3, 30.0)
	sources.expire(30.0 + Substituters.UNRESOLVED_LINGER * 2.0)
	equal(sources.order, ["FlakeHub", Substituters.UNRESOLVED], "the feed counts unresolved rows: the beacon stays")
	sources.unstreak("FlakeHub", "zlib-1.3")
	equal([sources.entries["FlakeHub"].count, Array(sources.entries["FlakeHub"].recent)], [0, []], "a named unstreak forgets the name")
	sources.forget("nobody")
	equal(sources.order.size(), 2, "forgetting a stranger is nothing")


func test_recent_names_are_bounded_and_totals_reach_the_legend() -> void:
	var sources := Substituters.new()
	for i in Substituters.RECENT + 3:
		sources.streak("FlakeHub", "upstream", "pkg-%d" % i, 0.0)
	var entry: Substituters.Entry = sources.entries["FlakeHub"]
	equal(entry.recent.size(), Substituters.RECENT)
	equal(entry.recent[0], "pkg-%d" % (Substituters.RECENT + 2), "newest first")
	sources.set_total("cache.nixos.org", "upstream", 40)
	sources.set_total("FlakeHub", "upstream", 2)
	equal(sources.legend_text(), "substituters: FlakeHub ×%d · cache.nixos.org ×40" % (Substituters.RECENT + 3), "session count or the feed's total, whichever is larger")
	equal(Substituters.new().legend_text(), "", "nothing until a source is seen")


func test_tooltip_lists_the_source_its_counts_and_what_came_from_it() -> void:
	var sources := Substituters.new()
	sources.streak("cache.nixos.org", "upstream", "hello-2.12", 0.0)
	sources.set_total("cache.nixos.org", "upstream", 5)
	var lines := Substituters.tooltip(sources.entries["cache.nixos.org"])
	equal(lines[0]["text"], "cache.nixos.org · upstream cache")
	equal(lines[1]["text"], "1 streaked in this session · 5 in the feed's window")
	check(lines.size() > 2 and lines[lines.size() - 1]["text"].contains("hello-2.12"), "the names follow")
	equal(Substituters.tooltip(sources.observe("", "unresolved"))[0]["text"], "unresolved · no source named · each streak carries its label")
	equal(Substituters.kind_text("odd"), "source unresolved")
	equal(Substituters.kind_text("cache"), "cache of the instance")


func test_a_source_the_totals_stop_listing_counts_none_and_the_unresolved_beacon_leaves() -> void:
	var sources := Substituters.new()
	sources.streak("cache.nixos.org", "upstream", "zlib-1.3", 1.0)
	sources.retotal([{"source": "cache.nixos.org", "kind": "upstream", "count": 4}, {"source": "unresolved", "kind": "unresolved", "count": 3}], 1.0)
	sources.expire(1.0)
	equal(sources.order, ["cache.nixos.org", Substituters.UNRESOLVED])
	sources.retotal([], 2.0)
	equal([sources.entries["cache.nixos.org"].total, sources.entries[Substituters.UNRESOLVED].total], [0, 0])
	sources.expire(2.0)
	equal(sources.order, ["cache.nixos.org"], "no streak of its own and no longer counted")


func test_a_row_s_worker_job_and_keys_show_in_the_hover_and_leave_with_its_name() -> void:
	var sources := Substituters.new()
	var note := Substituters.note_of("builder-1", "0123456789abcdef", PackedStringArray(["key-1"]))
	equal(note, "worker builder-1 · job 01234567 · signed by key-1")
	equal(Substituters.note_of("", "", PackedStringArray()), "")
	var entry := sources.streak("fleet store", "store", "zlib-1.3", 1.0, note)
	equal(Substituters.kind_text(entry.kind), "a worker's own store")
	var texts := Substituters.tooltip(entry).map(func(line: Dictionary) -> String: return line["text"])
	check(texts.any(func(text: String) -> bool: return "builder-1" in text), "the hover says which worker: %s" % [texts])
	equal(Array(entry.recent), ["zlib-1.3"], "the name itself stays as it was")
	for index in Substituters.RECENT:
		sources.streak("fleet store", "store", "p%d" % index, 2.0)
	equal(entry.notes, {})


func test_every_unresolved_label_shares_one_beacon_that_remembers_the_labels() -> void:
	var sources := Substituters.new()
	var first := sources.streak("unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa", "unresolved", "zlib-1.3", 1.0)
	var second := sources.streak("unresolved lab/-/01a2bc16/bbbbbbbbbbbb", "unresolved", "", 2.0)
	check(first == second, "one beacon for every unresolved row, whatever its label")
	equal(sources.order, [Substituters.UNRESOLVED])
	equal([first.kind, first.count], ["unresolved", 2])
	equal(Array(first.recent), ["unresolved lab/-/01a2bc16/bbbbbbbbbbbb", "zlib-1.3 · unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa"], "the identifying labels, newest first, after the name when there is one")
	equal(Substituters.id_of("unresolved feed/01a2bc17"), Substituters.UNRESOLVED, "a label of the console's own belongs to the beacon too")
	equal(Substituters.id_of("cache.nixos.org", "upstream"), "cache.nixos.org")
	sources.set_total(Substituters.UNRESOLVED, "unresolved", 2, 2.0)
	equal(sources.legend_text(), "substituters: unresolved ×2")
	sources.unstreak("unresolved lab/-/01a2bc16/bbbbbbbbbbbb", "unresolved lab/-/01a2bc16/bbbbbbbbbbbb")
	equal([first.count, Array(first.recent)], [1, ["zlib-1.3 · unresolved lab/node-1/01a2bc15/aaaaaaaaaaaa"]], "an unstreak by label forgets that label")
	check(not sources.legend_text().contains("unknown") and not Substituters.tooltip(first)[0]["text"].contains("unknown"), "never an unknown source")

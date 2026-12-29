# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


static func answer(rows: Array, cursor: int) -> Dictionary:
	return {"events": rows, "cursor": cursor, "polled_at": "2026-01-01T00:00:00Z", "error": ""}


static func row(seq: int, text: String, cls: String, refs: Array = []) -> Dictionary:
	return {"seq": seq, "ts": "12-27 1:05AM", "tag": "watch", "text": text, "class": cls, "refs": refs}


func test_ingest_keeps_the_new_lines_in_order_and_moves_the_cursor() -> void:
	var events := OperatorEvents.new()
	var fresh := events.ingest(answer([row(1, "build 123 retried", "retry", [{"kind": "build", "id": "123"}]), row(2, "node-1 drained", "drain")], 2))
	equal(fresh.size(), 2)
	equal([events.cursor, events.events.size(), events.latest().text], [2, 2, "node-1 drained"])
	equal(fresh[0].line(), "12-27 1:05AM [watch] build 123 retried")
	equal(fresh[0].row(), "1:05AM  watch    build 123 retried", "the feed row: the clock and the bare tag in tight fixed columns, no date")
	equal(fresh[0].clock(), "1:05AM")
	equal(fresh[0].indent(), 17, "wrapped lines hang under the text column")
	var long_tag := OperatorEvents.parse_event(row(7, "x", "ok"))
	long_tag.tag = "slurm-autoscale"
	equal(long_tag.indent(), 7 + 1 + 15 + 1, "a tag wider than its column pushes the text")
	var bare := OperatorEvents.parse_event(row(8, "y", "ok"))
	bare.ts = ""
	equal(bare.row(), "        watch    y", "no timestamp: an empty clock column")
	equal([fresh[0].cls, fresh[0].refs], ["retry", [{"kind": "build", "id": "123"}]])
	fresh = events.ingest(answer([row(2, "node-1 drained", "drain"), row(3, "all ok", "ok")], 3))
	equal([fresh.size(), fresh[0].seq, events.events.size()], [1, 3, 3], "a line seen already is not kept twice")
	equal(events.ingest(answer([], 3)).size(), 0)
	equal(events.by_seq(3).text, "all ok")
	equal(events.by_seq(9), null)
	var odd := OperatorEvents.parse_event({"seq": "4", "class": "nonsense", "refs": [{"id": "x"}, "junk", {"kind": "moon", "id": "n1"}]})
	equal([odd.seq, odd.cls, odd.refs], [4, "info", [{"kind": "moon", "id": "n1"}]], "an unknown class is info, a ref needs a kind")
	var many := OperatorEvents.new()
	var rows := []
	for index in OperatorEvents.KEEP + 20:
		rows.append(row(index + 1, "line %d" % index, "info"))
	many.ingest(answer(rows, rows.size()))
	equal([many.events.size(), many.events[0].seq], [OperatorEvents.KEEP, 21], "the newest KEEP stay")


func test_resolve_maps_a_named_body_to_one_the_view_has() -> void:
	var script: GDScript = load("res://tests/test_celestials.gd")
	var world: World = script.world_with_bodies()
	var moons: FleetMoons = script.moons_with_hosts()
	equal(OperatorEvents.resolve({"kind": "sun", "id": ""}, world, moons), {"kind": "sun", "id": ""})
	equal(OperatorEvents.resolve({"kind": "moon", "id": "arm-0"}, world, moons), {"kind": "moon", "id": "arm-0"})
	equal(OperatorEvents.resolve({"kind": "moon", "id": "arm-9"}, world, moons), {}, "a host the fleet does not have")
	equal(OperatorEvents.resolve({"kind": "moon", "id": "arm-0"}, world, null), {}, "no fleet")
	equal(OperatorEvents.resolve({"kind": "evaluation", "id": "e1"}, world, moons), {"kind": "evaluation", "id": "e1"})
	equal(OperatorEvents.resolve({"kind": "evaluation", "id": "e"}, world, moons), {"kind": "evaluation", "id": "e1"}, "a prefix of one id")
	equal(OperatorEvents.resolve({"kind": "evaluation", "id": "zz"}, world, moons), {})
	equal(OperatorEvents.resolve({"kind": "build", "id": "b1"}, world, moons), {"kind": "build", "id": "e1/b1"}, "a build is found across the evaluations")
	equal(OperatorEvents.resolve({"kind": "build", "id": "b"}, world, moons), {}, "a prefix of several ids is nobody")
	equal(OperatorEvents.resolve({"kind": "build", "id": "e1/b2"}, world, moons), {"kind": "build", "id": "e1/b2"})
	equal(OperatorEvents.resolve({"kind": "worker", "id": "w1"}, world, moons), {"kind": "worker", "id": "w1"})
	equal(OperatorEvents.resolve({"kind": "worker", "id": "Worker One"}, world, moons), {"kind": "worker", "id": "w1"}, "or by its name")
	equal(OperatorEvents.resolve({"kind": "cache", "id": "c1"}, world, moons), {"kind": "cache", "id": "c1"})
	equal(OperatorEvents.resolve({"kind": "beacon", "id": "Cache.Nixos.Org"}, world, moons), {"kind": "beacon", "id": "cache.nixos.org"})
	equal(OperatorEvents.resolve({"kind": "any", "id": "b1"}, world, moons), {"kind": "build", "id": "e1/b1"}, "any: evaluation, build, worker, cache in turn")
	equal(OperatorEvents.resolve({"kind": "any", "id": "w1"}, world, moons), {"kind": "worker", "id": "w1"})
	equal(OperatorEvents.resolve({"kind": "comet", "id": "x"}, world, moons), {})

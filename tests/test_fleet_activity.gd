# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fleet(running: Array, loads: Dictionary = {}) -> Fleet:
	var nodes := []
	for name in loads:
		nodes.append({"name": name, "arch": "x86_64", "state": "mixed", "cpus_alloc": loads[name], "cpus_total": 8})
	var jobs := running.map(func(id: String) -> Dictionary: return {"id": id, "name": id, "node": "n1", "state": "running"})
	return Fleet.parse({"nodes": nodes, "jobs": jobs})


func test_first_poll_starts_nothing_then_diffs_job_ids() -> void:
	var activity := FleetActivity.new()
	equal(activity.observe(fleet(["1", "2"]), 100.0), {"started": 0, "finished": 0})
	equal(activity.observe(fleet(["2", "3", "4"]), 105.0), {"started": 2, "finished": 1})
	equal([activity.started_per_minute(110.0), activity.finished_per_minute(110.0)], [2, 1])
	equal([activity.started_per_minute(170.0), activity.finished_per_minute(170.0)], [0, 0])
	equal(Array(activity.trail), [2, 3])


func test_host_pulse_follows_load_changes() -> void:
	var activity := FleetActivity.new()
	activity.observe(fleet([], {"n1": 4, "n2": 0}), 100.0)
	near(activity.host_pulse("n1", 101.0), 0.0)
	activity.observe(fleet([], {"n1": 8, "n2": 0}), 105.0)
	near(activity.host_pulse("n1", 105.0), 1.0)
	near(activity.host_pulse("n1", 110.0), 0.5)
	near(activity.host_pulse("n1", 120.0), 0.0)
	near(activity.host_pulse("n2", 105.0), 0.0)
	near(activity.host_pulse("unknown", 105.0), 0.0)


func test_trail_is_bounded() -> void:
	var activity := FleetActivity.new()
	for poll in FleetActivity.TRAIL + 5:
		activity.observe(fleet([]), float(poll))
	equal(activity.trail.size(), FleetActivity.TRAIL)

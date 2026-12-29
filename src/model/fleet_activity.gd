# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetActivity
extends RefCounted
## Motion between fleet polls: jobs that started and finished in the last minute, hosts whose load
## changed, and a trail of running counts for a sparkline.

const WINDOW := 60.0
const TRAIL := 40
const PULSE := 10.0

var running_ids := {}
var started: Array[float] = []
var finished: Array[float] = []
var changed_at := {}
var trail: PackedInt32Array = []
var polls := 0
var _loads := {}


## Records a poll; answers how many jobs started and finished since the previous one.
func observe(fleet: Fleet, now: float) -> Dictionary:
	var ids := {}
	for job in fleet.running_jobs():
		ids[job.id] = true
	var began := 0
	var ended := 0
	if polls > 0:
		for id in ids:
			if not running_ids.has(id):
				started.append(now)
				began += 1
		for id in running_ids:
			if not ids.has(id):
				finished.append(now)
				ended += 1
	running_ids = ids
	for host in fleet.hosts:
		var load := [host.cpus_alloc, fleet.jobs_on(host).size()]
		if _loads.has(host.name) and _loads[host.name] != load:
			changed_at[host.name] = now
		_loads[host.name] = load
	trail.append(ids.size())
	if trail.size() > TRAIL:
		trail = trail.slice(trail.size() - TRAIL)
	polls += 1
	_prune(now)
	return {"started": began, "finished": ended}


func started_per_minute(now: float) -> int:
	_prune(now)
	return started.size()


func finished_per_minute(now: float) -> int:
	_prune(now)
	return finished.size()


## 1.0 right after a host's load changed, fading to 0.0 over PULSE seconds.
func host_pulse(name: String, now: float) -> float:
	if not changed_at.has(name):
		return 0.0
	return clampf(1.0 - (now - changed_at[name]) / PULSE, 0.0, 1.0)


func _prune(now: float) -> void:
	started = started.filter(func(at: float) -> bool: return now - at <= WINDOW)
	finished = finished.filter(func(at: float) -> bool: return now - at <= WINDOW)

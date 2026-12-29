# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CostLedger
extends RefCounted
## Who the machines' money went to, kept while the console runs. Every step, each fleet host
## with a priced machine spends its machine's price for the step: on the jobs running on it in
## equal shares (a host running three jobs gives each a third), and a job's share on the
## evaluations it builds for in equal shares (the build each names gets it too); a job that names
## no evaluation keeps its share to itself, a host with no job spends on `idle`. A job first seen
## already running is charged for the time it ran before (its elapsed time at the host's price,
## shared as the host is shared now). A machine with several hosts splits its price among them.
## The sums are estimates on the feed's prices, and only as old as the console's run plus that
## catch-up. Pure.

## Evaluation id, build id and job id -> money so far.
var evaluations := {}
var builds := {}
var jobs := {}
## Money the hosts spent with no job on them.
var idle := 0.0
## Evaluation id -> its share of the burn in the last step, per hour.
var rates := {}
var _seen := {}


## A step of `seconds`: the hosts' spend for it, shared out.
func step(cost: Cost, fleet: Fleet, seconds: float) -> void:
	rates = {}
	if cost == null or fleet == null or not cost.any() or seconds <= 0.0:
		return
	for host in fleet.hosts:
		var machine := cost.machine_of(host.name)
		if machine == null or not cost.priced(machine):
			continue
		var rate := cost.rate_of(machine) / maxi(machine.hosts.size(), 1)
		var running := fleet.jobs_on(host)
		if running.is_empty():
			idle += rate * seconds / Cost.HOUR
			continue
		for job in running:
			var share := rate / running.size()
			var before := 0.0
			if not _seen.has(job.id):
				_seen[job.id] = true
				before = maxf(job.elapsed_s, 0.0)
			_charge(job, share * (seconds + before) / Cost.HOUR, share)


func _charge(job: Fleet.Job, amount: float, rate: float) -> void:
	jobs[job.id] = jobs.get(job.id, 0.0) + amount
	if job.evaluations.is_empty():
		return
	var part := amount / job.evaluations.size()
	for entry in job.evaluations:
		var id := str(entry.get("id", ""))
		evaluations[id] = evaluations.get(id, 0.0) + part
		rates[id] = rates.get(id, 0.0) + rate / job.evaluations.size()
		var build := str(entry.get("build", ""))
		if build:
			builds[build] = builds.get(build, 0.0) + part


func evaluation(id: String) -> float:
	return evaluations.get(id, 0.0)


func build(id: String) -> float:
	return builds.get(id, 0.0)


func job(id: String) -> float:
	return jobs.get(id, 0.0)


## An evaluation's share of the burn now, per hour.
func rate_of(id: String) -> float:
	return rates.get(id, 0.0)


## Everything the jobs were charged.
func attributed() -> float:
	var total := 0.0
	for id in jobs:
		total += jobs[id]
	return total

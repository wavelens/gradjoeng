# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SlurmQueue
extends RefCounted
## The fleet's job queue as the band and the queue inspector show it: how deep it is over time
## (a history of pending and running jobs per partition, sampled from each feed), and its jobs
## as rows: grouped by partition and state, sorted, filtered by partition, state and reason.
## Pure but for the history it keeps.

## The samples kept (one per feed poll that brought news: ten minutes of a five-second feed).
const HISTORY := 120
## The least seconds between two samples (a re-read of the same answer adds none).
const SAMPLE_EVERY := 2.0
const STATES: Array[String] = ["pending", "running"]
const SORTS: Array[String] = ["wait", "cpus", "name"]
const ANY := ""
## A pending job's wait turns from WAITING to STUCK between these ages (seconds).
const WAIT_WARM := 300.0
const WAIT_HOT := 1800.0
const WAITING := Color("ffd27f")
const STUCK := Color("ff6b6b")
## The scheduler's reasons in two or three letters for a chip (the whole word is on the job's card).
const REASONS := {
	"Resources": "RES", "Priority": "PRI", "Dependency": "DEP", "QOSMaxCpuPerUserLimit": "QOS", "ReqNodeNotAvail": "NODE",
	"BeginTime": "TIME", "JobHeldUser": "HELD", "JobHeldAdmin": "HELD", "PartitionDown": "DOWN", "PartitionNodeLimit": "LIM",
	"Nodes_required_for_job_are_DOWN,_DRAINED_or_reserved_for_jobs_in_higher_priority_partitions": "NODE",
}

## A sample: when, and per partition [pending, running].
class Sample:
	var at := 0.0
	var depth := {}


var samples: Array[Sample] = []
## The partitions seen in the history, in the order they are shown.
var partitions: PackedStringArray = []


## The partitions in show order: arm, x86, then the others by name.
static func ordered(names: Array) -> PackedStringArray:
	var result := PackedStringArray()
	for first in ["arm", "x86"]:
		if names.has(first):
			result.append(first)
	var rest := names.filter(func(name: String) -> bool: return name not in ["arm", "x86"])
	rest.sort()
	for name in rest:
		result.append(name)
	return result


## How deep the queue is now: {partition: [pending, running]}.
static func depth_of(jobs: Array) -> Dictionary:
	var depth := {}
	for job in jobs:
		var index: int = STATES.find(job.state)
		if index < 0:
			continue
		if not depth.has(job.partition):
			depth[job.partition] = [0, 0]
		depth[job.partition][index] += 1
	return depth


## A feed's jobs become a sample (at most one per SAMPLE_EVERY seconds); the oldest leave past HISTORY.
func observe(jobs: Array, now: float) -> void:
	if not samples.is_empty() and now - samples[-1].at < SAMPLE_EVERY:
		return
	var sample := Sample.new()
	sample.at = now
	sample.depth = depth_of(jobs)
	samples.append(sample)
	while samples.size() > HISTORY:
		samples.remove_at(0)
	var names := {}
	for kept in samples:
		for partition in kept.depth:
			names[partition] = true
	partitions = ordered(names.keys())


## A partition's history, oldest first: [[pending, running], ...] (zeros where it had no job).
func series(partition: String) -> Array:
	var result := []
	for sample in samples:
		result.append(sample.depth.get(partition, [0, 0]))
	return result


## The most jobs (pending + running) any sample of any partition holds: the charts' common scale.
func peak() -> int:
	var most := 1
	for sample in samples:
		for partition in sample.depth:
			most = maxi(most, sample.depth[partition][0] + sample.depth[partition][1])
	return most


## The longest any pending job of `partition` (ANY for all) has waited, in seconds (0 for none).
static func oldest_wait(jobs: Array, partition: String = ANY) -> float:
	var oldest := 0.0
	for job in jobs:
		if job.state == "pending" and (partition == ANY or job.partition == partition):
			oldest = maxf(oldest, job.wait_s)
	return oldest


## A duration in two or three characters: 45s, 12m, 3h, 2d.
static func age_text(seconds: float) -> String:
	if seconds < 60.0:
		return "%ds" % int(seconds)
	if seconds < 3600.0:
		return "%dm" % int(seconds / 60.0)
	if seconds < 86400.0:
		return "%dh" % int(seconds / 3600.0)
	return "%dd" % int(seconds / 86400.0)


## Memory in a few characters: 512M, 8G, 1.5T.
static func memory_text(megabytes: int) -> String:
	if megabytes <= 0:
		return ""
	if megabytes < 1024:
		return "%dM" % megabytes
	if megabytes < 1024 * 1024:
		return "%dG" % roundi(megabytes / 1024.0)
	return "%.1fT" % (megabytes / 1024.0 / 1024.0)


## A reason's chip: its short form, or its capitals / first letters when it is not a known one.
static func reason_chip(reason: String) -> String:
	if reason.is_empty():
		return ""
	if REASONS.has(reason):
		return REASONS[reason]
	var capitals := ""
	for index in reason.length():
		var letter := reason[index]
		if letter == letter.to_upper() and letter != letter.to_lower():
			capitals += letter
	return capitals.left(4) if capitals.length() >= 2 else reason.left(4).to_upper()


## A pending job's colour by its wait: WAITING, turning STUCK between WAIT_WARM and WAIT_HOT.
static func wait_color(seconds: float) -> Color:
	return WAITING.lerp(STUCK, clampf((seconds - WAIT_WARM) / (WAIT_HOT - WAIT_WARM), 0.0, 1.0))


## How long a job's bar is (0..1): a pending job's wait against the longest wait in sight, a
## running job's run against the longest run.
static func bar_of(job: Variant, longest_wait: float, longest_run: float) -> float:
	if job.state == "pending":
		return clampf(job.wait_s / maxf(longest_wait, 1.0), 0.0, 1.0)
	return clampf(job.elapsed_s / maxf(longest_run, 1.0), 0.0, 1.0)


## The values a filter can take with how many jobs each has: {partition: {name: n}, state: {...},
## reason: {...}}, counted over all jobs (not the filtered ones, so a chip shows what it would give).
static func facets(jobs: Array) -> Dictionary:
	var result := {"partition": {}, "state": {}, "reason": {}}
	for job in jobs:
		if STATES.find(job.state) < 0:
			continue
		result["partition"][job.partition] = result["partition"].get(job.partition, 0) + 1
		result["state"][job.state] = result["state"].get(job.state, 0) + 1
		if job.state == "pending" and job.reason:
			result["reason"][job.reason] = result["reason"].get(job.reason, 0) + 1
	return result


## The next value of a filter after `current`: ANY, then each of `values` in order, then ANY again.
static func cycle(current: String, values: Array) -> String:
	if values.is_empty():
		return ANY
	var index := values.find(current)
	return values[0] if current == ANY or index < 0 else (values[index + 1] if index + 1 < values.size() else ANY)


## The jobs that pass the filter ({partition, state, reason}, ANY passes all), grouped by
## partition (in show order) then state (pending first), sorted inside a group by `sort`:
## `wait` the longest first (a running job by its run), `cpus` the largest first, `name`.
static func rows(jobs: Array, filter: Dictionary = {}, sort: String = "wait") -> Array:
	var kept := jobs.filter(func(job: Variant) -> bool:
		if STATES.find(job.state) < 0:
			return false
		if filter.get("partition", ANY) != ANY and job.partition != filter["partition"]:
			return false
		if filter.get("state", ANY) != ANY and job.state != filter["state"]:
			return false
		return filter.get("reason", ANY) == ANY or job.reason == filter["reason"])
	var names := {}
	for job in kept:
		names[job.partition] = true
	var order := ordered(names.keys())
	kept.sort_custom(func(a: Variant, b: Variant) -> bool:
		if a.partition != b.partition:
			return order.find(a.partition) < order.find(b.partition)
		if a.state != b.state:
			return STATES.find(a.state) < STATES.find(b.state)
		match sort:
			"cpus":
				if a.cpus != b.cpus:
					return a.cpus > b.cpus
			"name":
				if a.name != b.name:
					return a.name.naturalnocasecmp_to(b.name) < 0
			_:
				var left: float = a.wait_s if a.state == "pending" else a.elapsed_s
				var right: float = b.wait_s if b.state == "pending" else b.elapsed_s
				if left != right:
					return left > right
		return a.id.naturalnocasecmp_to(b.id) < 0)
	return kept


## The rows with a heading before each group: [{heading: true, partition, state, count, cpus} or
## {heading: false, job}], in order.
static func listing(sorted_rows: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var heading := {}
	for job in sorted_rows:
		if heading.is_empty() or heading["partition"] != job.partition or heading["state"] != job.state:
			heading = {"heading": true, "partition": job.partition, "state": job.state, "count": 0, "cpus": 0}
			result.append(heading)
		heading["count"] += 1
		heading["cpus"] += job.cpus
		result.append({"heading": false, "job": job})
	return result


## What a job's card says, a label and a value per line (only what the feed carried).
static func card(job: Variant) -> Array[Dictionary]:
	var lines: Array[Dictionary] = [{"label": "job", "value": job.id}, {"label": "state", "value": job.state}]
	if job.state == "pending":
		lines.append({"label": "waiting", "value": age_text(job.wait_s)})
		if job.reason:
			lines.append({"label": "reason", "value": job.reason.replace("_", " ")})
	else:
		lines.append({"label": "running", "value": age_text(job.elapsed_s)})
		if job.wait_s > 0.0:
			lines.append({"label": "waited", "value": age_text(job.wait_s)})
		if job.node:
			lines.append({"label": "node", "value": job.node})
	lines.append({"label": "partition", "value": job.partition})
	if job.cpus > 0:
		lines.append({"label": "cpus", "value": str(job.cpus)})
	if job.mem_mb > 0:
		lines.append({"label": "memory", "value": memory_text(job.mem_mb)})
	if job.priority > 0:
		lines.append({"label": "priority", "value": str(job.priority)})
	if job.submitted:
		lines.append({"label": "submitted", "value": job.submitted.replace("T", " ")})
	if job.user:
		lines.append({"label": "user", "value": job.user})
	return lines

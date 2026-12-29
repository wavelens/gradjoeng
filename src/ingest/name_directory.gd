# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name NameDirectory
extends ApiSource

const REFRESH := 60.0
const LOOKUP_INTERVAL := 2.0
const MAX_LOOKUPS := 3
const PAGE_SIZE := 100
const MAX_LISTED_JOBS := 500
const CACHES_PATH := "api/v1/caches"
const DISPATCHED_JOBS_PATH := "api/v1/board/jobs/dispatched"
const PENDING_JOBS_PATH := "api/v1/board/jobs/pending"

var _world: World
var _hide_private_names: bool
var _lookup_miss_counts := {}
var _active_evaluations := {}
var _running_build_ids := {}
var _dispatched_job_evaluation_ids := {}
var _pending_assignment_cache_ids := {}
var _needed_job_list_paths := []
var _active_requested_at := 0


func _init(base: String, token: String, hide_private_names: bool, world: World) -> void:
	super(base, token)
	_hide_private_names = hide_private_names
	_world = world


func _ready() -> void:
	for schedule in [[REFRESH, _refresh], [LOOKUP_INTERVAL, _fetch_worker_job_lists]]:
		var timer := Timer.new()
		timer.wait_time = schedule[0]
		timer.timeout.connect(schedule[1])
		timer.autostart = true
		add_child(timer)
	_refresh()


static func cache_names(answer: Variant, only_public: bool) -> Dictionary:
	var names := {}
	for cache in rows(answer.get("items") if answer is Dictionary else answer):
		if cache.get("id") is String:
			names[cache["id"]] = "" if only_public and cache.get("public") != true else _first_text(cache, ["display_name", "name"])
	return names


## What the cache list says about each cache beyond its name: its priority, whether it is public
## and its storage limit in GB, by id; only the parts a row carries.
static func cache_facts(answer: Variant) -> Dictionary:
	var facts := {}
	for cache in rows(answer.get("items") if answer is Dictionary else answer):
		if not cache.get("id") is String:
			continue
		var fact := {}
		var priority: Variant = EventParser.optional_number(cache, "priority")
		if priority != null:
			fact["priority"] = int(priority)
		if cache.get("public") is bool:
			fact["public"] = cache["public"]
		var storage: Variant = EventParser.optional_number(cache, "max_storage_gb")
		if storage != null and storage > 0.0:
			fact["storage_gb"] = int(storage)
		if not fact.is_empty():
			facts[cache["id"]] = fact
	return facts


static func worker_names(answer: Variant) -> Dictionary:
	var names := {}
	for worker in rows(answer):
		if worker.get("id") is String and worker.get("name") is String:
			names[worker["id"]] = worker["name"]
	return names


static func job_names_by_id(jobs: Array) -> Dictionary:
	var names := {}
	for job in jobs:
		if job.get("evaluation_id") is String:
			names[job["evaluation_id"]] = _first_text(job, ["task_display_name", "task", "project_display_name", "project_name"])
		var exec_job: Variant = job.get("exec_job")
		if exec_job is Dictionary and exec_job.get("id") is String:
			names[EventParser.exec_key(exec_job["id"])] = _first_text(exec_job, ["entry_point"])
	return names


static func build_dispatches(jobs: Array) -> Array:
	return jobs.filter(func(job: Dictionary): return ["worker_id", "evaluation_id", "build_id"].all(func(field: String): return job.get(field) is String)).map(
		func(job: Dictionary): return Effects.JobDispatched.new(job["worker_id"], job["evaluation_id"], job["build_id"], EventParser.number(job, "score"), int(EventParser.number(job, "kind"))))


static func _first_text(row: Dictionary, fields: Array) -> String:
	for field in fields:
		if EventParser.text(row, field):
			return row[field]
	return ""


func observe(event: Dictionary) -> void:
	for id in find_unnamed_or_unevaluated_ids(event):
		if not _lookup_miss_counts.has(id):
			_lookup_miss_counts[id] = 0
	if event.get("event") == "cache.nar.signed" and event.get("content") is Dictionary:
		_on_package_signed(EventParser.text(event["content"], "dispatched_job"), EventParser.text(event["content"], "cache"))


func _on_package_signed(dispatched_job: String, cache: String) -> void:
	if not dispatched_job or not cache:
		return
	if _dispatched_job_evaluation_ids.has(dispatched_job):
		effects_ready.emit([Effects.PackageUploaded.new(_dispatched_job_evaluation_ids[dispatched_job], cache)])
	else:
		_pending_assignment_cache_ids.get_or_add(dispatched_job, {})[cache] = true


func find_unnamed_or_unevaluated_ids(event: Dictionary) -> Array:
	if not event.get("event") is String or not event.get("content") is Dictionary:
		return []
	var content: Dictionary = event["content"]
	var ids := [EventParser.text(content, "worker_id"), EventParser.text(content, "proxy_worker_id"), EventParser.text(content, "evaluation_id"), EventParser.text(content, "evaluation"), EventParser.text(content, "dispatched_job")]
	if event["event"].begins_with("exec_job."):
		ids.append(EventParser.exec_key(EventParser.text(content, "job")))
	var job := EventParser.text(content, "job_id")
	if job.begins_with("build:"):
		ids.append(job)
	return ids.filter(func(id: String): return id and not _is_resolved(id))


func request_active_evaluations() -> void:
	_active_evaluations = {}
	_running_build_ids = {}
	_needed_job_list_paths = [DISPATCHED_JOBS_PATH, PENDING_JOBS_PATH]
	_active_requested_at = Time.get_ticks_msec()
	_fetch_worker_job_lists()


func apply_job_list_result(path: String, answer: Variant) -> Array:
	var jobs := rows(answer.get("jobs") if answer is Dictionary else null)
	var reads_active := path in _needed_job_list_paths
	var effects := []
	if path == DISPATCHED_JOBS_PATH:
		effects = build_dispatches(jobs).filter(func(dispatch: Effects.JobDispatched): return reads_active or _lookup_miss_counts.has("build:" + dispatch.derivation_build))
		if answer is Dictionary:
			effects.append_array(_read_running_jobs(jobs))
	if reads_active and answer is Dictionary:
		_read_active_evaluations(path, jobs)
		if _needed_job_list_paths.is_empty() and _active_requested_at:
			effects.append(Effects.ActiveEvaluations.new(_active_evaluations, (Time.get_ticks_msec() - _active_requested_at) / 1000.0, _running_build_ids))
	return effects


func _read_running_jobs(jobs: Array) -> Array:
	_dispatched_job_evaluation_ids = {}
	var uploads := []
	for job in jobs:
		if not job.get("id") is String or not job.get("evaluation_id") is String:
			continue
		_dispatched_job_evaluation_ids[job["id"]] = job["evaluation_id"]
		for cache in _pending_assignment_cache_ids.get(job["id"], {}):
			uploads.append(Effects.PackageUploaded.new(job["evaluation_id"], cache))
		_pending_assignment_cache_ids.erase(job["id"])
		_lookup_miss_counts.erase(job["id"])
	return uploads


func _read_active_evaluations(path: String, jobs: Array) -> void:
	_needed_job_list_paths.erase(path)
	if path == DISPATCHED_JOBS_PATH:
		if jobs.size() >= MAX_LISTED_JOBS:
			_active_requested_at = 0
		for dispatch in build_dispatches(jobs):
			_running_build_ids[dispatch.derivation_build] = true
	for job in jobs:
		if job.get("evaluation_id") is String:
			_active_evaluations[job["evaluation_id"]] = true


func _is_resolved(id: String) -> bool:
	return _world.assigned_evaluation.has(id.trim_prefix("build:")) if id.begins_with("build:") else _world.names.has(id) or _dispatched_job_evaluation_ids.has(id)


func _refresh() -> void:
	for id in _lookup_miss_counts.keys():
		if _lookup_miss_counts[id] >= MAX_LOOKUPS:
			_lookup_miss_counts.erase(id)
			_pending_assignment_cache_ids.erase(id)
	_fetch_caches(1)


func _fetch_caches(page: int) -> void:
	_fetch("%s?per_page=%d&page=%d" % [CACHES_PATH, PAGE_SIZE, page], _headers, func(answer: Variant) -> void:
		var caches := cache_names(answer, _hide_private_names)
		effects_ready.emit([Effects.CachesListed.new(caches, cache_facts(answer))])
		if not caches.is_empty() and answer is Dictionary and page * PAGE_SIZE < EventParser.number(answer, "total"):
			_fetch_caches(page + 1))


func _fetch_worker_job_lists() -> void:
	var missing := []
	for id in _lookup_miss_counts.keys():
		if _is_resolved(id):
			_lookup_miss_counts.erase(id)
		elif _lookup_miss_counts[id] < MAX_LOOKUPS:
			missing.append(id)
	if missing.is_empty() and _needed_job_list_paths.is_empty():
		return
	if _failures.keys().all(func(key: Array): return key[0].begins_with(CACHES_PATH)):
		for id in missing:
			_lookup_miss_counts[id] += 1
	for path in [DISPATCHED_JOBS_PATH, PENDING_JOBS_PATH]:
		_fetch(path, _headers, func(answer: Variant) -> void:
			effects_ready.emit(apply_job_list_result(path, answer))
			if not _hide_private_names:
				_publish_job_names(answer))
		if _hide_private_names:
			_fetch(path, PackedStringArray(), _publish_job_names)
	_fetch(MetricsPoll.WORKERS_PATH, PackedStringArray() if _hide_private_names else _headers, func(answer: Variant) -> void: _publish(worker_names(answer)))


func _publish_job_names(answer: Variant) -> void:
	_publish(job_names_by_id(rows(answer.get("jobs") if answer is Dictionary else null)))


func _publish(names: Dictionary) -> void:
	var wanted := {}
	for id in names:
		if _lookup_miss_counts.has(id):
			wanted[id] = names[id]
	if not wanted.is_empty():
		effects_ready.emit([Effects.Names.new(wanted)])

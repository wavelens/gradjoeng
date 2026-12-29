# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const DISPATCHED := NameDirectory.DISPATCHED_JOBS_PATH
const PENDING := NameDirectory.PENDING_JOBS_PATH
const BUILD_JOB := {"kind": 1.0, "worker_id": "w1", "score": 3.0, "build_id": "d1", "evaluation_id": "e1", "exec_job": null, "project_name": "p", "project_display_name": "Project", "task": "main", "task_display_name": "Main"}
const EVALUATION_JOB := {"kind": 0.0, "worker_id": "w2", "score": 1.0, "build_id": null, "evaluation_id": "e2", "exec_job": null, "task": "nightly", "task_display_name": ""}
const EXEC_JOB := {"kind": 2.0, "worker_id": "w1", "score": 1.0, "build_id": null, "evaluation_id": "e3", "exec_job": {"id": "j1", "entry_point": "train"}, "project_name": "p", "project_display_name": "", "task": null}


func directory(world: World = World.new()) -> NameDirectory:
	return NameDirectory.new("https://gradient.example", "t", false, world)


func test_cache_names_from_cache_list() -> void:
	var answer := {"items": [{"id": "c1", "name": "main", "display_name": "Main Cache", "public": true}, {"id": "c2", "name": "x", "display_name": "", "public": false}], "total": 2.0}
	equal(NameDirectory.cache_names(answer, false), {"c1": "Main Cache", "c2": "x"})
	equal(NameDirectory.cache_names(answer, true), {"c1": "Main Cache", "c2": ""})
	equal(NameDirectory.cache_names(null, false), {})


func test_cache_facts_from_cache_list() -> void:
	var answer := {"items": [{"id": "c1", "name": "main", "public": true, "priority": 40.0, "max_storage_gb": 500.0}, {"id": "c2", "name": "x", "public": false, "max_storage_gb": 0.0}, {"id": "c3", "name": "y"}, {"name": "z", "priority": 1.0}], "total": 4.0}
	equal(NameDirectory.cache_facts(answer), {"c1": {"priority": 40, "public": true, "storage_gb": 500}, "c2": {"public": false}})
	equal(NameDirectory.cache_facts(null), {})
	var world := World.new()
	world.apply(Effects.CachesListed.new(NameDirectory.cache_names(answer, false), NameDirectory.cache_facts(answer)))
	equal([world.caches["c1"].priority, world.caches["c1"].public, world.caches["c1"].storage_gb], [40, true, 500])
	equal([world.caches["c2"].priority, world.caches["c2"].public, world.caches["c2"].storage_gb], [null, false, 0])
	equal([world.caches["c3"].priority, world.caches["c3"].public], [null, null])


func test_worker_names_from_board_workers() -> void:
	equal(NameDirectory.worker_names([{"id": "w1", "name": "builder-01"}, {"id": "w2"}, {"id": null, "name": "x"}]), {"w1": "builder-01"})
	equal(NameDirectory.worker_names("garbage"), {})


func test_job_names_prefer_the_task_over_the_project() -> void:
	equal(NameDirectory.job_names_by_id([BUILD_JOB, EVALUATION_JOB, EXEC_JOB]), {"e1": "Main", "e2": "nightly", "e3": "p", "exec:j1": "train"})


func test_only_build_jobs_become_dispatches() -> void:
	var dispatches := NameDirectory.build_dispatches([BUILD_JOB, EVALUATION_JOB, EXEC_JOB])
	equal(dispatches.size(), 1)
	equal([dispatches[0].worker_id, dispatches[0].evaluation_id, dispatches[0].derivation_build, dispatches[0].kind], ["w1", "e1", "d1", 1])


func test_events_with_unknown_ids_need_a_lookup() -> void:
	var world := World.new()
	var names := directory(world)
	equal(names.find_unnamed_or_unevaluated_ids({"event": "worker.job_dispatched", "content": {"worker_id": "w1", "evaluation_id": "e1"}}), ["w1", "e1"])
	equal(names.find_unnamed_or_unevaluated_ids({"event": "proto.client.job_update", "content": {"job_id": "build:d1"}}), ["build:d1"])
	equal(names.find_unnamed_or_unevaluated_ids({"event": "exec_job.started", "content": {"job": "j1", "evaluation": "e1"}}), ["e1", "exec:j1"])
	equal(names.find_unnamed_or_unevaluated_ids({"event": "stream.lagged", "content": null}), [])
	world.apply(Effects.Names.new({"w1": "builder-01", "e1": "Main"}))
	equal(names.find_unnamed_or_unevaluated_ids({"event": "worker.job_dispatched", "content": {"worker_id": "w1", "evaluation_id": "e1"}}), [])
	names.free()


func test_dispatches_are_read_only_for_builds_seen_in_events() -> void:
	var names := directory()
	equal(names.apply_job_list_result(DISPATCHED, {"jobs": [BUILD_JOB]}), [])
	names.observe({"event": "proto.client.job_update", "content": {"job_id": "build:d1"}})
	equal(names.apply_job_list_result(DISPATCHED, {"jobs": [BUILD_JOB]}).size(), 1)
	names.free()


func signed(cache: String, dispatched_job: Variant) -> Dictionary:
	return {"event": "cache.nar.signed", "content": {"cache": cache, "hash": "abc", "dispatched_job": dispatched_job}}


func test_a_signed_package_is_an_upload_of_the_evaluation_of_its_job() -> void:
	var names := directory()
	var emitted := []
	names.effects_ready.connect(func(effects: Array): emitted.append_array(effects))
	names.observe(signed("c1", "a1"))
	names.observe(signed("c3", null))
	check(names._lookup_miss_counts.has("a1") and emitted.is_empty(), "waits for the job list")
	var uploads := names.apply_job_list_result(DISPATCHED, {"jobs": [{"id": "a1", "evaluation_id": "e1"}, {"id": "a2", "evaluation_id": "e2"}]})
	equal(uploads.map(func(upload): return [upload.evaluation_id, upload.cache_id]), [["e1", "c1"]])
	names.observe(signed("c2", "a2"))
	equal(emitted.map(func(upload): return [upload.evaluation_id, upload.cache_id]), [["e2", "c2"]])
	equal(names._lookup_miss_counts, {})
	names.free()


func test_active_evaluations_need_both_job_lists() -> void:
	var names := directory()
	names._needed_job_list_paths = [DISPATCHED, PENDING]
	names._active_requested_at = 1
	check(names.apply_job_list_result(PENDING, {"jobs": [EVALUATION_JOB]}).is_empty(), "one list is missing")
	var effects := names.apply_job_list_result(DISPATCHED, {"jobs": [BUILD_JOB]})
	equal(effects.size(), 2)
	equal(effects[1].evaluation_ids, {"e2": true, "e1": true})
	equal(effects[1].running_build_ids, {"d1": true})
	names.free()


func test_a_cut_job_list_ends_no_evaluation() -> void:
	var names := directory()
	names._needed_job_list_paths = [DISPATCHED, PENDING]
	names._active_requested_at = 1
	var jobs := []
	jobs.resize(NameDirectory.MAX_LISTED_JOBS)
	jobs.fill(EVALUATION_JOB)
	names.apply_job_list_result(DISPATCHED, {"jobs": jobs})
	check(names.apply_job_list_result(PENDING, {"jobs": []}).is_empty(), "unknown evaluations may be missing in the list")
	names.free()


func test_a_long_pending_list_is_complete() -> void:
	var names := directory()
	names._needed_job_list_paths = [DISPATCHED, PENDING]
	names._active_requested_at = 1
	var jobs := []
	jobs.resize(NameDirectory.MAX_LISTED_JOBS)
	jobs.fill(EVALUATION_JOB)
	names.apply_job_list_result(PENDING, {"jobs": jobs})
	equal(names.apply_job_list_result(DISPATCHED, {"jobs": []}).size(), 1)
	names.free()

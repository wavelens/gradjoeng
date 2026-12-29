# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EventParser

const EVALUATION_PHASES := ["queued", "evaluating", "evaluating", "building", "waiting", "completed", "failed", "aborted", "fetching"]
const BUILD_STATES := ["created", "queued", "building", "completed", "failed", "aborted", "dependency_failed", "substituted", "retrying", "timeout", "skipped"]
const STREAMED_EVENT_PATTERNS := ["proto.*", "evaluation.*", "build.*", "exec_job.*", "vm.state", "worker.connected", "worker.disconnected", "worker.job_dispatched", "graph.*", "cache.*"]
const NAME_FIELDS := ["repository", "task_name", "project_name", "entry_point_name"]
const GOOD := ["completed", "substituted"]
const BAD := ["failed", "dependency_failed", "timeout", "aborted"]


static func parse(event: Dictionary) -> Array:
	var name: Variant = event.get("event")
	if not name is String:
		return []
	var content: Dictionary = event["content"] if event.get("content") is Dictionary else {}
	match name.get_slice(".", 0):
		"proto":
			return _proto(name, content)
		"evaluation":
			return _evaluation(name, content)
		"build":
			return _build(name, content, text(event, "at"))
		"worker":
			return _worker(name, content)
		"graph":
			return [Effects.ServerPulse.new("graph")]
		"cache":
			return _cache(name, content)
		"vm":
			return _vm(content)
		"exec_job":
			return _exec_job(name, content)
	return []


static func copy_without_name_fields(event: Dictionary) -> Dictionary:
	var copy := event.duplicate(true)
	if copy.get("content") is Dictionary:
		for field in NAME_FIELDS:
			copy["content"].erase(field)
	return copy


static func exec_key(job: String) -> String:
	return "exec:%s" % job if job else ""


static func _vm(content: Dictionary) -> Array:
	var worker := text(content, "worker_id")
	var vm := text(content, "vm")
	if not worker or not vm:
		return []
	return [Effects.VmChanged.new(worker, vm, text(content, "state"), exec_key(text(content, "exec_job")))]


static func _exec_job(name: String, content: Dictionary) -> Array:
	var job := text(content, "job")
	if not job:
		return []
	var state := suffix(name)
	state = "running" if state == "started" else state
	var label := text(content, "entry_point_name")
	var effects: Array = [Effects.ExecJobChanged.new(exec_key(job), text(content, "evaluation"), state, label)]
	if state != "phase":
		effects.append(Effects.Headline.new("exec       %s {0}" % state.rpad(10), tone_of(state), exec_key(job), label if label else short(job)))
	return effects


static func tone_of(state: String) -> String:
	return "good" if state in GOOD else "bad" if state in BAD else "info"


static func short(identifier: String) -> String:
	return identifier.substr(0, 8) if identifier else "?"


static func text(content: Dictionary, key: String) -> String:
	var value: Variant = content.get(key)
	return value if value is String else ""


static func number(content: Dictionary, key: String) -> float:
	var value: Variant = content.get(key)
	return float(value) if value is float or value is int else 0.0


static func optional_number(content: Dictionary, key: String) -> Variant:
	var value: Variant = content.get(key)
	return float(value) if value is float or value is int else null


static func lookup(table: Array, code: Variant, fallback: String) -> String:
	var valid: bool = (code is float or code is int) and 0 <= int(code) and int(code) < table.size()
	return table[int(code)] if valid else fallback


static func suffix(name: String) -> String:
	return name.get_slice(".", name.get_slice_count(".") - 1)


static func _proto(name: String, content: Dictionary) -> Array:
	var worker := text(content, "worker_id")
	if not worker:
		return []
	var message := Effects.WorkerMessage.new(worker, text(content, "direction") == "server", suffix(name), int(number(content, "len")), text(content, "job_id"))
	return [message, Effects.CacheQueried.new()] if message.kind == "cache_query" else [message]


static func _evaluation(name: String, content: Dictionary) -> Array:
	var evaluation := text(content, "evaluation_id")
	if not evaluation:
		return []
	var group := text(content, "task")
	if not content.has("status"):
		var progress: Variant = content.get("progress")
		var step := "fetching" if progress is Dictionary and progress.get("kind") == "fetching" else "evaluating"
		return [Effects.EvaluationChanged.new(evaluation, "", "", group, step)]
	var phase := lookup(EVALUATION_PHASES, content["status"], suffix(name))
	return [
		Effects.EvaluationChanged.new(evaluation, phase, _evaluation_display_name(content), group),
		Effects.Headline.new("evaluation %s {0}" % phase.rpad(10), tone_of(phase), evaluation, short(evaluation)),
	]


static func _evaluation_display_name(content: Dictionary) -> String:
	for field in ["task_name", "project_name"]:
		if text(content, field):
			return content[field]
	return Bodies.repository_label(text(content, "repository"))


static func _build(name: String, content: Dictionary, at: String = "") -> Array:
	var build := text(content, "build_id")
	if not build:
		return []
	var state := lookup(BUILD_STATES, content.get("status"), suffix(name))
	var effects: Array = [Effects.BuildChanged.new(build, text(content, "evaluation_id"), state, text(content, "derivation_build"), Timestamps.parse(at) if at else 0.0)]
	if tone_of(state) != "info":
		effects.append(Effects.Headline.new("build      %s {0}" % state.rpad(10), tone_of(state), build, short(build)))
	return effects


static func _worker(name: String, content: Dictionary) -> Array:
	var worker := text(content, "worker_id")
	if not worker:
		return []
	match name:
		"worker.connected", "worker.disconnected":
			var connected := name == "worker.connected"
			var proxy_links := []
			if content.has("manages_workers"):
				proxy_links.append(Effects.WorkerProxyLink.new(worker, content["manages_workers"] == true, text(content, "proxy_worker_id")))
			return proxy_links + [
				Effects.WorkerLink.new(worker, connected),
				Effects.Headline.new("worker     %s {0}" % ("online" if connected else "offline"), "good" if connected else "bad", worker, "worker %s" % short(worker)),
			]
		"worker.job_dispatched":
			return [
				Effects.JobDispatched.new(worker, text(content, "evaluation_id"), text(content, "build_id"), number(content, "score"), int(number(content, "kind")), text(content, "job_key")),
				Effects.Headline.new("dispatch   -> {0}", "info", worker, "worker %s" % short(worker)),
			]
	return []


static func _cache(name: String, content: Dictionary) -> Array:
	var cache := text(content, "cache")
	return [Effects.CacheStored.new(cache) if name == "cache.nar.signed" and cache else Effects.ServerPulse.new("cache")]

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Effects


class WorkerMessage:
	var worker_id: String
	var outbound: bool
	var kind: String
	var size: int
	var job_id: String

	func _init(p_worker_id: String, p_outbound: bool, p_kind: String, p_size: int, p_job_id: String = "") -> void:
		worker_id = p_worker_id
		outbound = p_outbound
		kind = p_kind
		size = p_size
		job_id = p_job_id


class WorkersConnected:
	var cpu_loads: Dictionary
	## What each listed worker offers, by id: {systems: PackedStringArray, assigned: int, slots: int}
	## (only the parts the list carries).
	var offers: Dictionary

	func _init(p_cpu_loads: Dictionary, p_offers: Dictionary = {}) -> void:
		cpu_loads = p_cpu_loads
		offers = p_offers


class WorkerLink:
	var worker_id: String
	var connected: bool

	func _init(p_worker_id: String, p_connected: bool) -> void:
		worker_id = p_worker_id
		connected = p_connected


class WorkerProxyLink:
	var worker_id: String
	var is_proxy_worker: bool
	var proxy_worker_id: String

	func _init(p_worker_id: String, p_is_proxy_worker: bool, p_proxy_worker_id: String) -> void:
		worker_id = p_worker_id
		is_proxy_worker = p_is_proxy_worker
		proxy_worker_id = p_proxy_worker_id


class WorkerNetwork:
	var worker_id: String
	var mbps: Variant

	func _init(p_worker_id: String, p_mbps: Variant) -> void:
		worker_id = p_worker_id
		mbps = p_mbps


class ActiveEvaluations:
	var evaluation_ids: Dictionary
	var age: float
	var running_build_ids: Dictionary

	func _init(p_evaluation_ids: Dictionary, p_age: float, p_running_build_ids: Dictionary) -> void:
		evaluation_ids = p_evaluation_ids
		age = p_age
		running_build_ids = p_running_build_ids


class EvaluationChanged:
	var evaluation_id: String
	var phase: String
	var label: String
	var group: String
	var progress_step: String

	func _init(p_evaluation_id: String, p_phase: String = "", p_label: String = "", p_group: String = "", p_progress_step: String = "") -> void:
		evaluation_id = p_evaluation_id
		phase = p_phase
		label = p_label
		group = p_group
		progress_step = p_progress_step


class BuildChanged:
	var build_id: String
	var evaluation_id: String
	var state: String
	var derivation_build: String
	## When the server says the change happened (unix seconds), 0.0 when it gives no time.
	var at := 0.0

	func _init(p_build_id: String, p_evaluation_id: String, p_state: String, p_derivation_build: String = "", p_at: float = 0.0) -> void:
		build_id = p_build_id
		evaluation_id = p_evaluation_id
		state = p_state
		derivation_build = p_derivation_build
		at = p_at


class VmChanged:
	var worker_id: String
	var vm: String
	var state: String
	var job_id: String

	func _init(p_worker_id: String, p_vm: String, p_state: String, p_job_id: String = "") -> void:
		worker_id = p_worker_id
		vm = p_vm
		state = p_state
		job_id = p_job_id


class ExecJobChanged:
	var job_id: String
	var evaluation_id: String
	var state: String
	var label: String

	func _init(p_job_id: String, p_evaluation_id: String, p_state: String, p_label: String = "") -> void:
		job_id = p_job_id
		evaluation_id = p_evaluation_id
		state = p_state
		label = p_label


class JobDispatched:
	var worker_id: String
	var evaluation_id: String
	var derivation_build: String
	var score: float
	var kind: int
	var job_key: String

	func _init(p_worker_id: String, p_evaluation_id: String, p_derivation_build: String, p_score: float = 0.0, p_kind: int = 0, p_job_key: String = "") -> void:
		worker_id = p_worker_id
		evaluation_id = p_evaluation_id
		derivation_build = p_derivation_build
		score = p_score
		kind = p_kind
		job_key = p_job_key


class ServerPulse:
	var kind: String

	func _init(p_kind: String) -> void:
		kind = p_kind


class CacheStored:
	var cache_id: String

	func _init(p_cache_id: String) -> void:
		cache_id = p_cache_id


class PackageUploaded:
	var evaluation_id: String
	var cache_id: String

	func _init(p_evaluation_id: String, p_cache_id: String) -> void:
		evaluation_id = p_evaluation_id
		cache_id = p_cache_id


class CacheQueried:
	pass


class Headline:
	var text: String
	var tone: String
	var subject: String
	var fallback: String

	func _init(p_text: String, p_tone: String, p_subject: String = "", p_fallback: String = "") -> void:
		text = p_text
		tone = p_tone
		subject = p_subject
		fallback = p_fallback


class Names:
	var names: Dictionary

	func _init(p_names: Dictionary) -> void:
		names = p_names


## What an evaluation builds, from the API's page for it (EvaluationDetails): its task's name and
## display name, the attributes it was asked for (EvaluationNaming.attrs_of), its repository and
## its commit.
class EvaluationDescribed:
	var evaluation_id: String
	var task_name: String
	var task_display: String
	var attrs: PackedStringArray
	var repository: String
	var commit: String

	func _init(p_evaluation_id: String, p_task_name: String = "", p_task_display: String = "", p_attrs: PackedStringArray = PackedStringArray(), p_repository: String = "", p_commit: String = "") -> void:
		evaluation_id = p_evaluation_id
		task_name = p_task_name
		task_display = p_task_display
		attrs = p_attrs
		repository = p_repository
		commit = p_commit


class CachesListed:
	var caches: Dictionary
	## What the list says about each cache beyond its name, by id: {priority: int, public: bool,
	## storage_gb: int} (only the parts the list carries).
	var facts: Dictionary

	func _init(p_caches: Dictionary, p_facts: Dictionary = {}) -> void:
		caches = p_caches
		facts = p_facts

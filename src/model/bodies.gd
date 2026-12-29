# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Bodies

const UNSTABLE_CPU := 90.0
const TERMINAL_PHASES := ["completed", "failed", "aborted"]
const MAX_NAME_LENGTH := 48


static func repository_label(repository: String) -> String:
	return repository.rstrip("/").get_file().trim_suffix(".git")


static func fit_name_to_screen(name: String) -> String:
	var printable := ""
	for character in name.left(MAX_NAME_LENGTH + 1):
		printable += character if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127 else " "
	return printable if printable.length() <= MAX_NAME_LENGTH else printable.left(MAX_NAME_LENGTH - 1) + "…"


class Worker:
	var id: String
	var is_proxy_worker := false
	var proxy_worker_id := ""
	var attach_amount := 1.0
	var target: float
	var angle: float
	var heat := 1.0
	var position := Vector3.ZERO
	var cpu: Variant = null
	var smoothed_cpu := 0.0
	var network: Variant = null
	var connected := true:
		set(value):
			connected = value
			worker_absent_list_count = 0
			offline_seconds = 0.0
			if not value:
				cpu = null
				network = null
	var worker_absent_list_count := 0
	var offline_seconds := 0.0
	var link := 1.0
	var born: float

	var unstable: bool:
		get:
			return cpu != null and cpu >= UNSTABLE_CPU

	func _init(p_id: String, p_angle: float, p_born: float) -> void:
		id = p_id
		angle = p_angle
		born = p_born


class Cache:
	var id: String
	var position := Vector3.ZERO
	var flash := 1.0
	## Paths stored here this session.
	var stored := 0
	var born: float

	func _init(p_id: String, p_born: float) -> void:
		id = p_id
		born = p_born


class Offer:
	var arrived := false
	var answered := false
	var score: Variant = null


class Build:
	var id: String
	var derivation_build: String
	var state := "created"
	var index: int
	var electron: Electron
	var last_assigned_at := 0.0
	var flash := 1.0
	var incoming := false
	var absorbed := false

	var position: Vector3:
		get:
			return electron.position

	var visible: bool:
		get:
			return state != "created" and not incoming and not absorbed

	var finished: bool:
		get:
			return state in EventParser.GOOD or state in EventParser.BAD or state == "skipped"

	func _init(p_id: String, p_index: int, p_electron: Electron) -> void:
		id = p_id
		index = p_index
		electron = p_electron


class Vm:
	var id: String
	var worker_id: String
	var job_id := ""
	var lit := false
	var synthetic := false
	var color := Color.WHITE
	var electron: Electron
	var flash := 1.0
	var link := 1.0
	var alpha := 1.0
	var fading := false
	var linger := -1.0

	var position: Vector3:
		get:
			return electron.position

	func _init(p_id: String, p_worker_id: String, p_electron: Electron) -> void:
		id = p_id
		worker_id = p_worker_id
		electron = p_electron


class Shard:
	var worker_id: String
	var electron: Electron
	var merging := false

	func _init(p_worker_id: String, p_electron: Electron) -> void:
		worker_id = p_worker_id
		electron = p_electron


class Evaluation:
	var id: String
	var phase := "queued"
	var label: String
	var slot: int
	var group: String
	var electron: Electron
	var builds := {}
	var uploads := {}
	var shards := {}
	var ended_shards := {}
	var primary_worker := ""
	var flash := 1.0
	var idle := 0.0
	var alpha := 1.0
	var born: float

	var position: Vector3:
		get:
			return electron.position

	var finished: bool:
		get:
			return phase in TERMINAL_PHASES

	var busy: bool:
		get:
			if electron.host.begins_with("worker:") or not shards.is_empty():
				return true
			for build in builds.values():
				if build.state == "building" or build.electron.host.begins_with("worker:"):
					return true
			return false

	func _init(p_id: String, p_label: String, p_slot: int, p_group: String, p_electron: Electron, p_born: float) -> void:
		id = p_id
		born = p_born
		label = p_label
		slot = p_slot
		group = p_group
		electron = p_electron

	## A building evaluation wears an animated indicator under the body instead of the phase's word.
	func animated() -> bool:
		return phase == "building"

	func visible_builds() -> Array:
		var result := []
		for build in builds.values():
			if build.visible:
				result.append(build)
		return result


class Headline:
	var text: String
	var tone: String
	var born: float
	var subject: String
	var fallback: String

	func _init(p_text: String, p_tone: String, p_born: float, p_subject: String = "", p_fallback: String = "") -> void:
		text = p_text
		tone = p_tone
		born = p_born
		subject = p_subject
		fallback = p_fallback

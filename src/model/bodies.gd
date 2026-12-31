# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Bodies

const UNSTABLE_CPU := 90.0
const TERMINAL_PHASES := ["completed", "failed", "aborted"]
const MAX_NAME_LENGTH := 48
## The most a body's whole name keeps (where a name shows uncut: the detection's pill).
const WHOLE_NAME_LENGTH := 160
## The band above the server where the caches sit: the instance's caches (satellites) on its far
## half, the binary caches substituted from (stacks) on its near half, on the same circle, which
## widens as either half fills so neighbours stay CACHE_BAND_SPACING apart. The band hangs
## CACHE_BAND_HEIGHT above the workers' plane at least; the world lifts it with the system's
## reach (band_height), high enough that it is seen above the workers' ring from the camera's
## tilt and from any side, never over it.
const CACHE_BAND_HEIGHT := 17.0
const CACHE_BAND_CENTER := Vector3(0.0, CACHE_BAND_HEIGHT, 0.0)
const CACHE_BAND_RADIUS := 12.0
## A worker's body at its own size (a machine of InstanceSize.NORMAL vcpus), in world units.
const WORKER_BODY := 1.2
const CACHE_BAND_SPACING := 10.0
## The least radius of the ring the merge queues' gates stand on, in the workers' plane outside
## the workers (the world widens it with the workers' ring), and the room between two gates.
const GATE_RING := 54.0
const GATE_SPACING := 14.0


## The band's circle when its fuller half holds `count` bodies.
static func band_radius(count: int) -> float:
	return maxf(CACHE_BAND_RADIUS, CACHE_BAND_SPACING * (count + 1) / PI)


## The slot of the index-th of `count` bodies on one half of the cache band `height` above the
## plane: evenly spread over the half-circle, the far half (behind the server from the default
## view) or the near one.
static func band_slot(index: int, count: int, far: bool, height: float = CACHE_BAND_HEIGHT) -> Vector3:
	var angle := PI * (index + 1) / (count + 1)
	var side := -1.0 if far else 1.0
	return Vector3(0.0, height, 0.0) + Vector3(cos(angle), 0.0, sin(angle)) * band_radius(count) * side


## The slot of the index-th of `count` gates on their ring of `radius` in the workers' plane:
## from the far point to the right, GATE_SPACING apart (closer once a quarter of the ring is full).
static func ring_slot(index: int, count: int, radius: float = GATE_RING) -> Vector3:
	var step := minf(GATE_SPACING / maxf(radius, 1.0), PI / 2.0 / maxi(count, 1))
	var angle := (index + 0.5) * step
	return Vector3(sin(angle), 0.0, -cos(angle)) * radius


static func repository_label(repository: String) -> String:
	return repository.rstrip("/").get_file().trim_suffix(".git")


static func fit_name_to_screen(name: String) -> String:
	var printable := printable_name(name, MAX_NAME_LENGTH + 1)
	return printable if printable.length() <= MAX_NAME_LENGTH else printable.left(MAX_NAME_LENGTH - 1) + "…"


## The name's first `limit` characters with every control character as a space.
static func printable_name(name: String, limit: int) -> String:
	var printable := ""
	for character in name.left(limit):
		printable += character if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127 else " "
	return printable


class Worker:
	var id: String
	## How large the body is drawn for the machine it runs on (InstanceSize: 1 its kind's own
	## size, and that of a worker the feed names no machine for), eased to `size_goal`.
	var size := 1.0
	var size_goal := 1.0
	var is_proxy_worker := false
	var proxy_worker_id := ""
	var attach_amount := 1.0
	var target: float
	var angle: float
	var heat := 1.0
	var _orbit := Vector3.ZERO
	## Where the worker is: on its ring, or gliding to its row of the tree view.
	var position: Vector3:
		get:
			return TreeLayout.at("worker", id, _orbit)
		set(value):
			_orbit = value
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
	## How much of the body is there (0..1): it grows in when the worker appears and shrinks out
	## before it leaves (Spacing.GROW).
	var presence := 0.0
	## Whether the worker has taken its slot on the ring (a newcomer is seated in its slot on the
	## next frame, once every worker that came with it is known; from then on it eases).
	var seated := false
	var born: float
	## What the worker list says the worker offers: the systems it builds for, the jobs assigned
	## to it and how many it takes at once (-1 while the list has not said).
	var systems: PackedStringArray = []
	var assigned := -1
	var slots := -1

	var unstable: bool:
		get:
			return cpu != null and cpu >= UNSTABLE_CPU

	func _init(p_id: String, p_angle: float, p_born: float) -> void:
		id = p_id
		angle = p_angle
		born = p_born


class Cache:
	var id: String
	var _orbit := Vector3.ZERO
	var position: Vector3:
		get:
			return TreeLayout.at("cache", id, _orbit)
		set(value):
			_orbit = value
	var flash := 1.0
	## Whether the cache has taken its slot of the band (from then on it eases to a new one).
	var placed := false
	## Builds whose dot landed here this session.
	var landed := 0
	var born: float
	## What the cache list says about the cache: its priority and whether it is public (null
	## while the list has not said), its storage limit in GB (0 for none or unknown).
	var priority: Variant = null
	var public: Variant = null
	var storage_gb := 0

	func _init(p_id: String, p_born: float) -> void:
		id = p_id
		born = p_born


class Offer:
	var arrived := false
	var answered := false
	var score: Variant = null


class Build:
	var id: String
	## The evaluation the build belongs to (its tree row's key is "<evaluation>/<build>").
	var evaluation_id := ""
	var derivation_build: String
	var state := "created"
	var index: int
	var electron: Electron
	var last_assigned_at := 0.0
	var flash := 1.0
	var incoming := false
	var absorbed := false
	## Whether the build's output is stored in a binary cache (the fleet feed's `cached` rows name
	## the derivation build; a substituted build counts as stored) and the world time the dot
	## learned it, once the build has fallen into its evaluation: the dot fades out from then over
	## World.CACHED_FADE seconds and leaves. A build active again (a retry) gets its dot back.
	var stored := false
	var stored_at := 0.0
	var alpha := 1.0
	## The id of the binary cache the stored dot flies into ("" while it fades where it is).
	var bound := ""
	## World time the build failed (failed, dependency failed, timed out, aborted), -1 while it has
	## not: the dot fades out in its orbit over World.DEAD_FADE seconds from then and leaves.
	var dead_at := -1.0

	var position: Vector3:
		get:
			return TreeLayout.at("build", "%s/%s" % [evaluation_id, id], electron.position)

	var visible: bool:
		get:
			return state != "created" and not incoming and not absorbed and alpha > 0.0

	var finished: bool:
		get:
			return state in EventParser.GOOD or state in EventParser.BAD or state == "skipped"

	var dying: bool:
		get:
			return dead_at >= 0.0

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
	## Its place among its worker's moons: the order it came in, and its eased turn along their
	## shared orbit (VmMoons spaces them evenly).
	var seq := 0
	var slot := 0
	var offset := 0.0

	var position: Vector3:
		get:
			return TreeLayout.at("vm", id, electron.position)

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
	var build_states := {}
	var state_counts := {}
	var uploads := {}
	var shards := {}
	var ended_shards := {}
	var primary_worker := ""
	var flash := 1.0
	var idle := 0.0
	var alpha := 1.0
	var born: float
	## Its place around the server: the lane it flies in, the order it came in, and its eased turn
	## along the lane (the world spaces a lane's evaluations evenly); around a worker, its shell.
	## A merged pull request's evaluation on its way into the wormhole.
	var entering := false
	var lane := 0
	var lane_slot := 0
	var seq := 0
	var offset := 0.0
	var shell := -1
	## What the API says the evaluation builds (EvaluationDescribed, once `described`): its task's
	## name and display name, the attributes it was asked for (shortened), and its source
	## (repository and commit, EvaluationNaming.source_of). The label is made from them.
	var described := false
	## When the last comet of the graph's fan-out leaves (World._fan_out).
	var fanned := 0.0
	var task_name := ""
	var task_display := ""
	var attrs: PackedStringArray = []
	var source := ""

	var position: Vector3:
		get:
			return TreeLayout.at("evaluation", id, electron.position)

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

	## Exact bookkeeping of every build the events mentioned, dots or not.
	func count(build_id: String, state: String) -> void:
		var previous: String = build_states.get(build_id, "")
		if previous == state:
			return
		if previous:
			state_counts[previous] -= 1
			if state_counts[previous] == 0:
				state_counts.erase(previous)
		state_counts[state] = state_counts.get(state, 0) + 1
		build_states[build_id] = state

	func status_line() -> String:
		return phase

	## The status under the body: the phase, except that a building evaluation shows an animated
	## indicator instead of the word.
	func status_text() -> String:
		return "" if animated() else status_line()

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
	## The column the text starts at (the kind/state or timestamp/tag columns before it): the
	## feed hangs wrapped lines under it.
	## A traffic line stands for `count` messages of `bytes` together, sent or received.
	var count := 1
	var bytes := 0
	var outbound := false
	var indent := 0
	## The bodies the line names, {kind, id} each, for a line from the operator's event stream.
	var refs: Array[Dictionary] = []

	func _init(p_text: String, p_tone: String, p_born: float, p_subject: String = "", p_fallback: String = "") -> void:
		text = p_text
		tone = p_tone
		born = p_born
		subject = p_subject
		fallback = p_fallback

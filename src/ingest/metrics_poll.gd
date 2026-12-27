# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MetricsPoll
extends ApiSource

const WORKERS_PATH := "api/v1/board/workers"
const NETWORK_PATH := "api/v1/board/network"
const SPEED_FIELDS := ["upload_speed_mbps", "download_speed_mbps"]

var _timer := Timer.new()


func _init(base: String, token: String, interval: float) -> void:
	super(base, token)
	_timer.wait_time = interval


func _ready() -> void:
	add_child(_timer)
	_timer.timeout.connect(poll)
	_timer.start()
	poll()


func poll() -> void:
	_fetch(WORKERS_PATH, _headers, func(answer: Variant) -> void: effects_ready.emit(workers_connected(answer)))
	_fetch(NETWORK_PATH, _headers, func(answer: Variant) -> void: effects_ready.emit(worker_networks(answer)))


static func workers_connected(answer: Variant) -> Array:
	if not answer is Array:
		return []
	var cpu_loads := {}
	var effects := []
	for worker in rows(answer):
		if not worker.get("id") is String:
			continue
		cpu_loads[worker["id"]] = EventParser.optional_number(worker, "cpu_usage_pct")
		if worker.has("manages_workers"):
			var via: Variant = worker.get("via")
			effects.append(Effects.WorkerProxyLink.new(worker["id"], worker["manages_workers"] == true, EventParser.text(via, "worker_id") if via is Dictionary else ""))
	effects.append(Effects.WorkersConnected.new(cpu_loads))
	return effects


static func worker_networks(answer: Variant) -> Array:
	var effects := []
	for worker in rows(answer.get("workers") if answer is Dictionary else null):
		if not worker.get("worker_id") is String:
			continue
		var speeds := SPEED_FIELDS.map(func(field: String): return worker.get(field)).filter(func(speed): return speed is float)
		effects.append(Effects.WorkerNetwork.new(worker["worker_id"], null if speeds.is_empty() else speeds.reduce(func(total: float, speed: float): return total + speed, 0.0)))
	return effects

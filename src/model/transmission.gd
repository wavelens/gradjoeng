# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Transmission
extends RefCounted
## Downlink of the observing satellite: clean, except for small interference from traffic, reporting the measured traffic rate.

const INSTRUMENT := "GRDX-1  ·  AIA 304 Å"
const CADENCE := 12.0
const PER_MESSAGE := Vector2(0.01, 0.04)
const INTERFERENCE_CAP := 0.3
const INTERFERENCE_DECAY := 0.02
const DEGRADED := 0.25
const RATE_SMOOTHING := 0.5
const UNITS := ["bps", "kbps", "Mbps", "Gbps", "Tbps"]

## Whether the console is paused (space): the link row says so, since a paused console drops
## what the stream and the polls bring.
var paused := false
var glitch := 0.0
var connected := true
## Seconds the API polls have gone unanswered, 0 while they answer.
var reconnecting := 0.0
## How long the API's answers take now (seconds); from SLOW_FROM the link says LINK SLOW with it.
var round_trip := 0.0
const SLOW_FROM := 2.0
## What the screen shows of the interference (`lens`, the lens shader's glitch): not the level
## itself, which a busy stream holds at its cap for as long as it is busy, but a burst of it: BURST
## seconds long, when the link's state changes (lost, back, slow, no longer slow) or the
## interference is at BURST_FROM or more, and never within BURST_REST seconds of the burst
## before. Its strength is the level's times `screen_fx` (SCREEN_FX by default; 0 is a still
## screen, 1 the strongest).
const BURST := 0.2
const BURST_REST := 10.0
const BURST_FROM := 0.2
const SCREEN_FX := 0.4
var lens := 0.0
var screen_fx := SCREEN_FX
var _clock := 0.0
var _burst := -INF
var _state := [true, false, false]


## Whether the link answers, but late.
func slow() -> bool:
	return connected and reconnecting <= 0.0 and round_trip >= SLOW_FROM


## What an outage of `failing` seconds shows as: nothing while late answers are still arriving
## or within GRACE of the first failure (the link is slow, the readout says LINK SLOW with the
## round trip), the outage's seconds once nothing arrives.
static func outage(failing: float, arriving: bool) -> float:
	return 0.0 if arriving or failing < GRACE else failing


const GRACE := 20.0
var frame := 0
var _frame_clock := 0.0
var _interference := 0.0
var _received := 0
var bits_per_second := 0.0

var link_degraded: bool:
	get:
		return not connected or reconnecting > 0.0 or glitch > DEGRADED


func update(dt: float) -> void:
	_frame_clock += dt * CADENCE
	frame += int(_frame_clock)
	_frame_clock = fmod(_frame_clock, 1.0)
	_interference *= pow(INTERFERENCE_DECAY, dt)
	glitch = _interference
	_clock += dt
	var state := [connected, slow(), reconnecting > 0.0]
	if (state != _state or _interference >= BURST_FROM) and _clock - _burst >= BURST_REST:
		_burst = _clock
	_state = state
	lens = maxf(_interference, BURST_FROM) * screen_fx if _clock - _burst < BURST else 0.0
	if dt > 0.0:
		bits_per_second += (_received * 8.0 / dt - bits_per_second) * (1.0 - exp(-dt / RATE_SMOOTHING))
		_received = 0


func receive(size: int) -> void:
	_received += size
	_interfere()


static func bitrate(bps: float) -> String:
	var unit := 0
	while bps >= 1000.0 and unit < UNITS.size() - 1:
		bps /= 1000.0
		unit += 1
	return "%d %s" % [roundi(bps), UNITS[unit]] if unit == 0 else "%.1f %s" % [bps, UNITS[unit]]


func _interfere() -> void:
	_interference = minf(_interference + randf_range(PER_MESSAGE.x, PER_MESSAGE.y), INTERFERENCE_CAP)
	glitch = _interference


func telemetry(unix_time: float, worker_mbps: Variant) -> String:
	var stamp := Time.get_datetime_string_from_unix_time(int(unix_time), true) + ".%03d UTC" % int(fmod(unix_time, 1.0) * 1000.0)
	var link := ("NO SIGNAL" if not connected else "RECONNECTING %ds" % int(reconnecting) if reconnecting > 0.0 else "LINK SLOW %.1fs" % round_trip if slow() else "LINK UNDER HEAVY USE" if link_degraded else "LINK NOMINAL").lpad(20)
	var utilization := "--" if worker_mbps == null else bitrate(worker_mbps * 1e6)
	return "%s\n%s\nFRAME %07d  ·  EXP 2.90 s\nRX   %s\nUTIL %s\n%s" % [INSTRUMENT, stamp, frame, bitrate(bits_per_second).lpad(10), utilization.lpad(10), link]

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name CardSlide
extends RefCounted
## The title card's change when the console switches star systems: the card that was slides out
## the way the arrow points away from and fades, the new one slides in from the arrow's side,
## both eased over SECONDS. Offsets are shares of the card's width. Pure.

const SECONDS := 0.4

var direction := 1
var elapsed := 0.0
var running := false


func start(p_direction: int) -> void:
	direction = -1 if p_direction < 0 else 1
	elapsed = 0.0
	running = true


## Advances the slide; true while it still runs.
func step(delta: float) -> bool:
	if running:
		elapsed += delta
		if elapsed >= SECONDS:
			running = false
	return running


func progress() -> float:
	return 1.0 if not running else clampf(elapsed / SECONDS, 0.0, 1.0)


static func eased(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Where the old card is: it leaves away from the arrow pressed.
func old_offset(width: float) -> float:
	return -direction * width * eased(progress())


## Where the new card is: it comes in from the arrow's side and lands in place.
func new_offset(width: float) -> float:
	return direction * width * (1.0 - eased(progress()))


func old_alpha() -> float:
	return 1.0 - eased(progress())


func new_alpha() -> float:
	return eased(progress())

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SystemFlight
extends RefCounted
## The flight between star systems: the galaxy slides so the chosen system comes to the origin
## (where the camera, the focus and every hit test work), eased over SECONDS, while the camera
## lifts away at mid-flight and settles again, so the trip reads as a flight over the gap rather
## than a cut. With no seconds the galaxy snaps (the tree view). Pure.

const SECONDS := 1.4
const LIFT := 90.0

var from := Vector3.ZERO
var to := Vector3.ZERO
var seconds := SECONDS
var elapsed := 0.0
var flying := false


func start(p_from: Vector3, p_to: Vector3, p_seconds: float = SECONDS) -> void:
	from = p_from
	to = p_to
	seconds = maxf(p_seconds, 0.0)
	elapsed = 0.0
	flying = seconds > 0.0 and from != to


static func eased(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func progress() -> float:
	return 1.0 if not flying else clampf(elapsed / seconds, 0.0, 1.0)


## Advances the flight and gives the galaxy's place now.
func step(delta: float) -> Vector3:
	if flying:
		elapsed += delta
		if elapsed >= seconds:
			flying = false
	return at()


func at() -> Vector3:
	return from.lerp(to, eased(progress())) if flying else to


## How far the camera is lifted away now: nothing at rest, LIFT at mid-flight.
func lift() -> float:
	return sin(progress() * PI) * LIFT if flying else 0.0

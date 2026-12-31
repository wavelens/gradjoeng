# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Refresh
extends RefCounted
## When a panel that shows standing data is drawn again. A frame of the console costs what is
## drawn in it, and most panels show numbers that change with a poll, not with the frame: such a
## panel is drawn at once when what it shows changed (its `key`: whatever it is drawn from that
## is cheap to compare) and in every frame while something on it moves (`moving`: an ease, a
## blink, a pointer over it), and `every` seconds apart otherwise, for what the key does not
## hold (a count of seconds, a slow chart).

var _key: Variant = null
var _at := -INF
## How often it was due and how often it was asked (for tests and the curious).
var drawn := 0
var asked := 0


## Whether to draw now: `real` is the caller's clock in seconds (it only has to run on).
func due(key: Variant, real: float, every: float, moving: bool = false) -> bool:
	asked += 1
	if not moving and typeof(key) == typeof(_key) and key == _key and real - _at < every:
		return false
	_key = key
	_at = real
	drawn += 1
	return true


## The next call is due whatever its key.
func reset() -> void:
	_key = null
	_at = -INF

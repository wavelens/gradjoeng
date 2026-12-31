# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FramePace
extends RefCounted
## How many frames a second the console draws at most (`--max-fps`). The display's vertical
## sync is the first limit, but it is the window system's to give: where it does not take (some
## compositors, a window that is covered, a display faster than the view needs) the main loop
## would otherwise run as fast as one core lets it. The cap holds whatever the display does.
## A window that is minimized shows nothing, so it is drawn a few times a second only (the feeds
## are still read, the worlds still step).

## Frames a second unless told.
const DEFAULT := 60
## The most a cap can be (0 is no cap: the display's sync alone).
const MOST := 360
## Frames a second of a window that is minimized.
const HIDDEN := 5

## The cap that stands (what the engine was last told), -1 before the first.
static var standing := -1


## The engine's cap for what was asked: `asked` frames a second (0 none), HIDDEN at most while
## the window is minimized.
static func cap(asked: int, minimized: bool = false) -> int:
	var wanted := clampi(asked, 0, MOST)
	if minimized:
		return HIDDEN if wanted == 0 else mini(wanted, HIDDEN)
	return wanted


## Tells the engine, once per change. A console without a screen (the tests, a headless run) is
## left as the engine was started.
static func apply(asked: int, minimized: bool = false) -> void:
	var wanted := cap(asked, minimized)
	if wanted == standing:
		return
	standing = wanted
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = wanted

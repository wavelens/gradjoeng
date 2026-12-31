# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MusicMemory
extends RefCounted
## What the console remembers of the music between runs, in its settings file (Settings.PATH):
## whether it played and how loud, which are options (OptionTable's `music_playing` and
## `music_volume`, in `[options]` with the others), and which track's turn it was, in
## `[music]`. The button and the keys write them here when they change them; the rest of the
## file stays as it is.

const SECTION := "music"
const OPTIONS := "options"
const PLAYING := "music_playing"
const VOLUME := "music_volume"


## {playing, volume, track} as saved in `path`; the values given where nothing was saved (or
## what was saved is no number).
static func recall(playing: bool, volume: float, path: String = Settings.PATH) -> Dictionary:
	var state := {"playing": playing, "volume": volume, "track": 0}
	var config := ConfigFile.new()
	if path.is_empty() or config.load(path) != OK:
		return state
	var saved_playing: Variant = config.get_value(OPTIONS, PLAYING, playing)
	var saved_volume: Variant = config.get_value(OPTIONS, VOLUME, volume)
	var saved_track: Variant = config.get_value(SECTION, "track", 0)
	if saved_playing is bool:
		state["playing"] = saved_playing
	if (saved_volume is float or saved_volume is int) and is_finite(saved_volume):
		state["volume"] = float(saved_volume)
	if saved_track is int and saved_track >= 0:
		state["track"] = saved_track
	return state


## Remembers the three; false when the file could not be written (or there is none to write).
static func keep(playing: bool, volume: float, track: int, path: String = Settings.PATH) -> bool:
	if path.is_empty():
		return false
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(OPTIONS, PLAYING, playing)
	config.set_value(OPTIONS, VOLUME, volume)
	config.set_value(SECTION, "track", track)
	return config.save(path) == OK

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Music
extends Node
## Music behind the console: the audio files of a directory of the operator's own
## (`--music-dir`, or the directory ENV_DIR names), played one after the other in the order of
## their names and round again (Playlist). The console brings no music: without a directory, or
## with none in it that can be read, nothing plays and the button is not shown. Naming the
## directory is the asking, so the first run plays, at VOLUME; after that the console starts as
## it was left (playing or not, how loud, which track: MusicMemory). The button (MusicButton),
## `z` and `n` work it, and what they change is remembered at once; set_music_dir, set_volume
## and set_playing put an option's change on the running console and remember nothing (the
## settings do).

signal changed

const ENV_DIR := "GRADJOENG_MUSIC_DIR"
## Decibels: where the first run plays, the two ends, and one notch of the wheel. At QUIETEST
## the music is muted.
const VOLUME := -18.0
const QUIETEST := -40.0
const LOUDEST := 0.0
const STEP := 2.0
const SILENT := -80.0
## A change is written to the settings file this long after the last one (a turn of the wheel
## is one write), and when the console closes.
const SAVE_AFTER := 1.0

## The directory as it was named (`--music-dir`; "" leaves it to the environment).
var directory := ""
var playlist := Playlist.new()
var player := AudioStreamPlayer.new()
var button := MusicButton.new()
var playing := true
var volume_db := VOLUME
## The settings file the state is remembered in; "" remembers nothing.
var memory_path := ""
var _unsaved := -1.0


func _init() -> void:
	name = "Music"
	player.name = "MusicPlayer"
	player.finished.connect(func() -> void: _start(playlist.index + 1))
	add_child(player)
	button.visible = false
	button.toggled.connect(toggle)
	button.skipped.connect(next)
	button.turned.connect(turn)


## At the start: the state as it was left (in `path`), and the directory's files.
func open(p_directory: String, path: String = Settings.PATH) -> void:
	memory_path = path
	var memory := MusicMemory.recall(playing, volume_db, path)
	playing = memory["playing"]
	_apply_volume(memory["volume"])
	set_music_dir(p_directory, memory["track"])
	_unsaved = -1.0


## The directory the music is in: `given`, else the one the environment names; "" for none.
static func directory_of(given: String) -> String:
	var directory := given if not given.is_empty() else OS.get_environment(ENV_DIR)
	return Cli.resolve_file_path(directory) if not directory.is_empty() else ""


## Plays the files of `directory` from now on (from the track at `track`, the first by
## default); with "" and nothing in the environment, or no file there that can be read, the
## music ends and the button goes.
func set_music_dir(p_directory: String, track: int = 0) -> void:
	directory = p_directory
	player.stop()
	player.stream = null
	playlist.open(directory_of(directory))
	_start(track)
	button.cover = Playlist.cover(playlist.directory) if available() else null


## How loud, in decibels from QUIETEST (muted) to LOUDEST.
func set_volume(db: float) -> void:
	_apply_volume(db)


## Plays, or holds the track where it is.
func set_playing(on: bool) -> void:
	if playing == on:
		return
	playing = on
	player.stream_paused = not playing
	_show()


## The button's click and `z`: plays or holds, and remembers which.
func toggle() -> void:
	set_playing(not playing)
	_touch()


## The wheel over the button: `notches` steps louder (or, below 0, quieter), remembered.
func turn(notches: int) -> void:
	var before := volume_db
	set_volume(volume_db + notches * STEP)
	if volume_db != before:
		_touch()


## The button's mark and `n`: the next track now (the first after the last), playing or held
## as the music was.
func next() -> void:
	if available():
		_start(playlist.index + 1)
		_touch()


## Whether there is music to play: a track is loaded.
func available() -> bool:
	return player.stream != null


func muted() -> bool:
	return volume_db <= QUIETEST


## How loud as a share of the range, 0 (muted) to 1.
func level() -> float:
	return inverse_lerp(QUIETEST, LOUDEST, volume_db)


## One short line of the state, for the console's flash.
func describe() -> String:
	if not available():
		return "no music (--music-dir names a directory of .ogg or .mp3 files)"
	var state := "muted" if muted() else "%d dB" % roundi(volume_db)
	return "music %s · track %d of %d · %s" % ["playing" if playing else "held", playlist.index + 1, playlist.size(), state]


func _apply_volume(db: float) -> void:
	volume_db = clampf(db if is_finite(db) else VOLUME, QUIETEST, LOUDEST)
	player.volume_db = SILENT if muted() else volume_db
	_show()


## Loads the track at `from` (or the next that can be read) and plays it, held when the music is.
func _start(from: int) -> void:
	var stream := playlist.take(playlist.place(from)) if playlist.size() > 0 else null
	player.stop()
	player.stream = stream
	if stream != null and is_inside_tree():
		player.play()
		player.stream_paused = not playing
	_show()


func _ready() -> void:
	if player.stream != null and not player.playing:
		player.play()
		player.stream_paused = not playing


func _show() -> void:
	button.visible = available()
	button.show_state(playing, muted(), level(), playlist.index, playlist.size())
	Header.music = available()
	changed.emit()


func _touch() -> void:
	_unsaved = Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> void:
	if _unsaved >= 0.0 and Time.get_ticks_msec() / 1000.0 - _unsaved >= SAVE_AFTER:
		save()


## Writes the state to the settings file now, when it changed since the last write.
func save() -> void:
	if _unsaved < 0.0:
		return
	_unsaved = -1.0
	MusicMemory.keep(playing, volume_db, playlist.index, memory_path)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save()

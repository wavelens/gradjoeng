# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The music's tests play two test tones of a quarter of a second each (tests/data/beep.ogg and
## beep.mp3: sine waves made with ffmpeg, nothing else is in them), copied under other names
## into a directory in the user data directory.

const ROOT := "user://test-music"
const MEMORY := "user://test-music.cfg"
const OGG := "res://tests/data/beep.ogg"
const MP3 := "res://tests/data/beep.mp3"


## A directory under ROOT with `files` in it: {name: what}, where what is OGG, MP3 or the
## file's own text.
func _directory(name: String, files: Dictionary) -> String:
	var directory := ProjectSettings.globalize_path(ROOT.path_join(name))
	_clear(directory)
	DirAccess.make_dir_recursive_absolute(directory)
	for file in files:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(files[file]) if files[file] in [OGG, MP3] else String(files[file]).to_utf8_buffer()
		var out := FileAccess.open(directory.path_join(file), FileAccess.WRITE)
		out.store_buffer(bytes)
		out.close()
	return directory


func _clear(directory: String) -> void:
	if not DirAccess.dir_exists_absolute(directory):
		return
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	for inner in DirAccess.get_directories_at(directory):
		_clear(directory.path_join(inner))
	DirAccess.remove_absolute(directory)


func _music(directory: String, memory: String = "") -> Music:
	var music := Music.new()
	Engine.get_main_loop().root.add_child(music)
	Engine.get_main_loop().root.add_child(music.button)
	music.open(directory, memory)
	return music


## The music is gone at once, as when the console closes (what it had to remember is written).
func _drop(music: Music) -> void:
	for node: Node in [music.button, music]:
		node.get_parent().remove_child(node)
		node.free()


func _press(button: MusicButton, index: MouseButton, x: float) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	event.position = Vector2(x, 10.0)
	button._gui_input(event)


func test_the_tracks_play_in_the_order_of_their_names() -> void:
	var directory := _directory("order", {"10 last.ogg": OGG, "2 second.mp3": MP3, "1 First.OGG": OGG, "notes.txt": "not music", "cover.png": "nor this", ".hidden.ogg": OGG})
	DirAccess.make_dir_recursive_absolute(directory.path_join("inner"))
	FileAccess.open(directory.path_join("inner/0 deeper.ogg"), FileAccess.WRITE).store_buffer(FileAccess.get_file_as_bytes(OGG))
	equal(Playlist.names(directory), PackedStringArray(["1 First.OGG", "2 second.mp3", "10 last.ogg"]), "by name, digits by their number; only audio files, only the directory itself")
	var playlist := Playlist.new()
	playlist.open(directory)
	var streams := [playlist.take(0), playlist.take(1), playlist.take(2)]
	check(streams[0] is AudioStreamOggVorbis and streams[1] is AudioStreamMP3 and streams[2] is AudioStreamOggVorbis, "each read as what it is, from where it lies")
	check(streams[0].get_length() > 0.2 and streams[1].get_length() > 0.2, "with their sound")
	equal([streams[0].resource_path, playlist.path(0)], ["", directory.path_join("1 First.OGG")], "not a resource of the project: the file in the directory")
	_clear(directory)


func test_a_missing_or_empty_directory_is_no_music() -> void:
	var empty := _directory("empty", {"readme.txt": "nothing to play"})
	equal([Playlist.names(empty), Playlist.names(empty.path_join("gone")), Playlist.names("")], [PackedStringArray(), PackedStringArray(), PackedStringArray()])
	var playlist := Playlist.new()
	playlist.open(empty)
	check(playlist.take(0) == null and playlist.size() == 0 and playlist.place(3, 1) == 0, "nothing to take")
	for directory in [empty, empty.path_join("gone")]:
		var music := _music(directory)
		check(not music.available() and not music.button.visible and not music.player.playing, "no music and no button: %s" % directory)
		music.toggle()
		music.next()
		music.set_volume(-6.0)
		check(not music.available() and not music.button.visible and music.describe().begins_with("no music"), "the keys find nothing to work")
		_drop(music)
	_clear(empty)


func test_a_file_that_cannot_be_read_is_left_out_and_the_list_goes_round() -> void:
	var directory := _directory("skip", {"1.ogg": OGG, "2 text.ogg": "this is no sound", "3 empty.mp3": "", "4 text.mp3": "nor is this", "5.mp3": MP3})
	var playlist := Playlist.new()
	playlist.open(directory)
	equal(playlist.size(), 5)
	check(playlist.take(0) is AudioStreamOggVorbis and playlist.index == 0, "the first")
	check(playlist.take(1) is AudioStreamMP3 and playlist.index == 4, "the next that can be read")
	equal([playlist.unreadable.keys(), playlist.playable()], [[1, 2, 3], 2], "the three between are left out")
	check(playlist.take(playlist.index + 1) is AudioStreamOggVorbis and playlist.index == 0, "after the last, the first")
	check(playlist.take(2) is AudioStreamMP3 and playlist.index == 4, "one left out is not tried again")
	equal([playlist.place(4, 1), playlist.place(0, -1), playlist.place(7)], [0, 4, 2], "round the end and the start")
	var broken := _directory("broken", {"a.ogg": "no", "b.mp3": "no"})
	playlist.open(broken)
	check(playlist.take(0) == null and playlist.playable() == 0, "nothing readable: nothing to play")
	var music := _music(broken)
	check(not music.available() and not music.button.visible, "and no button")
	_drop(music)
	check(Playlist.is_mp3(PackedByteArray([0x49, 0x44, 0x33, 4])) and Playlist.is_mp3(PackedByteArray([0xFF, 0xFB, 0x90])) and not Playlist.is_mp3(PackedByteArray([0x4F, 0x67, 0x67])) and not Playlist.is_mp3(PackedByteArray()))
	_clear(directory)
	_clear(broken)


func test_the_music_plays_through_the_list_and_round_again() -> void:
	var directory := _directory("play", {"1.ogg": OGG, "2.mp3": MP3})
	var music := _music(directory)
	check(music.available() and music.button.visible and music.playing and music.player.playing, "naming the directory is the asking: it plays")
	equal([music.volume_db, music.player.volume_db, music.playlist.index], [Music.VOLUME, Music.VOLUME, 0], "at the first run's volume, from the first track")
	var tree: SceneTree = Engine.get_main_loop()
	var seen := [0]
	var moved := false
	var until := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < until and seen.size() < 3:
		await tree.process_frame
		moved = moved or music.player.get_playback_position() > 0.0
		if music.playlist.index != seen[-1]:
			seen.append(music.playlist.index)
	equal(seen, [0, 1, 0], "the first, the second, the first again")
	check(moved, "the playing place moves on")
	_drop(music)
	_clear(directory)


func test_the_music_is_held_skipped_and_turned() -> void:
	var directory := _directory("work", {"1.ogg": OGG, "2.ogg": OGG, "3.mp3": MP3})
	var music := _music(directory)
	music.set_playing(false)
	check(not music.playing and music.player.stream_paused and not music.button.playing, "held where it is")
	var tree: SceneTree = Engine.get_main_loop()
	var at := music.player.get_playback_position()
	for frame in 20:
		await tree.process_frame
	equal([music.playlist.index, music.player.get_playback_position()], [0, at], "held: neither the place nor the track moves")
	music.next()
	check(music.playlist.index == 1 and music.player.stream_paused and not music.playing, "the next track, still held")
	music.next()
	music.next()
	equal(music.playlist.index, 0, "after the last, the first")
	music.set_playing(true)
	check(music.player.playing and not music.player.stream_paused and music.button.playing, "played again")
	music.set_volume(-6.0)
	equal([music.volume_db, music.player.volume_db, music.button.level], [-6.0, -6.0, music.level()])
	music.set_volume(12.0)
	equal([music.volume_db, music.level()], [Music.LOUDEST, 1.0], "no louder than the loud end")
	music.set_volume(-200.0)
	check(music.volume_db == Music.QUIETEST and music.muted() and music.player.volume_db == Music.SILENT and music.button.muted and music.level() == 0.0, "the quiet end is muted")
	music.set_volume(NAN)
	equal(music.volume_db, Music.VOLUME, "no number: the first run's volume")
	check(music.describe().contains("track 1 of 3") and music.describe().contains("-18 dB"), music.describe())
	music.set_music_dir("")
	check(not music.available() and not music.button.visible and not music.player.playing, "no directory: the music ends and the button goes")
	music.set_music_dir(directory, 2)
	check(music.available() and music.button.visible and music.playlist.index == 2 and music.player.stream is AudioStreamMP3, "a directory again, from the track asked for")
	_drop(music)
	_clear(directory)


func test_the_button_works_the_music_from_its_own_rectangle() -> void:
	var directory := _directory("button", {"1.ogg": OGG, "2.ogg": OGG})
	var music := _music(directory)
	var button := music.button
	equal([button.size, button.mouse_filter, button.get_global_rect().size], [MusicButton.SIZE, Control.MOUSE_FILTER_STOP, MusicButton.SIZE], "the pointer is taken on the button's own small rectangle")
	_press(button, MOUSE_BUTTON_LEFT, 8.0)
	check(not music.playing, "a click on the note holds the music")
	_press(button, MOUSE_BUTTON_LEFT, 20.0)
	check(music.playing, "a click on the bars plays it")
	_press(button, MOUSE_BUTTON_LEFT, MusicButton.SPLIT + 4.0)
	equal([music.playlist.index, music.playing], [1, true], "a click on the mark: the next track")
	_press(button, MOUSE_BUTTON_RIGHT, 8.0)
	equal(music.playlist.index, 0, "the right button anywhere: the next track")
	_press(button, MOUSE_BUTTON_WHEEL_UP, 8.0)
	_press(button, MOUSE_BUTTON_WHEEL_UP, 8.0)
	_press(button, MOUSE_BUTTON_WHEEL_DOWN, 8.0)
	equal(music.volume_db, Music.VOLUME + Music.STEP, "the wheel turns the volume, a notch a step")
	for notch in 40:
		_press(button, MOUSE_BUTTON_WHEEL_DOWN, 8.0)
	check(music.muted() and button.muted, "down to muted")
	equal(MusicButton.place(Rect2(1000.0, 10.0, 150.0, 20.0)), Vector2(1000.0 - 6.0 - 20.0 - 6.0 - MusicButton.SIZE.x, 10.0), "left of the tab, past the gear's room")
	var heights := {}
	for step in 40:
		for bar in MusicButton.BARS:
			var tall := MusicButton.bar_height(bar, step, true)
			check(tall >= 3.0 and tall <= MusicButton.BAR_TALL, "a playing bar's height")
			heights[tall] = true
			equal(MusicButton.bar_height(bar, step, false), MusicButton.BAR_FLAT, "held: flat")
	check(heights.size() > 3, "the bars step through several heights")
	equal([MusicButton.step_at(10.0, false, 3), MusicButton.step_at(10.0, true, 3)], [int(10.0 / MusicButton.TICK), 3], "on a still screen the bars stand")
	_drop(music)
	_clear(directory)


func test_the_music_starts_as_it_was_left() -> void:
	Settings.forget(MEMORY)
	equal(MusicMemory.recall(true, -18.0, MEMORY), {"playing": true, "volume": -18.0, "track": 0}, "nothing saved: as given")
	check(not MusicMemory.keep(false, -30.0, 1, ""), "no file: nothing is kept")
	check(Settings.save_flat(true, MEMORY) and MusicMemory.keep(false, -30.0, 1, MEMORY), "kept")
	equal([MusicMemory.recall(true, -18.0, MEMORY), Settings.load_flat(false, MEMORY)], [{"playing": false, "volume": -30.0, "track": 1}, true], "remembered, beside what the file held")
	var config := ConfigFile.new()
	config.set_value(MusicMemory.OPTIONS, MusicMemory.PLAYING, "yes")
	config.set_value(MusicMemory.OPTIONS, MusicMemory.VOLUME, "loud")
	config.set_value(MusicMemory.SECTION, "track", -4)
	config.save(MEMORY)
	equal(MusicMemory.recall(true, -18.0, MEMORY), {"playing": true, "volume": -18.0, "track": 0}, "what is no state is not taken")
	Settings.forget(MEMORY)
	var directory := _directory("memory", {"1.ogg": OGG, "2.ogg": OGG, "3.ogg": OGG})
	var first := _music(directory, MEMORY)
	check(first.playing and first.volume_db == Music.VOLUME and not FileAccess.file_exists(MEMORY), "the first run plays; nothing changed, nothing written")
	first.set_volume(-30.0)
	first.set_playing(false)
	first.save()
	check(not FileAccess.file_exists(MEMORY), "an option's change is the settings' to keep: nothing written")
	first.set_playing(true)
	first.next()
	first.turn(-4)
	first.toggle()
	first.save()
	config = ConfigFile.new()
	config.load(MEMORY)
	equal([config.get_value("options", "music_playing"), config.get_value("options", "music_volume"), config.get_value("music", "track")], [false, -38.0, 1], "what the button and the keys changed is in the settings file, the two options with the others")
	first.turn(6)
	_drop(first)
	var second := _music(directory, MEMORY)
	equal([second.playing, second.volume_db, second.playlist.index, second.player.stream_paused], [false, -26.0, 1, true], "the next run starts as the last was left (what changed last is written as the console closes)")
	check(second.button.visible and not second.button.playing, "held, with its button")
	_drop(second)
	MusicMemory.keep(true, -200.0, 41, MEMORY)
	var third := _music(directory, MEMORY)
	equal([third.volume_db, third.playlist.index], [Music.QUIETEST, 41 % 3], "a volume past the end and a track past the list are brought in")
	_drop(third)
	Settings.forget(MEMORY)
	_clear(directory)


func test_the_directory_is_an_option_or_the_environments() -> void:
	equal([Cli.parse(["--file", "x"]).music_dir, Cli.parse(["--file", "x", "--music-dir", "/music"]).music_dir, Cli.parse(["--demo", "--music-dir", "/music"]).music_dir], ["", "/music", "/music"])
	check(Cli.parse(["--file", "x", "--music-dir"]).error != "" and Cli.USAGE.contains("--music-dir DIR"))
	var before := OS.get_environment(Music.ENV_DIR)
	OS.set_environment(Music.ENV_DIR, "/from/the/environment")
	equal([Music.directory_of(""), Music.directory_of("/given")], ["/from/the/environment", "/given"], "the option wins over the environment")
	OS.set_environment(Music.ENV_DIR, before)
	if before.is_empty():
		OS.unset_environment(Music.ENV_DIR)
		equal(Music.directory_of(""), "", "neither: none")
	var was := Header.music
	Header.music = false
	check(Header.keys_hint() == Header.KEYS_HINT and not Header.KEYS_HINT.contains("music"), "without music its keys are not named")
	Header.music = true
	check(Header.keys_hint().contains("z music · n next track · space pause") and Header.keys_hint(false, false).contains("z music"), "with music they are")
	Header.music = was


func test_the_music_is_in_the_settings() -> void:
	var directory := _directory("settings", {"1.ogg": OGG, "2.mp3": MP3})
	for key in ["music_dir", MusicMemory.PLAYING, MusicMemory.VOLUME]:
		check(not OptionTable.row(key).is_empty() and OptionTable.row(key)["tab"] == "console", "%s has its row" % key)
	equal([OptionTable.by_flag("--music-dir")["key"], OptionTable.row(MusicMemory.PLAYING)["default"], OptionTable.row(MusicMemory.VOLUME)["default"]], ["music_dir", true, Music.VOLUME])
	equal(Array(OptionTable.arguments({"music_dir": "/music", MusicMemory.VOLUME: -30.0, MusicMemory.PLAYING: false}, [])), ["--music-dir", "/music"], "the directory is a flag; the other two live in the settings file")
	var main: Node3D = load("res://src/main.gd").new()
	var live := SettingsLive.new(main)
	main.settings = live
	live.boot(PackedStringArray(["--demo", OptionTable.NO_SAVED]), "")
	live.desk.changed.connect(live._on_changed)
	main.music = _music("")
	var music: Music = main.music
	check(not music.available(), "no directory yet")
	check(live.desk.put("music_dir", directory) and music.available() and music.button.visible and music.playing, "a directory named in the panel plays at once")
	check(live.desk.put(MusicMemory.VOLUME, -30.0) and music.volume_db == -30.0, "the volume's row turns it")
	check(live.desk.put(MusicMemory.PLAYING, false) and not music.playing and music.player.stream_paused, "the switch holds it")
	check(live.desk.put(MusicMemory.VOLUME, -90.0) and music.muted(), "held to its range")
	music.toggle()
	music.turn(5)
	live._follow()
	equal([live.desk.value(MusicMemory.PLAYING), live.desk.value(MusicMemory.VOLUME)], [true, -30.0], "what the button changed stands in the settings too")
	check(live.desk.put("music_dir", "") and not music.available() and not music.button.visible, "no directory: no music")
	_drop(music)
	live.free()
	main.free()
	_clear(directory)


func test_a_picture_beside_the_music_is_shown_under_the_button() -> void:
	var directory := _directory("cover", {"1.ogg": OGG, "notes.txt": "x", "cover.txt": "no picture"})
	check(Playlist.cover(directory) == null and Playlist.cover("") == null and Playlist.cover(directory.path_join("gone")) == null, "no picture: none")
	FileAccess.open(directory.path_join("Cover.PNG"), FileAccess.WRITE).store_buffer("not a picture at all".to_utf8_buffer())
	check(Playlist.cover(directory) == null, "one that cannot be read is none")
	var image := Image.create(600, 300, false, Image.FORMAT_RGB8)
	image.fill(Color("3a2a6a"))
	image.save_png(directory.path_join("Cover.PNG"))
	var cover := Playlist.cover(directory)
	check(cover != null and cover.get_size() == Vector2(Playlist.COVER_SIDE, Playlist.COVER_SIDE / 2.0), "read where it lies and kept small, in its shape")
	equal(Playlist.names(directory), PackedStringArray(["1.ogg"]), "and it is no track")
	var music := _music(directory)
	var button := music.button
	check(button.cover != null and not button._frame.visible and button._frame.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the button holds it, hidden, and it never takes the pointer")
	button._hover(true)
	check(button._frame.visible and button._get_tooltip(Vector2.ZERO) == "", "the pointer on the button shows it")
	button._hover(false)
	check(not button._frame.visible, "and off it hides it")
	var box := MusicButton.cover_box(cover.get_size())
	check(box["frame"].position.y > MusicButton.SIZE.y and is_equal_approx(box["frame"].end.x, MusicButton.SIZE.x) and box["picture"].size == Vector2(MusicButton.COVER_SIDE, MusicButton.COVER_SIDE / 2.0), "under the button, its right edge on the button's")
	music.set_music_dir("")
	check(button.cover == null, "no music: no picture")
	button._hover(true)
	check(not button._frame.visible and button._get_tooltip(Vector2.ZERO) != "")
	_drop(music)
	_clear(directory)

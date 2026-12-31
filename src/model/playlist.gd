# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Playlist
extends RefCounted
## The audio files of one directory of the operator's own (`--music-dir`), in the order they are
## played: by file name (digits by their number, capitals as small letters), one after the
## other, and round again after the last. Only the directory itself is read, not the ones in it,
## and only the files whose names end in one of KINDS. A file is read where it lies when its
## turn comes: nothing is copied or imported, and the console brings no such file. One that
## cannot be read is named once and left out from then on.

const KINDS := ["ogg", "mp3"]
## A picture for the music, when one lies beside it: a file named COVER with one of COVER_KINDS.
const COVER := "cover"
const COVER_KINDS := ["jpg", "jpeg", "png", "webp"]
## The longest side the picture is kept at.
const COVER_SIDE := 192
const OGG_MAGIC := "OggS"

var directory := ""
## The files' names, in playing order.
var tracks := PackedStringArray()
## The track whose turn it is (the one take() gave last).
var index := 0
## The tracks that could not be read, by their place in `tracks`.
var unreadable := {}


## The audio files' names in `directory`, in playing order; none when there is no such directory.
static func names(directory: String) -> PackedStringArray:
	var found: Array[String] = []
	var listing := DirAccess.open(directory) if not directory.is_empty() else null
	if listing == null:
		return PackedStringArray()
	for file in listing.get_files():
		if not file.begins_with(".") and file.get_extension().to_lower() in KINDS:
			found.append(file)
	found.sort_custom(func(a: String, b: String) -> bool:
		var order := a.naturalnocasecmp_to(b)
		return order < 0 if order != 0 else a < b)
	return PackedStringArray(found)


## The picture beside the music in `directory` (COVER), scaled down to COVER_SIDE; null
## without one that can be read. It is read where it lies, as the music is.
static func cover(directory: String) -> Texture2D:
	var listing := DirAccess.open(directory) if not directory.is_empty() else null
	if listing == null:
		return null
	for file in listing.get_files():
		if file.get_basename().to_lower() != COVER or not file.get_extension().to_lower() in COVER_KINDS:
			continue
		var image := Image.new()
		var bytes := FileAccess.get_file_as_bytes(directory.path_join(file))
		var read := ERR_FILE_UNRECOGNIZED
		if bytes.size() >= 12 and bytes[0] == 0xFF and bytes[1] == 0xD8:
			read = image.load_jpg_from_buffer(bytes)
		elif bytes.size() >= 12 and bytes.slice(1, 4).get_string_from_ascii() == "PNG":
			read = image.load_png_from_buffer(bytes)
		elif bytes.size() >= 12 and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
			read = image.load_webp_from_buffer(bytes)
		if read != OK or image.is_empty():
			continue
		var longest := maxi(image.get_width(), image.get_height())
		if longest > COVER_SIDE:
			image.resize(maxi(1, image.get_width() * COVER_SIDE / longest), maxi(1, image.get_height() * COVER_SIDE / longest), Image.INTERPOLATE_LANCZOS)
		return ImageTexture.create_from_image(image)
	return null


## Whether `head`, a file's first bytes, begins as an MP3 file does: a tag, or a frame's sync.
static func is_mp3(head: PackedByteArray) -> bool:
	if head.size() < 3:
		return false
	return head.slice(0, 3).get_string_from_ascii() == "ID3" or (head[0] == 0xFF and (head[1] & 0xE0) == 0xE0)


## The file at `path` as a stream, read from where it lies; null when it is not there, is not
## what its name says or holds no sound.
static func read(path: String) -> AudioStream:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var head := file.get_buffer(4)
	file.close()
	var stream: AudioStream = null
	match path.get_extension().to_lower():
		"ogg":
			if head.get_string_from_ascii() == OGG_MAGIC:
				stream = AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			if is_mp3(head):
				stream = AudioStreamMP3.load_from_file(path)
	return stream if stream != null and stream.get_length() > 0.0 else null


## Takes `directory`'s files as the list, from the first.
func open(p_directory: String) -> void:
	directory = p_directory
	tracks = names(directory)
	index = 0
	unreadable.clear()


func size() -> int:
	return tracks.size()


## How many tracks are left to play (those not found unreadable so far).
func playable() -> int:
	return tracks.size() - unreadable.size()


func path(at: int) -> String:
	return directory.path_join(tracks[at])


## The place `steps` after `from` in the list, round its end (and its start); 0 in an empty one.
func place(from: int, steps: int = 0) -> int:
	return posmod(from + steps, tracks.size()) if not tracks.is_empty() else 0


## The stream of the track at `from`, or of the first one after it that can be read (round the
## end of the list), which is then the one whose turn it is; null when none can be. Each track
## that cannot be read is named in one line and not tried again.
func take(from: int) -> AudioStream:
	for attempt in tracks.size():
		var at := place(from, attempt)
		if unreadable.has(at):
			continue
		var stream := read(path(at))
		if stream != null:
			index = at
			return stream
		unreadable[at] = true
		print("music: %s cannot be read as audio, left out" % tracks[at])
	return null

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Cli
extends RefCounted

const USAGE := "usage: gradjoeng (--file FILE | --url URL) [--token-file FILE | --token TOKEN] [--hide-private-names] [--poll SECONDS] [--speed SPEED] [--size WIDTHxHEIGHT] [--banner DECT] [--fullscreen]"
const LOCAL_HOSTS := ["localhost", "127.0.0.1", "[::1]"]

var file := ""
var url := ""
var token := ""
var token_file := ""
var hide_private_names := false
var speed := 1.0
var poll := 5.0
var size := Vector2i(1280, 800)
var fullscreen := false
var banner := false
var dect := ""
var error := ""


static func parse(arguments: PackedStringArray) -> Cli:
	var options := Cli.new()
	var index := 0
	while index < arguments.size() and not options.error:
		var flag := arguments[index]
		index += 1
		if flag == "--fullscreen":
			options.fullscreen = true
		elif flag == "--hide-private-names":
			options.hide_private_names = true
		elif index >= arguments.size() or arguments[index].begins_with("--"):
			options.error = "%s needs a value" % flag.get_slice("=", 0)
		else:
			options._assign(flag, arguments[index])
			index += 1
	if not options.error:
		options.error = options._validate()
	if not options.error and options.token_file:
		options.error = options._read_token()
	return options


static func resolve_file_path(path: String) -> String:
	return path if path.is_absolute_path() else OS.get_environment("PWD").path_join(path)


func is_token_sent_unencrypted() -> bool:
	var host := url.trim_prefix("http://").get_slice("/", 0)
	if not host.ends_with("]"):
		host = host.left(host.rfind(":")) if ":" in host else host
	return token != "" and url.begins_with("http://") and host not in LOCAL_HOSTS


func _assign(flag: String, value: String) -> void:
	match flag:
		"--file":
			file = value
		"--url":
			url = value
		"--token":
			token = value
		"--token-file":
			token_file = value
		"--speed":
			speed = _read_positive_number(flag, value)
		"--poll":
			poll = _read_positive_number(flag, value)
		"--banner":
			banner = true
			dect = value
		"--size":
			size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			if "%dx%d" % [size.x, size.y] != value or size.x < 1 or size.y < 1:
				error = "--size needs WIDTHxHEIGHT, for example 1280x800"
		_:
			error = "unknown option %s" % flag.get_slice("=", 0)


func _read_positive_number(flag: String, value: String) -> float:
	var number := value.to_float()
	if not value.is_valid_float() or not is_finite(number) or number <= 0.0:
		error = "%s needs a number above 0" % flag
	return number


func _validate() -> String:
	if not file and not url:
		return "missing --url or --file"
	if file and url:
		return "--file and --url are exclusive"
	if token and token_file:
		return "--token and --token-file are exclusive"
	if (token or token_file or hide_private_names) and not url:
		return "--token, --token-file and --hide-private-names require --url"
	if url and not RegEx.create_from_string("^https?://[^/?#@]+(/[^?#@]*)?$").search(url):
		return "--url needs http:// or https:// and a host, without user, query and fragment"
	return ""


func _read_token() -> String:
	token = FileAccess.get_file_as_string(resolve_file_path(token_file)).strip_edges()
	if token.is_empty():
		return "Cannot read --token-file %s or the file is empty" % token_file
	return "Multiple lines in --token-file %s" % token_file if "\n" in token else ""

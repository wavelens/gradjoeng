# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ApiSource
extends Node

signal effects_ready(effects: Array)

const TIMEOUT := 20.0

var _base: String
var _headers: PackedStringArray
var _running := {}
var _failures := {}


func _init(base: String, token: String) -> void:
	_base = base
	_headers = Endpoints.bearer(token)


static func message(body: String) -> Variant:
	var response: Variant = EventDecoder.decode(body)
	return response.get("message") if response is Dictionary else null


static func rows(list: Variant) -> Array:
	return list.filter(func(row): return row is Dictionary) if list is Array else []


func _fetch(path: String, headers: PackedStringArray, on_message: Callable) -> void:
	var key := [path, headers.is_empty()]
	if _running.has(key):
		return
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers_received: PackedStringArray, body: PackedByteArray) -> void:
		_running.erase(key)
		request.queue_free()
		_record_request_failure(key, "" if result == HTTPRequest.RESULT_SUCCESS and code == HTTPClient.RESPONSE_OK else "result %d, HTTP %d" % [result, code])
		if not _failures.has(key):
			on_message.call(message(body.get_string_from_utf8())))
	_running[key] = true
	var error := request.request(Endpoints.api_url(_base, path), headers)
	if error != OK:
		_running.erase(key)
		request.queue_free()
		_record_request_failure(key, error_string(error))


func _record_request_failure(key: Array, failure: String) -> void:
	if not failure:
		_failures.erase(key)
	elif _failures.get(key) != failure:
		_failures[key] = failure
		push_warning("Request to %s failed: %s" % [key[0], failure])

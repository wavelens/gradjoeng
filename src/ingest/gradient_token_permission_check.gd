# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name GradientTokenPermissionCheck
extends HTTPRequest

## Seconds the startup permission check waits for the server.
const TIMEOUT := 20.0
## Check once that Gradient accepts the token, at startup or when the server first answers. Check that the key has live view permission.

signal gradient_token_refused(message: String)

const MAX_PRINTED_ERROR_CHARS := 200

## The answers of a proxy or tunnel with nothing behind it: the server itself said nothing.
const GATEWAY_CODES := [HTTPClient.RESPONSE_BAD_GATEWAY, HTTPClient.RESPONSE_SERVICE_UNAVAILABLE, HTTPClient.RESPONSE_GATEWAY_TIMEOUT]

var _url: String
var _headers: PackedStringArray
var _retry := Timer.new()
var _pause := PollGuard.FIRST_PAUSE


func _init(base: String, token: String) -> void:
	_url = Endpoints.api_url(base, Endpoints.EVENTS_PATH)
	_headers = Endpoints.bearer(token)


func _ready() -> void:
	max_redirects = 0
	timeout = TIMEOUT
	request_completed.connect(_on_completed)
	_retry.one_shot = true
	_retry.timeout.connect(_ask)
	add_child(_retry)
	_ask()


func _ask() -> void:
	if request(_url, _headers) != OK:
		_again()


## No answer of the server's own (the link is down, or a proxy answered for it): asked again
## after a pause that doubles up to PollGuard.LONGEST_PAUSE, so a server that comes up later
## still has its token checked.
func _again() -> void:
	_pause = minf(_pause * 2.0, PollGuard.LONGEST_PAUSE)
	_retry.start(_pause)


## Whether an answer is the server's own word on the token (any answer but a gateway's 502-504).
static func settles(result: int, code: int) -> bool:
	return result == HTTPRequest.RESULT_SUCCESS and code not in GATEWAY_CODES


static func api_key_permission_error_message(code: int, body: String) -> String:
	match code:
		HTTPClient.RESPONSE_UNAUTHORIZED:
			return "Gradient rejected the API token. Pass a valid token with --token or --token-file."
		HTTPClient.RESPONSE_FORBIDDEN:
			var response: Variant = EventDecoder.decode(body)
			if not response is Dictionary:
				response = {}
			if response.get("code") != "superuser_required":
				return "Gradient rejected the API key: %s" % str(response.get("message", body)).left(MAX_PRINTED_ERROR_CHARS)
			var missing: Variant = response.get("missing_permissions")
			var names := ", ".join(PackedStringArray(missing)) if missing is Array else "readSuperuser"
			return "The API key doesn't have the %s permission. Only a key owned by a Gradient superuser can have this permission. Pins to a project or a cache also prevent the grant." % names
	return ""


func _on_completed(result: int, code: int, _headers_received: PackedStringArray, body: PackedByteArray) -> void:
	if not settles(result, code):
		_again()
		return
	queue_free()
	var message := api_key_permission_error_message(code, body.get_string_from_utf8())
	if message:
		gradient_token_refused.emit(message)

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WebSource
extends Node

signal event_received(event: Dictionary)
signal connection_changed(connected: bool)

const RECONNECT_DELAY := 3.0
const PING_INTERVAL := 20.0
const MAX_EVENTS_PER_FRAME := 400

var _url: String
var _headers: PackedStringArray
var _socket := WebSocketPeer.new()
var _retry := 0.0
var _connected := false
var _first_outage_failure_printed := false


func _init(base: String, token: String) -> void:
	_url = Endpoints.events_url(base)
	_headers = Endpoints.bearer(token)
	_socket = _new_socket()


## Drops the socket and connects a fresh one: for a link that died without a close frame.
func reset() -> void:
	_socket.close()
	_socket = _new_socket()
	_set_connected(false)
	_connect()


func _new_socket() -> WebSocketPeer:
	var socket := WebSocketPeer.new()
	socket.inbound_buffer_size = 1 << 22
	socket.max_queued_packets = 1 << 14
	socket.heartbeat_interval = PING_INTERVAL
	return socket


func _ready() -> void:
	_connect()


func _process(delta: float) -> void:
	_socket.poll()
	var state := _socket.get_ready_state()
	_set_connected(state == WebSocketPeer.STATE_OPEN)
	if state == WebSocketPeer.STATE_CLOSED:
		_warn_stream_outage_once("close code %d %s" % [_socket.get_close_code(), _socket.get_close_reason()])
		_retry -= delta
		if _retry <= 0.0:
			_connect()
		return
	for i in mini(_socket.get_available_packet_count(), MAX_EVENTS_PER_FRAME):
		var event: Variant = EventDecoder.decode(_socket.get_packet().get_string_from_utf8())
		if event != null:
			event_received.emit(event)


func _set_connected(connected: bool) -> void:
	if connected == _connected:
		return
	_connected = connected
	_first_outage_failure_printed = false
	connection_changed.emit(connected)


func _connect() -> void:
	_retry = RECONNECT_DELAY
	_socket.handshake_headers = _headers
	var error := _socket.connect_to_url(_url)
	if error != OK:
		_warn_stream_outage_once(error_string(error))


func _warn_stream_outage_once(reason: String) -> void:
	if not _first_outage_failure_printed:
		_first_outage_failure_printed = true
		push_warning("Could not connect to the event stream. Retry every %d seconds: %s" % [RECONNECT_DELAY, reason])

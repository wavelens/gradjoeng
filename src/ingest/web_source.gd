# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WebSource
extends Node

signal event_received(event: Dictionary)
signal connection_changed(connected: bool)

## Seconds before the first new try of a stream that closed; every further failure of the same
## outage doubles the wait, up to LONGEST_DELAY. A stream that opened starts over at the first.
const RECONNECT_DELAY := 3.0
const LONGEST_DELAY := 30.0
const PING_INTERVAL := 20.0
const MAX_EVENTS_PER_FRAME := 400

var _url: String
var _headers: PackedStringArray
var _socket := WebSocketPeer.new()
var _retry := 0.0
## The wait before the next try (seconds), and the tries of this outage so far.
var retry_delay := RECONNECT_DELAY
var tries := 0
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


## The link is known to answer again (a poll of the same server went through): a stream that is
## waiting out its pause tries now, from the first pause again. An open stream is left alone.
func retry_now() -> void:
	if _connected or _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		return
	tries = 0
	_connect()


## The wait before try number `tries` + 1 of an outage: `first` doubled a failure, `longest` at most.
static func delay_after(tries_: int, first: float = RECONNECT_DELAY, longest: float = LONGEST_DELAY) -> float:
	return minf(first * pow(2.0, clampi(tries_ - 1, 0, 16)), longest)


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
	if connected:
		tries = 0
	_first_outage_failure_printed = false
	connection_changed.emit(connected)


func _connect() -> void:
	tries += 1
	_retry = delay_after(tries, retry_delay)
	_socket.handshake_headers = _headers
	var error := _socket.connect_to_url(_url)
	if error != OK:
		_warn_stream_outage_once(error_string(error))


func _warn_stream_outage_once(reason: String) -> void:
	if not _first_outage_failure_printed:
		_first_outage_failure_printed = true
		push_warning("Could not connect to the event stream. Retrying in the background, first after %d seconds: %s" % [retry_delay, reason])

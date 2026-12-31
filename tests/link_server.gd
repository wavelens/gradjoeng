# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LinkServer
extends Node
## A stand-in for one cluster on a local port, for the tests of links that are down: it serves
## the documents it is given as JSON, takes an event stream's handshake and holds the stream
## open, and can be told to stand for a link that is down in the ways a console meets one:
## CLOSED (nothing listens: the connection is refused), RESET (the port takes the connection and
## drops it at once: a tunnel with nothing behind it) and BAD_GATEWAY (a proxy with no upstream
## answers 502 to everything). Back to UP it serves again.

const UP := "up"
const CLOSED := "closed"
const RESET := "reset"
const BAD_GATEWAY := "502"
const WEBSOCKET_GUID := "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

var port := 0
## How the server stands; a change away from UP drops every open connection (the link died).
var mode := UP:
	set(value):
		mode = value
		if mode != UP:
			_drop_all()
		if mode == CLOSED:
			_server.stop()
		elif not _server.is_listening():
			_server.listen(port, "127.0.0.1")
## The documents served, by path (without the query); any other path is a 404.
var documents := {}
## The connections taken so far (a client that retries in a busy loop shows here).
var taken := 0
var _server := TCPServer.new()
## The connections being read: [peer, bytes so far].
var _reading: Array = []
## The event streams held open.
var _streams: Array[StreamPeerTCP] = []


func _init() -> void:
	_server.listen(0, "127.0.0.1")
	port = _server.get_local_port()


## A cluster's documents as a Gradient server and a bridge beside it serve them: `workers`
## workers on the board, a fleet feed of `hosts` hosts named for `project`, an empty control
## state and an empty event stream.
static func cluster(project: String, workers: int = 2, hosts: int = 2) -> LinkServer:
	var server := LinkServer.new()
	var board := []
	for index in workers:
		board.append({"id": "%s-w%d" % [project, index], "name": "%s-worker-%d" % [project, index], "cpu_usage_pct": 25.0})
	var nodes := []
	for index in hosts:
		nodes.append({"name": "%s-host-%d" % [project, index], "arch": "x86_64", "partition": "main", "state": "idle", "cpus_alloc": 0, "cpus_total": 8, "jobs": []})
	server.documents = {
		"/api/v1/board/workers": {"error": false, "message": board},
		"/api/v1/board/network": {"error": false, "message": {"workers": []}},
		"/api/v1/board/jobs/dispatched": {"error": false, "message": []},
		"/api/v1/board/jobs/pending": {"error": false, "message": []},
		"/api/v1/caches": {"error": false, "message": {"items": []}},
		"/api/v1/metrics/events": {"error": false, "message": "ok"},
		"/fleet": {"polled_at": "2026-01-01T00:00:00Z", "label": project, "project": project, "nodes": nodes, "jobs": []},
		"/control/state": {"controls": []},
		"/events": {"cursor": 0, "events": []},
	}
	return server


func url() -> String:
	return "http://127.0.0.1:%d" % port


func _process(_delta: float) -> void:
	while _server.is_listening() and _server.is_connection_available():
		var peer := _server.take_connection()
		taken += 1
		if mode == RESET:
			peer.disconnect_from_host()
		else:
			_reading.append([peer, PackedByteArray()])
	for entry in _reading.duplicate():
		var peer: StreamPeerTCP = entry[0]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_reading.erase(entry)
			continue
		var waiting := peer.get_available_bytes()
		if waiting > 0:
			entry[1].append_array(peer.get_data(waiting)[1])
		var head: String = entry[1].get_string_from_utf8()
		if "\r\n\r\n" in head:
			_reading.erase(entry)
			_answer(peer, head)
	for stream in _streams.duplicate():
		stream.poll()
		if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_streams.erase(stream)


func _answer(peer: StreamPeerTCP, head: String) -> void:
	if mode == BAD_GATEWAY:
		_send(peer, "502 Bad Gateway", "text/html", "<html><body>502 Bad Gateway</body></html>")
		return
	var key := ""
	for line in head.split("\r\n"):
		if line.to_lower().begins_with("sec-websocket-key:"):
			key = line.get_slice(":", 1).strip_edges()
	if key:
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA1)
		hash.update((key + WEBSOCKET_GUID).to_utf8_buffer())
		peer.put_data(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: %s\r\n\r\n" % Marshalls.raw_to_base64(hash.finish())).to_utf8_buffer())
		_streams.append(peer)
		return
	var path := head.get_slice(" ", 1).get_slice("?", 0)
	if documents.has(path):
		_send(peer, "200 OK", "application/json", JSON.stringify(documents[path]))
	else:
		_send(peer, "404 Not Found", "application/json", "{\"error\": true}")


func _send(peer: StreamPeerTCP, status: String, type: String, body: String) -> void:
	var bytes := body.to_utf8_buffer()
	peer.put_data(("HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, type, bytes.size()]).to_utf8_buffer() + bytes)
	peer.disconnect_from_host()


## An event of the stream to every console listening: one text frame each.
func say(event: Dictionary) -> void:
	var bytes := JSON.stringify(event).to_utf8_buffer()
	var frame := PackedByteArray([0x81, bytes.size()]) if bytes.size() < 126 else PackedByteArray([0x81, 126, bytes.size() >> 8, bytes.size() & 0xff])
	for stream in _streams:
		stream.put_data(frame + bytes)


func streams() -> int:
	return _streams.size()


func _drop_all() -> void:
	for entry in _reading:
		entry[0].disconnect_from_host()
	for stream in _streams:
		stream.disconnect_from_host()
	_reading.clear()
	_streams.clear()


func _exit_tree() -> void:
	_drop_all()
	_server.stop()

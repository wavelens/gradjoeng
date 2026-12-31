# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

## The source of `--demo`: steps the built-in scene (DemoFeed) every frame and hands what it
## answers to the parsers of the live sources, so the console is fed as by a server and a bridge:
## the stream's events as they are (`event_received`), the worker board, the cache list and an
## evaluation's page as their effects (`effects_ready`), the fleet feed's document as a Fleet
## (`fleet_ready`) and the operator's event stream as its answers (`events_ready`). It asks
## nothing of anyone: no request, no socket, no file.
class_name DemoSource
extends Node

signal event_received(event: Dictionary)
signal effects_ready(effects: Array)
signal fleet_ready(fleet: Fleet)
signal events_ready(answer: Dictionary)
## The scene's answer to a note posted beside its fleet feed (`post`), as FleetPoll.posted.
signal posted(route: String, ok: bool, answer: Dictionary)

## The most seconds of the scene one frame steps (a stalled frame does not flood the next).
const MAX_STEP := 2.0

var feed: DemoFeed
## The federated act (`--demo federation`), null without it.
var federation: DemoFederation
var _hosts := []
## How fast the scene runs against the clock.
var speed := 1.0


func _init(p_seed: int = 0, p_speed: float = 1.0, p_federation: bool = false) -> void:
	speed = p_speed
	feed = DemoFeed.new(p_seed, Time.get_unix_time_from_system(), int(Time.get_time_zone_from_system().get("bias", 0)))
	if p_federation:
		federation = DemoFederation.new(p_seed, Time.get_unix_time_from_system())


func _ready() -> void:
	events_ready.emit({"events": [], "cursor": 0})  # the stream's backlog: none
	step(0.0)


func _process(delta: float) -> void:
	step(delta)


## Steps the scene by `delta` seconds of the clock and emits what happened, in order.
func step(delta: float) -> void:
	if federation:
		federation.advance(minf(delta * speed, MAX_STEP), _hosts)
	for item in feed.advance(minf(delta * speed, MAX_STEP)):
		deliver(item)


## A note for the scene's feed, as FleetPoll.post sends one to a bridge: a request for the
## server's machine (Dispatch.REQUEST_ROUTE, {type}) or its cancellation (Dispatch.CANCEL_ROUTE).
## The scene keeps it and answers on the next frame; its next document shows it.
func post(route: String, body: Dictionary = {}) -> void:
	var answer := {"ok": false, "error": "the scene has no such route"}
	if route == Dispatch.REQUEST_ROUTE:
		answer = feed.request_server(str(body.get("type", "")))
	elif route == Dispatch.CANCEL_ROUTE:
		answer = feed.cancel_server()
	posted.emit.call_deferred(route, bool(answer.get("ok", false)), answer)


func deliver(item: Dictionary) -> void:
	match str(item.get("kind", "")):
		DemoFeed.EVENT:
			event_received.emit(item["event"])
		DemoFeed.WORKERS:
			effects_ready.emit([Effects.Names.new(NameDirectory.worker_names(item["answer"]))] + MetricsPoll.workers_connected(item["answer"]))
		DemoFeed.NETWORK:
			effects_ready.emit(MetricsPoll.worker_networks(item["answer"]))
		DemoFeed.CACHES:
			effects_ready.emit([Effects.CachesListed.new(NameDirectory.cache_names(item["answer"], false), NameDirectory.cache_facts(item["answer"]))])
		DemoFeed.NAMES:
			effects_ready.emit([Effects.Names.new(item["names"])])
		DemoFeed.DESCRIBED:
			effects_ready.emit(EvaluationDetails.described(str(item["id"]), item["answer"]))
		DemoFeed.FLEET:
			if federation:
				_hosts = []
				for row in item["document"].get("nodes", []):
					_hosts.append(str(row.get("name", "")))
				item["document"]["federation"] = federation.document()
			var fleet := Fleet.parse(item["document"])
			fleet.received = ApiSource.now()
			fleet_ready.emit(fleet)
		DemoFeed.LOG:
			events_ready.emit(item["answer"])

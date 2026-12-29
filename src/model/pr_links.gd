# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name PrLinks
extends RefCounted
## The activity links of the queued pull requests: a dashed line from each ship waiting at a
## merge queue's gate to every piece of build activity that belongs to it. A pull request's
## evaluations are the entry's own, the one the feed's `pr_tasks` names for its number, and
## every evaluation of its task (by the task's id) the view has a body for; its activity is each
## such evaluation (live while it is not finished), the workers its builds are boarded on or that
## evaluate it, and the fleet hosts with a running job for it (the activity links, BuildLinks).
## A link lives while its activity does: a new one fades in over FADE_IN seconds, one whose
## activity ended fades out over FADE_OUT and leaves; a pull request without activity has no
## line, and a ship leaving its queue (merged, dropped) takes its lines with it. A link is live
## while its activity runs and idle while only a finished evaluation lingers: the view draws the
## idle ones dim. Pure: the view draws.

const FADE_IN := 0.8
const FADE_OUT := 1.2
const KINDS := ["evaluation", "worker", "moon"]


class Link:
	## The ship's id (QueueBodies.ship_id), the kind of body at the far end and its id (an
	## evaluation's id, a worker's id, a fleet host's name).
	var ship := ""
	var kind := ""
	var target := ""
	var live := false
	var alpha := 0.0
	var gone := false
	var born := 0.0

	func key() -> String:
		return PrLinks.key_of(ship, kind, target)


## key -> Link, the fading ones included.
var links := {}


static func key_of(ship: String, kind: String, target: String) -> String:
	return "%s|%s|%s" % [ship, kind, target]


## The evaluations a queued pull request (`number`, its queue `entry`) stands for, among the
## ones the world has a body for: the entry's own, the one `pr_tasks` names for its number, and
## every evaluation of its task (the entry's or the task row's task id); distinct, in that order.
static func evaluations_of(number: int, entry: Dictionary, pr_tasks: Dictionary, world: World) -> PackedStringArray:
	var ids := PackedStringArray()
	if world == null:
		return ids
	var pr: Dictionary = pr_tasks.get(str(number), {})
	for id in [str(entry.get("evaluation", "")), str(pr.get("evaluation", ""))]:
		if id and world.evaluations.has(id) and not ids.has(id):
			ids.append(id)
	var tasks := {}
	for task in [str(entry.get("task_id", "")), str(pr.get("task_id", ""))]:
		if task:
			tasks[task] = true
	if tasks.is_empty():
		return ids
	var by_birth: Array = world.evaluations.values().filter(func(evaluation: Bodies.Evaluation) -> bool: return tasks.has(evaluation.group))
	by_birth.sort_custom(func(a: Bodies.Evaluation, b: Bodies.Evaluation) -> bool: return a.born < b.born)
	for evaluation in by_birth:
		if not ids.has(evaluation.id):
			ids.append(evaluation.id)
	return ids


## The activity of one evaluation a pull request's links reach: the evaluation (live while it is
## not finished), then, while it runs, the workers evaluating it or building for it (a build
## boarded on a worker), and the fleet hosts with a running job for it (the activity links);
## [{kind, target, live}].
static func targets_of(evaluation: Bodies.Evaluation, world: World, build_links: BuildLinks) -> Array[Dictionary]:
	var targets: Array[Dictionary] = [{"kind": "evaluation", "target": evaluation.id, "live": not evaluation.finished}]
	if not evaluation.finished:
		var workers := {}
		if evaluation.electron.host.begins_with("worker:"):
			workers[evaluation.electron.host.trim_prefix("worker:")] = true
		for build in evaluation.builds.values():
			if not build.finished and build.electron.host.begins_with("worker:"):
				workers[build.electron.host.trim_prefix("worker:")] = true
		for worker in workers:
			if world.workers.has(worker):
				targets.append({"kind": "worker", "target": worker, "live": true})
	if build_links:
		for node in build_links.nodes_of(evaluation.id):
			targets.append({"kind": "moon", "target": node, "live": true})
	return targets


## The pairs of a snapshot: key -> {ship, kind, target, live}, one per queued ship (a leaving one
## makes none) and piece of activity of its evaluations; a target reached through several
## evaluations is live when any of them is.
static func pairs_of(queue_bodies: QueueBodies, fleet: Fleet, world: World, build_links: BuildLinks) -> Dictionary:
	var pairs := {}
	if queue_bodies == null or world == null:
		return pairs
	var queues := {}
	if fleet:
		for queue in fleet.queues:
			queues[queue.repo] = queue
	for found in queue_bodies.ships():
		var ship: QueueBodies.Ship = found["ship"]
		if ship.fate != "":
			continue
		var body: QueueBodies.Body = found["body"]
		var queue: Fleet.Queue = queues.get(body.id)
		var pr_tasks: Dictionary = queue.pr_tasks if queue else {}
		for id in evaluations_of(ship.number, ship.entry, pr_tasks, world):
			for target in targets_of(world.evaluations[id], world, build_links):
				var key := key_of(found["id"], target["kind"], target["target"])
				if pairs.has(key):
					pairs[key]["live"] = pairs[key]["live"] or target["live"]
				else:
					pairs[key] = {"ship": found["id"], "kind": target["kind"], "target": target["target"], "live": target["live"]}
	return pairs


## Takes a snapshot: every pair present keeps or gets its link (a new one born now, fading in),
## every link without a pair goes (fading out).
func observe(queue_bodies: QueueBodies, fleet: Fleet, world: World, build_links: BuildLinks, now: float) -> void:
	var pairs := pairs_of(queue_bodies, fleet, world, build_links)
	for key in pairs:
		var pair: Dictionary = pairs[key]
		var link: Link = links.get(key)
		if link == null:
			link = Link.new()
			link.ship = pair["ship"]
			link.kind = pair["kind"]
			link.target = pair["target"]
			link.born = now
			links[key] = link
		link.live = pair["live"]
		link.gone = false
	for key in links:
		if not pairs.has(key):
			links[key].gone = true


## A frame: the links fade in or out, the gone ones leave once dark.
func update(dt: float) -> void:
	for key in links.keys():
		var link: Link = links[key]
		if link.gone:
			link.alpha = move_toward(link.alpha, 0.0, dt / FADE_OUT)
			if link.alpha <= 0.0:
				links.erase(key)
		else:
			link.alpha = move_toward(link.alpha, 1.0, dt / FADE_IN)


## Ends every fade now (a switch between the views).
func settle() -> void:
	for key in links.keys():
		if links[key].gone:
			links.erase(key)
		else:
			links[key].alpha = 1.0


## The live links (not fading out), in key order.
func active() -> Array[Link]:
	var result: Array[Link] = []
	var keys := links.keys()
	keys.sort()
	for key in keys:
		if not links[key].gone:
			result.append(links[key])
	return result


func count() -> int:
	return active().size()


## The links of a ship, in key order.
func of_ship(ship: String) -> Array[Link]:
	return active().filter(func(link: Link) -> bool: return link.ship == ship)

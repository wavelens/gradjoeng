# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name BuildLinks
extends RefCounted
## The activity links between the evaluations and the fleet hosts building for them: one link per
## (evaluation, node) pair the fleet feed ties together, through a running scheduler job on that
## node whose `evaluations` name the evaluation (a whole-graph job builds for the evaluation that
## dispatched its build and for every evaluation sharing that build). A link lives while such a
## job runs and the view has the evaluation's body: a new one fades in over FADE_IN seconds, one
## whose last job ended fades out over FADE_OUT and leaves. Several evaluations may link to one
## node (a shared build, a batched job) and one evaluation to several nodes (its x86 and arm
## jobs, several builds at once); the bodies stay where they orbit, only the links move. What is
## lit (light()) shows at full strength: a hovered or picked evaluation lights its links and marks
## their nodes, a hovered or selected node lights the links of the evaluations building on it and
## marks them. Pure: the view draws, the overlays hover.

const FADE_IN := 0.8
const FADE_OUT := 1.2


class Link:
	var evaluation := ""
	var node := ""
	## The running jobs behind the link and the builds they build for the evaluation (names).
	var jobs: Array[String] = []
	var builds: Array[String] = []
	## Whether every job builds only what the evaluation shares with another evaluation (none of
	## its own dispatches).
	var shared := true
	var alpha := 0.0
	var gone := false
	var born := 0.0

	func key() -> String:
		return BuildLinks.key_of(evaluation, node)


## key -> Link, the fading ones included.
var links := {}
## What is lit now: evaluation id -> true, node name -> true (light()).
var lit_evaluations := {}
var lit_nodes := {}


static func key_of(evaluation: String, node: String) -> String:
	return "%s|%s" % [evaluation, node]


## The active pairs of a snapshot: key -> {evaluation, node, jobs, builds, shared}, one per
## evaluation in `known` (evaluation id -> anything) and node with a running job the feed ties to
## that evaluation; a pending job, a job without a node and an evaluation the view has no body
## for make no pair.
static func pairs_of(fleet: Fleet, known: Dictionary) -> Dictionary:
	var pairs := {}
	if fleet == null:
		return pairs
	for job in fleet.jobs:
		if job.state != "running" or job.node.is_empty():
			continue
		for entry in job.evaluations:
			var evaluation := str(entry.get("id", ""))
			if evaluation.is_empty() or not known.has(evaluation):
				continue
			var key := key_of(evaluation, job.node)
			if not pairs.has(key):
				pairs[key] = {"evaluation": evaluation, "node": job.node, "jobs": [], "builds": [], "shared": true}
			var pair: Dictionary = pairs[key]
			if not pair["jobs"].has(job.id):
				pair["jobs"].append(job.id)
			var name := str(entry.get("name", ""))
			if name and not pair["builds"].has(name):
				pair["builds"].append(name)
			if not bool(entry.get("shared", false)):
				pair["shared"] = false
	return pairs


## Takes a snapshot: every pair present keeps or gets its link (a new one born now, fading in),
## every link without a pair goes (fading out).
func observe(fleet: Fleet, known: Dictionary, now: float) -> void:
	var pairs := pairs_of(fleet, known)
	for key in pairs:
		var pair: Dictionary = pairs[key]
		var link: Link = links.get(key)
		if link == null:
			link = Link.new()
			link.evaluation = pair["evaluation"]
			link.node = pair["node"]
			link.born = now
			links[key] = link
		link.jobs.assign(pair["jobs"])
		link.builds.assign(pair["builds"])
		link.shared = pair["shared"]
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


## Ends every fade now (a switch between the views): the links fading out leave and the ones
## fading in are lit, so the view switched to shows no line the other was finishing.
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


## The live links of an evaluation, by node name; of a node, by evaluation.
func of_evaluation(evaluation: String) -> Array[Link]:
	var result: Array[Link] = active().filter(func(link: Link) -> bool: return link.evaluation == evaluation)
	result.sort_custom(func(a: Link, b: Link) -> bool: return a.node.naturalnocasecmp_to(b.node) < 0)
	return result


func of_node(node: String) -> Array[Link]:
	var result: Array[Link] = active().filter(func(link: Link) -> bool: return link.node == node)
	result.sort_custom(func(a: Link, b: Link) -> bool: return a.evaluation < b.evaluation)
	return result


## The nodes an evaluation builds on now, in natural order; the evaluations building on a node.
func nodes_of(evaluation: String) -> PackedStringArray:
	var names := PackedStringArray()
	for link in of_evaluation(evaluation):
		names.append(link.node)
	return names


func evaluations_of(node: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for link in of_node(node):
		ids.append(link.evaluation)
	return ids


## What is lit this frame: the evaluations and the nodes named (hovered, picked, selected).
func light(evaluations: Array, nodes: Array) -> void:
	lit_evaluations = {}
	lit_nodes = {}
	for id in evaluations:
		if str(id):
			lit_evaluations[str(id)] = true
	for name in nodes:
		if str(name):
			lit_nodes[str(name)] = true


func lit(link: Link) -> bool:
	return lit_evaluations.has(link.evaluation) or lit_nodes.has(link.node)


## Whether any live link is lit (the rest then dims a little, so the lit ones stand out).
func any_lit() -> bool:
	for link in links.values():
		if not link.gone and lit(link):
			return true
	return false


## The nodes at the far end of a lit evaluation's links, and the evaluations at the far end of a
## lit node's: the bodies the view marks.
func marked_nodes() -> Dictionary:
	var marked := {}
	for link in active():
		if lit_evaluations.has(link.evaluation):
			marked[link.node] = true
	return marked


func marked_evaluations() -> Dictionary:
	var marked := {}
	for link in active():
		if lit_nodes.has(link.node):
			marked[link.evaluation] = true
	return marked

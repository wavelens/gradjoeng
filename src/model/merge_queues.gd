# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name MergeQueues
extends RefCounted
## The merge queues of a system as the scene shows them. There may be any number of queues (one
## per repository the feed reports). Each has a colour of its own, picked from its identity so it
## is the same on every run; every evaluation that stands for a queued pull request wears its
## place in its queue as a small tag in the queue's colour (1 is next to merge, each queue counts
## for itself); and a pull request that merges goes into the wormhole: the one wormhole beneath
## the system, which opens as the queue's whose pull request is going in (its colour), takes the
## evaluation and folds shut again. Two queues merging at once are served one after the other,
## the wormhole staying open between them and its tint crossing over; it never has two mouths.
## The tie between an evaluation and a queue entry is the feed's own: the entry's `evaluation`,
## the one `pr_tasks` names for its number, and every evaluation of the entry's task.

## Colours told apart with any colour vision (the Okabe-Ito set, without black).
const PALETTE: Array[Color] = [Color("e69f00"), Color("56b4e9"), Color("009e73"), Color("f0e442"), Color("0072b2"), Color("d55e00"), Color("cc79a7")]
## Seconds the wormhole takes to bloom open and to fold shut, how long it stays open for one
## pull request, and how long its tint takes to cross to the next queue's.
const OPENING := 1.6
const CLOSING := 1.3
const PASSAGE := 2.4
const TINT := 0.6
## How long a departure is remembered (the feed repeats it until its next read).
const REMEMBERED := 600.0
const DORMANT := "dormant"

## A pull request on its way in: its queue, the queue's colour, the evaluation that is its body.
class Passage:
	var repo := ""
	var number := 0
	var color := Color.WHITE
	var evaluation := ""
	var entered := false


## repo -> colour, for the queues known now.
var colors := {}
## evaluation id -> {position, color, repo}: the tags.
var tags := {}
## The wormhole: how far open it is (0 a point, 1 full), its tint now, the passage it serves
## (null while dormant) and the ones waiting, its one soft flare (1 as it starts to open, fading).
var open := 0.0
var tint := Color.WHITE
var serving: Passage = null
var waiting: Array[Passage] = []
var flare := 0.0
var _held := 0.0
var _seen := {}


## A colour per queue from its identity alone: the palette entry its name's hash names; when two
## queues name the same entry the later one (by name) takes the next free. Stable from run to
## run, and distinct for up to PALETTE.size() queues.
static func assign(repos: Array) -> Dictionary:
	var sorted_repos := repos.duplicate()
	sorted_repos.sort()
	var taken := {}
	var result := {}
	for repo in sorted_repos:
		var index := int(absi(hash(str(repo)))) % PALETTE.size()
		for step in PALETTE.size():
			if not taken.has(index):
				break
			index = (index + 1) % PALETTE.size()
		taken[index] = true
		result[repo] = PALETTE[index]
	return result


## The evaluations a queue entry stands for among the world's (PrLinks.evaluations_of).
static func bodies_of(entry: Dictionary, queue: Fleet.Queue, world: World) -> PackedStringArray:
	return PrLinks.evaluations_of(int(entry.get("number", 0)), entry, queue.pr_tasks, world)


## The tag of every evaluation that stands for a queued pull request: evaluation id -> {position
## (its entry's place, counted per queue from 1), color, repo}. An evaluation in two queues
## wears the better place.
static func tags_of(queues: Array, world: World, colors_: Dictionary = {}) -> Dictionary:
	var table := colors_ if not colors_.is_empty() else assign(queues.map(func(queue: Fleet.Queue) -> String: return queue.repo))
	var result := {}
	for queue in queues:
		for index in queue.entries.size():
			for id in bodies_of(queue.entries[index], queue, world):
				if not result.has(id) or int(result[id]["position"]) > index + 1:
					result[id] = {"position": index + 1, "color": table[queue.repo], "repo": queue.repo}
	return result


## The feed's queues: their colours, the tags, and what became of the entries that left (a merged
## one goes into the wormhole, a dropped one's evaluation turns back), each departure once.
func observe(queues: Array, world: World, now: float) -> void:
	colors = assign(queues.map(func(queue: Fleet.Queue) -> String: return queue.repo))
	tags = tags_of(queues, world, colors)
	for queue in queues:
		for gone in queue.left:
			var key := "%s#%d" % [queue.repo, int(gone.get("number", 0))]
			if _seen.has(key):
				continue
			_seen[key] = now
			var bodies := bodies_of(gone, queue, world)
			if gone.get("merged", false):
				merge(queue.repo, int(gone.get("number", 0)), bodies[0] if not bodies.is_empty() else "")
			elif world != null:
				for id in bodies:
					world.turn_back(id)
	for key in _seen.keys():
		if now - float(_seen[key]) > REMEMBERED:
			_seen.erase(key)


## A pull request of `repo` merged: it joins the wormhole's line (served at once when it is idle).
func merge(repo: String, number: int, evaluation: String) -> void:
	var passage := Passage.new()
	passage.repo = repo
	passage.number = number
	passage.evaluation = evaluation
	passage.color = colors.get(repo, PALETTE[0])
	waiting.append(passage)


## What the wormhole is doing: dormant, opening, open or closing.
func phase() -> String:
	if serving == null:
		return DORMANT if open <= 0.0 else "closing"
	return "opening" if open < 1.0 else "open"


## A frame. The wormhole opens for the first passage waiting; once open the evaluation goes in
## (`world.enter_wormhole`, once) and after PASSAGE seconds the next one is served (the tint
## crosses over) or it closes. The flare is one soft pulse as an opening starts, scaled by how
## quiet the stream is.
func update(dt: float, world: World = null) -> void:
	flare = maxf(0.0, flare - dt / OPENING)
	if serving == null and not waiting.is_empty():
		serving = waiting.pop_front()
		_held = 0.0
		if open <= 0.0:
			tint = serving.color
			flare = world.quiet() if world else 1.0
	if serving == null:
		open = move_toward(open, 0.0, dt / CLOSING)
		return
	tint = tint.lerp(serving.color, minf(dt / TINT * 3.0, 1.0))
	open = move_toward(open, 1.0, dt / OPENING)
	if open < 1.0:
		return
	if not serving.entered:
		serving.entered = true
		if world and serving.evaluation:
			world.enter_wormhole(serving.evaluation)
	_held += dt
	if _held >= PASSAGE:
		serving = null


## How far the mouth has bloomed (0..1), eased: slow out of the point, quick through the middle.
func bloom() -> float:
	return Electron.ease_in_out(clampf(open, 0.0, 1.0))


## How far beneath the workers' plane the wormhole sits so that it is seen below the whole system
## (its outer edge of radius `edge`, the near side swollen by the perspective) from a camera
## `tilt` above the plane: the mirror of the cache band's height, the mouth's own far rim included.
static func depth_for(edge: float, tilt: float) -> float:
	return maxf(DEPTH_LEAST, (edge * NEAR_SWELL + MOUTH) * tan(tilt) + DEPTH_CLEAR)


const DEPTH_LEAST := 18.0
const DEPTH_CLEAR := 9.0
const NEAR_SWELL := 1.15
## The mouth's radius when fully open: three times the sun's, an event one cannot miss.
const MOUTH := 18.75

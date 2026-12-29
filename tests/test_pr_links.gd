# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The queued pull requests' links to their build activity (PrLinks).


func queue_snapshot(entries: Array, pr_tasks: Dictionary, jobs: Array = []) -> Fleet:
	return Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}], "jobs": jobs,
		"merge_queues": [{"repo": "org/repo", "project": "p", "label": "p", "known": true, "entries": entries, "pr_tasks": pr_tasks}]})


func entry(number: int, task_id: String = "", evaluation: String = "") -> Dictionary:
	return {"number": number, "position": number, "state": "AWAITING_CHECKS", "task_id": task_id, "evaluation": evaluation}


func evaluation(world: World, id: String, task: String, phase: String, born: float = 0.0) -> Bodies.Evaluation:
	world.time = born
	world.apply(Effects.EvaluationChanged.new(id, phase, "", task))
	return world.evaluations[id]


func scene() -> Dictionary:
	var world := World.new()
	world.worker_body("w1")
	world.worker_body("w2")
	var e1 := evaluation(world, "e1", "task-1", "building", 1.0)
	e1.electron.host = World.worker_host("w1")
	var e2 := evaluation(world, "e2", "other-task", "completed", 2.0)
	var e3 := evaluation(world, "e3", "task-1", "building", 3.0)
	e3.electron.host = World.worker_host("w2")
	evaluation(world, "e4", "unrelated", "building", 4.0)
	var fleet := queue_snapshot([entry(7, "task-1")], {"7": {"task": "pr-7", "task_id": "task-1", "evaluation": "e2"}},
		[{"id": "1", "name": "Nix Build - a.drv", "node": "x86-0", "state": "running", "evaluations": [{"id": "e1", "build": "b1", "name": "a"}]}])
	var build_links := BuildLinks.new()
	build_links.observe(fleet, {"e1": true, "e2": true, "e3": true, "e4": true}, 0.0)
	var queues := QueueBodies.new()
	queues.place(fleet.queues, 0.0)
	return {"world": world, "fleet": fleet, "build_links": build_links, "queues": queues}


func keys(links: PrLinks) -> Array:
	return links.active().map(func(link: PrLinks.Link) -> String: return link.key())


func step(links: PrLinks, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		links.update(dt)


func test_a_queued_pull_request_links_to_its_tasks_evaluations_their_workers_and_hosts() -> void:
	var s := scene()
	var links := PrLinks.new()
	links.observe(s["queues"], s["fleet"], s["world"], s["build_links"], 0.0)
	equal(keys(links), ["org/repo#7|evaluation|e1", "org/repo#7|evaluation|e2", "org/repo#7|evaluation|e3", "org/repo#7|moon|x86-0", "org/repo#7|worker|w1", "org/repo#7|worker|w2"],
		"the task's evaluations, the one pr_tasks names, their workers and the host with a running job; nothing for the unrelated evaluation")
	check(links.links["org/repo#7|evaluation|e1"].live and links.links["org/repo#7|worker|w1"].live and links.links["org/repo#7|moon|x86-0"].live, "running activity is live")
	check(not links.links["org/repo#7|evaluation|e2"].live, "a finished evaluation lingering is idle")
	equal(links.of_ship("org/repo#7").size(), 6)
	equal(links.of_ship("org/repo#8").size(), 0)


func test_the_evaluations_of_a_pull_request_are_the_entrys_own_then_the_feeds_then_its_tasks_by_birth() -> void:
	var s := scene()
	var world: World = s["world"]
	equal(Array(PrLinks.evaluations_of(7, entry(7, "task-1", "e3"), {"7": {"task_id": "", "evaluation": "e2"}}, world)), ["e3", "e2", "e1"], "the entry's own first, the feed's next, the task's by birth")
	equal(Array(PrLinks.evaluations_of(7, entry(7, "", "missing"), {}, world)), [], "an evaluation the world has no body for is left out")
	equal(Array(PrLinks.evaluations_of(7, entry(7), {"7": {"task_id": "task-1"}}, world)), ["e1", "e3"], "the task from pr_tasks alone")


func test_a_pull_request_without_activity_has_no_link() -> void:
	var s := scene()
	var fleet := queue_snapshot([entry(9, "task-9")], {})
	var queues := QueueBodies.new()
	queues.place(fleet.queues, 0.0)
	var links := PrLinks.new()
	links.observe(queues, fleet, s["world"], s["build_links"], 0.0)
	equal(links.count(), 0)


func test_links_fade_in_and_out_and_a_leaving_ship_takes_its_lines() -> void:
	var s := scene()
	var links := PrLinks.new()
	links.observe(s["queues"], s["fleet"], s["world"], s["build_links"], 0.0)
	step(links, 0.1)
	var link: PrLinks.Link = links.links["org/repo#7|evaluation|e1"]
	check(link.alpha > 0.0 and link.alpha < 1.0, "fading in")
	step(links, PrLinks.FADE_IN)
	equal(link.alpha, 1.0)
	var queues: QueueBodies = s["queues"]
	queues.ship_of("org/repo#7")["ship"].fate = "warp"
	links.observe(queues, s["fleet"], s["world"], s["build_links"], 1.0)
	equal(links.count(), 0, "a leaving ship has no live link")
	check(link.gone and link.alpha == 1.0, "fading out from full")
	step(links, 0.2)
	check(link.alpha < 1.0 and links.links.has("org/repo#7|evaluation|e1"), "still fading")
	links.settle()
	equal(links.links.size(), 0, "settle ends the fade")


func test_a_finished_evaluations_builds_and_workers_are_not_activity() -> void:
	var world := World.new()
	world.worker_body("w1")
	var e := evaluation(world, "e1", "task-1", "completed")
	e.electron.host = World.worker_host("w1")
	var targets := PrLinks.targets_of(e, world, null)
	equal(targets, [{"kind": "evaluation", "target": "e1", "live": false}], "only the idle evaluation itself")

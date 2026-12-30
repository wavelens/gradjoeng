# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## The merge queues: a colour per queue, each evaluation's place in its queue as a tag, and the
## one wormhole that opens for a merge, takes the evaluation and closes.

const FRAME := 1.0 / 60.0


func queue(repo: String, numbers: Array, left: Array = []) -> Dictionary:
	var entries := []
	for index in numbers.size():
		entries.append({"number": numbers[index], "position": index + 1, "state": "QUEUED", "title": "change %d" % numbers[index], "evaluation": "%s-e%d" % [repo.get_file(), numbers[index]]})
	return {"repo": repo, "project": repo.get_file(), "label": repo.get_file(), "branch": "main", "entries": entries, "total": entries.size(), "known": true, "left": left}


func gone(repo: String, number: int, merged: bool) -> Dictionary:
	return {"number": number, "merged": merged, "pr_state": "merged" if merged else "closed", "evaluation": "%s-e%d" % [repo.get_file(), number]}


func world_with(evaluations: Array) -> World:
	var world := World.new()
	for id in evaluations:
		world.apply(Effects.EvaluationChanged.new(id, "building", id))
	for frame in 60:
		world.update(0.05)
	return world


func fleet(queues: Array) -> Fleet:
	return Fleet.parse({"polled_at": "2026-01-02T03:00:00Z", "merge_queues": queues})


func test_every_queue_has_a_colour_of_its_own_from_its_name() -> void:
	for count in [1, 2, 4, 7]:
		var repos := range(count).map(func(index: int) -> String: return "org-%d/repo-%d" % [index, index])
		var colors := MergeQueues.assign(repos)
		equal(colors.size(), count)
		var distinct := {}
		for repo in colors:
			distinct[colors[repo]] = true
			check(MergeQueues.PALETTE.has(colors[repo]), "from the palette")
		equal(distinct.size(), count, "%d queues, %d colours" % [count, count])
	var first := MergeQueues.assign(["org-a/repo-a", "org-b/repo-b"])
	equal(MergeQueues.assign(["org-b/repo-b", "org-a/repo-a"]), first, "the same whatever order the feed lists them in")
	equal(MergeQueues.assign(["org-a/repo-a"])["org-a/repo-a"], MergeQueues.PALETTE[absi(hash("org-a/repo-a")) % MergeQueues.PALETTE.size()], "a queue alone wears the colour its name names, on every run")


func test_an_evaluation_wears_its_place_in_its_queue_counted_per_queue() -> void:
	var world := world_with(["repo-a-e11", "repo-a-e12", "repo-b-e21", "loose"])
	var queues := MergeQueues.new()
	var snapshot := fleet([queue("org-a/repo-a", [11, 12]), queue("org-b/repo-b", [21])])
	queues.observe(snapshot.queues, world, 0.0)
	equal([queues.tags["repo-a-e11"]["position"], queues.tags["repo-a-e12"]["position"], queues.tags["repo-b-e21"]["position"]], [1, 2, 1], "each queue has its own 1")
	equal(queues.tags["repo-a-e11"]["color"], queues.colors["org-a/repo-a"], "in its queue's colour")
	check(queues.tags["repo-a-e11"]["color"] != queues.tags["repo-b-e21"]["color"], "two queues, two colours")
	check(not queues.tags.has("loose"), "an evaluation in no queue wears no tag")
	queues.observe(fleet([queue("org-a/repo-a", [12, 11]), queue("org-b/repo-b", [21])]).queues, world, 1.0)
	equal([queues.tags["repo-a-e11"]["position"], queues.tags["repo-a-e12"]["position"]], [2, 1], "the tags follow the queue's order")
	queues.observe(fleet([queue("org-a/repo-a", [])]).queues, world, 2.0)
	equal(queues.tags, {}, "an idle queue tags nothing")
	equal(queues.phase(), MergeQueues.DORMANT, "and its wormhole stays shut")
	var rows := TreeLayout.rows(world, snapshot, null, 100)
	var badges := {}
	for row in rows:
		if row.has("badge"):
			badges[row["id"]] = [row["badge"]["text"], row["badge"]["color"]]
	equal(badges.keys().size(), 3, "the tree's rows carry the same places as badges")
	equal(badges["repo-a-e12"], ["2", MergeQueues.assign(["org-a/repo-a", "org-b/repo-b"])["org-a/repo-a"]])


func run(queues: MergeQueues, world: World, seconds: float) -> Array:
	var seen := []
	for frame in ceili(seconds / FRAME):
		world.update(FRAME)
		queues.update(FRAME, world)
		var phase := queues.phase()
		if seen.is_empty() or seen[-1] != phase:
			seen.append(phase)
	return seen


func test_a_merge_opens_the_wormhole_takes_the_evaluation_and_closes() -> void:
	var world := world_with(["repo-a-e11", "repo-a-e12"])
	var queues := MergeQueues.new()
	queues.observe(fleet([queue("org-a/repo-a", [11, 12])]).queues, world, 0.0)
	equal([queues.phase(), queues.open], [MergeQueues.DORMANT, 0.0], "nothing merging: no wormhole")
	var merged := fleet([queue("org-a/repo-a", [12], [gone("org-a/repo-a", 11, true)])])
	queues.observe(merged.queues, world, 1.0)
	queues.observe(merged.queues, world, 2.0)
	equal(queues.waiting.size(), 1, "a departure the feed repeats is one passage")
	var widest := 0.0
	var before := 0.0
	queues.update(FRAME, world)
	equal([queues.phase(), queues.serving.repo, queues.tint], ["opening", "org-a/repo-a", queues.colors["org-a/repo-a"]], "it opens as that queue's, in its colour")
	near(queues.flare, 1.0, 0.05, "with one flare")
	check(not world.evaluations["repo-a-e11"].entering, "the evaluation waits for the mouth")
	for frame in ceili(MergeQueues.OPENING / FRAME) + 2:
		before = queues.bloom()
		world.update(FRAME)
		queues.update(FRAME, world)
		widest = maxf(widest, absf(queues.bloom() - before))
	check(widest < 0.03, "the mouth blooms by small steps: %.3f at most in a frame" % widest)
	equal(queues.phase(), "open")
	check(world.evaluations["repo-a-e11"].entering, "the pull request's evaluation goes in")
	equal(world.evaluations["repo-a-e11"].electron.host, World.WORMHOLE)
	near(queues.flare, 0.0, 0.02, "the flare is over by then")
	var seen := run(queues, world, MergeQueues.PASSAGE + MergeQueues.CLOSING + 0.5)
	equal(seen, ["open", "closing", MergeQueues.DORMANT], "then it folds shut")
	check(not world.evaluations.has("repo-a-e11"), "and the evaluation is gone into it")
	check(world.evaluations.has("repo-a-e12"), "the next in line is untouched")
	near(world.wormhole_position().y, -world.wormhole_goal(), 0.05, "beneath the system, as deep as the world asks")
	check(world.wormhole_position().x == 0.0 and world.wormhole_position().z == 0.0, "centred under the sun")
	var tilt := World.VIEW_PITCH
	var mouth_top := world.wormhole_goal() * cos(tilt) - MergeQueues.MOUTH * sin(tilt)
	check(mouth_top > world.band_goal() * sin(tilt) * MergeQueues.NEAR_SWELL, "seen below the system's near edge from the resting tilt, its whole mouth: %.1f against %.1f" % [mouth_top, world.band_goal() * sin(tilt)])
	check(MergeQueues.MOUTH >= 3.0 * World.SUN_RADIUS, "and several suns wide when open")


func test_a_drop_turns_the_evaluation_back_and_opens_nothing() -> void:
	var world := world_with(["repo-a-e11"])
	var queues := MergeQueues.new()
	world.evaluations["repo-a-e11"].flash = 0.0
	queues.observe(fleet([queue("org-a/repo-a", [], [gone("org-a/repo-a", 11, false)])]).queues, world, 0.0)
	equal([queues.waiting.size(), queues.phase()], [0, MergeQueues.DORMANT], "a dropped pull request opens no wormhole")
	equal(world.evaluations["repo-a-e11"].flash, 1.0, "its evaluation flashes")
	check(not world.evaluations["repo-a-e11"].entering and world.evaluations["repo-a-e11"].electron.host == World.SERVER, "and stays in its lane")


func test_two_queues_merging_at_once_share_the_one_wormhole_one_after_the_other() -> void:
	var world := world_with(["repo-a-e11", "repo-b-e21", "repo-c-e31", "repo-d-e41"])
	var queues := MergeQueues.new()
	var repos := ["org-a/repo-a", "org-b/repo-b", "org-c/repo-c", "org-d/repo-d"]
	queues.observe(fleet([queue(repos[0], [], [gone(repos[0], 11, true)]), queue(repos[1], [], [gone(repos[1], 21, true)]), queue(repos[2], [31]), queue(repos[3], [41])]).queues, world, 0.0)
	equal(queues.colors.size(), 4, "four queues")
	equal(queues.waiting.size(), 2, "two of them merging")
	var served := []
	var tints := []
	var closed_between := false
	var most_open := 0
	for frame in ceili((MergeQueues.OPENING + 2.0 * MergeQueues.PASSAGE + MergeQueues.CLOSING + 1.0) / FRAME):
		world.update(FRAME)
		queues.update(FRAME, world)
		if queues.serving and (served.is_empty() or served[-1] != queues.serving.repo):
			served.append(queues.serving.repo)
		if queues.serving and queues.open >= 1.0 and queues.tint.is_equal_approx(queues.serving.color) and (tints.is_empty() or tints[-1] != queues.serving.color):
			tints.append(queues.serving.color)
		if served.size() == 1 and queues.waiting.is_empty() == false and queues.open < 1.0 and queues.serving == null:
			closed_between = true
		most_open = maxi(most_open, int(queues.serving != null))
	equal(served, [repos[0], repos[1]], "served in the order they came, one at a time")
	equal(tints, [queues.colors[repos[0]], queues.colors[repos[1]]], "the tint crosses from the first queue's colour to the second's")
	check(not closed_between, "it stays open between the two")
	equal(most_open, 1, "never two mouths: one passage is served at a time")
	equal(queues.phase(), MergeQueues.DORMANT, "and it closes after the last")
	check(not world.evaluations.has("repo-a-e11") and not world.evaluations.has("repo-b-e21"), "both went in")
	check(world.evaluations.has("repo-c-e31") and world.evaluations.has("repo-d-e41"), "the other queues' pull requests stay")


func test_the_tag_is_drawn_in_the_queues_colour_and_outranks_names() -> void:
	var world := world_with(["repo-a-e11", "repo-a-e12", "loose"])
	var queues := MergeQueues.new()
	queues.observe(fleet([queue("org-a/repo-a", [11, 12])]).queues, world, 0.0)
	var view := WorldView.new()
	view._ready()
	view.merge_queues = queues
	view.draw(world, Vector3(0, 60, 90))
	var tags := view.labels._asked.filter(func(ask: Dictionary) -> bool: return str(ask["key"]).begins_with("tag:"))
	equal(tags.map(func(ask: Dictionary) -> String: return ask["text"]), ["1", "2"], "a tag per queued evaluation, none for the others")
	check(tags.all(func(ask: Dictionary) -> bool: return ask["rank"] == LabelPool.RANK_TAG and ask["rank"] > LabelPool.RANK_BODY), "a tag outranks every name when room is short")
	var color: Color = queues.colors["org-a/repo-a"]
	check(Color(tags[0]["color"].r, tags[0]["color"].g, tags[0]["color"].b).is_equal_approx(WorldView.TAG_INK), "dark digits")
	check(WorldView.TAG_TEXT >= 2.0, "at a readable size on screen")
	check(view.tag_of("repo-a-e11")["color"].is_equal_approx(color), "on a chip of the queue's colour")
	equal(view.tag_of("loose"), {})
	for swatch in MergeQueues.PALETTE:
		var shown := WorldView.chip_color(swatch, false)
		check(shown.r <= swatch.r and shown.g <= swatch.g and shown.b <= swatch.b, "a chip is written darker than its colour for the scene's exposure")
		check(shown.s >= swatch.s - 0.01, "and no less saturated, so it does not wash out to white: %.2f against %.2f" % [shown.s, swatch.s])
		equal(WorldView.chip_color(swatch, true), swatch, "in the tree it is the colour itself")
	check(not view.wormhole.visible, "the wormhole is not drawn while dormant")
	queues.merge("org-a/repo-a", 11, "repo-a-e11")
	for frame in 30:
		queues.update(FRAME, world)
	view.draw(world, Vector3(0, 60, 90))
	check(view.wormhole.visible, "and shows as it opens")
	view.free()

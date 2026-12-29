# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func job(id: String, node: String, evaluations: Array, state: String = "running") -> Dictionary:
	return {"id": id, "name": "Nix Build - %s-thing.drv" % id, "node": node, "state": state, "evaluations": evaluations}


func snapshot(jobs: Array) -> Fleet:
	return Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}, {"name": "x86-1", "arch": "x86_64"}, {"name": "arm-0", "arch": "aarch64"}], "jobs": jobs})


func step(links: BuildLinks, seconds: float, dt: float = 0.05) -> void:
	for i in ceili(seconds / dt):
		links.update(dt)


func keys(links: BuildLinks) -> Array:
	return links.active().map(func(link: BuildLinks.Link) -> String: return link.key())


func test_settle_ends_every_fade_now() -> void:
	var links := BuildLinks.new()
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "a"}]), job("2", "x86-1", [{"id": "e1", "build": "b2", "name": "b"}])]), {"e1": true}, 0.0)
	step(links, BuildLinks.FADE_IN)
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "a"}]), job("3", "arm-0", [{"id": "e1", "build": "b3", "name": "c"}])]), {"e1": true}, 1.0)
	step(links, 0.1)
	check(links.links["e1|x86-1"].gone and links.links["e1|x86-1"].alpha > 0.0, "a link fading out")
	check(links.links["e1|arm-0"].alpha < 1.0, "a link fading in")
	links.settle()
	equal(keys(links), ["e1|arm-0", "e1|x86-0"], "the fading-out link is gone")
	check(not links.links.has("e1|x86-1"))
	equal([links.links["e1|arm-0"].alpha, links.links["e1|x86-0"].alpha], [1.0, 1.0], "the rest are lit")


func test_the_pairs_are_the_running_jobs_evaluations_the_view_knows_by_node() -> void:
	var fleet := snapshot([
		job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}, {"id": "e2", "build": "b1", "name": "hello-1.0", "shared": true}]),
		job("2", "x86-0", [{"id": "e1", "build": "b2", "name": "zlib-1.3", "shared": true}]),
		job("3", "arm-0", [{"id": "e1", "build": "b3", "name": "hello-1.0"}]),
		job("4", "x86-1", [{"id": "e9", "build": "b4", "name": "unknown-1.0"}]),
		job("5", "", [{"id": "e1", "build": "b5", "name": "nowhere-1.0"}]),
		job("6", "x86-1", [{"id": "e1", "build": "b6", "name": "later-1.0"}], "pending"),
		job("7", "x86-1", [])])
	var pairs := BuildLinks.pairs_of(fleet, {"e1": true, "e2": true})
	var found := pairs.keys()
	found.sort()
	equal(found, ["e1|arm-0", "e1|x86-0", "e2|x86-0"], "a pending job, a job without a node, an evaluation without a body and a job without evaluations make no pair")
	equal(pairs["e1|x86-0"]["jobs"], ["1", "2"], "two jobs on one node for one evaluation share its link")
	equal(pairs["e1|x86-0"]["builds"], ["hello-1.0", "zlib-1.3"])
	equal([pairs["e1|x86-0"]["shared"], pairs["e2|x86-0"]["shared"], pairs["e1|arm-0"]["shared"]], [false, true, false], "a link is shared only when every job builds a shared build")
	equal(BuildLinks.pairs_of(fleet, {}), {}, "no bodies, no pairs")
	equal(BuildLinks.pairs_of(null, {"e1": true}), {}, "no fleet, no pairs")
	equal(BuildLinks.key_of("e1", "x86-0"), "e1|x86-0")


func test_a_link_fades_in_while_its_job_runs_and_out_once_it_ends() -> void:
	var links := BuildLinks.new()
	var known := {"e1": true, "e2": true}
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}])]), known, 10.0)
	equal(keys(links), ["e1|x86-0"])
	var link: BuildLinks.Link = links.links["e1|x86-0"]
	equal([link.alpha, link.born, link.gone], [0.0, 10.0, false], "born dark, fading in")
	step(links, BuildLinks.FADE_IN + 0.2)
	near(link.alpha, 1.0, 1e-6, "lit after FADE_IN")
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}], "completing")]), known, 20.0)
	check(link.gone, "the job no longer runs: the link goes")
	equal(links.count(), 0, "a going link is not active")
	step(links, BuildLinks.FADE_OUT / 2.0)
	check(link.alpha > 0.0 and link.alpha < 1.0, "fading out: %s" % link.alpha)
	check(links.links.has("e1|x86-0"), "still drawn while it fades")
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}])]), known, 21.0)
	check(not link.gone, "the job is back before the link left: the same link returns")
	step(links, BuildLinks.FADE_IN + 0.2)
	near(link.alpha, 1.0, 1e-6)
	links.observe(snapshot([]), known, 30.0)
	step(links, BuildLinks.FADE_OUT + 0.2)
	check(not links.links.has("e1|x86-0"), "dark: the link leaves")
	links.observe(snapshot([job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}])]), {}, 40.0)
	equal(links.count(), 0, "an evaluation the view has no body for (it finished and retired) gets no link")


func test_several_evaluations_on_one_node_and_one_evaluation_on_several_nodes() -> void:
	var links := BuildLinks.new()
	var known := {"e1": true, "e2": true, "e3": true}
	links.observe(snapshot([
		job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "hello-1.0"}, {"id": "e2", "build": "b1", "name": "hello-1.0", "shared": true}, {"id": "e3", "build": "b7", "name": "other-1.0", "shared": true}]),
		job("2", "arm-0", [{"id": "e1", "build": "b2", "name": "hello-1.0"}]),
		job("3", "x86-1", [{"id": "e1", "build": "b3", "name": "zlib-1.3", "shared": true}])]), known, 0.0)
	equal(links.count(), 5)
	equal(links.nodes_of("e1"), PackedStringArray(["arm-0", "x86-0", "x86-1"]), "one evaluation on three nodes, in natural order")
	equal(links.evaluations_of("x86-0"), PackedStringArray(["e1", "e2", "e3"]), "three evaluations on one node")
	equal(links.of_node("arm-0").map(func(link: BuildLinks.Link) -> String: return link.evaluation), ["e1"])
	equal(links.of_evaluation("e2").map(func(link: BuildLinks.Link) -> bool: return link.shared), [true], "e2 only shares e1's build")
	equal(links.of_evaluation("e1").map(func(link: BuildLinks.Link) -> bool: return link.shared), [false, false, true])
	links.observe(snapshot([job("2", "arm-0", [{"id": "e1", "build": "b2", "name": "hello-1.0"}])]), known, 1.0)
	equal(keys(links), ["e1|arm-0"], "the x86 jobs ended: only the arm link stays live")
	equal(links.nodes_of("e2"), PackedStringArray(), "and e2 has none")


func test_what_is_lit_lights_its_links_and_marks_the_far_ends() -> void:
	var links := BuildLinks.new()
	links.observe(snapshot([
		job("1", "x86-0", [{"id": "e1", "build": "b1", "name": "a"}, {"id": "e2", "build": "b1", "name": "a", "shared": true}]),
		job("2", "arm-0", [{"id": "e1", "build": "b2", "name": "b"}])]), {"e1": true, "e2": true}, 0.0)
	check(not links.any_lit(), "nothing lit at rest")
	links.light(["e1"], [])
	equal([links.lit(links.links["e1|x86-0"]), links.lit(links.links["e1|arm-0"]), links.lit(links.links["e2|x86-0"])], [true, true, false], "a lit evaluation lights its own links")
	equal(links.marked_nodes(), {"x86-0": true, "arm-0": true}, "and marks the nodes at their far ends")
	equal(links.marked_evaluations(), {})
	links.light([], ["x86-0"])
	equal([links.lit(links.links["e1|x86-0"]), links.lit(links.links["e2|x86-0"]), links.lit(links.links["e1|arm-0"])], [true, true, false], "a lit node lights every evaluation's link to it")
	equal(links.marked_evaluations(), {"e1": true, "e2": true}, "and marks those evaluations")
	check(links.any_lit())
	links.light(["", "e9"], [""])
	check(not links.any_lit(), "empty names and unknown bodies light nothing")
	links.light([], [])
	equal([links.lit_evaluations, links.lit_nodes], [{}, {}])

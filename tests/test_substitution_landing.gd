# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func fx_of(world: World, type: Variant) -> Array:
	return world.fx.filter(func(effect: Variant) -> bool: return is_instance_of(effect, type))


func row(host := "", system := "", source := "cache.nixos.org", kind := "upstream") -> Fleet.Substitution:
	var result := Fleet.Substitution.new()
	result.build = "d1"
	result.name = "hello-2.12"
	result.source = source
	result.kind = kind
	result.host = host
	result.system = system
	return result


func fleet(jobs: Array = []) -> Fleet:
	return Fleet.parse({"nodes": [{"name": "x86-0", "arch": "x86_64"}, {"name": "x86-1", "arch": "x86_64"}, {"name": "arm-0", "arch": "aarch64"}], "jobs": jobs})


func job(id: String, node: String, evaluation: String) -> Dictionary:
	return {"id": id, "name": "Nix Build - %s.drv" % id, "state": "running", "node": node, "evaluations": [{"id": evaluation, "build": "b" + id, "name": "thing-" + id}]}


func moons_of(p_fleet: Fleet) -> FleetMoons:
	var moons := FleetMoons.new()
	moons.observe(p_fleet, 0.0)
	moons.update(0.05)
	return moons


func links_of(p_fleet: Fleet, evaluations: Array) -> BuildLinks:
	var links := BuildLinks.new()
	var known := {}
	for id in evaluations:
		known[id] = true
	links.observe(p_fleet, known, 0.0)
	links.update(BuildLinks.FADE_IN)
	return links


func evaluation(world: World, id: String = "e1") -> Bodies.Evaluation:
	world.apply(Effects.EvaluationChanged.new(id, "queued"))
	return world.evaluations[id]


func test_the_host_the_feed_names_takes_the_download() -> void:
	var world := World.new()
	var e1 := evaluation(world)
	var moons := moons_of(fleet())
	equal(SubstitutionLanding.resolve(row("x86-1"), e1, world.workers, moons, BuildLinks.new()), {"kind": "moon", "id": "x86-1"})
	equal(SubstitutionLanding.resolve(row("x86-9"), e1, world.workers, moons, BuildLinks.new()), {"kind": "build", "id": ""}, "a host the view has no moon for: not there")
	moons.moons["x86-1"].gone = true
	equal(SubstitutionLanding.resolve(row("x86-1"), e1, world.workers, moons, BuildLinks.new()), {"kind": "build", "id": ""}, "a moon on its way out takes nothing")
	equal(SubstitutionLanding.resolve(row("x86-1"), e1, world.workers, null, null), {"kind": "build", "id": ""}, "no fleet feed, no moons")


func test_without_a_host_the_download_goes_to_the_host_building_for_the_evaluation_of_the_paths_system() -> void:
	var world := World.new()
	var e1 := evaluation(world)
	var both := fleet([job("1", "x86-0", "e1"), job("2", "arm-0", "e1"), job("3", "x86-1", "e2")])
	var moons := moons_of(both)
	var links := links_of(both, ["e1", "e2"])
	equal(SubstitutionLanding.resolve(row("", "aarch64-linux"), e1, world.workers, moons, links), {"kind": "moon", "id": "arm-0"}, "an aarch64 path lands on the arm host")
	equal(SubstitutionLanding.resolve(row("", "x86_64-linux"), e1, world.workers, moons, links), {"kind": "moon", "id": "x86-0"}, "an x86 path on the x86 host building for e1, not e2's")
	equal(SubstitutionLanding.resolve(row("", "x86_64-darwin"), e1, world.workers, moons, links), {"kind": "moon", "id": "x86-0"}, "the pool is the architecture's")
	equal(SubstitutionLanding.resolve(row("", "riscv64-linux"), e1, world.workers, moons, links), {"kind": "build", "id": ""}, "no host of that architecture builds for it: the dot")
	equal(SubstitutionLanding.resolve(row("", ""), e1, world.workers, moons, links), {"kind": "build", "id": ""}, "two hosts of different pools and no system: nothing to choose by, the dot")
	equal(SubstitutionLanding.resolve(null, e1, world.workers, moons, links), {"kind": "build", "id": ""}, "a build the feed never named: the same")
	var one := fleet([job("1", "x86-0", "e1")])
	equal(SubstitutionLanding.resolve(row("", ""), e1, world.workers, moons_of(one), links_of(one, ["e1"])), {"kind": "moon", "id": "x86-0"}, "the only host building for it takes it without a system")
	var two := fleet([job("1", "x86-1", "e1"), job("2", "x86-0", "e1")])
	equal(SubstitutionLanding.resolve(row("", "x86_64-linux"), e1, world.workers, moons_of(two), links_of(two, ["e1"])), {"kind": "moon", "id": "x86-0"}, "two hosts of the pool: the first by name")


func test_with_nothing_building_for_it_yet_the_worker_evaluating_it_takes_the_download() -> void:
	var world := World.new()
	var e1 := evaluation(world)
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320, "eval:e1"))
	equal(e1.primary_worker, "w1", "the worker whose messages carry the evaluation's job")
	var moons := moons_of(fleet())
	equal(SubstitutionLanding.resolve(row(), e1, world.workers, moons, BuildLinks.new()), {"kind": "worker", "id": "w1"})
	equal(SubstitutionLanding.resolve(row(), e1, world.workers, null, null), {"kind": "worker", "id": "w1"}, "without a fleet feed too")
	var built := fleet([job("1", "x86-0", "e1")])
	equal(SubstitutionLanding.resolve(row(), e1, world.workers, moons_of(built), links_of(built, ["e1"])), {"kind": "moon", "id": "x86-0"}, "once a host builds for it, that host")
	var other := World.new()
	equal(SubstitutionLanding.resolve(row(), evaluation(other), other.workers, null, null), {"kind": "build", "id": ""}, "no worker known: the dot")


func test_the_streak_flies_to_the_host_which_bursts_and_counts_it_and_the_dot_shows_at_the_evaluation() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued"))
	var built := fleet([job("1", "arm-0", "e1"), job("2", "x86-0", "e1")])
	world.moons = moons_of(built)
	world.links = links_of(built, ["e1"])
	world.observe_substitutions([row("", "aarch64-linux")])
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted", "d1"))
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	var comet: Comet = fx_of(world, Comet)[0]
	var moon: FleetMoons.Moon = world.moons.moons["arm-0"]
	equal(comet.source.call(), world.substituters.entries["cache.nixos.org"].position, "from the named source")
	equal(comet.target.call(), moon.position, "to the arm host's store")
	check(not build.visible, "the dot waits for the landing")
	moon.flash = 0.0
	world.update(comet.duration + 0.01)
	check(build.visible, "the dot shows at its evaluation once the path landed")
	equal([moon.flash, moon.landed], [1.0, 1], "the host's ring bursts and it counts the landing")
	check(not fx_of(world, Spark).is_empty(), "sparks at the host")
	equal(world.substitutions, {"upstream": 1})
	equal(TreeLayout.moon_facts(moon, true, 1), "other · 1 job · arm · for 1 evaluation · 1 fetched")


func test_the_streak_flies_to_the_worker_while_nothing_builds_for_the_evaluation() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued"))
	world.apply(Effects.WorkerMessage.new("w1", true, "assign_job", 320, "eval:e1"))
	world.apply(Effects.CacheStored.new("c1"))
	world.moons = moons_of(fleet())
	world.links = BuildLinks.new()
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted"))
	var comet: Comet = fx_of(world, Comet)[0]
	var worker: Bodies.Worker = world.workers["w1"]
	equal(comet.target.call(), worker.position, "to the worker's store")
	worker.heat = 0.0
	world.update(comet.duration + 0.01)
	equal(worker.heat, 1.0, "the worker heats as the path lands")
	check(world.evaluations["e1"].builds["b1"].visible)


func test_without_moons_or_a_worker_the_streak_lands_on_the_dot_as_before() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "queued"))
	world.apply(Effects.CacheStored.new("c1"))
	world.fx.clear()
	world.apply(Effects.BuildChanged.new("b1", "e1", "substituted"))
	var build: Bodies.Build = world.evaluations["e1"].builds["b1"]
	var comet: Comet = fx_of(world, Comet)[0]
	equal(comet.target.call(), build.position)
	world.update(comet.duration + 0.01)
	check(build.visible)

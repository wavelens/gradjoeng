# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite
## An evaluation is named by what it builds (EvaluationNaming, EvaluationDetails).


func test_attributes_lose_their_family_and_system_but_a_whole_family_keeps_its_name() -> void:
	equal(EvaluationNaming.short_attr("packages.x86_64-linux.hello"), "hello")
	equal(EvaluationNaming.short_attr("apps.aarch64-darwin.ci-web-image"), "ci-web-image")
	equal(EvaluationNaming.short_attr("apps.x86_64-linux.ci-*"), "ci-*")
	equal(EvaluationNaming.short_attr("packages.x86_64-linux.*"), "packages.*")
	equal(EvaluationNaming.short_attr("checks.x86_64-linux.lint.rust"), "lint.rust")
	equal(EvaluationNaming.short_attr("hello"), "hello")
	equal(EvaluationNaming.short_attr(" x86_64-linux.hello "), "x86_64-linux.hello", "no family: untouched")


func test_the_attributes_come_from_the_wildcard_else_the_entry_points_without_exclusions_or_repeats() -> void:
	equal(Array(EvaluationNaming.attrs_of("apps.x86_64-linux.ci-*,!apps.x86_64-linux.ci-smoke-test,apps.aarch64-linux.ci-web-image", PackedStringArray(["apps.x86_64-linux.ci-a"]))), ["ci-*", "ci-web-image"])
	equal(Array(EvaluationNaming.attrs_of("", PackedStringArray(["packages.x86_64-linux.a", "packages.aarch64-linux.a", "packages.x86_64-linux.b"]))), ["a", "b"])
	equal(Array(EvaluationNaming.attrs_of("!packages.x86_64-linux.a", PackedStringArray())), [])


func test_the_label_is_the_attributes_or_the_tasks_kind_with_the_short_id() -> void:
	equal(EvaluationNaming.label_of(PackedStringArray(["ci-portal-e2e"]), "build-request", "4f1e2d3c-770a"), "ci-portal-e2e")
	equal(EvaluationNaming.label_of(PackedStringArray(["packages.*", "ci-*"]), "shop-pr-4242", "5a6b7c8d-9b23"), "packages.* · ci-*")
	equal(EvaluationNaming.label_of(PackedStringArray(["a", "b", "c", "d"]), "", "01a2"), "a · b +2")
	equal(EvaluationNaming.label_of(PackedStringArray(), "build-request", "4f1e2d3c-770a-71a9"), "request 4f1e2d3c", "never the bare task name, and the catch-all task's kind says nothing")
	equal(EvaluationNaming.label_of(PackedStringArray(), "build-request", "4f1e2d3c-770a-71a9", "shop @ 9f1c2d3"), "shop @ 9f1c2d3", "its source names it better than its id")
	equal(EvaluationNaming.label_of(PackedStringArray(), "shop-pr-4242", "4f1e2d3c-770a-71a9"), "shop pr 4242 4f1e2d3c")
	equal(EvaluationNaming.label_of(PackedStringArray(), "", "4f1e2d3c-770a-71a9"), "evaluation 4f1e2d3c")


func test_the_tag_is_the_short_display_name_else_the_task_as_words() -> void:
	equal(EvaluationNaming.tag_of("build-request", "Build Requests"), "", "the catch-all task is no tag: every request carries it")
	equal(EvaluationNaming.tag_of("", "Build Requests"), "")
	equal(EvaluationNaming.tag_of("shop-ci", "Shop CI"), "Shop CI")
	equal(EvaluationNaming.tag_of("shop-pr-4242", "PR 4242 - chore tidy the widget list"), "shop pr 4242")
	equal(EvaluationNaming.tag_of("", ""), "")
	equal(EvaluationNaming.tag_of("", "A display name that runs long"), "A display name tha")


func test_the_source_is_the_repository_and_the_commit_but_never_a_store_path() -> void:
	equal(EvaluationNaming.source_of("git://example.invalid/shop", "9f1c2d3e4b5a69788a9bacbdcedfe0f1a2b3c4d5"), "shop @ 9f1c2d3")
	equal(EvaluationNaming.source_of("/nix/store/abcdefghijklmnopqrstuvwxyz012345-source", "c0ffee1234ab"), "c0ffee1")
	equal(EvaluationNaming.source_of("https://example.invalid/org/repo.git", ""), "repo")
	equal(EvaluationNaming.source_of("", ""), "")


func page(wildcard: String, points: Array, task: String = "build-request", display: String = "Build Requests") -> Dictionary:
	return {"id": "4f1e2d3c-770a-71a9-9463-5b4a32e5a9e3", "task_name": task, "task_display_name": display, "wildcard": wildcard,
		"entry_points": points.map(func(attr: String) -> Dictionary: return {"id": "ep", "eval": attr, "build_status": "Completed"}),
		"repository": "git://example.invalid/shop", "commit": "9f1c2d3e4b5a69788a9bacbdcedfe0f1a2b3c4d5"}


func test_the_api_page_becomes_a_description() -> void:
	var effects := EvaluationDetails.described("4f1e2d3c", page("apps.x86_64-linux.ci-portal-e2e", ["apps.x86_64-linux.ci-portal-e2e"]))
	equal(effects.size(), 1)
	var described: Effects.EvaluationDescribed = effects[0]
	equal([described.evaluation_id, described.task_name, described.task_display, Array(described.attrs), described.repository, described.commit.left(7)],
		["4f1e2d3c", "build-request", "Build Requests", ["ci-portal-e2e"], "git://example.invalid/shop", "9f1c2d3"])
	equal(EvaluationDetails.described("x", null), [], "no page, no effect")
	equal(EvaluationDetails.described("x", {"entry_points": "no"}).size(), 1, "a page without entry points still describes")
	equal(EvaluationDetails.id_of("api/v1/evals/4f1e2d3c"), "4f1e2d3c")


func test_the_description_names_the_evaluation_in_the_world_the_list_and_the_card() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("e1", "building", "Build Requests", "task-1"))
	equal(world.evaluations["e1"].label, "request e1", "never the catch-all task's name, even before the page answers")
	world.apply(EvaluationDetails.described("e1", page("apps.x86_64-linux.ci-portal-e2e", []))[0])
	var evaluation: Bodies.Evaluation = world.evaluations["e1"]
	equal(evaluation.label, "ci-portal-e2e")
	equal(world.names["e1"], "ci-portal-e2e", "the headlines say it too")
	equal([evaluation.described, evaluation.task_display, evaluation.source], [true, "Build Requests", "shop @ 9f1c2d3"])
	world.apply(Effects.EvaluationChanged.new("e1", "completed", "Build Requests", "task-1"))
	equal(evaluation.label, "ci-portal-e2e", "a later event does not take the name back")
	world.apply(Effects.Names.new({"e1": "Build Requests"}))
	world.apply(Effects.Names.new({"e1": "Shop CI"}))
	equal([evaluation.label, world.names["e1"]], ["ci-portal-e2e", "ci-portal-e2e"], "nor does the job board's task name for it")
	var facts := EvaluationFacts.of(world, "e1")
	equal([facts["tag"], facts["source"]], ["", "shop @ 9f1c2d3"])
	var rows: Array = EvaluationFacts.card(facts)["rows"]
	var task_rows := rows.filter(func(row: Dictionary) -> bool: return row.get("label") == "task")
	equal(task_rows.size(), 1, "one task row on the card")
	equal(task_rows[0]["text"], "shop @ 9f1c2d3")
	equal(Array(task_rows[0]["tip"]), ["ci-portal-e2e"], "the attributes behind it")
	equal(EvaluationFacts.card(facts)["caption"]["name"], "ci-portal-e2e")
	var listed: Array = Celestials.entries(world, null, false).filter(func(e: Celestials.Entry) -> bool: return e.kind == "evaluation")
	equal(listed.size(), 1)
	check(not listed[0].detail.contains("Build Requests"), "the list row's detail carries no catch-all tag: " + listed[0].detail)
	equal(listed[0].name, "ci-portal-e2e")


func test_an_evaluation_with_only_a_task_name_is_a_build_request_with_its_id() -> void:
	var world := World.new()
	world.apply(Effects.EvaluationChanged.new("4f1e2d3c-770a-71a9", "building", "Build Requests", "task-1"))
	world.apply(EvaluationDetails.described("4f1e2d3c-770a-71a9", page("", []))[0])
	equal(world.evaluations["4f1e2d3c-770a-71a9"].label, "shop @ 9f1c2d3", "its source, the best title left")


func test_a_description_of_an_evaluation_the_world_does_not_show_is_ignored() -> void:
	var world := World.new()
	world.apply(EvaluationDetails.described("ghost", page("apps.x86_64-linux.a", []))[0])
	check(not world.evaluations.has("ghost") and not world.names.has("ghost"))

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite

const JOB := "exec:01a2b5c5-aa60-756a-93e0-e50d07fa27a6"
const HOST := "aaaa1111bbbb2222"


func world() -> World:
	var world_ := World.new()
	world_.names[HOST] = "exec-host-1"
	world_.worker_body(HOST)
	world_._evaluation("e1").phase = "building"
	world_.apply(Effects.ExecJobChanged.new(JOB, "e1", "running", "hello-ci-run"))
	world_.apply(Effects.VmChanged.new(HOST, "vm-7", "running", JOB))
	return world_


func test_exec_facts_name_the_program_its_worker_its_evaluation_and_its_guest() -> void:
	var world_ := world()
	var facts := ExecFacts.of(world_, JOB)
	equal([facts["id"], facts["state"], facts["ended"], facts["worker_id"], facts["worker"], facts["worker_state"]], [JOB, "running", false, HOST, "exec-host-1", "connected"])
	equal([facts["evaluation_id"], facts["evaluation_phase"], facts["evaluation"]], ["e1", "building", Celestials.evaluation_name(world_, world_.evaluations["e1"])])
	equal([facts["guest"], facts["lit"], facts["fading"]], ["vm-7", true, false])
	equal(facts["name"], "hello-ci-run", "the entry point's name from the feed")
	equal(ExecFacts.program_name("/nix/store/abcdefghijklmnopqrstuvwxyz012345-hello-ci-run"), "hello-ci-run", "a store path loses its hash")
	equal(ExecFacts.program_name("hello-ci"), "hello-ci")
	equal(ExecFacts.of(world_, "exec:nothing"), {})
	equal(ExecFacts.of(null, JOB), {})
	world_.apply(Effects.ExecJobChanged.new(JOB, "e1", "failed"))
	equal([ExecFacts.of(world_, JOB)["state"], ExecFacts.of(world_, JOB)["ended"]], ["failed", true])


func test_exec_card_rows_are_state_worker_evaluation_and_guest() -> void:
	var world_ := world()
	var card := ExecFacts.card(ExecFacts.of(world_, JOB), true)
	equal([card["caption"]["name"], card["caption"]["text"], card["caption"]["badge"]], ["hello-ci-run", "running", "SELECTED"])
	var labels: Array = card["rows"].map(func(row: Dictionary) -> String: return row["label"])
	equal(labels, ["state", "worker", "eval", "guest"])
	equal(FactCard.rows_of(card), 5)
	equal(card["rows"][0]["text"], "running")
	equal(card["rows"][1]["text"], "exec-host-1")
	equal(card["rows"][2]["value"], Celestials.evaluation_name(world_, world_.evaluations["e1"]))
	equal(card["rows"][3]["value"], "lit")
	equal(ExecFacts.card(ExecFacts.of(world_, JOB))["caption"]["badge"], "", "not selected")
	equal(ExecFacts.card({}), {})


func test_an_exec_job_is_a_body_the_list_the_tail_and_the_panel_know() -> void:
	var world_ := world()
	var entry := Celestials.describe(world_, null, "exec", JOB)
	check(entry != null, "the exec job is a body")
	equal([entry.kind, entry.id, entry.name, entry.state, entry.label], ["exec", JOB, "hello-ci-run", "running", "exec job"])
	equal(entry.detail, "on exec-host-1 · in " + Celestials.evaluation_name(world_, world_.evaluations["e1"]))
	equal(Celestials.exec_ids(world_), [JOB])
	check(Celestials.entries(world_, null, false).any(func(row: Celestials.Entry) -> bool: return row.kind == "exec" and row.id == JOB), "the list has it")
	equal(Celestials.describe(world_, null, "exec", "exec:none"), null)
	equal(LogTail.uuid_of(JOB), "01a2b5c5-aa60-756a-93e0-e50d07fa27a6", "the log tail takes the job's uuid")
	check(VmMoons.moon_of(world_, JOB) != null and VmMoons.moon_of(world_, "exec:none") == null)
	var panel_ := ControlsPanel.new()
	panel_.desk.set_highlight("exec", JOB, "hello-ci-run")
	panel_.show_card("exec", ExecFacts.of(world_, JOB))
	check(panel_.card_shown())
	panel_.refresh(100.0)
	check(panel_.card.visible and not panel_.highlight_label.visible)
	panel_.tab.free()
	panel_.free()

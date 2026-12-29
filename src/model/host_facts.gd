# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name HostFacts
extends RefCounted
## What the controls panel draws for a slurm node (a FactCard): the host's state, cpus, jobs and
## disk, its partition's hosts by state (the host's own place among them), the worker that
## dispatches into the partition, and the partition gate's numbers. Numbers first (`of`), then the
## card (`card`): the caption and its rows.


## {} when the fleet does not know the host. `evaluations` (with BuildLinks) are the evaluations
## the host builds for now: each with its name, phase, colour, whether it only shares the build,
## and the hover lines.
static func of(world: World, fleet: Fleet, moons: FleetMoons, name: String, links: BuildLinks = null) -> Dictionary:
	if fleet == null:
		return {}
	var host: Fleet.Host = null
	for candidate in fleet.hosts:
		if candidate.name == name:
			host = candidate
			break
	if host == null:
		return {}
	var moon: FleetMoons.Moon = moons.moons.get(name) if moons else null
	var partition: String = host.partition if host.partition else (moon.pool if moon else FleetMoons.pool_label(host.arch))
	var pool: Array[String] = []
	var pool_tips: Array = []
	var busy_names := PackedStringArray()
	var idle_names := PackedStringArray()
	var own := -1
	for candidate in fleet.hosts:
		var its: String = candidate.partition if candidate.partition else (FleetMoons.pool_label(candidate.arch))
		if its != partition:
			continue
		if candidate.name == name:
			own = pool.size()
		pool.append(candidate.state)
		pool_tips.append(host_tip(candidate))
		if candidate.state in ["allocated", "mixed"]:
			busy_names.append(candidate.name)
		else:
			idle_names.append(candidate.name)
	var dispatcher := ""
	if world:
		var parent := ""
		if moons and moons.moons.has(name):
			parent = moons.dispatcher_of(moons.moons[name])
		if parent.is_empty():
			var ids: Array = fleet.topology.parents(world).get(partition, [])
			parent = str(ids[0]) if not ids.is_empty() else ""
		if parent and world.workers.has(parent):
			dispatcher = world.worker_label(world.workers[parent])
	var gate := fleet.topology.numbers("slurm", partition)
	var gate_status := fleet.topology.status("slurm") if fleet.topology.autoscale.has("slurm") else ""
	return {"id": name, "name": name, "state": host.state, "partition": partition, "dispatcher": dispatcher,
		"cpus_alloc": host.cpus_alloc, "cpus_total": host.cpus_total, "jobs": host.job_ids.size(),
		"disk_pct": host.disk_pct, "pool": pool, "own": own, "gate": gate.duplicate(), "gate_status": gate_status,
		"activity": host.activity, "building": Array(host.building), "pool_tips": pool_tips, "slot_names": busy_names + idle_names,
		"job_tips": job_tips(fleet, host.job_ids), "queue_tips": queue_tips(fleet, partition), "evaluations": evaluations_of(world, links, name)}


## The evaluations a host builds for: [{id, name, phase, color, shared, tip}] by evaluation id.
static func evaluations_of(world: World, links: BuildLinks, name: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if links == null or world == null:
		return result
	for link in links.of_node(name):
		var evaluation: Bodies.Evaluation = world.evaluations.get(link.evaluation)
		var label := Celestials.evaluation_name(world, evaluation) if evaluation else link.evaluation.left(8)
		var phase := evaluation.phase if evaluation else ""
		var tip := PackedStringArray([label + (" · " + phase if phase else "") + (" · shared build" if link.shared else "")])
		if not link.builds.is_empty():
			tip.append("builds: " + ", ".join(link.builds.slice(0, 4)) + (" +%d" % (link.builds.size() - 4) if link.builds.size() > 4 else ""))
		result.append({"id": link.evaluation, "name": label, "phase": phase, "color": Palette.state(phase) if Palette.STATES.has(phase) else Palette.kind("evaluation"),
			"shared": link.shared, "tip": tip})
	return result


## A host's hover lines: its name; its state, cpus and jobs; what it does.
static func host_tip(host: Fleet.Host) -> PackedStringArray:
	var tip := PackedStringArray([host.name, "%s · %d/%d cpus · %s" % [host.state, host.cpus_alloc, host.cpus_total, ServerFacts.plural(host.job_ids.size(), "job")]])
	if host.activity:
		tip.append(host.activity)
	return tip


static func job_of(fleet: Fleet, id: String) -> Fleet.Job:
	for job in fleet.jobs:
		if job.id == id:
			return job
	return null


## A job's hover lines: its id, state and elapsed time; its short name; what it builds or does.
static func job_tip(job: Fleet.Job) -> PackedStringArray:
	var facts := JobFacts.of({"id": job.id, "name": job.name, "state": job.state, "elapsed": Fleet.elapsed_text(job.elapsed_s), "node": job.node, "partition": job.partition, "user": job.user}, job)
	var tip := PackedStringArray(["job %s · %s · %s" % [job.id, job.state, Fleet.elapsed_text(job.elapsed_s)], str(facts["short"])])
	var doing := JobFacts.doing_text(facts)
	if doing:
		tip.append(doing)
	return tip


## The hover lines of the jobs with these ids (the feed's facts when it has the job).
static func job_tips(fleet: Fleet, ids: Array) -> Array:
	var tips := []
	for id in ids:
		var job := job_of(fleet, str(id))
		tips.append(job_tip(job) if job else PackedStringArray(["job %s" % id]))
	return tips


## The hover lines of a partition's pending jobs, in the feed's order.
static func queue_tips(fleet: Fleet, partition: String) -> Array:
	var tips := []
	for job in fleet.jobs:
		if job.state == "pending" and (partition == "" or job.partition == partition):
			tips.append(PackedStringArray(["job %s · pending%s" % [job.id, " · %s" % job.user if job.user else ""], Fleet.short_name(job.name)]))
	return tips


## The card: a caption (the name in the state's colour, the state, the partition, the worker it orbits,
## SELECTED while the server holds the node), then the cpu bar, a pip per job, a tile per evaluation
## the node builds for in its phase's colour (outlined for the evaluation's own dispatch, plain for a
## shared build; only while there are any), the disk bar when
## known, the partition's hosts as tiles with this one outlined, the gate's rows, the gate's
## trouble, and the newest inspect as a dot (its lines in the tooltip).
static func card(data: Dictionary, inspection: Dictionary = {}, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", "other"))
	var text := "%s · %s" % [state, str(data.get("partition", ""))]
	if data.get("dispatcher", ""):
		text += " · via %s" % data["dispatcher"]
	var caption := {"name": str(data.get("name", "")), "color": Palette.fleet(state), "text": text, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var total := int(data.get("cpus_total", 0))
	var used := int(data.get("cpus_alloc", 0))
	var cpu_tip := PackedStringArray(["cpu %d of %d allocated" % [used, total]])
	if data.get("activity", ""):
		cpu_tip.append(str(data["activity"]))
	rows.append(CardRows.bar("cpu", float(used) / maxi(total, 1), Palette.cpu(100.0 * used / maxi(total, 1)), "%d/%d" % [used, total], cpu_tip))
	var jobs := int(data.get("jobs", 0))
	rows.append(CardRows.pips("jobs", jobs, Palette.fleet("allocated"), str(jobs), "dot", data.get("job_tips", [])))
	var evaluations: Array = data.get("evaluations", [])
	if not evaluations.is_empty():
		var cells: Array[Dictionary] = []
		for entry in evaluations:
			cells.append(CardRows.tile(entry["color"], true, not bool(entry.get("shared", false)), false, PackedStringArray(entry.get("tip", []))))
		rows.append(CardRows.tiles("evals", cells, "%d" % evaluations.size()))
	var disk := int(data.get("disk_pct", -1))
	if disk >= 0:
		rows.append(CardRows.bar("disk", disk / 100.0, Header.TONES["warn"] if disk >= 75 else Palette.fleet("idle"), "%d%%" % disk, PackedStringArray(["disk %d%% used" % disk])))
	rows.append(pool_row(data.get("pool", []), int(data.get("own", -1)), data.get("pool_tips", [])))
	rows.append_array(CardRows.slurm_gate(data.get("gate", {}), PackedStringArray(data.get("slot_names", [])), data.get("queue_tips", [])))
	var trouble := str(data.get("gate_status", ""))
	if trouble:
		rows.append(CardRows.dot("gate", Header.TONES["warn"], trouble))
	var tooltip := ""
	if not inspection.is_empty():
		var ok: bool = inspection.get("ok", false)
		var lines: Array = Array(inspection.get("lines", []))
		var summary := str(inspection.get("summary", "")) if inspection.get("summary", "") else (str(lines[0]) if lines.size() > 0 else "")
		var at := str(inspection.get("at", ""))
		rows.append(CardRows.dot("pod", Header.TONES["good"] if ok else Header.TONES["bad"], "%s · %s" % [at, summary] if summary else at))
		tooltip = "\n".join(PackedStringArray(lines))
	return {"caption": caption, "rows": rows, "tooltip": tooltip}


## A partition's hosts as tiles in their states' colours, the `own`-th outlined; `tips` holds the
## hover lines of the first hosts.
static func pool_row(pool: Array, own: int, tips: Array = []) -> Dictionary:
	var cells: Array[Dictionary] = []
	for index in pool.size():
		cells.append(CardRows.tile(Palette.fleet(str(pool[index])), true, index == own, false, PackedStringArray(tips[index]) if index < tips.size() else PackedStringArray()))
	return CardRows.tiles("pool", cells, "%d hosts" % pool.size())

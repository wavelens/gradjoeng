# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WorkerFacts
extends RefCounted
## What the controls panel draws for a Gradient worker (a FactCard): its link, cpu and network,
## the builds and exec guests on it, and its place in the fleet: the partition it dispatches into
## (its hosts, its gate's numbers) or the exec host it is (that gate's numbers). Numbers first
## (`of`), then the card (`card`).


## {} when the world does not know the worker.
static func of(world: World, fleet: Fleet, id: String) -> Dictionary:
	if world == null or not world.workers.has(id):
		return {}
	var worker: Bodies.Worker = world.workers[id]
	var role: Dictionary = fleet.topology.role_of(id, world) if fleet else {"role": "", "which": ""}
	var host := World.worker_host(id)
	var builds: Array[String] = []
	var build_tips: Array = []
	for evaluation in world.evaluations.values():
		for build in evaluation.builds.values():
			if build.electron.host == host and build.visible:
				builds.append(build.state)
				build_tips.append(PackedStringArray([str(world.names.get(build.id, "build %s" % build.id.left(8))), build.state, Celestials.evaluation_name(world, evaluation)]))
	var guests := 0
	var lit := 0
	var lit_tips: Array = []
	var warm_tips: Array = []
	for vm in world.vms.values():
		if vm.worker_id == id and not vm.fading:
			guests += 1
			lit += 1 if vm.lit else 0
			var program := ExecFacts.program_name(str(world.names.get(vm.job_id, ""))) if vm.job_id and world.names.has(vm.job_id) else ("exec job %s" % vm.job_id.trim_prefix("exec:").left(8) if vm.job_id else "no job")
			var tip := PackedStringArray(["guest %s" % vm.id.left(12), program, "live" if vm.lit else "warm"])
			if vm.lit:
				lit_tips.append(tip)
			else:
				warm_tips.append(tip)
	var pool: Array[String] = []
	var pool_tips: Array = []
	var pool_names := PackedStringArray()
	var busy_names := PackedStringArray()
	var idle_names := PackedStringArray()
	var gate := {}
	var gate_kind := ""
	var scaling := {}
	match role["role"]:
		Topology.ROLE_DISPATCHER:
			gate_kind = "slurm"
			for candidate in fleet.hosts:
				var its: String = candidate.partition if candidate.partition else FleetMoons.pool_label(candidate.arch)
				if its == role["which"]:
					pool.append(candidate.state)
					pool_tips.append(HostFacts.host_tip(candidate))
					pool_names.append(candidate.name)
					if candidate.state in ["allocated", "mixed"]:
						busy_names.append(candidate.name)
					else:
						idle_names.append(candidate.name)
			scaling = fleet.topology.scaling_of(role["which"])
		Topology.ROLE_EXEC_HOST:
			gate_kind = "exec"
	if gate_kind:
		gate = fleet.topology.numbers(gate_kind, role["which"]).duplicate()
	if gate.is_empty() and not scaling.is_empty():
		gate = gate_from_scaling(scaling, fleet, str(role["which"]))
	var gate_status := fleet.topology.status(gate_kind) if gate_kind and fleet.topology.autoscale.has(gate_kind) else ""
	if gate_status and not scaling.is_empty():
		gate_status = ""  # the scaling objects stand in for a gate that has not spoken
	var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	var relayed := 0
	var relay_tips: Array = []
	for other in world.workers.values():
		if other.proxy_worker_id == id:
			relayed += 1
			relay_tips.append(PackedStringArray([world.worker_label(other), "connected" if other.connected else "offline"]))
	var proxy: Bodies.Worker = world.workers.get(worker.proxy_worker_id) if worker.proxy_worker_id else null
	return {"id": id, "name": world.worker_label(worker), "state": state, "role": str(role["role"]), "which": str(role["which"]),
		"is_proxy": worker.is_proxy_worker, "relayed": relayed, "relay_tips": relay_tips, "proxy": world.worker_label(proxy) if proxy else "",
		"cpu": worker.cpu, "network": worker.network, "offline_seconds": worker.offline_seconds,
		"builds": builds, "guests": guests, "guests_lit": lit, "pool": pool, "gate": gate, "gate_kind": gate_kind, "gate_status": gate_status,
		"build_tips": build_tips, "guest_tips": lit_tips + warm_tips, "pool_tips": pool_tips, "pool_names": pool_names, "slot_names": busy_names + idle_names,
		"scaling": scaling}


## Gate-like numbers from a partition's scaling objects, for a fleet whose gate has not spoken (a
## KEDA or NodeSet fleet): the target, the replicas, the busy hosts, the floor and the cap, the
## pause, and the pending jobs of the partition from the feed (their cpus are not known).
static func gate_from_scaling(scaling: Dictionary, fleet: Fleet, which: String) -> Dictionary:
	var replicas := CardRows.number(scaling, "replicas")
	var target: Variant = scaling.get("target")
	var pending := 0
	if fleet:
		for job in fleet.jobs:
			if job.state == "pending" and job.partition == which:
				pending += 1
	return {"target": int(target) if target is float or target is int else replicas, "replicas": replicas, "busy": CardRows.number(scaling, "busy"),
		"min": CardRows.number(scaling, "min"), "max": CardRows.number(scaling, "max"), "paused": bool(scaling.get("paused", false)), "pending_jobs": pending}


static func state_color(state: String) -> Color:
	match state:
		"offline":
			return Header.TONES["bad"]
		"unstable":
			return Header.TONES["warn"]
	return Palette.kind("worker")


## The card: a caption (the name in the link's colour, the state, what it dispatches to or the exec
## host it is, SELECTED while the server holds it), then the link as a dot, the cpu and network
## bars while connected, a pip per build in its state's colour, a square per exec guest (lit ones
## bright), and the gate's rows: a dispatcher's partition hosts as tiles with the slurm gate's
## slots and queue; an exec host's state, its work, its evaluations in flight, its open attempts,
## HOLD / UNSATISFIABLE badges when set; the gate's trouble as a dot.
static func card(data: Dictionary, selected: bool = false, picked_node: String = "", picked_type: String = "") -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", "connected"))
	var is_proxy := bool(data.get("is_proxy", false))
	var text := "proxy · %s" % state if is_proxy else state
	match str(data.get("role", "")):
		Topology.ROLE_DISPATCHER:
			text += " · dispatches to %s" % data.get("which", "")
		Topology.ROLE_EXEC_HOST:
			text += " · exec host %s" % data.get("which", "")
	var caption := {"name": str(data.get("name", "")), "color": state_color(state), "text": text, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var link_text := state
	if state == "offline":
		link_text = "offline %d s" % int(data.get("offline_seconds", 0.0))
	elif state == "unstable":
		link_text = "unstable · cpu %d%%" % int(float(data.get("cpu", 0.0)))
	rows.append(CardRows.dot("link", state_color(state), link_text))
	var cpu: Variant = data.get("cpu")
	if (cpu is float or cpu is int) and state != "offline":
		rows.append(CardRows.bar("cpu", float(cpu) / 100.0, Palette.cpu(float(cpu)), "%d%%" % int(float(cpu)), PackedStringArray(["cpu %d%% busy" % int(float(cpu))])))
	var network: Variant = data.get("network")
	if (network is float or network is int) and state != "offline":
		rows.append(CardRows.bar("net", float(network) / 1000.0, Palette.kind("worker"), "%.0f Mb/s" % float(network), PackedStringArray(["network %.0f Mb/s" % float(network)])))
	var builds: Array = data.get("builds", [])
	var build_tips: Array = data.get("build_tips", [])
	var pips: Array[Dictionary] = []
	for index in builds.size():
		pips.append({"shape": "dot", "color": Palette.state(str(builds[index])), "tip": PackedStringArray(build_tips[index]) if index < build_tips.size() else PackedStringArray()})
	rows.append(CardRows.pips_of("builds", pips, str(builds.size())))
	var guests := int(data.get("guests", 0))
	var lit := int(data.get("guests_lit", 0))
	var guest_tips: Array = data.get("guest_tips", [])
	var squares: Array[Dictionary] = []
	for index in guests:
		squares.append({"shape": "square", "color": DetectionOverlay.ACCENT if index < lit else Palette.state("queued"), "tip": PackedStringArray(guest_tips[index]) if index < guest_tips.size() else PackedStringArray()})
	rows.append(CardRows.pips_of("exec", squares, "%d" % guests if lit == 0 else "%d · %d live" % [guests, lit]))
	if is_proxy:
		var relayed := int(data.get("relayed", 0))
		rows.append(CardRows.pips("relays", relayed, Palette.WORKER, str(relayed), "dot", data.get("relay_tips", [])))
	elif str(data.get("proxy", "")):
		rows.append(CardRows.dot("proxy", Palette.WORKER, "via %s" % data["proxy"]))
	var gate: Dictionary = data.get("gate", {})
	match str(data.get("gate_kind", "")):
		"slurm":
			var names: PackedStringArray = data.get("pool_names", PackedStringArray())
			rows.append(HostFacts.pool_row(data.get("pool", []), names.find(picked_node) if picked_node else -1, data.get("pool_tips", [])))
			rows.append_array(CardRows.slurm_gate(gate, PackedStringArray(data.get("slot_names", []))))
			rows.append_array(scaling_rows(data.get("scaling", {}), picked_type))
		"exec":
			rows.append_array(exec_gate(gate))
	var trouble := str(data.get("gate_status", ""))
	if trouble:
		rows.append(CardRows.dot("gate", Header.TONES["warn"], trouble))
	return {"caption": caption, "rows": rows, "tooltip": ""}


## The most instance types the card shows as badges.
const TYPE_BADGES := 5


## A partition's scaling rows: what drives it with its node count as a dot, the trend of nodes,
## busy and target as a sparkline, the instance types as badges (the one in use in the accent,
## the others toned by their price band, the picked one outlined), and the picked (else the
## current) type's vcpus and memory as bars against the largest option; nothing without scaling.
static func scaling_rows(scaling: Dictionary, picked_type: String = "") -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if scaling.is_empty():
		return rows
	var driver := str(scaling.get("driver", ""))
	var nodes := CardRows.number(scaling, "nodes")
	var ready := CardRows.number(scaling, "ready")
	var replicas := CardRows.number(scaling, "replicas")
	var paused := bool(scaling.get("paused", false))
	var tone: Color = Header.TONES["warn"] if paused else (Header.TONES["good"] if ready >= replicas and driver else Header.TONES["dim"])
	var words := "%s · %d nodes" % [driver if driver else "no autoscaler", nodes] + (" · %d ready" % ready if ready != nodes else "")
	var tip := PackedStringArray([words, "replicas %d · target %s · min %s · max %s" % [replicas, Topology.value_text("target", scaling.get("target")), Topology.value_text("min", scaling.get("min")), Topology.value_text("max", scaling.get("max"))]])
	if scaling.get("nodegroup", ""):
		tip.append("node group %s%s" % [scaling["nodegroup"], " · %s" % str(scaling["capacity_type"]).to_lower() if scaling.get("capacity_type", "") else ""])
	if scaling.get("last_scale", ""):
		tip.append("last scaled %s" % scaling["last_scale"])
	if paused:
		tip.append("autoscaling paused")
	rows.append(CardRows.dot("drive", tone, words, tip))
	var history: Dictionary = scaling.get("history", {}) if scaling.get("history") is Dictionary else {}
	var samples: PackedInt32Array = CardRows.ints(history.get("nodes"))
	if samples.size() >= 2:
		var span := float(history.get("step", 0.0)) * (samples.size() - 1) if history.get("step") is float or history.get("step") is int else 0.0
		var trend_tip := PackedStringArray(["nodes %d · busy %d · target %d now" % [samples[samples.size() - 1], CardRows.ints(history.get("busy"))[-1] if CardRows.ints(history.get("busy")).size() > 0 else 0, CardRows.ints(history.get("target"))[-1] if CardRows.ints(history.get("target")).size() > 0 else 0],
			"the busy hosts as the area, the nodes as the line, the target in the accent", "the last %s" % CardRows.age(span) if span > 0.0 else "%d samples" % samples.size()])
		rows.append(CardRows.spark("trend", history, CardRows.age(span) if span > 0.0 else "", trend_tip))
	var current := str(scaling.get("instance_type", ""))
	var options: Array = scaling.get("instance_options", []) if scaling.get("instance_options") is Array else []
	var shown: Array[Dictionary] = []
	for option in options:
		if option is Dictionary and option.get("type", ""):
			shown.append(option)
	if shown.is_empty() and current:
		shown.append({"type": current, "current": true, "band": 3})
	var items: Array[String] = []
	var values: Array[String] = []
	var tones: Array[Color] = []
	var tips: Array = []
	var picked := -1
	var top_vcpu := 1.0
	var top_ram := 1.0
	for option in shown:
		top_vcpu = maxf(top_vcpu, float(option.get("vcpu", 0)))
		top_ram = maxf(top_ram, float(option.get("ram_gib", 0)))
	for index in mini(shown.size(), TYPE_BADGES):
		var option: Dictionary = shown[index]
		var type := str(option["type"])
		var band := int(option.get("band", 0))
		var in_use := bool(option.get("current", false)) or type == current
		items.append(short_type(type))
		values.append(type)
		tones.append(DetectionOverlay.ACCENT if in_use else (Header.TONES["good"] if band in [1, 2] else (Header.TONES["warn"] if band in [4, 5] else ControlsPanel.TEXT)))
		var option_tip := PackedStringArray([type + (" · in use" if in_use else ""), "%d vcpu · %d GiB" % [int(option.get("vcpu", 0)), int(option.get("ram_gib", 0))] if option.has("vcpu") else ""])
		option_tip.append("%s %s" % [CardRows.band_glyph(band), CardRows.band_word(band)] if band else "")
		option_tip.append("picked for the instance-type control" if type == picked_type else "click: pick it for the instance-type control")
		tips.append(option_tip)
		if type == picked_type:
			picked = index
	if not items.is_empty():
		rows.append(CardRows.toned_badges("type", items, tones, tips, picked, "+%d" % (shown.size() - TYPE_BADGES) if shown.size() > TYPE_BADGES else "", values))
	var chosen := {}
	for option in shown:
		if str(option["type"]) == picked_type:
			chosen = option
	if chosen.is_empty():
		for option in shown:
			if bool(option.get("current", false)) or str(option["type"]) == current:
				chosen = option
	if not chosen.is_empty() and chosen.has("vcpu"):
		var chosen_tone: Color = DetectionOverlay.ACCENT if str(chosen["type"]) == current else ControlsPanel.TEXT
		var glyph := CardRows.band_glyph(int(chosen.get("band", 0)))
		rows.append(CardRows.bar("vcpu", float(chosen.get("vcpu", 0)) / top_vcpu, chosen_tone, "%d%s" % [int(chosen.get("vcpu", 0)), " " + glyph if glyph else ""],
			PackedStringArray(["%s: %d vcpus of the largest option's %d" % [chosen["type"], int(chosen.get("vcpu", 0)), int(top_vcpu)]])))
		rows.append(CardRows.bar("ram", float(chosen.get("ram_gib", 0)) / top_ram, chosen_tone, "%d GiB" % int(chosen.get("ram_gib", 0)),
			PackedStringArray(["%s: %d GiB of the largest option's %d" % [chosen["type"], int(chosen.get("ram_gib", 0)), int(top_ram)]])))
	return rows


## An instance type as its badge reads: `m7i.2xlarge` is `m7i.2xl`, `c7i.large` is `c7i.l` (five
## badges fit the card that way; the hover and the pick carry the whole name).
static func short_type(type: String) -> String:
	return type.replace("xlarge", "xl").replace("large", "l")


## An exec-host gate's rows: the host's state with what the gate wants, its running and queued
## work as pips, the evaluations in flight, the open attempts, and the flags.
static func exec_gate(gate: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if gate.is_empty():
		return rows
	var host_state := str(gate.get("state", "")) if gate.get("state", "") else "unknown"
	var tone: Color = Header.TONES["good"] if host_state in ["running", "up", "on"] else (Header.TONES["dim"] if host_state in ["stopped", "off", "down"] else Header.TONES["warn"])
	var want: Variant = gate.get("want")
	rows.append(CardRows.dot("host", tone, host_state + (" · wants %s" % Topology.value_text("want", want) if want != null else "")))
	var running := CardRows.number(gate, "running")
	var queued := CardRows.number(gate, "queued")
	var work: Array[Dictionary] = []
	for index in running:
		work.append({"shape": "square", "color": Palette.fleet("allocated"), "tip": PackedStringArray(["running %d of %d" % [index + 1, running], "an exec job on this host"])})
	for index in queued:
		work.append({"shape": "square", "color": Palette.state("queued"), "tip": PackedStringArray(["queued %d of %d" % [index + 1, queued], "waits for a guest here"])})
	rows.append(CardRows.pips_of("work", work, "%d run · %d queued" % [running, queued]))
	var evals := CardRows.number(gate, "evals_in_flight")
	if evals > 0:
		rows.append(CardRows.pips("evals", evals, Palette.kind("evaluation"), str(evals)))
	var attempts := CardRows.number(gate, "open_attempts")
	if attempts > 0:
		rows.append(CardRows.pips("tries", attempts, Header.TONES["warn"], str(attempts)))
	var flags := CardRows.flags_of(gate)
	var unsatisfiable: Variant = gate.get("unsatisfiable")
	if unsatisfiable and not (unsatisfiable is bool and not unsatisfiable):
		flags.append("UNSATISFIABLE")
	if flags.size() > 0:
		rows.append(CardRows.badges("", flags, Header.TONES["warn"]))
	return rows

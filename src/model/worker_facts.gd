# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WorkerFacts
extends RefCounted
## A worker by the numbers for its card: its link, cpu and network, the evaluations and builds on
## it, its exec guests, and the proxy it speaks through (or, for a proxy, the workers it relays).
## Pure: of() gathers, card() draws.


## {} when the world does not know the worker.
static func of(world: World, id: String) -> Dictionary:
	if world == null or not world.workers.has(id):
		return {}
	var worker: Bodies.Worker = world.workers[id]
	var host := World.worker_host(id)
	var builds: Array[String] = []
	var evaluations := 0
	for evaluation in world.evaluations.values():
		if evaluation.electron.host == host:
			evaluations += 1
		for shard in evaluation.shards.values():
			if shard.electron.host == host:
				evaluations += 1
		for build in evaluation.builds.values():
			if build.electron.host == host and build.visible:
				builds.append(build.state)
	var guests := 0
	var lit := 0
	for vm in world.vms.values():
		if vm.worker_id == id and not vm.fading:
			guests += 1
			lit += 1 if vm.lit else 0
	var relayed := 0
	for other in world.workers.values():
		if other.proxy_worker_id == id:
			relayed += 1
	var proxy: Bodies.Worker = world.workers.get(worker.proxy_worker_id) if worker.proxy_worker_id else null
	var state := "offline" if not worker.connected else ("unstable" if worker.unstable else "connected")
	return {"id": id, "name": world.worker_label(worker), "state": state, "cpu": worker.cpu, "network": worker.network,
		"offline_seconds": worker.offline_seconds, "evaluations": evaluations, "builds": builds, "guests": guests, "guests_lit": lit,
		"is_proxy": worker.is_proxy_worker, "relayed": relayed, "proxy": world.worker_label(proxy) if proxy else ""}


static func state_color(state: String) -> Color:
	match state:
		"offline":
			return Palette.TONES["bad"]
		"unstable":
			return Palette.state("retrying")
	return Palette.WORKER


## The card: a caption (the name in the link's colour, the state, "proxy" for one), then the link
## as a dot, the cpu and network bars while connected, a pip per evaluation on it, a pip per build
## in its state's colour, a square per exec guest (lit ones bright), the proxy it speaks through
## as a dot, or a pip per worker a proxy relays. SELECTED marks the held body's card (the pointer
## previews the others).
static func card(data: Dictionary, selected: bool = false) -> Dictionary:
	if data.is_empty():
		return {}
	var state := str(data.get("state", "connected"))
	var is_proxy := bool(data.get("is_proxy", false))
	var caption := {"name": str(data.get("name", "")), "color": state_color(state), "text": "proxy · %s" % state if is_proxy else state, "badge": "SELECTED" if selected else ""}
	var rows: Array[Dictionary] = []
	var link_text := state
	if state == "offline":
		link_text = "offline %s" % CardRows.age(float(data.get("offline_seconds", 0.0)))
	elif state == "unstable":
		link_text = "unstable · cpu %d%%" % int(float(data.get("cpu", 0.0)))
	rows.append(CardRows.dot("link", state_color(state), link_text))
	var cpu: Variant = data.get("cpu")
	if (cpu is float or cpu is int) and state != "offline":
		rows.append(CardRows.bar("cpu", float(cpu) / 100.0, Palette.cpu(float(cpu)), "%d%%" % int(float(cpu))))
	var network: Variant = data.get("network")
	if (network is float or network is int) and state != "offline":
		rows.append(CardRows.bar("net", float(network) / 1000.0, Palette.WORKER, "%.0f Mb/s" % float(network)))
	var evaluations := int(data.get("evaluations", 0))
	if evaluations > 0:
		rows.append(CardRows.pips("evals", evaluations, Palette.state("evaluating"), str(evaluations)))
	var builds: Array = data.get("builds", [])
	var pips: Array[Dictionary] = []
	for build_state in builds:
		pips.append({"shape": "dot", "color": Palette.state(str(build_state))})
	rows.append(CardRows.pips_of("builds", pips, str(builds.size())))
	var guests := int(data.get("guests", 0))
	if guests > 0:
		var lit := int(data.get("guests_lit", 0))
		var squares: Array[Dictionary] = []
		for index in guests:
			squares.append({"shape": "square", "color": FactCard.ACCENT if index < lit else Palette.VM_DARK.lightened(0.3)})
		rows.append(CardRows.pips_of("exec", squares, "%d" % guests if lit == 0 else "%d · %d live" % [guests, lit]))
	if is_proxy:
		var relayed := int(data.get("relayed", 0))
		rows.append(CardRows.pips("relays", relayed, Palette.WORKER, str(relayed)))
	elif str(data.get("proxy", "")):
		rows.append(CardRows.dot("proxy", Palette.WORKER, "via %s" % data["proxy"]))
	return {"caption": caption, "rows": rows, "tooltip": ""}

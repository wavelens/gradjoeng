# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ProxyAsteroids
## A proxy is an asteroid on a lower orbit. Its workers sit next to each other on the worker orbit and their messages pass through the asteroid.

const PROXY_RING := 33.0
const MAX_NEIGHBOR_ANGLE := 0.26
const MAX_WORKER_ANGLE_SPAN := 2.4
const WORKER_ATTACH_SECONDS := 1.0


static func worker_proxy_changed(world: World, change: Effects.WorkerProxyLink) -> void:
	world.removed_worker_times.erase(change.worker_id)
	var is_new := not world.workers.has(change.worker_id)
	var worker := world.worker_body(change.worker_id)
	if worker.is_proxy_worker == change.is_proxy_worker and change.proxy_worker_id in ["", worker.proxy_worker_id]:
		return
	worker.is_proxy_worker = change.is_proxy_worker
	if change.proxy_worker_id:
		var proxy := world.worker_body(change.proxy_worker_id)
		proxy.is_proxy_worker = true
		worker.proxy_worker_id = proxy.id
		worker.link = 1.0
		if is_new:
			worker.attach_amount = 0.0
			worker.angle = proxy.angle
	assign_orbit_target_angles(world)


static func assign_orbit_target_angles(world: World) -> void:
	var groups := group_worker_ids_by_proxy(world)
	var ids := groups.keys()
	ids.sort()
	var slots := 0
	for id in ids:
		slots += maxi(groups[id].size(), 1)
	var neighbor_angles := {}
	var gap := TAU
	for id in ids:
		var neighbors := maxi(groups[id].size() - 1, 1)
		neighbor_angles[id] = minf(minf(MAX_NEIGHBOR_ANGLE, TAU / slots), MAX_WORKER_ANGLE_SPAN / neighbors)
		gap -= neighbor_angles[id] * maxi(groups[id].size() - 1, 0)
	gap /= maxi(ids.size(), 1)
	var angle := 0.0
	for id in ids:
		var span: float = neighbor_angles[id] * maxi(groups[id].size() - 1, 0)
		world.workers[id].target = angle + span / 2.0
		for index in groups[id].size():
			world.workers[groups[id][index]].target = angle + neighbor_angles[id] * index
		angle += span + gap


static func group_worker_ids_by_proxy(world: World) -> Dictionary:
	var groups := {}
	var ids := world.workers.keys()
	ids.sort()
	for id in ids:
		var proxy := get_worker_proxy_body(world, world.workers[id])
		if proxy:
			groups.get_or_add(proxy.id, []).append(id)
		else:
			groups.get_or_add(id, [])
	return groups


static func get_worker_proxy_body(world: World, worker: Bodies.Worker) -> Bodies.Worker:
	return world.workers.get(worker.proxy_worker_id)


static func message_route_points(world: World, worker: Bodies.Worker) -> Array:
	var points := [World.server_position]
	var proxy := get_worker_proxy_body(world, worker)
	if proxy:
		points.append(func() -> Vector3: return proxy.position)
	points.append(func() -> Vector3: return worker.position)
	return points

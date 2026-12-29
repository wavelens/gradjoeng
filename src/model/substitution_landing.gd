# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name SubstitutionLanding
extends RefCounted
## Where a substituted build's streak lands: the body whose nix store takes the download. A
## substitution is a download into a store, and no store belongs to an evaluation: while a
## whole-graph job builds for the evaluation on a fleet host, that host's store substitutes the
## inputs it needs; while the evaluation is still being fetched or evaluated, the worker's store
## does. So the streak goes to the fleet host the feed's row names (`host`: a node log saw the
## copy), else to the host building for the evaluation now (its live activity link; of the
## derivation's `system` when the row says it, so an aarch64 path lands on the arm host and not
## the x86 one; the only host when there is one and no system), else, with no host building
## for it yet, to the worker that evaluates it, and only without any of those to the build's own
## dot at the evaluation. Pure.


## {kind: "moon" | "worker" | "build", id} for a row (null when the feed named nothing) of a
## build of `evaluation`, against the world's `workers` (id -> body), the fleet's `moons` and the
## activity `links` (either may be null without a fleet feed).
static func resolve(row: Fleet.Substitution, evaluation: Bodies.Evaluation, workers: Dictionary, moons: FleetMoons, links: BuildLinks) -> Dictionary:
	var host := row.host if row else ""
	if host and _moon_shown(moons, host):
		return {"kind": "moon", "id": host}
	var linked: Array[String] = []
	if evaluation and moons and links:
		for node in links.nodes_of(evaluation.id):
			if _moon_shown(moons, node):
				linked.append(node)
	if not linked.is_empty():
		var system := row.system if row else ""
		if system:
			var pool := FleetMoons.pool_label(system)
			for node in linked:
				if moons.moons[node].pool == pool:
					return {"kind": "moon", "id": node}
			return {"kind": "build", "id": ""}
		if linked.size() == 1:
			return {"kind": "moon", "id": linked[0]}
		return {"kind": "build", "id": ""}
	if evaluation and evaluation.primary_worker and workers.has(evaluation.primary_worker):
		return {"kind": "worker", "id": evaluation.primary_worker}
	return {"kind": "build", "id": ""}


static func _moon_shown(moons: FleetMoons, name: String) -> bool:
	return moons != null and moons.moons.has(name) and not moons.moons[name].gone

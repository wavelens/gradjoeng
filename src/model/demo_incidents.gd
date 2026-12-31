# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DemoIncidents
extends RefCounted
## The incidents of `--demo`: what a control server's triage would say, made up, so the resolve
## view has findings to show without a cluster. They come and go on the scene's clock in a
## loop of LOOP seconds: a worker that holds builds with nothing behind them, a pod that does
## not start, a store that fills.

const LOOP := 240.0
const WORKER := "builder-3"
const POD := "builder-7"
const STORE := "builder-2 store"
const CACHE := "atlas"


## The triage rows at `clock` seconds of the scene.
static func triage(clock: float) -> Dictionary:
	var at := fposmod(clock, LOOP)
	var document := {"known": true, "orphans": [], "pods": [], "stores": []}
	if at < 170.0:
		document["orphans"].append({"worker": "demo-" + WORKER, "name": WORKER, "builds": 14, "since_s": 190.0 + at, "evaluations": ["a1", "b2", "c3"]})
	if at >= 6.0 and at < 200.0:
		document["pods"].append({"name": POD, "role": "worker", "phase": "Pending", "reason": "ImagePullBackOff", "since_s": 300.0 + (at - 6.0), "restarts": 0})
	document["stores"].append({"name": STORE, "kind": "store", "used_pct": minf(84.0 + at * 0.2, 97.0), "free_gb": maxf(32.0 - at * 0.4, 6.0)})
	document["stores"].append({"name": CACHE, "kind": "cache", "used_pct": 61.0, "free_gb": 780.0})
	return document

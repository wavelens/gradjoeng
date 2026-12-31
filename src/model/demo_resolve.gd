# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DemoResolve
extends RefCounted
## The control server of `--demo`: it answers the resolve view's requests as a real one would,
## with the same shapes, and touches nothing. Every lever can be walked through here: the
## preview, the confirmation, the line in the log, the way back. Its levers stand at different
## levels (one is off, one wants a backend) so each mark and chip can be seen.

const PREVIEW_SECONDS := 60.0
const AUDIT_MOST := 40
const LEVELS := {"exec-host-override": ResolveLevers.OFF, "store-gc-now": ResolveLevers.OPERATOR}
const PRICE := 0.81

var audit: Array[Dictionary] = []
## What a way back would undo: {"lever|target": {lever, target, until}}.
var standing := {}
var changes := [
	{"id": "server-41", "what": "server 0.9.3 -> 0.9.4", "at": 0.0, "by": "release", "rollback": {"registered": true, "proved_at": 0.0}},
	{"id": "pool-arm-12", "what": "arm pool: 8 -> 16 vcpus", "at": 0.0, "by": "release", "rollback": {"registered": false, "proved_at": 0.0}},
]
## The planner's inputs of the scene.
var solver := DemoSolverInputs.new()
var _tokens := {}
var _seq := 0
var _token := 0


func _init(now: float = 0.0) -> void:
	changes[0]["at"] = now - 5400.0
	changes[0]["rollback"]["proved_at"] = now - 5000.0
	changes[1]["at"] = now - 86400.0
	solver = DemoSolverInputs.new(now)


## `GET /control/resolve` at `clock` seconds of the scene, `now` on the wall.
func document(clock: float, now: float) -> Dictionary:
	for key: String in standing.keys():
		var until := float(standing[key].get("until", 0.0))
		if until > 0.0 and now >= until:
			_log(now, "", str(standing[key]["lever"]), standing[key]["target"], "ended by itself", "ok", "", {})
			standing.erase(key)
	var levers := []
	for lever in ResolveLevers.new().levers:
		var row := {"id": lever.id, "level": LEVELS.get(lever.id, ResolveLevers.SHARED), "enabled": true, "needs": ""}
		if row["level"] == ResolveLevers.OFF:
			row["enabled"] = false
		if lever.id == "pin-scaler-min":
			row["bounds"] = {"low": 0, "high": 8, "default": 2, "minutes": 30, "minutes_most": 60}
		if lever.id in ["exec-host-override", "hold-node", "drain-worker"]:
			row["bounds"] = {"minutes": 30, "minutes_most": 120}
		levers.append(row)
	return {"known": true, "cluster": "atlas", "mode": "dry-run", "key": false, "operator": true, "levers": levers,
		"triage": DemoIncidents.triage(clock), "audit": audit, "changes": changes, "standing": standing.values()}


## A POST of the resolve view: {ok, answer}.
func post(path: String, body: Dictionary, now: float) -> Dictionary:
	var lever := ResolveLevers.new().by_id(str(body.get("lever", "")))
	var target: Dictionary = body.get("target", {}) if body.get("target") is Dictionary else {}
	var name := str(target.get("name", target.get("id", "")))
	match path:
		ResolveDesk.READ:
			if lever == null or lever.changes():
				return _refuse("no such read")
			return {"ok": true, "answer": {"ok": true, "lever": lever.id, "lines": _read(lever.id, name)}}
		ResolveDesk.PREVIEW:
			if lever == null or not lever.changes():
				return _refuse("no such lever")
			if LEVELS.get(lever.id, "") == ResolveLevers.OFF:
				return _refuse("%s is off" % lever.id)
			if str(body.get("by", "")).is_empty() or str(body.get("reason", "")).is_empty():
				return _refuse("an operator and a reason first")
			if not lever.needs.is_empty() and name.is_empty():
				return _refuse("pick a %s first" % lever.needs)
			var undo: bool = body.get("undo") is bool and body["undo"]
			if lever.id == SolverInputs.LEVER:
				var wanted: Dictionary = body["changes"] if body.get("changes") is Dictionary else {}
				var refused := solver.rejected(wanted)
				if wanted.is_empty() or not refused.is_empty():
					return _refuse("nothing to change" if wanted.is_empty() else "%s: %s" % [refused[0]["name"], refused[0]["why"]])
				if int(body.get("expect_revision", solver.revision)) != solver.revision:
					return _refuse("the inputs changed meanwhile: look again")
			var answer := _preview(lever, name, body, undo)
			if answer.has("error"):
				return _refuse(str(answer["error"]))
			_token += 1
			answer["token"] = "demo-%d" % _token
			answer["lever"] = lever.id
			answer["target"] = target
			answer["expires_in"] = PREVIEW_SECONDS
			_tokens[answer["token"]] = {"lever": lever, "target": target, "body": body, "undo": undo, "at": now, "answer": answer}
			return {"ok": true, "answer": answer}
		ResolveDesk.APPLY:
			var held: Dictionary = _tokens.get(str(body.get("token", "")), {})
			if held.is_empty() or now - float(held["at"]) > PREVIEW_SECONDS:
				return _refuse("no such preview, or it ran out")
			_tokens.erase(str(body.get("token", "")))
			var pulled: ResolveLevers.Lever = held["lever"]
			var preview: Dictionary = held["answer"]
			if str(preview.get("confirm", "")) == ResolveLevers.TYPE and str(body.get("typed", "")) != str(preview.get("phrase", "")):
				return _refuse("the name typed is not %s" % preview.get("phrase", ""))
			var key := "%s|%s" % [pulled.id, held["target"].get("id", "")]
			var way_back := {}
			if pulled.id == SolverInputs.LEVER:
				var applied := solver.apply(held["body"]["changes"], str(body.get("by", "")), str(body.get("reason", "")), now)
				var made := _log(now, str(body.get("by", "")), pulled.id, {"name": "%d inputs" % applied.size()}, str(body.get("reason", "")), "ok", "", {})
				return {"ok": true, "answer": {"ok": true, "seq": made["seq"], "outcome": "ok", "lines": ["applied at the next plan"], "applied": applied}}
			if pulled.id == SolverInputs.KILL:
				solver.advisory(str(body.get("by", "")), str(body.get("reason", "")), now, held["undo"])
			if held["undo"]:
				standing.erase(key)
			elif not pulled.undo.is_empty():
				var minutes := int(held["body"].get("minutes", 0))
				standing[key] = {"lever": pulled.id, "target": held["target"], "until": now + minutes * 60.0 if minutes > 0 else 0.0, "by": str(body.get("by", ""))}
				way_back = {"lever": pulled.id, "target": held["target"], "word": pulled.undo}
			var text := "would run: %s" % preview.get("runs", "")
			var row := _log(now, str(body.get("by", "")), pulled.id + (" " + pulled.undo if held["undo"] else ""), held["target"], str(body.get("reason", "")), "dry-run", text, way_back)
			return {"ok": true, "answer": {"ok": true, "seq": row["seq"], "outcome": "dry-run", "lines": [text, "nothing was changed: this is the demo"], "undo": way_back}}
	return _refuse("no such path")


static func _refuse(why: String) -> Dictionary:
	return {"ok": false, "answer": {"error": why}}


func _log(now: float, by: String, lever: String, target: Dictionary, reason: String, outcome: String, text: String, way_back: Dictionary) -> Dictionary:
	_seq += 1
	var row := {"seq": _seq, "at": now, "by": by, "lever": lever, "target": str(target.get("name", target.get("id", ""))), "reason": reason, "outcome": outcome, "text": text, "undo": way_back}
	audit.push_front(row)
	if audit.size() > AUDIT_MOST:
		audit.resize(AUDIT_MOST)
	return row


func _preview(lever: ResolveLevers.Lever, name: String, body: Dictionary, undo: bool) -> Dictionary:
	if undo:
		return {"will": ["%s: %s" % [name if name else lever.label, lever.undo]], "runs": "%s --%s %s" % [lever.id, lever.undo, name], "loses": 0, "undo": "", "confirm": ResolveLevers.PRESS}
	var minutes := int(body.get("minutes", 0))
	var value := int(body.get("value", 0))
	var answer := {"loses": 0, "undo": lever.undo, "confirm": lever.confirm, "phrase": name if name else lever.id}
	if minutes > 0:
		answer["ends_in"] = minutes * 60.0
	match lever.id:
		"retry-build":
			answer.merge({"will": ["re-queue build %s" % name], "runs": "builds retry %s" % name}, true)
		"rerun-evaluation":
			answer.merge({"will": ["a new evaluation of the same commit", "the old one stays as it is"], "runs": "evaluation retry %s" % name}, true)
		"drain-worker":
			answer.merge({"will": ["no new builds go to %s" % name, "its 14 running builds finish"], "runs": "worker drain %s" % name}, true)
		"hold-node":
			answer.merge({"will": ["no new jobs on %s" % name, "its 2 running jobs finish"], "runs": "node update %s state=drain" % name}, true)
		"pin-scaler-min":
			answer.merge({"will": ["%s minimum 1 -> %d nodes" % [name, value], "+$%.2f an hour while pinned" % (maxi(value - 1, 0) * PRICE), "the scaler's own minimum returns after"], "runs": "scaler %s min=%d for %dm" % [name, value, minutes], "cost_per_hour": maxi(value - 1, 0) * PRICE}, true)
		"exec-host-override":
			answer.merge({"will": ["%s stays on" % name], "runs": "host hold %s %dm" % [name, minutes]}, true)
		"healer-pause-rule":
			answer.merge({"will": ["the healer watches and retries nothing", "its breaker is reset on resume"], "runs": "healer mode observe"}, true)
		"solver-kill-switch":
			answer.merge({"will": ["the planner only advises", "the scalers get their own bounds back"], "runs": "planner advisory"}, true)
		"solver-inputs":
			var wanted: Dictionary = body["changes"] if body.get("changes") is Dictionary else {}
			answer.merge({"will": ["%d inputs change at the next plan" % wanted.size()], "runs": "", "confirm": ResolveLevers.PRESS}, true)
		"abort-evaluation":
			answer.merge({"will": ["stops 31 running builds", "the evaluation ends as aborted"], "runs": "evaluation abort %s" % name, "loses": 31}, true)
		"release-orphan-builds":
			answer.merge({"will": ["re-queue the 14 builds %s holds" % name, "each is listed in the log"], "runs": "builds retry (14 of %s)" % name, "loses": 0}, true)
		"restart-worker":
			answer.merge({"will": ["restart %s" % name, "its 14 held builds are dispatched again"], "runs": "worker restart %s" % name, "loses": 14}, true)
		"store-gc-now":
			answer.merge({"will": ["collect garbage, 50 GB at most", "paths in use are kept"], "runs": "storage collect --max 50G"}, true)
		"rollback-live-change":
			var change := {}
			for row: Dictionary in changes:
				if row["id"] == body.get("target", {}).get("id", ""):
					change = row
			if change.is_empty() or not change["rollback"]["registered"]:
				return {"error": "no rollback registered"}
			answer.merge({"will": ["undo: %s" % change["what"], "the registered rollback, proved by a dry run"], "runs": "rollback %s" % change["id"], "phrase": change["id"]}, true)
		_:
			answer.merge({"will": [lever.label], "runs": lever.id}, true)
	return answer


static func _read(id: String, name: String) -> Array:
	match id:
		"evaluation-failures":
			return ["3 of 42 builds failed", "render-tiles  ·  error: linker `cc` not found", "test-core-2  ·  FAILED tests/sync.rs:88 timed out after 60 s", "docs  ·  error: hash mismatch in fixed-output derivation"]
		"queue-reasons":
			return ["%s: 14 jobs wait" % name, "9  Resources  ·  no free node", "5  Priority  ·  behind the 9", "oldest 6m · nodes 4 of 4"]
		"node-inspect":
			return ["%s: pod Running · daemon answers" % name, "disk 61% · load 7.2 of 16", "last event 4m: Pulled"]
		"pod-reason":
			return ["%s: Pending 5m" % name, "ImagePullBackOff · registry answered 429", "3 pulls tried, next in 80 s"]
		"healer-recent":
			return ["mode live · breaker closed · 2 of 4 this hour", "3:02  retry   test-core-1  host fault", "2:57  declined  lint  the code's own", "2:41  retry   compile-cli  host fault"]
		"storage-use":
			return ["cache atlas  ·  61% of 2 TB", "builder-2 store  ·  91% of 200 GB", "last collection 2h ago: freed 38 GB"]
		"feed-status":
			return ["fleet feed: live, 0.9 s a poll", "control: answers"]
		"live-changes":
			return ["2 changes live, 1 with a rollback registered"]
	return []

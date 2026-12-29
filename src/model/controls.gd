# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Controls
extends RefCounted
## Snapshot of a control server, the operator side of the console: the ARMED toggle and how long it
## stays on, the selected node and job, the control groups with their
## live lines and their actions (a key, a label, what each needs, whether it may run now and why
## not), the newest results. Parsed from the JSON the server answers on `GET /control/state`, see
## README. The arm window is the server's own two-press rule, mirrored here for the countdown. Pure.

## Seconds an arm stays open when the server names no window of its own.
const ARM_SECONDS := 10.0
## Newest results kept for the panel.
const RESULTS := 12
## The toggle's key and the panel's own key; every action carries its key from the server.
const KEY_ARMED := "A"
const KEY_PANEL := "C"
## The console's own keys, bound whatever is shown (main.gd's key map, the README's table): ARMED,
## the fleet band, the controls panel, the flat view, the feeds over the tree, the list, the moons,
## quit and copy. A control the server spells with one of them yields: the key keeps its meaning,
## the control keeps its button and loses its key.
const GLOBAL_KEYS := {"A": "ARMED", "B": "fleet band", "C": "controls panel", "F": "flat view", "G": "feeds over the tree", "L": "list", "M": "moons", "Q": "quit", "Y": "copy"}


## One control: the dashboard's own key and label, what it needs selected, whether the server arms it
## on the first press and runs it on the second, whether it changes anything (needs ARMED), whether
## the fire carries a reason line, and whether it may run right now (`enabled`, else `hint` says why).
class Action:
	var id := ""
	var key := ""
	var label := ""
	var needs := ""
	var two_press := false
	var mutates := false
	var reason := false
	var elevated := false
	var enabled := false
	var hint := ""
	var armed_left := 0.0
	## What the fire's text line asks for when the control takes one (a number, minutes); "" for
	## the plain reason line.
	var prompt := ""

	func caption() -> String:
		return "%s  %s" % [key, label] if key else label


## A group of controls for one kind of body: `moon` (a fleet host; the default), `worker`,
## `evaluation`, `build`; a worker group may be for one role of worker only (`dispatcher`,
## `exec_host`).
class Group:
	var id := ""
	var title := ""
	var kind := "moon"
	var role := ""
	var lines: PackedStringArray = []
	var actions: Array[Action] = []


## What an arm answered: the control and its key, the target, the server's confirm text, the exact
## command the fire runs, and the seconds the window stays open, counted from `since`.
class Pending:
	var id := ""
	var key := ""
	var target := ""
	var confirm := ""
	var runs := ""
	var seconds := ARM_SECONDS
	var since := 0.0
	var reason := false
	var prompt := ""

	func left(now: float) -> float:
		return maxf(0.0, seconds - (now - since))

	func open(now: float) -> bool:
		return left(now) > 0.0


## Whether a server has answered at all (a snapshot was parsed).
var answered := false
var armed := false
var armed_for := 0.0
var cluster := ""
var hold := false
var hold_mismatch := false
var busy := ""
var action := ""
var result := ""
## The one body the server holds selected: a node or a job by name, any other by kind, id and name
## ("" without one). The server replaces the whole selection on every select.
var selected_node := ""
var selected_job := ""
var selected_kind := ""
var selected_id := ""
var selected_name := ""
var selected_role := ""
var nodes: Array[Dictionary] = []
var jobs: Array[Dictionary] = []
var groups: Array[Group] = []
## Newest last: {at, text}.
var results: Array[Dictionary] = []
var poll_error := ""
## The server's log position at this snapshot (`log_seq`); every result row carries its `seq`.
var log_seq := 0
## The newest inspect of each fleet host: {node: {at, ok, summary, lines}}.
var inspections := {}
## The smart-retry healer's numbers (HealFacts.parse of the snapshot's `heal` object; {} without one).
var heal := {}
## The AUTOVON controls' state (AutovonFacts.parse of the snapshot's `autovon` object; {} without one).
var autovon := {}
## The pull request of the merge-queue entry the server holds with its selected queue (0 for none).
var selected_pr := 0
## When the snapshot arrived (unix seconds); the countdowns run from it.
var received := 0.0


static func parse(snapshot: Variant) -> Controls:
	var controls := Controls.new()
	if not snapshot is Dictionary:
		return controls
	controls.answered = true
	controls.armed = _flag(snapshot.get("armed", false))
	controls.armed_for = _number(snapshot.get("armed_for"))
	controls.cluster = _text(snapshot.get("cluster"))
	controls.hold = _flag(snapshot.get("hold", false))
	controls.hold_mismatch = _flag(snapshot.get("hold_mismatch", false))
	controls.busy = _text(snapshot.get("busy"))
	controls.action = _text(snapshot.get("action"))
	controls.result = _text(snapshot.get("result"))
	var selected: Variant = snapshot.get("selected", snapshot.get("selection"))
	if selected is Dictionary:
		controls.selected_node = _text(selected.get("node"))
		controls.selected_job = _text(selected.get("job"))
		controls.selected_kind = _text(selected.get("kind")).to_lower()
		controls.selected_id = _text(selected.get("id"))
		controls.selected_name = _text(selected.get("name"))
		controls.selected_role = _text(selected.get("role")).to_lower()
		controls.selected_pr = int(_number(selected.get("pr")))
	for row in _rows(snapshot.get("nodes")):
		controls.nodes.append({"name": _text(row.get("name")), "state": _text(row.get("state")), "reason": _text(row.get("reason")), "partition": _text(row.get("partition"))})
	for row in _rows(snapshot.get("jobs")):
		controls.jobs.append({"id": _text(row.get("id")), "name": _text(row.get("name")), "state": _text(row.get("state")).to_lower(), "elapsed": _text(row.get("elapsed")),
			"node": _text(row.get("node")), "partition": _text(row.get("partition")), "user": _text(row.get("user"))})
	for row in _rows(snapshot.get("groups")):
		var group := Group.new()
		group.id = _text(row.get("id"))
		group.title = _text(row.get("title"))
		var kind := _text(row.get("kind")).to_lower()
		group.kind = kind if kind else "moon"
		group.role = _text(row.get("role")).to_lower()
		for line in row.get("lines") if row.get("lines") is Array else []:
			if line is String and line:
				group.lines.append(line)
		for entry in _rows(row.get("controls")):
			var action := Action.new()
			action.id = _text(entry.get("id"))
			action.key = _text(entry.get("key")).to_upper()
			if GLOBAL_KEYS.has(action.key):
				action.key = ""
			action.label = _text(entry.get("label"))
			action.needs = _text(entry.get("needs"))
			action.two_press = _flag(entry.get("two_press", false))
			action.mutates = _flag(entry.get("mutates", false))
			action.reason = _flag(entry.get("reason", false))
			action.elevated = _flag(entry.get("elevated", false))
			action.enabled = _flag(entry.get("enabled", false))
			action.hint = _text(entry.get("hint"))
			action.armed_left = _number(entry.get("armed_left"))
			action.prompt = _text(entry.get("prompt"))
			if action.id:
				group.actions.append(action)
		controls.groups.append(group)
	for row in _rows(snapshot.get("results")):
		controls.results.append({"seq": int(_number(row.get("seq"))), "at": _text(row.get("at")), "text": _text(row.get("text"))})
	if controls.results.size() > RESULTS:
		controls.results = controls.results.slice(controls.results.size() - RESULTS)
	controls.poll_error = _text(snapshot.get("poll_error"))
	controls.log_seq = int(_number(snapshot.get("log_seq")))
	var inspections: Variant = snapshot.get("inspections")
	if inspections is Dictionary:
		for node in inspections:
			var entry: Variant = inspections[node]
			if entry is Dictionary:
				var lines := PackedStringArray()
				for line in (entry.get("lines") if entry.get("lines") is Array else []):
					lines.append(str(line))
				controls.inspections[str(node)] = {"at": _text(entry.get("at")), "ok": _flag(entry.get("ok", false)), "summary": _text(entry.get("summary")), "lines": lines}
	controls.heal = HealFacts.parse(snapshot.get("heal"))
	controls.autovon = AutovonFacts.parse(snapshot.get("autovon"))
	return controls


## Whether a server has answered at all.
func known() -> bool:
	return answered


## The newest inspect of a fleet host ({} without one).
func inspection_of(node: String) -> Dictionary:
	return inspections.get(node, {})


## Seconds the ARMED toggle still has at `now`, counted down from the snapshot; 0 when off.
func armed_left(now: float) -> float:
	return maxf(0.0, armed_for - (now - received)) if armed else 0.0


## The dictionary the header's ops row reads: the live ARMED countdown, the hold.
func header(now: float) -> Dictionary:
	return {"armed_for": armed_left(now), "hold": hold, "alerts": 0}


func actions() -> Array[Action]:
	var result_: Array[Action] = []
	for group in groups:
		result_.append_array(group.actions)
	return result_


func action_of(id: String) -> Action:
	for candidate in actions():
		if candidate.id == id:
			return candidate
	return null


## The groups for one kind of body.
func groups_of(kind: String) -> Array[Group]:
	var result: Array[Group] = []
	for group in groups:
		if group.kind == kind:
			result.append(group)
	return result


## The kind of body an action applies to ("" for an unknown action).
func kind_of(id: String) -> String:
	for group in groups:
		for candidate in group.actions:
			if candidate.id == id:
				return group.kind
	return ""


## The action behind a key (case does not matter) among the groups of a kind (every group when
## the kind is empty); null when no action has it.
func by_key(key: String, kind: String = "") -> Action:
	var wanted := key.to_upper()
	for group in (groups_of(kind) if kind else groups):
		for candidate in group.actions:
			if candidate.key == wanted:
				return candidate
	return null


func jobs_on(node: String) -> Array[Dictionary]:
	return jobs.filter(func(job: Dictionary) -> bool: return job["node"] == node)


## The server's one selection in a few words: `node x86-3`, `job 42`, `evaluation gobgp.nix`, or that
## there is none.
func selection_text() -> String:
	if selected_node:
		return "node %s" % selected_node
	if selected_job:
		return "job %s" % selected_job
	if selected_kind and selected_id:
		return "%s %s" % [selected_kind, selected_name if selected_name else selected_id.substr(0, 8)]
	return "nothing selected"


## The pending arm from the server's answer to `POST /control/arm`, its window counted from `now`.
static func pending_from(answer: Dictionary, now: float, key: String = "") -> Pending:
	var pending := Pending.new()
	pending.id = _text(answer.get("control"))
	pending.key = key.to_upper()
	pending.target = _text(answer.get("target"))
	pending.confirm = _text(answer.get("confirm"))
	pending.runs = _text(answer.get("runs"))
	pending.reason = _flag(answer.get("reason", false))
	var seconds := _number(answer.get("seconds"))
	pending.seconds = seconds if seconds > 0.0 else ARM_SECONDS
	pending.since = now
	return pending


## The key's letter for a keyboard event's keycode, upper case (`D` for KEY_D).
static func key_name(keycode: int) -> String:
	return OS.get_keycode_string(keycode).to_upper()


static func _rows(list: Variant) -> Array:
	return list.filter(func(row): return row is Dictionary) if list is Array else []


static func _text(value: Variant) -> String:
	return "" if value == null else str(value)


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


## A JSON flag: true only for a true boolean or a number other than zero.
static func _flag(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return false

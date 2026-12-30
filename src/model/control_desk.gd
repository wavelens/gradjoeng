# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name ControlDesk
extends RefCounted
## The operator's desk behind the controls panel: the latest server state, the one pending arm (the
## dashboard's first press, with the server's own confirm text and the exact command the second
## press runs), the notice line and what every press means. A press on an action's key arms it; the
## same key again while the window is open fires it; another key arms that one instead; `A` toggles
## ARMED. A control that changes nothing (`direct`) runs on the first press: its arm's answer sends
## the fire, with no confirm and no window. Every step that changes something is a request for the control server, `{path, body}`,
## which the caller sends (ControlPoll.post) and answers through answer(). Pure, no nodes.

const PATH_ARM := "/control/arm"
const PATH_FIRE := "/control/fire"
const PATH_ARMED := "/control/armed"
const PATH_SELECT := "/control/select"
## Seconds between state polls while a fired control's outcome is awaited, and how long at most.
const OUTCOME_POLL := 1.0
const OUTCOME_WAIT := 180.0
## Seconds a notice stays on the panel.
const NOTICE_SECONDS := 20.0
## The server's own words for a control held back by the toggle.
const HINT_ARMED_OFF := "ARMED off"
## The line of a kind the server has no controls for yet.
const NO_ACTIONS := "no actions yet"
## What a control may need that the server takes as a selection of the highlighted body itself.
const BODY_NEEDS := ["evaluation", "build", "worker", "exec", "queue"]
const NO_SERVER := "controls: no server answer yet"
const NOTHING_HIGHLIGHTED := "nothing highlighted: click a server, worker, exec job, slurm node, evaluation, merge queue, cache, substituter or build to follow it, or pick it in the list (l); hovering picks nothing"

var controls := Controls.new()
var pending: Controls.Pending = null
## The reason line typed for a fire that carries one.
var reason := ""
## The latest notice (a refusal, a lapse, a sent fire), when it was set and whether it is an error.
var notice := ""
var notice_at := -INF
var notice_error := false
## The path of the request still unanswered, so a button cannot be pressed twice.
var awaiting := ""
## What the console highlights now (the list's row, else the followed body): its kind,
## id, name, read-only facts and, for a worker, its role in the fleet (`dispatcher`, `exec_host`,
## ""). The panel shows that kind's (and role's) controls.
var highlight := {"kind": "", "id": "", "name": "", "lines": PackedStringArray(), "role": ""}
## An arm that waits for the server to take the highlighted body as its selection first.
var _arm_after_select := ""
## The merge-queue entry the operator picked on a queue's lane (a click): the queue's id and the
## entry's number, title, state and position; the server takes it with the queue's select, and
## the entry controls (the bump, remove, re-queue, the direct merge) run on it. {} for none.
var pick := {}
## Whether this console made the server's selection (a select it sent was taken): only then is
## that selection shown, as the fleet controls' target.
## The control fired (or refused) last: its id and target, the server's log position at the fire,
## when, and its outcome: "" while the server's RESULT line is awaited, then that line's text; a
## refusal or a held-back control lands here at once with `ok` false.
var fired := {}
## Lines for the feed since the last take: {text, tone}.
var _news: Array[Dictionary] = []
## The control of the arm or fire last sent, for a refusal's outcome line.
var _requested := ""
var _hurried := -INF
## The fire whose whole answer was asked for already (see result_due).
var _result_taken := ""


func update(snapshot: Controls) -> void:
	controls = snapshot
	if controls.known():
		answered_before = true
	_take_outcome()
	if pending and controls.action_of(pending.id) == null:
		pending = null


## The pending arm, or null once its window closed.
func open_pending(now: float) -> Controls.Pending:
	return pending if pending and pending.open(now) else null


func set_highlight(kind: String, id: String, name: String = "", lines: PackedStringArray = PackedStringArray(), role: String = "", label: String = "") -> void:
	highlight = {"kind": kind, "id": id, "name": name if name else id, "lines": lines, "role": role, "label": label if label else Celestials.label_of(kind)}


## What the console highlights: the list's cursor row while the list shows, else the body the
## camera follows (a click on it, Enter on its row), else the server (the camera rests on it).
## Never the body under the pointer: a hover changes nothing an action key acts on, so a stray
## pointer cannot put the wrong body under an armed key. The server's own selection never stands
## in either.
static func highlighted(list_row: Dictionary, focus_kind: String, focus_id: String, focus_active: bool) -> Dictionary:
	if not list_row.is_empty():
		return {"kind": str(list_row.get("kind", "")), "id": str(list_row.get("id", ""))}
	if focus_active:
		return {"kind": focus_kind, "id": focus_id}
	return {"kind": "sun", "id": ""}


## The kind the panel shows controls for: the highlighted body's ("" with nothing highlighted).
func active_kind() -> String:
	return highlight["kind"]


## The groups the panel shows: the active kind's controls (a worker's: the groups of its role and
## the ones for every worker); a kind the server has none for shows one group that says so (or
## that no server has answered yet). Nothing with nothing highlighted.
func groups() -> Array[Controls.Group]:
	var kind := active_kind()
	if kind == "":
		return []
	var own: Array[Controls.Group] = []
	for group in controls.groups_of(kind):
		if group.role == "" or group.role == highlight["role"]:
			own.append(group)
	if not own.is_empty():
		return own
	var group := Controls.Group.new()
	group.id = kind
	group.title = Celestials.label_of(kind).to_upper()
	group.kind = kind
	group.lines = PackedStringArray([NO_SERVER if not controls.known() else NO_ACTIONS])
	return [group]


## The panel's header: what is highlighted, else what could be.
func header_text() -> String:
	if highlight["kind"]:
		return "highlighted: %s" % Celestials.title_of(highlight["label"], highlight["name"])
	return NOTHING_HIGHLIGHTED


## The highlighted body's read-only facts (the panel's inspect lines); a fleet host's end with its
## newest inspect, the server's lines under `inspected <time>:`.
func facts() -> PackedStringArray:
	var lines := PackedStringArray(highlight["lines"])
	if highlight["kind"] == "moon":
		var inspection: Dictionary = controls.inspection_of(highlight["id"])
		if not inspection.is_empty():
			lines.append("inspected %s:" % inspection["at"])
			lines.append_array(inspection["lines"])
	return lines


## The outcome line of a control: "" unless it is the one fired last; `running… N s` until the
## server's RESULT line for it arrives, then that line's text (a refusal's words at once).
func outcome_text(id: String, now: float) -> String:
	if fired.is_empty() or fired["id"] != id:
		return ""
	if fired["done"]:
		return fired["outcome"]
	return "running… %d s" % int(now - fired["at"])


## The fired control whose whole answer the server now holds, once per fire: {control, target}
## when a fire the server ran is done and was not asked for yet, else {} (a refusal has no answer
## on the server).
func result_due() -> Dictionary:
	if fired.is_empty() or not fired["done"] or fired.get("refused", false):
		return {}
	var key := "%s %s %d %s" % [fired["id"], fired["target"], fired["since_seq"], fired["at"]]
	if key == _result_taken:
		return {}
	_result_taken = key
	return {"control": fired["id"], "target": fired["target"]}


## Whether the control's outcome line is bad news (a failure, a refusal, a held-back control).
func outcome_error(id: String) -> bool:
	return not fired.is_empty() and fired["id"] == id and not fired["ok"]


## Whether the state should be polled now: once a second while a fired control's outcome is awaited.
func wants_poll(now: float) -> bool:
	if fired.is_empty() or fired["done"] or now - fired["at"] > OUTCOME_WAIT or now - _hurried < OUTCOME_POLL:
		return false
	_hurried = now
	return true


## The lines for the feed since the last take ({text, tone}), taken once.
func take_news() -> Array[Dictionary]:
	var news := _news.duplicate()
	_news.clear()
	return news


func _outcome(id: String, target: String, outcome: String, ok: bool, done: bool, now: float) -> Dictionary:
	return {"id": id, "target": target, "since_seq": controls.log_seq, "at": now, "outcome": outcome, "ok": ok, "done": done}


## The fired control's RESULT line, once the state carries it: the first RESULT for the control and
## its target after the FIRE line logged after the fire (older lines are another run's).
func _take_outcome() -> void:
	if fired.is_empty() or fired["done"]:
		return
	var fire_seq := -1
	for row in controls.results:
		var seq: int = row.get("seq", 0)
		if seq <= fired["since_seq"]:
			continue
		var text: String = row["text"]
		if text.begins_with("FIRE %s %s" % [fired["id"], fired["target"]]):
			fire_seq = seq
		elif fire_seq >= 0 and seq > fire_seq and text.begins_with("RESULT %s %s:" % [fired["id"], fired["target"]]):
			var outcome := text.substr(text.find(":") + 1).strip_edges()
			fired["outcome"] = outcome
			fired["ok"] = not (outcome.begins_with("✗") or outcome.contains("failed") or outcome.contains("refused"))
			fired["done"] = true
			_news.append({"text": "%s %s: %s" % [fired["id"], fired["target"], outcome], "tone": "good" if fired["ok"] else "bad"})
			return


## Whether a host's jobs belong on the panel: a fleet host is highlighted (its own jobs, whatever the
## server holds selected).
func shows_node_jobs() -> bool:
	return active_kind() == "moon"


## Whether a key means something on the desk: the ARMED toggle or an action's key among the shown groups.
func handles(key: String) -> bool:
	var wanted := key.to_upper()
	if wanted == Controls.KEY_ARMED:
		return true
	return action_by_key(wanted) != null


## The action behind a key among the groups the panel shows (null when none has it).
func action_by_key(key: String) -> Controls.Action:
	var wanted := key.to_upper()
	for group in groups():
		for candidate in group.actions:
			if candidate.key == wanted:
				return candidate
	return null


## A key press: `A` toggles ARMED; an action's key (of the active kind) fires it while its arm is
## open, else arms it.
func press(key: String, now: float) -> Dictionary:
	var wanted := key.to_upper()
	if wanted == Controls.KEY_ARMED:
		return toggle_armed()
	var action := action_by_key(wanted)
	if action == null:
		return {}
	return activate(action.id, now)


## The action's button: fires it while its arm is open, else arms it. A highlighted body the
## server does not hold selected yet is selected first; the arm follows the server's answer.
func activate(id: String, now: float) -> Dictionary:
	var action := controls.action_of(id)
	if action == null:
		return {}
	if pending and pending.id == id:
		return fire(now)
	if awaiting:
		return {}
	var select := _selection_for(action)
	if not select.is_empty():
		pending = null
		_arm_after_select = id
		awaiting = PATH_SELECT
		return select
	if not action.enabled:
		var why := action.hint if action.hint else "not available now"
		_notify("%s: %s" % [action.label, why], true, now)
		fired = _outcome(action.id, highlight["id"], why, false, true, now)
		return {}
	pending = null
	awaiting = PATH_ARM
	_requested = action.id
	return {"path": PATH_ARM, "body": {"control": action.id}}


## Whether a control runs on its first press: it changes nothing and takes no text line, so there
## is nothing to confirm (the arm still goes out, as the server's protocol asks, and its answer
## sends the fire at once).
static func direct(action: Controls.Action) -> bool:
	return action != null and not action.mutates and not action.reason and action.prompt == ""


## Whether the action's button may be pressed: the server allows it, or the server only lacks the
## selection the console makes for it on the press (the highlighted body fits what it needs) and
## ARMED is on when the action changes something. The server's other guards stand.
func usable(action: Controls.Action) -> bool:
	if action.enabled:
		return true
	if _selection_for(action).is_empty():
		return false
	return controls.armed or not action.mutates


## The button's tooltip: the server's reason while it is held back, what the press does otherwise.
func usable_hint(action: Controls.Action) -> String:
	if not usable(action):
		return action.hint
	if not action.enabled:
		return "selects %s first" % highlight["name"] + (", then arms" if action.two_press and not direct(action) else "")
	return "runs on the second press" if action.two_press and not direct(action) else ""


## The select the server needs before the action can target the highlighted body: a highlighted
## fleet host that is not the server's node yet, a dispatching worker or exec host it does
## not hold selected yet, an evaluation, a build or a plain worker it does not hold yet ({} when
## none is needed).
func _selection_for(action: Controls.Action) -> Dictionary:
	var kind := controls.kind_of(action.id)
	if kind != highlight["kind"] or highlight["id"] == "":
		return {}
	if kind == "moon" and action.needs == "node" and controls.selected_node != highlight["id"]:
		return select_node(highlight["id"])
	if kind == "worker" and action.needs in ["partition", "exec_host"] and controls.selected_id != highlight["id"]:
		return select_worker(highlight["id"], highlight["name"])
	if kind == "queue" and (controls.selected_id != highlight["id"] or controls.selected_pr != pick_number(highlight["id"])):
		return select_queue(highlight["id"], highlight["name"])
	if action.needs in BODY_NEEDS and controls.selected_id != highlight["id"]:
		return select_body(kind, highlight["id"], highlight["name"])
	return {}


## The number of the entry picked on this queue's lane (0 for none, or a pick on another queue).
func pick_number(queue_id: String) -> int:
	return int(pick.get("number", 0)) if str(pick.get("id", "")) == queue_id else 0


## A click on an entry of the highlighted queue's lane: the pick, and the select that hands it to
## the server ({} when the server holds it already). The entry: {number, title, state, position}.
func pick_entry(queue_id: String, queue_name: String, entry: Dictionary) -> Dictionary:
	pick = {"id": queue_id, "number": int(entry.get("number", 0)), "title": str(entry.get("title", "")), "state": str(entry.get("state", "")), "position": int(entry.get("position", 0))}
	if controls.selected_kind == "queue" and controls.selected_id == queue_id and controls.selected_pr == pick["number"]:
		return {}
	if awaiting:
		return {}
	awaiting = PATH_SELECT
	return select_queue(queue_id, queue_name)


## A merge queue (its repository) as the server's target, with the entry picked on its lane.
func select_queue(id: String, name: String) -> Dictionary:
	var body := {"kind": "queue", "id": id, "name": name}
	if pick_number(id) > 0:
		body["pr"] = pick["number"]
		body["title"] = pick["title"]
		body["state"] = pick["state"]
		body["position"] = pick["position"]
	return {"path": PATH_SELECT, "body": body}


## The second press: the fire, with the reason line when the action carries one.
func fire(now: float) -> Dictionary:
	if pending == null:
		_notify("nothing is armed", true, now)
		return {}
	if not pending.open(now):
		var lapsed := pending
		pending = null
		_notify("%s: the %d s window lapsed, press %s again" % [lapsed.id, int(lapsed.seconds), lapsed.key], true, now)
		return {}
	if awaiting:
		return {}
	var body := {"control": pending.id}
	if pending.reason and reason.strip_edges():
		body["reason"] = reason.strip_edges()
	awaiting = PATH_FIRE
	_requested = pending.id
	return {"path": PATH_FIRE, "body": body}


func cancel(now: float) -> void:
	if pending:
		_notify("%s cancelled" % pending.id, false, now)
	pending = null


func toggle_armed() -> Dictionary:
	if awaiting:
		return {}
	awaiting = PATH_ARMED
	return {"path": PATH_ARMED, "body": {"on": not controls.armed}}


func select_node(name: String) -> Dictionary:
	return {"path": PATH_SELECT, "body": {"node": name}}


func select_job(id: String) -> Dictionary:
	return {"path": PATH_SELECT, "body": {"job": id}}


## A worker as the server's target for the scaling and exec host controls.
func select_worker(id: String, name: String) -> Dictionary:
	return select_body("worker", id, name)


## A body of any kind the server has controls for (an evaluation, a build, a worker) as its target.
func select_body(kind: String, id: String, name: String) -> Dictionary:
	return {"path": PATH_SELECT, "body": {"kind": kind, "id": id, "name": name}}


## The server's answer to a request: an arm opens the pending window with the server's words, a fire
## closes it, the ARMED toggle lands in the state at once, a select lands too and sends the arm
## that waited for it (the request returned; {} otherwise), a refusal becomes the notice.
func answer(path: String, ok: bool, answer_: Dictionary, now: float) -> Dictionary:
	if path == awaiting:
		awaiting = ""
	if not ok:
		var error := str(answer_.get("error", "refused"))
		if path == PATH_ARM or path == PATH_FIRE:
			pending = null
			if _requested:
				fired = _outcome(_requested, str(answer_.get("target", "")), error, false, true, now)
				fired["refused"] = true
				_news.append({"text": "%s refused: %s" % [_requested, error], "tone": "bad"})
		_arm_after_select = ""
		_notify(error, true, now)
		return {}
	match path:
		PATH_ARM:
			var action := controls.action_of(str(answer_.get("control", "")))
			if direct(action):
				pending = null
				awaiting = PATH_FIRE
				_requested = action.id
				_notify("", false, now)
				return {"path": PATH_FIRE, "body": {"control": action.id}}
			pending = Controls.pending_from(answer_, now, action.key if action else "")
			pending.reason = action.reason if action else false
			pending.prompt = action.prompt if action else ""
			reason = ""
			_notify("", false, now)
		PATH_FIRE:
			var was := pending
			pending = null
			var id := str(answer_.get("control", was.id if was else _requested))
			var target := str(answer_.get("target", ""))
			var what := ("%s %s" % [id, target]).strip_edges()
			_notify("FIRE %s sent" % what, false, now)
			var done := Controls._flag(answer_.get("done", false))
			fired = _outcome(id, target, str(answer_.get("action", "")) if done else "", true, done, now)
			_news.append({"text": "%s sent" % what, "tone": "text"})
			if done:
				_news.append({"text": "%s: %s" % [what, fired["outcome"]], "tone": "good"})
		PATH_ARMED:
			controls.armed = Controls._flag(answer_.get("armed", false))
			controls.armed_for = Controls._number(answer_.get("armed_for"))
			controls.received = now
			_gate_armed()
			_notify("ARMED on for %d s" % int(controls.armed_for) if controls.armed else "ARMED off", false, now)
		PATH_SELECT:
			controls.selected_node = str(answer_.get("node", controls.selected_node))
			controls.selected_job = str(answer_.get("job", controls.selected_job))
			controls.selected_kind = str(answer_.get("kind", controls.selected_kind)).to_lower()
			controls.selected_id = str(answer_.get("id", controls.selected_id))
			controls.selected_name = str(answer_.get("name", controls.selected_name))
			controls.selected_role = str(answer_.get("role", controls.selected_role)).to_lower()
			controls.selected_pr = int(Controls._number(answer_.get("pr", controls.selected_pr)))
			if _arm_after_select:
				var next := _arm_after_select
				_arm_after_select = ""
				awaiting = PATH_ARM
				return {"path": PATH_ARM, "body": {"control": next}}
	return {}


## Once a frame: a window that closed unnoticed says so; a toggle that ran out gates the controls.
func tick(now: float) -> void:
	if pending and not pending.open(now):
		var lapsed := pending
		pending = null
		_notify("%s: the %d s window lapsed, press %s again" % [lapsed.id, int(lapsed.seconds), lapsed.key], true, now)
	if controls.armed and controls.armed_left(now) <= 0.0:
		controls.armed = false
		_gate_armed()


## The toggle's effect on the controls, applied here and now rather than on the next poll: off,
## every control that changes something is held back (the server's words) and a pending arm of one
## is dropped; on, the ones held back only by the toggle are free again (the server's other guards
## return with its next state).
func _gate_armed() -> void:
	for action in controls.actions():
		if not action.mutates:
			continue
		if not controls.armed:
			if action.enabled:
				action.enabled = false
				action.hint = HINT_ARMED_OFF
			action.armed_left = 0.0
		elif action.hint == HINT_ARMED_OFF:
			action.enabled = true
			action.hint = ""
	if not controls.armed and pending:
		var dropped := controls.action_of(pending.id)
		if dropped == null or dropped.mutates:
			pending = null


func notice_text(now: float) -> String:
	return notice if notice and now - notice_at < NOTICE_SECONDS else ""


## The badges above the controls: ARMED with its countdown (SAFE when off), HOLD, busy;
## `control: unreachable` until a server has answered.
func badges(now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not controls.known():
		result.append({"text": "control: unreachable", "tone": "error"} if answered_before else {"text": "view only", "tone": "dim"})
		return result
	var left := controls.armed_left(now)
	result.append({"text": "ARMED %ds" % ceili(left), "tone": "armed"} if left > 0.0 else {"text": "SAFE", "tone": "dim"})
	if controls.hold:
		result.append({"text": "HOLD", "tone": "warn"})
	if controls.busy:
		result.append({"text": "busy: %s" % controls.busy, "tone": "warn"})
	return result


## Whether there is no control server to speak of: none configured, or one that has never
## answered since the start. The panel then says so once, dimly (VIEW_ONLY), and nothing of an
## address, an error or a count of seconds: those are for a server that did answer and then
## went away.
const VIEW_ONLY := "view only: no control server"
var answered_before := false


func quiet(configured: bool = true) -> bool:
	return not configured or not answered_before


## The status line: no server to speak of, the poll's trouble, else nothing.
func status_text(failing_for: float, configured: bool = true) -> String:
	if quiet(configured):
		return VIEW_ONLY
	if failing_for > 0.0:
		return "control server unreachable for %d s" % int(failing_for)
	if controls.poll_error:
		return "poll: %s" % controls.poll_error
	if not controls.known():
		return "waiting for the control server's first answer"
	return ""


## The countdown on the confirm box.
static func countdown_text(pending_: Controls.Pending, now: float) -> String:
	return "FIRE within %.0f s: %s again, or the button" % [ceilf(pending_.left(now)), pending_.key]


func _notify(text: String, error: bool, now: float) -> void:
	notice = text
	notice_error = error
	notice_at = now if text else -INF

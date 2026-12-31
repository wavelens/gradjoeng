# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Header
extends RefCounted
## The console's header box: the title, then short rows of what an operator needs at a glance, each
## a label and value segments [{text, tone}], laid out as one compact panel. Pure text, no nodes.

const TITLE := "Gradjöng"
const SEPARATOR := "   "
const BUSY_STATES := ["allocated", "mixed"]
const FAILED_STATES := ["failed", "dependency_failed", "timeout"]
const TONES := {"title": Color("c8beff"), "dim": Color("8c96be"), "text": Color("e6e6f5"), "good": Color("5ff2a0"), "warn": Color("ffa03c"), "bad": Color("ff5d5d"), "accent": Color("7fe7ff")}


## A row's part: its text in a tone, with a glyph drawn before it when given (see GlyphSegment).
static func segment(text: String, tone: String = "text", glyph: Dictionary = {}) -> Dictionary:
	var part := {"text": text, "tone": tone}
	if not glyph.is_empty():
		part["glyph"] = glyph
	return part


static func row(label: String, segments: Array[Dictionary]) -> Dictionary:
	return {"label": label, "segments": segments}


## The title row: the system's title alone (the console's own, or the project its feed names).
static func title_line(title: String = TITLE) -> Array[Dictionary]:
	return [segment(title, "title")]


## The ops row's segments: what the control server reports (ARMED Ns, HOLD, ALERT ×N); empty
## while none of them is on.
static func ops_segments(control: Dictionary) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var armed := float(control.get("armed_for", 0.0))
	if armed > 0.0:
		parts.append(segment(" · ARMED %ds" % int(armed) if parts else "ARMED %ds" % int(armed), "bad"))
	if control.get("hold", false):
		parts.append(segment(" · HOLD" if parts else "HOLD", "bad"))
	var alerts := int(control.get("alerts", 0))
	if alerts > 0:
		parts.append(segment(" · ALERT ×%d" % alerts if parts else "ALERT ×%d" % alerts, "bad"))
	return parts


## Per-pool counts of a fleet: {pool: {up, busy, idle, drained, down}} in the band's pool order.
## The fleet row with no pool to count: the feed has not answered yet, or it answered with no node
## at all (the pools scaled to 0 when the gate's numbers say every target is 0).
static func empty_fleet_text(fleet: Fleet) -> String:
	if fleet == null or (fleet.received == 0.0 and fleet.polled_at == ""):
		return "waiting for feed"
	return "no nodes in the fleet" + (" (pools scaled to 0)" if scaled_to_zero(fleet) else "")


## Whether the Slurm gate's numbers are known and name no partition with a target above 0.
static func scaled_to_zero(fleet: Fleet) -> bool:
	var gate: Dictionary = fleet.topology.autoscale.get("slurm", {})
	var entries: Dictionary = gate.get("entries", {})
	if not gate.get("known", false) or entries.is_empty():
		return false
	for which in entries:
		var target: Variant = entries[which].get("target")
		if target != null and int(target) > 0:
			return false
	return true


static func pool_counts(fleet: Fleet) -> Dictionary:
	var pools := {}
	for group in fleet.groups():
		var pool := FleetMoons.pool_label(group["arch"])
		var counts: Dictionary = pools.get(pool, {"up": 0, "busy": 0, "idle": 0, "drained": 0, "down": 0})
		for host in group["hosts"]:
			if host.state == "down":
				counts["down"] += 1
				continue
			counts["up"] += 1
			if host.state in BUSY_STATES:
				counts["busy"] += 1
			elif host.state == "idle":
				counts["idle"] += 1
			elif host.state == "drain":
				counts["drained"] += 1
		pools[pool] = counts
	return pools


## Every host's state per pool, in the fleet's order: one tile each in the header.
static func pool_states(fleet: Fleet) -> Dictionary:
	var pools := {}
	for group in fleet.groups():
		var pool := FleetMoons.pool_label(group["arch"])
		var states: Array = pools.get(pool, [])
		for host in group["hosts"]:
			states.append(host.state)
		pools[pool] = states
	return pools


## The counts beside the tiles: the tiles show busy against idle, the text says what they cannot.
static func short_count_text(counts: Dictionary) -> String:
	var text := "%d up · %d busy" % [counts["up"], counts["busy"]]
	if counts["drained"] > 0:
		text += " · %d drained" % counts["drained"]
	if counts["down"] > 0:
		text += " · %d down" % counts["down"]
	return text


static func count_text(counts: Dictionary) -> String:
	var text := "%d up · %d busy · %d idle" % [counts["up"], counts["busy"], counts["idle"]]
	if counts["drained"] > 0:
		text += " · %d drained" % counts["drained"]
	if counts["down"] > 0:
		text += " · %d down" % counts["down"]
	return text


static func pool_text(pool: String, counts: Dictionary) -> String:
	return "%s %s" % [pool if pool else "?", count_text(counts)]


## The evaluations still running and the build counts of the newest one, as rows.
static func evaluation_rows(world: World) -> Array[Dictionary]:
	var active := world.evaluations.values().filter(func(evaluation: Bodies.Evaluation) -> bool: return not evaluation.finished)
	if active.is_empty():
		return [row("evals", [segment("none in flight", "dim")])]
	active.sort_custom(func(a: Bodies.Evaluation, b: Bodies.Evaluation) -> bool: return a.born > b.born)
	var newest: Bodies.Evaluation = active[0]
	var counts: Dictionary = newest.state_counts
	var failed := 0
	for state in FAILED_STATES:
		failed += int(counts.get(state, 0))
	var building := int(counts.get("building", 0))
	var queued := int(counts.get("queued", 0)) + int(counts.get("created", 0)) + int(counts.get("waiting", 0))
	var total := 0
	for state in counts:
		total += int(counts[state])
	var bar := {"kind": "bar", "parts": [
		{"state": "building", "share": float(building) / maxi(total, 1)},
		{"state": "queued", "share": float(queued) / maxi(total, 1)},
		{"state": "failed", "share": float(failed) / maxi(total, 1)}]}
	var builds: Array[Dictionary] = [segment("%d building · %d queued" % [building, queued], "text", bar)]
	if failed > 0:
		builds.append(segment(" · %d failed" % failed, "bad"))
	var phases: Array = active.map(func(evaluation: Bodies.Evaluation) -> String: return evaluation.phase)
	return [row("evals", [segment("%d in flight" % active.size(), "text", {"kind": "pips", "items": phases})]), row("builds", builds)]


static func link_text(transmission: Transmission) -> Dictionary:
	if transmission.paused:
		return segment("PAUSED · space resumes", "warn", {"kind": "dot", "tone": "warn"})
	if not transmission.connected:
		return segment("NO SIGNAL", "bad", {"kind": "dot", "tone": "bad"})
	if transmission.reconnecting > 0.0:
		return segment("RECONNECTING %ds" % int(transmission.reconnecting), "bad", {"kind": "dot", "tone": "bad"})
	if transmission.slow():
		return segment("LINK SLOW %.1fs" % transmission.round_trip, "warn", {"kind": "dot", "tone": "warn"})
	if transmission.link_degraded:
		return segment("LINK BUSY", "warn", {"kind": "dot", "tone": "warn"})
	return segment("LINK OK", "good", {"kind": "dot", "tone": "good"})


## The box's rows under the title: the ops row (while ARMED, a hold or an alert is on), the fleet per
## pool, the evaluations, what the control server adds (merge queue, worst disk), the link, the clock.
## `feed_state` (FeedGate) says whether the connection has a fleet feed: the fleet rows show only
## while its layers do (a feed wanted or live), and a `feed` row says the state in one word (none,
## probing, waiting, live, or the feed's own staleness).
static func rows(clock: String, fleet: Fleet, world: World, transmission: Transmission, control: Dictionary, feed_state: String = FeedGate.LIVE) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ops := ops_segments(control)
	if not ops.is_empty():
		result.append(row("ops", ops))
	var shown := feed_state in [FeedGate.WAITING, FeedGate.LIVE]
	var pools := pool_counts(fleet) if fleet and shown else {}
	var states := pool_states(fleet) if fleet and shown else {}
	if pools.is_empty() and shown:
		result.append(row("fleet", [segment(empty_fleet_text(fleet), "dim")]))
	for pool in pools:
		result.append(row(pool if pool else "?", [segment(short_count_text(pools[pool]), "text", {"kind": "tiles", "items": states.get(pool, [])})]))
	var stale := shown and fleet != null and fleet.stale
	result.append(row("feed", [segment(FeedGate.text_of(feed_state, fleet if shown else null), "warn" if stale else ("text" if feed_state == FeedGate.LIVE else "dim"))]))
	result.append_array(evaluation_rows(world))
	var depth := int(control.get("mq_depth", -1))
	if depth >= 0:
		var tip := str(control.get("main_tip", ""))
		result.append(row("mq", [segment("%d deep" % depth + (" · main %s" % tip.left(7) if tip else ""))]))
	var worst := str(control.get("disk_worst", ""))
	if worst:
		var pct := int(control.get("disk_pct", 0))
		var tone := "warn" if pct >= 75 else "text"
		result.append(row("disk", [segment("worst %s %d%%" % [worst, pct], tone, {"kind": "bar", "parts": [{"state": tone, "share": pct / 100.0}]})]))
	result.append(row("link", [link_text(transmission)]))
	result.append(row("clock", [segment(clock, "dim")]))
	return result


## The keys the legend names (keys_hint drops the fleet's and the controls' when there is none).
const KEYS_HINT := "keys: c controls · l list · f tree · g log (tree) · b fleet · m moons · p planner · $ costs · , . systems · space pause · esc closes · q quit"
const FLEET_KEYS := "b fleet · m moons · p planner · "
const CONTROLS_KEYS := "c controls · "
## The music's keys, named before the pause's while there is music (`music`, set by the console).
const MUSIC_KEYS := "z music · n next track · "
const MUSIC_BEFORE := "space pause"
static var music := false
## What a moon and a link mean; said only while a fleet feed shows them.
const MOON_LEGEND := "moon = fleet host (size cpus, lit building, phase allocated share, dark drained, cracked down, mote = running job) · link = evaluation building on that host"
const BARE_LEGEND := "dot = build (orbiting its evaluation) · comet = traffic"


## The keys for a console with or without a fleet feed and a control server.
static func keys_hint(feed_shown: bool = true, controls_shown: bool = true) -> String:
	var text := KEYS_HINT
	if not feed_shown:
		text = text.replace(FLEET_KEYS, "")
	if not controls_shown:
		text = text.replace(CONTROLS_KEYS, "")
	if music:
		text = text.replace(MUSIC_BEFORE, MUSIC_KEYS + MUSIC_BEFORE)
	return text
## What the legend says first while the tree view is on.
const FLAT_LEGEND := "tree view: every body in its row, f returns"


## The legend behind the box: what a dot and a moon mean, the substituters seen so far, the keys;
## in the tree view it says so first.
static func legend(world: World, flat: bool = false, feed_shown: bool = true, controls_shown: bool = true) -> String:
	var text := MOON_LEGEND if feed_shown else BARE_LEGEND
	if flat:
		text = FLAT_LEGEND + " · " + text
	var sources := world.substituters.legend_text()
	return (text + " · " + sources if sources else text) + " · " + keys_hint(feed_shown, controls_shown)


static func join(line: Array[Dictionary]) -> String:
	var text := ""
	for part in line:
		text += part["text"]
	return text


## The rows as one line of text (`label value   label value …`), for logs and tests.
static func status_line(rows_: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for entry in rows_:
		parts.append("%s %s" % [entry["label"], join(entry["segments"])])
	return SEPARATOR.join(parts)

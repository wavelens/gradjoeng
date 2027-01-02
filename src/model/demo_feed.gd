# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name DemoFeed
extends RefCounted
## The feed of `--demo`: a made-up Gradient instance simulated in the console itself, so the
## view runs without a server, a bridge or a network. advance() steps the simulation and answers
## what a live console would have received in that time, in the shapes the live sources carry:
## the server's stream events, the worker board, the cache list, an evaluation's page, the fleet
## feed's document and the operator's event stream. DemoSource hands them to the same parsers.
##
## The scene is made to show everything the console draws, in LOOP seconds:
## - project `atlas` with the tasks release, ci, nightly and tools; a wave (one commit, one
##   evaluation) every 15 to 25 s, several in flight at once;
## - small one-core steps that depend on each other, on the `builder` workers; `render` steps of
##   six cores that fit only the `wide` workers; package sets of dozens of builds on a Slurm
##   fleet of two partitions (`x86`, `arm`), dispatched by three and two workers; an evaluation read in
##   shards on several workers; programs run in a guest on the exec worker; a worker behind a
##   proxy;
## - packages substituted from public caches and from the instance's own, a few rebuilt, every
##   output stored in the instance's cache;
## - a planner that sizes the builders and the wide workers for the work every PLAN_EVERY
##   seconds and a scaler that follows it, from a floor of FLOOR builders to the caps and back:
##   more than once a plan replaces one type by the other, its spend ceiling binds, work stays
##   without a node, its method falls back;
## - the Slurm partitions scaling out in bursts from a few idle nodes and draining again, a
##   node going down and coming back;
## - failures: steps that fail on the infrastructure and are retried by the healer (a cut
##   download, a lost node, an upload that timed out), one it declines (the code's own), one a
##   rule denies, one its spent budget leaves; evaluations that pass, fail and are aborted;
## - a merge queue whose pull requests are the release and ci evaluations: they merge or are
##   turned back; and what the machines cost.
## After LOOP seconds the fleet is back at its floor and the scene starts over with new ids.
##
## Everything follows from the seed: two feeds with the same seed and epoch answer the same.
## Pure, no nodes, no clock but the seconds it is given.

const LOOP := 380.0
const STEP := 0.5
const FLEET_EVERY := 5.0
const BOARD_EVERY := 5.0
const PLAN_EVERY := 5.0
## Seconds within which the plan for the least cost has the work at hand done (its horizon; half
## as long again while the spend ceiling binds). The plan for the least time is done in the
## longest job's time and a quarter.
const TARGET_SECS := 600.0
## The same for the two partitions, and the seconds one of their nodes takes to boot and stays
## idle before the plan releases it.
const BUILD_TARGET_SECS := 300.0
const BUILD_BOOT_SECS := 150.0
const BUILD_IDLE_SECS := 300.0
const PROJECT := "atlas"
const STAGING := "atlas-staging"
const SYSTEMS := ["x86_64-linux", "x86_64-linux", "x86_64-linux", "aarch64-linux"]
const UPSTREAM := "cache.nixos.org"
const UPSTREAM_KEY := "cache.nixos.org-1"
const COMMUNITY := "nix-community.cachix.org"
const REPOSITORY := "https://git.example.org/atlas/%s.git"
const QUEUE_REPO := "atlas/atlas"
## The fewest builders an idle fleet keeps.
const FLOOR := 2
## The pools of machines. The first two are Gradient workers the planner sizes; the last two
## are the Slurm partitions behind a dispatching worker each.
const BUILDERS := 0
const WIDE := 1
const X86 := 2
const ARM := 3
const POOLS := [
	{"name": "builder", "label": "builders", "slurm": false, "instance_type": "m8i.2xlarge", "cores": 2, "cap": 6, "price": 0.42, "kind": "system"},
	{"name": "wide", "label": "wide builders", "slurm": false, "instance_type": "m8i.8xlarge", "cores": 8, "cap": 4, "price": 1.68, "kind": "system"},
	{"name": "x86", "label": "x86", "slurm": true, "arch": "x86_64", "dispatchers": ["graph-x86-a", "graph-x86-b", "graph-x86-c"], "instance_type": "c8i.4xlarge", "cores": 8, "cap": 36, "floor": 3, "price": 0.72, "kind": "x86", "burst": 9},
	{"name": "arm", "label": "arm", "slurm": true, "arch": "aarch64", "dispatchers": ["graph-arm-a", "graph-arm-b"], "instance_type": "c8g.2xlarge", "cores": 8, "cap": 18, "floor": 2, "price": 0.27, "kind": "arm", "burst": 6},
]
## The workers that are always there: the dispatchers of the two partitions (a partition's
## nodes are shared out among its dispatchers by their numbers), the exec host, a proxy and the
## worker behind it (which builds small steps like a builder).
const FIXED := [
	{"name": "graph-x86-a", "cores": 4, "role": "dispatcher", "instance_type": "m8i.xlarge", "price": 0.21},
	{"name": "graph-x86-b", "cores": 4, "role": "dispatcher", "instance_type": "m8i.xlarge", "price": 0.21},
	{"name": "graph-x86-c", "cores": 4, "role": "dispatcher", "instance_type": "m8i.xlarge", "price": 0.21},
	{"name": "graph-arm-a", "cores": 4, "role": "dispatcher", "instance_type": "m8g.large", "price": 0.09},
	{"name": "graph-arm-b", "cores": 4, "role": "dispatcher", "instance_type": "m8g.large", "price": 0.09},
	{"name": "exec-x86-a", "cores": 8, "role": "exec", "instance_type": "m8i.metal-24xl", "price": 5.14},
	{"name": "relay-a", "cores": 2, "role": "proxy", "instance_type": "t4g.small", "price": 0.02},
	{"name": "edge-0", "cores": 4, "role": "edge", "via": "relay-a", "instance_type": "m8i.4xlarge", "price": 0.84},
]
const GUESTS := 3
## The machine the server itself runs on (the feed's `dispatch`): the type it starts on, the
## types it could run on, and how long the scene's operator takes to carry a request out (the
## server then runs on the type asked for and the request is closed).
const SERVER_TYPE := "m8i.2xlarge"
const SERVER_OPTIONS := [
	{"type": "m8i.xlarge", "vcpu": 4, "mem_gb": 16.0, "usd_h": 0.21},
	{"type": "c8i.2xlarge", "vcpu": 8, "mem_gb": 16.0, "usd_h": 0.36},
	{"type": "m8i.2xlarge", "vcpu": 8, "mem_gb": 32.0, "usd_h": 0.42},
	{"type": "r8i.2xlarge", "vcpu": 8, "mem_gb": 64.0, "usd_h": 0.55},
	{"type": "m8i.4xlarge", "vcpu": 16, "mem_gb": 64.0, "usd_h": 0.84},
	{"type": "m8i.8xlarge", "vcpu": 32, "mem_gb": 128.0, "usd_h": 1.68},
	{"type": "m8i.12xlarge", "vcpu": 48, "mem_gb": 192.0, "usd_h": 2.52},
	{"type": "m8i.16xlarge", "vcpu": 64, "mem_gb": 256.0, "usd_h": 3.36},
]
const SERVER_MOVE := 60.0
## The sizes of the instance types the scene's machines run on (the feed's `instance_types`):
## vcpus and GiB of memory. The machines are of several sizes on purpose, from a proxy's two
## vcpus to the exec host's bare metal, so the bodies show what a machine's size does to them.
## A machine's `cores` are the places the scene's steps take on it; what the feed says of its
## cpus is in its type's vcpus (_vcpus).
const TYPE_SIZES := {"m8i.large": [2, 8.0], "m8i.xlarge": [4, 16.0], "m8i.2xlarge": [8, 32.0], "m8i.4xlarge": [16, 64.0], "m8i.8xlarge": [32, 128.0], "m8i.metal-24xl": [96, 384.0],
	"c8i.2xlarge": [8, 16.0], "c8i.4xlarge": [16, 32.0], "c8g.2xlarge": [8, 16.0], "c8g.xlarge": [4, 8.0],
	"m8g.large": [2, 8.0], "t4g.small": [2, 2.0]}
## The waves of a loop: when, the task, the commit's subject and what the evaluation holds:
## `light` small steps, `render` steps, `x86` and `arm` builds for the Slurm partitions,
## `substituted` and `rebuilt` packages, `faults` (step -> how it fails), `exec` (a program run in
## a guest once the builds are done), `shards` (read on several workers), `pr` (a pull request
## in the merge queue), `abort` (seconds into its builds at which it is aborted), `node_down`
## (a Slurm node is lost under it).
const WAVES := [
	[4.0, "tools", "render the atlas tiles", {"render": 4}],
	[30.0, "release", "candidate 2", {"light": 6, "extra": ["integration-net"], "faults": {"integration-net": "network"}, "substituted": 6, "rebuilt": 2, "pr": true}],
	[52.0, "ci", "tidy the cache client", {"light": 10, "substituted": 5, "rebuilt": 1, "exec": "e2e", "pr": true}],
	[62.0, "nightly", "the full package set", {"x86": 48, "arm": 20, "substituted": 18, "rebuilt": 3, "shards": true, "node_down": true}],
	[84.0, "ci", "retry policy for uploads", {"light": 12, "faults": {"docs": "timeout"}, "substituted": 5, "pr": true}],
	[104.0, "tools", "render at double resolution", {"render": 6}],
	[122.0, "release", "candidate 3", {"light": 8, "faults": {"format-check": "policy"}, "substituted": 4, "exec": "smoke", "pr": true}],
	[138.0, "ci", "smaller test shards", {"light": 12, "faults": {"compile-cli": "code"}, "substituted": 4, "pr": true}],
	[152.0, "nightly", "rebuild after the toolchain bump", {"x86": 56, "arm": 26, "render": 2, "substituted": 20, "rebuilt": 3, "shards": true}],
	[176.0, "ci", "docs for the planner", {"light": 8, "abort": 9.0, "pr": true}],
	[232.0, "tools", "render the night side", {"render": 9}],
	[254.0, "release", "candidate 4", {"light": 8, "extra": ["integration-net"], "faults": {"integration-net": "network"}, "substituted": 4, "rebuilt": 1, "exec": "e2e", "pr": true}],
	[266.0, "nightly", "every target, every shard", {"x86": 52, "arm": 22, "substituted": 16, "shards": true}],
	[280.0, "ci", "last fixes before the tag", {"light": 10, "faults": {"lint": "budget"}, "substituted": 3, "pr": true}],
]
const LIGHT := ["lint", "format-check", "compile-core", "test-core-1", "test-core-2", "compile-cli", "test-cli", "docs", "typecheck", "license-check", "test-core-3", "test-cli-2"]
const LIGHT_DEPS := {"test-core-1": "compile-core", "test-core-2": "compile-core", "test-core-3": "compile-core", "test-cli": "compile-cli", "test-cli-2": "compile-cli"}
const OWNERS := ["core", "api", "web", "cli"]
## Small public packages: the ones a wave substitutes or builds for a partition come from here.
const PACKAGES := ["bat", "bc", "bison", "bzip2", "curl", "diffutils", "fd", "file", "findutils", "flex", "fzf", "gawk", "gnugrep", "gnumake", "gnused", "gnutar",
	"gzip", "hello", "htop", "jq", "less", "lz4", "nano", "ninja", "patch", "pigz", "pv", "ripgrep", "rsync", "sqlite", "tmux", "tree", "unzip", "wget", "which", "xz", "zip", "zstd"]
const REBUILT := ["hello", "tree", "lz4", "pigz", "which", "gzip"]
## How a step fails (WAVES' `faults`): the build's status, what the healer does about it, the
## class it files it under and the words of its line.
const FAULTS := {
	"network": {"status": 4, "action": "retry", "class": "transient network", "words": "transient network (connection reset, cut download)"},
	"timeout": {"status": 9, "action": "retry", "class": "upload timeout", "words": "the upload of its output timed out"},
	"node": {"status": 4, "action": "retry", "class": "node lost", "words": "its node went away under it"},
	"code": {"status": 4, "action": "declined", "class": "compile error", "words": "the failure is the code's own"},
	"policy": {"status": 4, "action": "denied", "class": "deny-list", "words": "a rule never retries this step"},
	"budget": {"status": 4, "action": "budget", "class": "transient network", "words": "the hour's retries are spent"},
}
## Seconds: a worker's start, a worker counts as started ahead, a faulty step's run before it
## fails, the healer's look at it and its retry, a pull request's stay after its evaluation
## ended, a lost node's absence, an idle node's wait before it drains and the drain itself.
const BOOT := Vector2(4.0, 8.0)
const AHEAD := 8.0
const FAILS_AFTER := 7.0
const HEAL_AFTER := 4.0
const RETRY_AFTER := 6.0
const MERGE_AFTER := 2.0
const LEFT_KEPT := 40.0
const DOWN_FOR := 16.0
const IDLE_BEFORE_DRAIN := 12.0
const DRAIN := 6.0
## The most builds dispatched in one step, and workers stopped in one pass of the scaler.
const DISPATCHES := 8
const STOPS := 3
## The newest rows a fleet document carries.
const ROWS := 400
const HEALER_PER_HOUR := 4
## Seconds a worker the scaler stopped stays in sight (World.offline_visible).
const OFFLINE_VISIBLE := 20.0
## Outstanding steps past which the planner falls back from its exact method.
## The builds of a partition a node is asked for.
const NODE_SHARE := 1.5
const EXACT_UP_TO := 80

const OFF := "off"
const BOOTING := "booting"
const UP := "up"
const DOWN := "down"

const QUEUED := "queued"
const FETCHING := "fetching"
const EVALUATING := "evaluating"
const BUILDING := "building"
const WAITING := "waiting"
const DONE := "completed"
const FAILED := "failed"
const ABORTED := "aborted"

const BLOCKED := "blocked"
const READY := "ready"
const RUNNING := "running"
const BROKEN := "broken"
const SUBSTITUTED := "substituted"
const SKIPPED := "dependency_failed"

## The outputs' kinds (`kind` of each dictionary advance() answers).
const EVENT := "event"
const WORKERS := "workers"
const NETWORK := "network"
const CACHES := "caches"
const NAMES := "names"
const DESCRIBED := "described"
const FLEET := "fleet"
const LOG := "log"


class Machine:
	var id := ""
	var name := ""
	var pool := -1
	var role := ""
	var ordinal := 0
	var cores := 4
	var state := DemoFeed.OFF
	var ready_at := 0.0
	var since := 0.0
	var launched := 0.0
	var idle_since := 0.0
	var drain_at := -1.0
	var back_at := -1.0
	var used := 0
	var jobs := 0
	var renders := 0
	var release := false
	var metrics_at := 0.0
	var asks_at := 0.0
	var landed := 0

	func worker() -> bool:
		return pool < 0 or not DemoFeed.POOLS[pool]["slurm"]


class Step:
	var id := ""
	var drv := ""
	var path := ""
	var name := ""
	var secs := 0.0
	var cores := 1
	var pool := DemoFeed.BUILDERS
	var deps: Array[String] = []
	var state := DemoFeed.BLOCKED
	var machine: Machine = null
	var carrier: Machine = null
	var ready_at := 0.0
	var started := 0.0
	var ends := 0.0
	var log_at := 0.0
	var fault := ""
	var retry_at := -1.0
	var heal_at := -1.0
	var substituted := false
	var due := 0.0

	func finished() -> bool:
		return state == DemoFeed.DONE or state == DemoFeed.SUBSTITUTED

	func over() -> bool:
		return finished() or state == DemoFeed.BROKEN or state == DemoFeed.SKIPPED


class Evaluation:
	var id := ""
	var index := 0
	var task := ""
	var task_id := ""
	var message := ""
	var commit := ""
	var holds := {}
	var phase := DemoFeed.QUEUED
	var at := 0.0
	var next := 0.0
	var ended := -1.0
	## The worker that read it (its packages land near it), whether it still reads, and the
	## workers reading its shards.
	var machine: Machine = null
	var reading := false
	var shards: Array[Machine] = []
	var steps: Array[Step] = []
	var by_name := {}
	var changed := ""
	var abort_at := -1.0
	var downed := false
	## The pull request it stands for (0 for none), and the program it runs once built.
	var number := 0
	var enqueued := 0.0
	var exec := ""
	var exec_id := ""
	var exec_vm := ""
	var exec_phase := 0
	var exec_next := 0.0

	func open() -> bool:
		return phase != DemoFeed.DONE and phase != DemoFeed.FAILED and phase != DemoFeed.ABORTED


var scene_seed := 0
## The Unix time of the scene's first second and the minutes the event stream's clock is ahead
## of UTC: the feed's own times follow from them.
var epoch := 0.0
var utc_offset := 0
## Seconds simulated since the start, the loop they are in and the seconds into it.
var clock := 0.0
var loop := 0
var at := 0.0
var machines: Array[Machine] = []
var evaluations: Array[Evaluation] = []
## What the scene did, for a test or a readout: waves started; evaluations passed, failed,
## aborted and cut short at a loop's end; the most machines up at once per pool; the planner's
## replacements, plans with a binding ceiling, with unplaced work and by its fallback; the
## healer's actions by kind; packages substituted and builds done; pull requests merged and
## turned back; programs run, evaluations read in shards, nodes lost.
var stats := {"waves": 0, "passed": 0, "failed": 0, "aborted": 0, "cut": 0, "peak": [0, 0, 0, 0], "upgrades": 0, "downgrades": 0, "ceiling": 0, "unplaced": 0, "fallback": 0,
	"retry": 0, "declined": 0, "denied": 0, "budget": 0, "substituted": 0, "built": 0, "merged": 0, "turned_back": 0, "exec": 0, "shards": 0, "down": 0, "pool_adds": 0, "pool_releases": 0}
var _rng := RandomNumberGenerator.new()
var _carry := 0.0
var _out: Array[Dictionary] = []
var _lines: Array[Dictionary] = []
var _seq := 0
var _wave := 0
var _started := false
var _caches := {}
var _fewer := [0, 0]
var _solver := {}
## Plans made, and the last plans' horizons, for the planner's performance (_performance).
var _plans := 0
var _horizons := []
var _resize := ""
var _method := "exact"
var _substitutions: Array[Dictionary] = []
var _sources := {}
var _cached: Array[Dictionary] = []
var _statuses: Array[Dictionary] = []
var _actions: Array[Dictionary] = []
var _retries := 0
var _left: Array[Dictionary] = []
var _ended: Array[Dictionary] = []
var _guests: Array[String] = []
var _guest := 0
var _history := {}
var _targets := [0, 0, 0, 0]
var _package := 0
var _stored := 0.0
## The type the server runs on, and the request for another one ({} for none): {type, from, at
## (unix seconds), asked (the scene's clock)}. Both outlive the loop.
var server_type := SERVER_TYPE
var server_request := {}
var _fleet_soon := false


func _init(p_seed: int = 0, p_epoch: float = 1767225600.0, p_utc_offset: int = 0) -> void:
	scene_seed = p_seed
	epoch = p_epoch
	utc_offset = p_utc_offset
	_rng.seed = hash("demo:%d" % scene_seed)
	_caches = {PROJECT: _uuid("cache/main"), STAGING: _uuid("cache/staging")}
	for spec in FIXED:
		var machine := Machine.new()
		machine.name = str(spec["name"])
		machine.role = str(spec["role"])
		machine.cores = int(spec["cores"])
		machine.id = _uuid("worker/%s" % machine.name)
		machines.append(machine)
	for pool in POOLS.size():
		for ordinal in int(POOLS[pool]["cap"]):
			var machine := Machine.new()
			machine.pool = pool
			machine.ordinal = ordinal
			machine.cores = int(POOLS[pool]["cores"])
			machine.name = "%s-%d" % [POOLS[pool]["name"], ordinal]
			machine.id = _uuid("worker/%s" % machine.name)
			machines.append(machine)


## Steps the scene by `dt` seconds and answers what happened in them, in order: dictionaries
## with a `kind` (EVENT, WORKERS, NETWORK, CACHES, NAMES, DESCRIBED, FLEET, LOG) and that kind's
## payload.
func advance(dt: float) -> Array[Dictionary]:
	_out = []
	if not _started:
		_started = true
		_begin()
	_carry += maxf(dt, 0.0)
	while _carry >= STEP:
		_carry -= STEP
		_tick()
	return _out


## The first moment: the caches, the workers that are always there, the floor's builders, the
## guests, a first plan and a first document.
func _begin() -> void:
	_out.append({"kind": CACHES, "answer": {"items": [
		{"id": _caches[PROJECT], "name": PROJECT, "display_name": PROJECT, "public": true, "priority": 10, "max_storage_gb": 200},
		{"id": _caches[STAGING], "name": STAGING, "display_name": STAGING, "public": false, "priority": 30, "max_storage_gb": 50}], "total": 2}})
	for machine in machines:
		if machine.pool < 0 or (machine.pool == BUILDERS and machine.ordinal < FLOOR) or (machine.pool >= X86 and machine.ordinal < int(POOLS[machine.pool]["floor"])):
			_connect(machine)
	for pool in [X86, ARM]:
		_targets[pool] = int(POOLS[pool]["floor"])
	for index in GUESTS:
		_warm_guest()
	_say("scene", "info", "the scene begins: %d waves in %d minutes" % [WAVES.size(), int(LOOP / 60.0)])
	_say("healer", "reload", "rules loaded: 3 retry classes, 1 deny rule, %d retries an hour" % HEALER_PER_HOUR)
	_plan(false)
	_board()
	_fleet()
	_flush()


func _tick() -> void:
	clock += STEP
	at += STEP
	if at >= LOOP:
		_restart()
	while _wave < WAVES.size() and at >= float(WAVES[_wave][0]):
		_start_wave(_wave)
		_wave += 1
	for machine in machines:
		if machine.state == BOOTING and clock >= machine.ready_at:
			_connect(machine)
	for evaluation in evaluations:
		_step_evaluation(evaluation)
	_dispatch()
	_chatter()
	if _due(PLAN_EVERY):
		_plan(true)
		_scale_partitions()
	_step_nodes()
	if _due(BOARD_EVERY):
		_board()
	if _due(FLEET_EVERY) or _fleet_soon:
		_fleet_soon = false
		_fleet()
	_flush()


## Whether a period's beat falls on this step.
func _due(period: float) -> bool:
	return fmod(clock, period) < STEP


## The loop starts over: what is still open is cut short (nothing is, the scene drains in time),
## the rows of the last loop are forgotten and the waves come again with new ids.
func _restart() -> void:
	for evaluation in evaluations:
		if evaluation.open():
			stats["cut"] += 1
			_end(evaluation, ABORTED, 7)
	evaluations = []
	loop += 1
	at = 0.0
	_wave = 0
	_substitutions = []
	_sources = {}
	_cached = []
	_statuses = []
	_actions = []
	_retries = 0
	_left = []
	_say("scene", "info", "the scene begins again: %d waves in %d minutes" % [WAVES.size(), int(LOOP / 60.0)])


# --- ids and times -----------------------------------------------------------------------------


func _hex(what: String) -> String:
	return ("gradjoeng-demo/%d/%s" % [scene_seed, what]).md5_text()


func _uuid(what: String) -> String:
	var hex := _hex(what)
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]


func _stamp(when: float = -1.0) -> String:
	var now := epoch + (clock if when < 0.0 else when)
	return "%s.%03dZ" % [Time.get_datetime_string_from_unix_time(int(now)), int(fmod(now, 1.0) * 1000.0)]


## The event stream's time, `12-27 1:05AM`, on the clock `utc_offset` minutes from UTC.
func _wall() -> String:
	var parts := Time.get_datetime_dict_from_unix_time(int(epoch + clock) + utc_offset * 60)
	var hour := int(parts["hour"])
	return "%02d-%02d %d:%02d%s" % [int(parts["month"]), int(parts["day"]), (hour + 11) % 12 + 1, int(parts["minute"]), "PM" if hour >= 12 else "AM"]


# --- what leaves the feed ----------------------------------------------------------------------


func _emit(name: String, content: Dictionary) -> void:
	_out.append({"kind": EVENT, "event": {"event": name, "at": _stamp(), "content": content}})


## A message between a worker and the server (`len` 0 is sent as the stream sends it: null).
func _proto(machine: Machine, outbound: bool, kind: String, length: int = 0, job: String = "") -> void:
	if machine == null or machine.state != UP:
		return
	_emit("proto.%s.%s" % ["server" if outbound else "client", kind], {"direction": "server" if outbound else "client", "job_id": job if job else null,
		"len": length if length > 0 else null, "message": kind.to_pascal_case(), "worker_id": machine.id})


## A line of the operator's event stream, with the bodies it names.
func _say(tag: String, cls: String, text: String, refs: Array = []) -> void:
	_seq += 1
	_lines.append({"seq": _seq, "ts": _wall(), "tag": tag, "text": text, "class": cls, "refs": refs})


func _flush() -> void:
	if _lines.is_empty():
		return
	_out.append({"kind": LOG, "answer": {"events": _lines, "cursor": _seq, "polled_at": _stamp()}})
	_lines = []


# --- the machines ------------------------------------------------------------------------------


func named(name: String) -> Machine:
	for machine in machines:
		if machine.name == name:
			return machine
	return null


## The machines of a pool that are up, by ordinal.
func _up(pool: int) -> Array[Machine]:
	var found: Array[Machine] = []
	for machine in machines:
		if machine.pool == pool and machine.state == UP:
			found.append(machine)
	return found


func count(pool: int, state: String) -> int:
	var total := 0
	for machine in machines:
		if machine.pool == pool and machine.state == state:
			total += 1
	return total


func _connect(machine: Machine) -> void:
	machine.state = UP
	machine.since = clock
	machine.launched = epoch + clock
	machine.idle_since = clock
	machine.drain_at = -1.0
	machine.used = 0
	machine.jobs = 0
	machine.renders = 0
	machine.release = false
	machine.landed = 0
	if machine.pool >= 0:
		stats["peak"][machine.pool] = maxi(stats["peak"][machine.pool], count(machine.pool, UP))
	if not machine.worker():
		return
	machine.metrics_at = clock + _rng.randf_range(1.0, 6.0)
	machine.asks_at = clock + _rng.randf_range(0.5, 3.0)
	_out.append({"kind": NAMES, "names": {machine.id: machine.name}})
	var content := {"worker_id": machine.id, "projects": []}
	if machine.role == "proxy":
		content["manages_workers"] = true
	elif machine.role == "edge":
		content["manages_workers"] = false
		content["proxy_worker_id"] = named("relay-a").id
	_emit("worker.connected", content)


func _disconnect(machine: Machine) -> void:
	machine.state = OFF
	machine.release = false
	_ended.append(_machine_row(machine, epoch + clock))
	if _ended.size() > 80:
		_ended = _ended.slice(_ended.size() - 80)
	if machine.worker():
		_emit("worker.disconnected", {"worker_id": machine.id})


func _spec(machine: Machine) -> Dictionary:
	if machine.pool >= 0:
		return POOLS[machine.pool]
	for spec in FIXED:
		if spec["name"] == machine.name:
			return spec
	return {}


## A machine as the cost view's row.
func _machine_row(machine: Machine, ended: float = 0.0) -> Dictionary:
	var spec := _spec(machine)
	var slurm := not machine.worker()
	return {"group": "slurm-%s" % spec["name"] if slurm else ("exec" if machine.role == "exec" else "workers"), "kind": spec["kind"] if machine.pool >= 0 else ("exec" if machine.role == "exec" else "system"),
		"instance_type": spec["instance_type"], "capacity": "spot" if slurm else "on-demand", "launched_at": snappedf(machine.launched, 1.0), "ended_at": snappedf(ended, 1.0),
		"hosts": [machine.name] if slurm else []}


## The worker board and the network board, as the API answers them.
func _board() -> void:
	var rows := []
	var speeds := []
	for machine in machines:
		if machine.state != UP or not machine.worker():
			continue
		var carried := machine.jobs
		var busy := clampf(float(machine.used) / machine.cores, 0.0, 1.0)
		if machine.role == "dispatcher":
			busy = clampf(carried / 16.0, 0.0, 1.0)
		var row := {"id": machine.id, "name": machine.name, "cpu_usage_pct": snappedf(minf(4.0 + busy * 78.0 + _rng.randf_range(0.0, 6.0), 89.0), 0.1),
			"architectures": ["aarch64-linux"] if "-arm-" in machine.name else ["x86_64-linux"], "assigned_jobs": carried,
			"max_concurrent_builds": 64 if machine.role == "dispatcher" else machine.cores}
		if machine.role == "proxy":
			row["manages_workers"] = true
		elif machine.role == "edge":
			row["manages_workers"] = false
			row["via"] = {"worker_id": named("relay-a").id}
		rows.append(row)
		speeds.append({"worker_id": machine.id, "upload_speed_mbps": snappedf(2.0 + busy * _rng.randf_range(20.0, 90.0), 0.1),
			"download_speed_mbps": snappedf(1.0 + busy * _rng.randf_range(5.0, 40.0), 0.1)})
	_out.append({"kind": WORKERS, "answer": rows})
	_out.append({"kind": NETWORK, "answer": {"workers": speeds}})


## The small talk of the link: a worker with room asks for work, every worker reports its
## metrics, a running build streams its log and its output, the server's graph and its caches
## tick over.
func _chatter() -> void:
	for machine in machines:
		if machine.state != UP or not machine.worker():
			continue
		if clock >= machine.metrics_at:
			machine.metrics_at = clock + _rng.randf_range(6.0, 10.0)
			_proto(machine, false, "worker_metrics", _rng.randi_range(24, 48))
		if clock >= machine.asks_at:
			machine.asks_at = clock + _rng.randf_range(3.0, 7.0)
			if machine.used < machine.cores:
				_proto(machine, false, "request_job")
	var running := 0
	for evaluation in evaluations:
		if evaluation.phase != BUILDING:
			continue
		for step in evaluation.steps:
			if step.state != RUNNING:
				continue
			running += 1
			if clock >= step.log_at:
				step.log_at = clock + _rng.randf_range(1.0, 3.5)
				var job := "build:" + step.drv
				_proto(step.carrier, false, "log_chunk", _rng.randi_range(90, 2400), job)
				if _rng.randf() < 0.3:
					_proto(step.carrier, false, "upload_chunk", _rng.randi_range(20000, 400000), job)
				if _rng.randf() < 0.15:
					_proto(step.carrier, false, "job_update", 0, job)
	if running > 0 and _rng.randf() < 0.12:
		_emit("graph.requeued", {"requeued": 0})
	if running > 0 and _rng.randf() < 0.1:
		_emit("cache.narinfo.served", {"cache": _caches[PROJECT], "hash": _hex("served/%d" % int(clock * 2.0)), "hit": true})


# --- the evaluations ---------------------------------------------------------------------------


func _start_wave(index: int) -> void:
	var wave: Array = WAVES[index]
	var evaluation := Evaluation.new()
	var key := "loop/%d/wave/%d" % [loop, index]
	evaluation.index = index
	evaluation.holds = wave[3]
	evaluation.id = _uuid(key)
	evaluation.task = str(wave[1])
	evaluation.task_id = _uuid("task/%s" % evaluation.task)
	evaluation.message = str(wave[2])
	evaluation.commit = _hex(key + "/commit")
	evaluation.at = clock
	evaluation.next = clock + 1.0
	evaluation.exec = str(evaluation.holds.get("exec", ""))
	if evaluation.holds.get("pr", false):
		evaluation.number = 1200 + loop * 20 + index
		evaluation.enqueued = clock
	var faults: Dictionary = evaluation.holds.get("faults", {})
	for spec in _steps_of(evaluation.holds):
		var step := Step.new()
		step.name = str(spec[0])
		step.secs = float(spec[1])
		step.cores = int(spec[2])
		step.deps.assign(spec[3])
		step.pool = int(spec[4])
		step.substituted = spec.size() > 5
		step.fault = str(faults.get(step.name, ""))
		step.id = _uuid("%s/build/%s" % [key, step.name])
		step.drv = _uuid("%s/derivation/%s" % [key, step.name])
		step.path = "/nix/store/%s-%s.drv" % [_hex("%s/path/%s" % [key, step.name]), step.name]
		evaluation.steps.append(step)
		evaluation.by_name[step.name] = step
	evaluations.append(evaluation)
	stats["waves"] += 1
	_status(evaluation, QUEUED)
	var content := _evaluation_content(evaluation, 0, QUEUED)
	content["created"] = true
	content["repository"] = REPOSITORY % evaluation.task
	content["task_name"] = evaluation.task
	_emit("evaluation.queued", content)
	_out.append({"kind": DESCRIBED, "id": evaluation.id, "answer": {"id": evaluation.id, "task_name": evaluation.task, "task_display_name": evaluation.task,
		"wildcard": "", "entry_points": [], "repository": REPOSITORY % evaluation.task, "commit": evaluation.commit}})
	_say("scene", "info", "%s: \"%s\" queued, %d packages (evaluation %s)" % [evaluation.task, evaluation.message, evaluation.steps.size(), evaluation.id.left(8)],
		[{"kind": "evaluation", "id": evaluation.id.left(8)}])


## What a wave's evaluation holds: [name, seconds, cores, dependencies, pool] per step, a
## substituted package marked by a sixth entry.
func _steps_of(holds: Dictionary) -> Array:
	var steps := []
	var light := int(holds.get("light", 0))
	for index in mini(light, LIGHT.size()):
		var name: String = LIGHT[index]
		var needs: Array[String] = []
		if LIGHT_DEPS.has(name) and LIGHT.find(LIGHT_DEPS[name]) < light:
			needs.append(LIGHT_DEPS[name])
		steps.append([name, 9.0 + 2.0 * (index % 5) + _rng.randf_range(0.0, 3.0), 1, needs, BUILDERS])
	for name in holds.get("extra", []):
		steps.append([str(name), 10.0, 1, [], BUILDERS])
	for pool in [X86, ARM]:
		var total := int(holds.get(POOLS[pool]["name"], 0))
		if total <= 0:
			continue
		var tag: String = POOLS[pool]["name"]
		var roots: Array[String] = []
		for index in OWNERS.size():
			roots.append("%s-%s" % [OWNERS[index], tag])
			steps.append([roots[index], 8.0 + 1.5 * index + _rng.randf_range(0.0, 2.0), 4, [], pool])
		var leaves: Array[String] = []
		var seen := {}
		for index in total - OWNERS.size() - 1:
			var name := "%s-%s" % [PACKAGES[(index * 5 + pool * 7) % PACKAGES.size()], tag]
			if seen.has(name):
				name = "%s-%d" % [name, index]
			seen[name] = true
			var needs: Array[String] = [roots[index % roots.size()]]
			steps.append([name, 14.0 + 2.0 * (index % 6) + _rng.randf_range(0.0, 4.0), 4, needs, pool])
			if leaves.size() < 6:
				leaves.append(name)
		steps.append(["image-%s" % tag, 9.0, 4, leaves, pool])
	for index in int(holds.get("render", 0)):
		steps.append(["render-%d" % (index + 1), 26.0 + 3.0 * (index % 5) + _rng.randf_range(0.0, 3.0), 6, [], WIDE])
	for index in int(holds.get("rebuilt", 0)):
		steps.append(["%s-rebuilt" % REBUILT[(_package + index) % REBUILT.size()], 10.0 + _rng.randf_range(0.0, 8.0), 1, [], BUILDERS])
	for index in int(holds.get("substituted", 0)):
		steps.append([PACKAGES[_package % PACKAGES.size()], 0.0, 1, [], BUILDERS, SUBSTITUTED])
		_package += 1
	return steps


func _evaluation_content(evaluation: Evaluation, status: int, phase: String) -> Dictionary:
	return {"created": false, "description": null, "evaluation_id": evaluation.id, "evaluation_kind": null, "phase": phase, "project": null,
		"repository": null, "status": status, "task": evaluation.task_id}


## The feed's word on an evaluation's status (its `evaluations` rows).
func _status(evaluation: Evaluation, status: String) -> void:
	evaluation.changed = _stamp()
	for row in _statuses:
		if row["id"] == evaluation.id:
			row["status"] = status
			row["at"] = evaluation.changed
			return
	_statuses.append({"id": evaluation.id, "status": status, "at": evaluation.changed})


func _step_evaluation(evaluation: Evaluation) -> void:
	var job := "eval:" + evaluation.id
	match evaluation.phase:
		QUEUED:
			if clock < evaluation.next:
				return
			var machine := _evaluator([])
			if machine == null:
				return
			evaluation.machine = machine
			evaluation.reading = true
			machine.jobs += 1
			_proto(machine, true, "job_offer", _rng.randi_range(140, 180))
			_proto(machine, false, "request_job_chunk")
			_emit("worker.job_dispatched", {"build_id": null, "evaluation_id": evaluation.id, "kind": 0, "project": _uuid("project"),
				"score": snappedf(_rng.randf_range(900.0, 2400.0), 0.01), "worker_id": machine.id})
			_proto(machine, true, "assign_job", _rng.randi_range(300, 420), job)
			_proto(machine, false, "assign_job_response", 0, job)
			evaluation.phase = FETCHING
			evaluation.next = clock + _rng.randf_range(1.5, 2.5)
			_status(evaluation, FETCHING)
			_emit("evaluation.started", _evaluation_content(evaluation, 8, "started"))
		FETCHING:
			if clock < evaluation.next:
				return
			evaluation.phase = EVALUATING
			evaluation.next = clock + _rng.randf_range(4.0, 6.0)
			_status(evaluation, EVALUATING)
			_emit("evaluation.evaluating", _evaluation_content(evaluation, 1, EVALUATING))
			if evaluation.holds.get("shards", false):
				_split(evaluation)
		EVALUATING:
			if clock < evaluation.next:
				if _rng.randf() < 0.6:
					_proto(evaluation.machine, false, "cache_query", 0, job)
					_proto(evaluation.machine, true, "cache_status", _rng.randi_range(400, 1400))
				if _rng.randf() < 0.3:
					_emit("evaluation.progress", {"evaluation_id": evaluation.id, "task": evaluation.task_id})
				for index in evaluation.shards.size():
					if _rng.randf() < 0.5:
						var shard := "%s:%d" % [job, index + 1]
						_proto(evaluation.shards[index], false, "eval_shard_request", 90, shard)
						_proto(evaluation.shards[index], true, "eval_shard_reply", _rng.randi_range(600, 1200), shard)
				return
			_stop_reading(evaluation)
			_emit("graph.recorded", {"entry_points": evaluation.steps.size(), "evaluation_id": evaluation.id, "skipped": false, "task": evaluation.task_id, "walked": evaluation.steps.size() * 9})
			evaluation.phase = BUILDING
			_status(evaluation, BUILDING)
			_emit("evaluation.building", _evaluation_content(evaluation, 3, BUILDING))
			if evaluation.holds.has("abort"):
				evaluation.abort_at = clock + float(evaluation.holds["abort"])
			_queue_builds(evaluation)
		BUILDING:
			_step_builds(evaluation)
		WAITING:
			_step_exec(evaluation)


## The worker an evaluation (or a shard of one) is read on: a worker the plan keeps, with the
## fewest jobs; never a proxy, nor one of `taken`.
func _evaluator(taken: Array) -> Machine:
	var best: Machine = null
	for machine in machines:
		if machine.state != UP or machine.release or not machine.worker() or machine.role in ["proxy", "exec"] or machine in taken:
			continue
		if best == null or machine.jobs < best.jobs:
			best = machine
	return best


## An evaluation read in shards: the reader plans them and two more workers take one each.
func _split(evaluation: Evaluation) -> void:
	var job := "eval:" + evaluation.id
	var taken: Array = [evaluation.machine]
	for index in 2:
		var machine := _evaluator(taken)
		if machine == null:
			break
		taken.append(machine)
		machine.jobs += 1
		evaluation.shards.append(machine)
	if evaluation.shards.is_empty():
		return
	stats["shards"] += 1
	_proto(evaluation.machine, false, "eval_shards_planned", 2048, job)
	for index in evaluation.shards.size():
		_proto(evaluation.shards[index], true, "assign_job", _rng.randi_range(300, 420), "%s:%d" % [job, index + 1])


func _stop_reading(evaluation: Evaluation) -> void:
	var job := "eval:" + evaluation.id
	for index in evaluation.shards.size():
		_proto(evaluation.shards[index], false, "job_completed", 0, "%s:%d" % [job, index + 1])
		evaluation.shards[index].jobs -= 1
	evaluation.shards = []
	if evaluation.reading:
		evaluation.reading = false
		evaluation.machine.jobs -= 1
		_proto(evaluation.machine, false, "job_completed", 0, job)


## The evaluation's graph is known: its steps queue (a step waits for the steps it depends on)
## and the packages a cache holds are substituted one after the other.
func _queue_builds(evaluation: Evaluation) -> void:
	var names := {}
	var due := clock + 0.5
	for step in evaluation.steps:
		names[step.id] = step.name
		if step.substituted:
			step.due = due
			due += _rng.randf_range(0.25, 0.6)
			continue
		step.state = BLOCKED if _waits(evaluation, step) else READY
		step.ready_at = clock
		_emit("build.status_changed", {"build_id": step.id, "derivation_build": step.drv, "evaluation_id": evaluation.id, "status": 1})
	_out.append({"kind": NAMES, "names": names})


func _waits(evaluation: Evaluation, step: Step) -> bool:
	for name in step.deps:
		var needed: Step = evaluation.by_name.get(name)
		if needed and not needed.finished():
			return true
	return false


## Whether a step can never run: a step it depends on broke or was skipped.
func _doomed(evaluation: Evaluation, step: Step) -> bool:
	for name in step.deps:
		var needed: Step = evaluation.by_name.get(name)
		if needed and (needed.state == BROKEN or needed.state == SKIPPED):
			return true
	return false


func _step_builds(evaluation: Evaluation) -> void:
	if evaluation.abort_at >= 0.0 and clock >= evaluation.abort_at:
		stats["aborted"] += 1
		_end(evaluation, ABORTED, 7)
		_say("scene", "info", "%s: \"%s\" aborted, a newer commit took its place (evaluation %s)" % [evaluation.task, evaluation.message, evaluation.id.left(8)],
			[{"kind": "evaluation", "id": evaluation.id.left(8)}])
		return
	if evaluation.holds.get("node_down", false) and not evaluation.downed and clock >= evaluation.at + 34.0:
		evaluation.downed = _lose_node(evaluation)
	var open := 0
	var broken := 0
	for step in evaluation.steps:
		if step.substituted and step.state != SUBSTITUTED:
			if clock >= step.due:
				_substitute(evaluation, step)
			else:
				open += 1
			continue
		match step.state:
			BLOCKED:
				if _doomed(evaluation, step):
					step.state = SKIPPED
					_emit("build.status_changed", {"build_id": step.id, "derivation_build": step.drv, "evaluation_id": evaluation.id, "status": 6})
				elif not _waits(evaluation, step):
					step.state = READY
					step.ready_at = clock
			RUNNING:
				if step.fault and clock >= step.started + FAILS_AFTER:
					_fail(evaluation, step, step.fault)
				elif clock >= step.ends:
					_complete(evaluation, step)
			FAILED:
				if step.heal_at >= 0.0 and clock >= step.heal_at:
					_heal(evaluation, step)
				if step.state == FAILED and clock >= step.retry_at:
					step.state = READY
					step.ready_at = clock
					_emit("build.status_changed", {"build_id": step.id, "derivation_build": step.drv, "evaluation_id": evaluation.id, "status": 8})
					_emit("build.status_changed", {"build_id": step.id, "derivation_build": step.drv, "evaluation_id": evaluation.id, "status": 1})
		if step.state == BROKEN or step.state == SKIPPED:
			broken += 1
		elif not step.finished():
			open += 1
	if open > 0:
		return
	if broken > 0:
		stats["failed"] += 1
		_end(evaluation, FAILED, 6)
		_say("scene", "fail", "%s: \"%s\" failed, %d of %d packages (evaluation %s)" % [evaluation.task, evaluation.message, broken, evaluation.steps.size(), evaluation.id.left(8)],
			[{"kind": "evaluation", "id": evaluation.id.left(8)}])
	elif evaluation.exec:
		_start_exec(evaluation)
	else:
		_pass(evaluation)


func _pass(evaluation: Evaluation) -> void:
	stats["passed"] += 1
	_end(evaluation, DONE, 5)
	var fetched := 0
	for step in evaluation.steps:
		if step.substituted:
			fetched += 1
	_say("scene", "ok", "%s: \"%s\" passed, %d built, %d substituted (evaluation %s)" % [evaluation.task, evaluation.message, evaluation.steps.size() - fetched, fetched, evaluation.id.left(8)],
		[{"kind": "evaluation", "id": evaluation.id.left(8)}])


## An evaluation ends (completed, failed or aborted): what still runs for it leaves its machine.
func _end(evaluation: Evaluation, phase: String, status: int) -> void:
	_stop_reading(evaluation)
	for step in evaluation.steps:
		if step.state == RUNNING:
			_leave(step)
	if evaluation.exec_vm:
		_stop_guest(evaluation, "aborted")
	evaluation.phase = phase
	evaluation.ended = clock
	_status(evaluation, phase)
	_emit("evaluation.%s" % phase, _evaluation_content(evaluation, status, phase))


## A package comes from a cache: the server says so, the feed names the source and the Slurm
## node (else the reading worker) whose store took it.
func _substitute(evaluation: Evaluation, step: Step) -> void:
	step.state = SUBSTITUTED
	stats["substituted"] += 1
	var machine := evaluation.machine
	_proto(machine, false, "cache_query", 0, "eval:" + evaluation.id)
	_proto(machine, true, "cache_status", _rng.randi_range(400, 1400))
	_emit("build.substituted", {"build_id": step.id, "derivation": step.drv, "derivation_build": step.drv, "derivation_path": null, "evaluation_id": evaluation.id,
		"evaluation_kind": null, "project": null, "status": 7, "task": null})
	var roll := _rng.randf()
	var source := UPSTREAM if roll < 0.62 else COMMUNITY if roll < 0.8 else PROJECT
	var nodes := _up(X86) + _up(ARM)
	var lands := _rng.randf() < 0.75
	var host: Machine = nodes[_rng.randi() % nodes.size()] if not nodes.is_empty() and lands else null
	if host:
		host.landed += 1
	_sources[source] = int(_sources.get(source, 0)) + 1
	_substitutions.push_front({"build": step.drv, "derivation": step.path, "name": step.name, "at": _stamp(), "source": source, "kind": "cache" if source == PROJECT else "upstream",
		"via": PROJECT, "cache_id": _caches[PROJECT] if source == PROJECT else "", "method": "narinfo", "host": host.name if host else "",
		"system": SYSTEMS[host.pool] if host else SYSTEMS[0], "worker": machine.id if machine else "", "signed_by": [UPSTREAM_KEY if source == UPSTREAM else "%s-1" % source]})
	_substitutions.resize(mini(_substitutions.size(), ROWS))


## A running step fails the way `fault` says (FAULTS); the healer looks at it a little later.
func _fail(evaluation: Evaluation, step: Step, fault: String) -> void:
	_proto(step.carrier, false, "log_chunk", 212, "build:" + step.drv)
	_leave(step)
	step.state = FAILED
	step.heal_at = clock + HEAL_AFTER
	step.retry_at = clock + RETRY_AFTER
	var status := int(FAULTS[fault]["status"])
	_emit("build.failed" if status == 4 else "build.status_changed", {"build_id": step.id, "derivation": step.drv, "derivation_build": step.drv, "derivation_path": null,
		"evaluation_id": evaluation.id, "evaluation_kind": null, "project": null, "status": status, "task": null})
	step.fault = "!" + fault


## The healer read the failure: it retries what was the infrastructure's while its budget
## lasts, declines the code's own, and leaves what a rule denies.
func _heal(evaluation: Evaluation, step: Step) -> void:
	step.heal_at = -1.0
	var fault := step.fault.trim_prefix("!")
	step.fault = ""
	var how: Dictionary = FAULTS[fault]
	var action := str(how["action"])
	if action == "retry" and _retries >= HEALER_PER_HOUR:
		action = "budget"
	stats[action] += 1
	_actions.append({"at": snappedf(epoch + clock, 0.1), "kind": action, "target": "build", "evaluation": evaluation.id, "id": step.id, "class": how["class"]})
	var refs := [{"kind": "evaluation", "id": evaluation.id.left(8)}]
	if action == "retry":
		_retries += 1
		_say("healer", "retry", "retried build %s (%s) in %s: %s" % [step.name, evaluation.id.left(8), evaluation.task, how["words"]], refs)
		return
	step.state = BROKEN
	_say("healer", "fail", "left build %s (%s) in %s: %s" % [step.name, evaluation.id.left(8), evaluation.task, how["words"] if action != "budget" else FAULTS["budget"]["words"]], refs)


func _complete(evaluation: Evaluation, step: Step) -> void:
	var job := "build:" + step.drv
	_proto(step.carrier, false, "nar_push", _rng.randi_range(20000, 2400000) * step.cores, job)
	_proto(step.carrier, false, "job_completed", 0, job)
	_leave(step)
	step.state = DONE
	stats["built"] += 1
	_stored += _rng.randf_range(2.0e6, 6.0e7)
	_emit("cache.nar.signed", {"cache": _caches[PROJECT], "hash": _hex("nar/" + step.drv)})
	if step.name.ends_with("-rebuilt"):
		_emit("cache.nar.signed", {"cache": _caches[STAGING], "hash": _hex("nar/staging/" + step.drv)})
	_emit("build.completed", {"build_id": step.id, "derivation": step.drv, "derivation_build": step.drv, "derivation_path": null, "evaluation_id": evaluation.id,
		"evaluation_kind": null, "project": null, "status": 3, "task": null})
	_cached.push_front({"build": step.drv, "derivation": step.path, "at": _stamp(), "cache": STAGING if step.name.ends_with("-rebuilt") else PROJECT})
	_cached.resize(mini(_cached.size(), ROWS))


## A step leaves its machine (and the worker that carried it).
func _leave(step: Step) -> void:
	var machine := step.machine
	if machine == null:
		return
	machine.used -= step.cores
	machine.jobs -= 1
	if machine.used <= 0:
		machine.idle_since = clock
	if step.pool == WIDE:
		machine.renders -= 1
	if step.carrier != machine and step.carrier:
		step.carrier.jobs -= 1
	step.machine = null
	step.carrier = null


## The ready steps go to machines with room, oldest evaluation first, DISPATCHES at most a
## step: a render to a wide worker, a small step to the builder with the most room (else into
## the cores a wide worker has to spare beside its render, or all of them while no render
## waits), a partition's build to the node of it with the most room.
func _dispatch() -> void:
	var sent := 0
	var renders_wait := false
	for evaluation in evaluations:
		for step in evaluation.steps:
			if evaluation.phase == BUILDING and step.state == READY and step.pool == WIDE:
				renders_wait = true
	for evaluation in evaluations:
		if evaluation.phase != BUILDING:
			continue
		for step in evaluation.steps:
			if step.state != READY:
				continue
			var machine := _room_for(step, renders_wait)
			if machine == null:
				continue
			_start(evaluation, step, machine)
			sent += 1
			if sent >= DISPATCHES:
				return


func _room_for(step: Step, renders_wait: bool) -> Machine:
	var best: Machine = null
	var most := 0
	for machine in machines:
		if machine.state != UP or machine.release:
			continue
		var fits := machine.pool == step.pool
		if step.pool == BUILDERS:
			fits = machine.pool == BUILDERS or machine.role == "edge" or (machine.pool == WIDE and (machine.renders > 0 or not renders_wait))
		if not fits:
			continue
		var free := machine.cores - machine.used
		if free < step.cores:
			continue
		var room := free + (100 if machine.pool == BUILDERS or machine.role == "edge" else 0)
		if room > most:
			most = room
			best = machine
	return best


func _start(evaluation: Evaluation, step: Step, machine: Machine) -> void:
	step.state = RUNNING
	step.machine = machine
	step.carrier = machine if machine.worker() else _dispatcher(machine)
	step.started = clock
	step.ends = clock + step.secs
	step.log_at = clock + _rng.randf_range(0.5, 2.0)
	machine.used += step.cores
	machine.jobs += 1
	if step.pool == WIDE:
		machine.renders += 1
	if step.carrier != machine:
		step.carrier.jobs += 1
	var job := "build:" + step.drv
	_proto(step.carrier, true, "job_offer", _rng.randi_range(140, 180))
	_emit("worker.job_dispatched", {"build_id": step.drv, "evaluation_id": evaluation.id, "kind": 1, "project": _uuid("project"),
		"score": snappedf(_rng.randf_range(900.0, 2400.0), 0.01), "worker_id": step.carrier.id})
	_proto(step.carrier, true, "assign_job", _rng.randi_range(300, 900), job)
	_proto(step.carrier, false, "assign_job_response", 0, job)
	_emit("build.status_changed", {"build_id": step.id, "derivation_build": step.drv, "evaluation_id": evaluation.id, "status": 2})


## The worker that dispatches into a Slurm node: its partition's dispatchers take the nodes in
## turn, by the node's number.
func _dispatcher(node: Machine) -> Machine:
	var names: Array = POOLS[node.pool]["dispatchers"]
	return named(str(names[node.ordinal % names.size()]))


# --- programs in guests ------------------------------------------------------------------------


func _warm_guest() -> void:
	_guest += 1
	var vm := _uuid("guest/%d" % _guest)
	_guests.append(vm)
	_emit("vm.state", {"worker_id": named("exec-x86-a").id, "vm": vm, "state": "warm", "exec_job": null})


## The builds are done: the evaluation's program is queued for a guest of the exec worker.
func _start_exec(evaluation: Evaluation) -> void:
	evaluation.phase = WAITING
	evaluation.exec_id = _uuid("loop/%d/wave/%d/exec" % [loop, evaluation.index])
	evaluation.exec_phase = -1
	evaluation.exec_next = clock + 1.5
	_status(evaluation, WAITING)
	_emit("evaluation.waiting", _evaluation_content(evaluation, 4, WAITING))
	_emit("exec_job.queued", {"job": evaluation.exec_id, "evaluation": evaluation.id, "status": 1, "entry_point_name": evaluation.exec})


func _step_exec(evaluation: Evaluation) -> void:
	if clock < evaluation.exec_next:
		return
	var host := named("exec-x86-a")
	var job := "exec:" + evaluation.exec_id
	if evaluation.exec_phase < 0:
		if _guests.is_empty():
			return
		evaluation.exec_vm = _guests.pop_front()
		host.jobs += 1
		host.used += 2
		_emit("vm.state", {"worker_id": host.id, "vm": evaluation.exec_vm, "state": "running", "exec_job": evaluation.exec_id})
		_emit("exec_job.started", {"job": evaluation.exec_id, "evaluation": evaluation.id, "status": 2, "entry_point_name": evaluation.exec})
		_proto(host, true, "assign_job", 420, job)
		evaluation.exec_phase = 0
		evaluation.exec_next = clock + 2.5
		return
	if evaluation.exec_phase < 4:
		_emit("exec_job.phase", {"job": evaluation.exec_id, "evaluation": evaluation.id, "status": 2, "phase": "stage-%d" % evaluation.exec_phase, "entry_point_name": evaluation.exec})
		_proto(host, false, "job_phase", 80, job)
		_proto(host, false, "log_chunk", _rng.randi_range(200, 3000), job)
		evaluation.exec_phase += 1
		evaluation.exec_next = clock + 2.5
		return
	stats["exec"] += 1
	_proto(host, false, "job_completed", 0, job)
	_emit("exec_job.completed", {"job": evaluation.exec_id, "evaluation": evaluation.id, "status": 3, "entry_point_name": evaluation.exec})
	_stop_guest(evaluation, "")
	_pass(evaluation)


## The guest of an evaluation's program stops and a fresh one warms up in its place.
func _stop_guest(evaluation: Evaluation, state: String) -> void:
	var host := named("exec-x86-a")
	if state:
		_emit("exec_job.%s" % state, {"job": evaluation.exec_id, "evaluation": evaluation.id, "status": 5, "entry_point_name": evaluation.exec})
	_emit("vm.state", {"worker_id": host.id, "vm": evaluation.exec_vm, "state": "stopped", "exec_job": evaluation.exec_id})
	evaluation.exec_vm = ""
	host.jobs -= 1
	host.used -= 2
	_warm_guest()


# --- the planner and the scaler ----------------------------------------------------------------


## The work the server knows of, per pool: the steps to place (one that waits counts half for
## `load`), how many they are and the seconds one takes on average.
func work() -> Array[Dictionary]:
	var need: Array[Dictionary] = []
	for pool in POOLS.size():
		need.append({"load": 0.0, "jobs": 0, "secs": 0.0})
	for evaluation in evaluations:
		if evaluation.phase != BUILDING:
			continue
		for step in evaluation.steps:
			if step.substituted or step.over():
				continue
			var entry: Dictionary = need[step.pool]
			entry["load"] += 0.5 if step.state == BLOCKED else 1.0
			entry["jobs"] += 1
			entry["secs"] += step.secs
	for entry in need:
		entry["secs"] = float(entry["secs"]) / maxi(int(entry["jobs"]), 1)
	return need


## How many machines of each pool the work at hand asks for, before the caps: a builder per
## two small steps, a wide worker per render, two nodes per three of a partition's builds; with
## nothing for the planner to place, the floor of builders.
func asked() -> Array[int]:
	var need := work()
	var want: Array[int] = [ceili(float(need[BUILDERS]["load"]) / int(POOLS[BUILDERS]["cores"])), int(need[WIDE]["jobs"]),
		ceili(int(need[X86]["jobs"]) / NODE_SHARE), ceili(int(need[ARM]["jobs"]) / NODE_SHARE)]
	if want[BUILDERS] + want[WIDE] == 0:
		want[BUILDERS] = FLOOR
	return want


## asked() within the caps.
func wanted() -> Array[int]:
	var want := asked()
	for pool in POOLS.size():
		want[pool] = mini(want[pool], int(POOLS[pool]["cap"]))
	return want


## A solve: the plan for the builders and the wide workers (the feed's `solver`) with its
## pools (the workers and the two Slurm partitions, _pools), then, with
## `act`, the scaler's pass over it. Workers the plan adds start at once and connect a little
## later; a type the plan has asked fewer of on three passes in a row loses its highest workers,
## STOPS at most a pass and only ones that hold no work.
func _plan(act: bool) -> void:
	var raw := asked()
	var want := wanted()
	var need := work()
	var types := []
	var others := []
	var nodes := []
	var actual := 0.0
	var planned := 0.0
	var other_planned := 0.0
	var outstanding := 0
	for entry in need:
		outstanding += int(entry["jobs"])
	for pool in [BUILDERS, WIDE]:
		var spec: Dictionary = POOLS[pool]
		var up := _up(pool)
		var keep := mini(up.size(), want[pool])
		var held := 0
		for index in up.size():
			var machine := up[index]
			machine.release = index >= keep
			held += 1 if machine.jobs > 0 else 0
			nodes.append({"worker_id": machine.id, "instance_type": spec["instance_type"], "release": machine.release,
				"ahead": not machine.release and machine.jobs == 0 and clock - machine.since < AHEAD and clock > AHEAD, "holds_work": machine.jobs > 0, "ready": true})
		var add := maxi(0, want[pool] - up.size())
		var jobs := float(need[pool]["jobs"])
		types.append({"instance_type": spec["instance_type"], "existing": up.size(), "keep": keep, "add": add, "release": up.size() - keep, "held": held,
			"jobs": jobs, "price_per_hour": spec["price"]})
		var faster := maxi(mini(want[pool], held), want[pool] - want[pool] / 3)  # the plan for the least cost: fewer nodes, more time
		others.append({"instance_type": spec["instance_type"], "keep": mini(up.size(), faster), "add": maxi(0, faster - up.size()), "release": maxi(0, up.size() - faster), "jobs": jobs})
		actual += up.size() * float(spec["price"])
		planned += want[pool] * float(spec["price"])
		other_planned += faster * float(spec["price"])
	var classes := []
	var unplaced := []
	var longest := 0.0
	for entry in need:
		if int(entry["jobs"]) > 0:
			longest = maxf(longest, float(entry["secs"]))
	var binds := raw[BUILDERS] > want[BUILDERS] or raw[WIDE] > want[WIDE]
	if int(need[BUILDERS]["jobs"]) > 0:
		classes.append({"architecture": SYSTEMS[0], "cpus_milli": 1000 * _vcpus(1, POOLS[BUILDERS]), "memory_mb": 2048, "secs": snappedf(float(need[BUILDERS]["secs"]), 0.1), "jobs": int(need[BUILDERS]["jobs"])})
	if int(need[WIDE]["jobs"]) > 0:
		var placed := mini(int(need[WIDE]["jobs"]), 2 * int(POOLS[WIDE]["cap"]))
		classes.append({"architecture": SYSTEMS[0], "cpus_milli": 1000 * _vcpus(6, POOLS[WIDE]), "memory_mb": 16384, "secs": snappedf(float(need[WIDE]["secs"]), 0.1), "jobs": placed})
		if int(need[WIDE]["jobs"]) > placed:
			unplaced.append({"architecture": SYSTEMS[0], "cpus_milli": 1000 * _vcpus(6, POOLS[WIDE]), "memory_mb": 16384, "secs": snappedf(float(need[WIDE]["secs"]), 0.1), "jobs": int(need[WIDE]["jobs"]) - placed})
	_method = "exact" if outstanding <= EXACT_UP_TO else "greedy"
	stats["ceiling"] += 1 if binds else 0
	stats["unplaced"] += 1 if not unplaced.is_empty() else 0
	stats["fallback"] += 1 if _method != "exact" else 0
	var cores := 0
	var used := 0
	var holding := 0
	var load := 0.0
	for pool in [BUILDERS, WIDE]:
		cores += want[pool] * int(POOLS[pool]["cores"])
		load += float(need[pool]["jobs"]) * float(need[pool]["secs"]) * (1.0 if pool == BUILDERS else 6.0)
		for machine in _up(pool):
			used += machine.used
			holding += 1 if machine.jobs > 0 else 0
	var horizon := _horizon(longest, load, cores, binds)
	var ceiling := 0.0
	for pool in [BUILDERS, WIDE]:
		ceiling += int(POOLS[pool]["cap"]) * float(POOLS[pool]["price"])
	_solver = {"known": true, "planned_at": _stamp(), "method": _method, "objective": "time", "mode": "act", "actual_per_hour": snappedf(actual, 0.01),
		"planned_per_hour": snappedf(planned, 0.01), "ceiling_binds": binds, "unplaced": unplaced.size(), "types": types, "nodes": nodes, "work": classes, "unplaced_work": unplaced,
		"horizon_secs": horizon, "ceiling_per_hour": snappedf(ceiling + _build_ceiling(), 0.01),
		"other": {"objective": "cost", "method": "exact", "planned_per_hour": snappedf(other_planned, 0.01), "horizon_secs": TARGET_SECS, "types": others}}
	_solver["pools"] = _pools(want, need, actual, planned)
	_solver["pools"][0].merge({"objective": "time", "method": _method, "ceiling_per_hour": snappedf(ceiling, 0.01), "horizon_secs": horizon, "other_horizon_secs": TARGET_SECS,
		"other_per_hour": snappedf(other_planned, 0.01), "ceiling_binds": binds, "unplaced": unplaced.size(), "held": holding, "jobs": outstanding})
	var busy_share := clampf(float(used) / cores, 0.0, 1.0) if cores > 0 else 0.0
	_solver["considered"] = {"workers": {"cpu": snappedf(busy_share, 0.01), "memory": snappedf(busy_share * 0.7, 0.01),
		"binding": "ceiling" if binds else "capacity" if not unplaced.is_empty() else "time" if horizon >= TARGET_SECS else "", "horizons": _tried(horizon, planned, binds)}}
	_solver["trace"] = _trace(maxf(actual, planned), planned, other_planned, outstanding)
	_plans += 1
	_horizons.append({"at": _stamp(), "p95_secs": horizon})
	if _horizons.size() > 24:
		_horizons.pop_front()
	_solver["performance"] = _performance(_solver, _horizons, _plans, int(stats["fallback"]), int(stats["ceiling"]))
	_note_resize(types)
	if not act:
		return
	for pool in [BUILDERS, WIDE]:
		var spec: Dictionary = POOLS[pool]
		var up := _up(pool)
		var running := up.size() + count(pool, BOOTING)
		var started := _launch(pool, want[pool] - running)
		if started > 0:
			_say("planner", "scale-out", "+%d %s %s %d→%d" % [started, spec["instance_type"], spec["label"], running, running + started])
		_fewer[pool] = _fewer[pool] + 1 if up.size() > want[pool] else 0
		if _fewer[pool] < 3:
			continue
		var stopped: Array[Machine] = []
		while stopped.size() < STOPS and not up.is_empty() and up.back().release and up.back().jobs == 0:
			stopped.append(up.pop_back())
		if stopped.is_empty():
			continue
		var refs := []
		for machine in stopped:
			_disconnect(machine)
			refs.append({"kind": "worker", "id": machine.name})
		_say("planner", "scale-in", "-%d %s %s %d→%d" % [stopped.size(), spec["instance_type"], spec["label"], up.size() + stopped.size(), up.size()], refs)


## The horizon of the plan for the least time (seconds): the longest job and a quarter, and the
## work at hand (`load`, core seconds) shared out over the planned `cores`; never under a
## quarter of a minute or over the `target`, and past the target by half when the spend ceiling binds.
static func _horizon(longest: float, load: float, cores: int, binds: bool, target: float = TARGET_SECS) -> float:
	var secs := maxf(longest, 15.0) * 1.25 + load / maxi(cores, 1)
	return snappedf(target * 1.5 if binds else clampf(secs, 15.0, target), 0.1)


## How well the demo's planner does, made up from its own plan (the plan's `performance`): the
## wait is the plan's horizon against the target (the median two fifths of it), with the last
## plans' horizons as its history; the money is the pools' spend against their ceilings, and
## the least that would have done the work is the spend of the nodes that hold work; a pool's
## idle nodes are the ones that hold no work and it is short of the nodes the plan adds while
## work waits; the plans a ceiling held count as overruled; the solve's time is the trace's,
## its limit five seconds, and the shares are of the plans made so far; every plan that was not
## a fallback counts as the solver's own, under the greedy answer by what its trace came down,
## and the sums of what that saved are those plans' five seconds each at that price, and a
## tenth of those seconds as the time.
static func _performance(plan: Dictionary, waits: Array, plans: int, fallbacks: int, held_back: int) -> Dictionary:
	var actual := 0.0
	var ceiling := 0.0
	var needed := 0.0
	var pools := []
	for pool in plan["pools"]:
		var nodes := int(pool["nodes_now"])
		var busy := mini(int(pool.get("held", 0)), nodes)
		actual += float(pool["actual_per_hour"])
		needed += float(pool["actual_per_hour"]) * busy / nodes if nodes > 0 else 0.0
		pools.append({"name": pool["name"], "busy": busy, "idle": nodes - busy, "short": int(pool["add"]) if int(pool.get("jobs", 0)) > busy else 0})
	ceiling = float(plan["ceiling_per_hour"])
	var trace: Dictionary = plan["trace"]
	var greedy := float(fallbacks) / maxi(plans, 1)
	var own := maxi(plans - fallbacks, 0)
	var under := snappedf(maxf(float(trace["incumbents"].front()["per_hour"]) - float(trace["incumbents"].back()["per_hour"]), 0.0), 0.01)
	var stood := int(plans * PLAN_EVERY)
	return {"window_secs": 3600,
		"wait": {"target_secs": TARGET_SECS, "p50_secs": snappedf(float(plan["horizon_secs"]) * 0.4, 0.1), "p95_secs": plan["horizon_secs"], "jobs": plans, "history_secs": 24 * PLAN_EVERY, "history": waits.duplicate(true)},
		"money": {"actual_per_hour": snappedf(actual, 0.01), "ceiling_per_hour": ceiling, "oracle_per_hour": snappedf(needed, 0.01)},
		"fit": {"pools": pools, "overruled": held_back, "plans": plans},
		"solve": {"millis": trace["incumbents"].back()["millis"], "limit_millis": 5000, "gap": trace["gap"], "age_secs": 0, "shares": {"optimal": snappedf(1.0 - greedy, 0.001), "limit": 0.0, "greedy": snappedf(greedy, 0.001), "fallback": 0.0},
			"beat_greedy": {"plans": plans, "differed": own, "saved_per_hour": under, "saved": {"window_secs": stood, "plans": plans, "dollars": snappedf(under * own * PLAN_EVERY / 3600.0, 0.01), "secs": snappedf(own * PLAN_EVERY * 0.1, 0.1)}}}}


## The solve's trace the demo's planner makes up for its workers (the plan's `trace`): the
## plans it held one after the other, from the dearer of the fleet as it is and the plan down
## to the plan in even steps (one more step per ten jobs, five at most), a quarter of a
## second apart; the bound is the price of the plan for the least cost, the gap how far the
## plan stands over it, and the nodes explored three per job and step.
static func _trace(start: float, planned: float, bound: float, jobs: int) -> Dictionary:
	var steps := clampi(1 + jobs / 10, 1, 5)
	var incumbents := []
	for step in steps + 1:
		incumbents.append({"millis": step * 250, "per_hour": snappedf(lerpf(start * 1.25, planned, float(step) / steps), 0.01)})
	return {"pool": "workers", "incumbents": incumbents, "bound": snappedf(minf(bound, planned), 0.01), "gap": snappedf((planned - minf(bound, planned)) / planned, 0.001) if planned > 0.0 else 0.0,
		"nodes": 3 * jobs * (steps + 1)}


## The spend ceiling of the two partitions together: every node they may have, by its price.
static func _build_ceiling() -> float:
	return int(POOLS[X86]["cap"]) * float(POOLS[X86]["price"]) + int(POOLS[ARM]["cap"]) * float(POOLS[ARM]["price"])


## The horizons the planner says it tried on the way to `horizon` (the plan's `considered`):
## the shortest first, each with what its fleet would cost an hour; the ones a ceiling that
## binds allows no fleet for are not feasible.
static func _tried(horizon: float, per_hour: float, binds: bool) -> Array:
	var rows := []
	var steps := [0.5, 0.75, 1.0] if binds else [1.0]
	for step in steps:
		rows.append({"secs": snappedf(horizon * step, 0.1), "per_hour": snappedf(per_hour / step, 0.01), "feasible": step == 1.0})
	return rows


## The plan's pools (the feed's `solver.pools`): the workers in one row, then the Slurm
## partitions, one pool per architecture, each with the nodes it has and how many the plan adds
## or releases on the way to what the work at hand asks for within the pool's floor and cap: a
## burst of nodes at most a pass, and STOPS idle ones at most. The server sets the partitions'
## autoscalers by the plan (`acting`); a plan that moves a pool wrote it.
func _pools(want: Array[int], need: Array[Dictionary], actual: float, planned: float) -> Array:
	var workers := 0
	var asked_workers := 0
	for pool in [BUILDERS, WIDE]:
		workers += _up(pool).size()
		asked_workers += want[pool]
	var rows := [{"name": "workers", "architecture": "", "queued": 0, "running": int(need[BUILDERS]["jobs"]) + int(need[WIDE]["jobs"]), "nodes_now": workers, "nodes_planned": asked_workers,
		"add": maxi(0, asked_workers - workers), "release": maxi(0, workers - asked_workers), "actual_per_hour": snappedf(actual, 0.01), "planned_per_hour": snappedf(planned, 0.01)}]
	for pool in [X86, ARM]:
		var spec: Dictionary = POOLS[pool]
		var up := _up(pool).size()
		var there := up + count(pool, BOOTING) + count(pool, DOWN)
		var wanted_nodes := maxi(want[pool], int(spec["floor"]))
		var busy := 0
		for machine in _up(pool):
			busy += 1 if machine.used > 0 else 0
		var add := clampi(wanted_nodes - there, 0, int(spec["burst"]))
		var release := clampi(mini(up - wanted_nodes, up - busy), 0, STOPS)
		stats["pool_adds"] += 1 if add > 0 else 0
		stats["pool_releases"] += 1 if release > 0 else 0
		var capped := want[pool] >= int(spec["cap"]) and int(need[pool]["jobs"]) > want[pool]
		var planned_nodes := there + add - release
		rows.append({"name": "slurm/%s" % SYSTEMS[pool], "architecture": SYSTEMS[pool], "instance_type": spec["instance_type"], "queued": maxi(0, int(need[pool]["jobs"]) - busy), "running": busy,
			"nodes_now": there, "nodes_planned": planned_nodes, "add": add, "release": release, "actual_per_hour": snappedf(there * float(spec["price"]), 0.01),
			"planned_per_hour": snappedf(planned_nodes * float(spec["price"]), 0.01), "min": spec["floor"], "max": spec["cap"], "acting": true, "wrote": add > 0 or release > 0,
			"objective": "time", "method": "exact", "ceiling_per_hour": snappedf(_build_ceiling(), 0.01), "ceiling_binds": capped, "unplaced": 0,
			"horizon_secs": _horizon(float(need[pool]["secs"]), float(need[pool]["jobs"]) * float(need[pool]["secs"]) * 8.0, planned_nodes * int(spec["cores"]), capped, BUILD_TARGET_SECS),
			"other_horizon_secs": BUILD_TARGET_SECS, "other_per_hour": snappedf(maxi(busy, int(spec["floor"])) * float(spec["price"]), 0.01), "held": busy, "jobs": int(need[pool]["jobs"]),
			"demand": wanted_nodes, "replicas": there, "boot_secs": BUILD_BOOT_SECS, "idle_release_secs": BUILD_IDLE_SECS, "window_secs": 120.0})
	return rows


## Starts up to `more` machines of a pool that are off, the lowest ordinals first; how many.
func _launch(pool: int, more: int) -> int:
	var started := 0
	for machine in machines:
		if machine.pool == pool and machine.state == OFF and started < more:
			machine.state = BOOTING
			machine.ready_at = clock + _rng.randf_range(BOOT.x, BOOT.y)
			started += 1
	return started


## A plan that releases every worker of one type and adds the other replaces the one by the
## other: counted once per replacement, as an upgrade or a downgrade by the types' prices.
func _note_resize(types: Array) -> void:
	var resize := ""
	for from in types.size():
		var to := 1 - from
		if types[from]["release"] > 0 and types[from]["keep"] == 0 and types[from]["add"] == 0 and types[to]["add"] > 0 and types[to]["release"] == 0:
			resize = "upgrades" if float(types[to]["price_per_hour"]) > float(types[from]["price_per_hour"]) else "downgrades"
	if resize and resize != _resize:
		stats[resize] += 1
	_resize = resize


## The Slurm partitions follow their queues: a partition short of nodes starts a burst of them,
## and its history is sampled for the dispatcher's card.
func _scale_partitions() -> void:
	var want := wanted()
	for pool in [X86, ARM]:
		var spec: Dictionary = POOLS[pool]
		var running := count(pool, UP) + count(pool, BOOTING) + count(pool, DOWN)
		_targets[pool] = maxi(want[pool], int(spec["floor"]))
		if _targets[pool] > running:
			var started := _launch(pool, mini(_targets[pool] - running, int(spec["burst"])))
			if started > 0:
				_say("scaler", "scale-out", "%s: %d jobs wait, %d nodes -> %d" % [spec["name"], int(work()[pool]["jobs"]), running, running + started])
		var busy := 0
		for machine in _up(pool):
			busy += 1 if machine.used > 0 else 0
		var history: Dictionary = _history.get(pool, {"step": PLAN_EVERY, "nodes": [], "busy": [], "target": []})
		for pair in [["nodes", count(pool, UP)], ["busy", busy], ["target", _targets[pool]]]:
			history[pair[0]].append(pair[1])
			if history[pair[0]].size() > 36:
				history[pair[0]].pop_front()
		_history[pool] = history


## A frame of the Slurm nodes: one idle for IDLE_BEFORE_DRAIN seconds that its partition no
## longer asks for drains and leaves, a lost one comes back.
func _step_nodes() -> void:
	for pool in [X86, ARM]:
		var up := _up(pool)
		var spare: int = up.size() - int(_targets[pool])
		for machine in up:
			spare -= 1 if machine.release else 0
		for index in range(up.size() - 1, -1, -1):
			var machine := up[index]
			if machine.release:
				if clock >= machine.drain_at and machine.used == 0:
					_disconnect(machine)
				continue
			if spare > 0 and machine.used == 0 and clock - machine.idle_since >= IDLE_BEFORE_DRAIN:
				machine.release = true
				machine.drain_at = clock + DRAIN
				spare -= 1
				if machine.ordinal % 6 == 0:
					_say("scaler", "drain", "%s: draining %s, idle and no longer asked for" % [POOLS[pool]["name"], machine.name], [{"kind": "moon", "id": machine.name}])
	for machine in machines:
		if machine.state == DOWN and clock >= machine.back_at:
			machine.state = UP
			machine.idle_since = clock
			_say("scaler", "resume", "%s is back and takes work again" % machine.name, [{"kind": "moon", "id": machine.name}])


## A busy node of the evaluation's x86 builds is lost: one build on it fails (the healer
## retries it), the others go back to the queue.
func _lose_node(evaluation: Evaluation) -> bool:
	for step in evaluation.steps:
		if step.state != RUNNING or step.pool != X86:
			continue
		var machine := step.machine
		for other_evaluation in evaluations:
			for other in other_evaluation.steps:
				if other.state == RUNNING and other.machine == machine and other != step:
					_leave(other)
					other.state = READY
					_emit("build.status_changed", {"build_id": other.id, "derivation_build": other.drv, "evaluation_id": other_evaluation.id, "status": 1})
		_fail(evaluation, step, "node")
		machine.state = DOWN
		machine.used = 0
		machine.jobs = 0
		machine.back_at = clock + DOWN_FOR
		stats["down"] += 1
		_say("scaler", "fail", "%s stopped answering: its jobs go back to the queue" % machine.name, [{"kind": "moon", "id": machine.name}])
		return true
	return false


# --- the fleet feed's document -----------------------------------------------------------------


func _fleet() -> void:
	var nodes := []
	var jobs := []
	var by_host := {}
	var machines_rows := []
	for machine in machines:
		if machine.state == UP or machine.state == DOWN:
			machines_rows.append(_machine_row(machine))
		if machine.worker() or (machine.state != UP and machine.state != DOWN):
			continue
		var spec: Dictionary = POOLS[machine.pool]
		var state := "down" if machine.state == DOWN else "drain" if machine.release else "idle" if machine.used == 0 else "allocated" if machine.used >= machine.cores else "mixed"
		var node := {"name": machine.name, "arch": spec["arch"], "partition": spec["name"], "state": state, "cpus_alloc": _vcpus(machine.used, spec), "cpus_total": _vcpus(machine.cores, spec),
			"jobs": [], "building": [], "building_kind": "none"}
		nodes.append(node)
		by_host[machine.name] = node
	for evaluation in evaluations:
		if evaluation.phase != BUILDING:
			continue
		for step in evaluation.steps:
			if not POOLS[step.pool]["slurm"] or (step.state != RUNNING and step.state != READY):
				continue
			var job := {"id": step.id.left(8), "name": "Nix Build - %s" % step.path.get_file(), "partition": POOLS[step.pool]["name"], "node": "", "state": "pending", "elapsed_s": 0.0,
				"user": "gradient", "cpus": _vcpus(step.cores, POOLS[step.pool]), "mem_mb": 2048 * _vcpus(step.cores, POOLS[step.pool]), "reason": "Resources" if count(step.pool, BOOTING) == 0 else "Nodes required for job are DOWN, DRAINED or reserved",
				"wait_s": snappedf(clock - step.ready_at, 0.1), "priority": 100 + evaluation.index, "evaluations": [{"id": evaluation.id, "build": step.id, "name": step.name, "shared": false}]}
			if step.state == RUNNING:
				var node: Dictionary = by_host[step.machine.name]
				var ran := clock - step.started
				job["node"] = step.machine.name
				job["state"] = "running"
				job["reason"] = ""
				job["elapsed_s"] = snappedf(ran, 0.1)
				job["wait_s"] = snappedf(step.started - step.ready_at, 0.1)
				if ran < 3.0:
					var fetching := step.id.unicode_at(0) % 2 == 0
					var first := step.id.unicode_at(1) % 20
					job["building"] = []
					job["building_kind"] = "none"
					job["activity_kind"] = "fetching" if fetching else "copying"
					job["activity"] = "%s: %s" % ["substituting" if fetching else "copying in", ", ".join(PackedStringArray(PACKAGES.slice(first, first + 3)))]
				elif step.ends - clock < 2.5:
					job["building"] = []
					job["building_kind"] = "none"
					job["activity_kind"] = "uploading"
					job["activity"] = "uploading: %s" % step.name
				else:
					job["building"] = [step.name]
					job["building_kind"] = "live"
					node["building"].append(step.name)
					node["building_kind"] = "live"
				job["log_bytes"] = int(ran * 2400.0)
				node["jobs"].append(job["id"])
			jobs.append(job)
	var gates := {}
	var scaling := {}
	var need := work()
	for pool in [X86, ARM]:
		var spec: Dictionary = POOLS[pool]
		var up := _up(pool)
		var busy := 0
		for machine in up:
			busy += 1 if machine.used > 0 else 0
		var pending := 0
		for job in jobs:
			if job["state"] == "pending" and job["partition"] == spec["name"]:
				pending += 1
		var replicas := up.size() + count(pool, BOOTING) + count(pool, DOWN)
		gates[spec["name"]] = {"target": _targets[pool], "replicas": replicas, "busy": busy, "usable": up.size(), "pending_jobs": pending, "pending_cpus": _vcpus(pending * 4, spec),
			"need": ceili(int(need[pool]["jobs"]) / NODE_SHARE), "min": spec["floor"], "max": spec["cap"], "hold_target": null, "hold_until": 0, "paused": false,
			"last_decision": "%s %s" % [spec["name"], "scales out" if _targets[pool] > replicas else "drains" if _targets[pool] < up.size() else "steady"]}
		scaling[spec["name"]] = {"driver": "keda", "replicas": replicas, "ready": up.size(), "nodes": up.size(), "busy": busy, "target": _targets[pool], "min": spec["floor"], "max": spec["cap"],
			"paused": false, "instance_type": spec["instance_type"], "nodegroup": "slurm-%s" % spec["name"], "capacity_type": "SPOT", "history": _history.get(pool, {}).duplicate(true)}
	var exec := named("exec-x86-a")
	var prices := {}
	for spec in POOLS + FIXED:
		prices[spec["instance_type"]] = spec["price"]
	var in_flight := 0
	for evaluation in evaluations:
		in_flight += 1 if evaluation.open() else 0
	var sources := []
	for source in _sources:
		sources.append({"source": source, "kind": "cache" if source == PROJECT else "upstream", "count": _sources[source]})
	_out.append({"kind": FLEET, "document": {
		"polled_at": _stamp(), "label": PROJECT, "project": PROJECT, "nodes": nodes, "jobs": jobs,
		"topology": {"dispatchers": {"x86": {"worker": "^graph-x86-"}, "arm": {"worker": "^graph-arm-"}}, "exec_hosts": {exec.name: {"worker": "^%s$" % exec.name}}},
		"autoscale": {"slurm": {"known": true, "stale": false, "age_s": snappedf(fmod(clock, PLAN_EVERY), 0.1), "error": "", "entries": gates},
			"exec": {"known": true, "stale": false, "age_s": snappedf(fmod(clock, PLAN_EVERY), 0.1), "error": "", "entries": {exec.name: {"state": "running", "work": exec.jobs,
				"open_attempts": 0, "idle_since": 0, "want": 1, "hold_until": 0, "queued": 0, "running": exec.jobs, "evals_in_flight": in_flight, "unsatisfiable": 0}}}},
		"scaling": {"known": true, "error": "", "polled_at": _stamp(), "entries": scaling},
		"solver": _solver.duplicate(true),
		"healer": {"known": true, "mode": "live", "now": snappedf(epoch + clock, 0.1), "last_pass": snappedf(epoch + clock - fmod(clock, PLAN_EVERY), 0.1),
			"breaker": {"open": false, "open_until": 0, "consecutive": 0},
			"budget": {"per_hour": HEALER_PER_HOUR, "used": _retries, "left": HEALER_PER_HOUR - _retries}, "actions": _actions.duplicate(true)},
		"merge_queues": [_queue()],
		"dispatch": server_machine(),
		"instance_types": _instance_types(),
		"cost": {"known": true, "currency": "USD", "basis": "list price", "error": "", "prices": {"instances": prices, "storage_gb_month": 0.023},
			"machines": machines_rows + _ended.duplicate(true),
			"caches": [{"name": PROJECT, "stored_bytes": int(3.2e11 + _stored), "sent_bytes_24h": int(6.0e10 + _stored * 0.6)}, {"name": STAGING, "stored_bytes": int(2.1e10 + _stored * 0.1), "sent_bytes_24h": int(2.0e9)}]},
		"substitutions": _substitutions.duplicate(true), "substitution_sources": sources,
		"cached": _cached.duplicate(true), "evaluations": _statuses.duplicate(true)}})


## `cores` places of a machine of `spec` in the vcpus of its type.
static func _vcpus(cores: int, spec: Dictionary) -> int:
	return cores * int(TYPE_SIZES[spec["instance_type"]][0]) / int(spec["cores"])


## What the scene's machines run on, as a fleet feed's `instance_types` object: the sizes of
## the types, and the type of every worker that is up (the Slurm nodes' types are their
## machines' in `cost`).
func _instance_types() -> Dictionary:
	var types := {}
	for type in TYPE_SIZES:
		types[type] = {"vcpu": TYPE_SIZES[type][0], "mem_gb": TYPE_SIZES[type][1]}
	var workers := {}
	for machine in machines:
		if machine.worker() and machine.state == UP:
			workers[machine.name] = _spec(machine)["instance_type"]
	return {"types": types, "workers": workers}


## The machine the server runs on, as a fleet feed's `dispatch` object: the type, its size and
## price, the node, the types it could run on, and the request for another one while it is open.
## The scene's operator carries a request out SERVER_MOVE seconds after it was made.
func server_machine() -> Dictionary:
	if not server_request.is_empty() and clock - float(server_request["asked"]) >= SERVER_MOVE:
		_say("operator", "ok", "the server moved from %s to %s as requested" % [server_type, server_request["type"]])
		server_type = str(server_request["type"])
		server_request = {}
	var options := []
	var current := {}
	for row in SERVER_OPTIONS:
		var option: Dictionary = row.duplicate()
		option["current"] = option["type"] == server_type
		options.append(option)
		if option["current"]:
			current = option
	var asked: Variant = null
	if not server_request.is_empty():
		asked = {"type": server_request["type"], "from": server_request["from"], "at": server_request["at"]}
	return {"known": true, "polled_at": _stamp(), "error": "", "pod": "server-0", "node": "system-1", "nodegroup": "system", "instance_type": server_type, "arch": "x86_64",
		"capacity": "on-demand", "zone": "zone-a", "launched_at": int(epoch) - 86400 * 12, "vcpu": current["vcpu"], "mem_gb": current["mem_gb"], "usd_h": current["usd_h"],
		"options": options, "currency": "USD", "basis": "list price", "requests": true, "requested": asked}


## A request for the server to run on `type`, as a feed's `dispatch/request` route answers it:
## written down (and shown as pending by the next document) when it is one of the options and
## not the type the server runs on.
func request_server(type: String) -> Dictionary:
	if type == server_type:
		return {"ok": false, "error": "the server already runs on %s" % type}
	for row in SERVER_OPTIONS:
		if row["type"] == type:
			server_request = {"type": type, "from": server_type, "at": int(epoch + clock), "asked": clock}
			_fleet_soon = true  # the next step answers with a document that shows it
			_say("operator", "info", "%s requested for the server (now %s): pending" % [type, server_type])
			return {"ok": true, "stage": "awaiting", "applies": false, "requested": {"type": type, "from": server_type, "at": int(epoch + clock)}}
	return {"ok": false, "error": "not one of the listed instance types"}


## The request is taken back, as a feed's `dispatch/cancel` route answers it.
func cancel_server() -> Dictionary:
	_fleet_soon = true
	var had := not server_request.is_empty()
	if had:
		_say("operator", "info", "the request for %s was cancelled" % server_request["type"])
	server_request = {}
	return {"ok": true, "stage": "rest", "requested": null, "cancelled": had}


## The merge queue of the project's repository: a pull request per release and ci evaluation in
## flight, in the order they came; one whose evaluation ended leaves MERGE_AFTER seconds later,
## merged when it passed and turned back when it did not.
func _queue() -> Dictionary:
	var entries := []
	var pr_tasks := {}
	for evaluation in evaluations:
		if evaluation.number == 0:
			continue
		var done := 0
		for step in evaluation.steps:
			done += 1 if step.finished() else 0
		var ended := not evaluation.open()
		var title := "%s: %s" % [evaluation.task, evaluation.message]
		if ended and clock - evaluation.ended >= MERGE_AFTER:
			var merged := evaluation.phase == DONE
			stats["merged" if merged else "turned_back"] += 1
			_left.append({"number": evaluation.number, "title": title, "state": "MERGEABLE" if merged else "UNMERGEABLE",
				"word": "merging" if merged else "checks failed", "position": 1, "task": evaluation.task, "evaluation": evaluation.id, "left_at": _stamp(), "merged": merged,
				"pr_state": "merged" if merged else "open", "merged_at": _stamp() if merged else "", "gone_at": clock})
			evaluation.number = 0
			continue
		var state := "QUEUED" if evaluation.phase in [QUEUED, FETCHING, EVALUATING] else "AWAITING_CHECKS" if not ended else "MERGEABLE" if evaluation.phase == DONE else "UNMERGEABLE"
		pr_tasks[str(evaluation.number)] = {"task": evaluation.task, "task_id": evaluation.task_id, "evaluation": evaluation.id, "task_display": evaluation.task}
		entries.append({"id": _uuid("pr/%d" % evaluation.number), "position": entries.size() + 1, "number": evaluation.number, "title": title,
			"url": "https://git.example.org/%s/pulls/%d" % [QUEUE_REPO, evaluation.number], "author": ["ada", "grace", "linus", "margaret"][evaluation.number % 4],
			"branch": "%s/%s" % [evaluation.task, evaluation.message.replace(" ", "-")], "draft": false, "state": state, "word": state.to_lower().replace("_", " "),
			"enqueued_at": _stamp(evaluation.enqueued), "age_s": int(clock - evaluation.enqueued) + 240 * (entries.size() + 1),
			"eta_s": int(maxf(60.0 - (clock - evaluation.enqueued), 5.0)), "jump": evaluation.task == "release" and entries.size() > 0, "solo": false, "stack": "", "head": evaluation.commit.left(12),
			"checks": {"state": "FAILURE" if state == "UNMERGEABLE" else "SUCCESS" if state == "MERGEABLE" else "PENDING", "failed": ["build"] if state == "UNMERGEABLE" else [],
				"pending": evaluation.steps.size() - done, "passed": done, "total": evaluation.steps.size()},
			"task": evaluation.task, "task_id": evaluation.task_id, "evaluation": evaluation.id})
	_left = _left.filter(func(gone: Dictionary) -> bool: return clock - float(gone["gone_at"]) < LEFT_KEPT)
	return {"project": PROJECT, "project_display": PROJECT, "repo": QUEUE_REPO, "repository": "https://git.example.org/%s" % QUEUE_REPO, "branch": "main", "label": PROJECT,
		"tasks": ["release", "ci"], "pr_tasks": pr_tasks, "entries": entries, "left": _left.duplicate(true), "total": entries.size(), "polled_at": _stamp(), "age_s": 0, "error": "", "known": true}

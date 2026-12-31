# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Dispatch
extends RefCounted
## The machine the Gradient server itself runs on, as the fleet feed carries it (its `dispatch`
## object): the instance type, its vcpus, memory and price per hour, the node it is (name, node
## group, architecture, capacity type, zone, launch time), the types it could run on instead
## (`options`), whether the feed takes a request for another type (`requests`) and the one asked
## for now (`requested`: {type, from, at}). A request is a note the feed keeps and serves back:
## it shows here as pending until it is cancelled or the server runs on that type; nothing in
## this console resizes a server. Unknown without the object. Pure: parse() reads, the rest
## answers.

## The routes beside the feed a request and its cancellation are posted to.
const REQUEST_ROUTE := "dispatch/request"
const CANCEL_ROUTE := "dispatch/cancel"
## The lever's id and words in the instance-type panel.
const LEVER_ID := "dispatch"
const LEVER_LABEL := "dispatch server"
const MECHANISM := "the request is written down for an operator; nothing is resized from here"
## The most vcpu pips the plate draws one by one; past that a pip stands for several.
const PIPS := 16

var known := false
var instance_type := ""
var vcpu := 0
var mem_gb := 0.0
var usd_h := 0.0
var node := ""
var nodegroup := ""
var arch := ""
var capacity := ""
var zone := ""
var launched_at := 0.0
var currency := "USD"
var basis := ""
var error := ""
## [{type, vcpu, mem_gb, usd_h}], the smallest first; the current type is always among them.
var options: Array[Dictionary] = []
var requests := false
## The type asked for ("" for none), the type it was asked from and when (unix seconds).
var requested := ""
var requested_from := ""
var requested_at := 0.0


static func parse(document: Variant) -> Dispatch:
	var dispatch := Dispatch.new()
	if not document is Dictionary or str(document.get("instance_type", "")).is_empty():
		return dispatch
	var known_: Variant = document.get("known", true)
	dispatch.known = not (known_ is bool and not known_)
	dispatch.instance_type = str(document["instance_type"])
	dispatch.vcpu = int(_number(document.get("vcpu")))
	dispatch.mem_gb = _number(document.get("mem_gb"))
	dispatch.usd_h = _number(document.get("usd_h"))
	dispatch.node = str(document.get("node", ""))
	dispatch.nodegroup = str(document.get("nodegroup", ""))
	dispatch.arch = str(document.get("arch", ""))
	dispatch.capacity = str(document.get("capacity", ""))
	dispatch.zone = str(document.get("zone", ""))
	dispatch.launched_at = _number(document.get("launched_at"))
	dispatch.currency = str(document.get("currency", "USD"))
	dispatch.basis = str(document.get("basis", ""))
	dispatch.error = str(document.get("error", ""))
	var seen := {}
	for row in document.get("options") if document.get("options") is Array else []:
		if row is Dictionary and str(row.get("type", "")) and not seen.has(str(row["type"])):
			seen[str(row["type"])] = true
			dispatch.options.append({"type": str(row["type"]), "vcpu": int(_number(row.get("vcpu"))), "mem_gb": _number(row.get("mem_gb")), "usd_h": _number(row.get("usd_h"))})
	if not seen.has(dispatch.instance_type):
		dispatch.options.append({"type": dispatch.instance_type, "vcpu": dispatch.vcpu, "mem_gb": dispatch.mem_gb, "usd_h": dispatch.usd_h})
	dispatch.options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["vcpu"] != b["vcpu"]:
			return a["vcpu"] < b["vcpu"]
		if a["mem_gb"] != b["mem_gb"]:
			return a["mem_gb"] < b["mem_gb"]
		return str(a["type"]).naturalnocasecmp_to(str(b["type"])) < 0)
	var takes: Variant = document.get("requests", false)
	dispatch.requests = takes is bool and takes
	var asked: Variant = document.get("requested")
	if asked is Dictionary and str(asked.get("type", "")) and str(asked["type"]) != dispatch.instance_type:
		dispatch.requested = str(asked["type"])
		dispatch.requested_from = str(asked.get("from", ""))
		dispatch.requested_at = _number(asked.get("at"))
	return dispatch


static func _number(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


func pending() -> bool:
	return known and not requested.is_empty()


## An option by its type ({} when it is none of them).
func option(type: String) -> Dictionary:
	for row in options:
		if row["type"] == type:
			return row
	return {}


## The largest vcpus, memory and price among the options (never 0): what the bars are shares of.
func most() -> Dictionary:
	var top := {"vcpu": 1.0, "mem_gb": 0.001, "usd_h": 0.0001}
	for row in options:
		for key in top:
			top[key] = maxf(top[key], float(row[key]))
	return top


## A type's price against the current one as a band, the feed's 1 to 5 of a worker's options
## (1 far cheaper, 3 about the same, 5 far dearer); 0 when either price is unknown.
func band(type: String) -> int:
	var its := float(option(type).get("usd_h", 0.0))
	if its <= 0.0 or usd_h <= 0.0:
		return 0
	var ratio := its / usd_h
	return 1 if ratio < 0.45 else 2 if ratio < 0.9 else 3 if ratio <= 1.15 else 4 if ratio < 2.2 else 5


## The machine as a lever of the instance-type panel (InstanceLever.parse's row): one host, busy
## with `busy` evaluations in flight (a server that moves to another machine restarts, so any
## work in flight is disturbed), applying only where the feed takes requests.
func lever(busy: int = -1) -> Dictionary:
	var allowed := []
	for row in options:
		allowed.append(row.duplicate())
	return {"id": LEVER_ID, "label": LEVER_LABEL, "kind": LEVER_ID, "current": instance_type, "hosts": 1, "busy": busy, "allowed": allowed,
		"error": error if options.is_empty() else "", "mechanism": MECHANISM, "apply": "enabled" if requests else "not enabled"}


## The levers document the panel observes: the one lever, or none with a word why.
func levers(busy: int = -1) -> Dictionary:
	if not known:
		return {"levers": [], "error": "the feed does not say what the server runs on"}
	return {"levers": [lever(busy)], "error": ""}


## What a request for `type` would mean, in the shape of a control server's what-if: the one
## host changes, the price change per hour, and how it would go about it.
func whatif(type: String, busy: int = -1) -> Dictionary:
	var row := option(type)
	if row.is_empty():
		return {"error": "not one of the listed types"}
	var priced := float(row["usd_h"]) > 0.0 and usd_h > 0.0
	return {"class": LEVER_ID, "from": instance_type, "to": type, "same": type == instance_type, "hosts": 1, "affected": 0 if type == instance_type else 1, "busy": busy,
		"disturbs": null if busy < 0 else busy > 0, "usd_h_delta": float(row["usd_h"]) - usd_h if priced else null, "mechanism": MECHANISM, "apply": "enabled" if requests else "not enabled"}


## The plan of a request, in the shape of a control server's lever plan: what happens, step by step.
func plan(type: String) -> Dictionary:
	return {"status": "done", "summary": "a request, not a resize", "changes": [], "pending": 0,
		"computed": ["%s → %s is written down by the feed" % [WorkerFacts.short_type(instance_type), WorkerFacts.short_type(type)],
			"it shows as pending until an operator moves the server or it is cancelled", "moving the server restarts it: evaluations in flight wait for it"]}


## How many vcpus one pip of the plate stands for: 1 up to PIPS vcpus, then the next power of two
## that fits them in PIPS pips.
static func pip_share(vcpus: int) -> int:
	var share := 1
	while vcpus > PIPS * share:
		share *= 2
	return share


## A price per hour as the plate says it: $0.53/h, $12.4/h, ? without one.
static func price_text(price: float) -> String:
	if price <= 0.0:
		return "?"
	return "$%.2f/h" % price if price < 10.0 else "$%.1f/h" % price


## Memory as the plate says it: 32G, 30.8G.
static func memory_text(gb: float) -> String:
	return "%dG" % int(roundf(gb)) if absf(gb - roundf(gb)) < 0.05 else "%.1fG" % gb


## The plate beside the sun in numbers: {type, short, tone and size_class (its chip's, MachineTypes), vcpu, pips, pip_share, mem_gb, mem_share
## (against the largest option, by the root: the options run from a few GiB to hundreds, and a
## plain share would leave a small type's bar empty), price, price_share, requested (short, "" for none), requested_type, delta (the price change of
## the request as text, "" without one), cheaper, age (seconds since the request, at `now`),
## requests, tip (lines)}; {} when the machine is unknown.
func plate(now: float = 0.0) -> Dictionary:
	if not known:
		return {}
	var top := most()
	var asked := option(requested)
	var share := pip_share(maxi(vcpu, int(asked.get("vcpu", 0))))
	var priced := not asked.is_empty() and float(asked["usd_h"]) > 0.0 and usd_h > 0.0
	var delta := float(asked.get("usd_h", 0.0)) - usd_h
	var tip := PackedStringArray(["the Gradient server runs on %s" % instance_type, "%d vcpu · %s GiB · %s%s" % [vcpu, String.num(mem_gb, 1).trim_suffix(".0"), price_text(usd_h), " " + basis if basis and usd_h > 0.0 else ""]])
	var where := PackedStringArray()
	for part in [node, "node group %s" % nodegroup if nodegroup else "", arch, capacity, zone]:
		if part:
			where.append(part)
	if not where.is_empty():
		tip.append(" · ".join(where))
	if pending():
		tip.append("%s requested%s: pending, nothing is resized from here" % [requested, " %s ago" % CardRows.age(now - requested_at) if requested_at > 0.0 and now > requested_at else ""])
	tip.append("t: pick another type" if requests else "t: the types it could run on (this feed takes no request)")
	return {"type": instance_type, "short": WorkerFacts.short_type(instance_type), "tone": MachineTypes.tone(instance_type), "size_class": MachineTypes.size_class(instance_type, vcpu), "vcpu": vcpu, "pips": ceili(float(vcpu) / share), "pip_share": share,
		"mem_gb": mem_gb, "mem_share": sqrt(clampf(mem_gb / float(top["mem_gb"]), 0.0, 1.0)), "price": price_text(usd_h), "price_share": clampf(usd_h / float(top["usd_h"]), 0.0, 1.0),
		"requested": WorkerFacts.short_type(requested), "requested_type": requested, "delta": InstanceLever.price_text(delta) if priced else "", "cheaper": priced and delta < 0.0,
		"requested_vcpu": int(asked.get("vcpu", 0)), "requested_mem_gb": float(asked.get("mem_gb", 0.0)), "requested_mem_share": sqrt(clampf(float(asked.get("mem_gb", 0.0)) / float(top["mem_gb"]), 0.0, 1.0)),
		"age": maxf(now - requested_at, 0.0) if requested_at > 0.0 else 0.0, "requests": requests, "tip": tip}

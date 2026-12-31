# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetHealth
extends RefCounted
## The fleet feed's staleness as the feed itself reports it (a bridge keeps its last good snapshot in
## service while its polls of the controller time out, and says so): a calm marker for the band and
## the header, the dim of the moons and the tiles while the last known state is all there is, and one
## feed line when the feed goes stale and one when it is live again, never a line per poll. The
## same when the console's own link to the feed is out (`observe_link`): what is shown is then
## the last answer, so it is dimmed as stale after OUT_GRACE seconds and comes back with the
## first answer.

## The moons' and tiles' alpha while the feed is stale.
const DIM := 0.45

## Seconds the feed may fail to answer before what it last said counts as stale.
const OUT_GRACE := 12.0

var stale := false
var since := 0.0
## Whether the console's link to the feed is out (it has failed to answer for OUT_GRACE seconds).
var out := false
var out_since := 0.0


## The feed lines the snapshot earns ({text, tone}): one on going stale, one on coming back.
func observe(fleet: Fleet, now: float) -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	if fleet.stale and not stale:
		stale = true
		since = now
		var snapshot := fleet.stale_since.get_slice("T", 1) if fleet.stale_since.contains("T") else fleet.stale_since
		news.append({"text": "fleet feed stale: %s%s" % [reason(fleet), " (snapshot from %s)" % snapshot if snapshot else ""], "tone": "warn"})
	elif not fleet.stale and stale:
		stale = false
		news.append({"text": "fleet feed live again after %d s" % int(now - since), "tone": "good"})
	return news


## Why the feed is stale, in the feed's own words.
static func reason(fleet: Fleet) -> String:
	return fleet.last_error if fleet.last_error else "no fresh poll for %d s" % int(fleet.stale_s)


## The calm marker: "fleet stale Ns" ("feed down Ns" when it is the console's link to the feed
## that is out), "" while the feed is live.
static func marker(fleet: Fleet) -> String:
	if fleet.unreachable_s > 0.0:
		return "feed down %ds" % int(fleet.unreachable_s)
	return "fleet stale %ds" % int(fleet.stale_s) if fleet.stale else ""


## Whether what the fleet shows is old: the feed says so, or the console cannot reach the feed.
static func old(fleet: Fleet) -> bool:
	return fleet != null and (fleet.stale or fleet.unreachable_s > 0.0)


## The feed lines the link to the feed earns ({text, tone}), `failing` the seconds it has failed
## to answer (0 while it answers): one when it has been out for OUT_GRACE seconds, with `why`,
## and one when it answers again.
func observe_link(failing: float, why: String, now: float) -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	if failing >= OUT_GRACE and not out:
		out = true
		out_since = now - failing
		news.append({"text": "fleet feed unreachable%s" % (": " + why if why else ""), "tone": "warn"})
	elif failing <= 0.0 and out:
		out = false
		news.append({"text": "fleet feed back after %d s" % int(now - out_since), "tone": "good"})
	return news


func dim() -> float:
	return DIM if stale or out else 1.0

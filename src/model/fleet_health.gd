# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FleetHealth
extends RefCounted
## The fleet feed's staleness as the feed itself reports it (a bridge keeps its last good snapshot in
## service while its polls of the controller time out, and says so): a calm marker for the band and
## the header, the dim of the moons and the tiles while the last known state is all there is, and one
## feed line when the feed goes stale and one when it is live again, never a line per poll.

## The moons' and tiles' alpha while the feed is stale.
const DIM := 0.45

var stale := false
var since := 0.0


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


## The calm marker: "fleet stale Ns", "" while the feed is live.
static func marker(fleet: Fleet) -> String:
	return "fleet stale %ds" % int(fleet.stale_s) if fleet.stale else ""


func dim() -> float:
	return DIM if stale else 1.0

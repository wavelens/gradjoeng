# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name FeedGate
extends RefCounted
## Whether a connection has a fleet feed (see README, Fleet feed), and so whether its fleet
## layers show: the hosts as moons with their activity rings, the fleet band, the activity links,
## the merge-queue gates and the exec hosts. A feed given by `--fleet-url` is wanted: its layers
## show at once, waiting for its first answer. One derived from `--url` (`<url>/fleet`) is a
## probe: nothing shows until it answers as a feed, and a definitive "not a feed" answer (a
## plain Gradient server) settles the connection as one without a feed, so nothing in the scene,
## the hint strip or the panels refers to a fleet. The state is one word on the connection's card.
## Pure.

const NONE := "none"
const PROBING := "probing"
const WAITING := "waiting"
const LIVE := "live"

## A feed URL exists (given or derived from the server's).
var configured := false
## The URL was given by flag.
var given := false
## The feed answered as a feed at least once.
var answered := false
## A probe answered definitively: not a feed.
var absent := false


func state() -> String:
	if not configured or absent and not answered:
		return NONE
	if answered:
		return LIVE
	if given:
		return WAITING
	return PROBING


## Whether the fleet layers show: a feed that answered, or one wanted by flag.
func shown() -> bool:
	return state() in [WAITING, LIVE]


func observe_answer() -> void:
	answered = true


## A probe's definitive no; a feed given by flag is never given up on.
func observe_absent() -> void:
	if not given:
		absent = true


## The card's word for a state, the feed's own staleness marker on a live one.
static func text_of(p_state: String, fleet: Fleet = null) -> String:
	if p_state in [LIVE, WAITING] and FleetHealth.old(fleet):
		return FleetHealth.marker(fleet)
	return p_state

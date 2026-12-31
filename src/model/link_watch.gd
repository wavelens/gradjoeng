# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name LinkWatch
extends RefCounted
## One connection's links seen together (its API polls, its event stream, its fleet feed, its
## control server, its operator events): each fails, waits out a growing pause and tries again
## by itself, and none of them knows of the others. When one of them answers again after
## failing, or answers for the first time, the link is back: the others that are still out are
## due a try now instead of at the end of their pause, so a connection that comes back joins
## the running console at once and whole. A link that answers changes nothing for links that
## never failed, and links that keep failing are only tried as their own pauses say; a link
## that flaps (in, out, in) has the others tried once in REST seconds at most. Pure.

## Seconds between two rounds of early tries at least.
const REST := 3.0

## Whether each link was out when last observed, by name.
var _out := {}
var _tried_at := -INF


## Takes how each link stands at `now` ({name: whether it is out}) and returns the names of the
## links to try now: those still out, when one that was out (or was not seen before) answers.
func observe(out: Dictionary, now: float) -> PackedStringArray:
	var back := false
	for link in out:
		if not out[link] and _out.get(link, true):
			back = true
	_out = out.duplicate()
	var due := PackedStringArray()
	if back and now - _tried_at >= REST:
		for link in out:
			if out[link]:
				due.append(link)
		if not due.is_empty():
			_tried_at = now
	return due


## Whether any link observed is out.
func any_out() -> bool:
	return true in _out.values()

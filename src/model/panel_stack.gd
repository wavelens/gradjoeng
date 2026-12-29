# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name PanelStack
extends RefCounted
## Which panels are open, in the order they opened, so one key (Esc) closes the topmost: the one
## opened last. A panel that closes another way is taken off the stack by its owner; `top` also
## skips any the caller no longer shows.

var _open: Array[String] = []


## A panel opened (again: it moves to the top).
func opened(name: String) -> void:
	_open.erase(name)
	_open.append(name)


func closed(name: String) -> void:
	_open.erase(name)


func is_open(name: String) -> bool:
	return name in _open


## The panel to close next: the one opened last among those `showing` says are still visible
## (every one when `showing` is empty); "" with none open.
func top(showing: Callable = Callable()) -> String:
	for index in range(_open.size() - 1, -1, -1):
		var name := _open[index]
		if not showing.is_valid() or showing.call(name):
			return name
	return ""


func is_empty() -> bool:
	return _open.is_empty()

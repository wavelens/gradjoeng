# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_the_panel_opened_last_is_the_one_esc_closes() -> void:
	var stack := PanelStack.new()
	equal(stack.top(), "", "nothing open: nothing to close")
	check(stack.is_empty())
	stack.opened("controls")
	stack.opened("list")
	equal(stack.top(), "list")
	stack.opened("controls")
	equal(stack.top(), "controls", "reopened: it moves to the top")
	stack.closed("controls")
	equal(stack.top(), "list")
	check(stack.is_open("list") and not stack.is_open("controls"))
	stack.closed("list")
	equal(stack.top(), "")


func test_a_panel_hidden_another_way_is_skipped() -> void:
	var stack := PanelStack.new()
	stack.opened("fleet")
	stack.opened("list")
	equal(stack.top(func(name: String) -> bool: return name != "list"), "fleet")
	equal(stack.top(func(_name: String) -> bool: return false), "")


## Esc never quits: main's Esc branch holds no quit call; only `q` and a fatal start do.
func test_main_never_quits_on_esc() -> void:
	var source := FileAccess.get_file_as_string("res://src/main.gd")
	check(source.find("func _escape(") >= 0, "Esc has one handler")
	var esc := source.find("KEY_ESCAPE:")
	check(esc >= 0)
	var next_key := source.find("KEY_", esc + 1)
	equal(source.substr(esc, next_key - esc).find("quit"), -1, "the Esc branch has no quit")
	var escape_body := source.substr(source.find("func _escape("))
	escape_body = escape_body.substr(0, escape_body.find("\nfunc ", 1))
	equal(escape_body.find("quit"), -1, "the handler has no quit")
	equal(source.count("get_tree().quit()"), 1, "only q quits")

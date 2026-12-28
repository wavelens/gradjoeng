# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


func test_freed_without_start_leaves_no_orphan_nodes() -> void:
	var orphans := Node.get_orphan_node_ids()
	load("res://src/main.gd").new().free()
	equal(Node.get_orphan_node_ids(), orphans)

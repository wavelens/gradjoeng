# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name EvaluationNaming
extends RefCounted
## What an evaluation is called in the view, the list, the tree and the cards: what it builds,
## never only its task's name (every evaluation of a `build-request` task is "Build Requests" by
## task, and that says nothing). The name is the attributes it was asked for (the API page's
## wildcard, else its entry points), shortened: the flake family and the system are dropped
## (`packages.x86_64-linux.hello` is `hello`, `apps.x86_64-linux.ci-*` is `ci-*`), a whole family
## keeps its name (`packages.x86_64-linux.*` is `packages.*`), the first SHOWN joined with ` · `
## and the rest counted (`+3`). An evaluation whose request names nothing is `<task kind>
## source (`shop @ 9f1c2d3`), else `<task kind> <short id>`. A task of its own stays as a small tag
## (its display name when it is short, else its name as words), the catch-all `build-request` task
## never; the source as `<repository> @ <commit>`. Pure.

const FAMILIES := ["packages", "apps", "checks", "devShells", "legacyPackages", "nixosConfigurations", "darwinConfigurations", "hydraJobs", "formatter"]
const SHOWN := 2
## The tasks every ad-hoc request shares (by name).
const CATCH_ALL := ["build-request", "build-requests"]
const TAG_LENGTH := 18
const COMMIT_SHORT := 7


## Whether a flake attribute path's segment names a system (`x86_64-linux`, `aarch64-darwin`).
static func is_system(part: String) -> bool:
	for os in ["-linux", "-darwin", "-freebsd", "-windows", "-netbsd", "-openbsd"]:
		if part.ends_with(os):
			return true
	return false


## A flake attribute without its family and system: `packages.x86_64-linux.hello` -> `hello`,
## `apps.x86_64-linux.ci-*` -> `ci-*`, a whole family `packages.x86_64-linux.*` -> `packages.*`;
## anything else as it is.
static func short_attr(attr: String) -> String:
	var parts := attr.strip_edges().split(".")
	if parts.size() >= 3 and FAMILIES.has(parts[0]) and is_system(parts[1]):
		var rest := ".".join(parts.slice(2))
		return "%s.*" % parts[0] if rest == "*" else rest
	return attr.strip_edges()


## The attributes a request names, shortened and distinct, in order: the wildcard's patterns
## (comma-separated; a `!` exclusion is dropped), else the entry points' attributes.
static func attrs_of(wildcard: String, entry_points: PackedStringArray) -> PackedStringArray:
	var attrs := PackedStringArray()
	for pattern in wildcard.split(",", false):
		var trimmed := pattern.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("!"):
			continue
		var short := short_attr(trimmed)
		if not attrs.has(short):
			attrs.append(short)
	if attrs.is_empty():
		for point in entry_points:
			var short := short_attr(point)
			if short and not attrs.has(short):
				attrs.append(short)
	return attrs


## The name: the first SHOWN attributes joined with ` · ` and ` +N` for the rest; without any,
## the source it was built from (`shop @ 9f1c2d3`), else the task's kind and the id's first eight
## characters (`shop pr 4242 4f1e2d3c`; a catch-all task's kind says nothing, so `request
## 4f1e2d3c`), never the bare task name.
static func label_of(attrs: PackedStringArray, task_name: String, id: String, source: String = "") -> String:
	if attrs.is_empty():
		if source:
			return source
		var kind := "request" if is_catch_all(task_name) else words_of(task_name)
		return "%s %s" % [kind if kind else "evaluation", id.left(8)]
	var shown := PackedStringArray()
	for index in mini(attrs.size(), SHOWN):
		shown.append(attrs[index])
	var text := " · ".join(shown)
	if attrs.size() > SHOWN:
		text += " +%d" % (attrs.size() - SHOWN)
	return text


## Whether a task is the catch-all every ad-hoc request lands in (`build-request`): its name is
## the same on every submission, so it is never shown as a name or a tag.
static func is_catch_all(task_name: String) -> bool:
	return CATCH_ALL.has(task_name.to_lower().replace("_", "-").replace(" ", "-"))


## A task's name as words: `build-request` -> `build request`, `shop-pr-4242` -> `shop pr 4242`.
static func words_of(task_name: String) -> String:
	return " ".join(task_name.replace("-", " ").replace("_", " ").split(" ", false))


## The small kind tag beside the name: the task's display name when it is short (at most
## TAG_LENGTH characters), else the task's name as words; "" without a task.
static func tag_of(task_name: String, task_display: String) -> String:
	if is_catch_all(task_name) or is_catch_all(task_display):
		return ""
	if task_display and task_display.length() <= TAG_LENGTH:
		return task_display
	if task_name:
		return words_of(task_name)
	return task_display.left(TAG_LENGTH)


## The source: the repository's label and the commit's first COMMIT_SHORT characters joined
## with ` @ `; a store path (`/nix/store/...`) names no repository, and either part alone stands
## by itself ("" without both).
static func source_of(repository: String, commit: String) -> String:
	var repo := "" if repository.begins_with("/nix/store/") else Bodies.repository_label(repository)
	var short := commit.left(COMMIT_SHORT)
	if repo and short:
		return "%s @ %s" % [repo, short]
	return repo if repo else short

# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends SceneTree
## Frames of the real console, for review: runs it with the arguments after `--` and plays the
## steps of the environment's STEPS, a comma list of `when:action[:argument]`. `when` is seconds
## (of the demo's clock with `--demo`, else since the start), or `+N` for N frames after the
## step before. The PNGs go to SHOT_DIR (the working directory without it).
##
##   shot:NAME     save NAME.png
##   key:K         press a key: a letter, or esc, tab, enter, up, down, left, right, space,
##                 bang (!), hash (#), dollar ($)
##   settings:TAB  open the settings panel on clusters, look, console or source
##   grid[:off]    open (or close) the planner console's grid of every page
##   pick:KIND/NAME  follow a body: sun, worker/NAME, moon/NAME, evaluation/NAME (a prefix)
##   zoom:N        the camera's distance
##   quit
##   mouse:X/Y     put the pointer there (away from a body, so nothing is hovered)
##
## WARM=N runs the first N seconds of the demo ahead, six steps a frame, so a frame of a busy
## scene does not take N seconds of rendering to reach.
##
## Run it with `godot --path . --script docs/shot.gd -- --demo ...` (see the README). On a slow
## renderer (software, a frame in most of a second) the engine holds each frame's delta down, so
## the scene and the view run in step, slowly; the console's wall clock is made to follow them
## here (ApiSource.frozen_at), so that a feed's age and the header's clock are those of a
## machine that keeps up.

const KEYS := {"esc": [KEY_ESCAPE, 0], "tab": [KEY_TAB, 0], "enter": [KEY_ENTER, 0], "up": [KEY_UP, 0], "down": [KEY_DOWN, 0], "left": [KEY_LEFT, 0],
	"right": [KEY_RIGHT, 0], "space": [KEY_SPACE, 32], "bang": [KEY_1, 33], "hash": [KEY_3, 35], "dollar": [KEY_4, 36]}

var main: Node
var out := OS.get_environment("SHOT_DIR")
var steps := []
var next := 0
var hold := 0
var armed := false
## Steps of the demo run ahead in one frame while it warms up.
const AHEAD := 6
var _ahead := 0
var warm := OS.get_environment("WARM").to_float()
var _epoch := Time.get_unix_time_from_system()
var _elapsed := 0.0


func _initialize() -> void:
	for part in OS.get_environment("STEPS").split(",", false):
		steps.append([part.get_slice(":", 0), part.get_slice(":", 1), part.get_slice(":", 2)])
	if out.is_empty():
		out = "."
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(delta: float) -> bool:
	_elapsed += delta
	var clock := _elapsed
	var demo: Variant = main.system.get("demo") if main.get("system") != null else null
	if demo != null:
		while demo.feed.clock < warm and _ahead < AHEAD:
			_ahead += 1
			_elapsed += 0.1
			demo.step(0.1)
			main._process(0.1)
		_ahead = 0
		clock = demo.feed.clock
	if not main.paused:
		ApiSource.frozen_at = _epoch + _elapsed
	if hold > 0:
		hold -= 1
		return false
	while next < steps.size():
		var when: String = steps[next][0]
		if when.begins_with("+"):
			if not armed:
				armed = true
				hold = int(when)
				break
		elif clock < when.to_float():
			break
		armed = false
		_do(steps[next][1], steps[next][2])
		next += 1
	return false


func _do(action: String, argument: String) -> void:
	match action:
		"shot":
			root.get_texture().get_image().save_png(out.path_join(argument + ".png"))
			print("shot %s" % argument)
		"key":
			var code: Array = KEYS.get(argument, [OS.find_keycode_from_string(argument.to_upper()), argument.unicode_at(0)])
			for pressed in [true, false]:
				var event := InputEventKey.new()
				event.keycode = code[0]
				event.physical_keycode = code[0]
				event.unicode = code[1]
				event.pressed = pressed
				Input.parse_input_event(event)
		"settings":
			main.settings.panel.open(argument)
		"grid":
			main.solver_grid.open = argument != "off"
		"pick":
			_pick(argument.get_slice("/", 0), argument.get_slice("/", 1))
		"zoom":
			main.rig.zoom_to(float(argument))
		"mouse":
			var at := Vector2(argument.get_slice("/", 0).to_float(), argument.get_slice("/", 1).to_float())
			var move := InputEventMouseMotion.new()
			move.position = at
			move.global_position = at
			Input.parse_input_event(move)
			Input.warp_mouse(at)
		"quit":
			quit(0)


func _pick(kind: String, name: String) -> void:
	var world: World = main.world
	match kind:
		"sun":
			main._click_body("sun", "")
		"moon":
			main._click_body("moon", name)
		"worker":
			for worker in world.workers.values():
				if world.worker_label(worker) == name:
					main._click_body("worker", worker.id)
		"evaluation":
			for evaluation in world.evaluations.values():
				if not evaluation.finished and evaluation.label.begins_with(name):
					main._click_body("evaluation", evaluation.id)
					return

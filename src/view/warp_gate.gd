# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WarpGate
extends Node3D
## A merge queue as a warp gate facing the sun in the band beside the caches' satellites and the
## substituters' stacks (the list's glyph is the gate's ring between its pylons). Two tapered
## pylons with lit caps and lamps hold the hub ring between them on rods (a strut and a brace a
## side); a ring of arc segments turns one way outside the hub and a smaller one the other way
## inside it, RUNNING lights chase around the rim, EMITTERS at the diagonals flicker with spokes
## reaching in, and the portal membrane fills the hub (a shader: at rest an indigo portal in
## repose, IDLE_TINT and IDLE_CORE, a well with depth, a halo, a rim, a slow breath and motes
## drifting in; at work the gate's colour of the moment with a swirl, ripples, a rim and a core,
## see warp_portal.gdshader; the gate eases between the two over REST_EASE seconds, and a warp's
## pulse or a drop-out's sputter wakes it at once). The gate's origin is the hub's centre (RING_AT, 0): the body's position, so its glow,
## its pick, the camera's lock and its tree row all meet on the portal's disc; the pylons' feet
## hang RING_LIFT under it. The view hangs the queue's depth over the right pylon's cap
## (DEPTH_AT, beside the ships' lane, which runs up the screen behind the hub from the
## console's resting tilt) and the project's name under the gate (NAME_AT). Nothing on the gate is a box: every part is a cylinder, a sphere, a torus, an
## arc or the portal's disc, so no part reads as a stray rectangle from any angle. A light at the
## portal and a lamp on each pylon cap light the ships waiting behind the gate and the gate itself.
##
## The gate has a mode (see activity_of and mode_color): idle (nothing queued: a slow turn, a dim
## shimmer, the queue's colour), queued (the chase runs, the lights come up), merging (the head is
## merging: everything fast and bright), paused (AUTOVON paused: amber, a slow blink), override
## (a flash override running: red, the emitters strobe and the lamps alternate) and direct (a
## direct merge armed: the accent colour, the hub charging). A warp (`pulse`, 1 fading to 0)
## bursts: a shock ring expands from the hub, the portal flares, every light flares; a drop-out
## (`sputter`) makes the emitters and portal flicker and the running lights blink red. The whole
## gate lights as the queue changes (`flash`). An empty queue is no less a body: the gate carries
## the queue's own colour at a steady light; with entries queued it carries the head's state
## colour. Far from the eye the lights switch off (LOD_LIGHTS: their glow is lost in a few pixels)
## and, farther than the camera ever goes, the small moving parts (LOD_DETAIL), so the gate
## animates at every zoom it is drawn at and the tree view runs it still; a warp's burst grows with
## the eye distance (burst_growth) so it reads when the gate is a few pixels.

## The head entries the gate reads (their state colours, the head's lighting the gate).
const SLOTS := 5
const RAIL := Color("8a8f98")
const EMPTY := Color("2a2f45")
const SIZE := 3.0
## The pylons (PYLON_X either side, tapered, PYLON_HEIGHT tall from their feet), their caps, the
## rods from each pylon to the hub's rim (STRUT_LIFT over and under the hub's centre), the hub
## ring between them (its radius and tube, its centre RING_LIFT over the feet), the arc segment
## rings turning around it (each arc a share of its slice, an elliptical section THICK radially
## by DEEP along the axis), the running lights on its rim and the emitters at its diagonals with
## their spokes.
const PYLON_X := 1.42
## The gate's half-width in its own units (the pylons' reach): the tree scales the gate so this
## spans the row's glyph radius, one glyph among the others.
const EXTENT := PYLON_X
const PYLON_HEIGHT := 2.4
const PYLON_TOP := 0.06
const PYLON_BOTTOM := 0.11
const CAP_RADIUS := 0.09
const STRUT_RADIUS := 0.025
const STRUT_LIFT := 0.45
const RING_RADIUS := 1.0
const RING_TUBE := 0.05
const RING_LIFT := 1.15
const SEGMENTS := 8
const SEGMENT_SPAN := 0.6
const SEGMENT_THICK := 0.05
const SEGMENT_DEEP := 0.07
const SEGMENT_RADIUS := 1.14
const COUNTER_SEGMENTS := 6
const COUNTER_SPAN := 0.55
const COUNTER_THICK := 0.035
const COUNTER_DEEP := 0.05
const COUNTER_RADIUS := 0.86
const ARC_STEPS := 10
const ARC_SIDES := 8
const RUNNING := 12
const RUNNING_RADIUS := 0.04
const EMITTERS := 4
const EMITTER_RADIUS := 1.26
const EMITTER := Vector2(0.08, 0.2)
const SPOKE_FROM := 0.92
const SPOKE_TO := 0.3
const SPOKE_RADIUS := 0.012
const NAME_DROP := 0.5
## World units the queue's depth hangs over the pylons' tops (the view's label, not scaled).
const DEPTH_LIFT := 0.6
## Where the hub hangs (the origin), where the pylons' feet are, where they end, where the
## name hangs and where the depth hangs, in the gate's own units (the view hangs the depth on
## DEPTH_AT lifted by DEPTH_LIFT and the name on NAME_AT; the ships' line starts at the origin,
## see QueueBodies.ring_of).
const RING_AT := 0.0
const FOOT_AT := RING_AT - RING_LIFT
const TOP := FOOT_AT + PYLON_HEIGHT
const NAME_AT := FOOT_AT - NAME_DROP
const DEPTH_AT := Vector3(PYLON_X, TOP, 0.0)
## The lights a gate carries (the portal's and the two lamps) and the eye distance (world units)
## beyond which they switch off; the distance beyond which the small moving parts switch off too
## (the camera's farthest zoom puts a gate about 480 from the eye, so they stay at every zoom the
## console reaches, and only the tree view, at INF, runs without them); the eye distance from
## which a warp's burst grows with the distance, at most BURST_GROWTH times.
const MAX_LIGHTS := 3
const LOD_LIGHTS := 200.0
const LOD_DETAIL := 600.0
const BURST_NEAR := 110.0
const BURST_GROWTH := 5.0
## The segment rings' turn (radians a second) and the running lights' chase (radians a second) at
## no activity and at full; the shock ring's reach (in hub radii) at the end of a burst.
const SPIN_IDLE := 0.25
const SPIN_FULL := 1.4
const CHASE_IDLE := 1.2
const CHASE_FULL := 5.0
const BURST_REACH := 2.2
## The frame's light (pylons and rods): steady for an empty queue, a rest for a filled one whose
## hub carries the light; the flash adds to both; a warp's pulse lifts the hub's light and swells
## it.
const PRESENCE_EMPTY := 1.1
const PRESENCE_FILLED := 0.3
const PRESENCE_FLASH := 0.8
const PULSE_LIGHT := 2.5
const PULSE_SWELL := 0.35
## The modes and their colours: paused amber, override red, direct the accent; else the queue's.
const MODES := ["idle", "queued", "merging", "paused", "override", "direct"]
const WARN := Color("ffd27f")
const ALERT := Color("ff465a")
const ACCENT := Color("7fe7ff")
## The portal at rest: the indigo of its well and rim, and the lighter violet-blue of its halo,
## its motes and its rim's edge (the shader's idle_tint and idle_core); seconds the portal takes
## to settle into its rest look when the queue empties, and to wake when something is queued.
const IDLE_TINT := Color("4a2fd0")
const IDLE_CORE := Color("a090ff")
const REST_EASE := 0.6
const PORTAL_SHADER := preload("res://src/shaders/warp_portal.gdshader")

var _gate: StandardMaterial3D
var _ring: StandardMaterial3D
var _segments: StandardMaterial3D
var _counter: StandardMaterial3D
var _spokes: StandardMaterial3D
var _burst: StandardMaterial3D
var _cap_l: StandardMaterial3D
var _cap_r: StandardMaterial3D
var _running: Array[StandardMaterial3D] = []
var _emitters: Array[StandardMaterial3D] = []
var _portal: ShaderMaterial
var _hub: MeshInstance3D
var _segments_node: Node3D
var _counter_node: Node3D
var _burst_node: MeshInstance3D
var _portal_light: OmniLight3D
var _lamp_l: SpotLight3D
var _lamp_r: SpotLight3D
## The lights, and the parts that switch off far from the eye.
var _lights: Array[Light3D] = []
var _detail: Array[Node3D] = []
## How far the portal is into its rest look (eased, see rest_of) and the clock it was last placed
## at; the scene's tonemap exposure the portal undoes and whether it is drawn flat (set_flat).
var _rest := -1.0
var _placed_at := -INF
var exposure := 1.0
var flat := false


func _init() -> void:
	_gate = _metal(RAIL, 0.8, 0.5)
	_gate.emission_enabled = true
	var reach := sqrt(RING_RADIUS * RING_RADIUS - STRUT_LIFT * STRUT_LIFT)
	for side in [-1.0, 1.0]:
		var tag := "L" if side < 0.0 else "R"
		var pylon := CylinderMesh.new()
		pylon.top_radius = PYLON_TOP
		pylon.bottom_radius = PYLON_BOTTOM
		pylon.height = PYLON_HEIGHT
		pylon.radial_segments = 10
		_part("Pylon" + tag, pylon, _gate, Vector3(side * PYLON_X, FOOT_AT + PYLON_HEIGHT / 2.0, 0))
		for lift in [STRUT_LIFT, -STRUT_LIFT]:
			var rod := CylinderMesh.new()
			rod.top_radius = STRUT_RADIUS
			rod.bottom_radius = STRUT_RADIUS
			rod.height = PYLON_X - reach
			rod.radial_segments = 8
			var rod_node := _part(("Strut" if lift > 0.0 else "Brace") + tag, rod, _gate, Vector3(side * (PYLON_X + reach) / 2.0, RING_AT + lift, 0))
			rod_node.rotation.z = PI / 2.0
		var cap := SphereMesh.new()
		cap.radius = CAP_RADIUS
		cap.height = CAP_RADIUS * 2.0
		var cap_material := _metal(RAIL, 0.3, 0.4)
		cap_material.emission_enabled = true
		if side < 0.0:
			_cap_l = cap_material
		else:
			_cap_r = cap_material
		_part("Cap" + tag, cap, cap_material, Vector3(side * PYLON_X, TOP + CAP_RADIUS * 0.6, 0))
		var lamp := SpotLight3D.new()
		lamp.name = "Lamp" + tag
		lamp.position = Vector3(side * PYLON_X, TOP, 0.15)
		lamp.spot_range = 4.5
		lamp.spot_angle = 40.0
		lamp.light_energy = 0.0
		lamp.look_at_from_position(lamp.position, Vector3(0, RING_AT, 0.3), Vector3.UP)
		add_child(lamp)
		_lights.append(lamp)
		if side < 0.0:
			_lamp_l = lamp
		else:
			_lamp_r = lamp
	var hub := TorusMesh.new()
	hub.inner_radius = RING_RADIUS - RING_TUBE
	hub.outer_radius = RING_RADIUS + RING_TUBE
	_ring = _metal(RAIL, 0.9, 0.35)
	_ring.emission_enabled = true
	_hub = _part("Hub", hub, _ring, Vector3(0, RING_AT, 0))
	_hub.rotation.x = PI / 2.0
	_segments = _metal(RAIL, 0.85, 0.4)
	_segments.emission_enabled = true
	_segments_node = _ring_of("Segments", SEGMENTS, arc_mesh(SEGMENT_RADIUS, TAU / SEGMENTS * SEGMENT_SPAN, SEGMENT_THICK, SEGMENT_DEEP), _segments, 0.1)
	_counter = _metal(RAIL.darkened(0.2), 0.85, 0.4)
	_counter.emission_enabled = true
	_counter_node = _ring_of("Counter", COUNTER_SEGMENTS, arc_mesh(COUNTER_RADIUS, TAU / COUNTER_SEGMENTS * COUNTER_SPAN, COUNTER_THICK, COUNTER_DEEP), _counter, -0.1)
	var running := Node3D.new()
	running.name = "Running"
	running.position = Vector3(0, RING_AT, 0)
	add_child(running)
	_detail.append(running)
	for index in RUNNING:
		var angle := float(index) / RUNNING * TAU
		var bulb := SphereMesh.new()
		bulb.radius = RUNNING_RADIUS
		bulb.height = RUNNING_RADIUS * 2.0
		bulb.radial_segments = 8
		bulb.rings = 4
		var material := _metal(RAIL, 0.2, 0.5)
		material.emission_enabled = true
		_running.append(material)
		var node := MeshInstance3D.new()
		node.name = "Bulb%d" % index
		node.mesh = bulb
		node.material_override = material
		node.position = Vector3(cos(angle), sin(angle), 0) * (RING_RADIUS + RING_TUBE + RUNNING_RADIUS)
		running.add_child(node)
	_spokes = _metal(RAIL, 0.1, 0.6)
	_spokes.emission_enabled = true
	_spokes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for index in EMITTERS:
		var angle := PI / 4.0 + float(index) / EMITTERS * TAU
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = EMITTER.x
		cone.height = EMITTER.y
		cone.radial_segments = 8
		var material := _metal(RAIL, 0.5, 0.4)
		material.emission_enabled = true
		_emitters.append(material)
		var node := _part("Emitter%d" % index, cone, material, Vector3(cos(angle), sin(angle), 0) * EMITTER_RADIUS + Vector3(0, RING_AT, 0))
		node.rotation.z = angle + PI / 2.0
		_detail.append(node)
		var spoke := CylinderMesh.new()
		spoke.top_radius = SPOKE_RADIUS
		spoke.bottom_radius = SPOKE_RADIUS
		spoke.height = SPOKE_FROM - SPOKE_TO
		spoke.radial_segments = 6
		var spoke_node := _part("Spoke%d" % index, spoke, _spokes, Vector3(cos(angle), sin(angle), 0) * (SPOKE_FROM + SPOKE_TO) / 2.0 + Vector3(0, RING_AT, 0))
		spoke_node.rotation.z = angle + PI / 2.0
		_detail.append(spoke_node)
	var portal := QuadMesh.new()
	portal.size = Vector2.ONE * 2.0 * (RING_RADIUS - RING_TUBE)
	_portal = ShaderMaterial.new()
	_portal.shader = PORTAL_SHADER
	_portal.set_shader_parameter("idle_tint", IDLE_TINT)
	_portal.set_shader_parameter("idle_core", IDLE_CORE)
	_part("Portal", portal, _portal, Vector3(0, RING_AT, 0))
	var burst := TorusMesh.new()
	burst.inner_radius = RING_RADIUS - 0.03
	burst.outer_radius = RING_RADIUS + 0.03
	_burst = _metal(RAIL, 0.0, 0.5)
	_burst.emission_enabled = true
	_burst.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_burst_node = _part("Burst", burst, _burst, Vector3(0, RING_AT, 0.02))
	_burst_node.rotation.x = PI / 2.0
	_burst_node.visible = false
	_portal_light = OmniLight3D.new()
	_portal_light.name = "PortalLight"
	_portal_light.position = Vector3(0, RING_AT, 0.35)
	_portal_light.omni_range = 5.0
	_portal_light.light_energy = 0.0
	add_child(_portal_light)
	_lights.append(_portal_light)


## A ring of `count` arcs (one `mesh`, turned to each one's angle) around the hub, `depth` in
## front of (or behind) it; the node turns as a whole.
func _ring_of(ring_name: String, count: int, mesh: ArrayMesh, material: StandardMaterial3D, depth: float) -> Node3D:
	var node := Node3D.new()
	node.name = ring_name
	node.position = Vector3(0, RING_AT, depth)
	add_child(node)
	_detail.append(node)
	for index in count:
		var part := MeshInstance3D.new()
		part.name = "%s%d" % [ring_name, index]
		part.mesh = mesh
		part.material_override = material
		part.rotation.z = float(index) / count * TAU
		node.add_child(part)
	return node


## A tube along an arc of the circle of `radius` in the XY plane, `span` radians centred on +X,
## with an elliptical section `thick` radially by `deep` along Z (half sizes): ARC_STEPS along
## the arc and ARC_SIDES around it, its normals pointing out of the tube and its faces wound to
## show from outside (Godot's front faces wind clockwise as seen).
static func arc_mesh(radius: float, span: float, thick: float, deep: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for step in ARC_STEPS + 1:
		var a := -span / 2.0 + span * float(step) / ARC_STEPS
		var radial := Vector3(cos(a), sin(a), 0.0)
		var centre := radial * radius
		for side in ARC_SIDES + 1:
			var t := TAU * float(side) / ARC_SIDES
			vertices.append(centre + radial * (thick * cos(t)) + Vector3(0.0, 0.0, deep * sin(t)))
			normals.append((radial * (cos(t) / thick) + Vector3(0.0, 0.0, sin(t) / deep)).normalized())
	var stride := ARC_SIDES + 1
	for step in ARC_STEPS:
		for side in ARC_SIDES:
			var a := step * stride + side
			var b := a + 1
			var c := a + stride
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var face := (vertices[indices[1]] - vertices[indices[0]]).cross(vertices[indices[2]] - vertices[indices[0]])
	if face.dot(normals[indices[0]]) > 0.0:
		indices.reverse()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## How bright the frame glows: an empty queue's steady light, a filled queue's rest (its hub
## carries the light), plus the flash.
static func presence(filled: int, flash: float) -> float:
	return (PRESENCE_EMPTY if filled == 0 else PRESENCE_FILLED) + PRESENCE_FLASH * flash


## How hard the gate works, 0 to 1: idle at rest, queued half, merging full; paused barely,
## override full, direct charging.
static func activity_of(mode: String, queued: int) -> float:
	match mode:
		"merging", "override":
			return 1.0
		"queued":
			return 0.55
		"direct":
			return 0.8
		"paused":
			return 0.08
	return 0.15 if queued == 0 else 0.55


## The colour the gate's lights take in a mode: paused amber, override red, direct the accent,
## else `color`, the queue's own (the head's state colour when something is queued).
static func mode_color(mode: String, color: Color) -> Color:
	match mode:
		"paused":
			return WARN
		"override":
			return ALERT
		"direct":
			return ACCENT
	return color


## The lights' blink in a mode: a slow square wave while paused, a fast one in an override, else
## steady (1).
static func blink_of(mode: String, time: float) -> float:
	match mode:
		"paused":
			return 0.35 + 0.65 * floorf(fmod(time, 1.6) / 0.8)
		"override":
			return 0.4 + 0.6 * floorf(fmod(time, 0.3) / 0.15)
	return 1.0


## How far at rest the portal is in a mode: wholly in idle (nothing queued, the console's AUTOVON
## state at rest), not at all in any other, and woken by a warp's pulse or a drop-out's sputter
## while they last.
static func rest_of(mode: String, pulse: float, sputter: float) -> float:
	return (1.0 if mode == "idle" else 0.0) * (1.0 - clampf(pulse, 0.0, 1.0)) * (1.0 - clampf(sputter, 0.0, 1.0))


## The view the portal is drawn in: the show (its tonemap exposure `show_exposure`, which the
## portal undoes to draw at the palette's strength) or the flat view (no exposure, the colours
## muted as every flat body's).
func set_flat(on: bool, show_exposure: float) -> void:
	flat = on
	exposure = 1.0 if on else show_exposure
	_portal.set_shader_parameter("exposure", exposure)
	_portal.set_shader_parameter("flatness", 1.0 if on else 0.0)


static func spin_of(activity: float) -> float:
	return SPIN_IDLE + (SPIN_FULL - SPIN_IDLE) * activity


static func chase_of(activity: float) -> float:
	return CHASE_IDLE + (CHASE_FULL - CHASE_IDLE) * activity


## The index of the running light the chase is on at `time` (the brightest).
static func chase_index(activity: float, time: float) -> int:
	return wrapi(roundi(time * chase_of(activity) / TAU * RUNNING), 0, RUNNING)


## How much a warp's burst grows for an eye `distance` away: as drawn up to BURST_NEAR, then with
## the distance, at most BURST_GROWTH times, so the ring still spans a few pixels at the farthest
## zoom (as drawn in the tree, at INF, where a gate never bursts).
static func burst_growth(distance: float) -> float:
	if not is_finite(distance):
		return 1.0
	return clampf(distance / BURST_NEAR, 1.0, BURST_GROWTH)


## The gate's frame at `at`, upright, facing the sun (its own +Z is the level way out, the ships'
## line's root, see QueueBodies.outward_of), `size` times its own units.
static func frame_at(at: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis.looking_at(-QueueBodies.outward_of(at), Vector3.UP).scaled(Vector3.ONE * size), at)


## The world points that bound the whole gate as drawn at `at` and `size`: the pylons' outer feet
## and caps on either side, and where the name and the depth hang (the view's label anchors), so
## a hit box around them takes in the hub, the portal, the pylons and both labels, whatever the
## eye's angle.
static func extent_points(at: Vector3, size: float) -> PackedVector3Array:
	var frame := frame_at(at, size)
	var half := PYLON_X + PYLON_BOTTOM
	var crown := TOP + CAP_RADIUS * 1.6
	return PackedVector3Array([
		frame * Vector3(-half, FOOT_AT, 0.0), frame * Vector3(half, FOOT_AT, 0.0),
		frame * Vector3(-half, crown, 0.0), frame * Vector3(half, crown, 0.0),
		frame * Vector3(0.0, NAME_AT, 0.0), frame * DEPTH_AT + Vector3.UP * DEPTH_LIFT])


## The gate at `at` (see frame_at), `colors` the head entries' state colours (their count is the
## depth the gate works at), lit by the flash; the gate in `color` (the head's state colour, or
## the queue's own when nothing is queued), in `mode`; the moving parts at `time`, bursting with
## `pulse` (a warp), sputtering with `sputter` (a drop-out); `distance` from the eye switches the
## lights off beyond LOD_LIGHTS and the small moving parts beyond LOD_DETAIL, and grows the burst
## past BURST_NEAR.
func place(at: Vector3, flash: float, colors: Array, size: float, color: Color, time: float = 0.0, pulse: float = 0.0, sputter: float = 0.0, mode: String = "idle", distance: float = 0.0) -> void:
	transform = frame_at(at, size)
	var lights_on := distance <= LOD_LIGHTS
	var detail_on := distance <= LOD_DETAIL
	var activity := activity_of(mode, colors.size())
	var lit_color := mode_color(mode, color)
	var blink := 1.0 if Calm.on else blink_of(mode, time)
	var light := presence(colors.size(), flash)
	_gate.albedo_color = Color(RAIL if not colors.is_empty() else color.darkened(0.3), 1.0)
	_gate.emission = Color(color, 1.0)
	_gate.emission_energy_multiplier = light
	var charge := 0.5 + 0.5 * sin(Calm.beat(time) * 4.4) if mode == "direct" else 0.0
	_ring.albedo_color = Color(RAIL if not colors.is_empty() else color.darkened(0.3), 1.0)
	_ring.emission = Color(lit_color, 1.0)
	_ring.emission_energy_multiplier = (light + pulse * PULSE_LIGHT + charge * 0.8) * blink
	_hub.scale = Vector3.ONE * (1.0 + PULSE_SWELL * pulse)
	var rest_goal := 1.0 if mode == "idle" else 0.0
	if _rest < 0.0 or time < _placed_at or Calm.on:
		_rest = rest_goal
	else:
		_rest = lerpf(_rest, rest_goal, 1.0 - exp(-minf(time - _placed_at, 0.25) / REST_EASE))
	_placed_at = time
	time = Calm.beat(time)  # a still screen: the lights are steady and nothing turns
	_portal.set_shader_parameter("tint", lit_color)
	_portal.set_shader_parameter("time", time)
	_portal.set_shader_parameter("activity", activity)
	_portal.set_shader_parameter("pulse", pulse)
	_portal.set_shader_parameter("sputter", sputter)
	_portal.set_shader_parameter("rest", _rest * rest_of("idle", pulse, sputter))
	for cap in [_cap_l, _cap_r]:
		cap.emission = Color(lit_color, 1.0)
	_cap_l.emission_energy_multiplier = (0.6 + activity + pulse) * (blink if mode != "override" else 0.4 + 0.6 * floorf(fmod(time, 0.3) / 0.15))
	_cap_r.emission_energy_multiplier = (0.6 + activity + pulse) * (blink if mode != "override" else 1.0 - 0.6 * floorf(fmod(time, 0.3) / 0.15))
	for light_ in _lights:
		light_.visible = lights_on
	for node in _detail:
		node.visible = detail_on
	_burst_node.visible = pulse > 0.001
	if _burst_node.visible:
		_burst_node.scale = Vector3.ONE * (1.0 + BURST_REACH * (1.0 - pulse)) * burst_growth(distance)
		_burst.albedo_color = Color(lit_color, 0.8 * pulse)
		_burst.emission = Color(lit_color, 1.0)
		_burst.emission_energy_multiplier = 3.0 * pulse
	var strobe := floorf(fmod(time, 0.3) / 0.15)
	if lights_on:
		_portal_light.light_color = lit_color
		_portal_light.light_energy = (0.4 + 1.4 * activity + 3.0 * pulse) * blink
		_lamp_l.light_color = lit_color
		_lamp_r.light_color = lit_color
		_lamp_l.light_energy = (0.3 + 0.7 * activity + pulse) * (blink if mode != "override" else 0.3 + 0.7 * strobe)
		_lamp_r.light_energy = (0.3 + 0.7 * activity + pulse) * (blink if mode != "override" else 1.0 - 0.7 * strobe)
	if not detail_on:
		return
	var spin := spin_of(activity)
	_segments_node.rotation.z = fmod(time * spin, TAU)
	_counter_node.rotation.z = -fmod(time * spin * 0.7, TAU)
	_segments.emission = Color(lit_color, 1.0)
	_segments.emission_energy_multiplier = (0.3 + 0.5 * activity + pulse) * blink
	_counter.emission = Color(lit_color, 1.0)
	_counter.emission_energy_multiplier = (0.2 + 0.4 * activity + pulse) * blink
	var red_blink := sputter > 0.0 and fmod(time * 8.0, 1.0) < 0.5
	var chase := time * chase_of(activity)
	for index in RUNNING:
		var phase := float(index) / RUNNING * TAU
		var on := pow(maxf(0.0, cos(phase - chase)), 6.0)
		var material := _running[index]
		material.emission = Color(ALERT if red_blink else lit_color, 1.0)
		material.emission_energy_multiplier = (0.2 + 2.5 * on * (0.4 + activity) + 2.0 * pulse + (1.5 if red_blink else 0.0)) * blink
	for index in EMITTERS:
		var flicker := 0.75 + 0.25 * sin(time * 11.0 + index * 1.7) * sin(time * 6.3 + index)
		if sputter > 0.0:
			flicker *= 1.0 - sputter * (0.5 + 0.5 * floorf(fmod(time * 23.0 + index * 0.37, 1.0) * 2.0))
		if mode == "override":
			flicker *= 0.3 + 1.7 * strobe
		var material := _emitters[index]
		material.emission = Color(lit_color, 1.0)
		material.emission_energy_multiplier = (0.4 + 1.2 * activity + 2.0 * pulse) * flicker * blink
	_spokes.albedo_color = Color(lit_color, 0.25 + 0.35 * activity)
	_spokes.emission = Color(lit_color, 1.0)
	_spokes.emission_energy_multiplier = (0.5 + activity + 2.0 * pulse) * blink


func _part(part_name: String, mesh: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = offset
	add_child(instance)
	return instance


func _metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material

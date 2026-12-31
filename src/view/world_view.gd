# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name WorldView
extends Node3D
## Redraws the whole world every frame around a shader-driven sun: additive billboards for glows and rings,
## cel-shaded discs with depth for bodies, camera-facing segments for trails and links, and shader-bent strips for orbits and flares.

const GLOW_SHADER := preload("res://src/shaders/glow.gdshader")
const BODY_SHADER := preload("res://src/shaders/body.gdshader")
const PLANET_SHADER := preload("res://src/shaders/planet.gdshader")
const ASTEROID_SHADER := preload("res://src/shaders/asteroid.gdshader")
const RIBBON_SHADER := preload("res://src/shaders/ribbon.gdshader")
const SUN_SHADER := preload("res://src/shaders/sun.gdshader")
const CHROMOSPHERE_SHADER := preload("res://src/shaders/chromosphere.gdshader")
const SKY_SHADER := preload("res://src/shaders/sky.gdshader")
const SKY_TWINKLE_SHADER := preload("res://src/shaders/sky_twinkle.gdshader")
const PROMINENCE_SHADER := preload("res://src/shaders/prominence.gdshader")
const LENS_SHADER := preload("res://src/shaders/lens.gdshader")
const ORBIT_SHADER := preload("res://src/shaders/orbit.gdshader")
const LINK_SHADER := preload("res://src/shaders/link.gdshader")
const HUB_SHADER := preload("res://src/shaders/hub.gdshader")
const COMET_SHADER := preload("res://src/shaders/comet.gdshader")
const COMET_HEAD_SHADER := preload("res://src/shaders/comet_head.gdshader")
const MOON_SHADER := preload("res://src/shaders/moon.gdshader")
const ACTIVITY_SHADER := preload("res://src/shaders/activity.gdshader")
const ACTIVITY_LANE_SHADER := preload("res://src/shaders/activity_lane.gdshader")
const STRANDS := [1.0, 0.93, 1.05, 0.88]
const GLOW_LEVELS := [0.0, 0.3, 0.3, 0.1, 0.0, 0.0, 0.0]

const GLOW := Color(0, 0, 0, 0)
const RING := 1.0
const ORBIT_SEGMENTS := 128
const FLARE_SEGMENTS := 32
const ORBIT_WIDTH := 0.035
const WORKER_RADIUS := Bodies.WORKER_BODY
const PROXY_ASTEROID_RADIUS := 1.5
const PROXY_ASTEROID_SPIN_SPEED := 0.25
## An evaluation draws a trail behind each dot only up to BUILD_TRAILS dots, and at most
## BUILD_DOTS dots at all (every n-th of a larger crowd): a crowd reads as a cloud either way.
const BUILD_TRAILS := 300
const BUILD_DOTS := 1200
const EVALUATION_RADIUS := 0.42
const BUILD_RADIUS := 0.17
const SHARD_RADIUS := 0.26
const MOON_RADIUS := 0.5
const MOTE_RADIUS := 0.09
## A moon's activity ring: its sprite's radius over the moon's (the bands sit just outside the limb),
## and the band's outer edge over the sprite's radius, as the ring shader draws it.
const ACTIVITY_REACH := 2.0
const ACTIVITY_OUTER := 0.95
## The show environment's tonemap exposure; the activity ring undoes it to keep its colours.
const SHOW_EXPOSURE := 5.2
## A moon's name in a crowd: its text shrinks with the moon, to this share at the least.
const CROWD_TEXT := 0.7
const FLEET_MOON_TEXT := 0.85
const CACHE_RADIUS := 2.0
const SUNLIGHT := Color("ff6a3d")
const AMBIENT := Color("8fa3c8")
const RIM_REACH := 1.08
const LINK_LANE := 0.085
const LINK_DOT_SPACING := World.WORKER_RING / 40
const LINK_DOT_SPEED := 7.5
const SHOCK_WIDTH := 0.35
const LINK_SHARDS := 16
## An activity link (an evaluation to a node building for it): its dashes' width in screen
## pixels (the lane shader sizes them on screen, so a far node gets a line and not a beam; wider
## when lit), the guide's width and strength as shares of the dashes', how strong the link
## shows at rest and lit, and the segments of the mark around a body at the far end of a lit link.
const ACTIVITY_DASH_PIXELS := 2.0
const ACTIVITY_LIT_PIXELS := 3.2
const ACTIVITY_GUIDE := 0.3
const ACTIVITY_GUIDE_WIDTH := 0.6
const ACTIVITY_LINK_DIM := 0.6
const ACTIVITY_LINK_LIT := 1.0
## A pull request's link: its strength while its activity is live and while only a finished
## evaluation lingers (idle), and its width in screen pixels while live.
const PR_LINK_LIVE := 0.9
const PR_LINK_IDLE := 0.3
const PR_LINK_PIXELS := 2.6
const MARK_SEGMENTS := 20
const STRIKES := 28.0
const WARM := 0.85
const OFFLINE_JITTER := 0.35
const OFFLINE_GARBLE := 0.25
const CACHE_DASH := 0.6
const CACHE_GAP := 0.4
const LABEL := Color("e6e6f5")
const CACHE_TEXT := 1.1
const EVALUATION_TEXT := 1.0
## The most characters of an evaluation's and of an exec job's name beside its body (the middle
## gives way, LabelPool.brief; the whole name is on its card and in the list).
const EVALUATION_NAME := 28
## How far an evaluation reaches with its glow and its building ring (its labels and the other
## bodies' keep clear of that, not only of its disc).
const EVALUATION_REACH := 1.0
## A queue place's tag beside an evaluation, and the wormhole's one flare as it opens: how far it
## reaches and how light it is at most (soft: it must not wash the scene out).
const TAG_TEXT := 2.0
## The chip behind a tag: its radius in label heights, and the ink of the digits on it.
const TAG_CHIP := 0.62
## The disc shader's white core, switched off for a chip (it is its queue's colour all over).
const CHIP_CORE := 0.001
const CHIP_LIGHT := 0.7
const TAG_INK := Color(0.02, 0.03, 0.05)
const FLARE_REACH := 46.0
const FLARE_LIGHT := 0.16
const JOB_NAME := 20
const WORKER_TEXT := 1.1
## The building indicator: sparks circling the body, their spin and ring, and the substituter beacon.
const BUILDING_SPARKS := 3
const BUILDING_SPIN := 2.6
const BUILDING_RING := 2.3
const SUBSTITUTER_RADIUS := 1.1
const SUBSTITUTER_TEXT := 1.0
## The merge queues' gates in the band: their radius (the hub ring as drawn: the selection marker
## rings it; the pick takes the whole gate, see WarpGate.extent_points) and their depth's text
## (the name hangs under the gate at the caches' label size). In the tree the gate shrinks past
## its radius' blend to the row's glyph: its half-width (WarpGate.EXTENT) spans the glyph radius.
const QUEUE_RADIUS := WarpGate.RING_RADIUS * WarpGate.SIZE
const QUEUE_TEXT := 1.0
## The ships in line at a gate: their radius for the hit test (world units), their number's text,
## and their trail (TRAIL_MAX ship lengths once a pull request has waited TRAIL_HOUR seconds).
## A ship's mesh is in the gate's units and scaled with it (WarpGate.SIZE).
const SHIP_RADIUS := 1.1
const SHIP_TEXT := 0.8
## World units per ship unit in the solar system (QueueShip.LENGTH of them long: well under the
## hub ring's diameter), scaled down with the ship's pick radius in the tree.
const SHIP_SIZE := 1.7
## A waiting ship's dashed trail: how far behind its tail it starts and how long it grows with
## the wait (an hour fills it), in ship units; the wake the engines draw while the ship moves.
const TRAIL_START := 0.25
const TRAIL_MAX := 0.35
const TRAIL_HOUR := 3600.0
const WAKE_REST := 0.4
const WAKE_THRUST := 2.6

var glows := SpriteBatch.new(GLOW_SHADER)
var bodies := SpriteBatch.new(BODY_SHADER)
var planets := SpriteBatch.new(PLANET_SHADER)
var asteroids := SpriteBatch.new(ASTEROID_SHADER, _sphere(1.0))
var fleet_moons := SpriteBatch.new(MOON_SHADER)
var activity := ActivityBatch.new(ACTIVITY_SHADER)
var ribbons := RibbonBatch.new(RIBBON_SHADER)
var links := RibbonBatch.new(LINK_SHADER)
## The planner's home rings: lines that cover what is under them (the hub shader), drawn last.
var hub := RibbonBatch.new(HUB_SHADER)
## The activity links' lanes (the lane shader: a solid guide and a dashed lane per link, widths
## in pixels, the dashes by the periods counted along the lane with the shader's offset as the
## phase, LinkDashes) and the links themselves (the owner sets them; none without a fleet feed).
var activity_lanes := RibbonBatch.new(ACTIVITY_LANE_SHADER)
var build_links: BuildLinks
var pr_links: PrLinks
## The node planner's show (SolverShow), from the fleet feed; null without one.
var solver: SolverShow
## The federation's show (FederationShow), from the fleet feed; null without one.
var federation: FederationShow
## The healer's show (HealerShow), from the fleet feed; null without one.
var healer: HealerShow
var comets := SpriteBatch.new(COMET_SHADER, SpriteBatch.strip(Comet.TRAIL_SEGMENTS))
var comet_heads := SpriteBatch.new(COMET_HEAD_SHADER)
var orbits := SpriteBatch.new(ORBIT_SHADER, SpriteBatch.strip(ORBIT_SEGMENTS))
var prominences := SpriteBatch.new(PROMINENCE_SHADER, SpriteBatch.strip(FLARE_SEGMENTS))
var labels := LabelPool.new()
var sun := MeshInstance3D.new()
var chromosphere := MeshInstance3D.new()
var lens := ColorRect.new()
var satellites := {}
var stacks := {}
## The warp gates by queue repository, and each queue's mode from the console (QueueFacts.mode_of:
## paused, override, direct; absent, the gate's mode follows its entries), set by the owner.
var gates := {}
var queue_modes := {}
## The ships at the gates: a mesh per queued pull request by its id (QueueBodies.ship_id).
var ship_nodes := {}
var _ship_serial := 0
## The merge queues (Fleet.Queue) and their bodies (QueueBodies), handed over by the owner with
## every fleet feed; the lanes draw from both.
var queues: Array = []
var queue_bodies: QueueBodies = null
## The system's merge queues (their colours, the evaluations' tags, the wormhole); the owner sets it.
var merge_queues: MergeQueues = null
var wormhole := WormholeView.new()
var eye := Vector3.ZERO
## The server's radius in the frame being drawn (World.sun_radius).
var sun_radius := World.SUN_RADIUS
## The tree view: the same bodies without the flash (no glow, comets, trails, sparks,
## prominences, sky or lens), two-tone discs in muted colours, no labels of its own (the
## TreeOverlay carries them); the bodies' positions, radii and the dressing (orbit rings, links,
## shards) follow TreeLayout.blend, so they glide between the two views.
var flat := false
## How dark the system is drawn (0 bright, 1 dark: its link is down), set by the owner.
var dim := 0.0
## Whether the lens (the link's glitch over the screen) shows: only the current system's.
var lens_on := true
## Whether this view brings the scene's environment (the sky, the ambient light, the glow): one
## per scene, the first system's.
var with_environment := true
var _built := false
var _light: OmniLight3D
var _environment_node: WorldEnvironment
var _show_environment: Environment
var _flat_environment: Environment
var _sun_material: ShaderMaterial
var _flat_sun_material: StandardMaterial3D


func _ready() -> void:
	prominences.material_override.set_shader_parameter("radius", World.SUN_RADIUS)
	hub.material_override.render_priority = 100
	links.material_override.set_shader_parameter("spacing", LINK_DOT_SPACING)
	activity_lanes.material_override.set_shader_parameter("fill", LinkDashes.FILL)
	var children := [_lens(), _sun(), _sunlight(), _chromosphere(), prominences, orbits, links, activity_lanes, ribbons, comets, comet_heads, glows, activity, bodies, planets, asteroids, fleet_moons, wormhole, hub, labels]
	if with_environment:
		children.push_front(_environment())
	for child in children:
		add_child(child)
	_built = true
	_apply_flat()
	_apply_dim()


## Dims the whole system (its link is down): the batches' and labels' colours, the sun's
## material and its light, by `level` (0 bright, 1 dark).
func set_dim(level: float) -> void:
	if is_equal_approx(dim, level):
		return
	dim = clampf(level, 0.0, 1.0)
	_apply_dim()


func _apply_dim() -> void:
	if not _built:
		return
	for batch in [glows, activity, bodies, planets, fleet_moons, ribbons, links, hub, activity_lanes, comets, comet_heads, orbits, prominences]:
		batch.dim = 1.0 - dim
	labels.dim = 1.0 - dim
	_light.light_energy = LIGHT_ENERGY * (1.0 - 0.85 * dim)
	_sun_material.set_shader_parameter("intensity", 1.0 - 0.8 * dim)


## Shows or hides the lens (only the current system's shows).
func set_lens(on: bool) -> void:
	lens_on = on
	_apply_flat()


## Turns the flat view on or off; nothing else (the camera, the selection) changes, but the
## lines of the view left (the links, the ribbons, the dashed lanes) go at once rather than
## fading across the switch: the next frame draws the view shown.
func set_flat(on: bool) -> void:
	if flat != on:
		clear_lines()
	flat = on
	_apply_flat()


## Empties the line batches (the ribbons, the links' packets, the activity lanes) now.
func clear_lines() -> void:
	for batch in [ribbons, links, activity_lanes]:
		batch.begin()
		batch.commit()


func _apply_flat() -> void:
	if not _built:
		return
	if _environment_node:
		_environment_node.environment = _flat_environment if flat else _show_environment
	sun.material_override = _flat_sun_material if flat else _sun_material
	sun.visible = not flat
	chromosphere.visible = not flat
	lens.visible = not flat and lens_on
	for batch in [glows, planets, fleet_moons, ribbons, links, activity_lanes, comets, comet_heads, prominences, labels]:
		batch.visible = not flat
	bodies.material_override.set_shader_parameter("flatness", 1.0 if flat else 0.0)
	activity.material_override.set_shader_parameter("flatness", 1.0 if flat else 0.0)
	activity.material_override.set_shader_parameter("exposure", 1.0 if flat else SHOW_EXPOSURE)
	activity_lanes.material_override.set_shader_parameter("exposure", 1.0 if flat else SHOW_EXPOSURE)
	for gate in gates.values():
		gate.set_flat(flat, SHOW_EXPOSURE)


## A body's colour as the view shows it: muted in the flat view.
func tint(color: Color) -> Color:
	return Palette.muted(color) if flat else color


func transmit(transmission: Transmission) -> void:
	lens.material.set_shader_parameter("glitch", transmission.lens)
	if not is_equal_approx(transmission.screen_fx, _screen_fx):
		set_screen_fx(transmission.screen_fx)


## How much the lens moves the picture (0 a still screen, 1 the strongest): the rows' sideways
## wobble and the grain that changes with every frame; the tears come through transmit().
## What does not move stays whatever the scale: the barrel, the fringe, the vignette, the scan lines.
const LENS_JITTER := 0.5
const LENS_GRAIN := 0.045
var _screen_fx := -1.0


func set_screen_fx(scale: float) -> void:
	_screen_fx = clampf(scale, 0.0, 1.0)
	lens.material.set_shader_parameter("jitter", LENS_JITTER * _screen_fx)
	lens.material.set_shader_parameter("grain", LENS_GRAIN * sqrt(_screen_fx))
	_apply_sky()


## The sky's look (`--sky`, SkyLook): its scheme, its colours and how strong its parts are. The
## bright stars' twinkle follows the screen's effects (set_screen_fx), none on a still screen.
var sky_look := SkyLook.new()
var _sky_material: ShaderMaterial


func set_sky(look: SkyLook) -> void:
	sky_look = look
	_apply_sky()


## The scene's one environment (the sky, the light, the glow) moves here from `other`, whose
## system leaves the scene while this one stays: this view then brings it, and wears its own sky.
func adopt_environment(other: WorldView) -> void:
	if other == self or other._environment_node == null:
		return
	_environment_node = other._environment_node
	_show_environment = other._show_environment
	_flat_environment = other._flat_environment
	_sky_material = other._sky_material
	other._environment_node = null
	other._sky_material = null
	other.with_environment = false
	with_environment = true
	if _environment_node.get_parent():
		_environment_node.get_parent().remove_child(_environment_node)
	add_child(_environment_node)
	move_child(_environment_node, 0)
	_apply_sky()
	_apply_flat()


## The sky shader's parameters from the look. A sky in which nothing moves is drawn by the shader
## that never reads the clock, so its reflection map is made once and not every frame.
func _apply_sky() -> void:
	if _sky_material == null:
		return
	var fx := maxf(_screen_fx, 0.0)
	var shader: Shader = SKY_TWINKLE_SHADER if sky_look.moves(fx) else SKY_SHADER
	if _sky_material.shader != shader:
		_sky_material.shader = shader
	var values := sky_look.uniforms(SHOW_EXPOSURE, fx)
	for name in values:
		_sky_material.set_shader_parameter(name, values[name])


## Where the view sits in the world (its system's place): the batches draw there (SpriteBatch).
func set_origin(at: Vector3) -> void:
	for batch in [glows, activity, bodies, planets, fleet_moons, ribbons, links, hub, activity_lanes, comets, comet_heads, orbits, prominences]:
		batch.set_offset(at)


func draw(world: World, p_eye: Vector3, moons: FleetMoons = null) -> void:
	eye = p_eye
	sun_radius = world.sun_radius()
	ring_callouts.clear()
	glows.begin()
	bodies.begin()
	planets.begin()
	asteroids.begin()
	fleet_moons.begin()
	activity.begin()
	ribbons.begin()
	links.begin()
	hub.begin()
	activity_lanes.begin()
	comets.begin()
	orbits.begin()
	prominences.begin()
	labels.eye = p_eye
	labels.begin()
	activity_lanes.material_override.set_shader_parameter("offset", LinkDashes.phase(world.time))
	if not flat:
		_links(world)
		_solver(world)
		_solver_hosts(world, moons)
		_healer(world)
		_federation(world)
		_build_links(world, moons)  # a pull request's own lanes went with its ship: it is its evaluation now
	_orbits(world)
	_ripples(world)
	if not flat:
		_shockwaves(world)
	_comets(world)
	_echoes(world)
	_server(world)
	_caches(world)
	_substituters(world)
	_queues(world.time)
	_workers(world)
	_evaluations(world)
	_vms(world)
	if moons:
		_fleet_moons(moons)
	_wormhole(world)
	_sparks(world)
	glows.commit()
	bodies.commit()
	planets.commit()
	asteroids.commit()
	fleet_moons.commit()
	activity.commit()
	ribbons.commit()
	links.commit()
	hub.commit()
	activity_lanes.commit()
	comets.commit()
	comet_heads.mirror(comets)
	orbits.commit()
	prominences.commit()
	labels.commit()


static func planet_seed(worker_id: String) -> float:
	return float(absi(hash(worker_id)) % 997) / 997.0


## A fleet moon's surface seed for the moon shader: the host's own number in the lower half of
## the range, and the upper half for every other pool ring, so neighbouring pools get the two
## kinds of world (rocky, icy) and the hosts of a pool look alike but not the same.
static func moon_seed(name: String, ring: int) -> float:
	return planet_seed(name) * 0.5 + 0.5 * float(ring % 2)


func _environment() -> WorldEnvironment:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	_sky_material = sky_material
	_apply_sky()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = SHOW_EXPOSURE
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = 0.35
	environment.adjustment_enabled = true
	environment.adjustment_color_correction = FilmLut.texture()
	environment.glow_enabled = true
	environment.glow_intensity = 0.42
	environment.glow_bloom = 0.03
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for level in GLOW_LEVELS.size():
		environment.set_glow_level(level, GLOW_LEVELS[level])
	_show_environment = environment
	_flat_environment = _flat_sky()
	_environment_node = WorldEnvironment.new()
	_environment_node.environment = environment
	return _environment_node


## The flat view's surroundings: a plain dark background, even light, no glow, no grading.
func _flat_sky() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.FLAT_BACKGROUND
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Palette.FLAT_AMBIENT
	environment.ambient_light_energy = 1.0
	environment.glow_enabled = false
	return environment


func _lens() -> CanvasLayer:
	lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens.material = _material(LENS_SHADER)
	var layer := CanvasLayer.new()
	layer.layer = 0
	layer.add_child(lens)
	return layer


func _sun() -> MeshInstance3D:
	sun.mesh = _sphere(World.SUN_RADIUS)
	_sun_material = _material(SUN_SHADER)
	sun.material_override = _sun_material
	_flat_sun_material = StandardMaterial3D.new()
	_flat_sun_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flat_sun_material.albedo_color = Palette.muted(Palette.KINDS["sun"])
	return sun


static func _sphere(radius: float) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	return sphere


const LIGHT_ENERGY := 6.0


func _sunlight() -> OmniLight3D:
	var light := OmniLight3D.new()
	_light = light
	light.light_color = SUNLIGHT
	light.light_energy = LIGHT_ENERGY
	light.omni_range = 400.0
	light.omni_attenuation = 0.4
	return light


func _chromosphere() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * World.SUN_RADIUS * RIM_REACH * 2.0
	chromosphere.mesh = quad
	chromosphere.material_override = _material(CHROMOSPHERE_SHADER)
	chromosphere.material_override.set_shader_parameter("inner", 1.0 / RIM_REACH)
	return chromosphere


func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _links(world: World) -> void:
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	links.material_override.set_shader_parameter("offset", fmod(Calm.beat(world.time) * LINK_DOT_SPEED, LINK_DOT_SPACING))
	for worker in world.workers.values():
		var proxy := ProxyAsteroids.get_worker_proxy_body(world, worker)
		if proxy:
			_link(proxy.position, worker.position, (0.5 + worker.heat) * worker.attach_amount * dressing)
			continue
		if not worker.connected:
			if worker.link > 0.0:
				_broken_link(World.server_position(), worker.position, worker.link * dressing)
			continue
		var lit := signf(worker.link) if Calm.on else flicker(worker.link)
		if lit > 0.0:
			_link(World.server_position(), worker.position, (0.5 + worker.heat) * lit * dressing)
	for moon in world.vms.values():
		var worker: Bodies.Worker = world.workers.get(moon.worker_id)
		if worker:
			_link(worker.position, moon.position, (0.3 + moon.link) * moon.alpha * dressing)


static func flicker(progress: float) -> float:
	if progress >= WARM:
		return 1.0
	var strike := floorf(progress * STRIKES)
	var roll := fposmod(sin(strike * 12.9898) * 43758.5453, 1.0)
	return 1.0 + 0.6 * (1.0 - progress) if roll < 0.25 + 0.6 * progress else 0.0


func _broken_link(start: Vector3, end: Vector3, link: float) -> void:
	var side := (end - start).cross(Vector3.UP).normalized()
	var color := Palette.shade(Palette.LINK, link)
	for i in LINK_SHARDS:
		if randf() > link:
			continue
		var jolt := side * randf_range(-1.0, 1.0) * (1.0 - link) * 1.5
		var from := start.lerp(end, float(i) / LINK_SHARDS) + jolt
		var to := start.lerp(end, float(i + 1) / LINK_SHARDS) + jolt
		ribbons.segment(from, to, color, color, LINK_LANE * 2.0 * randf_range(0.3, 1.0))


func _link(start: Vector3, end: Vector3, energy: float) -> void:
	var span := end - start
	var length := span.length()
	var side := span.cross(Vector3.UP).normalized() * LINK_LANE
	var base := Palette.shade(Palette.LINK, 0.5 * energy)
	var rail := Palette.shade(Palette.LINK, 1.0 * energy)
	var packet := Palette.shade(Palette.LINK_PACKET, 0.08 + 0.12 * energy)
	ribbons.segment(start, end, base, base, LINK_LANE * 2.0)
	for direction in [-1, 1]:
		var from: Vector3 = start + side * direction
		var to: Vector3 = end + side * direction
		ribbons.segment(from, to, rail, rail, 0.015)
		links.segment(from, to, packet, packet, 0.035, -1.0, Vector2(0.0, length) if direction > 0 else Vector2(length, 0.0))


## The activity links: a dashed line in the node's pool colour from each evaluation to every
## fleet host building for it, the dashes as long as their gaps and both scaled with the node's
## ring (LinkDashes), marching from the evaluation to the node a dash length every
## LinkDashes.DASH_SECONDS over a faint solid guide, a few screen pixels wide at any zoom and
## at the palette's strength (the lane shader: no beam, no bloom), dimmer at rest (dimmer still
## for a shared build, and when something else is lit), bright and wider when lit (the
## evaluation or the node is hovered, picked or selected), the bodies at the far ends of the lit
## links wearing a level ring in that colour. Two segments per link in the lanes batch: the
## guide (flagged solid) and the dashed lane (its shader dashes it by the periods counted along
## it). Nothing in the tree (its overlay has its own form). A link whose evaluation or node the
## view has no body for is not drawn.
func _build_links(world: World, moons: FleetMoons) -> void:
	if build_links == null or moons == null or build_links.links.is_empty():
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	var any_lit := build_links.any_lit()
	var marked := {}
	for link in build_links.links.values():
		if link.alpha <= 0.0:
			continue
		var evaluation: Bodies.Evaluation = world.evaluations.get(link.evaluation)
		var moon: FleetMoons.Moon = moons.moons.get(link.node)
		if evaluation == null or moon == null or moon.alpha <= 0.0:
			continue
		var lit := build_links.lit(link)
		var color := moons.color_of(moon)
		var strength: float = link.alpha * evaluation.alpha * moon.alpha * dressing
		var level := ACTIVITY_LINK_LIT if lit else ACTIVITY_LINK_DIM * (0.6 if any_lit else 1.0) * (0.7 if link.shared else 1.0)
		var from: Vector3 = evaluation.position
		var to: Vector3 = moon.position
		var ring := moon_radius(moon) * ACTIVITY_REACH
		var width := ACTIVITY_LIT_PIXELS if lit else ACTIVITY_DASH_PIXELS
		var guide := Color(tint(color), strength * level * ACTIVITY_GUIDE)
		activity_lanes.segment(from, to, guide, guide, width * ACTIVITY_GUIDE_WIDTH, -1.0, Vector2(0.0, 1.0), 1.0)
		var dash := Color(tint(color).lerp(Color.WHITE, 0.35 if lit else 0.1), strength * level)
		activity_lanes.segment(from, to, dash, dash, width, -1.0, Vector2(0.0, from.distance_to(to) / LinkDashes.period_for(ring)))
		if lit and build_links.lit_evaluations.has(link.evaluation):
			marked["moon:" + link.node] = [to, moon.size * moon.scale * ACTIVITY_REACH * 1.15, color, strength]
		if lit and build_links.lit_nodes.has(link.node):
			marked["evaluation:" + link.evaluation] = [from, EVALUATION_RADIUS * 2.6, color, strength]
	for key in marked:
		var mark: Array = marked[key]
		_mark(mark[0], mark[1], mark[2], mark[3])


## A federated instance (FederationShow): the sun is the dispatcher, and every node that runs an
## instance of its own carries two things side by side on its body, facing the eye: the
## instance, a small sun inside a hexagon that clicks round while it holds an evaluation, and
## its worker, a small planet, a short tie between them. A node that is a host of the fleet is
## that host's body; another gets a body of its own on the federation's ring, its name under
## it. The work is at the nodes: an instance's evaluations stand in an arc over its sun (each a
## dot with a bar of its builds that are over), its running builds circle its worker, its queue
## is a column of marks beside the node. Between the sun and a node: a faint spoke, a stream of
## dashes marching to the sun while statistics rows are sent (still and amber while rows are
## held up), a comet to the dispatcher's cache per push, a comet from the sun per evaluation
## handed out. A dedup is a straight line between two instances' suns that pops in and is gone:
## cyan with a bar at the waiting end for a wait, green for a build taken over. An instance out
## of the dispatcher's sight has its sun out, a red broken ring round it and a broken spoke; one
## that is catching up blinks amber. Nothing in the flat view or the tree.
const FEDERATION_CORE := 0.4
const FEDERATION_WORKER := 0.36
const FEDERATION_HEX := 0.62
const FEDERATION_LOST := Color("ff4d5e")
const FEDERATION_DARK := Color("2a2d38")
const FEDERATION_TEXT := 0.8
const FEDERATION_PIXELS := 11.0


## The measure an instance and its worker are drawn by on a node of radius `body` seen from
## `distance`: the body's radius, or more so that it is never under FEDERATION_PIXELS on the
## screen (a host is a few pixels in a system seen whole, and what it carries would be lost).
static func federation_size(body: float, distance: float) -> float:
	return maxf(body, FEDERATION_PIXELS * SOLVER_PIXEL * maxf(distance, 0.0))


func _federation(world: World) -> void:
	if federation == null or not federation.any():
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	var centre := World.server_position()
	var now := world.time
	var shown := SolverShow.smooth(federation.presence) * dressing
	var wire := Palette.SOLVER_WIRE
	var sun_tone: Color = Palette.KINDS["sun"]
	var cache_at := centre + Vector3.UP * sun_radius * 3.0
	for cache in world.caches.values():
		if federation.cache.is_empty() or world.cache_label(cache) == federation.cache:
			cache_at = cache.position
			break
	var cores := {}
	for spot in federation.spots.values():
		if not spot.placed or spot.alpha <= 0.0 or spot.instance == null:
			continue
		var instance: Federation.Instance = spot.instance
		var level: float = SolverShow.smooth(spot.alpha) * shown
		var at: Vector3 = spot.position
		var size: float = federation_size(spot.size, eye.distance_to(at))
		var seats := FederationShow.seats(spot, eye, size)
		var right: Vector3 = seats["right"]
		var up: Vector3 = seats["up"]
		var core: Vector3 = seats["core"]
		var seat: Vector3 = seats["worker"]
		var lost: float = SolverShow.smooth(spot.lost)
		var catching: float = SolverShow.smooth(spot.reconciling)
		var blink := 1.0 if fposmod(Calm.beat(now), 0.8) < 0.5 else 0.35
		cores[spot.id] = core
		_solver_line = solver_line(eye.distance_to(at))
		# the node's body, when the fleet draws none for it
		if not spot.hosted:
			fleet_moons.add(at, spot.size, Color(Palette.shade(FleetMoons.UNKNOWN_COLOR, 0.55 - 0.3 * lost), level), Color(spot.seed, lost, lost, spot.seed))
			labels.show_text(spot.node if not spot.node.is_empty() else spot.id, at + Vector3.DOWN * (spot.size + 0.8), Color(LABEL, level * (0.75 - 0.4 * lost)), FEDERATION_TEXT, LabelPool.RANK_JOB, "federation:" + spot.id, "federation:" + spot.id)
		# the instance: a small sun in a hexagon that clicks round while it holds an evaluation
		var tone := sun_tone.lerp(FEDERATION_DARK, lost).lerp(Palette.SOLVER_RELEASE, catching * 0.8)
		var alive: float = (1.0 - lost) * lerpf(1.0, blink, catching)
		bodies.add(core, size * FEDERATION_CORE, Color(tone.darkened(0.45 - 0.2 * alive) * Color(1.0 - 0.8 * lost, 1.0 - 0.8 * lost, 1.0 - 0.8 * lost), level), Color(0.02 + 0.4 * alive, 0, 0, 0))  # the body shader's white heart: none for a sun that is out
		glows.add(core, size * FEDERATION_CORE * 2.4, _ink(tone, 1.6 * level * alive))
		var turn := FederationShow.turn(spot, now)
		var hex := _ink((SOLVER_RING_TONES[1] as Color).lerp(FEDERATION_LOST, lost).lerp(Palette.SOLVER_RELEASE, catching), level * (1.6 if lost < 0.5 else 1.6 * blink))
		for side in 6:
			if lost > 0.5 and side % 2 == 1:
				continue  # out of sight: a broken ring
			var a := turn + side * TAU / 6.0
			var b := turn + (side + 1) * TAU / 6.0
			_solver_segment(core + (right * cos(a) + up * sin(a)) * size * FEDERATION_HEX, core + (right * cos(b) + up * sin(b)) * size * FEDERATION_HEX, hex, hex, _solver_line * 1.5)
		# its worker beside it on the same node, and the tie between the two
		var worker_tone: Color = (Palette.KINDS["worker"] as Color).lerp(FEDERATION_DARK, maxf(lost, 0.0 if instance.worker_connected else 1.0))
		planets.add(seat, size * FEDERATION_WORKER, Color(worker_tone, level), Color(spot.seed, spot.heat, 0.0 if instance.worker_connected else 1.0, -1.0))
		var tie := _ink(wire, level * (0.9 if instance.worker_connected else 0.3))
		_solver_segment(core + (seat - core).normalized() * size * FEDERATION_HEX, seat - (seat - core).normalized() * size * FEDERATION_WORKER * 1.2, tie, tie, _solver_line)
		# its builds round its worker
		var builds := mini(instance.building, FederationShow.BUILDS)
		for index in builds:
			var a: float = now * 1.6 + spot.seed * TAU + index * TAU / builds
			bodies.add(seat + (right * cos(a) + up * sin(a)) * size * FEDERATION_WORKER * 1.9, MOTE_RADIUS * 1.6, Color(Palette.PROGRESS, level * (1.0 - lost)), Color(0.3, 0, 0, 0))
		# its evaluations in an arc over its sun, each with a bar of its builds that are over
		var held := mini(instance.evaluations.size(), FederationShow.EVALUATIONS)
		for index in held:
			var evaluation: Federation.Evaluation = instance.evaluations[index]
			var a := PI * 0.5 + (index - (held - 1) * 0.5) * 0.42
			var spot_at := core + (right * cos(a) + up * sin(a)) * size * (FEDERATION_HEX + 0.42)
			var working := evaluation.building > 0 or evaluation.status in ["building", "evaluating", "fetching"]
			var colour: Color = (Palette.KINDS["evaluation"] as Color).lerp(FEDERATION_DARK, maxf(lost, 0.0 if working else 0.45))
			bodies.add(spot_at, size * 0.11, Color(colour, level), Color(0.3, 0, 0, 0))
			var bar := size * 0.3
			var from := spot_at + up * size * 0.2 - right * bar * 0.5
			var rail := _ink(wire, level * 0.35)
			_solver_segment(from, from + right * bar, rail, rail, _solver_line)
			var over: float = evaluation.progress()
			if over > 0.0:
				var filled := _ink(Palette.SOLVER_ADD if evaluation.failed == 0 else FEDERATION_LOST, level * 1.4)
				_solver_segment(from, from + right * bar * over, filled, filled, _solver_line * 1.6)
		# its queue: a column of marks beside the node
		var waiting := FederationShow.queue_marks(instance.queue_depth)
		for index in FederationShow.QUEUE_MARKS if instance.queue_depth > 0 else 0:
			var mark_at := at + right * size * 1.75 + up * size * (-0.6 + 1.2 * (index + 0.5) / FederationShow.QUEUE_MARKS) - (at - eye).normalized() * size
			var mark := _ink(wire, level * (1.3 if index < waiting else 0.2))
			_solver_segment(mark_at, mark_at + right * size * 0.28, mark, mark, _solver_line * 1.6)
		# the spoke to the dispatcher and the statistics that go along it
		var out := at - centre
		if out.length() <= sun_radius * 2.2:
			continue
		var hub := centre + out.normalized() * sun_radius * 2.15
		var rim := at - out.normalized() * size * 1.5
		if lost > 0.5:
			_broken_link(hub, rim, 0.55 * level)
			continue
		var spoke := _ink(wire, level * 0.22)
		_solver_segment(rim, hub, spoke, spoke, _solver_line)
		if federation.streaming(spot, now) or spot.held:
			var flowing: bool = federation.streaming(spot, now)
			var dash := Color(tint(wire if flowing else Palette.SOLVER_RELEASE), level * (0.75 if flowing else 0.5 * blink))
			activity_lanes.segment(rim, hub, dash, dash, ACTIVITY_DASH_PIXELS, -1.0, Vector2(0.0, rim.distance_to(hub) / LinkDashes.period_for(1.2)), 0.0 if flowing else 1.0)
	# what flies: a push to the dispatcher's cache, an evaluation handed out
	for flight in federation.flights:
		var along := FederationShow.progress(flight, now)
		var spot: FederationShow.Spot = federation.spots.get(flight.spot)
		if along < 0.0 or spot == null or not cores.has(spot.id):
			continue
		var pushing: bool = flight.kind == FederationShow.PUSH
		var start: Vector3 = cores[spot.id] if pushing else centre + (spot.position - centre).normalized() * sun_radius * 1.1
		var end: Vector3 = cache_at if pushing else cores[spot.id]
		var span := end - start
		var control := (start + end) / 2.0 + span.cross(Vector3.UP) * flight.bend + Vector3.UP * absf(flight.bend) * span.length() * 0.5
		var colour: Color = Palette.CACHE.lightened(0.35) if pushing else Palette.KINDS["evaluation"]
		comets.add_path(Basis(start, control, end), Vector3(clampf(along - 0.22, 0.0, 1.0), along, flight.size), Color(colour, shown))
	# a dedup: a line between two instances' suns, there and gone
	for pop in federation.pops:
		if not FederationShow.popped(pop, now) or not cores.has(pop.waiting) or not cores.has(pop.building):
			continue
		var from: Vector3 = cores[pop.waiting]
		var to: Vector3 = cores[pop.building]
		var waits: bool = pop.kind == Federation.WAIT
		_solver_line = solver_line(eye.distance_to(from))
		var line := _ink(wire if waits else Palette.SOLVER_ADD, shown * (0.55 + 0.08 * mini(pop.count, 4)))
		var width := _solver_line
		_solver_segment(from, to, line, line, width)
		var frame := host_frame(from, eye)
		var half: float = federation_size(federation.spots[pop.waiting].size, eye.distance_to(from)) * FEDERATION_HEX * 1.25
		if waits:  # the one that waits: two bars over its sun
			for side in [-1.0, 1.0]:
				var bar_at: Vector3 = from + frame["right"] * side * half * 0.22 + frame["up"] * half * 1.55
				_solver_segment(bar_at - frame["up"] * half * 0.3, bar_at + frame["up"] * half * 0.3, line, line, _solver_line * 1.8)
		else:  # the one that takes a build over: a mark down onto its sun
			var tip: Vector3 = from + frame["up"] * half * 1.3
			_solver_segment(tip - frame["right"] * half * 0.3 + frame["up"] * half * 0.3, tip, line, line, _solver_line * 1.8)
			_solver_segment(tip + frame["right"] * half * 0.3 + frame["up"] * half * 0.3, tip, line, line, _solver_line * 1.8)


## The node planner (SolverShow), drawn with light only (the ribbons and the glows; no words).
## Its home is the sun: three hexagons centred on it, one for each quantity a plan trades against
## the others (the money, the time, the nodes: see SOLVER_RINGS). At rest they lie in the orbits'
## plane one inside the other and turn against each other in clicks past a dial of index marks;
## while a solve is under way or the plan changes the fleet they open like the rings of a gimbal,
## each turning about its own axis (see _solver_machine
## for what shows between solves). Its lattice joins the planned workers: a spoke from the sun to
## each, each to its neighbour and to the one after. At rest the lattice is barely there; a solve
## runs over it from the sun outward (the spokes lighting along their length, then the lattice)
## and settles: faint for a plan that keeps everything, bright
## for one that rebalances. A worker the plan releases wears amber: a turning dashed ring, rings
## that leave it and motes that rise from it. A node the plan adds is a ghost hovering over a
## gap in the ring: an outline with nothing in it, a turning dashed ring, a tether to its place
## on the plane. A worker started ahead of the queue wears a thin ring in the ghost's colour.
## A still arc over the plane joins every released worker to a ghost (to the sun when the plan
## adds nothing), and the sun to every ghost no released worker feeds. Nothing in
## the flat view or the tree.
const SOLVER_HEX := [1.7, 2.05]
## The planner's home: three rings centred on the sun, the sun in the middle of them like a hub
## in a gear, SOLVER_RINGS sun radii wide (outside the sun's disc, each inside the next with its
## corners at the next one's flats, where the slots are, and with the dial nearer the sun than the evaluations' first lane, World.EVAL_ORBIT, by
## a clear gap), in SOLVER_RING_TONES, SOLVER_RING_LINES lines thick. They are the three
## quantities the planner trades against each other, listed as SolverShow.MONEY, TIME, NODES:
## the money the nodes cost an hour, the time within which the work at hand is done, and the
## nodes. The nodes' ring is the innermost (it never leaves the plane), the money's is round it
## and the time's is the outermost. Each is a hexagon of sides open in the middle (a slot between two short teeth), a
## pin at each corner and a thin trace inside its sides, which is a gauge (ring_gauges); the
## nodes' ring has two traces.
## The ring of the quantity the plan minimises (its objective) is the heavier, with longer pins;
## a ring whose quantity is bound in a pool (the spend ceiling for the money, work no node takes
## for the nodes) shows in the bound's amber.
##
## Their rest plane is the plane the bodies orbit in (dial_frame), parallel with the system from
## every camera; with `dial_facing` it is the plane that faces the eye instead. At rest all
## three lie in it and stand still (no turn, no breath, no blink: SolverShow.working). While the planner solves or
## its plan changes the fleet they are at work (SolverShow.open): the nodes' ring stays in the
## rest plane, where the nodes are, and turns about the plane's axis; the money's ring turns
## about the plane's first axis and the time's about its second (ring_frame), each with a
## corner on its axis, in clicks, so the three stand round the sun about three axes square to
## each other. How far a ring stands out of the plane is a reading of the plan's (the planned
## spend of the ceiling, the horizon of the target), pool by pool, and so is every spin
## (SolverShow._click, SolverShow.program). The axes are the rest plane's: nothing follows the camera.
## How far the rings leave the plane follows the screen's effects (host_mesh: whole at the
## usual effects, a rocking under them, flat with `--calm`).
## The time's ring stands off by up to SOLVER_APART of its radius, by how far the plans under
## the two objectives stand apart: it grows in its own plane.
const SOLVER_APART := 0.04
## Whether the planner's rest plane faces the eye instead of lying in the orbits' plane (`--solver-dial`).
var dial_facing := false
## The rings' numbers as of the last draw, for the screen to write: [{ring, kind (`corner`,
## `chosen`), at (a place in the scene), text, tone}] (see _solver_numbers); none while the
## planner is not drawn.
var ring_callouts: Array[Dictionary] = []
const SOLVER_RINGS := [1.48, 1.68, 1.3]
const SOLVER_RING_TONES := [Color("a05bff"), Color("1fd0ff"), Color("ff4fb8")]
const SOLVER_RING_LINES := 1.9
## From far away, where a line is as wide as the least a line may be on the screen
## (solver_line), three rings of that weight would be one band: a ring's lines are thinner by
## how much wider than SOLVER_LINE a line is drawn there, SOLVER_RING_LINES_FAR at the least,
## and beyond SOLVER_FINE times SOLVER_LINE the teeth and the traces are left out (a plain
## hexagon with its slots and pins is what can be read at that size).
const SOLVER_RING_LINES_FAR := 1.0
const SOLVER_FINE := 2.0
## The dial of index marks, outside the outermost ring by this much of its radius; and the
## spend ceiling's ring outside the dial.
const SOLVER_DIAL := 1.07
const SOLVER_CEILING := 1.09
## A ring's parts against its radius: the slot in the middle of a side (shares of the side), the
## teeth at the slot's ends (inward), the pin at a corner (from, to; the heavier ring's), and
## the traces inside the sides (their radius; the shares of a side each of the two dashes spans).
const SOLVER_SLOT := [0.43, 0.57]
const SOLVER_TOOTH := 0.035
const SOLVER_PIN := [0.95, 1.07]
const SOLVER_PIN_DRIVEN := [0.92, 1.1]
const SOLVER_TRACES := [0.945, 0.9]
## Half the side of the mark round the plan's own value on a ring's trace, in the ring's radii.
const SOLVER_SELECT := 0.07
const SOLVER_TRACE_DASHES := [[0.14, 0.36], [0.64, 0.86]]
const SOLVER_TURN := 0.1
const SOLVER_REST := 0.2
## How strong the sun's rings show at rest.
const SOLVER_HOME := 1.0
## The least width of the planner's lines on the screen (pixels of a 720-line frame), and what a
## pixel of that frame spans a unit away from the eye (the camera's 38 degrees).
const SOLVER_PIXELS := 1.5
## The most a line of the planner's is wide on the screen (pixels), and the most lines a part may ask for: seen
## from close a line of SOLVER_LINE would be a band.
const SOLVER_PIXELS_MOST := 2.0
const SOLVER_LINES_MOST := 1.6
## Parts of the planner's show that are switched off until each is seen to be safe and in place
## from every camera: the solve's flash, the arcs from a released worker to a ghost, the
## instance types' tokens, and the work's packets with their lines.
const SOLVER_FLASH := false
const SOLVER_ARCS := false
const SOLVER_TOKENS := false
const SOLVER_PACKETS := false
const SOLVER_PIXEL := 2.0 * 0.3443 / 720.0
## How much of a colour the additive batches take at full strength: the show's exposure and the
## glow would turn more of it white. No part asks for more than SOLVER_FULL of it, whatever
## adds up (a solve's flash on a line that is already lit).
const SOLVER_INK := 0.2
const SOLVER_FULL := 1.2
const SOLVER_LINE := 0.07
const SOLVER_ARC_SEGMENTS := 24


var _solver_line := SOLVER_LINE


## The width of the planner's lines seen from `distance`: SOLVER_LINE, or wider so that a line is
## never under SOLVER_PIXELS on the screen (a system of a hundred hosts is seen from far away,
## where a line of SOLVER_LINE would be a fraction of a pixel and not be drawn at all).
static func solver_line(distance: float) -> float:
	var pixel := SOLVER_PIXEL * maxf(distance, 0.0)
	return clampf(SOLVER_LINE, SOLVER_PIXELS * pixel, SOLVER_PIXELS_MOST * pixel)


func _solver(world: World) -> void:
	if solver == null or not solver.any():
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	var centre := World.server_position()
	_solver_line = solver_line(eye.distance_to(centre))
	var now := world.time
	var level := SolverShow.smooth(solver.presence) * dressing
	var strength := solver.strength() if SOLVER_FLASH else 0.0
	var tone := Palette.SOLVER if solver.exact else Palette.SOLVER.lerp(Palette.SOLVER_RELEASE, 0.45)
	var working := solver.working(now)
	var breath := 0.85 + 0.15 * sin(Calm.beat(now) * 0.9) if working else 1.0  # at rest nothing of the planner's breathes or blinks
	# the three quantities' rings: in the rest plane at rest, each about its own axis while the planner works
	var core := minf(SOLVER_HOME * breath + solver.flash(now, 0.0) * strength * 0.4, 1.0)
	var lean := solver.lean_at(now)
	var k := _solver_line / SOLVER_LINE
	_solver_line = solver_line(maxf(eye.distance_to(centre) - sun_radius * 1.1, 1.0))
	var dial: float = sun_radius * SOLVER_RINGS[SolverShow.TIME] * SOLVER_DIAL
	var face := dial_frame(centre, eye, dial_facing)
	var apart := 1.0 + SOLVER_APART * clampf(lean / SolverShow.LEAN, 0.0, 1.0)
	var sweep := host_mesh(_screen_fx)
	var blink := 1.0 if not working or fposmod(Calm.beat(now), 0.5) < 0.3 else 0.3
	var gauges := ring_gauges(solver)
	var gauge_marks := ring_marks(solver)
	var pools := solver.readings.size()
	hub.material_override.set_shader_parameter("exposure", SHOW_EXPOSURE)
	for pass_ in 2:  # a dark stroke under each line, then the line: it reads over the white a busy sun adds up to
		for ring in SolverShow.RINGS:
			var radius: float = sun_radius * SOLVER_RINGS[ring] * (apart if ring == SolverShow.TIME else 1.0)
			var plane := ring_frame(face, ring, SolverShow.tilt_shown(solver.tumble_at(ring, now), sweep))
			var phase := solver.spin_at(ring, now) if sweep > 0.0 else ring_turn(ring, solver.turn(now))
			var ring_tone: Color = SOLVER_RING_TONES[ring]
			var shown := (ring_tone if solver.exact else ring_tone.lerp(Palette.SOLVER_RELEASE, 0.45)).srgb_to_linear()
			var light := level
			if solver.bound[ring]:
				shown = Palette.SOLVER_RELEASE.srgb_to_linear()
				light = level * blink
			var color := Color(0.0, 0.0, 0.0, 0.75 * level) if pass_ == 0 else Color(shown.r, shown.g, shown.b, light)
			var lines := (2.0 if pass_ == 0 else 1.0) * (1.35 if ring == solver.driven else 1.0)
			_solver_ring(centre, plane, radius, phase, color, ring_lines(k) * lines, SOLVER_PIN_DRIVEN if ring == solver.driven else SOLVER_PIN, gauges[ring], gauge_marks[ring], k <= SOLVER_FINE, pass_ == 1)
			if pass_ == 1 and not solver.readings.is_empty():
				_solver_numbers(centre, plane, radius, phase, ring, Color(ring_tone.lightened(0.2), level))
		# the index marks the rings click past: one per click of the turn, every fourth longer, the ones at the pins of the outermost ring lit
		var marks := Palette.SOLVER_WIRE.srgb_to_linear()
		var lugs := solver.spin[SolverShow.TIME] if sweep > 0.0 else solver.clicks
		for index in SolverShow.CLICKS:
			var a := index * TAU / SolverShow.CLICKS
			var at_lug := posmod(index - 2 - lugs, SolverShow.CLICKS / 6) == 0
			var turn_of := pools > 1 and (solver.open or Calm.on) and dial_pool(index, pools) == solver.cursor  # the marks of the pool whose turn it is stand out
			var mark := Color(0.0, 0.0, 0.0, 0.6 * level) if pass_ == 0 else Color(marks.r, marks.g, marks.b, level * (1.0 if at_lug or turn_of else 0.5))
			_hub_segment(home_point(centre, a, dial, face), home_point(centre, a, dial * (1.1 if turn_of else 1.06 if index % 4 == 0 else 1.03), face), mark, 2.6 if pass_ == 0 else 1.3)
	var wire := Palette.SOLVER_WIRE
	# the spend ceiling: a segmented ring outside the dial that blinks while it binds the plan
	if solver.ceiling:
		var bound := _ink(Palette.SOLVER_RELEASE, level * blink)
		for index in range(0, 48, 2):
			_solver_segment(home_point(centre, index * TAU / 48.0, dial * SOLVER_CEILING, face), home_point(centre, (index + 1) * TAU / 48.0, dial * SOLVER_CEILING, face), bound, bound, _solver_line * 1.6)
	# (a solve has no wave over the plane: the plane is crowded enough)
	# the lattice
	var vertices := []
	for id in solver.marks:
		var worker: Bodies.Worker = world.workers.get(id)
		if worker == null or worker.is_proxy_worker:
			continue
		var weight: float = worker.attach_amount * Electron.ease_in_out(worker.presence)
		if weight <= 0.0:
			continue
		var at: Vector3 = worker.position
		if at.distance_to(centre) < sun_radius * 3.0:
			continue  # not a planet on its ring yet (a worker still at the sun): nothing of the planner is drawn on the sun
		vertices.append({"id": id, "at": at, "mark": solver.marks[id], "weight": weight, "size": worker_radius(worker), "angle": fposmod(atan2(at.z - centre.z, at.x - centre.x), TAU)})
	vertices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["angle"] < b["angle"])
	var rest := SOLVER_REST * breath
	for vertex in vertices:
		var at: Vector3 = vertex["at"]
		var weight: float = vertex["weight"] * level
		var out := (at - centre)
		var length := out.length()
		if length <= 0.001:
			continue
		var along := out / length
		var from := centre + along * sun_radius * SOLVER_HEX[1]
		var to := at - along * float(vertex["size"]) * 1.7
		var pieces := 8
		for piece in pieces:
			var u0 := float(piece) / pieces
			var u1 := float(piece + 1) / pieces
			var f0 := solver.flash(now, u0) * strength
			var f1 := solver.flash(now, u1) * strength
			if f0 > 0.0 or f1 > 0.0:  # the worker's own link is the spoke: only the solve's light runs along it
				_solver_segment(from.lerp(to, u0), from.lerp(to, u1), _ink(tone, weight * f0 * 0.7), _ink(tone, weight * f1 * 0.7), _solver_line * 1.3, _solver_line * 1.3)
	_solver_lattice(vertices, tone, level * level, rest + solver.flash(now, 1.0) * strength * 0.45)
	_solver_machine(world, vertices, level, k)
	# what the plan changes
	var released := []
	for vertex in vertices:
		var mark: SolverShow.Mark = vertex["mark"]
		var at: Vector3 = vertex["at"]
		var weight: float = vertex["weight"] * level
		if mark.release > 0.0:
			released.append(vertex)
			_solver_release(at, SolverShow.smooth(mark.release) * weight, now, vertex["angle"], vertex["size"])
		if mark.ahead > 0.0:
			var ahead := _ink(Palette.SOLVER_ADD, 0.5 * SolverShow.smooth(mark.ahead) * weight * (0.8 + 0.2 * sin(Calm.beat(now) * 2.0 + vertex["angle"])))
			_solver_circle(at, float(vertex["size"]) * 1.75, ahead, _solver_line, 28)
	var keys := solver.ghosts.keys()
	keys.sort()
	var fed := {}
	var hub := sun_radius * SOLVER_HEX[1]
	for index in keys.size():
		var ghost: SolverShow.Ghost = solver.ghosts[keys[index]]
		if not ghost.placed:
			continue
		var shown := SolverShow.smooth(ghost.alpha) * level
		_solver_ghost(ghost, shown, now, WORKER_RADIUS * InstanceSize.of(ghost.instance_type))
		if released.is_empty():
			var toward := (ghost.position - centre) * Vector3(1.0, 0.0, 1.0)
			_solver_arc(centre + toward.normalized() * hub, ghost.position, 7.0, tone, Palette.SOLVER_ADD, shown, now, ghost.seed)
		else:
			var source: Dictionary = released[index % released.size()]
			fed[index % released.size()] = true
			var give: float = SolverShow.smooth(source["mark"].release) * source["weight"]
			_solver_arc(source["at"], ghost.position, 11.0, Palette.SOLVER_RELEASE, Palette.SOLVER_ADD, shown * give, now, ghost.seed)
	for index in released.size():
		if fed.has(index):
			continue
		var source: Dictionary = released[index]
		var at: Vector3 = source["at"]
		var give: float = SolverShow.smooth(source["mark"].release) * source["weight"] * level
		_solver_arc(at, centre + (at - centre).normalized() * hub, 7.0, Palette.SOLVER_RELEASE, tone, give, now, source["angle"] / TAU)


## The planner at work, between solves (SolverShow): straight, thin and on or off, a machine
## inside the soft scene; nothing travels. The instance types are small square tokens on a ring
## round the home, the dearer the larger, each with a pip per node of the type (kept, released
## in amber, added in the ghosts' colour). One reticle (four corner brackets facing the eye)
## snaps shut on the planned node under assessment: a scan line crosses it, a column of marks
## fills beside it in steps, and when it is full the brackets take the plan's word for the node
## (kept, released, ahead); a bar over them says it holds work. While the node is under the
## reticle its connections are there, whole and bright: its spoke to the sun and its chords to
## the neighbours on the ring (the next and the one after, either side); they are gone when the
## reticle moves on, and the rest of the lattice stays faint (_solver_scan, which draws the
## same on a host of the fleet). The work the plan has to place is packets: a square at its type's token,
## then a straight line to a node of that type for a beat (SolverShow.LINKS of them at once at
## most), then a small square facing the eye in a slot under the node's frame (host_frame), then
## gone until its next turn; SolverShow.PACKETS of them
## at most, the rest of the work counted by a bar of marks at the dial; a packet the plan found no node
## for blinks at the dial. Its size is its job's CPUs. A type the plan adds in place of one it
## releases is a resize: every released worker of the replaced type that has a body in sight
## wears a stack of one to three chevrons beside it, pointing up for a dearer type and down for
## a cheaper; nothing else wears them (not a count that moves, not a node that starts or stops
## by itself, not a place without a body). The tokens and the packets are behind SOLVER_TOKENS
## and SOLVER_PACKETS.
func _solver_machine(world: World, vertices: Array, level: float, k: float) -> void:
	var now := world.time
	var centre := World.server_position()
	var wire := Palette.SOLVER_WIRE
	var scale := clampf(k, 1.0, 3.5)
	var orbit: float = sun_radius * SOLVER_HEX[1] * 1.55
	var names := solver.tokens.keys()
	names.sort()
	var seats := {}
	var by_type := {}
	var scanned: Dictionary = {}
	for vertex in vertices:
		var type: String = vertex["mark"].instance_type
		if not by_type.has(type):
			by_type[type] = []
		by_type[type].append(vertex)
		if vertex["id"] == solver.scan_id:
			scanned = vertex
	for index in names.size() if SOLVER_TOKENS else 0:
		var token: SolverShow.Token = solver.tokens[names[index]]
		if token.gone:
			continue
		var a := (index + 0.5) * TAU / names.size()
		var at := centre + Vector3(cos(a), 0.0, sin(a)) * orbit
		seats[token.instance_type] = at
		var half := (0.3 + 0.3 * sqrt(token.weight)) * scale
		var assessed: bool = not scanned.is_empty() and scanned["mark"].instance_type == token.instance_type
		var light := SolverShow.step(1.0 if token.add > 0 or assessed else 0.7 if token.keep > 0 else 0.4)
		var color := Palette.SOLVER_ADD if token.add > 0 else Palette.SOLVER_RELEASE if token.keep == 0 and token.release > 0 else wire
		_solver_square(at, half, _ink(color, level * light), _solver_line * 1.3)
		labels.shield("solver:" + token.instance_type, at, half * 1.6)  # no name stands on a token
		var pips := mini(token.existing + token.add, 12)
		for pip in pips:
			var tint := Palette.SOLVER_RELEASE if pip < token.release else Palette.SOLVER_ADD if pip >= token.existing else wire
			var spot := at + Vector3(-half + (pip + 0.5) * 2.0 * half / maxf(pips, 1.0), 0.0, half + 0.3 * scale)
			_solver_segment(spot, spot + Vector3(0.0, 0.0, 0.25 * scale), _ink(tint, level * 0.8), _ink(tint, level * 0.8), _solver_line * 1.4)
	# a resize the plan decides: chevrons beside every released worker of the replaced type that has a body in sight, and nowhere else
	for vertex in vertices:
		var mark: SolverShow.Mark = vertex["mark"]
		if mark.shift == 0 or not mark.wants_release:
			continue
		var frame := moon_frame(vertex["at"], eye, vertex.get("size", WORKER_RADIUS))
		var half: float = frame["half"]
		_solver_line = solver_line(eye.distance_to(vertex["at"]))
		_solver_chevrons(vertex["at"] - frame["right"] * half * 1.45, frame["right"], frame["up"], half * 0.34, mark.shift, level * vertex["weight"])
	# the one reticle, on the node under assessment
	if not scanned.is_empty():
		_solver_line = solver_line(eye.distance_to(scanned["at"]))
		_solver_scan(vertices, scanned, solver.scan_since(now), solver.readout(now), level)
	if not SOLVER_PACKETS:
		return
	# the work beyond the packets shown: one bar at the dial, a mark for each step of how much
	for index in solver.hidden():
		var spot := centre + Vector3(-1.0, 0.0, 0.0) * sun_radius * SOLVER_HEX[1] * 1.3 + Vector3(0.0, 0.0, (index - 1.5) * 0.5 * scale)
		_solver_segment(spot, spot + Vector3(-0.9 * scale, 0.0, 0.0), _ink(wire, level * 1.2), _ink(wire, level * 1.2), _solver_line * 1.6)
	# the packets
	var keys := solver.packets.keys()
	keys.sort()
	var waiting := {}
	var links := 0
	var landed := {}
	var unplaced := 0
	for key in keys:
		var packet: SolverShow.Packet = solver.packets[key]
		if packet.gone:
			continue
		var half := (0.2 + 0.22 * sqrt(packet.size)) * scale
		if not packet.placed:  # no node for it: it blinks at the dial
			var a := (unplaced + 0.5) * TAU / SolverShow.CLICKS
			unplaced += 1
			if Calm.on or fposmod(now + packet.seed, 0.6) < 0.3:
				_solver_square(centre + Vector3(cos(a), 0.0, sin(a)) * sun_radius * SOLVER_HEX[1] * 1.3, half, _ink(Palette.SOLVER_RELEASE, level * 1.5), _solver_line * 1.6)
			continue
		var phase := SolverShow.round_of(packet, now)
		var seat: Vector3 = seats.get(packet.instance_type, centre + Vector3(cos(packet.seed * TAU), 0.0, sin(packet.seed * TAU)) * orbit)
		var row: int = waiting.get(packet.instance_type, 0)
		waiting[packet.instance_type] = row + 1
		var rest := seat + (seat - centre).normalized() * (1.2 + 0.6 * (row % 6)) * scale
		var hosts: Array = []
		for vertex in by_type.get(packet.instance_type, []):
			if not vertex["mark"].wants_release:
				hosts.append(vertex)
		var ink := _ink(wire.lerp(Color.WHITE, 0.35 * packet.length), level * 1.5)
		if hosts.is_empty():
			_solver_square(rest, half, ink, _solver_line * 1.6)
			continue
		var host: Dictionary = hosts[packet.index % hosts.size()]
		if SolverShow.waiting(phase):
			_solver_square(rest, half, ink, _solver_line * 1.6)
		if SolverShow.linked(phase) and links < SolverShow.LINKS:
			links += 1
			_solver_segment(rest, host["at"], _ink(wire, level * 0.7), _ink(wire, level * 0.7), _solver_line)
		if SolverShow.landed_at(phase):  # at the node: a small square facing the eye, in a slot under the node's frame
			var slot: int = landed.get(host["id"], 0)
			landed[host["id"]] = slot + 1
			var frame := host_frame(host["at"], eye)
			var small: float = frame["half"] * 0.2
			var spot := packet_slot(frame, host["at"], slot)
			var across: Vector3 = frame["right"] * small
			var upward: Vector3 = frame["up"] * small
			var corners: Array[Vector3] = [spot - across - upward, spot + across - upward, spot + across + upward, spot - across + upward]
			for side in 4:
				_solver_segment(corners[side], corners[(side + 1) % 4], ink, ink, _solver_line * 1.4)


## The reticle on the node under assessment: four corner brackets that have been on it for
## `since` seconds (they snap shut, SolverShow.lock_since), a scan line, a column of marks of
## which `lit` are lit, the brackets in the plan's word for the node once all are, and a bar
## over them when it holds work.
func _solver_reticle(at: Vector3, frame: Dictionary, mark: SolverShow.Mark, since: float, lit: int, level: float) -> void:
	var wire := Palette.SOLVER_WIRE
	var verdict := Palette.SOLVER_RELEASE if mark.wants_release else Palette.SOLVER_ADD if mark.wants_ahead else wire
	var color := verdict if lit >= SolverShow.READOUT else wire
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]
	var locked: float = frame["half"]
	var half := locked * SolverShow.lock_since(since)
	var ink := _ink(color, level * 1.5)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var tip: Vector3 = at + right * corner.x * half + up * corner.y * half
		_solver_segment(tip, tip - right * corner.x * half * 0.45, ink, ink, _solver_line * 1.5)
		_solver_segment(tip, tip - up * corner.y * half * 0.45, ink, ink, _solver_line * 1.5)
	if since >= SolverShow.LOCK:
		if not Calm.on:  # the scan line goes up the box over and over: not on a still screen
			var sweep := fposmod((since - SolverShow.LOCK) / 0.55, 1.0) * 2.0 - 1.0
			var line := _ink(wire, level * 0.9)
			_solver_segment(at - right * half * 0.9 + up * sweep * half * 0.9, at + right * half * 0.9 + up * sweep * half * 0.9, line, line, _solver_line)
		for index in SolverShow.READOUT:  # the readout: a column of marks beside the brackets
			var spot := at + right * half * 1.25 + up * half * (-0.9 + 1.8 * (index + 0.5) / SolverShow.READOUT)
			var tick := _ink(color, level * (1.4 if index < lit else 0.25))
			_solver_segment(spot, spot + right * half * 0.3, tick, tick, _solver_line * 1.6)
		if mark.wants_holds:  # it holds work: a bar over the brackets
			_solver_segment(at + up * half * 1.2 - right * half * 0.3, at + up * half * 1.2 + right * half * 0.3, ink, ink, _solver_line * 2.6)


## A ring of planned nodes ({id, at, mark, weight, size}: where the node's body is, how much of
## it is there and its radius), in their order round it: the workers round the sun, or the hosts
## of the fleet that share a ring round their worker. The planner's lattice is the same on
## either: at rest each node is joined to its neighbour and to the one after (mesh_steps), faint.
func _solver_lattice(ring: Array, tone: Color, level: float, rim: float) -> void:
	var count := ring.size()
	var steps := mesh_steps(count)
	for index in count:
		var vertex: Dictionary = ring[index]
		for step in steps:
			var other: Dictionary = ring[(index + step) % count]
			var edge := _ink(tone, vertex["weight"] * other["weight"] * level * rim * (1.0 if step == 1 else 0.55))
			_solver_segment(vertex["at"], other["at"], edge, edge, _solver_line)


## The node of `ring` under a reticle, on it for `since` seconds with `lit` marks of its readout
## lit: the reticle (_solver_reticle) round the node's body, and its connections, there whole
## while the reticle is on it and gone when it moves on: one line from the planner's home at the
## sun to the body's edge, and one to each neighbour on its ring (the next and the one after,
## either side: mesh_steps). A worker and a host of the fleet are drawn by this one path.
func _solver_scan(ring: Array, scanned: Dictionary, since: float, lit: int, level: float) -> void:
	var centre := World.server_position()
	var at: Vector3 = scanned["at"]
	var size: float = scanned.get("size", WORKER_RADIUS)
	var shown: float = level * scanned["weight"]
	_solver_reticle(at, moon_frame(at, eye, size), scanned["mark"], since, lit, shown)
	var lines := _ink(Palette.SOLVER_WIRE.lerp(Color.WHITE, 0.45), shown * 1.3)
	var out := at - centre
	var home: float = sun_radius * SOLVER_HEX[1]
	if out.length() > home + size * 1.7:
		_solver_segment(centre + out.normalized() * home, at - out.normalized() * size * 1.7, lines, lines, _solver_line * 1.8)
	var place := ring.find(scanned)
	var count := ring.size()
	var seen := {place: true}
	for step in mesh_steps(count):
		for way in [step, -step]:
			var other := posmod(place + way, count)
			if seen.has(other):
				continue
			seen[other] = true
			_solver_segment(at, ring[other]["at"], lines, lines, _solver_line * (1.8 if step == 1 else 1.3))


## How far round a ring of `count` planned nodes a node is joined: to its neighbour and to the
## one after from five nodes, to its neighbour from three, to none under that (the line between
## two nodes of a ring would cross what they stand round).
static func mesh_steps(count: int) -> Array:
	return [1, 2] if count >= 5 else [1] if count >= 3 else []


## The planner on the fleet's hosts (the plan's pools of hosts, SolverShow.host_marks), by the
## path that draws it on the workers (_solver_lattice, _solver_scan): the hosts that share a
## ring round their worker (SolverShow.ring_of) are a ring of the lattice, faint at rest; a
## second reticle goes round the hosts of the pools one at a time, and while a host is under it
## its connections are there, whole: to the sun and to its neighbours on its ring; they are gone
## when the reticle moves on. A host the pool's release would take
## wears the amber of a released node and, beside it, the chevrons of the pool's step down; a
## node a pool adds is a ghost beside the pool's hosts (HOST_GHOST of a worker's ghost), the
## first of them with the chevrons of the pool's step up. A pool
## the plan leaves as it is shows the lattice and the reticle and nothing else: a host that comes or goes by
## itself wears no chevron. The marks of a pool the server sets the autoscaler of are whole,
## those of a plan that is advice only are dimmer (HOST_ADVICE). The faint lattice between the
## hosts follows the screen's effects (host_mesh): none of it on a still screen, where only the
## host under the reticle has its lines.
const HOST_ADVICE := 0.7
const HOST_GHOST := 0.7


## How strong the hosts' lattice shows at rest against the workers': 1 at the screen's usual
## effects (Transmission.SCREEN_FX) and beyond, less under them, 0 on a still screen (`--calm`).
static func host_mesh(screen_fx: float) -> float:
	return clampf(screen_fx / Transmission.SCREEN_FX, 0.0, 1.0) if screen_fx >= 0.0 else 1.0


func _solver_hosts(world: World, moons: FleetMoons) -> void:
	if solver == null or not solver.any() or moons == null or (solver.host_marks.is_empty() and solver.host_ghosts.is_empty()):
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	var now := world.time
	var level := SolverShow.smooth(solver.presence) * dressing
	var tone := Palette.SOLVER if solver.exact else Palette.SOLVER.lerp(Palette.SOLVER_RELEASE, 0.45)
	var rings := {}
	var scanned: Dictionary = {}
	for id in solver.host_marks:
		var mark: SolverShow.Mark = solver.host_marks[id]
		var moon: FleetMoons.Moon = moons.moons.get(mark.host)
		if moon == null or moon.alpha <= 0.0:
			continue  # a host without a body in sight: nothing of the planner is drawn for it
		var vertex := {"id": id, "at": moon.position, "mark": mark, "weight": moon.alpha, "size": moon_radius(moon), "ring": SolverShow.ring_of(moon), "slot": moon.shell_slot}
		if not rings.has(vertex["ring"]):
			rings[vertex["ring"]] = []
		rings[vertex["ring"]].append(vertex)
		if id == solver.host_scan_id:
			scanned = vertex
		if mark.release > 0.0:
			var amount: float = SolverShow.smooth(mark.release) * vertex["weight"] * level * solver.host_strength(mark.pool, HOST_ADVICE)
			_solver_line = solver_line(eye.distance_to(moon.position))
			_solver_release(moon.position, amount, now, moon.phase, maxf(vertex["size"], WORKER_RADIUS * 0.6))
			if mark.shift != 0 and mark.wants_release:
				var frame := moon_frame(moon.position, eye, vertex["size"])
				var half: float = frame["half"]
				_solver_chevrons(moon.position - frame["right"] * half * 1.45, frame["right"], frame["up"], half * 0.34, mark.shift, amount)
	var rim := SOLVER_REST * (0.85 + 0.15 * sin(now * 0.9) if solver.working(now) else 1.0) * host_mesh(_screen_fx)
	for key in rings:
		var ring: Array = rings[key]
		ring.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["slot"] < b["slot"] if a["slot"] != b["slot"] else a["id"] < b["id"])
		if rim > 0.0:
			_solver_line = solver_line(eye.distance_to(ring[0]["at"]))
			_solver_lattice(ring, tone, level, rim)
	for key in solver.host_ghosts:
		var ghost: SolverShow.Ghost = solver.host_ghosts[key]
		if not ghost.placed:
			continue
		var shown: float = SolverShow.smooth(ghost.alpha) * level * solver.host_strength(ghost.pool, HOST_ADVICE)
		_solver_line = solver_line(eye.distance_to(ghost.position))
		var ghost_body: float = WORKER_RADIUS * HOST_GHOST * InstanceSize.of(ghost.instance_type)
		_solver_ghost(ghost, shown, now, ghost_body)
		if ghost.shift != 0 and ghost.index == 0:  # the pool's step up, once: beside its first ghost
			var frame := moon_frame(ghost.position, eye, ghost_body)
			var half: float = frame["half"]
			_solver_chevrons(ghost.position - frame["right"] * half * 1.45, frame["right"], frame["up"], half * 0.34, ghost.shift, shown)
	if scanned.is_empty():
		return
	_solver_line = solver_line(eye.distance_to(scanned["at"]))
	_solver_scan(rings[scanned["ring"]], scanned, solver.host_scan_since(now), SolverShow.readout_since(solver.host_scan_since(now), solver.host_dwell_of(solver.host_scan_id)), level)


## host_frame for a host's moon of radius `size`: twice its body, or wider so that it is never
## under 13 pixels on the screen.
static func moon_frame(at: Vector3, from_eye: Vector3, size: float) -> Dictionary:
	var frame := host_frame(at, from_eye)
	frame["half"] = maxf(size * 2.0, 13.0 * SOLVER_PIXEL * (at - from_eye).length())
	return frame


## The frame the planner's marks on a node hang on: centred on the node's body where it is drawn
## and facing the eye, so it frames the body from any side and at any zoom ({right, up, half}:
## the screen's right and up there, and half its side: twice the body's radius, or wider so that
## it is never under 13 pixels on the screen).
static func host_frame(at: Vector3, from_eye: Vector3) -> Dictionary:
	var toward := at - from_eye
	var right := toward.cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
	var up := right.cross(toward)
	up = up.normalized() if up.length() > 0.001 else Vector3.UP
	return {"right": right, "up": up, "half": maxf(WORKER_RADIUS * 2.0, 13.0 * SOLVER_PIXEL * toward.length())}


## Where the `index`-th packet at a node stands: in a row under the node's frame, centred on it.
static func packet_slot(frame: Dictionary, at: Vector3, index: int) -> Vector3:
	var step: float = frame["half"] * 0.55
	var across: float = [0.0, -1.0, 1.0, -2.0, 2.0][clampi(index, 0, 4)]
	var up: Vector3 = frame["up"]
	var right: Vector3 = frame["right"]
	var half: float = frame["half"]
	return at - up * half * 1.35 + right * across * step


## The plane the planner's home is drawn in ({right, up, normal}), through `centre`, the sun's.
## It is the plane the bodies orbit in: the rings at rest, the dial's marks and the ceiling's
## ring are one flat figure parallel with the system, turning about the system's axis, and seen
## on edge from a camera in that plane (the rings leave it about its axes while the planner
## works, ring_frame). With `facing` (`--solver-dial facing`) it is the plane square
## to the line from `from_eye` to the sun instead, so the figure faces the eye wherever the
## camera stands; `right` is level then (the screen's right for a camera that does not roll),
## and for an eye straight above or below the sun it is the world's.
static func dial_frame(centre: Vector3, from_eye: Vector3, facing: bool = false) -> Dictionary:
	if not facing:
		return {"right": Vector3.RIGHT, "up": Vector3.BACK, "normal": Vector3.UP}
	var toward := centre - from_eye
	var normal := -toward.normalized() if toward.length() > 0.001 else Vector3.BACK
	var right := Vector3.UP.cross(normal)
	right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
	return {"right": right, "up": normal.cross(right).normalized(), "normal": normal}


## The plane a ring of the planner's lies in ({right, up, normal}) when it is turned `tilt`
## (radians) about its axis out of the rest plane `face` (dial_frame). The axes are the rest
## plane's own and square to each other: the money's ring turns about its `right`, the time's
## about its `up`, and the nodes' ring stays in it (it turns about the plane's normal, in the
## plane). With no tilt, and at every half turn, it is the rest plane.
static func ring_frame(face: Dictionary, ring: int, tilt: float) -> Dictionary:
	var right: Vector3 = face["right"]
	var up: Vector3 = face["up"]
	var normal: Vector3 = face["normal"]
	if ring == SolverShow.MONEY:
		return {"right": right, "up": up * cos(tilt) + normal * sin(tilt), "normal": normal * cos(tilt) - up * sin(tilt)}
	if ring == SolverShow.TIME:
		return {"right": right * cos(tilt) - normal * sin(tilt), "up": up, "normal": normal * cos(tilt) + right * sin(tilt)}
	return {"right": right, "up": up, "normal": normal}


## The axis a ring of the planner's turns about while the rings are open, in the rest plane's
## frame `face`: three axes square to each other.
static func ring_axis(face: Dictionary, ring: int) -> Vector3:
	return face["right"] if ring == SolverShow.MONEY else face["up"] if ring == SolverShow.TIME else face["normal"]


## A ring's turn in the plane where nothing leaves it (a still screen), from the machine's own
## turn: each ring against the next (SolverShow.spin_at).
static func ring_turn(ring: int, turn: float) -> float:
	return -turn if ring == SolverShow.MONEY else turn + PI / 6.0 if ring == SolverShow.TIME else turn


## How many lines wide a ring of the planner's is where a line is drawn `k` times SOLVER_LINE
## wide (1 from near, more from far away): SOLVER_RING_LINES from near, fewer from far.
static func ring_lines(k: float) -> float:
	return clampf(SOLVER_RING_LINES / maxf(k, 1.0) * 1.5, SOLVER_RING_LINES_FAR, SOLVER_RING_LINES)


## What the traces inside each ring show of the pool whose turn it is (the first at rest), as
## shares (0..1; -1 for a trace without a reading, drawn broken and dim): the money's the
## planned spend of the spend ceiling, the time's the horizon of the target, and the nodes' two
## the shares of the planned nodes' CPU time and memory time the work takes where the plan says
## them, else the nodes that hold work and the nodes the plan keeps, of the nodes there are.
static func ring_gauges(show: SolverShow) -> Array:
	if show.readings.is_empty():
		return [[-1.0], [-1.0], [-1.0, -1.0]]
	var reading := show.readings[mini(show.cursor, show.readings.size() - 1)]
	var packed := reading.cpu >= 0.0 and reading.memory >= 0.0
	return [[reading.spend_share()], [reading.time_share()], [reading.cpu if packed else reading.held_share(), reading.memory if packed else reading.kept_share()]]


## The marks across each ring's first trace, as shares: on the money's the spend as it is; on
## the time's every horizon the planner says it tried (none in a feed without them).
static func ring_marks(show: SolverShow) -> Array:
	if show.readings.is_empty():
		return [[], [], []]
	var reading := show.readings[mini(show.cursor, show.readings.size() - 1)]
	var tried := []
	for step in reading.horizons:
		if reading.target_secs > 0.0 and (step.get("secs") is float or step.get("secs") is int):
			tried.append(clampf(float(step["secs"]) / reading.target_secs, 0.0, 1.0))
	return [[reading.actual_share()] if reading.actual_share() >= 0.0 else [], tried, []]


## The pool (its place among `pools` of them) the dial's mark `index` belongs to: the dial is
## shared out among the plan's pools in their order, and the marks of the pool whose turn it is
## stand out.
static func dial_pool(index: int, pools: int) -> int:
	return clampi(index * pools / SolverShow.CLICKS, 0, maxi(pools - 1, 0))


## The point at `share` (0..1) of the way round a hexagon of `radius` in `plane`, from its first
## corner at `phase` on.
static func ring_point(centre: Vector3, plane: Dictionary, radius: float, phase: float, share: float) -> Vector3:
	var along := clampf(share, 0.0, 1.0) * 6.0
	var side := mini(int(along), 5)
	var from := home_point(centre, phase + side * TAU / 6.0, radius, plane)
	return from.lerp(home_point(centre, phase + (side + 1) * TAU / 6.0, radius, plane), along - side)


## One ring of the planner's in `plane` (ring_frame), `radius` wide, its first corner at `phase`:
## six sides open in the middle, a pin at each corner (`pin`: from, to, in radii) and, with
## `fine`, two teeth at each slot and a thin trace inside the sides for each of `gauges` (the
## traces are left out of the dark stroke under the ring, `lit` false). A trace is a gauge: from
## the first corner on it is whole and bright for its share of the way round (ring_gauges) and
## broken and dim for the rest, with a stop across it at the first corner, where the whole
## would end; a trace without a reading is broken all the way. `marks` are short strokes across
## the first trace at their shares of the way round (ring_marks).
func _solver_ring(centre: Vector3, plane: Dictionary, radius: float, phase: float, color: Color, lines: float, pin: Array, gauges: Array, marks: Array, fine: bool, lit: bool) -> void:
	for side in 6:
		var a := phase + side * TAU / 6.0
		var from := home_point(centre, a, radius, plane)
		var to := home_point(centre, a + TAU / 6.0, radius, plane)
		var inward := (centre - from.lerp(to, 0.5)).normalized() * radius * SOLVER_TOOTH
		var slot_from := from.lerp(to, SOLVER_SLOT[0])
		var slot_to := from.lerp(to, SOLVER_SLOT[1])
		_hub_segment(from, slot_from, color, lines)
		_hub_segment(slot_to, to, color, lines)
		if fine:
			_hub_segment(slot_from, slot_from + inward, color, lines)
			_hub_segment(slot_to, slot_to + inward, color, lines)
		_hub_segment(home_point(centre, a, radius * pin[0], plane), home_point(centre, a, radius * pin[1], plane), color, lines * 1.5)  # a pin at each corner: the turn is read by them
		if not fine or not lit:
			continue
		var thin := Color(color.r, color.g, color.b, color.a * 0.6)
		for trace in gauges.size():
			var inner_from := home_point(centre, a, radius * SOLVER_TRACES[trace], plane)
			var inner_to := home_point(centre, a + TAU / 6.0, radius * SOLVER_TRACES[trace], plane)
			var filled := clampf(float(gauges[trace]) * 6.0 - side, 0.0, 1.0) if float(gauges[trace]) >= 0.0 else 0.0
			if filled > 0.0:
				_hub_segment(inner_from.lerp(inner_to, 0.04), inner_from.lerp(inner_to, maxf(filled - 0.04, 0.05)), color, lines * 0.8)
			for dash in SOLVER_TRACE_DASHES:
				if dash[1] > filled + 0.02:
					_hub_segment(inner_from.lerp(inner_to, maxf(dash[0], filled + 0.02)), inner_from.lerp(inner_to, dash[1]), Color(thin.r, thin.g, thin.b, thin.a * (0.55 if float(gauges[trace]) >= 0.0 else 1.0)), lines * 0.55)
	if not fine or not lit:
		return
	for trace in gauges.size():
		if float(gauges[trace]) >= 0.0:  # the stop: where the whole would end
			_hub_segment(home_point(centre, phase, radius * (SOLVER_TRACES[trace] - 0.035), plane), home_point(centre, phase, radius * (SOLVER_TRACES[trace] + 0.035), plane), color, lines * 1.2)
	for share in marks:
		var at := ring_point(centre, plane, radius * SOLVER_TRACES[0], phase, share)
		var out := (at - centre).normalized() * radius * 0.03
		_hub_segment(at - out, at + out, Color(1.0, 1.0, 1.0, color.a), lines * 0.9)


## The numbers of one ring (SolverShow.scale_of, for the pool whose turn it is), noted in
## `ring_callouts` for the screen to write (RingNumbers): at each corner the value the corner
## stands for, and where the plan's own value is on the ring's trace that value, round which
## four corner brackets are drawn here, in the ring's plane. They stand on the ring, so they
## move as it moves and are still while it is still; a ring without numbers has none.
func _solver_numbers(centre: Vector3, plane: Dictionary, radius: float, phase: float, ring: int, color: Color) -> void:
	var scale := SolverShow.scale_of(solver.readings[mini(solver.cursor, solver.readings.size() - 1)], ring)
	if float(scale["top"]) <= 0.0:
		return
	var tone := Color((SOLVER_RING_TONES[ring] as Color).lightened(0.3), color.a)
	for corner in 6:
		ring_callouts.append({"ring": ring, "kind": "corner", "corner": corner, "at": home_point(centre, phase + corner * TAU / 6.0, radius * SOLVER_PIN[1], plane), "text": SolverShow.corner_text(scale, corner), "tone": tone})
	var share: float = scale["share"]
	if share < 0.0:
		return
	var at := ring_point(centre, plane, radius * SOLVER_TRACES[0], phase, share)
	var along := (ring_point(centre, plane, radius * SOLVER_TRACES[0], phase, minf(share + 0.01, 1.0)) - ring_point(centre, plane, radius * SOLVER_TRACES[0], phase, maxf(share - 0.01, 0.0))).normalized()
	var out := (at - centre).normalized()
	var half := radius * SOLVER_SELECT
	var ink := Color(color.r, color.g, color.b, color.a).srgb_to_linear()
	ink.a = color.a
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			var corner_at: Vector3 = at + along * side * half + out * way * half
			_hub_segment(corner_at, corner_at - along * side * half * 0.5, ink, 1.3)
			_hub_segment(corner_at, corner_at - out * way * half * 0.5, ink, 1.3)
	ring_callouts.append({"ring": ring, "kind": "chosen", "at": at, "text": SolverShow.chosen_text(scale), "tone": tone})


## A point of the planner's home: at `angle` round the sun's centre and `radius` from it in the
## plane of `frame` (dial_frame): a ring of such points is centred on the sun and regular as
## seen from the eye the frame was made for, and nearer the sun than the evaluations' first lane
## all the way round.
static func home_point(centre: Vector3, angle: float, radius: float, frame: Dictionary) -> Vector3:
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]
	return centre + (right * cos(angle) + up * sin(angle)) * radius


## A square on the plane round `at`, its sides along the axes.
func _solver_square(at: Vector3, half: float, color: Color, width: float) -> void:
	if color.a <= 0.002:
		return
	var corners := [Vector3(-half, 0.0, -half), Vector3(half, 0.0, -half), Vector3(half, 0.0, half), Vector3(-half, 0.0, half)]
	for index in 4:
		_solver_segment(at + corners[index], at + corners[(index + 1) % 4], color, color, width)


## A stack of chevrons facing the eye at `at`: `steps` of them (1..3) pointing up for a larger
## type, (-1..-3) pointing down for a smaller, each `size` wide.
func _solver_chevrons(at: Vector3, right: Vector3, up: Vector3, size: float, steps: int, level: float) -> void:
	var way := 1.0 if steps > 0 else -1.0
	var ink := _ink(Palette.SOLVER_WIRE.lerp(Color.WHITE, 0.55), level * 1.6)
	var count := mini(absi(steps), 3)
	for index in count:
		var tip := at + up * (index - (count - 1) * 0.5) * size * 0.8 + up * way * size * 0.3
		_solver_segment(tip - right * size - up * way * size * 0.6, tip, ink, ink, _solver_line * 1.6)
		_solver_segment(tip + right * size - up * way * size * 0.6, tip, ink, ink, _solver_line * 1.6)


## A colour for the additive batches at `amount` (0 nothing, 1 full): the palette's colour made
## linear (the batches write it into a scene with the show's exposure) at SOLVER_INK.
static func _ink(color: Color, amount: float) -> Color:
	var linear := color.srgb_to_linear()
	return Color(linear.r, linear.g, linear.b, clampf(amount, 0.0, SOLVER_FULL) * SOLVER_INK)


## A circle on the plane round `at`.
func _solver_circle(at: Vector3, radius: float, color: Color, width: float, segments: int, turn: float = 0.0, dashes: bool = false) -> void:
	if color.a <= 0.002:
		return
	var step := TAU / segments
	var from := at + Vector3(cos(turn), 0.0, sin(turn)) * radius
	for index in segments:
		var b := turn + (index + 1) * step
		var to := at + Vector3(cos(b), 0.0, sin(b)) * radius  # a segment starts where the one before ended
		if not dashes or index % 2 == 0:
			_solver_segment(from, to, color, color, width)
		from = to


## A worker the plan releases: a turning dashed ring, two rings leaving it, motes rising from it.
func _solver_release(at: Vector3, amount: float, now: float, seed: float, body: float = WORKER_RADIUS) -> void:
	var amber := Palette.SOLVER_RELEASE
	var small := body / WORKER_RADIUS
	now = Calm.beat(now)
	_solver_circle(at, body * 1.9, _ink(amber, 1.0 * amount), _solver_line * 1.3, 24, -now * 0.5 + seed, true)
	for index in 2:
		var phase := fposmod(now * 0.3 + seed + index * 0.5, 1.0)
		var eased := SolverShow.smooth(phase)
		_solver_circle(at, body * (1.9 + 2.2 * eased), _ink(amber, 0.8 * amount * (1.0 - eased) * SolverShow.smooth(phase * 6.0)), _solver_line, 32)
	var motes := 6
	for index in motes:
		var phase := fposmod(now * 0.22 + seed * 3.0 + float(index) / motes, 1.0)
		var a := seed * 7.0 + index * TAU / motes + phase * 0.9
		var spot := at + Vector3(cos(a), 0.0, sin(a)) * body * (1.25 + 0.9 * phase) + Vector3.UP * (4.5 * phase * phase + 0.4) * small
		glows.add(spot, 0.42 * (1.0 - 0.5 * phase) * small, _ink(amber, 1.6 * amount * sin(PI * phase)))


## A node the plan adds: an empty outline hovering over the ring, a turning dashed ring round it,
## a soft light in it that breathes, a tether down to a small ring on the plane.
func _solver_ghost(ghost: SolverShow.Ghost, amount: float, now: float, body: float = WORKER_RADIUS) -> void:
	if amount <= 0.0:
		return
	var mint := Palette.SOLVER_ADD
	now = Calm.beat(now)
	var at := ghost.position + Vector3.UP * 0.35 * sin(now * 0.8 + ghost.seed * TAU)
	var breath := 0.75 + 0.25 * sin(now * 1.7 + ghost.seed * TAU)
	glows.add(at, body * 1.12, _ink(mint, 1.1 * amount * breath), Color(RING, 0.07, 0.0, 0.0))
	glows.add(at, body * 2.4, _ink(mint, 0.45 * amount * breath))
	_solver_circle(at, body * 1.9, _ink(mint, 0.8 * amount), _solver_line * 1.3, 24, now * 0.5 + ghost.seed * TAU, true)
	var foot := Vector3(ghost.position.x, World.server_position().y, ghost.position.z)
	_solver_circle(foot, body * 0.9, _ink(mint, 0.45 * amount), _solver_line, 20)
	_solver_segment(at + Vector3.DOWN * body * 1.3, foot, _ink(mint, 0.4 * amount), _ink(mint, 0.4 * amount), _solver_line)


## An arc from `from` to `to`, lifted `lift` over the plane at its middle: a still line from the
## one colour to the other (nothing runs along it).
func _solver_arc(from: Vector3, to: Vector3, lift: float, color_from: Color, color_to: Color, amount: float, _now: float, _seed: float) -> void:
	if amount <= 0.003 or not SOLVER_ARCS:
		return
	var control := (from + to) * 0.5 + Vector3.UP * lift * 2.0
	var before := from
	for index in range(1, SOLVER_ARC_SEGMENTS + 1):
		var t := float(index) / SOLVER_ARC_SEGMENTS
		var point := from.lerp(control, t).lerp(control.lerp(to, t), t)
		var t_before := float(index - 1) / SOLVER_ARC_SEGMENTS
		_solver_segment(before, point, _ink(color_from.lerp(color_to, t_before), amount * 0.6), _ink(color_from.lerp(color_to, t), amount * 0.6), _solver_line * 1.6)
		before = point


## A segment of the planner's home (the hub batch): `lines` lines wide at each end by that end's
## own distance to the eye.
func _hub_segment(from: Vector3, to: Vector3, color: Color, lines: float) -> void:
	# solver_line at each end, written out: this runs for every line of the planner in every frame
	var near := SOLVER_PIXEL * eye.distance_to(from)
	var far := SOLVER_PIXEL * eye.distance_to(to)
	hub.segment(from, to, color, color, lines * clampf(SOLVER_LINE, SOLVER_PIXELS * near, SOLVER_PIXELS_MOST * near), lines * clampf(SOLVER_LINE, SOLVER_PIXELS * far, SOLVER_PIXELS_MOST * far))


## A segment of the planner's, `width` given against the line's width of the moment (_solver_line)
## and SOLVER_LINES_MOST lines at most: each end is as wide as that many lines seen from where
## that end is, so a segment that comes near the eye stays a line there (SOLVER_PIXELS to
## SOLVER_PIXELS_MOST pixels a line) instead of the band its far end's width would make of it.
func _solver_segment(from: Vector3, to: Vector3, color_from: Color, color_to: Color, width: float, _width_to: float = -1.0) -> void:
	var lines := minf(width / _solver_line, SOLVER_LINES_MOST) if _solver_line > 0.0 else 1.0
	var near := SOLVER_PIXEL * eye.distance_to(from)
	var far := SOLVER_PIXEL * eye.distance_to(to)
	ribbons.segment(from, to, color_from, color_to, lines * clampf(SOLVER_LINE, SOLVER_PIXELS * near, SOLVER_PIXELS_MOST * near), lines * clampf(SOLVER_LINE, SOLVER_PIXELS * far, SOLVER_PIXELS_MOST * far))


## The healer (HealerShow), in light only. Its station hangs over the sun's pole and faces the
## eye: a cross in a ring, the size of a small body at any zoom. Nearly dark while it watches;
## bright in the mend's colour while it acts; with the breaker open the cross gives way to a bar
## in red, with the hour's budget spent to a bar in amber, and the ring stays lit. Round it a dot
## per retry the hour allows, the used ones lit, shown once one is used. A retry: a pulse with a
## tail flies an arc from the station to the evaluation, a ring of stitches closes round it one
## stitch at a time behind a bright needle while it tightens, and the body glows as a ring leaves
## it. A decline: an amber ring at the evaluation that shakes sideways and dims (red for a
## deny-list). An evaluation the view has no body for takes its cue at the sun. Nothing in the
## flat view or the tree.
const HEALER_PIXELS := 9.0
const HEALER_HEIGHT := 2.3


## The healer's station, seen from `distance`: its radius.
static func healer_unit(distance: float) -> float:
	return maxf(0.9, HEALER_PIXELS * SOLVER_PIXEL * maxf(distance, 0.0))


func _healer(world: World) -> void:
	if healer == null or not healer.any():
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	var now := world.time
	var level := SolverShow.smooth(healer.presence) * dressing
	var centre := World.server_position()
	var at := centre + Vector3.UP * sun_radius * HEALER_HEIGHT
	var toward := at - eye
	var distance := toward.length()
	var unit := healer_unit(distance)
	var line := solver_line(distance)
	var right := toward.cross(Vector3.UP).normalized() if distance > 0.001 else Vector3.RIGHT
	var up := right.cross(toward).normalized() if distance > 0.001 else Vector3.UP
	var light := healer.station(now)
	var alarm := SolverShow.smooth(healer.alarm)
	var spent := SolverShow.smooth(healer.spent) * (1.0 - alarm)
	var tone := Palette.HEALER.lerp(Palette.HEALER_DECLINE, spent).lerp(Palette.HEALER_ALARM, alarm)
	var held := maxf(alarm, spent)
	var beat := 1.0 - 0.25 * held * (0.5 + 0.5 * sin(Calm.beat(now) * 2.4))
	var ink := _ink(tone, level * light * beat * 1.3)
	glows.add(at, unit * 1.7, ink, Color(RING, 0.09, 0.0, 0.0))
	glows.add(at, unit * 3.2, _ink(tone, level * light * 0.5 * beat))
	ribbons.segment(at - right * unit * 0.95, at + right * unit * 0.95, ink, ink, line * 3.0)
	if held < 1.0:  # the cross's upright: gone while the station may not act
		var upright := _ink(tone, level * light * (1.0 - held) * 1.3)
		ribbons.segment(at - up * unit * 0.95, at + up * unit * 0.95, upright, upright, line * 3.0)
	if healer.per_hour > 0 and (healer.used > 0 or held > 0.0):
		for index in healer.per_hour:
			var a := -PI / 2.0 + (index + 0.5) * TAU / healer.per_hour
			var used := index < healer.used
			var dot := _ink(Palette.HEALER_DECLINE if used else Palette.HEALER, level * (1.2 if used else 0.35))
			glows.add(at + (right * cos(a) - up * sin(a)) * unit * 2.6, unit * (0.34 if used else 0.24), dot)
	for event in healer.events:
		var age: float = HealerShow.still_age(event.kind) if Calm.on else now - event.born
		var body: Bodies.Evaluation = world.evaluations.get(event.evaluation)
		var target: Vector3 = body.position if body != null else centre
		var size: float = EVALUATION_RADIUS if body != null else sun_radius
		var reach := maxf(size * 2.4, healer_unit(eye.distance_to(target)) * 2.2)
		match event.kind:
			Healer.RETRY:
				_healer_mend(at, target, reach, age, level, line, event.seed)
			Healer.DECLINED:
				_healer_decline(target, reach, age, level, line, Palette.HEALER_DECLINE)
			Healer.DENIED:
				_healer_decline(target, reach, age, level, line, Palette.HEALER_ALARM)


## A mend from the station at `from` to the body at `to` (`reach` the closed ring's radius).
func _healer_mend(from: Vector3, to: Vector3, reach: float, age: float, level: float, line: float, seed: float) -> void:
	var mint := Palette.HEALER
	var head := HealerShow.travel(age)
	var arrived := SolverShow.smooth((age - HealerShow.TRAVEL) / 0.5)
	var side := (to - from).cross(Vector3.UP)
	var control := (from + to) * 0.5 + Vector3.UP * 5.0 + (side.normalized() * 6.0 * (seed - 0.5) if side.length() > 0.001 else Vector3.ZERO)
	if arrived < 1.0:
		var pieces := 28
		var before := from
		for index in range(1, pieces + 1):
			var t := float(index) / pieces
			var point := from.lerp(control, t).lerp(control.lerp(to, t), t)
			if t <= head + 1.0 / pieces:
				var tail := clampf(1.0 - (head - t) / 0.45, 0.0, 1.0)
				var trace := 0.18 + 1.3 * tail * tail
				ribbons.segment(before, point, _ink(mint, level * trace * (1.0 - arrived)), _ink(mint, level * trace * (1.0 - arrived)), line * (1.5 + 3.0 * tail))
			before = point
		var spot := from.lerp(control, head).lerp(control.lerp(to, head), head)
		glows.add(spot, reach * 0.9, _ink(mint.lerp(Color.WHITE, 0.5), level * 2.2 * (1.0 - arrived)))
	var closed := HealerShow.stitch(age)
	var shine := HealerShow.glow(age)
	if closed > 0.0 and age < HealerShow.MEND:
		var radius := reach * (2.1 - 1.1 * closed)
		var leaving := 1.0 - SolverShow.smooth((age - HealerShow.TRAVEL - HealerShow.STITCH) / 1.2)
		var turn := seed * TAU + closed * 1.2
		var done := closed * HealerShow.STITCHES
		for index in HealerShow.STITCHES:
			var part := clampf(done - index, 0.0, 1.0)
			if part <= 0.0:
				break
			var a := turn + index * TAU / HealerShow.STITCHES
			var b := a + part * 0.72 * TAU / HealerShow.STITCHES
			var middle := (a + b) * 0.5
			var stitch := _ink(mint, level * 1.4 * leaving)
			ribbons.segment(to + Vector3(cos(a), 0.0, sin(a)) * radius, to + Vector3(cos(middle), 0.0, sin(middle)) * radius * 1.06, stitch, stitch, line * 3.2)
			ribbons.segment(to + Vector3(cos(middle), 0.0, sin(middle)) * radius * 1.06, to + Vector3(cos(b), 0.0, sin(b)) * radius, stitch, stitch, line * 3.2)
		if closed < 1.0:
			var needle := turn + done * TAU / HealerShow.STITCHES
			glows.add(to + Vector3(cos(needle), 0.0, sin(needle)) * radius, reach * 0.5, _ink(mint.lerp(Color.WHITE, 0.6), level * 2.4))
	if shine > 0.0:
		glows.add(to, reach * (1.6 + 2.6 * shine), _ink(mint.lerp(Color.WHITE, 0.35), level * 2.0 * shine))
		glows.add(to, reach * (1.2 + 3.4 * (1.0 - shine)), _ink(mint, level * 1.6 * shine), Color(RING, 0.05, 0.0, 0.0))


## A failure the healer left alone: a ring at the body that shakes sideways and dims.
func _healer_decline(to: Vector3, reach: float, age: float, level: float, line: float, color: Color) -> void:
	var amount := HealerShow.fade(age) * level
	if amount <= 0.0:
		return
	var right := (to - eye).cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
	var at := to + right * HealerShow.shake(age) * reach * 0.45
	_solver_circle(at, reach * 1.15, _ink(color, 1.3 * amount), line * 2.2, 20, age * 0.4, true)
	glows.add(at, reach * 1.6, _ink(color, 0.5 * amount))


## The pull requests' links (PrLinks): from each ship waiting at a gate a dashed lane in the
## entry's state colour to each of its evaluations, to the workers evaluating or building for
## them and to the fleet hosts with a running job for them, the same lane shader and dashes as
## the activity links (LinkDashes, the period from the ship's own radius) over a faint guide,
## marching from the ship to the activity; dim while the activity is idle (a finished
## evaluation lingering), full and a little wider while it is live. A ship or a far body the
## view has no position for draws nothing; nothing in the tree.
func _pr_links(world: World, moons: FleetMoons) -> void:
	if pr_links == null or queue_bodies == null or pr_links.links.is_empty():
		return
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	for link in pr_links.links.values():
		if link.alpha <= 0.0:
			continue
		var found := queue_bodies.ship_of(link.ship)
		if found.is_empty():
			continue
		var ship: QueueBodies.Ship = found["ship"]
		var far := _pr_link_end(world, moons, link)
		if far.is_empty():
			continue
		var from := TreeLayout.at("ship", link.ship, ship.at)
		var to: Vector3 = far["at"]
		var strength: float = link.alpha * ship.alpha() * float(far["alpha"]) * dressing
		if strength <= 0.0:
			continue
		var color := tint(QueueFacts.color_of(ship.state))
		var level := PR_LINK_LIVE if link.live else PR_LINK_IDLE
		var width := PR_LINK_PIXELS if link.live else ACTIVITY_DASH_PIXELS
		var guide := Color(color, strength * level * ACTIVITY_GUIDE)
		activity_lanes.segment(from, to, guide, guide, width * ACTIVITY_GUIDE_WIDTH, -1.0, Vector2(0.0, 1.0), 1.0)
		var dash := Color(color.lerp(Color.WHITE, 0.25 if link.live else 0.0), strength * level)
		activity_lanes.segment(from, to, dash, dash, width, -1.0, Vector2(0.0, from.distance_to(to) / LinkDashes.period_for(SHIP_RADIUS)))


## Where a pull request's link ends and how visible that body is ({at, alpha}; {} for a body
## the view has not): the evaluation, the worker or the fleet moon it names.
func _pr_link_end(world: World, moons: FleetMoons, link: PrLinks.Link) -> Dictionary:
	match link.kind:
		"evaluation":
			var evaluation: Bodies.Evaluation = world.evaluations.get(link.target)
			return {"at": evaluation.position, "alpha": evaluation.alpha} if evaluation else {}
		"worker":
			var worker: Bodies.Worker = world.workers.get(link.target)
			return {"at": worker.position, "alpha": 1.0} if worker else {}
		"moon":
			var moon: FleetMoons.Moon = moons.moons.get(link.target) if moons else null
			return {"at": moon.position, "alpha": moon.alpha} if moon else {}
	return {}


## A level ring of ribbon segments around a body in the link's colour: the mark of the node or
## the evaluation at the far end of a lit activity link.
func _mark(at: Vector3, radius: float, color: Color, alpha: float) -> void:
	var tone := Color(tint(color), alpha)
	for index in MARK_SEGMENTS:
		var a := index * TAU / MARK_SEGMENTS
		var b := (index + 1) * TAU / MARK_SEGMENTS
		ribbons.segment(at + Vector3(cos(a), 0.0, sin(a)) * radius, at + Vector3(cos(b), 0.0, sin(b)) * radius, tone, tone, 0.06)


func _orbits(world: World) -> void:
	var dressing := TreeLayout.dressing()
	if dressing <= 0.0:
		return
	for evaluation in world.evaluations.values():
		var color := Palette.shade(Palette.state(evaluation.phase), 0.035 + evaluation.flash * 0.12)
		var alpha: float = evaluation.alpha * dressing
		_orbit_ring(evaluation.electron, Color(color, alpha))
		for build in evaluation.visible_builds():
			if not build.electron.host.begins_with("evaluation:"):
				_orbit_ring(build.electron, Color(Palette.shade(Palette.state(build.state), 0.06), alpha * build.alpha))
		for shard in evaluation.shards.values():
			if not shard.merging:
				_orbit_ring(shard.electron, Color(color, alpha))


func _orbit_ring(electron: Electron, color: Color) -> void:
	orbits.add_frame(electron.orbit.frame(), electron.anchor.call(), color, Color(ORBIT_WIDTH, 0, 0, 0))


func _ripples(world: World) -> void:
	for ripple in world.fx:
		if ripple is Ripple and ripple.current_radius > ripple.width:
			var width := minf(ripple.width / ripple.current_radius, 0.5)
			glows.add(ripple.anchor.call(), ripple.current_radius, Color(ripple.color, ripple.fade), Color(RING, width, 0, 0))


func _shockwaves(world: World) -> void:
	for wave in world.fx:
		if not wave is Shockwave or wave.radius <= SHOCK_WIDTH:
			continue
		if wave.toward.is_valid():
			_fading_arc(wave.arc(), Color(wave.color, wave.fade * wave.strength), SHOCK_WIDTH * (0.5 + wave.strength))
		else:
			orbits.add_frame(Basis.from_scale(Vector3(wave.radius, 1.0, wave.radius)), wave.anchor.call(), Color(wave.color, wave.fade * 0.5), Color(SHOCK_WIDTH, 0, 0, 0))


func _fading_arc(points: PackedVector3Array, color: Color, width: float) -> void:
	var last := points.size() - 1
	for i in last:
		var from := Color(color, color.a * sin(PI * i / last))
		var to := Color(color, color.a * sin(PI * (i + 1) / last))
		ribbons.segment(points[i], points[i + 1], from, to, width)


func _comets(world: World) -> void:
	for comet in world.fx:
		if comet is Comet and comet.age > 0.0:
			comets.add_path(comet.path(), Vector3(comet.tail, comet.progress, comet.size), comet.color)


func _echoes(world: World) -> void:
	for echo in world.fx:
		if echo is Echo:
			var at: Vector3 = echo.position
			var swell := sin(PI * echo.progress)
			glows.add(at, 0.2 + 0.42 * echo.strength, Palette.shade(echo.color, echo.strength * 0.9))
			for ring in 3:
				var fade: float = echo.strength * (1.0 - ring / 3.0) * (0.4 + 0.6 * swell)
				glows.add(at, 0.09 + ring * 0.15 + swell * 0.2, Color(echo.color, fade), Color(RING, 0.15, 0, 0))


## The sun sits where the server is (the origin, or its row of the tree, shrunk to the row).
## The sun: its sphere in the solar system; in the tree a disc from the bodies batch (a
## screen-aligned billboard like every other row's glyph), since a sphere seen off the camera's
## axis projects as an ellipse shifted from its centre, which the row's selection ring and
## label sit on.
func _server(world: World) -> void:
	var centre := World.server_position()
	sun.position = centre
	sun.scale = Vector3.ONE * (TreeLayout.radius("sun", sun_radius) / World.SUN_RADIUS)
	chromosphere.scale = Vector3.ONE * world.sun_size
	prominences.material_override.set_shader_parameter("radius", sun_radius)
	if flat:
		bodies.add(centre, TreeLayout.radius("sun", sun_radius), Color(tint(Palette.KINDS["sun"]), 1.0), Color(0, 0, 0, 0))
	chromosphere.position = centre
	chromosphere.material_override.set_shader_parameter("energy", (1.0 + world.core_flash * 0.3) * (1.0 - 0.8 * dim))
	for flare in world.fx:
		if flare is Flare:
			var frame: Basis = flare.frame()
			var width := clampf(flare.height * 0.12, 0.06, 0.35)
			for strand in STRANDS.size():
				var seed := float(flare.get_instance_id() % 97 + strand * 31) / 128.0
				prominences.add_frame(frame, centre, Color(0, 0, seed, flare.fade), Color(flare.spread, flare.lifted(STRANDS[strand]), width, flare.reach))


func _caches(world: World) -> void:
	for cache in world.caches.values():
		var link := Palette.shade(Palette.CACHE, 0.25 + cache.flash * 0.5)
		ribbons.dashed(World.server_position(), cache.position, link, 0.025, CACHE_DASH, CACHE_GAP)
		_satellite(cache.id).place(cache.position, Calm.beat(world.time), 0.0 if flat else cache.flash, Satellite.SIZE * TreeLayout.radius("cache", CACHE_RADIUS) / CACHE_RADIUS)
		var age: float = world.time - cache.born
		labels.shield(cache.id, cache.position, CACHE_RADIUS)
		labels.beside(Detection.decoded(world.cache_label(cache), age, hash(cache.id)), cache.position, 1.0, CACHE_RADIUS, Palette.CACHE.lightened(0.3), CACHE_TEXT, LabelPool.RANK_BODY, cache.id, "name:" + cache.id)


func _satellite(cache_id: String) -> Satellite:
	if not satellites.has(cache_id):
		satellites[cache_id] = Satellite.new()
		add_child(satellites[cache_id])
	return satellites[cache_id]


func _workers(world: World) -> void:
	for worker in world.workers.values():
		var color: Color = Palette.WORKER if worker.cpu == null else Palette.cpu(worker.cpu)
		var at: Vector3 = worker.position
		var heat: float = worker.heat
		var offline: float = 1.0 - worker.link
		if worker.unstable and not flat:
			at += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.07
			heat = maxf(heat, randf())
		if offline > 0.0:
			var luma := color.get_luminance()
			color = color.lerp(Color(luma, luma, luma), offline)
			if not flat:
				at += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * OFFLINE_JITTER * offline
			heat *= worker.link
		var label := world.worker_label(worker)  # its load is its colour (Palette.cpu) and on its card, not more text beside the name
		label = garbled(Detection.decoded(label, world.time - worker.born, hash(worker.id)), OFFLINE_GARBLE * offline)
		if worker.is_proxy_worker and not flat:
			draw_proxy_rock(worker, at, heat, Calm.beat(world.time))
			labels.show_text(label, at + Vector3.DOWN * (PROXY_ASTEROID_RADIUS * worker.size + 0.9), color, WORKER_TEXT, LabelPool.RANK_BODY, worker.id, "name:" + worker.id)
			continue
		var radius: float = TreeLayout.radius("worker", worker_radius(worker)) * (1.0 if flat else worker.attach_amount * Electron.ease_in_out(worker.presence))
		if flat:
			bodies.add(at, radius, tint(color), Color(0.3, 0, 0, 0))
		else:
			_draw_worker_planet_with_glow(worker, at, color, heat, radius, Calm.beat(world.time))
		labels.shield(worker.id, at, radius)
		labels.beside(label, at, 1.0, radius * 1.25, Color(color, 1.0 if flat else worker.attach_amount * worker.presence), WORKER_TEXT, LabelPool.RANK_BODY, worker.id, "name:" + worker.id)


## A worker's radius in the solar system: its kind's at the size of its machine; a proxy's rock
## likewise.
static func worker_radius(worker: Bodies.Worker) -> float:
	return (PROXY_ASTEROID_RADIUS if worker.is_proxy_worker else WORKER_RADIUS) * worker.size


func _draw_worker_planet_with_glow(worker: Bodies.Worker, at: Vector3, color: Color, heat: float, radius: float, time: float) -> void:
	var pulse := 0.5 + 0.5 * sin(time * 3.0 + at.x)
	var behind := at + (at - eye).normalized() * radius
	glows.add(behind, (1.9 + heat * 0.85 + pulse * 0.14) * worker.attach_amount * worker.size, Palette.shade(color.lerp(Palette.ATMOSPHERE, 0.5), (0.7 + heat * 0.6) * 0.3))
	planets.add(at, radius, color, Color(planet_seed(worker.id), heat, 1.0 - worker.link, -1.0 if worker.cpu == null else worker.smoothed_cpu))


## A proxy is a turning rock on its lower orbit (the asteroid shader shapes the sphere).
func draw_proxy_rock(proxy: Bodies.Worker, at: Vector3, heat: float, time: float) -> void:
	var rock_seed := planet_seed(proxy.id)
	var axis := Vector3(sin(rock_seed * TAU), 1.5, cos(rock_seed * TAU)).normalized()
	asteroids.add_frame(Basis(axis, time * PROXY_ASTEROID_SPIN_SPEED).scaled(Vector3.ONE * PROXY_ASTEROID_RADIUS * proxy.size * 2.0), at, Color.WHITE, Color(rock_seed, heat, 1.0 - proxy.link, 0.0))


static func garbled(text: String, odds: float) -> String:
	if odds <= 0.0:
		return text
	var result := ""
	for character in text:
		result += Detection.GLYPHS[randi() % Detection.GLYPHS.length()] if character != " " and randf() < odds else character
	return result


func _evaluations(world: World) -> void:
	for evaluation in world.evaluations.values():
		var color := Palette.state(evaluation.phase)
		var alpha: float = evaluation.alpha * TreeLayout.alpha("evaluation", evaluation.id)
		var at: Vector3 = evaluation.position
		ribbons.trail(evaluation.electron.trail, Color(color, alpha), 0.15)
		glows.add(at, 0.48 + evaluation.flash * 0.68, Palette.shade(color, alpha * (0.6 + evaluation.flash * 0.8)))
		bodies.add(at, TreeLayout.radius("evaluation", EVALUATION_RADIUS), Color(tint(color), alpha), Color(0.28, 0, 0, 0))
		var age: float = world.time - evaluation.born
		_evaluation_text(evaluation, at, color, alpha, age, world.time, world.label_room(evaluation))
		var shown: Array = evaluation.visible_builds()
		var trails: bool = shown.size() <= BUILD_TRAILS
		var every := maxi(1, ceili(float(shown.size()) / BUILD_DOTS))
		for index in range(0, shown.size(), every):
			_build(shown[index], alpha * shown[index].alpha, trails)
		var dressing := TreeLayout.dressing()
		if dressing <= 0.0:
			continue
		if not evaluation.shards.is_empty():
			glows.add(at, EVALUATION_RADIUS * 2.4, Color(Palette.SHARD, alpha * dressing * 0.7), Color(RING, 0.2, 0, 0))
		for shard in evaluation.shards.values():
			ribbons.trail(shard.electron.trail, Color(color, alpha * dressing * 0.8), 0.1)
			glows.add(shard.electron.position, 0.4 + evaluation.flash * 0.5, Palette.shade(color, alpha * dressing * 0.6))
			bodies.add(shard.electron.position, SHARD_RADIUS, Color(tint(color), alpha * dressing), Color(0.28, 0, 0, 0))
			if not shard.merging:
				_evaluation_text(evaluation, shard.electron.position, color, alpha * dressing, age, world.time)


## The wormhole beneath the system: its mouth while it is open at all (never in the tree), one
## soft flare over the scene as it starts to open, and the queue it serves named under the mouth
## in the queue's colour.
func _wormhole(world: World) -> void:
	if merge_queues == null or flat or TreeLayout.blend > 0.0:
		wormhole.visible = false
		return
	var at := world.wormhole_position()
	var bloom := merge_queues.bloom()
	var mouth := MergeQueues.MOUTH
	wormhole.place(at, mouth, bloom, merge_queues.tint, Calm.beat(world.time), SHOW_EXPOSURE)
	if merge_queues.flare > 0.0:
		glows.add(at, FLARE_REACH * (1.2 - merge_queues.flare * 0.4), Palette.shade(merge_queues.tint.lerp(Color.WHITE, 0.5), merge_queues.flare * FLARE_LIGHT))
	if merge_queues.serving and bloom > 0.5:
		labels.beside(Bodies.repository_label(merge_queues.serving.repo), at, -1.0, mouth * 0.6, Color(merge_queues.tint, bloom), EVALUATION_TEXT, LabelPool.RANK_BODY, "wormhole", "name:wormhole")


## A chip's colour as the disc batch must be given it so the scene shows `color`: as it is in the
## tree, and in the solar system taken out of sRGB and dimmed by CHIP_LIGHT, since the scene's
## exposure lifts a palette colour towards white (a light blue most of all).
static func chip_color(color: Color, flat_: bool) -> Color:
	if flat_:
		return color
	var linear := color.srgb_to_linear()
	return Color(linear.r * CHIP_LIGHT, linear.g * CHIP_LIGHT, linear.b * CHIP_LIGHT)


## An evaluation's place in its merge queue (its tag), in the queue's colour: {} for none.
func tag_of(evaluation_id: String) -> Dictionary:
	return merge_queues.tags.get(evaluation_id, {}) if merge_queues else {}


func _evaluation_text(evaluation: Bodies.Evaluation, at: Vector3, color: Color, alpha: float, age: float, time: float, room: float = INF) -> void:
	var owner := "%s@%d" % [evaluation.id, roundi(at.x * 7.0 + at.z * 13.0)] if at != Vector3(evaluation.position) else evaluation.id
	labels.shield(evaluation.id, at, EVALUATION_REACH, evaluation.electron.host.trim_prefix("worker:") if evaluation.electron.host.begins_with("worker:") else "")
	labels.beside(Detection.decoded(LabelPool.brief(evaluation.label, EVALUATION_NAME), age, hash(evaluation.label)), at, 1.0, EVALUATION_REACH, Color(LABEL, alpha), EVALUATION_TEXT, LabelPool.RANK_EVALUATION, evaluation.id, "name:" + owner, room)
	var tag := tag_of(evaluation.id)
	if not tag.is_empty():
		# its place in its merge queue, in the queue's colour: it stands where the status would and outranks every name
		# on a chip of the queue's colour, a readable size on screen at any zoom (dark digits on the chip)
		var tag_at := labels.beside(str(tag["position"]), at, -1.0, EVALUATION_REACH, Color(TAG_INK, alpha), TAG_TEXT, LabelPool.RANK_TAG, evaluation.id, "tag:" + owner)
		var chip := labels.height_at(tag_at, TAG_TEXT) * TAG_CHIP
		bodies.add(tag_at + (tag_at - eye).normalized() * 0.2, chip, Color(chip_color(tint(tag["color"]), flat), alpha * labels.strength("tag:" + owner)), Color(CHIP_CORE, 0, 0, 0))
		glows.add(at, EVALUATION_REACH * 1.5, Color(tint(tag["color"]), alpha * 0.55), Color(RING, 0.12, 0, 0))
	var status := "" if not tag.is_empty() else evaluation.status_text()
	if status:
		labels.beside(Detection.decoded(status, age - 0.15, hash(evaluation.phase)), at, -1.0, EVALUATION_REACH, Color(color, alpha), EVALUATION_TEXT * 0.8, LabelPool.RANK_DETAIL, evaluation.id, "state:" + owner, room)
	if evaluation.animated():
		_building_indicator(at, color, alpha, time)


## A building evaluation wears a breathing ring with sparks circling it instead of a word.
func _building_indicator(at: Vector3, color: Color, alpha: float, time: float) -> void:
	time = Calm.beat(time)
	var ring := EVALUATION_RADIUS * (BUILDING_RING + 0.25 * sin(time * 4.0))
	glows.add(at, ring, Color(color, alpha * 0.55), Color(RING, 0.22, 0, 0))
	for angle in spark_angles(time, BUILDING_SPARKS, BUILDING_SPIN):
		var spark := at + Vector3(cos(angle), 0.0, sin(angle)) * ring
		glows.add(spark, 0.26, Palette.shade(color, alpha * 0.9))
		glows.add(spark, 0.1, Palette.shade(Color.WHITE, alpha))


## The angles of `count` sparks spread evenly and spinning at `spin` radians per second.
static func spark_angles(time: float, count: int, spin: float) -> Array[float]:
	var angles: Array[float] = []
	for k in count:
		angles.append(wrapf(time * spin + k * TAU / count, 0.0, TAU))
	return angles


## The binary caches substituted from, one stack per source seen so far, in the band beside the
## instance's satellites: platters in the source's own colour that light as a streak leaves them,
## the name beneath in that colour (no code over it: the name and the colour tell the sources
## apart). A stack whose source has no body any more (folded into a binary cache's) is hidden,
## never left floating unlabelled.
func _substituters(world: World) -> void:
	var shown := {}
	for entry in world.substituters.ordered():
		var at: Vector3 = entry.position
		var flash: float = entry.flash
		var color: Color = entry.color
		glows.add(at, 1.2 + flash * 1.8, Palette.shade(color, 0.25 + flash * 0.7))
		_stack(entry.id).place(at, Calm.beat(world.time), 0.0 if flat else flash, tint(color), CacheStack.SIZE * TreeLayout.radius("beacon", SUBSTITUTER_RADIUS) / SUBSTITUTER_RADIUS)
		labels.shield(entry.id, at, SUBSTITUTER_RADIUS)
		labels.beside(entry.display, at, 1.0, SUBSTITUTER_RADIUS * 1.5, Color(color, 0.45 + flash * 0.55), SUBSTITUTER_TEXT, LabelPool.RANK_BODY, entry.id, "name:" + entry.id)
		shown[entry.id] = true
	for id in stacks:
		stacks[id].visible = shown.has(id)


## The merge queues as warp gates in the band beyond the caches (WarpGate: the hub on the body's
## position, lit in the head's state colour, a glow on the hub's centre that swells as the queue
## changes, the gate's moving parts and
## lights in the queue's mode, a burst on a warp and a sputter on a drop-out), the depth over the
## pylons and the project's name under the gate, full strength at the caches' label size whether
## or not anything is queued; a gate whose queue left the feed is hidden; a gate far from the eye
## runs without its lights, its moving parts on at every zoom, and in the tree without both. Behind each gate its ships: a capsule
## per queued pull request in its state's colour, pointed at the gate, with its number beneath, a
## state dot above and a trail that lengthens with the wait; a warping one streaks into the gate,
## a dropping one fades as it goes.
func _queues(time: float = 0.0) -> void:
	var shown := {}
	var shown_ships := {}
	# the gates and their ships are the tree's glyphs for the queues; in the solar system a queue
	# shows as its pull requests' tags and the wormhole
	if queue_bodies and TreeLayout.blend > 0.0:
		var by_repo := {}
		for queue in queues:
			by_repo[queue.repo] = queue
		for body in queue_bodies.ordered():
			if TreeLayout.blend >= 1.0 and not TreeLayout.placed("queue", body.id):
				continue  # no row for it in the tree: its gate would float where its orbit was
			var queue: Fleet.Queue = by_repo.get(body.id)
			var at: Vector3 = body.position
			var flash: float = 0.0 if flat else body.flash
			var colors := []
			if queue:
				for index in mini(queue.entries.size(), WarpGate.SLOTS):
					colors.append(tint(QueueFacts.color_of(str(queue.entries[index].get("state", "")))))
			var kind := tint(Palette.kind("queue"))
			var color: Color = colors[0] if not colors.is_empty() else kind
			glows.add(at, 1.2 + flash * 1.8, Palette.shade(color, 0.2 + flash * 0.7))
			var gate := _gate(body.id)
			var mode: String = queue_modes.get(body.id, "")
			if mode == "":
				mode = "idle" if colors.is_empty() else ("merging" if str(queue.entries[0].get("state", "")) == "LOCKED" else "queued")
			gate.place(at, flash, colors, gate_size(TreeLayout.radius("queue", QUEUE_RADIUS), TreeLayout.blend), color, time, 0.0 if flat else body.pulse, 0.0 if flat else body.sputter, mode, INF if flat else eye.distance_to(at))
			_ships(body, shown_ships)
			var depth := "%d queued" % (maxi(queue.total, queue.entries.size()) if queue else 0) if queue and queue.known else "no read"
			labels.show_text(depth, gate.transform * WarpGate.DEPTH_AT + Vector3.UP * WarpGate.DEPTH_LIFT, Color(color, 0.85 + flash * 0.15), QUEUE_TEXT * 0.85)
			labels.show_text(body.label, gate.transform * Vector3(0, WarpGate.NAME_AT, 0), LABEL, CACHE_TEXT)
			shown[body.id] = true
	for id in gates:
		gates[id].visible = shown.has(id)
	for id in ship_nodes.keys():
		if not shown_ships.has(id):
			ship_nodes[id].queue_free()
			ship_nodes.erase(id)


## The gate's scale for a queue radius of `radius` (TreeLayout.radius: the body's own in the solar
## system, the row's glyph in the tree): WarpGate.SIZE times the radius' ratio in the solar system,
## shrinking with `blend` until the gate's half-width is the row's glyph radius in the tree.
static func gate_size(radius: float, blend: float) -> float:
	return radius / QUEUE_RADIUS * lerpf(WarpGate.SIZE, QUEUE_RADIUS / WarpGate.EXTENT, clampf(blend, 0.0, 1.0))


## The ships in line behind a gate: each a QueueShip node nose-first at the hub along the gate's axis
## (a warping one flies on through the ring the same way; a dropping one slides out as the
## model says), in its entry's state colour, lit by the scene, its engines flaring with its
## speed (QueueShip.thrust_of) and a wake drawn behind them while it moves (long and bright through
## a warp); a waiting ship trails a faint dashed line that lengthens with its wait, kept inside
## the gap to the next ship; a state dot over the hull and the number under it. In the tree a
## ship is its row's glyph at its row.
func _ships(body: QueueBodies.Body, shown_ships: Dictionary) -> void:
	var ship_scale := SHIP_SIZE * TreeLayout.radius("ship", SHIP_RADIUS) / SHIP_RADIUS
	var outward: Vector3 = body.outward()
	for number in body.ships:
		var ship: QueueBodies.Ship = body.ships[number]
		var id := QueueBodies.ship_id(body.id, number)
		var ship_at := TreeLayout.at("ship", id, ship.at)
		var alpha := ship.alpha() * TreeLayout.alpha("ship", id)
		var color := tint(QueueFacts.color_of(ship.state))
		var node := _ship_node(id)
		var thrust := 0.0 if flat else QueueShip.thrust_of(ship.speed)
		node.set_flat(flat)
		node.place(ship_at, -outward, ship_scale, color, alpha, 0.0 if flat else ship.flash, thrust)
		shown_ships[id] = true
		if alpha <= 0.01:
			continue
		if not flat:
			var tail := ship_at + outward * QueueShip.LENGTH * 0.5 * ship_scale
			if thrust > 0.02:
				var wake := (WAKE_REST + WAKE_THRUST * thrust) * ship_scale
				ribbons.segment(tail, tail + outward * wake, Color(color.lightened(0.4), 0.85 * thrust * alpha), Color(color, 0.0), 0.18 * ship_scale, 0.03)
			elif ship.fate == "":
				var trail := clampf(float(ship.age_s) / TRAIL_HOUR, 0.1, 1.0) * TRAIL_MAX * ship_scale
				ribbons.dashed(tail + outward * TRAIL_START * ship_scale, tail + outward * (TRAIL_START * ship_scale + trail), Color(color, 0.22 * alpha), 0.03 * ship_scale, 0.08 * ship_scale, 0.08 * ship_scale)
			bodies.add(ship_at + Vector3.UP * 0.6 * ship_scale, 0.07 * ship_scale, Color(color, alpha), Color(0.3, 0, 0, 0))
		labels.show_text("#%d" % number, ship_at + Vector3.DOWN * 0.75 * ship_scale, Color(color, alpha), SHIP_TEXT)


func _ship_node(id: String) -> QueueShip:
	if not ship_nodes.has(id):
		var node := QueueShip.new()
		node.name = "Ship%d" % (_ship_serial + 1)
		_ship_serial += 1
		add_child(node)
		ship_nodes[id] = node
	return ship_nodes[id]


func _gate(repo: String) -> WarpGate:
	if not gates.has(repo):
		gates[repo] = WarpGate.new()
		gates[repo].set_flat(flat, SHOW_EXPOSURE)
		add_child(gates[repo])
	return gates[repo]


func _stack(source_id: String) -> CacheStack:
	if not stacks.has(source_id):
		stacks[source_id] = CacheStack.new()
		add_child(stacks[source_id])
	return stacks[source_id]


func _moon_color(moon: Bodies.Vm) -> Color:
	return moon.color if moon.lit else Palette.VM_DARK


func _vms(world: World) -> void:
	for moon in world.vms.values():
		var color := _moon_color(moon)
		var alpha: float = moon.alpha * TreeLayout.alpha("vm", moon.id)
		if moon.lit:
			glows.add(moon.position, 0.45 + moon.flash * 0.6, Palette.shade(color, alpha * (0.6 + moon.flash * 0.8)))
		bodies.add(moon.position, TreeLayout.radius("vm", MOON_RADIUS), Color(tint(color), alpha), Color(0.3, 0, 0, 0))
		labels.shield(moon.id, moon.position, MOON_RADIUS * 1.3, moon.worker_id)
		if moon.lit and world.names.has(moon.job_id):
			labels.beside(LabelPool.brief(world.names[moon.job_id], JOB_NAME), moon.position, 1.0, MOON_RADIUS * 1.3, Color(LABEL, alpha), EVALUATION_TEXT * 0.8, LabelPool.RANK_JOB, moon.id, "name:" + moon.id, 2.0 * moon.electron.orbit.radius)


## What a moon's activity ring shows (its row in the ring shader's facts): the host's shares by
## state as arcs and the burst of a state change (the flash, fading), packed as the shader reads them.
static func activity_of(moon: FleetMoons.Moon) -> PackedByteArray:
	return FleetMoons.packed_of(moon)


## A moon's radius as drawn now: its size at its crowd's scale; in the tree its row's glyph,
## small enough for its ring to clear it (TreeLayout.glyph_pixels).
static func moon_radius(moon: FleetMoons.Moon) -> float:
	var scaled: float = moon.size * moon.scale
	return TreeLayout.radius("moon", scaled, TreeLayout.glyph_pixels(TreeLayout.moon_pixels(scaled)))


## A moon's activity ring radius (its sprite's) as drawn now: ACTIVITY_REACH of the moon's; in
## the tree capped to fit its row (TreeLayout.ring_pixels), so neighbouring rows' rings never
## overlap.
static func moon_ring_radius(moon: FleetMoons.Moon) -> float:
	var scaled: float = moon.size * moon.scale
	return TreeLayout.radius("moon", scaled * ACTIVITY_REACH, TreeLayout.ring_pixels(TreeLayout.moon_pixels(scaled)))


## The fleet's hosts as moons: a faint ring per pool shell at the centre and one per orbit shell
## around each worker that has moons, the moon lit by its pool colour while it builds, a solid
## activity ring around it (no glow: an arc per state the host is in, as long as its share, a
## thin inner ring in the pool's colour, a burst on a state change) in the flat view too, a
## solid mote per running job, the host's name beneath (in a crowd only the busy, hovered and
## selected moons carry theirs). A selected moon is marked by the overlay, as every picked body is.
func _fleet_moons(moons: FleetMoons) -> void:
	var dressing := TreeLayout.dressing()
	for ring in moons.rings():
		if ring["alpha"] <= 0.0 or dressing <= 0.0:
			continue
		var frame := Basis.from_scale(Vector3(ring["radius"], 1.0, ring["radius"])).rotated(Vector3.RIGHT, -ring["tilt"])
		orbits.add_frame(frame, ring["centre"], Palette.shade(ring["color"], 0.05 * ring["alpha"] * dressing), Color(ORBIT_WIDTH * 1.4, 0, 0, 0))
	for moon in moons.moons.values():
		if moon.alpha <= 0.0:
			continue
		var color: Color = moons.color_of(moon)
		var alpha: float = moon.alpha * TreeLayout.alpha("moon", moon.name)
		var size := moon_radius(moon)
		var shade := Palette.shade(color, 0.35 + 0.65 * moon.lit)
		var detailed := moons.labelled(moon)
		if flat:
			bodies.add(moon.position, size, Color(tint(color), alpha), Color(0.3, 0, 0, 0))
		else:
			fleet_moons.add(moon.position, size, Color(shade, alpha), Color(moon.phase, 1.0 if moon.cracked else 0.0, 1.0 if moon.dark else 0.0, moon_seed(moon.name, moon.ring)))
			if detailed and moon.jobs > 0:
				for mote in FleetMoons.motes(moon, moons.time):
					bodies.add(mote, MOTE_RADIUS * 1.5 * moon.scale, Color(Palette.PROGRESS, alpha), Color(0.3, 0, 0, 0))
		activity.add_ring(moon.position, moon_ring_radius(moon), Color(tint(color), alpha), activity_of(moon))
		if detailed:
			var label := Color(color if moon.lit > FleetMoons.BUSY_LIT else LABEL, alpha * (0.45 + 0.55 * moon.lit))
			labels.show_text(moon.name, moon.position + Vector3.DOWN * (size + 0.7), label, FLEET_MOON_TEXT * lerpf(CROWD_TEXT, 1.0, moon.scale), LabelPool.RANK_JOB, moon.name, "moon:" + moon.name)


func _build(build: Bodies.Build, alpha: float, trail: bool = true) -> void:
	var color := Palette.state(build.state)
	alpha *= TreeLayout.alpha("build", "%s/%s" % [build.evaluation_id, build.id])
	if alpha <= 0.0:
		return
	if trail:
		ribbons.trail(build.electron.trail, Color(color, alpha * 0.8), 0.06, maxi(build.electron.trail.size() - 10, 0))
	glows.add(build.position, 0.34 + build.flash * 0.42, Palette.shade(color, alpha * (1.1 + build.flash) * 0.5))
	bodies.add(build.position, TreeLayout.radius("build", BUILD_RADIUS), Color(tint(color), alpha), Color(0.35, 0, 0, 0))


func _sparks(world: World) -> void:
	for spark in world.fx:
		if spark is Spark:
			glows.add(spark.position, spark.size * 3.0, Palette.shade(spark.color, spark.fade))
			glows.add(spark.position, spark.size * 0.6, Palette.shade(Color.WHITE, spark.fade))

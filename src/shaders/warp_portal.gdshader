// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// The warp gate's portal membrane: the disc inside the hub ring, unlit and additive. The colour
// goes out as ALBEDO (an unshaded material shows no EMISSION) at the palette's strength after the
// scene's tonemap exposure and under its glow threshold, so the tonemapper and the glow leave it
// alone (as the activity ring). At rest (`rest` 1: nothing queued, no warp, no drop-out) it is a
// portal in repose: an indigo well with depth (two layers of noise laid on a log-spiral, the
// inner layer turning faster, soft spiral arms through them, the eye of the well darkest), a
// lighter violet-blue halo inside, a soft indigo rim, the whole breathing over BREATH seconds,
// and MOTES motes drifting in from the rim along the spiral. At work (`rest` 0) it is the gate's
// colour of the moment (`tint`): a swirl that turns faster as the queue works, ripples running
// inward, a bright rim and a soft core, a flare on a warp (over the glow threshold, on purpose)
// and a sputter (a dark flicker) on a drop-out; the two looks crossfade with `rest`. time is the
// world's clock, activity 0 (idle) to 1 (merging), pulse 1 at a warp fading to 0, sputter 1 at a
// drop-out fading to 0, exposure the scene's tonemap exposure, flatness 1 in the flat view (the
// colours muted and dimmed as every flat body's). idle_tint and idle_core are the rest look's
// colours (WarpGate.IDLE_TINT, IDLE_CORE): the indigo of the well and the rim, and
// the lighter violet-blue of the halo, the motes and the rim's edge.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

#include "res://src/shaders/noise.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.5, 0.4, 0.9, 1.0);
uniform vec4 idle_tint : source_color = vec4(0.290, 0.184, 0.816, 1.0);
uniform vec4 idle_core : source_color = vec4(0.627, 0.565, 1.0, 1.0);
uniform float time = 0.0;
uniform float activity = 0.2;
uniform float pulse = 0.0;
uniform float sputter = 0.0;
uniform float rest = 1.0;
uniform float exposure = 1.0;
uniform float flatness = 0.0;

// The rest look: its breath (seconds a cycle), the motes and their drift (seconds from the rim
// to the eye, plus up to as many again per mote); its tunables below (WarpGate sets none: the
// defaults are the look): the spiral's twist (radians a unit of depth), how much the arms show
// through the clouds, the eye's reach (the well is dark inside it) and the halo's strength.
const float BREATH = 5.0;
const int MOTES = 18;
const float DRIFT = 9.0;
uniform float idle_twist = 2.2;
uniform float idle_arms = 0.6;
uniform float idle_eye = 0.5;
uniform float idle_halo = 0.25;
// The work look's strength and the flare it may reach (over the glow threshold at a warp).
const float WORK = 0.55;
const float FLARE = 1.4;

// Three octaves of the shared noise.
float clouds(vec3 p) {
	return 0.5 * noise3(p) + 0.3 * noise3(p * 2.03 + 7.1) + 0.2 * noise3(p * 4.07 + 3.3);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float edge = 1.0 - smoothstep(0.92, 1.0, r);

	// at work: the gate's colour, faster as the queue works
	float spin = time * (0.6 + 2.4 * activity);
	float swirl = 0.5 + 0.5 * sin(a * 3.0 + spin - r * 9.0 + pulse * 6.0);
	float ripple = 0.5 + 0.5 * sin(r * 22.0 - time * (3.0 + 6.0 * activity) + pulse * 10.0);
	float rim = exp(-abs(r - 0.93) * 16.0);
	float core = exp(-r * r * (3.0 - 2.0 * pulse));
	float flicker = 1.0 - sputter * (0.5 + 0.5 * step(0.5, fract(time * 19.0 + r)));
	float light = (0.55 + 0.5 * activity + 0.9 * pulse) * (0.35 + 0.65 * swirl) + 0.25 * ripple * (0.3 + activity) + rim * (0.7 + 0.8 * pulse) + core * (0.35 + 1.2 * pulse);
	vec3 work = min(tint.rgb * light * flicker * WORK, vec3(FLARE));

	// at rest: an indigo well with depth, breathing; the eye dark for the gate's own glow
	float breath = 0.5 + 0.5 * sin(time * TAU / BREATH);
	float depth = log(max(r, 0.03));
	float turn = time * 0.1;
	float twist = a + depth * idle_twist - turn;
	float far = clouds(vec3(cos(twist) * 1.7, sin(twist) * 1.7, depth * 1.1 - time * 0.06));
	float near = clouds(vec3(cos(twist * 2.0 + 1.0) * 2.4, sin(twist * 2.0 + 1.0) * 2.4, depth * 1.8 + time * 0.09));
	float haze = clamp((0.6 * far + 0.4 * near - 0.5) * 2.4 + 0.5, 0.0, 1.0);
	float arms = pow(0.5 + 0.5 * sin(3.0 * a + depth * 4.5 - time * 0.3 + (far - 0.5) * 2.5), 1.6);
	float cloud = mix(haze, haze * (0.35 + 0.65 * arms) + 0.25 * arms, idle_arms);
	float well = pow(smoothstep(0.02, idle_eye, r), 1.4);
	float body = cloud * well * (0.9 + 0.1 * breath);
	vec3 calm = idle_tint.rgb * (0.10 + 0.65 * body);
	float halo = exp(-pow((r - 0.26) / 0.16, 2.0)) * (0.8 + 0.2 * breath);
	calm += idle_core.rgb * halo * idle_halo;
	float rim_rest = exp(-abs(r - 0.9) * 14.0) * (0.85 + 0.15 * breath);
	calm += mix(idle_tint.rgb, idle_core.rgb, 0.4) * rim_rest * 0.85;
	for (int i = 0; i < MOTES; i++) {
		vec3 h = hash33(vec3(float(i) + 1.0, 3.7, 9.1));
		float life = fract(h.x + time / (DRIFT * (1.0 + h.y)));
		float mr = 0.96 - 0.9 * pow(life, 0.85);
		float ma = h.z * TAU - log(max(mr, 0.03)) * idle_twist + turn;
		vec2 mp = vec2(cos(ma), sin(ma)) * mr;
		float d = length(p - mp);
		calm += idle_core.rgb * exp(-d * d / 0.0005) * sin(life * PI) * 0.8;
	}
	calm = min(calm, vec3(1.0));

	vec3 color = mix(work, calm, clamp(rest, 0.0, 1.0));
	vec3 muted = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), 0.45) * 0.7;
	color = mix(color, muted, flatness);
	ALBEDO = color / max(exposure, 0.001);
	ALPHA = edge;
}

// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// The wormhole's mouth on a flat quad: nothing at `bloom` 0, then it unfurls from a point like a
// flower opening (a rim of petals that turn as they spread), a slow swirl of arms inside in the
// queue's `tint` over blue-white, gold and violet along the rim, and a bright throat at the
// centre; folding shut runs the same way back. Colours are written for the scene's exposure
// (`exposure`, 1 in the flat view) and converted from sRGB, so they do not burn out to white.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float bloom = 0.0;
uniform vec3 tint = vec3(0.45, 0.75, 1.0);
uniform float exposure = 1.0;
uniform float clock = 0.0;

const float PETALS = 7.0;
const vec3 GOLD = vec3(1.0, 0.78, 0.35);
const vec3 VIOLET = vec3(0.62, 0.4, 1.0);
const vec3 WHITE = vec3(0.82, 0.93, 1.0);

varying vec2 at;

void vertex() {
	at = UV * 2.0 - 1.0;
}

vec3 linear_of(vec3 color) {
	return pow(color, vec3(2.2));
}

void fragment() {
	float radius = length(at);
	float angle = atan(at.y, at.x);
	float opened = smoothstep(0.0, 1.0, bloom);
	// the petals turn as they open and trail a little with the radius: an unfurling, not a disc growing
	float turn = angle + clock * 0.5 + (1.0 - opened) * 4.0 + radius * 2.2;
	float petal = 0.5 + 0.5 * cos(PETALS * turn);
	float rim = opened * (0.6 + 0.34 * petal * opened);
	float inside = 1.0 - smoothstep(rim * 0.7, rim, radius);
	float reach = radius / max(rim, 0.001);
	float arms = 0.5 + 0.5 * sin(3.0 * angle - clock * 1.6 + 8.0 * sqrt(reach));
	float throat = exp(-pow(radius / (0.15 * opened + 0.001), 2.0));
	vec3 edge = mix(GOLD, VIOLET, 0.5 + 0.5 * sin(angle * 2.0 + clock * 0.4));
	vec3 body = mix(WHITE, tint, smoothstep(0.05, 0.6, reach));
	vec3 color = mix(body, edge * 1.35, smoothstep(0.45, 0.95, reach));
	float light = inside * (0.3 + 0.7 * arms) + throat * 1.3;
	light *= smoothstep(0.0, 0.12, bloom);
	ALBEDO = linear_of(color) * light * 1.05 / max(exposure, 0.001);
	ALPHA = clamp(light, 0.0, 1.0);
}

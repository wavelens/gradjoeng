// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// A fleet host as a moon: a sphere-shaded billboard with a surface that turns, bowl craters with
// lit rims (the surface height bends the normal), two kinds of world by the seed's upper half
// (a rocky, heavily cratered moon; an icy one with long ridged cracks and few craters), a
// terminator at the allocated share (phase), the pool's colour in the soil and on the lit limb,
// dark when drained, red seams when down.
shader_type spatial;
// The console's own clock (seconds; it stands while the console is paused), in place of TIME.
global uniform float view_clock;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://src/shaders/billboard.gdshaderinc"
#include "res://src/shaders/noise.gdshaderinc"

uniform vec3 sun = vec3(0.0);
uniform float energy = 1.0;

varying vec4 tint;
varying float phase;
varying float cracked;
varying float dark;
varying float seed;
varying vec3 light;

float bayer(vec2 pixel) {
	int index = int(mod(pixel.x, 4.0)) + int(mod(pixel.y, 4.0)) * 4;
	float matrix[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (matrix[index] + 0.5) / 16.0;
}

void vertex() {
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	light = normalize((VIEW_MATRIX * vec4(sun, 1.0)).xyz - center);
	billboard(MODELVIEW_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	tint = COLOR;
	phase = INSTANCE_CUSTOM.x;
	cracked = INSTANCE_CUSTOM.y;
	dark = INSTANCE_CUSTOM.z;
	seed = INSTANCE_CUSTOM.w;
}

// The surface height at a point of the sphere: bowl craters with raised rims (rocky), or ridged
// cracks over a smooth shell (icy), plus a low rolling relief.
float relief(vec3 n, float icy, float salt) {
	float rolling = fbm3(n * 2.2 + salt * 17.0) - 0.5;
	float field = noise3(n * 7.0 + salt * 31.0);
	float bowl = smoothstep(0.58, 0.72, field);
	float rim = smoothstep(0.5, 0.58, field) * (1.0 - smoothstep(0.58, 0.66, field));
	float craters = rim * 0.6 - bowl * 0.8;
	float ridge = 1.0 - abs(noise3(n * 4.5 + salt * 53.0) * 2.0 - 1.0);
	float cracks = -smoothstep(0.86, 0.97, ridge) * 0.7;
	return rolling * 0.35 + mix(craters, cracks + craters * 0.15, icy);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0 || tint.a < bayer(FRAGCOORD.xy)) {
		discard;
	}
	float icy = step(0.5, seed);
	float salt = fract(seed * 2.0);
	vec3 normal = vec3(p.x, -p.y, sqrt(1.0 - r * r));
	// the surface turns about the moon's axis, each at its own pace
	float turn = view_clock * (0.08 + 0.12 * salt);
	float c = cos(turn);
	float s = sin(turn);
	vec3 n = vec3(normal.x * c - normal.z * s, normal.y, normal.x * s + normal.z * c);
	float height = relief(n, icy, salt);
	// the height bends the normal: rims catch the light, bowls fall into shadow
	vec3 bumped = normalize(normal + vec3(dFdx(height), -dFdy(height), 0.0) * 6.0);
	float lambert = dot(bumped, light);
	float band = lambert > 0.5 ? 1.0 : lambert > 0.15 ? 0.78 : lambert > -0.1 ? 0.5 : 0.3;
	// the lit fraction: the terminator is the projected ellipse of a sphere lit from the side
	float terminator = sqrt(max(1.0 - p.y * p.y, 0.0)) * cos(phase * 3.14159265);
	float lit = smoothstep(terminator - 0.03, terminator + 0.03, p.x);
	vec3 rock = mix(vec3(0.3, 0.3, 0.36), vec3(0.6, 0.6, 0.66), fbm3(n * 3.0 + salt * 17.0));
	vec3 ice = mix(vec3(0.62, 0.7, 0.8), vec3(0.88, 0.93, 1.0), fbm3(n * 2.4 + salt * 23.0));
	vec3 soil = mix(rock, ice, icy);
	soil *= 1.0 + height * 0.8;
	float bowl = smoothstep(0.58, 0.72, noise3(n * 7.0 + salt * 31.0));
	soil *= 1.0 - 0.3 * bowl * (1.0 - icy);
	vec3 surface = mix(soil, tint.rgb, mix(0.45, 0.3, icy)) * band;
	vec3 color = mix(soil * 0.1, surface, lit);
	color = mix(color, vec3(0.05, 0.05, 0.07) + soil * 0.08, dark);
	if (cracked > 0.5) {
		float seam = abs(p.y - 0.35 * sin(p.x * 6.0 + seed * 20.0)) + abs(p.x * 0.25 - 0.2 * sin(p.y * 9.0 + seed * 7.0)) * 0.6;
		float crack = 1.0 - smoothstep(0.04, 0.09, seam);
		color = mix(color, vec3(0.9, 0.18, 0.22), crack * (0.6 + 0.4 * sin(view_clock * 3.0)));
	}
	// the lit limb glows in the pool's colour, a thin atmosphere
	color += tint.rgb * pow(1.0 - normal.z, 3.0) * 0.55 * lit * (1.0 - dark);
	ALBEDO = color * energy;
}

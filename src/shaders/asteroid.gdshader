// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

shader_type spatial;
// The console's own clock (seconds; it stands while the console is paused), in place of TIME.
global uniform float view_clock;
render_mode unshaded, shadows_disabled;

#include "res://src/shaders/noise.gdshaderinc"

const vec3 SUNLIGHT = vec3(1.0, 0.86, 0.72);
const vec3 AMBIENT = vec3(0.06, 0.07, 0.09);
const vec3 BASALT = vec3(0.1, 0.085, 0.075);
const vec3 DUST = vec3(0.27, 0.22, 0.18);
const float SLOPE_STEP = 0.02;

uniform vec3 sun = vec3(0.0);
uniform float energy = 1.0;

varying vec3 direction;
varying vec3 light;
varying mat3 turned;
varying float seed;
varying float heat;
varying float offline;

float craters(vec3 p) {
	vec3 cell = floor(p);
	float depth = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 at = cell + vec3(float(x), float(y), float(z));
				float size = 0.25 + 0.35 * hash13(at + 7.0);
				float edge = length(p - at - hash33(at)) / size;
				float bowl = min(edge * edge, 1.0) - 1.0;
				float rim = 0.35 * exp(-25.0 * (edge - 1.0) * (edge - 1.0));
				depth += (bowl + rim) * size;
			}
		}
	}
	return depth;
}

float height(vec3 d) {
	vec3 origin = d + seed * 23.0;
	float shape = (fbm3(origin * 1.3) - 0.48) * 1.3;
	return 1.0 + shape + craters(origin * 1.7) * 0.24 + craters(origin * 4.1) * 0.08;
}

vec3 surface(vec3 d) {
	return d * height(d);
}

void vertex() {
	seed = INSTANCE_CUSTOM.x;
	heat = INSTANCE_CUSTOM.y;
	offline = INSTANCE_CUSTOM.z;
	direction = normalize(VERTEX);
	VERTEX = surface(direction) * 0.5;
	light = normalize(sun - MODEL_MATRIX[3].xyz);
	turned = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec3 d = normalize(direction);
	vec3 along = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 across = cross(d, along);
	vec3 here = surface(d);
	vec3 normal = normalize(cross(surface(normalize(d + along * SLOPE_STEP)) - here, surface(normalize(d + across * SLOPE_STEP)) - here));
	normal *= sign(dot(normal, d));
	float lambert = max(dot(normalize(turned * normal), light), 0.0);
	float grain = fbm3((d + seed) * 9.0);
	vec3 rock = mix(BASALT, DUST, smoothstep(0.35, 0.65, grain)) * (0.7 + 0.3 * smoothstep(0.7, 1.1, length(here)));
	vec3 color = rock * (SUNLIGHT * 1.3 * lambert + AMBIENT * (1.5 + heat));
	color = mix(color, vec3(dot(color, vec3(0.299, 0.587, 0.114))), offline);
	color *= 1.0 - 0.6 * offline * step(0.8, hash13(vec3(floor(FRAGCOORD.y / 3.0), floor(view_clock * 24.0), 3.0)));
	ALBEDO = color * energy;
}

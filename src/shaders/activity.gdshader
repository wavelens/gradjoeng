// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// A fleet host's activity ring: a solid camera-facing ring around its moon (no glow), split into
// arcs clockwise from the top, one colour per state the host is in (building, running, fetching,
// copying, uploading, waiting, idle, draining, down, failed: FleetMoons.ACTIVITY_ORDER, the
// colours FleetMoons.ACTIVITY_COLORS), each arc as long as the host's share in that state, a dark
// seam between arcs (SEAM_PIXELS wide on screen, with a one-pixel edge: sharp at every zoom);
// inside it a thin ring in the pool's colour; a state change bursts the pool's colour over the
// ring. Instance colour: the pool's colour, alpha the moon's. The shares come
// from `facts`, a texture with a row of bytes per instance (row INSTANCE_ID: the ten shares,
// then the flash, see FleetMoons.pack_activity and ActivityBatch), not from the instance custom
// data, which the Compatibility renderer keeps as half floats. `exposure` is the scene's tonemap
// exposure: the ring is drawn at the palette's strength after it, so the tonemapper and the glow
// leave its colours alone. `flatness` mutes the colours for the flat view.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://src/shaders/billboard.gdshaderinc"

uniform float energy = 1.0;
uniform float flatness = 0.0;
uniform float exposure = 1.0;
uniform sampler2D facts : filter_nearest, repeat_disable;

const int STATES = 10;
// the dark seam between two arcs, in screen pixels (its edge one pixel more each side)
const float SEAM_PIXELS = 2.0;
const int DRAIN = 7;
const float HATCH = 40.0;
const vec3 COLORS[STATES] = vec3[](
	vec3(0.235, 0.588, 1.0),    // building
	vec3(0.196, 0.941, 0.471),  // running
	vec3(1.0, 0.627, 0.235),    // fetching
	vec3(0.753, 0.314, 1.0),    // copying
	vec3(1.0, 0.549, 0.863),    // uploading
	vec3(0.541, 0.580, 0.784),  // waiting
	vec3(0.243, 0.275, 0.388),  // idle
	vec3(0.847, 0.941, 0.125),  // drain (hatched, see HATCH)
	vec3(1.0, 0.196, 0.314),    // down
	vec3(1.0, 0.196, 0.314)     // failed
);

varying vec4 tint;
varying flat float row;

void vertex() {
	billboard(MODELVIEW_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	tint = COLOR;
	row = float(INSTANCE_ID);
}

// The palette's colours are sRGB; the Forward+ and Mobile renderers take ALBEDO as linear and
// encode the output, so they get the linear values; the Compatibility renderer shows ALBEDO as it is.
vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	// the instance's row of facts: the ten shares as bytes, then the flash
	int line = int(row + 0.5);
	vec4 a = texelFetch(facts, ivec2(0, line), 0) * 255.0;
	vec4 b = texelFetch(facts, ivec2(1, line), 0) * 255.0;
	vec4 c = texelFetch(facts, ivec2(2, line), 0) * 255.0;
	float shares[STATES];
	shares[0] = a.x; shares[1] = a.y; shares[2] = a.z; shares[3] = a.w;
	shares[4] = b.x; shares[5] = b.y; shares[6] = b.z; shares[7] = b.w;
	shares[8] = c.x; shares[9] = c.y;
	float flash = c.z / 255.0;
	float total = 0.0;
	int arcs = 0;
	for (int i = 0; i < STATES; i++) {
		total += shares[i];
		arcs += shares[i] > 0.0 ? 1 : 0;
	}
	if (total <= 0.0) {
		shares[6] = 1.0;
		total = 1.0;
		arcs = 1;
	}
	// clockwise from the top, 0..1 around the ring (the quad's v runs down the screen)
	float turn = fract(0.25 + atan(p.y, p.x) / TAU);
	float along = turn * total;
	vec3 hue = COLORS[6];
	float seam = 1.0;
	float px = fwidth(r);
	// one pixel along the ring, in the same units as `along`: the ring's radius in pixels is
	// r / px, so a pixel is 1 / (TAU * r / px) of a turn; the seam is SEAM_PIXELS wide with a
	// one-pixel edge, sharp at every zoom (never a share of the circumference)
	float pixel = total * px / max(TAU * r, 1e-4);
	float cumulative = 0.0;
	for (int i = 0; i < STATES; i++) {
		if (shares[i] <= 0.0) {
			continue;
		}
		float lo = cumulative;
		float hi = cumulative + shares[i];
		if (along >= lo && along < hi) {
			hue = COLORS[i];
			if (i == DRAIN) {
				// draining is hatched: dashes round the ring, so it reads apart from every solid state
				hue *= mix(0.3, 1.0, step(0.5, fract(turn * HATCH)));
			}
			if (arcs > 1) {
				float to_edge = min(along - lo, hi - along);
				seam = smoothstep(SEAM_PIXELS * 0.5 * pixel, (SEAM_PIXELS * 0.5 + 1.0) * pixel, to_edge);
			}
		}
		cumulative = hi;
	}
	// the band: solid between 0.70 and 0.95 of the sprite, soft at its edges
	float band = smoothstep(0.70 - px, 0.70 + px, r) * (1.0 - smoothstep(0.95 - px, 0.95 + px, r));
	// the inner ring: thin, in the pool's colour
	float inner = smoothstep(0.56 - px, 0.56 + px, r) * (1.0 - smoothstep(0.605 - px, 0.605 + px, r));
	// the burst: the pool's colour washing over the ring as the host's state changed
	float burst = flash * smoothstep(0.45, 0.8, r) * (1.0 - smoothstep(0.92, 1.0, r));
	vec3 muted = mix(hue, vec3(dot(hue, vec3(0.3, 0.59, 0.11))), 0.45) * 0.85;
	vec3 arc = mix(hue, muted, flatness) * (0.35 + 0.65 * seam);
	vec3 color = arc * band + tint.rgb * (inner * 0.8 + burst * 1.6) * (1.0 - band * 0.5);
	float alpha = clamp(band * 0.92 + inner * 0.7 + burst, 0.0, 1.0) * tint.a;
	// capped at the palette's strength: nothing of the ring crosses the glow's threshold
	color = clamp(color, 0.0, 1.0);
	vec3 shown = OUTPUT_IS_SRGB ? color : srgb_to_linear(color);
	ALBEDO = shown * energy / max(exposure, 0.001);
	ALPHA = alpha;
}

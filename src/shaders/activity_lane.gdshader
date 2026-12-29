// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// An activity link's lane (an evaluation to a fleet host building for it): a camera-facing
// segment of RibbonBatch whose width is in screen pixels (the instance's width from and to, so a
// far host gets a thin line and not a beam), dashed by the periods counted along it (the lane's
// `along` runs 0..length/period: `fill` of each period is a dash, the rest a gap, `offset` the
// phase in periods, so the dashes march toward the host as it grows), or solid when the instance
// says so (model[3].y, the guide under the dashes). The colour reaches the screen at the
// palette's strength: divided by the scene's tonemap `exposure`, sRGB to linear where the
// renderer expects linear output, capped under the glow's threshold, blended (not added), so no
// lane blooms.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float exposure = 1.0;
uniform float offset = 0.0;
uniform float fill = 0.5;

varying float solid;

void vertex() {
	vec3 from = MODEL_MATRIX[0].xyz;
	vec3 to = MODEL_MATRIX[1].xyz;
	float t = UV.x;
	vec3 at = mix(from, to, t);
	// world units per screen pixel at this depth (a perspective camera: the projection's y scale)
	float depth = max(-(VIEW_MATRIX * vec4(at, 1.0)).z, 0.001);
	float per_pixel = 2.0 * depth / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float width = mix(MODEL_MATRIX[2].x, MODEL_MATRIX[2].y, t) * per_pixel;
	vec3 side = normalize(cross(to - from, INV_VIEW_MATRIX[3].xyz - from));
	at += side * (UV.y - 0.5) * width;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	UV.x = mix(MODEL_MATRIX[2].z, MODEL_MATRIX[3].x, t);
	COLOR = mix(COLOR, INSTANCE_CUSTOM, t);
	solid = MODEL_MATRIX[3].y;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	float on = 1.0;
	if (solid < 0.5) {
		float f = fract(UV.x - offset);
		float aa = fwidth(UV.x);
		on = smoothstep(0.0, aa, f) * (1.0 - smoothstep(fill - aa, fill, f));
	}
	vec3 color = clamp(COLOR.rgb, 0.0, 1.0);
	vec3 shown = OUTPUT_IS_SRGB ? color : srgb_to_linear(color);
	ALBEDO = shown / max(exposure, 0.001);
	ALPHA = COLOR.a * on;
}

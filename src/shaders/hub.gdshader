// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// Camera-facing segments drawn over the scene instead of added to it: a line of this batch
// covers what is under it (the streaks and rings that add up to white round a busy sun), so
// it reads in its own colour there. COLOR.rgb is the colour as it should show, COLOR.a how
// much of what is under it the line covers; `exposure` is the show's, divided out.

shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

#include "res://src/shaders/segment.gdshaderinc"

uniform float exposure = 1.0;

void vertex() {
	segment(UV, COLOR, POSITION, MODEL_MATRIX, INSTANCE_CUSTOM, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX);
}

void fragment() {
	ALBEDO = COLOR.rgb / exposure;
	ALPHA = COLOR.a;
}

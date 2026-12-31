// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// The sky's body, shared by its two shaders: sky.gdshader (nothing in it moves) and
// sky_twinkle.gdshader (defines SKY_TWINKLE: the bright stars breathe with TIME). They are two
// shaders because a sky that reads TIME is drawn again into its reflection map every frame; the
// still one is drawn into it once.

#include "res://src/shaders/noise.gdshaderinc"

// 0 the celestial sky (a tinted deep base, a galactic band with dust lanes, two nebulae, a star
// field), 1 the classic sky (the grey-blue band and its stars, as it always was), 2 one plain colour.
uniform int look = 0;

// The classic sky's own lights.
uniform float star_light = 0.4;
uniform float galaxy_light = 0.035;
uniform vec3 galactic_pole = vec3(0.35, 0.8, 0.45);

// The celestial sky's colours, linear and already divided by the scene's exposure (SkyLook).
uniform vec3 base_tint = vec3(0.0011, 0.0008, 0.0062);
uniform vec3 nebula_tint = vec3(0.022, 0.008, 0.11);
uniform vec3 edge_tint = vec3(0.09, 0.008, 0.06);
uniform vec3 band_tint = vec3(0.05, 0.06, 0.13);
uniform vec3 star_tint = vec3(1.0);
uniform float nebula_gain = 1.0;
uniform float band_gain = 1.0;
uniform float star_density = 1.0;
uniform float star_gain = 1.0;
// How far the bright stars breathe (0 none); only the twinkling shader reads it.
uniform float twinkle = 0.0;

// Where the two nebulae stand, and how wide (the cosine of their half-angle).
// The celestial band's pole: the band crosses the resting view from corner to corner.
const vec3 BAND_POLE = vec3(0.55, 0.62, -0.56);
const vec3 NEBULA_A = vec3(0.4, -0.38, -0.95);
const vec3 NEBULA_B = vec3(-0.7, 0.3, -0.65);
const float NEBULA_A_REACH = 0.915;
const float NEBULA_B_REACH = 0.95;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yxz + 19.19);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec3 stars(vec3 direction, float crowding) {
	vec3 light = vec3(0.0);
	for (int layer = 0; layer < 3; layer++) {
		float density = 110.0 + 130.0 * float(layer);
		vec3 cell = floor(direction * density);
		vec3 seed = hash3(cell + float(layer) * 31.7);
		if (seed.x < 0.993 - crowding * 0.012) {
			continue;
		}
		vec3 star = (cell + 0.5 + (seed - 0.5) * 0.6) / density;
		float spread = length(direction - normalize(star)) * density;
		float brightness = pow(seed.y, 10.0) * 2.0 + 0.08;
		vec3 tint = mix(vec3(0.65, 0.75, 1.0), vec3(1.0, 0.85, 0.65), seed.z);
		light += tint * brightness * exp(-spread * spread * 120.0);
	}
	return light;
}

vec3 classic(vec3 direction) {
	float band = exp(-pow(dot(direction, normalize(galactic_pole)), 2.0) * 14.0);
	float dust = fbm3(direction * 3.0 + 7.0);
	float lanes = smoothstep(0.45, 0.7, fbm3(direction * 9.0));
	vec3 galaxy = mix(vec3(0.55, 0.6, 0.8), vec3(1.0, 0.82, 0.62), dust) * band * dust * (1.0 - 0.7 * lanes);
	return stars(direction, band) * star_light + galaxy * galaxy_light;
}

// Four octaves, 0..1.
float clouds(vec3 p) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += amplitude * noise3(p);
		p = p * 2.03 + 11.7;
		amplitude *= 0.5;
	}
	return sum / 0.9375;
}

// The star field: two layers of small sharp stars, most of them faint, and a sparse layer of
// bright ones with a colour temperature each. A star is a point a pixel or so wide, never a disc.
vec3 star_field(vec3 direction, float crowding) {
	vec3 light = vec3(0.0);
	for (int layer = 0; layer < 3; layer++) {
		float density = layer == 0 ? 250.0 : (layer == 1 ? 140.0 : 64.0);
		float share = (layer == 0 ? 0.02 : (layer == 1 ? 0.008 : 0.0035)) * star_density * (1.0 + 1.4 * crowding);
		vec3 cell = floor(direction * density);
		vec3 seed = hash33(cell + float(layer) * 31.7);
		if (seed.x > share) {
			continue;
		}
		vec3 at = (cell + 0.5 + (seed.zxy - 0.5) * 0.56) / density;
		float spread = length(direction - normalize(at)) * density;
		float rank = fract(seed.y * 41.3);
		float heat = fract(seed.z * 17.9);
		float sharp = layer == 0 ? 26.0 : (layer == 1 ? 70.0 : 150.0);
		float brightness = layer == 2 ? 0.14 + 0.45 * pow(rank, 3.0) : 0.012 + (layer == 1 ? 0.14 : 0.07) * pow(rank, 5.0);
#ifdef SKY_TWINKLE
		if (layer == 2) {
			brightness *= 1.0 + twinkle * sin(TIME * (0.45 + 1.2 * heat) + rank * 6.2832);
		}
#endif
		vec3 tint = heat < 0.5 ? mix(vec3(0.62, 0.74, 1.0), vec3(1.0, 0.97, 0.93), heat * 2.0) : mix(vec3(1.0, 0.97, 0.93), vec3(1.0, 0.72, 0.48), (heat - 0.5) * 2.0);
		light += tint * brightness * exp(-spread * spread * sharp);
	}
	return light * star_tint;
}

// One nebula: a soft patch round `centre`, its body in the nebula's colour where the warped
// cloud is thick, bright filaments in the edge colour along the cloud's ridges near its rim.
vec3 nebula(vec3 direction, vec3 centre, float reach, float warp, vec3 shift) {
	float inside = smoothstep(reach, 1.0, dot(direction, normalize(centre)));
	if (inside <= 0.0) {
		return vec3(0.0);
	}
	float cloud = clouds(direction * 5.5 + shift + warp * 1.6);
	float body = smoothstep(0.42, 0.7, cloud);
	float ridge = pow(1.0 - abs(2.0 * clouds(direction * 7.0 + shift.zxy + cloud * 2.2) - 1.0), 14.0);
	float rim = inside * (1.0 - inside) * 4.0;
	return 0.15 * inside * body * nebula_tint + 0.26 * (0.3 * inside + 0.7 * rim) * ridge * edge_tint;
}

vec3 celestial(vec3 direction, bool with_stars) {
	float latitude = dot(direction, normalize(BAND_POLE));
	float band = exp(-latitude * latitude * 18.0);
	float core = exp(-latitude * latitude * 90.0);
	float wide = clouds(direction * 2.1 + 7.0);
	float fine = clouds(direction * 6.5 + wide * 1.9 + 19.0);
	vec3 color = base_tint * (0.6 + 0.4 * band + 0.55 * (wide - 0.5));
	float drift = smoothstep(0.3, 0.75, 0.55 * wide + 0.45 * fine);
	color += 0.1 * band_tint * band_gain * (band * (0.12 + 0.88 * drift) * 0.5 + core * 0.6 * (0.35 + 0.65 * fine));
	// The dust lanes: thin dark threads along the fine cloud's ridges, inside the band only.
	float lanes = smoothstep(0.8, 0.97, 1.0 - abs(2.0 * fine - 1.0)) * band * (0.4 + 0.6 * core);
	color *= 1.0 - 0.75 * min(lanes * band_gain, 1.0);
	color += nebula_gain * (nebula(direction, NEBULA_A, NEBULA_A_REACH, wide, vec3(3.0, 41.0, 13.0)) + 0.8 * nebula(direction, NEBULA_B, NEBULA_B_REACH, wide, vec3(57.0, 5.0, 29.0)));
	if (with_stars) {
		color += star_field(direction, band) * star_gain * (1.0 - 0.6 * lanes);
	}
	return color;
}

void sky() {
	if (look == 2) {
		COLOR = base_tint;
	} else if (look == 1) {
		COLOR = classic(EYEDIR);
	} else {
		vec3 color = celestial(EYEDIR, !AT_CUBEMAP_PASS);
		if (!AT_CUBEMAP_PASS) {
			// A still grain a fraction of a display step wide, so the slow gradients do not band.
			float grain = hash13(vec3(floor(SCREEN_UV * 2048.0), 3.0)) - 0.5;
			color *= 1.0 + 0.06 * grain;
		}
		COLOR = color;
	}
}

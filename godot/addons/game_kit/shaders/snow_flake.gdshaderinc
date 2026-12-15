// The title ship's snowflakes, shared by orbit_snow.gdshader and snow_fall.gdshader (and
// the hash by snow_sparkle.gdshader): tiny hexagons that tumble and now and then turn a
// face to the star (up and to the left) and flare, easing up into a hexagonal bokeh with a
// bright rim and a short horizontal streak, like a lens flare. Snow is slightly iridescent,
// like the hot light in the game's comic look: a faint thin-film tint in a few posterized
// pastel hue bands (`thin_film()`) that drift slowly with time and place, stronger as a
// flake flares, its bokeh rim running through the bands round the ring. When the star
// flares, its radiation front sweeps through the snow and warms it orange and gold, a
// little brighter, with a fading afterglow behind it (`flare_tint()`, fed by the ship
// script from scripts/ui/aurora.gd).
// A flake is drawn on a QUAD px square centred on its pixel.

#include "res://addons/game_kit/shaders/thin_film.gdshaderinc"

uniform float glint_sharpness = 34.0;          // higher = briefer flares
uniform float flare_share = 0.2;               // of the flakes that ever flare
uniform vec4 frost : source_color = vec4(0.875, 0.902, 0.937, 1.0);  // dfe6ef
uniform vec4 white : source_color = vec4(0.957, 0.957, 0.957, 1.0);  // f4f4f4
uniform vec4 ice : source_color = vec4(0.769, 0.984, 1.0, 1.0);      // c4fbff
uniform vec4 rose : source_color = vec4(1.0, 0.839, 0.878, 1.0);     // ffd6e0
uniform float iridescence = 0.07;              // the thin-film tint every flake carries
uniform float iridescence_glint = 0.12;        // more of it as a flake flares
uniform vec2 flare_sun = vec2(-10000.0);       // the flaring star, in this layer's px
uniform float flare_front = -1000.0;           // how far its radiation front has come (px)
uniform float flare_glow = 0.0;                // 0..1 the flare's strength right now
uniform float flare_band = 45.0;               // the front's half-width (px)
uniform vec2 sway = vec2(0.8, 2.6);            // how far a flake drifts side to side (px)
uniform vec2 sway_rate = vec2(0.35, 0.9);      // how fast (rad/s: a swing every 7 to 18 s)
uniform vec4 flare_orange : source_color = vec4(0.937, 0.49, 0.341, 1.0);  // ef7d57
uniform vec4 flare_gold : source_color = vec4(1.0, 0.804, 0.459, 1.0);     // ffcd75

const float QUAD = 11.0;

varying float v_size;                          // the flake's hexagon radius right now (px)
varying float v_glint;                         // 0..1 how much it's catching the light
varying vec4 v_color;
varying float v_hue;                           // where the flake is on the thin-film cycle

// 0..1 from `id` and stream `k` (a PCG integer hash: well spread for every index, where a
// sin() hash loses precision at large ones and bunches flakes up).
float rnd(int id, int k) {
	uint state = uint(id * 9 + k) * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

// 0..1 of a flake's glint at time t: it tumbles at its own rate (from h_rate, h_phase) and
// flares when a face turns to the star, more on the star's side of the ship (p: px from
// the ship's middle).
float glint(float t, float h_rate, float h_phase, vec2 p) {
	if (fract(h_rate * 7.13 + h_phase * 3.7) > flare_share) {
		return 0.0;
	}
	float tumble = sin(t * mix(0.35, 1.1, h_rate) + h_phase * TAU);
	float lit_side = clamp(0.75 - p.x / 360.0 - p.y / 160.0, 0.25, 1.0);
	return pow(max(tumble, 0.0), glint_sharpness) * lit_side;
}

// The thin-film phase of a flake: its own, drifting slowly with time and where it is.
float film_phase(float h, vec2 p, float t) {
	return h + t * 0.03 + (p.x + p.y * 1.7) * 0.004;
}

// How far a flake has drifted to the side at time t (px): a slow sine of its own, its
// reach and rate from h_reach and h_rate.
float drift(float t, float h_reach, float h_rate) {
	return sin(t * mix(sway_rate.x, sway_rate.y, h_rate) + h_reach * TAU * 3.0) * mix(sway.x, sway.y, h_reach);
}

// 0..1 of the flare's warmth at p: strongest on the radiation front as it passes, an
// afterglow behind it, nothing ahead of it or without a flare.
float flare_tint(vec2 p) {
	float d = length(p - flare_sun);
	float front = exp(-pow((d - flare_front) / flare_band, 2.0));
	float after = d < flare_front ? 0.35 * exp(-(flare_front - d) / 250.0) : 0.0;
	return clamp(flare_glow * (front + after), 0.0, 1.0);
}

// `col` warmed by `k` of the flare: toward orange, gold where it's strongest, keeping
// most of its brightness.
vec3 flare_warm(vec3 col, float k) {
	vec3 warm = mix(flare_orange.rgb, flare_gold.rgb, k) * max(dot(col, vec3(0.333)), 0.65) * 1.25;
	return mix(col, warm, k * 0.75);
}

// The flake's colour at this pixel of its quad (alpha 0: nothing here); `hue` its
// thin-film phase.
vec4 flake_pixel(vec2 uv, float r, float g, vec4 color, float hue) {
	vec2 q = floor(uv * QUAD) - floor(QUAD * 0.5);  // pixel offset from the flake's middle
	float hex = max(abs(q.y) / 0.866, abs(q.x) + abs(q.y) * 0.577);  // flat-topped hexagon
	float a = 0.0;
	vec3 col = color.rgb;
	if (q == vec2(0.0)) {
		a = 1.0;
	} else if (r >= 1.0 && hex <= r) {
		bool rim = hex > r - 1.0;
		a = rim ? 1.0 : 0.45;                      // bokeh: a bright rim, a dimmer fill
		if (rim && r >= 2.0) {                     // the rim runs through the film's bands
			col = iridesce(col, hue + atan(q.y, q.x) / TAU, 0.5);
		}
	}
	if (g > 0.45 && q.y == 0.0 && abs(q.x) > r) {  // the streak through a flaring flake
		float run = r + 1.0 + 3.0 * g;
		if (abs(q.x) <= run) {
			a = max(a, 0.7 * (1.0 - (abs(q.x) - r) / (run - r + 1.0)));
		}
	}
	return vec4(col, a * color.a);
}

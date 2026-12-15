shader_type canvas_item;
// Perspective-shift wipe (GlitchWipe): the screen tears into bands of mixed heights (4 to
// 32px) that sweep across from alternating sides. progress 0 = clear, 1 = fully covered.
//   - Ahead of each band's edge the picture underneath glitches: rows shoved sideways in
//     4px slices that jitter, colour channels split, harder the closer the edge.
//   - The edge is a jagged tear: a cyan front with a red fringe, ragged every 8px row,
//     with the odd spark.
//   - Just behind it the old picture dissolves through a chunky (2px) Bayer dither.
//   - Behind that the screen fills with dark corrupted data: blocky datamosh tiles,
//     strings of hex characters (mostly 0s and 1s, 2x size) drifting slowly sideways,
//     soft CRT scanlines, and now and then a bright streak racing along a band.
// Everything is snapped to the 640x360 pixel grid. It's kept chunky and slow on purpose:
// fine per-pixel flicker reads as TV static.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
// Reduce Flashing (Settings.reduce_flashing): 1 = the glitched picture holds still and the
// edge throws no sparks.
global uniform float calm_flashes;

const vec2 SIZE = vec2(640.0, 360.0);
const vec3 CYAN = vec3(0.0, 0.9, 1.0);
const vec3 RED = vec3(1.0, 0.0, 0.3);
const vec3 DARK = vec3(0.02, 0.025, 0.05);
// How far ahead of the edge the picture glitches, and how deep the dither dissolve is
// behind it (px).
const float GLITCH_ZONE = 72.0;
const float DISSOLVE = 22.0;
const float BAYER[16] = { 0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0 };
// A 3x5 pixel font for 0-9 and A-F: bit (row * 3 + column) set = pixel on, top left first.
const int GLYPHS[16] = { 31599, 29850, 29671, 31143, 18925, 31183, 31695, 9383, 31727, 31215, 23530, 15083, 25166, 15211, 29391, 4815 };
// The character strings: glyphs drawn at 2x (6x10px) in cells this big, rows of cells
// split into runs of RUN cells that each hold at most one string.
const vec2 CELL = vec2(8.0, 14.0);
const float RUN = 14.0;
const vec3 STRING_COLOR = vec3(0.07, 0.3, 0.36);
const vec3 CORRUPT_COLOR = vec3(0.36, 0.05, 0.14);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed * 7.13) * 43758.5453);
}

float bayer(vec2 px) {
	ivec2 cell = ivec2(mod(px, 4.0));
	return (BAYER[cell.x + cell.y * 4] + 0.5) / 16.0;
}

// The band a pixel row belongs to: rows come in 32px blocks, each split into bands of
// 4, 8, 16 or 32px (mostly the taller ones). Returns the band's id (its first row).
float band_of(float row) {
	float block = floor(row / 32.0);
	float pick = hash(vec2(block, 3.0));
	float height = pick < 0.08 ? 4.0 : (pick < 0.4 ? 8.0 : (pick < 0.78 ? 16.0 : 32.0));
	return block * 32.0 + floor(mod(row, 32.0) / height) * height;
}

// Strings of characters drifting sideways, each text row at its own slow speed and
// direction. Returns the colour to add (black where there's no character).
vec3 data_strings(vec2 px) {
	float row = floor(px.y / CELL.y);
	if (hash(vec2(row, 31.0)) > 0.6) {
		return vec3(0.0);  // an empty row
	}
	float speed = (6.0 + 16.0 * hash(vec2(row, 33.0))) * (mod(row, 2.0) < 1.0 ? 1.0 : -1.0);
	float x = px.x + floor(TIME * speed);  // (whole pixels: no shimmer)
	float col = floor(x / CELL.x);
	float run = floor(col / RUN);
	vec2 id = vec2(run, row);
	float start = floor(hash(id + 51.0) * 5.0);
	float count = 3.0 + floor(hash(id + 53.0) * 8.0);
	float at = mod(col, RUN) - start;
	if (hash(id + 55.0) > 0.55 || at < 0.0 || at >= count) {
		return vec3(0.0);
	}
	ivec2 dot = ivec2(floor(vec2(mod(x, CELL.x), mod(px.y, CELL.y)) / 2.0));
	if (dot.x > 2 || dot.y > 4) {
		return vec3(0.0);  // the gap between characters
	}
	// Mostly 0s and 1s; a few characters tick over to new ones now and then.
	float tick = hash(vec2(col, row + 57.0)) > 0.9 ? floor(TIME * 3.0) : 0.0;
	float pick = hash(vec2(col + tick * 13.0, row + 59.0));
	int glyph = pick < 0.65 ? (pick < 0.33 ? 0 : 1) : 2 + int(hash(vec2(col + tick, row + 61.0)) * 14.0);
	if (((GLYPHS[glyph] >> (dot.y * 3 + dot.x)) & 1) == 0) {
		return vec3(0.0);
	}
	vec3 tint = hash(id + 63.0) > 0.88 ? CORRUPT_COLOR : STRING_COLOR;
	// The character leading the way is brighter, like a cursor writing the string.
	bool lead = speed > 0.0 ? at == 0.0 : at == count - 1.0;
	return lead ? tint * 2.2 + vec3(0.05) : tint;
}

// The dark corrupted data that fills the covered screen.
vec3 data_fill(vec2 px, float band) {
	vec3 col = DARK;
	// Datamosh: 16x8 tiles in slightly different dark tones, each band's row of tiles
	// slid sideways a little.
	vec2 tile = floor((px + vec2(hash(vec2(band, 9.0)) * 16.0, 0.0)) / vec2(16.0, 8.0));
	float tone = hash(tile);
	if (tone > 0.75) {
		col += vec3(0.03, 0.018, 0.065) * tone;
	} else if (tone < 0.08) {
		col += vec3(0.0, 0.035, 0.05);
	}
	col += data_strings(px);
	// Soft CRT scanlines.
	if (mod(px.y, 2.0) > 0.5) {
		col *= 0.8;
	}
	// Now and then a bright streak of data races along a band.
	if (hash(vec2(band, 21.0)) > 0.86 && abs(px.y - band) < 0.5) {
		float head = fract(TIME * 1.6 + hash(vec2(band, 5.0))) * (SIZE.x + 120.0) - 60.0;
		float behind = head - px.x;
		if (behind > 0.0 && behind < 60.0) {
			col = mix(col, hash(vec2(band, 2.0)) > 0.5 ? CYAN : RED, 0.9 * (1.0 - behind / 60.0));
		}
	}
	return col;
}

// The picture under the wipe, glitched by `strength` (0..1): rows shoved sideways in
// slices that jitter, colour channels pulled apart.
vec3 glitched_picture(vec2 px, float band, float strength) {
	float slice = floor(px.y / 4.0);
	float jitter = calm_flashes > 0.5 ? 0.0 : floor(TIME * 12.0);
	float shove = (hash(vec2(slice, jitter)) - 0.5) * 12.0 * strength * strength;
	shove += (hash(vec2(band, jitter + 3.0)) - 0.5) * 6.0 * strength;
	float split = floor(2.0 + 3.0 * strength);
	vec2 at = (px + vec2(floor(shove), 0.0) + 0.5) / SIZE;
	vec2 step_uv = vec2(split / SIZE.x, 0.0);
	return vec3(texture(screen, at + step_uv).r, texture(screen, at).g, texture(screen, at - step_uv).b);
}

void fragment() {
	vec2 px = floor(UV * SIZE);
	float band = band_of(px.y);
	// Each band starts a little earlier or later than its neighbours, from its own side.
	float reach = (progress * 1.45 - hash(vec2(band, 1.0)) * 0.45) * SIZE.x;
	float along = hash(vec2(band, 17.0)) > 0.5 ? px.x : SIZE.x - 1.0 - px.x;
	// A ragged edge: every 8px row of the band tears a little differently.
	reach += floor((hash(vec2(band + floor(px.y / 8.0), 11.0)) - 0.5) * 6.0);
	float behind = reach - along;  // > 0: covered, this many px behind the edge
	if (progress <= 0.0) {
		COLOR = vec4(0.0);
	} else if (behind > DISSOLVE + 6.0) {
		COLOR = vec4(data_fill(px, band), 1.0);
	} else if (behind > 6.0) {
		// The old picture breaks up through a chunky dither into the data.
		float keep = 1.0 - (behind - 6.0) / DISSOLVE;
		vec3 col = bayer(floor(px / 2.0)) < keep * 0.85 ? glitched_picture(px, band, 1.0) * 0.55 : data_fill(px, band);
		COLOR = vec4(col, 1.0);
	} else if (behind > 3.0) {
		COLOR = vec4(RED, 1.0);
	} else if (behind > 0.0) {
		vec3 edge = CYAN;
		if (calm_flashes < 0.5 && hash(floor(px / 2.0) + floor(TIME * 12.0)) > 0.97) {
			edge = vec3(0.9, 1.0, 1.0);  // a spark
		}
		COLOR = vec4(edge, 1.0);
	} else if (-behind < GLITCH_ZONE) {
		float strength = (1.0 - (-behind) / GLITCH_ZONE) * clamp(progress * 4.0, 0.0, 1.0);
		COLOR = vec4(glitched_picture(px, band, strength), 1.0);
	} else {
		COLOR = vec4(0.0);
	}
}

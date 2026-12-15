shader_type canvas_item;
// Glitch look for viruses: sliced rows that jump sideways, red/cyan colour
// split around the silhouette, and a white flash when hit. `color_filter` recolours
// it toward a colour, keeping its light and shade (elemental packets: rgb = the colour,
// a = how much). `outline_color` draws a glowing border round the silhouette instead,
// leaving the sprite's own colours alone (elemental viruses: rgb = the colour, a = how
// strong); it breathes slowly and moves with the glitch's sliced rows. The border is
// textured, not flat: a fixed grain per pixel, dimmer odd rows (scanlines) and a soft
// bright band sweeping down it. With `outline_color2` set too, the border is an anaglyph
// (plain viruses: the red/cyan of old 3D glasses): `outline_color` on the silhouette's
// left edges, `outline_color2` on its right ones, with a broken second pixel of each
// ghosting further out on some rows; round the tops and bottoms the one fades into the other
// over `outline_fade` of the border's facing (outline_lean.gdshaderinc), the two mixed pixel
// by pixel through an ordered dither (never a hard switch), the fade's middle drifting slowly
// over `outline_shift_period`, and the rows the glitch has just shoved sideways swap sides.

#include "res://addons/game_kit/shaders/outline_lean.gdshaderinc"

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
// Reduce Flashing (Settings.reduce_flashing): 1 = the glitch jumps rarely and slowly and
// the hit flash is dimmer.
global uniform float calm_flashes;
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.5;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float glitch_fps = 12.0;
uniform vec4 color_filter = vec4(0.0);
uniform vec4 outline_color = vec4(0.0);
// Seconds per breath of the outline's glow.
uniform float outline_period = 1.6;
uniform vec4 outline_color2 = vec4(0.0);
// Seconds per drift of an anaglyph border's dithered tops and bottoms (more of one
// colour, then the other).
uniform float outline_shift_period = 2.4;
// How far round (the border's facing: 1 a left edge, -1 a right one) the first colour fades
// into the second, and how far the drift moves the fade's middle.
uniform float outline_fade : hint_range(0.05, 1.0) = 0.85;
uniform float outline_drift_reach : hint_range(0.0, 1.0) = 0.35;
// Seconds for the bright band to sweep down the border (and how far apart the bands are,
// in sprite pixels).
uniform float outline_sweep_period = 2.4;
uniform float outline_sweep_gap = 48.0;

varying vec4 modulate_color;

const float BAYER[16] = float[16](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0);

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

// 0 = the first outline colour, 1 = the second: two slow waves, eased so the dither
// dwells on a colour and crosses over, never evenly and never a blink.
float outline_drift(float period, float phase) {
	float wave = 0.5 + 0.35 * sin(game_time * TAU / period + phase)
			+ 0.15 * sin(game_time * TAU / (period * 0.45) + phase * 2.0);
	return smoothstep(0.2, 0.8, wave);
}

void vertex() {
	modulate_color = COLOR;
}

void fragment() {
	vec2 texel = TEXTURE_PIXEL_SIZE;
	float glitch = glitch_strength * mix(1.0, 0.2, calm_flashes);
	float t = floor(game_time * glitch_fps * mix(1.0, 0.25, calm_flashes)) + seed;

	// Shift 2-pixel-tall horizontal slices left or right by whole pixels.
	float slice = floor(UV.y / texel.y / 2.0);
	vec2 uv = UV;
	float shoved = 0.0;
	if (rand(vec2(slice, t)) > 1.0 - 0.3 * glitch) {
		uv.x += (floor(rand(vec2(t, slice)) * 3.0) - 1.0) * texel.x;
		shoved = 1.0;
	}
	vec4 col = texture(TEXTURE, uv);

	// The outline: transparent pixels touching the body, full where they touch it
	// side-on, fainter where only a corner does (a soft edge). Frames are padded, so a
	// one-pixel ring never reaches into the next frame. `lean` says which side the body
	// is on, smoothly round the silhouette: 1 to the right (a left edge), -1 to the left (a
	// right edge), 0 above or below (OUTLINE_LEAN()).
	float edge = 0.0;
	float lean = 0.0;
	if (outline_color.a > 0.0 && col.a < 0.5) {
		float r = texture(TEXTURE, uv + vec2(texel.x, 0.0)).a;
		float l = texture(TEXTURE, uv - vec2(texel.x, 0.0)).a;
		float ur = texture(TEXTURE, uv + vec2(texel.x, -texel.y)).a;
		float dr = texture(TEXTURE, uv + texel).a;
		float ul = texture(TEXTURE, uv - texel).a;
		float dl = texture(TEXTURE, uv + vec2(-texel.x, texel.y)).a;
		float side = max(max(r, l), max(texture(TEXTURE, uv + vec2(0.0, texel.y)).a,
				texture(TEXTURE, uv - vec2(0.0, texel.y)).a));
		float corner = max(max(ur, dr), max(ul, dl));
		edge = max(step(0.5, side), step(0.5, corner) * 0.55);
		if (outline_color2.a > 0.0 && edge > 0.0) {  // (only the border's pixels: it reads 24)
			OUTLINE_LEAN(TEXTURE, uv, texel, lean)
		}
	}
	// Left and right on screen, not in the sheet: a sprite flipped to face the other way
	// runs its UVs backwards, and the red must stay on the left like the glasses' lens.
	float screen_x = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	lean *= screen_x;

	// The border's texture, locked to the sprite's pixels: a fixed grain, dimmer odd rows,
	// and a soft band of light sweeping down (eased in and out, never a blink).
	vec2 px = floor(uv / texel);
	float grain = 0.78 + 0.22 * rand(px + vec2(seed, 7.0));
	float scan = mix(1.0, 0.8, mod(px.y, 2.0));
	float sweep_at = mod(px.y - game_time * outline_sweep_gap / outline_sweep_period + seed * 13.0, outline_sweep_gap);
	float sweep = 1.0 + 0.35 * (1.0 - smoothstep(0.0, 5.0, abs(sweep_at - outline_sweep_gap * 0.5)));
	float texture_light = grain * scan * sweep;
	bool anaglyph = outline_color.a > 0.0 && outline_color2.a > 0.0;

	// Colour split: draw red/cyan ghosts in the transparent pixels next to the body.
	float split_on = step(1.0 - 0.5 * glitch, rand(vec2(t, seed + 3.1)));
	vec2 split = vec2(texel.x * split_on, 0.0);
	if (edge > 0.0) {
		// A slow breath, never a blink: 75% to 100% bright, up to 15% whiter at the top.
		float breath = 0.875 + 0.125 * sin(game_time * TAU / outline_period + seed);
		vec3 base = outline_color.rgb;
		if (anaglyph) {
			// The first colour on left edges, the second on right ones, fading into each other
			// round the tops and bottoms, mixed pixel by pixel through an ordered dither; the
			// drift moves the fade's middle only; a shoved row swaps sides.
			float other = smoothstep(outline_fade, -outline_fade, lean);
			if (other > 0.0 && other < 1.0) {
				float drift = outline_drift(outline_shift_period, seed) - 0.5;
				float share = clamp(other + drift * outline_drift_reach * (1.0 - abs(other * 2.0 - 1.0)), 0.0, 1.0);
				ivec2 cell = ivec2(mod(px, 4.0));
				other = step((BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0, share);
			}
			base = mix(outline_color.rgb, outline_color2.rgb, abs(shoved - other));
		}
		vec3 glow = mix(base, vec3(1.0), (breath - 0.75) * 0.6);
		col = vec4(glow * breath * texture_light, edge * outline_color.a);
	} else if (col.a < 0.5) {
		if (texture(TEXTURE, uv + split).a > 0.5) {
			col = vec4(1.0, 0.0, 0.3, 0.75);
		} else if (texture(TEXTURE, uv - split).a > 0.5) {
			col = vec4(0.0, 0.9, 1.0, 0.75);
		} else if (anaglyph && rand(vec2(floor(px.y / 2.0), floor(game_time / 1.5) + seed)) > 0.45) {
			// The anaglyph's ghost: a faint second pixel out on some rows (they change every
			// second and a half), the first colour left of the body, the second right of it.
			vec2 two = vec2(texel.x * 2.0 * screen_x, 0.0);
			float ghost = 0.35 * outline_color.a * texture_light;
			if (texture(TEXTURE, uv + two).a > 0.5) {
				col = vec4(outline_color.rgb, ghost);
			} else if (texture(TEXTURE, uv - two).a > 0.5) {
				col = vec4(outline_color2.rgb, ghost);
			}
		}
	}

	float shade = dot(col.rgb, vec3(0.3, 0.59, 0.11));
	col.rgb = mix(col.rgb, color_filter.rgb * (0.4 + shade * 1.6), color_filter.a);
	col.rgb = mix(col.rgb, vec3(1.0), flash * mix(1.0, 0.35, calm_flashes));
	COLOR = col * modulate_color;
}

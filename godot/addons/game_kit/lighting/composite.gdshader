shader_type canvas_item;
// Lights the world (see lighting.gd), comic-book style. Drawn over the camera view at
// z 1, it reads the world drawn below it (the screen texture) and paints it lit:
//   - The light is read from the lightmap smooth (the light buffer is smoothed, then read
//     filtered), so pools of light have clean curved edges; or, with `light_pixel` over 1,
//     in light pixels: blocks of that many world pixels, locked to the world (the light
//     buffer is too), for a chunkier look.
//   - It's cut into a few flat tones (cel shading): SHADOW, MID, LIT and a HOT core, by
//     how much light falls there. Where one tone gives way to the next, Ben-Day halftone
//     dots (a 45 degree dot screen, also locked to the world) mix the two.
//   - Shadow is an inky, saturated version of the ambient colour rather than grey murk,
//     and flattens the colours under it a little; lit tones carry their light's colour,
//     strengthened, and make the colours under them more vivid; the hot core of strong
//     light brightens and shimmers with glitchy, iridescent rainbow colours.
//   - Pools of light are inked: a line `ink_width` pixels wide runs round the edge of the
//     lit tones (on their side, found by looking at the neighbouring world pixels, so it
//     follows the tone's edge however smooth or chunky the light is), with the halftone
//     dots falling off outside it. Deep shadow can be hatched with diagonal lines, as a
//     comic is.
//   - Contact shadows: the floor darkens toward walls, racks and platforms (the SDF of
//     the occluders), and a vignette darkens the view's edges, both in fine printed dots.
// Things drawn above it (z >= 1 after it: projectiles, strikes, sparks, prompts, numbers)
// stay as drawn, so the action always reads.
// Unlit world: things that are their own light and lie behind everything (Recursheol's
// abyss and what drifts in it: Lighting.draw_unlit()) are drawn again on their own into
// the unlit view; a world pixel that matches it there is one of them, uncovered, and is
// shown as drawn. Anything drawn over them (an actor, a platform) doesn't match and is lit
// as usual, so their light never shows through what stands in front of them. (Alpha
// can't mark them: Godot's copy into the screen texture sets every alpha to 1.)

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
// Settings > Accessibility > High Brightness (1 on): dark colours lift and the shadow tone
// shows the world nearly as drawn, so dark corners stay readable; the light keeps its tones.
global uniform float high_brightness;
const float BRIGHT_LIFT = 0.35;
const float BRIGHT_SHADOW = 0.8;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
// The unlit view (lighting.gd's `_unlit_view`: the screen's size, drawing only the unlit
// things, see-through elsewhere) and whether there's anything in it.
uniform sampler2D unlit_view : repeat_disable, filter_nearest;
uniform bool has_unlit = false;
// The lightmap (the light buffer; lighting.gd sets it). Also the sprite's texture, but
// built-in textures can't be handed to functions, so it comes in as its own uniform too.
uniform sampler2D lightmap : filter_linear, repeat_disable;
// The dark: what the world is multiplied by where no light falls.
uniform vec3 ambient = vec3(0.2, 0.23, 0.32);
// Lifts the world's dark colours before it's lit (0 = as drawn; the biome's `dark_lift`):
// deep navy floors and walls read lighter, near-black stays black (dark_lift.gdshaderinc).
uniform float dark_lift = 0.0;

#include "res://addons/game_kit/lighting/dark_lift.gdshaderinc"
// World pixels per light pixel: 1 reads the light smooth; 2 or 4 (multiples of 2: the
// light buffer is half resolution) cut it into blocks.
uniform float light_pixel = 1.0;
// How much light (on top of the ambient) each tone starts at: mid, lit, hot.
uniform vec3 tone_starts = vec3(0.2, 0.5, 1.15);
// How bright the shadow tone is, times the ambient, and how bright the mid and lit tones show the world.
uniform float shadow_level = 1.35;
uniform float mid_level = 0.5;
uniform float lit_level = 0.92;
// How much brighter the hot core is (times the colours, so dark pixels stay dark).
uniform float hot_mix = 0.2;
// How strongly the hot core shimmers with rainbow colours, and the share of its pixel rows
// whose colours jump at a time (the glitch).
uniform float iridescence = 0.25;
uniform float iridescence_glitch = 0.12;
// How wide the dotted change from one tone to the next is, as a share of where it starts.
uniform float halftone_width = 0.35;
// World pixels between halftone dots (along a row).
uniform float halftone_size = 9.0;
// How much stronger lights' colours get, and the ambient's in shadow (0 = as they are).
uniform float light_saturation = 0.6;
uniform float shadow_saturation = 0.3;
// Extra saturation for colours in the light, and how much shadow greys them out.
uniform float vivid = 0.35;
uniform float shadow_flatten = 0.2;
// The ink line round pools of light: the tone it outlines (1 = where the mid tone is solid),
// how strongly it's drawn (0 = no line), how dark it is (times the shadow colour) and how
// many world pixels wide.
uniform float ink_tone = 1.0;
uniform float ink_strength = 0.0;
uniform float ink_darkness = 0.35;
uniform float ink_width = 1.0;
// Hatching in deep shadow: how much the lines darken (0 = none) and world pixels between them.
uniform float hatching = 0.0;
uniform float hatch_spacing = 6.0;
// Contact shadows: open floor within `occlusion_reach` world px of a solid (walls, racks,
// closed doors, side rooms' floors and platforms: Godot's 2D SDF of the occluders, read in
// this viewport) darkens toward it by up to `occlusion`, in fine printed dots, so walls and
// racks sit on the floor instead of floating over it. Face-on (side rooms, `face_on`: a
// solid's own pixels are its front face there) it's `occlusion_face_on` as strong.
uniform float occlusion = 0.0;
uniform float occlusion_reach = 14.0;
uniform float occlusion_face_on = 0.5;
uniform bool face_on = false;
// Top-down, the contact shadow leans `occlusion_lean` world px toward the camera (down the
// view): the floor at a rack's or wall's front face takes it, its sides and back only
// `occlusion_round` of it (all round would read as an outline).
uniform float occlusion_lean = 6.0;
uniform float occlusion_round = 0.4;
// The vignette: the view's edges and corners darken by up to `vignette` (0 = none) from
// `vignette_start` (0 the middle of the view .. 1 its corners) out, in the same fine dots.
uniform float vignette = 0.0;
uniform float vignette_start = 0.55;
// World pixels between the fine dots of the contact shadows and the vignette.
uniform float mood_dots = 4.0;

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float max3(vec3 colour) {
	return max(colour.r, max(colour.g, colour.b));
}

// A hue with its brightest channel at 1, made stronger: the weaker channels sink.
vec3 strengthen(vec3 colour, float amount) {
	return pow(colour / max(max3(colour), 0.0001), vec3(1.0 + amount));
}

float scramble(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

// Iridescence at world pixel `p`, as a multiplier around 1 (the brightness stays about
// the same, the hue shifts): thin-film colours in bands across the light, drifting
// slowly, cut into six flat steps for pixel art. A few times a second some 2-pixel rows
// (locked to the world) jump to other colours: the glitch.
vec3 rainbow(vec2 p) {
	float phase = p.x * 0.022 + p.y * 0.038 + game_time * 0.25;
	float beat = floor(game_time * 4.0);
	float row = floor(p.y / 2.0);
	if (scramble(vec2(row, beat)) > 1.0 - iridescence_glitch) {
		phase += 0.3 + scramble(vec2(beat, row)) * 0.4;
	}
	phase = floor(fract(phase) * 6.0) / 6.0;
	return 0.6 + 0.8 * (0.5 + 0.5 * cos(TAU * (phase + vec3(0.0, 0.33, 0.67))));
}

float luma(vec3 colour) {
	return dot(colour, vec3(0.299, 0.587, 0.114));
}

// The light (on top of the ambient) at world point `at`: the lightmap read there,
// filtered smooth (it's smoothed and capped already, see lighting.gd), or at the middle
// of the light pixel holding `at` when the light comes in light pixels.
vec3 light_at(vec2 at, vec2 uv_here, mat2 world_to_uv) {
	if (light_pixel > 1.0) {
		at = (floor(at / light_pixel) + 0.5) * light_pixel;
	}
	return texture(lightmap, uv_here + world_to_uv * (at - world)).rgb;
}

// How far into the tones `amount` of light is: 0 shadow .. 3 hot, fractional across the
// dotted change between two tones.
float tone_of(float amount) {
	float tone = 0.0;
	for (int i = 0; i < 3; i++) {
		float start = tone_starts[i];
		float half_width = start * halftone_width * 0.5;
		tone += smoothstep(start - half_width, start + half_width, amount);
	}
	return tone;
}

// Whether the world pixel at `at` is outside the inked tone.
bool unlit_at(vec2 at, vec2 uv_here, mat2 world_to_uv) {
	return tone_of(max3(light_at(at, uv_here, world_to_uv))) < ink_tone;
}

// A 45 degree dot screen at world pixel `p`, `size` px between dots: 0 at a dot's middle
// rising to 1 between dots, so a pixel is "in" a dot of `amount` when amount > this.
float dot_pattern(vec2 p, float size) {
	vec2 grid = vec2(p.x + p.y, p.x - p.y) / size;
	return 0.5 - 0.25 * (cos(TAU * grid.x) + cos(TAU * grid.y));
}

// `amount` (0..1) cut into `levels` flat steps, the dot screen's value `pattern` dotting the
// change from one to the next (as printed).
float dotted(float amount, float levels, float pattern) {
	float scaled = clamp(amount, 0.0, 1.0) * levels;
	return (floor(scaled) + step(pattern, fract(scaled))) / levels;
}

// Whether the (lit) world pixel at `at` is within `ink_width` pixels of an unlit one,
// along a row or column: there the ink line goes, on the lit side.
bool on_ink_edge(vec2 at, vec2 uv_here, mat2 world_to_uv) {
	for (float d = 1.0; d <= ink_width; d += 1.0) {
		if (unlit_at(at + vec2(d, 0.0), uv_here, world_to_uv) || unlit_at(at - vec2(d, 0.0), uv_here, world_to_uv)
				|| unlit_at(at + vec2(0.0, d), uv_here, world_to_uv) || unlit_at(at - vec2(0.0, d), uv_here, world_to_uv)) {
			return true;
		}
	}
	return false;
}

void fragment() {
	// UV per world pixel (the sprite maps the light buffer over the view).
	mat2 world_to_uv = mat2(dFdx(UV), dFdy(UV)) * inverse(mat2(dFdx(world), dFdy(world)));
	vec2 p = floor(world) + 0.5;  // this world pixel's middle
	vec3 light = light_at(p, UV, world_to_uv);
	float tone = tone_of(max3(light));

	// The halftone screen: dots on a 45 degree grid. Like printed halftone, each dot is
	// sized by the light at its own middle (so the dots shrink evenly toward the dark),
	// and a pixel is in its dot when it's nearer the middle than that size allows.
	vec2 grid = vec2(p.x + p.y, p.x - p.y) / halftone_size;
	vec2 dot_grid = round(grid);
	vec2 dot_middle = vec2(dot_grid.x + dot_grid.y, dot_grid.x - dot_grid.y) * halftone_size * 0.5;
	float dot_tone = tone_of(max3(light_at(dot_middle, UV, world_to_uv)));
	float dot_screen = 0.5 - 0.25 * (cos(TAU * grid.x) + cos(TAU * grid.y));
	float base_tone = floor(tone);
	float step_tone = base_tone + (clamp(dot_tone - base_tone, 0.0, 1.0) > dot_screen ? 1.0 : 0.0);

	vec4 world_pixel = texture(screen, SCREEN_UV);
	vec3 base = world_pixel.rgb;
	base = dark_lifted(base, max(dark_lift, BRIGHT_LIFT * high_brightness));
	vec3 shade_colour = min(strengthen(ambient, shadow_saturation) * max3(ambient) * shadow_level, vec3(1.0));
	shade_colour = mix(shade_colour, max(shade_colour, mix(vec3(BRIGHT_SHADOW), shade_colour / max(max3(shade_colour), 0.001), 0.15)),
			high_brightness);
	vec3 light_colour = strengthen(min(ambient + light, vec3(1.0)), light_saturation);
	vec3 lit;
	if (step_tone < 0.5) {
		lit = mix(base, vec3(luma(base)), shadow_flatten) * shade_colour;
		// Hatching: diagonal lines, locked to the world, only where no light reaches.
		float on_line = step(mod(p.x - p.y, hatch_spacing), 0.5);
		lit *= 1.0 - hatching * (1.0 - high_brightness) * on_line * (1.0 - smoothstep(0.0, 0.35, tone));
	} else {
		vec3 vivid_base = clamp(mix(vec3(luma(base)), base, 1.0 + vivid), 0.0, 1.0);
		float level = step_tone < 1.5 ? mid_level : lit_level;
		lit = vivid_base * max(light_colour * level, shade_colour);
		if (step_tone > 2.5) {
			lit *= (1.0 + hot_mix) * mix(vec3(1.0), rainbow(p), iridescence);
		}
	}
	if (ink_strength > 0.0 && tone >= ink_tone && on_ink_edge(p, UV, world_to_uv)) {
		lit = mix(lit, shade_colour * ink_darkness, ink_strength);
	}
	float fine = dot_pattern(p, mood_dots);
	float calm_dark = 1.0 - high_brightness;  // (High Brightness eases every darkening off)
	if (occlusion > 0.0) {
		vec2 here = screen_uv_to_sdf(SCREEN_UV);
		float distance = texture_sdf(here);
		if (distance > 0.0) {
			float near = 1.0 - smoothstep(0.0, occlusion_reach, distance);
			float amount = near * near;
			if (!face_on) {
				float under = max(texture_sdf(here - vec2(0.0, occlusion_lean)), 0.0);
				float below = 1.0 - smoothstep(0.0, occlusion_reach, under);
				amount = max(amount * occlusion_round, below * below);
			}
			float strength = occlusion * (face_on ? occlusion_face_on : 1.0) * calm_dark;
			lit *= 1.0 - strength * dotted(amount, 2.0, fine);
		}
	}

	bool unlit = false;
	if (has_unlit) {
		vec4 alone = texture(unlit_view, SCREEN_UV);
		unlit = alone.a > 0.5 && max3(abs(alone.rgb - world_pixel.rgb)) < 0.002;
	}
	vec3 shown = unlit ? world_pixel.rgb : lit;  // (unlit: as drawn, unlifted)
	if (vignette > 0.0) {
		float edge = length(SCREEN_UV - 0.5) * 1.41421;  // 0 the middle .. 1 the corners
		float dark = smoothstep(vignette_start, 1.0, edge);
		shown *= 1.0 - vignette * calm_dark * dotted(dark, 3.0, fine);
	}
	COLOR = vec4(shown, 1.0);
}

shader_type canvas_item;
render_mode blend_premul_alpha;
// What's behind a minigame's pop-up (minigame_window.gd's `_backdrop`, a full-screen rect
// under the window): the frozen world dimmed, and a dark, colourful glow round the window:
// light leaking out from behind it in the boss's colours, reaching further in some places
// than others, its colours drifting slowly along the edge, breathing. Cut into a few flat
// steps with an ordered dither between them, so it sits with the pixel art.
// `clock` is the window's own time (it holds with the window): the engine's isn't read.

// The screen's size and the window's rect on it (x, y, width, height), in pixels.
uniform vec2 screen_size = vec2(640.0, 360.0);
uniform vec4 window_rect = vec4(80.0, 45.0, 480.0, 270.0);
// How dark the world goes (0..1).
uniform float dim : hint_range(0.0, 1.0) = 0.45;
// How much of the glow there is (0 while the window is shut).
uniform float shown : hint_range(0.0, 1.0) = 1.0;
// The glow's three colours: two it drifts between, and an accent that shows here and there.
uniform vec3 glow_deep : source_color = vec3(0.3, 0.1, 0.55);
uniform vec3 glow_warm : source_color = vec3(0.55, 0.1, 0.4);
uniform vec3 glow_accent : source_color = vec3(1.0, 0.8, 0.45);
// Its strength, how far it reaches (pixels), and how many flat steps it's cut into.
uniform float strength : hint_range(0.0, 2.0) = 0.55;
uniform float reach = 38.0;
uniform float steps = 6.0;
// How much of the accent gets in, and how deep the breath is.
uniform float accent_share : hint_range(0.0, 1.0) = 0.28;
uniform float breath : hint_range(0.0, 0.5) = 0.14;
uniform float clock = 0.0;
global uniform float calm_flashes;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float patches(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// A 4x4 ordered dither's threshold for a pixel, 0..1.
const float ORDER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float dither(vec2 at) {
	vec2 cell = mod(at, 4.0);
	return (ORDER[int(cell.x) + int(cell.y) * 4] + 0.5) / 16.0;
}

void fragment() {
	vec2 at = floor(UV * screen_size);
	// How far outside the window this pixel is.
	vec2 from_edge = abs(at + 0.5 - (window_rect.xy + window_rect.zw * 0.5)) - window_rect.zw * 0.5;
	float outside = length(max(from_edge, 0.0)) + min(max(from_edge.x, from_edge.y), 0.0);
	// The glow reaches further where its wisps are, and they drift up.
	float wisp = patches(at / 30.0 + vec2(clock * 0.06, clock * 0.2));
	float fine = patches(at / 11.0 + vec2(-clock * 0.11, clock * 0.31));
	float light = exp(-max(outside, 0.0) / (reach * (0.45 + 0.9 * wisp + 0.25 * fine)));
	light *= 1.0 - breath * (1.0 - 0.7 * calm_flashes) * (0.5 + 0.5 * sin(clock * 1.25));
	light = clamp(light * strength * shown, 0.0, 1.0);
	// Flat steps, dithered into each other.
	light = floor(light * steps + dither(at)) / steps;
	// Its colours drift along the window's edge.
	float drift = patches(at / 70.0 + vec2(clock * 0.07, -clock * 0.05));
	vec3 colour = mix(glow_deep, glow_warm, smoothstep(0.3, 0.7, drift));
	float spark = smoothstep(0.62, 0.9, patches(at / 44.0 + vec2(-clock * 0.09, clock * 0.04) + 17.0));
	colour = mix(colour, glow_accent, spark * accent_share);
	COLOR = vec4(colour * light, dim);
}

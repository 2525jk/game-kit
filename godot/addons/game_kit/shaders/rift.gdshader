shader_type canvas_item;
// A rip in the air (the town gate): a tall tear with ragged, shifting edges, an
// iridescent spiral turning inside it and a pale rim. Drawn on a blank quad (the
// sprite's texture only gives it a size); posterized so it sits with the pixel art.
// `openness` scales the tear's width: 0 is closed (nothing drawn), 1 fully open.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform float openness : hint_range(0.0, 1.0) = 1.0;
// How fast the spiral turns, in turns per second.
uniform float speed = 0.45;
uniform float arms = 2.0;
uniform float twist = 2.2;
// Shifts the wobble and the hues, so two gates aren't in step.
uniform float seed = 0.0;

vec3 hue_to_rgb(float h) {
	vec3 p = abs(fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return clamp(p - 1.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;  // -1..1 across the quad
	if (openness <= 0.001 || abs(p.y) >= 1.0) {
		discard;
	}
	// The tear: a lens, narrow at the tips, its edges wobbling slowly.
	float wobble = 0.06 * sin(p.y * 7.0 + game_time * 1.7 + seed) + 0.035 * sin(p.y * 15.0 - game_time * 2.6 + seed * 2.0);
	float half_width = (0.56 + wobble) * openness;
	float profile = 1.0 - p.y * p.y;
	float w = max(half_width * profile, 0.001);
	float d = abs(p.x) / w;  // 0 on the centre line, 1 at the edge
	if (d > 1.0) {
		discard;
	}
	// Inside: an iridescent spiral turning into the middle, its arms winding tighter
	// toward the centre, the hues running along the arms.
	vec2 q = vec2(p.x / max(half_width, 0.001), p.y);
	float r = length(q);
	float a = atan(q.y, q.x);
	float spiral = fract(a / TAU * arms - r * twist * 0.6 - game_time * speed);
	float band = smoothstep(0.25, 0.45, spiral) * (1.0 - smoothstep(0.55, 0.78, spiral));
	float hue = fract(spiral * 0.4 + r * 0.8 + game_time * 0.1 + seed * 0.37);
	vec3 tint = hue_to_rgb(hue);
	vec3 core = mix(vec3(0.02, 0.0, 0.07), tint, 0.12 + 0.88 * band);
	core *= 0.55 + 0.45 * smoothstep(0.0, 0.5, r);  // the very middle falls away into the dark
	// The rim: pale, with the colour bleeding into it.
	float rim = smoothstep(0.7, 1.0, d);
	vec3 edge = mix(vec3(0.95, 0.97, 1.0), tint, 0.3);
	vec3 shade = mix(core, edge, rim);
	shade = floor(shade * 6.0 + 0.5) / 6.0;
	COLOR = vec4(shade, 1.0);
}

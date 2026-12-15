shader_type canvas_item;
render_mode blend_add;
// A gravity crystal's pull across its room (GravityCrystal): thin streaks racing the way
// the pull goes, in lanes a few px apart, each lane its own speed and length, a bright
// head on each; faded in and out by `strength`. Whole pixels, additive, over the lighting.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform vec2 size = vec2(640.0, 360.0);
uniform vec2 direction = vec2(1.0, 0.0);
uniform float strength = 0.0;
uniform float seed = 0.0;
uniform vec4 tint : source_color = vec4(0.6, 0.55, 0.95, 1.0);

float hash(float n) {
	return fract(sin(n * 12.9898 + seed) * 43758.5453);
}

void fragment() {
	vec2 p = floor(UV * size) + 0.5;
	vec2 d = normalize(direction);
	vec2 n = vec2(-d.y, d.x);
	float along = dot(p, d);
	float across = dot(p, n);
	float lane = floor(across / 5.0);
	float h = hash(lane);
	float on_lane = step(abs(across - (lane * 5.0 + 2.5)), 0.71);
	float length = 40.0 + h * 70.0;
	float u = fract((along - game_time * (300.0 + h * 260.0)) / (length * 3.0) + hash(lane + 7.0));
	float streak = smoothstep(0.66, 1.0, u) * step(u, 0.995) * step(0.45, h);
	float head = step(0.97, u) * step(u, 0.995);
	COLOR = vec4(tint.rgb + head * 0.3, (streak * 0.35 + head * 0.4) * on_lane * strength);
}

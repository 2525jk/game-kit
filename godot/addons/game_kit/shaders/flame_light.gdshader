shader_type canvas_item;
// A flame jet's firelight in the lightmap (FlameJet, a self-lit stand-in): a soft band of
// warm light along its lane, wider than the fire, shooting out and dying back with it
// (`extend`, `retract`, as flame_jet.gdshader), brightness rolling along it like the
// flame's tongues and weaker toward the tip. `heat` 1 is fire; toward 0 it's the lane
// cooling: deeper red and hugging the lane. Smooth noise only, nothing strobes.
render_mode blend_add;

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform vec2 size = vec2(200.0, 80.0);
uniform float extend : hint_range(0.0, 1.0) = 1.0;
uniform float retract : hint_range(0.0, 1.0) = 0.0;
uniform bool flip = false;
uniform float strength = 1.0;
uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
uniform vec3 fire_color = vec3(1.0, 0.6, 0.26);
uniform vec3 ember_color = vec3(0.75, 0.14, 0.08);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 px = UV * size;
	float u = flip ? size.x - px.x : px.x;                   // distance from the mouth
	float v = (px.y - size.y * 0.5) / (size.y * 0.5);          // -1..1 across
	float t = game_time;
	float front = 1.0 - smoothstep(extend * size.x - 28.0, extend * size.x, u);
	float back = smoothstep(retract * size.x - 6.0, retract * size.x + 22.0, u);
	float width = mix(0.3, 1.0, heat);
	float across = exp(-(v / width) * (v / width) * 3.0);
	float rolling = 0.78 + 0.22 * noise(vec2(u * 0.035 - t * 3.2, 1.0 + v));
	float tip = 1.0 - 0.45 * smoothstep(size.x * 0.45, size.x, u);
	vec3 col = mix(ember_color, fire_color, heat);
	COLOR = vec4(col * strength * across * front * back * rolling * tip, 1.0);
}

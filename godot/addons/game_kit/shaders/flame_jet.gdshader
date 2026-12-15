shader_type canvas_item;
// A flame jet's fire (FlameJet), drawn over a rect along its lane in whole world pixels:
// narrow at the nozzle, opening out, tongues of flame racing away from the mouth, cooling
// toward the tip and through its edges from white to gold, orange, red and smoke-dark red.
// `extend` shoots it out from the mouth (0..1 of the rect), `retract` burns it off from
// the mouth end as it dies; `flip` puts the mouth on the right.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform vec2 size = vec2(200.0, 26.0);
uniform float extend : hint_range(0.0, 1.0) = 1.0;
uniform float retract : hint_range(0.0, 1.0) = 0.0;
uniform bool flip = false;
uniform float seed = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.914, 0.69, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.804, 0.459, 1.0);
uniform vec4 mid_color : source_color = vec4(0.969, 0.463, 0.133, 1.0);
uniform vec4 edge_color : source_color = vec4(0.894, 0.231, 0.267, 1.0);
uniform vec4 smoke_color : source_color = vec4(0.635, 0.149, 0.2, 0.85);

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
	vec2 px = floor(UV * size) + 0.5;
	float u = flip ? size.x - px.x : px.x;      // distance from the mouth
	float v = px.y - size.y * 0.5;               // across the jet
	float t = game_time;
	float n = noise(vec2(u * 0.09 - t * 14.0, v * 0.3 + t * 2.0));
	float n2 = noise(vec2(u * 0.21 - t * 25.0, v * 0.55 - t * 3.0));
	float half_width = mix(4.0, size.y * 0.5 - 1.5, smoothstep(0.0, 44.0, u));
	float body = 1.0 - abs(v) / max(half_width + (n - 0.5) * 6.0, 0.5);
	float heat = body + (n2 - 0.5) * 0.55;
	heat -= smoothstep(size.x * 0.55, size.x, u) * 0.3;            // cooling toward the tip
	heat = min(heat, (extend * size.x - u + (n2 - 0.5) * 16.0) * 0.08);   // the front, ragged
	heat = min(heat, (u - retract * size.x + (n - 0.5) * 12.0) * 0.1);    // burning off at the back
	vec4 col = vec4(0.0);
	if (heat > 0.74) {
		col = core_color;
	} else if (heat > 0.52) {
		col = hot_color;
	} else if (heat > 0.32) {
		col = mid_color;
	} else if (heat > 0.15) {
		col = edge_color;
	} else if (heat > 0.05) {
		col = smoke_color;
	}
	COLOR = col;
}

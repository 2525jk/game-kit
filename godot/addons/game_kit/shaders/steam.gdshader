shader_type canvas_item;
// A steam valve's steam (SteamValve), on a rect over the 3x3 tiles in front of it: billows
// rolling out from the nozzle (`nozzle`, px in the rect) and down over the tiles, thickest
// near the nozzle, ragged at the edges. `amount` is how much is spraying (0..1); `mist`
// the telegraph, a thin haze gathering over the tiles before it sprays. Pale cold whites cut
// into a few flat steps with halftone dots, so it reads at full strength over the lighting.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform float amount = 0.0;
uniform float mist = 0.0;
uniform float seed = 0.0;
uniform vec2 size = vec2(112.0, 112.0);
uniform vec2 nozzle = vec2(56.0, 6.0);
// The tiles it covers (px in the rect): x0, y0, x1, y1.
uniform vec4 area = vec4(8.0, 8.0, 104.0, 104.0);
uniform vec4 white : source_color = vec4(0.957, 0.957, 0.957, 1.0);      // f4f4f4
uniform vec4 pale : source_color = vec4(0.875, 0.902, 0.937, 1.0);       // dfe6ef
uniform vec4 grey : source_color = vec4(0.753, 0.796, 0.863, 1.0);       // c0cbdc
uniform vec4 shadow : source_color = vec4(0.557, 0.635, 0.753, 1.0);     // 8ea2c0

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float halftone(vec2 p, float f) {
	vec2 uv = vec2(p.x + p.y + 0.5, p.x - p.y + 0.5) / 3.2;
	vec2 d = uv - round(uv);
	return 1.0 - step(f, dot(d, d) / 0.5);
}

void fragment() {
	vec2 p = floor(UV * size) + 0.5;
	if (amount <= 0.001 && mist <= 0.001) {
		discard;
	}
	float t = game_time;
	// How far inside the tiles (1 deep inside, 0 at their edge), its edge billowing.
	vec2 inside = min(p - area.xy, area.zw - p) / 18.0;
	float edge = clamp(min(inside.x, inside.y) + (noise(p / 9.0 + seed + vec2(0.0, -t * 1.6)) - 0.5) * 1.4, 0.0, 1.0);
	// Billows rolling out from the nozzle and down, puffs with clear air between them.
	vec2 from = p - nozzle;
	float billow = noise(vec2(from.x / 15.0, from.y / 12.0 - t * 2.6) + seed) * 0.65
			+ noise(vec2(from.x / 6.0 + 7.0, from.y / 5.5 - t * 3.9) + seed) * 0.35;
	float jet = exp(-pow(from.x / (6.0 + from.y * 0.5), 2.0)) * exp(-max(from.y, 0.0) / 60.0);
	float density = (billow * 1.25 - 0.22 + jet * 0.9) * edge * amount;
	density = max(density, mist * edge * (billow * 0.7 - 0.05));
	if (density < 0.16) {
		discard;
	}
	float v = clamp(density, 0.0, 1.0) * 4.0;
	float level = floor(v) + halftone(p, fract(v));
	if (level < 1.0) {
		discard;
	}
	vec4 col = level >= 4.0 ? white : level >= 3.0 ? pale : level >= 2.0 ? grey : shadow;
	col.a = level >= 3.0 ? 0.9 : level >= 2.0 ? 0.7 : 0.45;
	COLOR = col;
}

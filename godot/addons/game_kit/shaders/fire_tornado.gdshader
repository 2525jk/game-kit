shader_type canvas_item;
// A fire tornado (fire_tornado.gd), drawn over a rect in whole world pixels: a funnel standing
// on the rect's bottom edge, narrow at the floor, flaring wide at the top, its top wandering
// as it spins. Its wall is read as a turning cylinder seen a little from above, so rings of
// flame climb round it, curving over its middle, with dark bands of smoke between them (the
// arena behind it is bright, so a fire this hot needs the dark to read). `grown` raises it
// from the floor (0..1); `heat_level` cools it as it dies.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform vec2 size = vec2(116.0, 104.0);
uniform float grown : hint_range(0.0, 1.0) = 1.0;
uniform float heat_level : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
uniform float tall = 92.0;      // its height at full size, px
uniform float base_half = 9.0;  // half its width at the floor and at the top
uniform float top_half = 34.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.72, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.77, 0.15, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.47, 0.07, 1.0);
uniform vec4 edge_color : source_color = vec4(0.82, 0.13, 0.09, 1.0);
uniform vec4 smoke_color : source_color = vec4(0.25, 0.04, 0.08, 1.0);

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
	float height = size.y - px.y;                // above the floor, px
	float up = height / max(tall * grown, 1.0);  // 0 at the floor, 1 at its top
	float t = game_time;
	float sway = sin(up * 3.4 - t * 2.6 + seed) * up * 7.0;  // its foot stays put, its top wanders
	float wide = mix(base_half, top_half, pow(clamp(up, 0.0, 1.1), 1.6)) * mix(0.55, 1.0, grown);
	wide += sin(height * 0.42 - t * 11.0 + seed) * (0.6 + up * 1.2);  // rings rippling its outline
	float across = (px.x - size.x * 0.5 - sway) / max(wide, 1.0);     // -1..1 over its width
	float side = clamp(across, -1.0, 1.0);
	float bulge = sqrt(1.0 - side * side);       // 1 down its middle, 0 at its edges
	float ring = height + bulge * wide * 0.45;   // rings curve over its middle
	float turn = asin(side);                     // how far round the cylinder this pixel is
	float bands = sin(ring * 0.36 + turn * 2.2 - t * 17.0 + seed);
	float tongues = noise(vec2(turn * 1.8 - t * 6.0, ring * 0.1 - t * 5.0));
	float heat = 0.3 + bulge * 0.34 + bands * 0.36 + (tongues - 0.5) * 0.44;
	heat += (0.4 - up) * 0.26;                   // hottest low down, cooling toward its top
	heat *= mix(0.5, 1.0, heat_level);
	float top_edge = 1.0 - up + (tongues - 0.5) * 0.16;   // its top, ragged
	vec4 col = vec4(0.0);
	if (abs(across) < 1.0 && top_edge > 0.0) {
		col = smoke_color;
		if (heat > 0.74) {
			col = core_color;
		} else if (heat > 0.54) {
			col = hot_color;
		} else if (heat > 0.36) {
			col = mid_color;
		} else if (heat > 0.2) {
			col = edge_color;
		}
	}
	COLOR = col;
}

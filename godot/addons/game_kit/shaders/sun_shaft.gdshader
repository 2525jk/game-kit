shader_type canvas_item;
// The haze of a window's sunlight in the air (WindowBays): a faint additive shaft from
// the glass down to the patch on the floor, widening as it goes, streaked with slow
// lighter and darker rays, fading in under the glass and out where it meets the floor.
// Drawn in the world, so the lighting brightens it where the sunlight is. In whole world
// pixels (`size`). With a `cookie` (the Living quarters' side rooms, SideWindows), the
// light comes through the window's linen curtains: a light cookie laid across the shaft
// (u from edge to edge, v down it), its channels as curtain_patch.gdshader's: R the
// window's light (its mullion a shadow), G where the curtains cover it, B how much the
// linen lets through (its pleats and twill), the pleats drifting a pixel as they stir.
render_mode blend_add;

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
uniform vec2 size = vec2(40.0, 120.0);
uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.32, 1.0);
uniform float strength = 0.16;
// How much wider the bottom is than the top.
uniform float spread = 1.4;
uniform float phase = 0.0;
// 0: soft streaks; toward 1, the streaks part into distinct rays with dark gaps between.
uniform float banding : hint_range(0.0, 1.0) = 0.0;
uniform bool use_cookie = false;
uniform sampler2D cookie : filter_nearest, repeat_disable;
// How much of the light the linen lets through, the colour it turns it, and how far (px)
// its pleats drift as the curtains stir.
uniform float transmission = 0.9;
uniform vec3 linen = vec3(1.0, 0.84, 0.74);
uniform float sway = 1.0;

float hash(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float noise(float p) {
	float i = floor(p);
	float f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(i), hash(i + 1.0), f);
}

void fragment() {
	vec2 px = (floor(UV * size) + 0.5) / size;
	float half_width = mix(1.0 / spread, 1.0, px.y) * 0.5;
	float across = abs(px.x - 0.5) / half_width;             // 0 in the middle, 1 at the edge
	float body = 1.0 - smoothstep(0.7, 1.0, across);
	float ends = smoothstep(0.0, 0.18, px.y) * (1.0 - smoothstep(0.55, 1.0, px.y));
	float t = game_time + phase;
	float rays = 0.6 + 0.4 * noise((px.x - 0.5) / half_width * 3.0 + t * 0.12)
			* noise((px.x - 0.5) / half_width * 7.0 - t * 0.07 + 4.0);
	rays = mix(rays, smoothstep(0.62, 0.86, rays), banding);
	float a = strength * body * ends * rays;
	vec3 colour = tint.rgb;
	if (use_cookie) {
		vec2 uv = vec2(clamp((px.x - 0.5) / half_width * 0.5 + 0.5, 0.0, 1.0), px.y);
		vec4 k = texture(cookie, uv);
		float stir = sin(t * 0.4 + px.y * 4.0) * sin(t * 0.17 + 1.1);
		float weave = texture(cookie, uv + vec2(stir * sway / float(textureSize(cookie, 0).x), 0.0)).b;
		colour *= mix(vec3(1.0), linen * weave * transmission, k.g) * k.r;
	}
	COLOR = vec4(colour * a, 1.0);
}

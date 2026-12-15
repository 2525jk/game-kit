shader_type canvas_item;
// Slight full-screen blur (ScreenBlur): the trips through a gate rift. strength 0 = sharp,
// 1 = blurred by max_radius screen pixels (the 640x360 picture), a soft 13-tap disc.

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float max_radius = 2.0;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

const vec2 TAPS[12] = {
	vec2(1.0, 0.0), vec2(0.5, 0.866), vec2(-0.5, 0.866),
	vec2(-1.0, 0.0), vec2(-0.5, -0.866), vec2(0.5, -0.866),
	vec2(0.0, 0.5), vec2(0.433, -0.25), vec2(-0.433, -0.25),
	vec2(0.0, -0.5), vec2(0.433, 0.25), vec2(-0.433, 0.25)
};

void fragment() {
	vec2 reach = SCREEN_PIXEL_SIZE * max_radius * strength;
	vec4 sum = texture(screen_texture, SCREEN_UV) * 2.0;
	float weight = 2.0;
	for (int i = 0; i < 12; i++) {
		float w = i < 6 ? 0.75 : 1.25;  // the inner ring counts more: a soft falloff
		sum += texture(screen_texture, SCREEN_UV + TAPS[i] * reach) * w;
		weight += w;
	}
	COLOR = vec4((sum / weight).rgb, 1.0);
}

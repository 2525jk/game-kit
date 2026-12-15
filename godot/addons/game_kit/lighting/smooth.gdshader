shader_type canvas_item;
// The smoothing pass (see lighting.gd). Runs over the light buffer right after the GI
// pass and blurs its grain away: the GI pass aims each pixel's rays differently, which
// turns ray-count banding into fine grain, and the comic tones would cut that grain into
// ragged, noisy edges. Smoothed, they cut the light along clean curves instead.
// It's a Gaussian blur that doesn't cross wall edges (Godot's 2D SDF): light on one side
// of a wall stays on its side, so nothing bleeds through walls, and a wall's own pixels
// (lit from their nearest face by the GI pass) are smoothed among themselves.

uniform sampler2D lit : hint_screen_texture, filter_nearest, repeat_disable;
// How far the blur reaches, in light-buffer pixels (0 = no smoothing).
uniform int radius = 2;

void fragment() {
	if (radius <= 0) {
		COLOR = vec4(texture(lit, SCREEN_UV).rgb, 1.0);
	} else {
		bool here_in_wall = texture_sdf(screen_uv_to_sdf(SCREEN_UV)) < 0.0;
		float sigma = float(radius) * 0.6;
		vec3 sum = vec3(0.0);
		float weight = 0.0;
		for (int y = -radius; y <= radius; y++) {
			for (int x = -radius; x <= radius; x++) {
				vec2 uv = SCREEN_UV + vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE;
				if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
					continue;
				}
				if ((texture_sdf(screen_uv_to_sdf(uv)) < 0.0) != here_in_wall) {
					continue;  // the other side of a wall edge
				}
				float w = exp(-float(x * x + y * y) / (2.0 * sigma * sigma));
				sum += texture(lit, uv).rgb * w;
				weight += w;
			}
		}
		COLOR = vec4(sum / max(weight, 0.0001), 1.0);
	}
}

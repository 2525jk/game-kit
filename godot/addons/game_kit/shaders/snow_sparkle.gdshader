shader_type canvas_item;
// The snow lying on the title ship (title_ship_snow.png) glints: a share of its brighter
// pixels catch the star now and then, easing up to white or ice and back, and a pixel
// flaring hard throws a one-pixel streak to each side, like the flakes' lens flare. Its
// lit snow is slightly iridescent: faint thin-film bands (snow_flake.gdshaderinc) drift
// across it, and its glints flash with the film's colours. A solar flare's front warms it
// orange as it passes (snow_flake.gdshaderinc's flare_tint()).

#include "res://addons/game_kit/shaders/snow_flake.gdshaderinc"

uniform float share = 0.12;                    // of the snow's pixels that glint

// 0..1 of pixel px's glint right now (0 for pixels that don't glint).
float sparkle(ivec2 px) {
	int id = px.y * 1024 + px.x;
	if (rnd(id, 0) >= share) {
		return 0.0;
	}
	return pow(max(0.0, sin(TIME * mix(0.8, 0.9, rnd(id, 1)) + rnd(id, 2) * TAU)), glint_sharpness);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	ivec2 px = ivec2(floor(UV / TEXTURE_PIXEL_SIZE));
	float film = film_phase(0.0, vec2(px) * 2.5, TIME);
	if (c.a > 0.5 && dot(c.rgb, vec3(0.333)) > 0.5) {
		float g = sparkle(px);
		c.rgb = iridesce(c.rgb, film, iridescence * 0.6);
		vec3 flash = iridesce(vec3(1.0), film + rnd(px.y * 1024 + px.x, 3), iridescence_glint);
		c.rgb = mix(c.rgb, flash, g);
	}
	if (c.a > 0.0) {
		c.rgb = flare_warm(c.rgb, flare_tint(vec2(px)));
	}
	float streak = max(sparkle(px + ivec2(1, 0)), sparkle(px - ivec2(1, 0)));
	if (streak > 0.6) {
		c = mix(c, vec4(1.0), (streak - 0.6) * 1.6 * 0.6);
	}
	COLOR = c;
}

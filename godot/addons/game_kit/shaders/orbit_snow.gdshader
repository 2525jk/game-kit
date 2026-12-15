shader_type canvas_item;
render_mode unshaded;
// The snow orbiting the title ship (scenes/ui/title_ship.gd), drawn as a MultiMesh of
// small quads: everything happens here, from each flake's INSTANCE_ID and TIME, so the
// script does nothing per frame. Each flake circles a wide oval round the ship (tilted a
// touch, seen from a little above, so its lower half is the near one), the outer ones
// slower, spread into a loose band, drifting slightly side to side (`sway`), fading where
// the oval turns. Flakes are tiny hexagons
// (a pixel, or a three-pixel cross), slightly iridescent, that tumble and flare like a
// lens flare when they catch the star (snow_flake.gdshaderinc). The same flakes are drawn twice: `side` 1 keeps
// the near half (over the hull), -1 the far half (behind it, dimmer); the other half is
// moved off screen.

uniform float side = 1.0;
uniform vec2 centre = vec2(155.0, 88.0);       // the oval's middle (px, relative to the hull)
uniform vec2 reach = vec2(95.0, 200.0);        // the half-widths the flakes' orbits span (px)
uniform float flatten = 0.3;                   // half-height / half-width
uniform float tilt = -0.07;                    // the oval's turn (rad)
uniform float thickness = 12.0;                // the band's spread up and down (px)
uniform float speed = 8.0;                     // px/s along an orbit
uniform float far_dim = 0.5;

#include "res://addons/game_kit/shaders/snow_flake.gdshaderinc"

void vertex() {
	float h1 = rnd(INSTANCE_ID, 0);
	float h2 = rnd(INSTANCE_ID, 1);
	float h3 = rnd(INSTANCE_ID, 2);
	float h4 = rnd(INSTANCE_ID, 3);
	float h5 = rnd(INSTANCE_ID, 4);
	float h6 = rnd(INSTANCE_ID, 5);
	float h7 = rnd(INSTANCE_ID, 6);
	float a = mix(reach.x, reach.y, sqrt(h1));
	float b = a * flatten * (0.85 + 0.3 * h2);
	float theta = h4 * TAU + TIME * speed / a * (0.8 + 0.4 * h3);
	vec2 p = vec2(cos(theta) * a, sin(theta) * b + (h5 - 0.5) * thickness * (0.5 + h1));
	p = vec2(p.x * cos(tilt) - p.y * sin(tilt), p.x * sin(tilt) + p.y * cos(tilt));
	p.x += drift(TIME, h2, h5);
	float near = sin(theta) >= 0.0 ? 1.0 : -1.0;
	v_glint = glint(TIME, h6, h7, p);
	v_size = (h6 < 0.88 ? 0.5 : 1.2) + v_glint * (h3 < 0.4 ? 3.0 : 2.0);
	float alpha = mix(0.2, 0.6, h3 * h3) * (near > 0.0 ? 1.0 : far_dim);
	alpha = min(1.0, alpha + v_glint * 0.8);
	alpha *= smoothstep(0.0, 0.3, abs(sin(theta)));     // fades where the oval turns
	vec3 col = h5 < 0.5 ? frost.rgb : (h5 < 0.85 ? white.rgb : ice.rgb);
	v_hue = film_phase(h2, centre + p, TIME);
	col = iridesce(col, v_hue, iridescence + v_glint * iridescence_glint);
	float warm = flare_tint(centre + p);
	col = flare_warm(col, warm);
	alpha = min(1.0, alpha * (1.0 + warm * 0.6));
	v_color = vec4(mix(col, vec3(1.0), v_glint * 0.5), alpha);
	if (near != side || alpha < 0.01) {
		VERTEX = vec2(-100000.0);
	} else {
		VERTEX = floor(centre + p) + 0.5 + VERTEX * QUAD;  // centred on a whole pixel
	}
}

void fragment() {
	vec4 c = flake_pixel(UV, v_size, v_glint, v_color, v_hue);
	if (c.a <= 0.0) {
		discard;
	}
	COLOR = c;
}

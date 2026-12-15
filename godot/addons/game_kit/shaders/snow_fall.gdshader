shader_type canvas_item;
render_mode unshaded;
// Snow falling onto the title ship (scenes/ui/title_ship.gd), a MultiMesh of small quads
// placed here from each flake's INSTANCE_ID and TIME (nothing per frame in the script).
// The ship's gravity pulls its frozen water back in toward its spine (`axis_y`), so snow
// comes in from both sides: `side` 1 from above, falling down onto the tops, -1 from below,
// rising onto the undersides. Each flake comes in toward the spine, speeding up as the
// gravity pulls (`pull`), drifting slightly side to side (`sway`), the drift easing out
// just before it lands so it settles where it was headed. Flakes start on a soft oval
// round the ship (`oval`: middle x, half-width, half-height; each a little further out or
// in) and fade in as they come, so the field has round ends, not corners. Each lands on the
// first snow or hull in its way (`landing`: per column of the hull sprite, row 0 the top
// of what's there, row 1 its bottom, 1000 where there's nothing), lies `rest` s, glinting,
// and becomes part of the snow there; flakes with nothing in their way fade as they near
// the spine. Shaped and lit like the orbiting snow (snow_flake.gdshaderinc).

uniform float side = 1.0;
uniform int seed = 0;                          // added to the flakes' ids (each side its own)
uniform sampler2D landing : filter_nearest;
uniform float width = 300.0;                   // the hull sprite's width (px)
uniform float axis_y = 88.0;                   // the spine's height in the sprite (px)
uniform vec3 oval = vec3(155.0, 185.0, 100.0); // where flakes start: middle x, half-width, half-height
uniform vec2 start_speed = vec2(1.5, 3.5);     // px/s as they start in
uniform float pull = 1.6;                      // px/s/s: the gravity speeding them up
uniform float rest = 3.5;                      // s a landed flake lies before it's part of the snow
uniform vec2 middle = vec2(155.0, 88.0);       // the ship's middle (for the light side)

#include "res://addons/game_kit/shaders/snow_flake.gdshaderinc"

void vertex() {
	int id = INSTANCE_ID + seed;
	float h1 = rnd(id, 0);
	float h2 = rnd(id, 1);
	float h3 = rnd(id, 2);
	float h4 = rnd(id, 3);
	float h5 = rnd(id, 4);
	float h6 = rnd(id, 5);
	float h7 = rnd(id, 6);
	float h8 = rnd(id, 7);
	// Where it starts: on the oval (a little further out or in), above or below the spine.
	float across = (h1 * 2.0 - 1.0) * 0.97;
	float x = floor(oval.x + across * oval.y);
	float start_out = oval.z * sqrt(1.0 - across * across) * mix(1.0, 1.4, h8);
	float y0 = axis_y - side * start_out;
	// Where it lands: the top of what's there coming from above, its bottom from below.
	float land = 1000.0;
	if (x >= 0.0 && x < width) {
		land = texelFetch(landing, ivec2(int(x), side > 0.0 ? 0 : 1), 0).r;
	}
	bool lands = land < 900.0 && side * (land - y0) > 2.0;
	float dist = lands ? side * (land - y0) - 1.0 : start_out;
	// Straight in, speeding up: dist = v t + pull t^2 / 2.
	float v = mix(start_speed.x, start_speed.y, h2);
	float arrive = (-v + sqrt(v * v + 2.0 * pull * dist)) / pull;
	float life = arrive + (lands ? rest : 0.0);
	float age = fract(TIME / life + h3) * life;
	float t = min(age, arrive);
	float gone = v * t + 0.5 * pull * t * t;
	float settle = clamp((arrive - age) / 1.5, 0.0, 1.0);
	vec2 p = vec2(x + drift(TIME, h1, h4) * settle, y0 + side * gone);
	float alpha = mix(0.35, 0.8, h6) * smoothstep(0.0, 0.3, gone / max(dist, 1.0));
	alpha *= 1.0 - smoothstep(0.85, 1.0, abs(across));         // the oval's ends, softened
	if (lands) {
		alpha *= 1.0 - smoothstep(arrive + rest * 0.4, life, age);
	} else {
		alpha *= 1.0 - smoothstep(0.55, 0.95, gone / max(dist, 1.0));
	}
	v_glint = glint(TIME, h7, h5, p - middle);
	v_size = (h4 < 0.9 ? 0.5 : 1.2) + v_glint * 2.0;
	alpha = min(1.0, alpha + v_glint * 0.7 * alpha);
	vec3 col = h5 < 0.6 ? white.rgb : frost.rgb;
	v_hue = film_phase(h8, p, TIME);
	col = iridesce(col, v_hue, iridescence + v_glint * iridescence_glint);
	float warm = flare_tint(p);
	col = flare_warm(col, warm);
	alpha = min(1.0, alpha * (1.0 + warm * 0.6));
	v_color = vec4(mix(col, vec3(1.0), v_glint * 0.5), alpha);
	if (alpha < 0.01) {
		VERTEX = vec2(-100000.0);
	} else {
		VERTEX = floor(p) + 0.5 + VERTEX * QUAD;
	}
}

void fragment() {
	vec4 c = flake_pixel(UV, v_size, v_glint, v_color, v_hue);
	if (c.a <= 0.0) {
		discard;
	}
	COLOR = c;
}

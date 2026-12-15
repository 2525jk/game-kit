shader_type canvas_item;
render_mode blend_add;
// A HangingLamp's cone of light (see hanging_lamp.gd), drawn on a quad whose top middle
// is the bulb: it widens on the way down, fades with distance and is softest at its
// sides. The lamp draws it twice: into the lightmap (it lights whatever is under the
// lamp) and faintly in the world (the haze the beam shows up in).

// The light's colour times its strength (can go over 1).
uniform vec3 tint = vec3(1.0);
// The cone's width at the bulb, as a share of its width at the far end.
uniform float neck = 0.15;
// How soft the sides are, as a share of the width there.
uniform float edge = 0.5;

void fragment() {
	float down = UV.y;
	float across = abs(UV.x - 0.5) * 2.0 / mix(neck, 1.0, down);  // 0 in the middle, 1 at the side
	float sides = 1.0 - smoothstep(1.0 - edge, 1.0, across);
	// Brightest under the bulb, falling off with distance, then out to nothing at the end.
	float fade = 1.0 / (1.0 + 5.0 * down * down) * (1.0 - smoothstep(0.6, 1.0, down));
	float core = 1.0 - 0.4 * across * across;
	COLOR = vec4(tint * sides * fade * core, 1.0);
}

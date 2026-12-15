shader_type canvas_item;
// The last pass over the light buffer (see lighting.gd): caps the lightmap just above the
// hot tone's start. Self-lit art (glyphs, LEDs, lamp cones) puts far more light than that
// on its own pixels so it shows at full colour, and the composite reads the lightmap
// filtered smooth: uncapped, that much light would blend out of those pixels and wrap
// them in a hard pale rim. Capped, it's hot and no more.

uniform sampler2D lit : hint_screen_texture, filter_nearest, repeat_disable;
uniform float cap = 1.5;

void fragment() {
	COLOR = vec4(min(texture(lit, SCREEN_UV).rgb, vec3(cap)), 1.0);
}

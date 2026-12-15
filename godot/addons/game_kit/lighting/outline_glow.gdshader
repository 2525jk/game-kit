shader_type canvas_item;
// For a self-lit GlowMirror (see glow_mirror.gd): lights the lightmap in a thin band just
// outside a sprite's silhouette, so a border drawn there (glitch.gdshader's
// `outline_color`: viruses) glows in the dark. Filtered smooth (the mirror's self-lit
// copy is), so the band is soft and survives the light buffer's half resolution. With
// `outline_color2` set, the light is the border's anaglyph: the first colour off the
// silhouette's left edges, the second off its right ones, fading into each other round the
// tops and bottoms as the border does (outline_lean.gdshaderinc, `outline_fade`).
render_mode blend_add;

#include "res://addons/game_kit/shaders/outline_lean.gdshaderinc"

uniform vec4 outline_color = vec4(1.0);
uniform vec4 outline_color2 = vec4(0.0);
uniform float seed = 0.0;
// As glitch.gdshader's: how far round the border's facing the first colour fades into the second.
uniform float outline_fade : hint_range(0.05, 1.0) = 0.85;
uniform float energy = 1.0;
// (GlowMirror pushes this to every mirror's material; an outline doesn't use it.)
uniform float threshold = 0.0;

void fragment() {
	vec2 texel = TEXTURE_PIXEL_SIZE;
	float own = texture(TEXTURE, UV).a;
	float r = texture(TEXTURE, UV + vec2(texel.x, 0.0)).a;
	float l = texture(TEXTURE, UV - vec2(texel.x, 0.0)).a;
	float ur = texture(TEXTURE, UV + vec2(texel.x, -texel.y)).a;
	float dr = texture(TEXTURE, UV + texel).a;
	float ul = texture(TEXTURE, UV - texel).a;
	float dl = texture(TEXTURE, UV + vec2(-texel.x, texel.y)).a;
	float side = max(max(r, l), max(texture(TEXTURE, UV + vec2(0.0, texel.y)).a, texture(TEXTURE, UV - vec2(0.0, texel.y)).a));
	float corner = max(max(ur, dr), max(ul, dl));
	float edge = max(side, corner * 0.55) * (1.0 - own);
	vec4 tint = outline_color;
	if (outline_color2.a > 0.0 && edge > 0.0) {
		// > 0: the body is to the right (a left edge), as glitch.gdshader's `lean`.
		float lean = 0.0;
		OUTLINE_LEAN(TEXTURE, UV, texel, lean)
		lean *= dFdx(UV.x) < 0.0 ? -1.0 : 1.0;  // (on screen: a flipped sprite's UVs run backwards)
		tint = mix(outline_color, outline_color2, smoothstep(outline_fade, -outline_fade, lean));
	}
	COLOR = vec4(tint.rgb * tint.a * edge * energy * COLOR.a, 1.0);
}

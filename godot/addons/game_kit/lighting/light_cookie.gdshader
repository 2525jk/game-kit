shader_type canvas_item;
render_mode blend_add;
// A CookieLight's light (see cookie_light.gd): its pattern added into the lightmap after
// the light pass. light_cookie_shadow.gdshader is the other half (its shadow).

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
#include "res://addons/game_kit/lighting/light_cookie.gdshaderinc"

// The light's colour times its energy (can go over 1).
uniform vec3 tint = vec3(1.0);

void fragment() {
	vec4 at = cookie_uvs(UV, game_time);
	float pattern = cookie_mix(texture(TEXTURE, at.xy).r, texture(TEXTURE, at.zw).r);
	COLOR = vec4(tint * pattern * cookie_edge(UV), 1.0);
}

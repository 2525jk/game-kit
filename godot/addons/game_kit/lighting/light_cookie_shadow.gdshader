shader_type canvas_item;
render_mode blend_mul;
// A CookieLight's shadow (see cookie_light.gd): multiplies the light already in the
// lightmap by its pattern, so the pattern's dark parts (fan blades, the slats of blinds)
// darken even a fully lit spot. 1 outside its circle: no change there.

global uniform float game_time;  // the world's clock: stops while the game is paused (GameState.game_time)
#include "res://addons/game_kit/lighting/light_cookie.gdshaderinc"

// How dark the pattern's dark parts get what's there (0 = no shadow, 1 = black).
uniform float shadow : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	vec4 at = cookie_uvs(UV, game_time);
	float pattern = cookie_mix(texture(TEXTURE, at.xy).r, texture(TEXTURE, at.zw).r);
	COLOR = vec4(vec3(1.0 - shadow * (1.0 - pattern) * cookie_edge(UV)), 1.0);
}

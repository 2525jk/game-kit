// Shared by light_cookie.gdshader (adds the pattern's light) and
// light_cookie_shadow.gdshader (darkens what's there with its shadow): where a
// CookieLight's pattern is read from, and how much of it is left toward the edge of its
// circle. The sprite's texture is the cookie (white = light); it turns (spin), drifts
// (scroll) and can multiply in a second copy drifting the other way (shimmer). All on
// game_time, the world's clock. Each shader reads TEXTURE itself (built-in textures can't be passed into
// functions): see cookie_light() below.

// Radians per second.
uniform float spin = 0.0;
// Texture widths per second.
uniform vec2 scroll = vec2(0.0);
uniform bool shimmer = false;
// 0 = a hard-edged disc, 1 = fades all the way from the middle.
uniform float softness : hint_range(0.0, 1.0) = 0.5;
// Seconds added to the clock, so lights of the same kind aren't in step.
uniform float phase = 0.0;

// Where to read the pattern for this UV: the turned, drifting position (xy) and, for
// shimmer, the second copy's position (zw).
vec4 cookie_uvs(vec2 uv, float time) {
	vec2 from_centre = uv - 0.5;
	float t = time + phase;
	float a = t * spin;
	vec2 turned = vec2(cos(a) * from_centre.x - sin(a) * from_centre.y,
			sin(a) * from_centre.x + cos(a) * from_centre.y) + 0.5;
	return vec4(turned + scroll * t, turned * 1.37 - scroll * t * 0.8 + vec2(0.31, 0.17));
}

// The pattern's brightness from the two reads (the second only counts with shimmer).
float cookie_mix(float first, float second) {
	return shimmer ? first * (0.35 + 1.3 * second) : first;
}

// How much of the light is left at this UV: 1 in the middle, 0 at the rim.
float cookie_edge(vec2 uv) {
	return 1.0 - smoothstep(1.0 - softness, 1.0, length(uv - 0.5) * 2.0);
}

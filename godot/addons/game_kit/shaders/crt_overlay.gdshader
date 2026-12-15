shader_type canvas_item;
// The loadout screen's CRT glass (LoadoutMenu): drawn over everything on the screen.
// Darkens every other pixel row (scanlines) and the corners (vignette), adds faint
// flickering static, and lets a soft bright band roll slowly down the screen.

// Size of the screen in game pixels, so scanlines land on pixel rows.
uniform vec2 screen_size = vec2(604.0, 324.0);
uniform float scanline_strength = 0.13;
uniform float vignette_strength = 0.55;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 pixel = floor(UV * screen_size);
	float dark = mod(pixel.y, 2.0) * scanline_strength;
	vec2 centered = UV - 0.5;
	dark += smoothstep(0.35, 0.75, length(centered * vec2(1.0, 1.15))) * vignette_strength;
	dark += hash(pixel + floor(TIME * 24.0)) * 0.04;
	// The rolling band: a little lighter where it passes.
	float band = 1.0 - smoothstep(0.0, 0.06, abs(fract(UV.y - TIME * 0.09) - 0.5));
	float light = band * 0.045;
	float alpha = clamp(dark + light, 0.0, 1.0);
	vec3 col = alpha > 0.0 ? vec3(0.35, 0.65, 1.0) * (light / alpha) : vec3(0.0);
	COLOR = vec4(col, alpha);
}

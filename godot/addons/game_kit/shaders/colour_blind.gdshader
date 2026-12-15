shader_type canvas_item;
// Colour blind filter (Settings > Accessibility), over everything on screen. Daltonization:
// simulate how the screen looks with the chosen colour vision deficiency (Machado, Oliveira
// and Fernandes 2009, full severity, in linear RGB), take what that loses (the original
// minus the simulation) and move it into the channels that type still tells apart, so
// reds and greens (or blues and yellows) that would look the same pull apart in
// brightness and hue. `strength` blends from the plain screen (0) to the full correction.
// No TIME: nothing here animates.

uniform sampler2D screen: hint_screen_texture, filter_nearest;
// 1 protanopia (red-weak), 2 deuteranopia (green-weak), 3 tritanopia (blue-weak).
uniform int mode = 1;
uniform float strength: hint_range(0.0, 1.0) = 1.0;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

// The screen as the deficiency sees it (each row of the matrix dotted with the colour).
vec3 simulate(vec3 c) {
	if (mode == 1) {
		return vec3(dot(c, vec3(0.152286, 1.052583, -0.204868)),
				dot(c, vec3(0.114503, 0.786281, 0.099216)),
				dot(c, vec3(-0.003882, -0.048116, 1.051998)));
	}
	if (mode == 2) {
		return vec3(dot(c, vec3(0.367322, 0.860646, -0.227968)),
				dot(c, vec3(0.280085, 0.672501, 0.047413)),
				dot(c, vec3(-0.011820, 0.042940, 0.968881)));
	}
	return vec3(dot(c, vec3(1.255528, -0.076749, -0.178779)),
			dot(c, vec3(-0.078411, 0.930809, 0.147602)),
			dot(c, vec3(0.004733, 0.691367, 0.303900)));
}

// What was lost, shifted where it can be seen: red-green losses into green and blue,
// blue-yellow losses into red and green.
vec3 shift(vec3 lost) {
	if (mode == 3) {
		return vec3(lost.r + 0.7 * lost.b, lost.g + 0.7 * lost.b, 0.0);
	}
	return vec3(0.0, lost.g + 0.7 * lost.r, lost.b + 0.7 * lost.r);
}

void fragment() {
	vec4 seen = texture(screen, SCREEN_UV);
	vec3 c = to_linear(seen.rgb);
	vec3 corrected = clamp(c + shift(c - simulate(c)), 0.0, 1.0);
	COLOR = vec4(to_srgb(mix(c, corrected, strength)), 1.0);
}

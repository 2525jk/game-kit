shader_type canvas_item;
// Used by GlowMirror in the light buffer: keeps only a sprite's bright, saturated pixels
// (eyes, screens, LEDs, circuit traces) and adds them as light. Greys, whites and dark
// metal emit nothing, so existing art lights the room without separate glow maps.
render_mode blend_add;

// How bright the brightest channel must be to glow (0..1).
uniform float threshold = 0.55;
// How colourful it must be (0 = any grey would glow).
uniform float min_saturation = 0.35;
uniform float energy = 1.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float hi = max(c.r, max(c.g, c.b));
	float lo = min(c.r, min(c.g, c.b));
	float saturation = hi > 0.0 ? (hi - lo) / hi : 0.0;
	float glow = smoothstep(threshold, threshold + 0.15, hi)
			* smoothstep(min_saturation, min_saturation + 0.15, saturation) * c.a;
	COLOR = vec4(c.rgb * glow * energy * COLOR.a, 1.0);
}

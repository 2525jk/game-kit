// How a star twinkles, shared by the sky shaders (abyss, core_view, red_giant); the title's
// starfield (scripts/ui/starfield.gd, twinkle()) does the same in GDScript, so keep them in
// step. Each star, from its hash `h` (0..1), has a personality of its own:
//   breathing (35%)    two slow sines out of step, so it never quite repeats;
//   wandering (30%)    smooth noise in two octaves: drifting brighter and dimmer at random;
//   glimmering (20%)   steady and a little dim, now and then (some of its periods, at a
//                      moment of their own) swelling to full and settling back;
//   eclipsing (10%)    full, then once every 12 to 24 s fading almost out and back;
//   steady (5%)        barely moving.
// Rates, depths and phases vary by star too. Returns its brightness, 0 (out) .. 1 (full).
// Calm (the lighting rules): every change is eased and takes about a second or more.

float twinkle_hash(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453);
}

// Smooth 1D value noise, 0..1.
float twinkle_noise(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(twinkle_hash(i), twinkle_hash(i + 1.0), f);
}

// An eased bump, 0 away from `centre`, 1 on it, `half_width` either side (all in 0..1 units).
float twinkle_bump(float u, float centre, float half_width) {
	float b = clamp(1.0 - abs(u - centre) / half_width, 0.0, 1.0);
	return b * b * (3.0 - 2.0 * b);
}

float twinkle(float h, float t) {
	float kind = fract(h * 91.7);
	float a = fract(h * 13.37);
	float b = fract(h * 57.91);
	float phase = h * 40.0;
	if (kind < 0.35) {
		float w = 0.35 + a * 0.9;
		float s = 0.6 * sin(t * w + phase) + 0.4 * sin(t * w * 2.37 + phase * 1.7);
		return 0.68 + 0.32 * s * (0.6 + 0.4 * b);
	}
	if (kind < 0.65) {
		float r = 0.18 + b * 0.27;
		float n = 0.7 * twinkle_noise(t * r + phase) + 0.3 * twinkle_noise(t * r * 1.9 + phase * 3.1);
		return mix(0.3 + 0.3 * a, 1.0, smoothstep(0.1, 0.9, n));
	}
	if (kind < 0.85) {
		float period = 4.0 + a * 6.0;
		float clock = t / period + phase;
		float k = floor(clock);
		float shows = step(0.4, twinkle_hash(k + h * 17.0));  // (some periods only)
		float centre = 0.25 + 0.5 * twinkle_hash(k * 3.7 + h * 5.0);
		float swell = twinkle_bump(fract(clock), centre, 0.18) * shows;
		return 0.62 + 0.06 * sin(t * (0.3 + b * 0.4) + phase) + 0.32 * swell;
	}
	if (kind < 0.95) {
		float period = 12.0 + a * 12.0;
		float dip = twinkle_bump(fract(t / period + phase), 0.5, 2.6 / period);
		return 1.0 - 0.85 * dip;
	}
	return 0.94 + 0.06 * sin(t * 0.3 + phase);
}

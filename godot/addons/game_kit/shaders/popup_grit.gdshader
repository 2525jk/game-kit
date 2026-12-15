shader_type canvas_item;
// Age on a minigame's pop-up (minigame_window.gd's `_grit`, a full-screen rect over the
// window's frame and under the minigame's screen): laid over the window and the stale
// copies behind it, everywhere but the screen itself:
//   grain       every pixel a little darker or not, fixed, with a faint shimmer
//   texture     blotches of stain, and fine streaks along the frame
//   dust        pale specks, a few bigger ones, and short scratches
//   dead pixels black ones, and a few stuck on in a colour of their own, breathing
//   wear        the outer edge chipped, a pixel gone here and there
//   noise       a faint flutter over all of it
// Everything is fixed to the window (hashes of the pixel), so it's the same grime every
// time. `clock` is the window's own time (it holds with the window): the engine's isn't
// read. Reduce Flashing stills the shimmer, the flutter and the stuck pixels' breath.

// The window's rect on the screen (x, y, width, height), in pixels, the stale copies behind
// it (how many, each one's step from the last), and the minigame's screen, left clean.
uniform vec2 screen_size = vec2(640.0, 360.0);
uniform vec4 window_rect = vec4(80.0, 45.0, 480.0, 270.0);
uniform float copies = 2.0;
uniform vec2 cascade = vec2(-7.0, -7.0);
uniform vec4 clean_rect = vec4(90.0, 67.0, 460.0, 226.0);
// The dust's colour (a pale tone of the window's).
uniform vec3 dust_colour : source_color = vec3(0.8, 0.7, 0.95);
// How much of each (0 none).
uniform float grain : hint_range(0.0, 1.0) = 0.26;
uniform float stain : hint_range(0.0, 1.0) = 0.3;
uniform float streaks : hint_range(0.0, 1.0) = 0.16;
uniform float dust : hint_range(0.0, 1.0) = 0.5;
uniform float scratches : hint_range(0.0, 1.0) = 0.4;
uniform float dead : hint_range(0.0, 1.0) = 0.5;
uniform float chipped : hint_range(0.0, 1.0) = 0.3;
uniform float flutter : hint_range(0.0, 0.3) = 0.05;
uniform float clock = 0.0;
global uniform float calm_flashes;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float patches(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Whether `at` is in the rect (x, y, width, height), and how far in from its edge.
float inside(vec2 at, vec4 rect) {
	vec2 from_edge = min(at - rect.xy, rect.xy + rect.zw - 1.0 - at);
	return min(from_edge.x, from_edge.y);
}

void fragment() {
	vec2 at = floor(UV * screen_size);
	// On the window, or on one of the copies behind it; never on the screen.
	float depth = inside(at, window_rect);
	for (float copy = 1.0; copy <= copies; copy += 1.0) {
		depth = max(depth, inside(at, vec4(window_rect.xy + cascade * copy, window_rect.zw)));
	}
	if (depth < 0.0 || inside(at, clean_rect) >= 0.0) {
		discard;
	}
	float still = 1.0 - calm_flashes;
	float beat = floor(clock * 9.0);

	// What darkens: grain, stains, streaks along the frame, chips out of its edge.
	float dark = grain * hash(at) * (0.75 + 0.25 * still * hash(at + vec2(beat, beat * 3.0)));
	dark += stain * smoothstep(0.5, 0.85, patches(at / 23.0)) * (0.6 + 0.4 * patches(at / 5.0));
	dark += streaks * smoothstep(0.55, 1.0, hash(vec2(floor(at.x / 9.0) + 3.0, at.y)) * hash(vec2(at.y, 7.0)));
	dark = max(dark, step(depth, 0.5) * step(1.0 - chipped, hash(vec2(floor((at.x + at.y) / 2.0), at.x - at.y))) * 0.85);
	dark = max(dark, step(1.0 - 0.0016 * dead, hash(at + 77.0)));  // dead pixels
	dark = clamp(dark + flutter * still * (hash(at * 1.3 + vec2(beat * 5.0, beat)) - 0.5), 0.0, 1.0);

	// What lightens: dust specks (some two pixels across), and scratches.
	float pale = step(1.0 - 0.012 * dust, hash(at + 31.0)) * 0.42;
	pale = max(pale, step(1.0 - 0.006 * dust, hash(floor(at / 2.0) + 53.0)) * 0.3);
	vec2 cell = floor(at / vec2(34.0, 13.0));
	if (hash(cell + 5.0) < 0.3 * scratches) {
		vec2 in_cell = at - cell * vec2(34.0, 13.0);
		float start = hash(cell + 9.0) * 12.0;
		float along = in_cell.x - start;
		float scratch_y = 2.0 + hash(cell + 13.0) * 8.0 + along * (hash(cell + 21.0) - 0.5) * 0.7;
		if (along >= 0.0 && along < 8.0 + hash(cell + 2.0) * 14.0 && abs(in_cell.y - scratch_y) < 0.5) {
			pale = max(pale, 0.3);
		}
	}
	vec3 light = dust_colour;
	// Pixels stuck on, each in a colour of its own, breathing slowly.
	if (hash(at + 131.0) > 1.0 - 0.0012 * dead) {
		float which = hash(at + 3.0);
		light = which < 0.34 ? vec3(1.0, 0.15, 0.3) : (which < 0.67 ? vec3(0.2, 1.0, 0.75) : vec3(0.35, 0.55, 1.0));
		pale = 0.75 + 0.25 * sin(clock * (0.8 + hash(at) * 1.2) + hash(at + 1.0) * 6.283) * still;
	}

	// Darkening first, the pale things over it.
	float alpha = 1.0 - (1.0 - dark) * (1.0 - pale);
	COLOR = vec4(light * pale / max(alpha, 0.0001), alpha);
}

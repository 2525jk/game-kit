shader_type canvas_item;
// An ornate geometric circuit frame round the screen's edges behind the title, pause and
// death screens (CircuitFx.backdrop()), with light pulses flowing outward from the middle
// of each edge now and then. The texture is data, not colours (see
// generate_art.make_menu_traces()):
//   R = 0 off the frame
//       1..127: static ornament (no pulses), R/127 of the trace colour
//       128 + id: a trace; id = route (0..31) + 32 on the bottom half + 64 if dim
//   G, B = distance along the route in px (high byte, low byte)
//   A = the pixel's weight: its share of the line's opacity (heavy rules, soft edges,
//       faint fills, tapering scrolls, a slight patina); pulses keep part of their glow
//       on light pixels (PULSE_FLOOR) so they still read there.
// Drawn on a white ColorRect the size of the screen, so the node's modulate fades it. The
// M map wears a smaller copy (map_traces.png, FloorMap) that draws itself in as it opens.
// Some routes can be alive (`living_from`, off by default): the title screen's frame
// (title_traces.png, generate_art.make_title_traces()) is the circuit overgrown, and its
// living routes (route id >= living_from) are drawn in `vein_color` and carry the floor
// card's heartbeat (floor_veins.gdshader) instead of pulses: a lub and a softer dub every
// `beat` s, running out from distance 0 (the medallions' hearts).

uniform sampler2D traces : filter_nearest;
uniform vec4 trace_color : source_color = vec4(0.29, 0.353, 0.47, 0.6);
uniform vec4 pulse_color : source_color = vec4(0.45, 0.937, 0.969, 1.0);
// How bright the dim traces are next to the bright ones.
uniform float dim_share = 0.65;
// Pixels per second a pulse travels.
uniform float speed = 80.0;
// Pixels between the slots a pulse can ride in on one route.
uniform float spacing = 260.0;
uniform float pulse_length = 10.0;
// Share of the slots that carry a pulse (lower = calmer).
uniform float lit_share = 0.08;
// Drawing in: how far along its route (px) each trace has grown so far, a bright head at
// its tip; the static ornament fades in over the first DRAW_IN_FADE px. Left at its
// default the frame is whole.
uniform float draw_in = 100000.0;
const float DRAW_IN_FADE = 160.0;
const float DRAW_IN_HEAD = 6.0;
// A pulse's glow on a pixel of no weight, as a share of its glow on a full one.
const float PULSE_FLOOR = 0.45;
// Living routes: the route ids (0..31) from which a trace is living tissue (32: none).
uniform float living_from = 32.0;
uniform vec4 vein_color : source_color = vec4(0.55, 0.68, 0.8, 0.5);
uniform vec4 beat_color : source_color = vec4(1.0, 0.35, 0.45, 1.0);
uniform float beat = 1.5;
uniform float dub_delay = 0.26;
uniform float beat_speed = 150.0;
uniform float glow_time = 0.16;

// A heartbeat's glow `age` s after its front left the hearts (see floor_veins.gdshader).
float heartbeat(float age) {
	float a = mod(age, beat);
	return ceil(max(0.0, 1.0 - a / glow_time) * 3.0) / 3.0;
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	vec4 data = texture(traces, UV);
	float r = floor(data.r * 255.0 + 0.5);
	float weight = data.a;
	vec4 result = vec4(0.0);
	if (r >= 128.0) {
		float id = r - 128.0;
		bool living = mod(id, 32.0) >= living_from;
		vec4 line = living ? vein_color : trace_color;
		vec4 hot = living ? beat_color : pulse_color;
		vec4 base = vec4(line.rgb, line.a * (id >= 64.0 ? dim_share : 1.0) * weight);
		vec4 pulse = vec4(hot.rgb, hot.a * mix(PULSE_FLOOR, 1.0, weight));
		float dist = floor(data.g * 255.0 + 0.5) * 256.0 + floor(data.b * 255.0 + 0.5);
		float glow;
		if (living) {
			float age = TIME - dist / beat_speed;
			glow = max(heartbeat(age), 0.6 * heartbeat(age - dub_delay));
		} else {
			// Pulse heads move up the route; x is how far this pixel is behind the latest one.
			float x = TIME * speed + id * 53.0 - dist;
			float slot = floor(x / spacing);
			float behind = x - slot * spacing;
			float lit = step(hash(slot * 12.9898 + id * 78.233), lit_share);
			glow = lit * max(0.0, 1.0 - behind / pulse_length);
			glow = ceil(glow * 3.0) / 3.0;  // a few hard steps, like the pixel art
		}
		glow = max(glow, step(draw_in - DRAW_IN_HEAD, dist));  // (the tip of a trace drawing in)
		result = mix(base, pulse, glow) * step(dist, draw_in);
	} else if (r > 0.5) {
		result = vec4(trace_color.rgb, trace_color.a * r / 127.0 * weight * clamp(draw_in / DRAW_IN_FADE, 0.0, 1.0));
	}
	COLOR = result * COLOR;
}

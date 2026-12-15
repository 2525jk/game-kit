shader_type canvas_item;
render_mode blend_add;
// The title sky's aurora and the star's corona (scripts/ui/aurora.gd drives it), added
// over the nebula and under the stars. Curtains of light hang low in the bottom right of
// the sky, each a bright hem low down with rays rising off it, green-cyan at the hem fading
// to violet and rose up top, swaying, drifting and waving up and down in segments of
// their own (segments()). The star that lights the ship sits off the top-left corner
// (`sun`): its corona's streamers turn slowly. `flare` (0..1, an eased swell from the
// script) is a solar flare of the red giant in the upper right (`flare_from`): the aurora
// brightens and rises a little, as if the flare's wind hit it, and the giant throws out
// tendrils of radiation: streaks of plasma launched one after another from the top of a
// fan opening leftward to its bottom, so the burst sweeps down the sky, each racing out
// across the screen. A streak is a bright knot of a head with a cross
// glint, then a braid of two filaments twisting round each other that fray apart and fade
// out toward the tail (which stretches as it goes), wrapped in a soft red glow, shedding
// sparks that drift away from it; white-gold at the head, cooling through amber to rose
// down the tail. Where the radiation's front passes through the aurora it flares up.
// Everything is cut into a few flat steps with Ben-Day halftone dots between them on
// whole pixels, the comic look of the game's lighting.

uniform vec2 size = vec2(640.0, 360.0);       // the rect's size in px (one px per game pixel)
uniform float flare : hint_range(0.0, 1.0) = 0.0;
uniform float strength = 0.55;                // the aurora's brightness at full
uniform float visibility : hint_range(0.0, 1.0) = 1.0;  // how much of it shows (the script fades it in and out)
uniform vec4 hem_color : source_color = vec4(0.451, 0.937, 0.969, 1.0);  // 73eff7
uniform vec4 green_color : source_color = vec4(0.22, 0.718, 0.392, 1.0); // 38b764
uniform vec4 top_color : source_color = vec4(0.365, 0.153, 0.365, 1.0);  // 5d275d
uniform vec4 rose_color : source_color = vec4(0.71, 0.314, 0.533, 1.0);  // b55088
uniform vec2 sun = vec2(-24.0, -30.0);        // the star, off the top-left corner (px)
uniform vec2 flare_from = vec2(669.0, -239.0); // where the flares set out from: the red giant's middle (px)
uniform float flare_limb = 440.0;             // ...and its radius: the streaks and the front start at its limb (px)
uniform float corona_reach = 150.0;           // how far its glow reaches (px)
uniform vec4 corona_hot : source_color = vec4(1.0, 0.914, 0.69, 1.0);    // ffe9b0
uniform vec4 corona_warm : source_color = vec4(0.937, 0.49, 0.341, 1.0); // ef7d57
uniform vec4 corona_red : source_color = vec4(0.635, 0.149, 0.2, 1.0);   // a22633
uniform float steps = 4.0;                    // flat steps of light
uniform float burst = 100.0;                  // s since this flare began
uniform float front_speed = 240.0;            // how fast the radiation's front travels (px/s)
uniform float tail_length = 150.0;            // a streak's tail at launch (px)...
uniform float tail_stretch = 0.3;             // ...growing by this share of how far it's gone
uniform vec4 tendril_tip : source_color = vec4(1.0, 0.467, 0.659, 1.0);   // ff77a8
uniform vec4 tendril_amber : source_color = vec4(1.0, 0.804, 0.459, 1.0); // ffcd75
uniform vec4 tendril_glow : source_color = vec4(0.545, 0.0, 0.188, 1.0);  // 8c0030
// Behind the title text and the menu (x0, y0, x1, y1 px) the streaks dim to `quiet`,
// so both stay readable as the radiation passes under them.
uniform vec4 title_rect = vec4(128.0, 29.0, 512.0, 149.0);
uniform vec4 menu_rect = vec4(230.0, 149.0, 413.0, 320.0);
uniform float quiet = 0.35;
// The streaks: (angle out of the giant in rad, speed px/s, wave seed, launch delay s).
// A fan out of the limb that's on screen, from its top end (2.64, toward the left) down
// to its bottom end (1.67, straight down): the sky left of the giant and under it.
const int TENDRILS = 10;
const vec4 TENDRIL[TENDRILS] = {
	vec4(2.64, 250.0, 0.13, 0.00), vec4(2.53, 232.0, 0.71, 0.14), vec4(2.42, 262.0, 0.37, 0.28),
	vec4(2.31, 226.0, 0.82, 0.42), vec4(2.21, 248.0, 0.55, 0.56), vec4(2.10, 236.0, 0.28, 0.70),
	vec4(1.99, 222.0, 0.62, 0.84), vec4(1.88, 240.0, 0.46, 0.98), vec4(1.78, 228.0, 0.91, 1.12),
	vec4(1.67, 218.0, 0.04, 1.26)
};

// Ben-Day dots on a 45 degree screen: 1 where a dot of coverage f (0..1) covers pixel p.
float halftone(vec2 p, float f) {
	float cell = 1.6;
	vec2 uv = vec2(p.x + p.y + 0.5, p.x - p.y + 0.5) / (2.0 * cell);
	vec2 d = uv - round(uv);
	return 1.0 - step(f, dot(d, d) / 0.5);              // (no light, no dot)
}

// Light cut into `steps` flat levels, halftone dots carrying it from one to the next.
float posterize(vec2 p, float light) {
	float v = clamp(light, 0.0, 1.0) * steps;
	float level = floor(v);
	return (level + halftone(p, v - level)) / steps;
}

// The curtains wave up and down in segments: each is cut into lengths of uneven width
// (about `segment_width` px), every one bobbing on a swell of its own (`segment_lift` px
// high at most, `segment_period` s for the slowest to the quickest), neighbours blending
// across their seam so the hem stays whole, and small ripples running along between them.
uniform float segment_width = 75.0;
uniform vec2 segment_lift = vec2(4.0, 10.0);
uniform vec2 segment_period = vec2(12.0, 4.0);
uniform float ripple = 2.0;

// An integer (PCG) hash, 0..1: a segment gets exactly the same values whichever side of
// a seam asks (a sin() hash amplifies the GPU's rounding into seams between segments).
float segment_hash(float i, float phase, uint salt) {
	uint v = uint(int(i) + 4096) * 4u + salt + uint(phase * 10.0 + 0.5) * 65536u;
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return float((word >> 22u) ^ word) / 4294967295.0;
}

// How far segment i of a curtain (`phase` tells the curtains apart) has risen, in px.
float segment_rise(float i, float phase, float t) {
	float lift = mix(segment_lift.x, segment_lift.y, segment_hash(i, phase, 0u));
	float period = mix(segment_period.x, segment_period.y, segment_hash(i, phase, 1u));
	return lift * sin(t * TAU / period + TAU * segment_hash(i, phase, 2u));
}

// The rise at x: the segment's own, eased into the next one's over the last part of it.
float segments(float x, float phase, float t) {
	float u = (x + 30.0 * sin(x * 0.007 + phase * 3.0)) / segment_width;   // (uneven cuts)
	float i = floor(u);
	float blend = smoothstep(0.5, 1.0, u - i);
	return mix(segment_rise(i, phase, t), segment_rise(i + 1.0, phase, t), blend);
}

// One curtain: its hem runs along `base` px down at x 0, sloping `slope`, swaying and
// waving up and down in segments (a rising segment's rays reach a little higher and
// brighter). Returns (light, height up the curtain 0..1).
vec2 curtain(vec2 p, float base, float slope, float height, float phase, float t) {
	float sway = 9.0 * sin(p.x * 0.012 + t * 0.11 + phase)
			+ 4.0 * sin(p.x * 0.031 - t * 0.17 + phase * 2.3)
			+ 1.5 * sin(p.x * 0.09 + t * 0.29 + phase * 0.7);
	float rise = segments(p.x, phase, t);
	float lifted = clamp(rise / segment_lift.y, -1.0, 1.0);
	height *= 1.0 + 0.3 * lifted;
	float hem = base + p.x * slope + sway - rise - ripple * sin(p.x * 0.06 - t * 1.3 + phase) - flare * 6.0;
	float above = hem - p.y;                                  // px above the hem
	if (above < -3.0 || above > height * 1.6) {
		return vec2(0.0);
	}
	float glow = above < 0.0 ? smoothstep(-3.0, 0.0, above) : exp(-above / height);
	glow += above >= 0.0 ? 0.6 * exp(-above / 3.0) : 0.0;     // the bright hem
	glow *= 1.0 + 0.2 * lifted;
	// Rays: vertical folds that drift along the curtain and breathe.
	float fold = 0.5 + 0.5 * sin(p.x * 0.42 + 3.0 * sin(p.x * 0.05 + t * 0.07 + phase) + t * 0.23);
	float folds = 0.45 + 0.55 * fold * (0.7 + 0.3 * sin(p.x * 0.13 - t * 0.19 + phase));
	return vec2(glow * folds, clamp(above / (height * 1.4), 0.0, 1.0));
}

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453);
}

// 1 inside rect r (x0, y0, x1, y1), easing to 0 over 12 px outside it.
float inside(vec2 p, vec4 r) {
	vec2 a = smoothstep(r.xy - 12.0, r.xy, p) * (1.0 - smoothstep(r.zw, r.zw + 12.0, p));
	return a.x * a.y;
}

// One streak at polar (r from the star, angle), `age` s after its launch. Returns
// (core light, glow light, u: 0 at the head .. 1 at the tail's end). Besides flying, each
// streak lives on its own rhythm (its seed `spec.z`): its tail lashes like a ribbon (a
// wave running back down it, wider toward the end), its two filaments drift apart and
// back together, pulses of light run back along it from the head, its head breathes
// (the knot and the glint's arms swelling and settling), its glow swells and its sparks
// twinkle, all on smooth swells (calm: nothing blinks).
vec3 streak(vec2 polar, vec4 spec, float t, float age) {
	vec3 none = vec3(0.0, 0.0, 1.0);
	if (age <= 0.0) {
		return none;
	}
	float head = flare_limb + age * spec.y;
	float tail = tail_length + tail_stretch * (head - flare_limb);
	float r = polar.x;
	float behind = head - r;                                  // px back from the head
	if (behind < -8.0 || behind > tail) {
		return none;
	}
	float u = clamp(behind / tail, 0.0, 1.0);
	float s = spec.z;
	// The path bends more the further out it gets; its waves ride along with the head
	// (a little slower, so the streak undulates as it flies) and the whole swings slowly.
	float k = max(r - flare_limb, 0.0) / 700.0;
	float rel = r - head * 0.8;
	float phi = spec.x + k * (0.05 * sin(age * 0.7 + s * 6.0) + 0.06 * sin(rel * 0.011 + s * 9.0)
			+ 0.02 * sin(rel * 0.04 - t * 1.6 + s * 4.0)) + k * k * (s - 0.5) * 0.1;
	if (cos(polar.y - phi) <= 0.0) {
		return none;                                          // (the far side of the star)
	}
	float d = r * sin(polar.y - phi);                         // signed px across it
	// The tail lashes: a wave running back down it, wider toward its end.
	d -= u * (2.0 + 2.5 * u) * sin(behind * 0.03 - t * 2.4 + s * 7.0);
	// The braid: two filaments twisting round the path, fraying apart toward the tail,
	// drifting apart and back together as it flies.
	float spread = (1.3 + 3.2 * u) * (0.75 + 0.35 * sin(t * 1.3 + s * 5.0));
	float twist = sin(behind * 0.055 - t * 2.2 + s * 5.0) * spread;
	float w = mix(1.3, 0.55, u);
	float one = 1.0 - smoothstep(w * 0.5, w + 0.6, abs(d - twist));
	float two = 1.0 - smoothstep(w * 0.4, w + 0.4, abs(d + twist * 0.8));
	float fade = pow(1.0 - u, 1.8);                           // brightest at the head
	// Pulses of light running back along it from the head.
	float pulses = 0.72 + 0.28 * sin(behind * 0.09 - age * 7.0 + s * 10.0);
	float core = max(one, two * 0.75) * fade * mix(1.0, pulses, smoothstep(0.02, 0.15, u));
	float breathe = 0.5 + 0.5 * sin(t * mix(4.5, 6.5, s) + s * 13.0);   // its own rhythm, about a second
	float glow = max(0.0, exp(-abs(d) / (2.2 + 3.5 * u)) - 0.12) * 0.7 * pow(1.0 - u, 1.3)
			* (0.85 + 0.25 * breathe);
	// The head: a bright knot with a small cross glint (along and across the streak), the
	// knot and the glint's arms swelling and settling.
	float knot = 1.0 - smoothstep(1.0 + 0.5 * breathe, 2.4 + 0.8 * breathe, length(vec2(behind, d)));
	float glint = max((1.0 - step(0.75, abs(d))) * (1.0 - smoothstep(1.0, 4.5 + 3.0 * breathe, abs(behind))),
			(1.0 - step(0.75, abs(behind))) * (1.0 - smoothstep(1.0, 3.0 + 2.5 * breathe, abs(d))));
	core = max(core, max(knot, glint * 0.85));
	glow += (1.0 - smoothstep(0.0, 6.0 + 2.0 * breathe, length(vec2(behind, d)))) * 0.6;
	// Sparks shed along the way: they stay where they fell and drift off sideways as the
	// streak moves on, dimming with it.
	float cell = floor(r / 6.0);
	float h = hash(vec2(cell, s * 91.0));
	float off = (hash(vec2(cell * 1.3, s * 17.0)) - 0.5) * (3.0 + 26.0 * u);
	float along = (cell + h) * 6.0;
	float spark = (1.0 - step(0.75, abs(r - along))) * (1.0 - step(0.75, abs(d - off))) * step(0.5, h);
	float twinkle = 0.55 + 0.45 * sin(t * 2.6 + cell * 1.7 + s * 3.0);
	core = max(core, spark * (1.0 - u) * 0.9 * twinkle);
	return vec3(core, glow, u);
}

void fragment() {
	vec2 p = floor(UV * size);
	float t = TIME;
	// The aurora: two curtains low in the bottom right of the sky, under the red giant and
	// right of the menu, fading out toward the menu on the left, above, and at the
	// screen's edges.
	vec2 a = curtain(p, 222.0, 0.15, 30.0, 0.0, t);
	vec2 b = curtain(p, 250.0, 0.13, 20.0, 2.1, t * 1.15);
	float reach = smoothstep(415.0, 500.0, p.x) * (1.0 - smoothstep(615.0, 640.0, p.x))
			* smoothstep(200.0, 245.0, p.y) * (1.0 - smoothstep(348.0, 360.0, p.y));
	// The radiation's front: where it passes through the aurora, the aurora flares up.
	float front = flare_limb + burst * front_speed;   // (the streaks' average pace)
	float from_giant = length(p - flare_from);
	float shock = flare * exp(-pow((from_giant - front) / 45.0, 2.0));
	float aurora = (a.x + 0.7 * b.x) * reach * strength * visibility * (1.0 + 0.9 * flare + 1.6 * shock);
	float up = a.x + b.x > 0.0 ? (a.x * a.y + b.x * b.y) / (a.x + b.x) : 0.0;
	vec3 hem = mix(hem_color.rgb, green_color.rgb, 0.5 + 0.5 * sin(p.x * 0.02 + t * 0.05));
	vec3 high = mix(top_color.rgb, rose_color.rgb, 0.5 + 0.5 * sin(p.x * 0.015 - t * 0.04 + 1.0));
	vec3 aurora_color = mix(hem, high, smoothstep(0.15, 0.85, up));
	// The corona: the star's glow with slowly turning streamers.
	vec2 off = p - sun;
	float dist = length(off);
	float angle = atan(off.y, off.x);
	float streamers = 0.6 + 0.4 * sin(angle * 9.0 + t * 0.05) * sin(angle * 4.0 - t * 0.08 + 1.3);
	float corona_len = corona_reach * (0.75 + 0.35 * streamers);
	float corona = exp(-dist / (corona_len * 0.42)) * 0.75;
	corona = max(0.0, corona - 0.06) / 0.94;                  // (its faint far edge trimmed off)
	vec3 corona_color = mix(corona_red.rgb, corona_warm.rgb, smoothstep(0.08, 0.5, corona));

	// The streaks of radiation, while this flare's are on their way.
	float core = 0.0;
	float glow = 0.0;
	float cooled = 1.0;
	if (burst < 9.0) {
		vec2 from = p - flare_from;
		vec2 polar = vec2(length(from), atan(from.y, from.x));
		for (int i = 0; i < TENDRILS; i++) {
			vec3 s = streak(polar, TENDRIL[i], t, burst - TENDRIL[i].w);
			if (s.x > core) {
				core = s.x;
				cooled = s.z;
			}
			glow += s.y;
		}
	}
	float hush = mix(1.0, quiet, max(inside(p, title_rect), inside(p, menu_rect)));
	vec3 ray_color = mix(vec3(1.0, 0.97, 0.88), corona_hot.rgb, smoothstep(0.0, 0.08, cooled));
	ray_color = mix(ray_color, tendril_amber.rgb, smoothstep(0.08, 0.3, cooled));
	ray_color = mix(ray_color, corona_warm.rgb, smoothstep(0.3, 0.55, cooled));
	ray_color = mix(ray_color, tendril_tip.rgb, smoothstep(0.55, 0.9, cooled));

	float aurora_light = posterize(p, aurora);
	float corona_light = posterize(p, corona);
	float core_light = posterize(p, core * hush);
	float glow_light = posterize(p, clamp(glow, 0.0, 1.0) * 0.55 * hush);
	vec3 rays = max(ray_color * core_light, tendril_glow.rgb * glow_light);
	COLOR = vec4(aurora_color * aurora_light + corona_color * corona_light + rays, 1.0);
}

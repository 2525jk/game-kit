shader_type canvas_item;
// The glass of an old monochrome monitor, over a minigame's screen (minigame_window.gd).
// The screen is drawn in beam strengths (greys); this turns them into the one `ink` colour
// on black and puts the tube round them:
//   the tube    its bulge (a fisheye, the picture's corners falling off the glass), scan
//               lines bent with it, a hum bar rolling down, the phosphor's glow, a faint
//               ghost of the picture beside itself, a vignette, a warm-up as it comes on
//   the magnet  rows pulled sideways: a slow sway all the time, a wave of distortion
//               sweeping down the screen every few seconds, and a ringing as it switches on
//   the signal  static in drifting patches and in the magnet's wave (specks of light, and
//               the beam itself breaking up there), and a fine noise over everything
//   the neon   lines a few pixels thick (a bright core, softer sides), the core burning
//               white-hot, the sides a deeper, richer ink, a wide bloom round every line,
//               colour fringes toward the glass's edges, a faint phosphor grille, and a
//               sheen of light on the curved glass
// and, for a minigame that asks (minigame.gd's `wear`, `glitch`), an older tube (tired
// patches, grain) and a worse signal (torn rows, dropouts, specks).
// The sky round a minigame's playable frame (minigame.gd: snow, stars) is not the beam: it's
// drawn in green and blue with no red, and shows white, or where its blue is up, iridescent
// (the comic look's thin film, its bands drifting across the screen). It's behind the same
// glass, so everything that dims the beam dims it too.
// `clock` is the window's own time and `lit` the seconds since the screen came on (both
// hold with the window): the engine's clock isn't read. Reduce Flashing calms what moves.

uniform vec4 ink : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float clock = 0.0;
uniform float lit = 10.0;
// The sky: its gain, how strongly its iridescent parts take the film's colours, the film's
// phase a pixel across and down (so its bands are a few stars wide), and its drift a second.
uniform float sky_gain : hint_range(0.0, 2.0) = 1.2;
uniform float film_strength : hint_range(0.0, 1.0) = 0.9;
uniform vec2 film_scale = vec2(0.013, 0.008);
uniform float film_drift = 0.09;
#include "res://addons/game_kit/shaders/thin_film.gdshaderinc"
// The beam: how far round a spot it's looked for (pixels), and its gain.
uniform float beam_width : hint_range(0.0, 1.0) = 0.3;
uniform float beam_gain : hint_range(1.0, 2.0) = 1.3;
// How strongly the phosphor glows round a line.
uniform float glow : hint_range(0.0, 3.0) = 1.5;
// The neon. How bright a line's sides are beside its core (its thickness: a pixel each side
// at `beam_spread`, corner pixels at half of it); how white its core burns (`hot_core`, from
// `hot_from` of full strength up) and how much deeper the ink is on its sides (`deep_sides`,
// the ink raised to a power: richer, darker).
uniform float beam_spread : hint_range(0.0, 1.0) = 0.8;
// A second ring of thickness, two pixels out, at this share of the line.
uniform float beam_spread_far : hint_range(0.0, 1.0) = 0.42;
uniform float hot_core : hint_range(0.0, 1.0) = 0.55;
uniform float hot_from : hint_range(0.0, 1.0) = 0.7;
uniform float deep_sides : hint_range(1.0, 3.0) = 1.8;
// The bloom: a wide soft light round every line, `bloom_reach` pixels out.
uniform float bloom : hint_range(0.0, 2.0) = 1.0;
uniform float bloom_reach = 9.0;
// Colour fringes: red and blue read this many pixels apart at the glass's edges (none in its middle).
uniform float fringe : hint_range(0.0, 3.0) = 0.8;
// How strong a fringe shows beside the line it splits from.
uniform float fringe_strength : hint_range(0.0, 1.0) = 0.45;
// The phosphor grille: how much the stripes of a colour's own phosphor dim the other two.
uniform float grille : hint_range(0.0, 0.5) = 0.14;
// The glass's sheen: a soft highlight up on its left, and a faint band of reflected light.
uniform float sheen : hint_range(0.0, 0.3) = 0.07;
// Animation. The glow breathes (`breathe` of it, over `breathe_period` seconds); the beam
// redraws the picture in a bright band sweeping down every `refresh_period` seconds
// (`refresh`); current ripples along the lines (`current`, a slow wave drifting across).
uniform float breathe : hint_range(0.0, 0.5) = 0.18;
uniform float breathe_period = 2.6;
uniform float refresh : hint_range(0.0, 1.0) = 0.35;
uniform float refresh_period = 2.2;
uniform float current : hint_range(0.0, 0.4) = 0.12;
// Magnetic interference: faint rolling bars across the picture (`interference`), and in the
// magnet's wave the colours tearing further apart (`wave_fringe` pixels) and the bloom
// flaring (`wave_flare`).
uniform float interference : hint_range(0.0, 0.4) = 0.1;
uniform float wave_fringe : hint_range(0.0, 6.0) = 3.0;
uniform float wave_flare : hint_range(0.0, 2.0) = 0.8;
// Beam strength treated as dark: what an 8-bit fade never quite clears.
uniform float residue : hint_range(0.0, 0.2) = 0.03;
// The tube's own faint light, and how far it falls off toward the corners.
uniform float glass : hint_range(0.0, 0.2) = 0.035;
uniform float vignette : hint_range(0.0, 1.0) = 0.45;
// A slow shimmer in the beam.
uniform float shimmer : hint_range(0.0, 0.2) = 0.04;

// The tube's bulge: how much further out the picture's sides are drawn than its middle.
uniform float bulge : hint_range(0.0, 0.4) = 0.09;
// Scan lines: how much darker every other row of the picture is.
uniform float scanlines : hint_range(0.0, 1.0) = 0.22;
// The hum bar: how much it dims the picture, and seconds to roll down the screen.
uniform float hum : hint_range(0.0, 0.5) = 0.1;
uniform float hum_period = 4.5;
// The picture's ghost: its strength, and how many pixels to its right.
uniform float ghost : hint_range(0.0, 0.5) = 0.12;
uniform float ghost_offset = 4.0;
// Seconds the screen takes to come up to brightness.
uniform float warm_up = 0.3;

// The magnet. The sway: pixels a row drifts sideways, all the time. The wave: every
// `wave_period` seconds one sweeps down the screen in `wave_time`, pulling the rows it
// covers (`wave_height` of the screen) up to `wave` pixels aside. Switching on: a ringing
// of `degauss` pixels dying away over `degauss_time`.
uniform float sway : hint_range(0.0, 4.0) = 0.7;
uniform float wave : hint_range(0.0, 16.0) = 7.0;
uniform float wave_period = 2.6;
uniform float wave_time = 0.9;
uniform float wave_height : hint_range(0.02, 0.6) = 0.2;
uniform float degauss : hint_range(0.0, 24.0) = 10.0;
uniform float degauss_time = 0.22;

// The signal. Static: how much of it there is in its patches (their size in pixels, how
// fast they drift), and its jumps a second. Noise: the fine grain over everything.
uniform float static_amount : hint_range(0.0, 1.0) = 0.5;
uniform float static_patch = 42.0;
uniform float static_drift = 0.3;
uniform float static_rate = 14.0;
uniform float noise : hint_range(0.0, 0.5) = 0.1;

// An old tube (0..1): patches of tired phosphor and grain, fixed to the glass.
uniform float wear : hint_range(0.0, 1.0) = 0.0;
// A bad signal (0..1): rows torn sideways, the beam dropping out in blocks, specks. It
// jumps `glitch_rate` times a second.
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
uniform float glitch_rate = 12.0;
// A torn band's height and the furthest it's shoved, a dropout block's size (pixels).
uniform float tear_rows = 5.0;
uniform float tear_reach = 7.0;
uniform vec2 dropout_size = vec2(14.0, 5.0);
// The minigame's playable frame (x, y, width, height, in the picture's pixels): no specks of
// light there (static's, a bad signal's, the noise's floor), only round it. Empty: none kept off.
uniform vec4 clear_rect = vec4(0.0);
global uniform float calm_flashes;

// (A macro: a shader can't hand TEXTURE to a function.)
#define BEAM_AT(uv) (max(texture(TEXTURE, uv).r - residue, 0.0) / (1.0 - residue))
// The beam at `uv` with its sides: the brightest of the spot and its neighbours, a pixel
// aside at `beam_spread` and corner pixels at half of it, so a line is a few pixels thick.
#define SIDES_AT(uv) max(beam_spread * max(max(BEAM_AT(uv + vec2(pixel.x, 0.0)), BEAM_AT(uv - vec2(pixel.x, 0.0))), 		max(BEAM_AT(uv + vec2(0.0, pixel.y)), BEAM_AT(uv - vec2(0.0, pixel.y)))), 		beam_spread * 0.5 * max(max(BEAM_AT(uv + pixel), BEAM_AT(uv - pixel)), 		max(BEAM_AT(uv + vec2(pixel.x, -pixel.y)), BEAM_AT(uv + vec2(-pixel.x, pixel.y)))))
// Two pixels out each way, for the thickest lines.
#define FAR_SIDES_AT(uv) (beam_spread_far * max(max(BEAM_AT(uv + vec2(pixel.x * 2.0, 0.0)), BEAM_AT(uv - vec2(pixel.x * 2.0, 0.0))), 		max(BEAM_AT(uv + vec2(0.0, pixel.y * 2.0)), BEAM_AT(uv - vec2(0.0, pixel.y * 2.0)))))

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Smooth noise, for patches.
float patches(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 pixel = TEXTURE_PIXEL_SIZE;
	// What moves, moves less with Reduce Flashing.
	float lively = 1.0 - 0.7 * calm_flashes;

	// The tube's bulge: the further from the middle, the further out the picture is read
	// from, so it swells toward the viewer. Its top and bottom still reach the glass's
	// edges; its sides and corners curve in off it.
	vec2 from_middle = (UV - 0.5) * 2.0;
	vec2 round_glass = from_middle * vec2(1.0, pixel.x / pixel.y);
	float out_there = dot(round_glass, round_glass);
	float top = pixel.x / pixel.y;
	vec2 bent = from_middle * (1.0 + bulge * out_there) / (1.0 + bulge * top * top);
	vec2 uv = bent * 0.5 + 0.5;
	vec2 edge = 1.0 - smoothstep(vec2(1.0) - pixel * 3.0, vec2(1.0), abs(bent));
	float on_picture = edge.x * edge.y;

	// The magnet pulls rows sideways (in pixels).
	float pull = sway * sin(uv.y * 9.0 + clock * 1.7) * lively;
	float sweep = clock / wave_period;
	float along = fract(sweep) * wave_period / wave_time;  // 0..1 while a wave is passing
	float in_wave = 0.0;
	if (along < 1.0) {
		float from_wave = (uv.y - mix(-wave_height, 1.0 + wave_height, along)) / wave_height;
		in_wave = exp(-from_wave * from_wave * 2.5);
		float strength = 0.55 + 0.9 * hash(vec2(floor(sweep), 3.0));  // (no two waves alike)
		pull += wave * strength * in_wave * sin(from_wave * 7.0 + clock * 21.0) * lively;
	}
	pull += degauss * exp(-lit / degauss_time) * sin(uv.y * 34.0 + lit * 46.0) * lively;
	uv.x += pull * pixel.x;

	// A bad signal tears a row band a few whole pixels aside.
	vec2 at = floor(uv / pixel);  // this spot of the picture, in whole pixels
	float bad = glitch * (1.0 - 0.75 * calm_flashes);
	float beat = floor(clock * glitch_rate);
	float band = floor(at.y / tear_rows);
	if (hash(vec2(band, beat)) < 0.045 * bad) {
		uv.x += round((hash(vec2(band, beat + 17.0)) - 0.5) * 2.0 * tear_reach) * pixel.x;
	}

	// The beam, the phosphor's glow round it, and the picture's faint ghost.
	// (The bent picture is read between its pixels, which would halve a thin line: the
	// brightest of four readings just round the spot keeps it whole.)
	vec2 near = pixel * beam_width;
	vec3 one = texture(TEXTURE, uv + near * vec2(-1.0, -1.0)).rgb;
	vec3 two = texture(TEXTURE, uv + near * vec2(1.0, -1.0)).rgb;
	vec3 three = texture(TEXTURE, uv + near * vec2(-1.0, 1.0)).rgb;
	vec3 four = texture(TEXTURE, uv + near).rgb;
	float core = max(max(max(one.r, two.r), max(three.r, four.r)) - residue, 0.0) / (1.0 - residue);
	core = min(core * beam_gain, 1.0);
	// Its sides (the neon's thickness), and the same read aside for the colour fringes.
	float sides = max(SIDES_AT(uv), FAR_SIDES_AT(uv));
	vec2 fringe_way = from_middle * fringe * pixel * dot(from_middle, from_middle) * 0.5
			+ vec2(wave_fringe * in_wave * lively, 0.0) * pixel;
	float red_side = max(BEAM_AT(uv + fringe_way), SIDES_AT(uv + fringe_way));
	float blue_side = max(BEAM_AT(uv - fringe_way), SIDES_AT(uv - fringe_way));
	// The sky, read the same way: its green over its red (a grey beam has none). How
	// much of it is iridescent: its blue's share of that.
	float sky = max(max(max(one.g - one.r, two.g - two.r), max(three.g - three.r, four.g - four.r)) - residue, 0.0);
	sky = min(sky * sky_gain, 1.0);
	vec3 around = (one + two + three + four) * 0.25;
	float film = clamp((around.b - around.r) / max(around.g - around.r, 0.01), 0.0, 1.0);
	float halo = 0.0;
	float weights = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float weight = 1.0 / (1.0 + float(x * x + y * y) * 1.5);
			halo += BEAM_AT(uv + vec2(float(x), float(y)) * pixel) * weight;
			weights += weight;
		}
	}
	halo /= weights;
	// The bloom: a ring of readings `bloom_reach` out, and one halfway, soft and wide.
	float wide = 0.0;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 0.5235988 + 0.26;
		vec2 way = vec2(cos(angle), sin(angle)) * pixel;
		wide += BEAM_AT(uv + way * bloom_reach) * 0.5 + BEAM_AT(uv + way * bloom_reach * 0.5);
	}
	wide = wide / 18.0 * bloom * (1.0 + wave_flare * in_wave * lively);
	float body = max(core, sides);
	float light = clamp(max(body, halo * glow), 0.0, 1.0);
	light = max(light, ghost * BEAM_AT(uv - vec2(ghost_offset * pixel.x, 0.0)));

	// Static, where it gathers: drifting patches, and the magnet's wave. There the beam
	// breaks up and specks light where nothing's drawn.
	float jump = floor(clock * static_rate * (1.0 - 0.6 * calm_flashes));
	float gathered = smoothstep(0.66, 0.84, patches(at / static_patch + vec2(clock * static_drift, clock * -0.6 * static_drift)));
	gathered = max(gathered, in_wave * 0.85) * static_amount * (1.0 - 0.6 * calm_flashes);
	light *= 1.0 - gathered * 0.55 * step(0.5, hash(at + vec2(jump * 3.0, jump)));
	sky *= 1.0 - gathered * 0.55 * step(0.5, hash(at + vec2(jump * 3.0, jump)));
	// (Specks only off the playable frame: on it they'd read as dust in the way of play.)
	vec2 into_clear = min(at - clear_rect.xy, clear_rect.xy + clear_rect.zw - 1.0 - at);
	float specks = 1.0 - step(0.0, min(into_clear.x, into_clear.y)) * step(1.0, clear_rect.z * clear_rect.w);
	light = max(light, step(1.0 - 0.045 * gathered, hash(at + vec2(jump * 13.0, jump * 5.0))) * 0.38 * specks);
	// A bad signal's own: blocks where the beam drops out, and specks anywhere.
	if (hash(floor(at / dropout_size) + vec2(beat * 3.0, beat)) < 0.03 * bad) {
		light *= 0.12;
		sky *= 0.12;
	}
	light = max(light, step(1.0 - 0.0025 * bad, hash(at + vec2(beat, beat * 7.0))) * 0.5 * specks);
	// Noise: a fine grain in what's lit, and a faint floor of it in what isn't.
	float fine = hash(at * 1.7 + vec2(jump, -jump));
	light *= 1.0 - noise * fine;
	sky *= 1.0 - noise * fine;
	light += noise * 0.1 * fine * fine * specks;

	// The tube: tired patches and grain (an old one), scan lines, the hum bar, the shimmer.
	light *= 1.0 - wear * 0.55 * smoothstep(0.45, 0.8, patches(at / 26.0));
	sky *= 1.0 - wear * 0.55 * smoothstep(0.45, 0.8, patches(at / 26.0));
	light *= 1.0 - wear * 0.35 * hash(at);
	sky *= 1.0 - wear * 0.35 * hash(at);
	// The animation: the glow breathing, the beam's redraw sweeping down, current rippling
	// along the lines; and the magnet's interference bars rolling through.
	float breath = 1.0 + breathe * lively * sin(clock * 6.2831853 / breathe_period);
	wide *= breath;
	float redraw = fract(clock / refresh_period) * 1.4 - 0.2;
	light *= 1.0 + refresh * lively * exp(-pow((uv.y - redraw) * 9.0, 2.0)) * step(0.001, light);
	light *= 1.0 + current * lively * sin((at.x * 0.9 + at.y * 0.5) * 0.12 - clock * 3.0);
	light *= 1.0 - interference * lively * (0.5 + 0.5 * sin(uv.y * 70.0 + uv.x * 9.0 - clock * 2.3))
			* (0.6 + 0.4 * sin(uv.y * 5.0 + clock * 0.7));
	light *= 1.0 - scanlines * (0.5 - 0.5 * sin(uv.y / pixel.y * 3.14159265));
	sky *= 1.0 - scanlines * (0.5 - 0.5 * sin(uv.y / pixel.y * 3.14159265));
	light *= 1.0 - hum * (1.0 - calm_flashes) * smoothstep(0.0, 1.0, 1.0 - abs(fract(uv.y * 0.7 - clock / hum_period) * 2.0 - 1.0) * 3.0);
	sky *= 1.0 - hum * (1.0 - calm_flashes) * smoothstep(0.0, 1.0, 1.0 - abs(fract(uv.y * 0.7 - clock / hum_period) * 2.0 - 1.0) * 3.0);
	light *= 1.0 - shimmer * (1.0 - calm_flashes) * (0.5 + 0.5 * sin(clock * 8.0));
	sky *= 1.0 - shimmer * (1.0 - calm_flashes) * (0.5 + 0.5 * sin(clock * 8.0));
	light *= smoothstep(0.0, warm_up, lit);
	sky *= smoothstep(0.0, warm_up, lit);
	float corner = dot(from_middle, from_middle) * 0.5;
	light *= 1.0 - vignette * corner;
	sky *= 1.0 - vignette * corner;
	float tube = glass * (1.0 - corner);
	// The neon's colour: a deeper ink on a line's sides and in its glow, burning toward white
	// in its core; red and blue each read a little aside toward the edges (the fringes); the
	// bloom added over it; the phosphor grille's stripes, a colour a column.
	float shown = clamp(light * on_picture + tube, 0.0, 1.0);
	vec3 deep = pow(ink.rgb, vec3(deep_sides));
	float own = clamp(core / max(light, 0.001), 0.0, 1.0);
	vec3 neon = mix(deep, ink.rgb, own);
	neon = mix(neon, vec3(1.0), hot_core * smoothstep(hot_from, 1.0, core) * on_picture);
	vec3 lit_colour = neon * shown;
	float dim_by = clamp(shown / max(body, 0.05), 0.0, 1.0);  // (what dims the line dims its fringes)
	lit_colour.r = max(lit_colour.r, mix(deep.r, 1.0, 0.3) * red_side * dim_by * on_picture * fringe_strength);
	lit_colour.b = max(lit_colour.b, mix(deep.b, 1.0, 0.3) * blue_side * dim_by * on_picture * fringe_strength);
	lit_colour += ink.rgb * wide * on_picture * (1.0 - vignette * corner) * smoothstep(0.0, warm_up, lit);
	int stripe = int(mod(FRAGCOORD.x, 3.0));
	vec3 phosphor = vec3(stripe == 0 ? 1.0 : 1.0 - grille, stripe == 1 ? 1.0 : 1.0 - grille, stripe == 2 ? 1.0 : 1.0 - grille);
	lit_colour *= phosphor;
	// The glass's sheen: light caught up on its left, and a faint band across it.
	float catch_light = exp(-dot(from_middle - vec2(-0.55, -0.6), from_middle - vec2(-0.55, -0.6)) * 3.5);
	float band_light = exp(-pow((from_middle.y + from_middle.x * 0.35 + 0.15) * 7.0, 2.0)) * 0.35;
	vec3 glass_light = vec3(0.85, 0.9, 1.0) * sheen * (catch_light + band_light) * on_picture;
	// The sky's colour: white, or the thin film where it's iridescent.
	vec3 sky_colour = mix(vec3(1.0), thin_film(dot(at, film_scale) + clock * film_drift), film * film_strength);
	COLOR = vec4(clamp(lit_colour + sky_colour * sky * on_picture + glass_light, 0.0, 1.0), 1.0);
}

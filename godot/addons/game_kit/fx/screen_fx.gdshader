shader_type canvas_item;
// Screen effects over the lit world (screen_fx.gd), drawn over everything in the world and
// under the HUD:
//   - shockwaves: up to WAVES rings swelling out from where something big happened (a
//     parry, a bomb, a boss's phase or death, a cleared room), pushing the picture outward
//     just ahead of the ring and pulling it in behind, in whole pixels, so the pixel art
//     ripples rather than smears; the ring's front catches a little light;
//   - the glitch (the mousebot hurt or dying): the picture's red and blue split apart and
//     bands of rows tear sideways, stepping a dozen times a second like the viruses'
//     glitch. Reduce Flashing (calm_flashes) keeps only a small split and no tearing.
// It reads the screen (screen_fx.gd puts a BackBufferCopy just before it, as the lighting's
// composite already took the frame's first copy).

global uniform float game_time;
global uniform float calm_flashes;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
const int WAVES = 4;
// Each wave: xy its middle (screen px), z its radius (px), w how far it pushes (px; 0 = none).
uniform vec4 waves[4];
// How wide a wave's ring is (px either side of its radius).
uniform float wave_width = 12.0;
// The glitch: 0 none .. 1 full.
uniform float glitch = 0.0;
uniform vec2 screen_size = vec2(640.0, 360.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = SCREEN_UV * screen_size;
	vec2 push = vec2(0.0);
	float shine = 0.0;
	for (int i = 0; i < WAVES; i++) {
		vec4 wave = waves[i];
		if (wave.w <= 0.0) {
			continue;
		}
		vec2 out_way = px - wave.xy;
		float dist = length(out_way);
		float across = (dist - wave.z) / wave_width;  // -1 behind the ring .. 1 ahead of it
		if (abs(across) < 1.0 && dist > 0.5) {
			// Out ahead of the ring, in behind it, nothing at its middle line or edges.
			float profile = sin(across * PI) * (1.0 - abs(across));
			push += out_way / dist * profile * wave.w;
			shine = max(shine, max(profile, 0.0) * wave.w);
		}
	}
	vec2 at = px - round(push);
	float split = 0.0;
	if (glitch > 0.0) {
		float beat = floor(game_time * 12.0);
		float band = floor(px.y / 6.0);
		float torn = step(1.0 - glitch * 0.45, hash(vec2(band, beat))) * (1.0 - calm_flashes);
		at.x += torn * round((hash(vec2(beat, band)) - 0.5) * 18.0 * glitch);
		split = round(mix(3.0, 1.0, calm_flashes) * glitch + 0.25);
	}
	vec2 uv = at / screen_size;  // (px is a pixel's middle already)
	vec3 colour = texture(screen, uv).rgb;
	if (split > 0.0) {
		colour.r = texture(screen, uv - vec2(split, 0.0) / screen_size).r;
		colour.b = texture(screen, uv + vec2(split, 0.0) / screen_size).b;
	}
	colour *= 1.0 + 0.06 * shine * (1.0 - calm_flashes);
	COLOR = vec4(colour, 1.0);
}

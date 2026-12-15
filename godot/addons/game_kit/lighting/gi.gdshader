shader_type canvas_item;
// The lighting pass (see lighting.gd). Runs over the light buffer, after the emitters
// have been drawn into it. Every pixel casts RAYS rays through the 2D signed distance
// field Godot builds from the LightOccluder2D walls:
//   - each step jumps as far as the nearest wall allows (sphere tracing), clamped so it
//     can't skip emitters entirely;
//   - along the way it gathers emitter light, read back from the screen texture at a
//     blurrier mip for longer steps (a cheap cone trace);
//   - it stops at a wall, so whatever is behind the wall stays dark: soft shadows.
// Pixels inside a wall: top-down, they take their light from the wall's nearest face, so
// racks and wall tops are lit on the side facing the light. Face-on (`face_on`: side-view
// rooms), a pixel inside a solid is that solid's front face, so its rays first leave the
// solid, ignoring it, and gather light from where they come out: the face is lit as the
// space before it is, while the solid still blocks light to everything behind it (its
// shadow on the wall). Deeper inside, the light fades with the distance the rays travel
// to get out.

uniform sampler2D emission : hint_screen_texture, filter_linear_mipmap;
uniform int rays = 12;
uniform int max_steps = 16;
// Distances are in light-buffer pixels (half a screen pixel each).
uniform float max_distance = 200.0;
uniform float min_step = 2.0;
uniform float max_step = 24.0;
// Light fades over about this distance, so pools of light stay local (and the dark scary).
uniform float fade_distance = 85.0;
uniform float gain = 0.13;
// Where this buffer's pixels are among the world's light pixels (see lighting.gd), so the
// ray-angle grain below belongs to the world and doesn't crawl as the camera moves.
uniform vec2 world_texel = vec2(0.0);
// Whether the room is seen face-on (see above). Lighting sets it per room.
uniform bool face_on = false;

// A fixed per-pixel offset for the ray angles (interleaved gradient noise): neighbouring
// pixels aim their rays differently, which turns ray-count banding into fine grain.
float jitter(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec2 origin = screen_uv_to_sdf(SCREEN_UV);
	float inside = texture_sdf(origin);
	bool leave_first = false;
	if (inside < 0.0) {
		if (face_on) {
			leave_first = true;  // the solid's face: rays get out of it first
		} else {
			origin += texture_sdf_normal(origin) * (1.5 - inside);  // lit from the nearest face
		}
	}
	float offset = jitter(floor(FRAGCOORD.xy + world_texel));
	vec3 light = vec3(0.0);
	for (int r = 0; r < rays; r++) {
		float angle = (float(r) + offset) * TAU / float(rays);
		vec2 dir = vec2(cos(angle), sin(angle));
		float t = 0.0;
		bool leaving = leave_first;
		for (int s = 0; s < max_steps; s++) {
			vec2 p = origin + dir * t;
			float d = texture_sdf(p);
			if (leaving) {
				if (d > 0.0) {
					leaving = false;  // out in the open now
				} else {
					t += max(-d, min_step);  // still inside: on toward the nearest surface
					if (t > max_distance) {
						break;
					}
					continue;
				}
			} else if (d <= 0.0) {
				break;  // a wall: nothing past it reaches this pixel
			}
			float step_length = clamp(d, min_step, max_step);
			vec2 uv = sdf_to_screen_uv(p + dir * step_length * 0.5);
			if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
				break;
			}
			vec3 glow = textureLod(emission, uv, log2(step_length)).rgb;
			light += glow * step_length * exp(-t / fade_distance);
			t += step_length;
			if (t > max_distance) {
				break;
			}
		}
	}
	COLOR = vec4(light * gain / float(rays), 1.0);
}

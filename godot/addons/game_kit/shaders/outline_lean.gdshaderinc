// Which way a virus's anaglyph border faces (glitch.gdshader's border, outline_glow.gdshader's
// light of it), smooth round the silhouette so red can fade into cyan instead of switching:
// the direction to the body summed over the sprite's pixels within LEAN_REACH, nearer ones
// counting more. 1: the body straight to the right (a left edge), -1: to the left (a right
// edge), 0: straight up or down (a top or bottom), in the sheet's own left and right.
// LEAN_REACH stays within a frame's padding (2 px), so it never reads the next frame.
// A macro, not a function: a shader can't hand TEXTURE to a function. Sets `result`.
#define LEAN_REACH 2
#define OUTLINE_LEAN(tex, at, texel, result) { \
	vec2 lean_toward = vec2(0.0); \
	for (int lean_y = -LEAN_REACH; lean_y <= LEAN_REACH; lean_y++) { \
		for (int lean_x = -LEAN_REACH; lean_x <= LEAN_REACH; lean_x++) { \
			if (lean_x != 0 || lean_y != 0) { \
				vec2 lean_step = vec2(float(lean_x), float(lean_y)); \
				lean_toward += texture(tex, at + lean_step * texel).a * lean_step / dot(lean_step, lean_step); \
			} \
		} \
	} \
	float lean_reach = length(lean_toward); \
	result = lean_reach > 0.001 ? lean_toward.x / lean_reach : 0.0; \
}

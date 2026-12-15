// Lifting dark colours (shared by composite.gdshader's `dark_lift`, a whole chapter's
// world, and the floors' `floor_lift`, chasm_floor.gdshader and floor_lift.gdshader):
// a gamma toward 1 - lift, so deep navy art reads lighter, while near-black (brightest
// channel under DARK_LIFT_KEEP's start: outlines, pits, space) stays black.

const vec2 DARK_LIFT_KEEP = vec2(0.06, 0.11);

vec3 dark_lifted(vec3 colour, float lift) {
	if (lift <= 0.0) {
		return colour;
	}
	float brightest = max(colour.r, max(colour.g, colour.b));
	return mix(colour, pow(colour, vec3(1.0 - lift)), smoothstep(DARK_LIFT_KEEP.x, DARK_LIFT_KEEP.y, brightest));
}

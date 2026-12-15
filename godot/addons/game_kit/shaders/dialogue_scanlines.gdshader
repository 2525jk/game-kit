shader_type canvas_item;
// Faint CRT scanlines drifting slowly down the dialogue box.

uniform vec4 line_color : source_color = vec4(0.45, 0.94, 0.97, 1.0);
uniform float line_alpha : hint_range(0.0, 0.3) = 0.05;
uniform float spacing = 3.0;
uniform float speed = 10.0;

void fragment() {
	float row = mod(floor(FRAGCOORD.y - TIME * speed), spacing);
	COLOR = vec4(line_color.rgb, row < 1.0 ? line_alpha : 0.0);
}

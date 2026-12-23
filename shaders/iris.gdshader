shader_type canvas_item;
// A cover with a round hole in it. open 0 hides everything, 1 nothing.
uniform vec3 color : source_color = vec3(0.1);
uniform float open = 0.0;
uniform vec2 middle = vec2(0.5, 0.3);   // both parts measured in screen widths
uniform float ratio = 0.5625;           // height of the screen, in widths
void fragment() {
	vec2 p = vec2(UV.x, UV.y * ratio) - middle;
	float r = open * 1.15;
	float edge = smoothstep(r - 0.012, r, length(p));
	COLOR = vec4(color, open >= 1.0 ? 0.0 : (open <= 0.0 ? 1.0 : edge));
}

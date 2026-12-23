shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 color : source_color = vec3(0.2, 1.0, 0.4);
uniform float energy = 2.0;
uniform float blink = 1.0; // 0 = steady, 1 = busy flicker, 2 = slow alarm
void fragment() {
	float seed = fract(sin(dot(NODE_POSITION_WORLD + vec3(UV2, 0.0), vec3(12.9, 78.2, 37.7))) * 43758.5);
	float t = floor(TIME * (3.0 + seed * 9.0) + seed * 50.0);
	float busy = 0.35 + 0.65 * step(0.4, fract(sin(t * 91.7 + seed * 311.0) * 4375.5));
	float alarm = 0.25 + 0.75 * step(0.5, fract(TIME * 1.4));
	float k = blink < 0.5 ? 1.0 : (blink < 1.5 ? busy : alarm);
	ALBEDO = color * energy * k;
}

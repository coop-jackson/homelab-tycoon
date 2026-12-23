shader_type spatial;
render_mode unshaded, shadows_disabled, depth_test_disabled, cull_back, fog_disabled;
// A free spot for hardware: bright edges, a soft pulse, and visible through whatever stands in front.
uniform vec3 color : source_color = vec3(0.25, 1.0, 0.6);
uniform float strength = 1.0;
void fragment() {
	// Distance to the nearest edge of the box face, in tiles.
	vec2 q = min(UV, 1.0 - UV);
	vec2 w = max(fwidth(UV), vec2(0.0001));
	float edge = 1.0 - smoothstep(1.5, 3.0, min(q.x / w.x, q.y / w.y));
	float pulse = 0.5 + 0.5 * sin(TIME * 4.0);
	ALBEDO = color * (1.0 + edge * 0.6);
	ALPHA = clamp((mix(0.24, 0.46, pulse) + edge * 0.5) * strength, 0.0, 1.0);
}

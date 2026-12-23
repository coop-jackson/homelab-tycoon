shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, depth_draw_never, cull_disabled;
// A soft round light on the ground, for street lamps and headlights at night.
uniform vec3 color : source_color = vec3(1.0, 0.7, 0.4);
uniform float night = 0.0;
uniform float gloom = 0.0;
uniform float strength = 0.42;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = color;
	ALPHA = pow(max(0.0, 1.0 - d), 1.7) * strength * max(night, gloom);
}

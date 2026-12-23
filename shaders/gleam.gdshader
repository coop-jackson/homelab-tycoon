shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// A soft shine on the object the mouse is on, stronger where its surface turns away. See src/world/glow.gd.
uniform vec3 color = vec3(1.0);
uniform float strength = 1.0;
void vertex() {
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	at.xyz *= 0.9997;
	POSITION = PROJECTION_MATRIX * at;
}
void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = color * (0.03 + 0.3 * edge) * strength;
}

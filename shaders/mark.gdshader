shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Paints nothing. It only notes where an object can be seen, so that the line around it stays outside. See halo.gdshader.
stencil_mode write, compare_always, 1;
void vertex() {
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	at.xyz *= 0.9997;      // A hair in front of the object itself.
	POSITION = PROJECTION_MATRIX * at;
}
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}

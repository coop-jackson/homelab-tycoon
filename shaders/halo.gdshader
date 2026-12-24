shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The line of light around the thing under the mouse and around the selected one, see src/world/glow.gd.
// The object is drawn eight times, moved a few pixels to each side. Only what sticks out past the mark of
// mark.gdshader is painted, and each point only once. glow.gd changes the number for its other marks.
stencil_mode read, write, compare_not_equal, 1;
uniform vec3 color = vec3(1.0);
uniform float strength = 1.0;
uniform float reach = 2.0; // in pixels of the picture
void vertex() {
	vec2 way = INSTANCE_CUSTOM.xy;
	vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// The line lies in front of what it touches: the machine next to it, and even more the floor below it.
	float wide = reach * 2.0 / VIEWPORT_SIZE.y * -at.z / PROJECTION_MATRIX[1][1];
	at.xyz *= 1.0 - (0.045 + wide * (1.0 + 2.0 * max(-way.y, 0.0))) / max(length(at.xyz), 1.0);
	vec4 clip = PROJECTION_MATRIX * at;
	clip.xy += way * reach * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}
void fragment() {
	ALBEDO = color;
	ALPHA = strength;
}

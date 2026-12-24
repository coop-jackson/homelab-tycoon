shader_type spatial;
// A strip of light on furniture, and the light it throws on the floor.
render_mode unshaded, shadows_disabled, blend_add, depth_draw_never, cull_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float energy = 1.5;
uniform float soft = 0.0;        // 0 the strip itself, 1 a soft pool of light that fades to all sides
uniform float rainbow = 0.0;
uniform float spread = 0.12;     // how quickly the rainbow changes from left to right
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 wheel = clamp(abs(fract(vec3(0.0, 0.667, 0.333) + world.y * 0.3 + (world.x + world.z) * spread - TIME * 0.07) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	vec2 q = UV * 2.0 - 1.0;
	float pool = pow(max(1.0 - dot(q, q), 0.0), 2.0);
	ALBEDO = mix(color, wheel, rainbow) * energy * mix(1.0, pool, soft);
	FOG = vec4(0.0);
}

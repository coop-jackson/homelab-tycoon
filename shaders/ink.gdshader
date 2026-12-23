shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
// Full-screen quad in front of the camera: draws black lines where depth or direction changes.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.07, 0.05, 0.12);
uniform float width = 1.3;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.5, 1.0); }
float depth_at(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return -v.z / v.w;
}
void fragment() {
	vec2 px = width / VIEWPORT_SIZE;
	float d = depth_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float dl = depth_at(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float dr = depth_at(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float du = depth_at(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float dd = depth_at(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// The second difference ignores smooth slopes and keeps real edges.
	float edge_d = abs(dl + dr - 2.0 * d) + abs(du + dd - 2.0 * d);
	vec3 n = texture(normal_tex, SCREEN_UV).rgb * 2.0 - 1.0;
	vec3 n2 = texture(normal_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb * 2.0 - 1.0;
	vec3 n3 = texture(normal_tex, SCREEN_UV + vec2(0.0, px.y)).rgb * 2.0 - 1.0;
	float edge_n = max(1.0 - dot(normalize(n), normalize(n2)), 1.0 - dot(normalize(n), normalize(n3)));
	float e = max(smoothstep(0.03, 0.06, edge_d), smoothstep(0.35, 0.5, edge_n));
	ALBEDO = ink;
	ALPHA = d > 200.0 && edge_d < 0.03 ? 0.0 : e;
}

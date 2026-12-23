shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, cull_disabled, world_vertex_coords;
// Smoke, steam and clouds: soft round pictures that always face the camera. Everything moves in here,
// so nobody has to touch them again. INSTANCE_CUSTOM: start in time, size, how high it rises, how far it drifts.
// A rise of 0 is a cloud that wanders sideways.
uniform vec3 haze : source_color = vec3(0.5);
uniform vec3 white : source_color = vec3(0.9);
uniform float night = 0.0;
uniform vec4 room = vec4(0.0, 0.0, 5.0, 4.0);
uniform vec2 reach = vec2(14.0, 34.0);
uniform vec4 things[240];
varying float strength;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float rise = INSTANCE_CUSTOM.z;
	float t;
	float size;
	if (rise > 0.0) {
		t = fract(TIME * 0.45 / rise + INSTANCE_CUSTOM.x);
		at += vec3(INSTANCE_CUSTOM.w * t * t + 0.1 * sin(TIME * 0.7 + INSTANCE_CUSTOM.x * 20.0) * t, rise * t, INSTANCE_CUSTOM.w * 0.35 * t * t);
		size = INSTANCE_CUSTOM.y * mix(0.45, 1.6, t);
		strength = smoothstep(0.0, 0.12, t) * smoothstep(1.0, 0.35, t);
	} else {
		t = fract(TIME * 0.004 + INSTANCE_CUSTOM.x);
		at.x += (t - 0.5) * INSTANCE_CUSTOM.w;
		size = INSTANCE_CUSTOM.y;
		strength = smoothstep(0.0, 0.1, t) * smoothstep(1.0, 0.9, t);
	}
	// COLOR.r is the number of the chimney or tower it comes from. When that hides, so does the smoke.
	int id = int(COLOR.r * 255.0 + 0.5);
	if (id > 0) strength *= smoothstep(0.6, 1.0, things[id].w);
	float away = distance(at.xz, (room.xy + room.zw) * 0.5);
	strength *= 1.0 - smoothstep(reach.x, reach.y * 1.1, away);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	VERTEX = at + (right * (UV.x - 0.5) + up * (0.5 - UV.y)) * size;
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	ALBEDO = mix(white, haze, 0.35) * mix(1.0, 0.4, night) * mix(1.0, 0.9, UV.y);
	ALPHA = smoothstep(1.0, 0.15, d) * strength * COLOR.a;
}

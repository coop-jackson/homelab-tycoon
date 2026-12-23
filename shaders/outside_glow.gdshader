shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, depth_draw_never, cull_disabled;
// Light on the street that no real lamp has to make: pools under street lamps and beams in front of cars.
// INSTANCE_CUSTOM is the color of the light. Its alpha is the shape: 0 a round pool, 1 a beam toward +z.
uniform float lamps = 0.0;
uniform vec4 room = vec4(0.0, 0.0, 5.0, 4.0);
uniform vec2 reach = vec2(14.0, 34.0);
varying float away;
varying vec4 tone;
void vertex() {
	tone = INSTANCE_CUSTOM;
	away = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz, (room.xy + room.zw) * 0.5);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float pool = smoothstep(1.0, 0.0, length(p));
	float along = 1.0 - UV.y;
	float beam = smoothstep(0.0, 0.12, along) * smoothstep(1.0, 0.25, along) * smoothstep(1.0, 0.1, abs(p.x) / mix(0.45, 1.0, along));
	float k = tone.a > 0.5 ? beam * 0.8 : pool * pool;
	ALBEDO = tone.rgb * k * lamps * (1.0 - smoothstep(reach.x * 0.8, reach.y * 0.9, away));
}

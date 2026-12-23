shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The sky behind the moving-day ride: a soft gradient with sun or moon, stars and slow clouds.
uniform vec3 high : source_color = vec3(0.5, 0.75, 0.9);
uniform vec3 low : source_color = vec3(1.0, 0.9, 0.75);
uniform float night = 0.0;
uniform float gloom = 0.0;
uniform float dusk = 0.0;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float soft(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float h = 1.0 - UV.y;
	vec2 p = vec2((UV.x - 0.5) * 3.2, h);
	vec3 col = mix(low, high, smoothstep(0.42, 0.92, h));
	col = mix(col, vec3(1.0, 0.5, 0.26), dusk * 0.6 * smoothstep(0.85, 0.42, h));
	vec3 dark = mix(vec3(0.10, 0.12, 0.25), vec3(0.018, 0.026, 0.075), smoothstep(0.42, 0.95, h));
	col = mix(col, dark, night * 0.94);
	float puff = soft(p * vec2(3.0, 9.0) + vec2(TIME * 0.02, 0.0)) * 0.6 + soft(p * vec2(7.0, 19.0) + vec2(TIME * 0.03, 4.0)) * 0.4;
	float cloud = smoothstep(0.56, 0.7, puff) * smoothstep(0.46, 0.62, h);
	col = mix(col, mix(vec3(1.0), low, 0.3) * mix(1.0, 0.16, night) * mix(1.0, 0.7, gloom), cloud * 0.55 * (1.0 - 0.4 * night));
	vec2 at = p - vec2(0.52, 0.8);
	float disc = smoothstep(0.052, 0.049, length(at));
	float halo = exp(-length(at) * 7.0);
	vec3 body = mix(vec3(1.0, 0.93, 0.72), vec3(0.92, 0.94, 1.0), night);
	float seen = 1.0 - gloom * 0.85;
	col += body * halo * mix(0.3, 0.2, night) * seen;
	col = mix(col, body, disc * seen);
	vec2 cell = floor(p * 60.0);
	float star = step(0.985, h21(cell)) * smoothstep(0.35, 0.1, length(fract(p * 60.0) - 0.5)) * (0.6 + 0.4 * sin(TIME * 2.0 + h21(cell + 3.0) * 40.0));
	col += star * night * smoothstep(0.5, 0.7, h) * (1.0 - cloud) * (1.0 - gloom);
	ALBEDO = col;
}

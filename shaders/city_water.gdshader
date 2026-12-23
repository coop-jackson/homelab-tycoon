shader_type spatial;
// River and sea in the city: calm water with a few slow glints. UV.x runs from bank to bank.
uniform vec3 color : source_color = vec3(0.25, 0.55, 0.55);
uniform vec3 sky : source_color = vec3(0.7, 0.85, 0.9);
uniform vec3 lamp : source_color = vec3(1.0, 0.7, 0.4);
uniform float night = 0.0;
uniform float gloom = 0.0;
uniform float snow = 0.0;
varying vec3 wpos;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float soft(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float t = TIME * 0.22;
	float wave = soft(wpos.xz * vec2(2.6, 6.4) + vec2(t, -t * 0.7)) * 0.6 + soft(wpos.xz * vec2(5.3, 13.0) - vec2(t * 1.3, t * 0.4)) * 0.4;
	vec3 col = mix(color * 0.84, color * 1.08, wave);
	float glint = smoothstep(0.76, 0.8, wave);
	col = mix(col, sky, glint * 0.3);
	// Lighter where it is shallow.
	float edge = min(UV.x, 1.0 - UV.x);
	col = mix(col, mix(color, sky, 0.5), 0.6 * (1.0 - smoothstep(0.0, 0.1, edge)));
	ALBEDO = mix(col, vec3(0.75, 0.85, 0.95), snow * 0.25);
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	EMISSION = lamp * glint * 0.35 * max(night, gloom * 0.6);
}

shader_type spatial;
render_mode unshaded, shadows_disabled;
// Backdrop under the room: a soft radial glow with a fake contact shadow around the floor slab.
uniform vec3 inner : source_color;
uniform vec3 outer : source_color;
uniform vec2 room_size = vec2(5.0, 4.0);
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float night = 0.0;
uniform float litter = 0.0; // how many fallen leaves or petals
uniform vec3 litter_a : source_color = vec3(1.0);
uniform vec3 litter_b : source_color = vec3(1.0);
varying vec3 wpos;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 c = room_size * 0.5;
	float r = length(wpos.xz - c) / max(13.0, room_size.x * 1.3);
	vec3 col = mix(inner, outer, smoothstep(0.1, 1.0, r));
	vec2 q = abs(wpos.xz - c) - c;
	float edge = length(max(q, 0.0));
	float shade = 1.0 - 0.42 * exp(-edge * 1.6);
	if (rain > 0.0 && edge > 0.0) {
		// Rings where drops land.
		float rings = 0.0;
		for (int i = 0; i < 3; i++) {
			vec2 q2 = wpos.xz * 1.7 + float(i) * 13.7;
			vec2 cell = floor(q2);
			float seed = h21(cell + float(i));
			float t = fract(TIME * (0.6 + seed * 0.5) + seed * 9.0);
			vec2 at = fract(q2) - 0.3 - 0.4 * vec2(h21(cell + 3.1), h21(cell + 8.4));
			float d = length(at);
			rings += smoothstep(0.03, 0.0, abs(d - t * 0.28)) * (1.0 - t) * step(0.45, seed);
		}
		col += rings * 0.13 * rain;
	}
	if (snow > 0.0) {
		// Soft drifts, and a few sparkles.
		float drift = 0.5 + 0.25 * sin(wpos.x * 0.7 + sin(wpos.z * 0.9)) + 0.25 * sin(wpos.z * 0.8 + 2.0);
		col = mix(col, vec3(0.66, 0.77, 0.95), 0.1 + 0.42 * drift * smoothstep(1.4, 0.2, r));
		vec2 cell = floor(wpos.xz * 14.0);
		float glint = step(0.985, h21(cell)) * (0.5 + 0.5 * sin(TIME * 2.0 + h21(cell + 4.0) * 40.0));
		col += glint * 0.18 * step(length(fract(wpos.xz * 14.0) - 0.5), 0.22);
		shade = 1.0 - 0.3 * exp(-edge * 1.8);
	}
	if (litter > 0.0 && edge > 0.0) {
		for (int i = 0; i < 3; i++) {
			vec2 q3 = wpos.xz * (1.5 + float(i) * 0.45) + float(i) * 23.1;
			vec2 cell = floor(q3);
			float seed = h21(cell + float(i) * 3.0);
			float a = seed * 40.0;
			vec2 p3 = fract(q3) - 0.3 - 0.4 * vec2(h21(cell + 1.7), h21(cell + 6.2));
			p3 = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p3;
			float leaf = step(abs(p3.y), 0.075 * (1.0 - pow(abs(p3.x) / 0.15, 2.0))) * step(abs(p3.x), 0.15) * step(1.0 - 0.5 * litter, h21(cell + 9.4));
			vec3 tone = mix(litter_a, litter_b, h21(cell + 2.2)) * (0.85 + 0.25 * step(0.0, p3.y));
			tone = mix(tone, tone * vec3(0.3, 0.36, 0.58), night);
			col = mix(col, tone, leaf * smoothstep(1.4, 0.35, r));
		}
	}
	ALBEDO = col * shade;
}

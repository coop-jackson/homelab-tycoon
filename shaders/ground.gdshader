shader_type spatial;
render_mode unshaded, shadows_disabled;
// Backdrop under the room: a soft radial glow with a fake contact shadow around the floor slab.
uniform vec3 inner : source_color;
uniform vec3 outer : source_color;
uniform vec2 room_size = vec2(5.0, 4.0);
uniform float dots = 0.0;
uniform float rain = 0.0;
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
	if (dots > 0.5) {
		vec2 p = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * wpos.xz * 2.2;
		float d = length(fract(p) - 0.5);
		col = mix(col, outer * 0.86, step(d, 0.34 * smoothstep(0.25, 1.1, r)));
		shade = edge < 0.35 ? 0.72 : 1.0;
	}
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
	ALBEDO = col * shade;
}

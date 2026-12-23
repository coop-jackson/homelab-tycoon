shader_type spatial;
// A painting on canvas, or a rug on the floor. What is on it comes from art.gdshaderinc.
#include "art.gdshaderinc"
uniform float aspect = 1.0;
uniform float mat = 0.0;       // width of the white border under the frame, as a part of the height
uniform bool rug = false;
uniform bool rim = true;       // a border around a rug
void fragment() {
	vec2 p = vec2(UV.x * aspect, 1.0 - UV.y);
	vec2 q = (p - mat) / (1.0 - 2.0 * mat);
	float a = (aspect - 2.0 * mat) / (1.0 - 2.0 * mat);
	vec3 c = picture(clamp(q, vec2(0.0), vec2(a, 1.0)), a);
	vec2 away = max(-q, q - vec2(a, 1.0));
	if (mat > 0.0) {
		float edge = max(away.x, away.y);
		c = mix(c, vec3(0.93, 0.915, 0.88) * (0.985 + 0.03 * ns(p * 70.0)), step(0.0, edge));
		c *= 1.0 - 0.35 * smoothstep(0.012, 0.0, abs(edge));
	}
	if (rug) {
		// Rows of wool.
		vec2 w = p * vec2(70.0, 90.0);
		float close = clamp(1.4 - length(fwidth(w)) * 1.6, 0.0, 1.0);     // From far away the rows would only flicker.
		c *= mix(0.95, 0.8 + 0.28 * abs(sin(w.x * 3.14159 + step(0.5, fract(w.y * 0.5)) * 1.57)) * (0.7 + 0.3 * sin(w.y * 3.14159)), close);
		float d = min(min(p.x, aspect - p.x), min(p.y, 1.0 - p.y));
		if (!rim) d = (0.5 - length(UV - 0.5)) * 1.0;
		float e = max(fwidth(d), 0.003);
		c = mix(pal[0] * 0.95, c, smoothstep(-e, e, d - 0.042));
		c = mix(pal[1], c, smoothstep(-e, e, d - 0.02));
	}
	ALBEDO = c;
	ROUGHNESS = rug ? 1.0 : 0.75;
	SPECULAR = rug ? 0.05 : 0.25;
}

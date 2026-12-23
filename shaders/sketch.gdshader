shader_type canvas_item;
// Turns the city into a watercolor in a notebook: thin ink lines, paper grain, and edges where the paint runs out.
uniform vec3 paper : source_color = vec3(0.99, 0.96, 0.89);
uniform vec3 ink : source_color = vec3(0.2, 0.16, 0.14);
uniform float dark = 0.0;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float soft(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
#define GREY(at) dot(texture(TEXTURE, at).rgb, vec3(0.32, 0.5, 0.18))
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 at = UV / px;
	// The hand is not perfectly steady.
	vec2 uv = UV + (vec2(soft(at * 0.02), soft(at * 0.02 + 40.0)) - 0.5) * px * 3.0;
	vec3 c = texture(TEXTURE, uv).rgb;
	vec2 e = px * 1.1;
	float a = GREY(uv - e), b = GREY(uv + vec2(e.x, -e.y));
	float d = GREY(uv + vec2(-e.x, e.y)), f = GREY(uv + e);
	float edge = abs(a - f) + abs(b - d);
	float line = smoothstep(0.13, 0.42, edge) * (0.55 + 0.45 * soft(at * 0.05 + 9.0));
	float wash = soft(at * 0.012) * 0.6 + soft(at * 0.05 + 3.0) * 0.4;
	vec3 col = mix(c, mix(paper, vec3(1.0), 0.2), (0.1 + 0.16 * wash) * (1.0 - dark));
	col *= 0.965 + 0.06 * soft(at * 0.45);
	col = mix(col, mix(ink, col * 0.3, 0.35), line * mix(0.62, 0.3, dark));
	// Paint ends a little unevenly before the edge of the page.
	vec2 q = min(at, 1.0 / px - at);
	float rim = min(q.x, q.y) - 5.0 - 13.0 * soft(at * 0.03 + 17.0) - 4.0 * soft(at * 0.2);
	float full = smoothstep(0.0, 2.5, rim);
	col = mix(col, col * 0.86, (1.0 - smoothstep(2.0, 9.0, rim)) * full);
	COLOR = vec4(mix(paper, col, full), 1.0);
}

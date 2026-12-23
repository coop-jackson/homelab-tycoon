// Procedural surface patterns in world space, so rooms need no image files.
// kind: 0 plain, 1 planks, 2 concrete, 3 brick, 4 wallpaper stripes, 5 rug, 6 tiles, 7 wood grain, 8 woven cloth
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
vec3 surface_pattern(int kind, vec3 wp, vec3 wn, vec3 a, vec3 b) {
	vec2 uv = abs(wn.y) > 0.5 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	if (kind == 1) {
		vec2 p = vec2(uv.x / 1.6, uv.y / 0.2);
		float row = floor(p.y);
		p.x += hash21(vec2(row, 3.0)) * 5.0;
		float tone = hash21(vec2(floor(p.x), row));
		float grain = vnoise(vec2(uv.x * 3.0, uv.y * 40.0 + row * 7.0));
		vec2 e = fract(p);
		float gap = step(0.045, e.y) * step(0.006, e.x);
		return mix(a, b, tone * 0.75 + grain * 0.25) * mix(0.62, 1.0, gap);
	}
	if (kind == 2) {
		float n = vnoise(uv * 1.3) * 0.6 + vnoise(uv * 6.0) * 0.3 + vnoise(uv * 24.0) * 0.1;
		vec2 e = abs(fract(uv / 2.0) - 0.5);
		float joint = step(max(e.x, e.y), 0.494);
		return mix(a, b, n) * mix(0.75, 1.0, joint);
	}
	if (kind == 3) {
		vec2 p = vec2(uv.x / 0.42, uv.y / 0.15);
		float row = floor(p.y);
		p.x += mod(row, 2.0) * 0.5;
		vec2 e = fract(p);
		float brick = step(0.04, e.x) * step(0.1, e.y);
		float tone = hash21(vec2(floor(p.x), row));
		return mix(b, a * (0.82 + 0.3 * tone), brick);
	}
	if (kind == 4) {
		float s = smoothstep(0.47, 0.5, abs(fract(uv.x / 0.5) - 0.5) * 2.0 * 0.75 + 0.12);
		return mix(a, b, s);
	}
	if (kind == 5) {
		float s = step(0.5, fract(uv.x * 2.5 + 0.25));
		return mix(a, b, s);
	}
	if (kind == 6) {
		vec2 e = abs(fract(uv / 0.5) - 0.5);
		float joint = step(max(e.x, e.y), 0.485);
		return mix(b, a * (0.94 + 0.1 * hash21(floor(uv / 0.5))), joint);
	}
	if (kind == 7) {
		// Grain follows the longest visible direction well enough at diorama scale.
		vec2 g = abs(wn.y) > 0.5 ? wp.xz : (abs(wn.x) > 0.5 ? wp.zy : wp.xy);
		float n = vnoise(vec2(g.x * 2.5, g.y * 38.0)) * 0.6 + vnoise(vec2(g.x * 9.0, g.y * 90.0)) * 0.4;
		return a * (0.88 + 0.2 * n);
	}
	if (kind == 8) {
		vec2 g = (abs(wn.y) > 0.5 ? wp.xz : vec2(wp.x + wp.z, wp.y)) * 95.0;
		float n = 0.5 + 0.25 * sin(g.x) + 0.25 * sin(g.y);
		return a * (0.93 + 0.1 * n) * (0.95 + 0.08 * vnoise(g * 0.05));
	}
	return a;
}

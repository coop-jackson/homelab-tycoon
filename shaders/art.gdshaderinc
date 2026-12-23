// Paintings and rugs, made of simple shapes. Every picture is a style, a seed and six colors, so there is no end of them
// and no image file. pal: 0 the ground, 1 the dark color, 2 to 5 the bright ones.
uniform int style = 0;
uniform float seed = 1.0;
uniform vec3 pal[6] : source_color;

// px is the size of a pixel, for clean edges.
#define fill(d) smoothstep(px, -px, (d))

float rnd(float i) { vec2 p = fract(vec2(seed * 0.7311 + i * 0.3713, i * 0.7137 + seed * 0.1931) * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float h2(vec2 p) { p = fract((p + seed * 0.317) * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float ns(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return ns(p) * 0.55 + ns(p * 2.1 + 3.7) * 0.28 + ns(p * 4.3 + 9.1) * 0.17; }
vec3 bright(float r) { return pal[2 + int(floor(clamp(r, 0.0, 0.999) * 4.0))]; }
vec2 turn(vec2 p, float a) { return vec2(p.x * cos(a) + p.y * sin(a), p.y * cos(a) - p.x * sin(a)); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / max(dot(d, d), 1e-5), 0.0, 1.0)); }
float rbox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float oval(vec2 p, vec2 r) { float k = length(p / r); return (k - 1.0) * min(r.x, r.y); }
float tri(vec2 p, vec2 a, vec2 b, vec2 c) {     // points counterclockwise
	vec2 e0 = b - a, e1 = c - b, e2 = a - c;
	return max(max(dot(p - a, normalize(vec2(e0.y, -e0.x))), dot(p - b, normalize(vec2(e1.y, -e1.x)))), dot(p - c, normalize(vec2(e2.y, -e2.x))));
}
// A leaf from the origin along +y.
float leaf(vec2 p, float l, float w) { p.y -= l * 0.5; float r = (l * l * 0.25 + w * w) / (2.0 * w); return length(vec2(abs(p.x) + r - w, p.y)) - r; }

vec3 hills(vec2 p, float a, float px) {
	vec3 sky = mix(pal[0], bright(rnd(1.0)), 0.55 * (1.0 - p.y));
	vec2 sun = vec2(a * (0.25 + 0.5 * rnd(2.0)), 0.6 + 0.16 * rnd(3.0));
	float r = 0.11 + 0.09 * rnd(4.0);
	vec3 col = mix(sky, bright(rnd(5.0)), fill(length(p - sun) - r));
	col = mix(col, sky, fill(abs(length(p - sun) - r - 0.05) - 0.006) * 0.0 + fill(abs(length(p - sun) - r - 0.045) - 0.004) * 0.5);
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		float h = 0.56 - f * 0.115 + (0.05 + 0.05 * rnd(10.0 + f)) * sin(p.x * (1.6 + 2.4 * rnd(20.0 + f)) + rnd(30.0 + f) * 6.28) + 0.02 * sin(p.x * 6.0 + f * 2.0);
		vec3 c = mix(bright(fract(rnd(40.0) + f * 0.29)), pal[1], f * 0.17);
		c = mix(c, pal[0], 0.22 * smoothstep(0.0, 0.03, h - p.y) * step(0.5, fract((h - p.y) * (24.0 + 10.0 * rnd(50.0 + f)))) * step(0.5, rnd(60.0 + f)));
		col = mix(col, c, fill(p.y - h));
	}
	return col;
}
vec3 blocks(vec2 p, float a, float px) {
	float n = 3.0 + floor(rnd(1.0) * 2.0);
	vec2 q = vec2(p.x / a * max(1.0, floor(a * n + 0.5)), p.y * n), id = floor(q), f = fract(q);
	float k = h2(id + 0.5), t = h2(id + 7.3), u = h2(id + 13.1);
	vec3 bg = k < 0.45 ? pal[0] : bright(t), fg = bright(fract(t + 0.27 + 0.4 * u));
	if (k > 0.86) { bg = pal[1]; }
	if (t < 0.5) f.x = 1.0 - f.x;
	if (u < 0.5) f.y = 1.0 - f.y;
	float s = fract(k * 7.7), d;
	float w = px * n;
	if (s < 0.34) d = length(f) - 1.0;
	else if (s < 0.5) d = length(f - vec2(0.5, 0.0)) - 0.5;
	else if (s < 0.62) d = length(f - 0.5) - 0.34;
	else if (s < 0.76) d = (f.x + f.y - 1.0) * 0.707;
	else if (s < 0.88) d = abs(fract(f.y * 4.0) - 0.5) * 0.25 - 0.06;
	else d = max(length(f) - 1.0, 0.5 - length(f));
	vec3 col = mix(bg, fg, smoothstep(w, -w, d));
	if (s < 0.34 && u > 0.6) col = mix(col, pal[1], smoothstep(w, -w, length(f) - 0.45));
	if (s >= 0.5 && s < 0.62) col = mix(col, bg, smoothstep(w, -w, length(f - 0.5) - 0.14));
	return col;
}
vec3 flow(vec2 p, float a, float px) {
	vec2 q = p * (1.3 + rnd(1.0)) + vec2(fbm(p * 1.4), fbm(p * 1.4 + 9.0)) * 1.2;
	float n = 11.0, f = fbm(q) * n * 1.3;
	float b = floor(f), e = fract(f), w = max(fwidth(f), 0.001);
	vec3 col = mix(bright(fract(b * 0.27 + rnd(2.0))), pal[0], step(0.6, h2(vec2(b, 3.0))) * 0.85);
	return mix(col, pal[1], smoothstep(0.09 + w, 0.09, e) * 0.85);
}
vec3 paper(vec2 p, float a, float px) {
	vec3 col = mix(pal[0], bright(rnd(9.0)), 0.25);
	col = mix(col, bright(rnd(3.0)), fill(length(p - vec2(a * (0.3 + 0.4 * rnd(1.0)), 0.7)) - 0.15 - 0.06 * rnd(2.0)));
	for (int i = 0; i < 6; i++) {
		float f = float(i);
		float h = 0.64 - f * 0.12 + (fbm(vec2(p.x * 1.7 + f * 5.0, f * 3.0)) - 0.5) * 0.36 + (ns(vec2(p.x * 26.0, f * 9.0)) - 0.5) * 0.012;
		float d = p.y - h;
		col *= 1.0 - 0.34 * smoothstep(0.035, 0.0, d) * step(0.0, d);
		vec3 c = i == 5 ? pal[1] : bright(fract(rnd(4.0) + f * 0.37));
		c = mix(c, vec3(1.0), 0.45 * smoothstep(0.011, 0.004, abs(d + 0.006)));      // the torn edge is white
		col = mix(col, c, fill(d));
	}
	return col;
}
vec3 night(vec2 p, float a, float px) {
	float shore = 0.3;
	bool wet = p.y < shore;
	vec2 q = p;
	if (wet) { q.y = shore * 2.0 - p.y + 0.012 * sin(p.y * 130.0) * smoothstep(0.0, 0.3, shore - p.y); q.x += 0.012 * sin(p.y * 90.0 + p.x * 4.0); }
	vec3 col = mix(mix(pal[1], bright(rnd(1.0)), 0.55), pal[1], smoothstep(0.3, 1.0, q.y));
	vec2 g = floor(q * 46.0);
	float st = h2(g);
	if (st > 0.955) col = mix(col, pal[0], fill(length(fract(q * 46.0) - 0.5) / 46.0 - 0.0045 * fract(st * 97.0)));
	vec2 m = vec2(a * (0.25 + 0.5 * rnd(2.0)), 0.74);
	float r = 0.075 + 0.05 * rnd(3.0);
	col = mix(col, pal[0], 0.22 * smoothstep(r * 2.6, r, length(q - m)));
	col = mix(col, mix(pal[0], vec3(1.0), 0.35), fill(length(q - m) - r));
	for (int i = 0; i < 3; i++) {
		float f = float(i), h = shore + 0.0;
		for (int j = 0; j < 4; j++) {
			float k = f * 7.0 + float(j);
			vec2 top = vec2(a * (float(j) + rnd(10.0 + k)) / 3.4, 0.62 - f * 0.12 - 0.12 * rnd(20.0 + k));
			h = max(h, top.y - abs(q.x - top.x) * (0.75 + 0.5 * rnd(30.0 + k)) + 0.03 * (ns(vec2(q.x * 18.0, k)) - 0.5));
		}
		vec3 c = mix(bright(fract(rnd(4.0) + f * 0.25)), pal[1], 0.35 + 0.22 * f);
		if (i == 0) c = mix(c, pal[0], fill(0.5 + 0.03 * sin(q.x * 60.0) - q.y) * 0.9);
		col = mix(col, c, fill(q.y - h));
	}
	if (wet) { col = mix(col, pal[1], 0.3); col = mix(col, pal[0], 0.35 * step(0.82, ns(vec2(p.x * 9.0, p.y * 120.0))) * smoothstep(0.16, 0.0, abs(p.x - m.x))); }
	return col;
}
vec3 circuit(vec2 p, float a, float px) {
	bool dark = rnd(1.0) > 0.4;
	vec3 col = dark ? pal[1] : pal[0], ink = dark ? pal[0] : pal[1];
	for (int i = 0; i < 16; i++) {
		float f = float(i);
		bool flat_way = rnd(100.0 + f) > 0.35;
		vec2 q = flat_way ? p : vec2(p.y, p.x);
		float wide = flat_way ? a : 1.0, high = flat_way ? 1.0 : a;
		float y0 = (floor(rnd(f + 2.0) * 13.0) + 1.0) / 14.0 * high, y1 = clamp(y0 + (floor(rnd(f + 20.0) * 5.0) - 2.0) / 14.0 * high, 0.05, high - 0.05);
		float x1 = wide * (0.15 + 0.5 * rnd(f + 40.0)), x2 = x1 + abs(y1 - y0), x0 = wide * 0.5 * rnd(f + 60.0) * step(0.3, rnd(f + 70.0)) - 0.02, x3 = mix(x2, wide, 0.3 + 0.7 * rnd(f + 80.0));
		x0 = min(x0, x1 - 0.06);
		float d = min(min(seg(q, vec2(x0, y0), vec2(x1, y0)), seg(q, vec2(x1, y0), vec2(x2, y1))), seg(q, vec2(x2, y1), vec2(x3, y1)));
		vec3 c = bright(rnd(f + 90.0));
		col = mix(col, dark ? pal[1] : pal[0], fill(d - 0.016));
		col = mix(col, c, fill(d - 0.0075));
		for (int e = 0; e < 2; e++) {
			float k = length(q - (e == 0 ? vec2(x0, y0) : vec2(x3, y1)));
			col = mix(col, c, fill(k - 0.021));
			col = mix(col, dark ? pal[1] : pal[0], fill(k - 0.009));
		}
	}
	vec2 m = p - vec2(a * (0.35 + 0.3 * rnd(3.0)), 0.35 + 0.3 * rnd(4.0));
	float s = 0.13 + 0.05 * rnd(5.0);
	vec2 v = abs(m);
	float pins = min(max(v.x - s - 0.035, abs(fract(m.y / 0.045) - 0.5) * 0.045 - 0.009), max(v.y - s - 0.035, abs(fract(m.x / 0.045) - 0.5) * 0.045 - 0.009));
	pins = max(pins, max(v.x, v.y) - s - 0.035);
	if (min(v.x, v.y) < s - 0.01) col = mix(col, ink, fill(pins));
	col = mix(col, bright(rnd(6.0)), fill(rbox(m, vec2(s), 0.02)));
	col = mix(col, pal[1], fill(rbox(m, vec2(s * 0.62), 0.015)));
	return mix(col, pal[0], fill(length(m - vec2(-s, s) * 0.78) - 0.012));
}
vec3 skyline(vec2 p, float a, float px) {
	bool late = rnd(1.0) > 0.45;
	vec3 low = bright(rnd(2.0)), high = late ? pal[1] : pal[0];
	vec3 col = mix(low, high, smoothstep(0.1, 0.95, p.y));
	vec2 m = vec2(a * (0.2 + 0.6 * rnd(3.0)), 0.74);
	col = mix(col, late ? pal[0] : bright(fract(rnd(2.0) + 0.5)), fill(length(p - m) - 0.085 - 0.05 * rnd(4.0)));
	for (int i = 0; i < 3; i++) {
		float f = float(i), w = 0.11 + 0.035 * f, x = p.x + rnd(f + 5.0), id = floor(x / w), e = fract(x / w) * w;
		float r = h2(vec2(id, f * 3.0 + 1.0)), h = 0.62 - f * 0.15 - 0.3 * r;
		vec3 c = mix(bright(fract(rnd(6.0) + 0.3 * f)), pal[1], late ? 0.45 + 0.24 * f : 0.12 + 0.3 * f);
		float d = max(p.y - h, abs(e - w * 0.5) - w * (0.43 + 0.05 * r));
		if (r > 0.72) d = min(d, max(abs(e - w * 0.5) - 0.004, p.y - h - 0.07));
		if (r < 0.2) d = min(d, max(tri(vec2(e, p.y), vec2(w * 0.1, h - 0.001), vec2(w * 0.9, h - 0.001), vec2(w * 0.5, h + 0.05)), 0.0 - p.y));
		col = mix(col, c, fill(d));
		vec2 g = vec2(e / 0.021, (h - p.y) / 0.032);
		float lit = step(late ? 0.52 : 0.78, h2(floor(g) + id * 3.1 + f * 17.0));
		vec2 k = abs(fract(g) - 0.5);
		if (p.y < h - 0.02 && abs(e - w * 0.5) < w * 0.36) col = mix(col, late ? mix(pal[0], bright(0.3), 0.25) : pal[0], lit * step(max(k.x, k.y), 0.29) * 0.9);
	}
	return col;
}
vec3 scales(vec2 p, float a, float px) {
	vec3 sky = mix(pal[0], bright(rnd(1.0)), 0.3 * p.y);
	vec2 s = vec2(a * (0.3 + 0.4 * rnd(2.0)), 0.64);
	vec3 col = mix(sky, bright(rnd(3.0)), fill(length(p - s) - 0.2));
	float top = 0.5 + 0.12 * rnd(4.0), w = 0.17 + 0.05 * rnd(5.0), hop = w * 0.27;
	for (int i = 0; i < 14; i++) {
		float f = float(i), y = top - f * hop;
		if (p.y > y + w * 0.6) continue;
		float x = p.x / w + 0.5 * mod(f, 2.0), id = floor(x);
		vec2 q = vec2((fract(x) - 0.5) * w, p.y - y);
		float d = length(q) - w * 0.5;
		vec3 c = bright(fract(h2(vec2(id, f)) * 0.5 + rnd(6.0) + p.y * 0.4));
		float k = -d / (w * 0.5);
		c = k < 0.09 ? pal[1] : (fract(k * 3.3) < 0.36 ? pal[0] : c);
		col = mix(col, c, fill(d));
	}
	return col;
}
vec3 plant(vec2 p, float a, float px) {
	vec3 col = pal[0];
	float cx = a * 0.5;
	float arch = p.y < 0.55 ? abs(p.x - cx) - 0.3 : length(p - vec2(cx, 0.55)) - 0.3;
	if (rnd(1.0) > 0.35) col = mix(col, bright(rnd(2.0)), fill(max(arch, 0.1 - p.y)));
	else col = mix(col, bright(rnd(2.0)), fill(length(p - vec2(cx, 0.55)) - 0.33));
	float bend = (rnd(3.0) - 0.5) * 0.5;
	vec3 g1 = mix(bright(fract(rnd(2.0) + 0.3)), pal[1], 0.35), g2 = mix(bright(fract(rnd(2.0) + 0.55)), pal[1], 0.2);
	int n = 5 + int(rnd(4.0) * 3.0);
	float stem = abs(p.x - cx - bend * (p.y - 0.12) * (p.y - 0.12)) - 0.006;
	col = mix(col, g1, fill(max(stem, max(0.12 - p.y, p.y - 0.86))));
	for (int i = 0; i < n; i++) {
		float t = (float(i) + 0.6) / float(n), y = 0.18 + 0.62 * t;
		for (int s = 0; s < 2; s++) {
			float w = s == 0 ? 1.0 : -1.0;
			vec2 q = turn(p - vec2(cx + bend * (y - 0.12) * (y - 0.12), y + (s == 0 ? 0.02 : 0.0)), w * (1.15 - 0.5 * t));
			float l = 0.3 * (1.0 - 0.55 * t) * (0.85 + 0.3 * rnd(float(i) * 2.0 + float(s) + 10.0));
			float d = leaf(q, l, l * (0.2 + 0.1 * rnd(5.0)));
			col = mix(col, (i + s) % 2 == 0 ? g1 : g2, fill(d));
			col = mix(col, pal[0], fill(max(abs(q.x) - 0.0022, max(-q.y, q.y - l * 0.86))) * 0.75);
		}
	}
	float pot = max(abs(p.x - cx) - 0.1 + 0.25 * (0.2 - p.y), max(p.y - 0.2, 0.05 - p.y));
	col = mix(col, bright(fract(rnd(2.0) + 0.5)), fill(pot));
	return mix(col, pal[0], fill(max(pot, abs(p.y - 0.135) - 0.008)));
}
vec3 rings(vec2 p, float a, float px) {
	float n = 2.0 + floor(rnd(1.0) * 2.0);
	vec2 q = vec2(p.x / a * max(1.0, floor(a * n + 0.5)), p.y * n), id = floor(q), f = fract(q) - 0.5;
	vec3 col = mix(pal[0], pal[1], step(0.75, h2(id + 2.0)));
	vec2 off = (vec2(h2(id + 5.0), h2(id + 9.0)) - 0.5) * 0.3;
	for (int i = 0; i < 6; i++) {
		float t = float(i) / 6.0, r = 0.46 * (1.0 - t);
		vec3 c = i % 2 == 0 ? bright(fract(h2(id) + t * 1.3)) : (h2(id + 3.0) > 0.5 ? pal[0] : pal[1]);
		col = mix(col, c, smoothstep(px * n, -px * n, length(f - off * t) - r));
	}
	return col;
}
vec3 cat(vec2 p, float a, float px) {
	vec3 wall = bright(rnd(1.0)), fur = rnd(2.0) > 0.5 ? pal[1] : bright(fract(rnd(1.0) + 0.5));
	vec3 col = mix(wall, pal[0], 0.35);
	if (rnd(3.0) > 0.5) col = mix(col, wall, step(0.5, fract(p.x * 6.0)) * 0.55);
	float cx = a * 0.5 + 0.02, side = rnd(4.0) > 0.5 ? 1.0 : -1.0;
	vec2 w = p - vec2(cx - side * 0.17, 0.66);
	col = mix(col, pal[0], fill(rbox(w, vec2(0.18, 0.22), 0.01)));
	col = mix(col, mix(pal[1], bright(fract(rnd(1.0) + 0.27)), 0.4), fill(rbox(w, vec2(0.158, 0.198), 0.004)));
	col = mix(col, pal[0], fill(length(w - vec2(0.05, 0.07)) - 0.045));
	col = mix(col, pal[0], fill(min(abs(w.x), abs(w.y)) - 0.008) * step(abs(w.x), 0.17) * step(abs(w.y), 0.21));
	col = mix(col, mix(bright(fract(rnd(1.0) + 0.75)), pal[1], 0.25), fill(p.y - 0.2));
	col = mix(col, pal[1], fill(abs(p.y - 0.2) - 0.005));
	vec2 q = p - vec2(cx + side * 0.05, 0.0); q.x *= side;
	float body = min(oval(q - vec2(0.0, 0.27), vec2(0.145, 0.17)), oval(q - vec2(-0.01, 0.4), vec2(0.1, 0.16)));
	vec2 e = q - vec2(-0.02, 0.6);
	float head = oval(e, vec2(0.115, 0.095));
	head = min(head, tri(e, vec2(-0.112, 0.02), vec2(-0.02, 0.075), vec2(-0.1, 0.165)));
	head = min(head, tri(e, vec2(0.02, 0.075), vec2(0.112, 0.02), vec2(0.1, 0.165)));
	vec2 c0 = q - vec2(0.17, 0.2);
	float tail = max(abs(length(c0) - 0.085) - 0.022, -c0.y - 0.09 + step(0.0, c0.x) * 1.0 * 0.0);
	tail = min(tail, seg(q, vec2(0.255, 0.2), vec2(0.265, 0.34)) - 0.022);
	float all = min(min(body, head), max(tail, 0.115 - q.y));
	col = mix(col, fur, fill(all));
	vec3 ink = dot(fur, vec3(0.33)) > 0.35 ? pal[1] : pal[0];
	if (rnd(5.0) > 0.45) col = mix(col, mix(fur, ink, 0.3), fill(max(all + 0.004, abs(fract(q.y * 11.0) - 0.5) * 0.09 - 0.014)) * step(q.y, 0.48) * step(0.02, abs(q.x)));
	for (int i = 0; i < 2; i++) {
		vec2 v = e - vec2(i == 0 ? -0.046 : 0.046, 0.005);
		if (rnd(6.0) > 0.35) { col = mix(col, mix(pal[0], bright(0.6), 0.25), fill(oval(v, vec2(0.024, 0.021)))); col = mix(col, pal[1], fill(oval(v, vec2(0.006, 0.019)))); }
		else col = mix(col, ink, fill(max(abs(length(v - vec2(0, 0.012)) - 0.022) - 0.004, v.y - 0.008)));
	}
	col = mix(col, bright(fract(rnd(1.0) + 0.9)), fill(tri(e, vec2(-0.012, -0.022), vec2(0.0, -0.036), vec2(0.012, -0.022))));
	return mix(col, bright(rnd(7.0)), fill(max(abs(q.y - 0.51) - 0.011, abs(q.x + 0.012) - 0.082)));
}
vec3 vase(vec2 p, float a, float px) {
	float table = 0.2 + 0.06 * rnd(1.0), cx = a * (0.42 + 0.16 * rnd(2.0));
	vec3 col = mix(bright(rnd(3.0)), pal[0], 0.55);
	col = mix(col, bright(rnd(3.0)), fill(length(p - vec2(a * 0.62, 0.62)) - 0.27) * 0.6);
	col = mix(col, mix(bright(fract(rnd(3.0) + 0.5)), pal[1], 0.15), fill(p.y - table));
	int n = 5 + int(rnd(4.0) * 4.0);
	float neck = table + 0.32;
	for (int i = 0; i < n; i++) {
		float f = float(i), ang = (f / float(n - 1) - 0.5) * 1.9 + (rnd(f + 10.0) - 0.5) * 0.3, l = 0.24 + 0.16 * rnd(f + 20.0);
		vec2 to = vec2(cx, neck) + vec2(sin(ang), cos(ang)) * l;
		col = mix(col, mix(bright(0.8), pal[1], 0.5), fill(seg(p, vec2(cx, neck - 0.05), to) - 0.004));
		vec2 q = turn(p - mix(vec2(cx, neck), to, 0.5), ang + 0.9);
		col = mix(col, mix(bright(fract(rnd(5.0) + 0.3)), pal[1], 0.3), fill(leaf(q, 0.09, 0.02)));
		vec3 bloom = bright(rnd(f + 30.0));
		float r = 0.04 + 0.025 * rnd(f + 40.0);
		vec2 v = p - to;
		float d = length(v) - r * (0.8 + 0.22 * cos(atan(v.y, v.x) * (5.0 + floor(rnd(6.0) * 3.0))));
		col = mix(col, bloom, fill(d));
		col = mix(col, pal[0], fill(length(v) - r * 0.3));
	}
	float y = (p.y - table + 0.04) / 0.36, wd = 0.05 + 0.085 * sin(clamp(y * (2.4 + rnd(7.0)), 0.0, 3.14)) + 0.02 * smoothstep(0.85, 1.0, y);
	float d = max(abs(p.x - cx) - wd, max(table - 0.04 - p.y, p.y - neck));
	col *= 1.0 - 0.25 * fill(oval(p - vec2(cx + 0.03, table - 0.04), vec2(0.15, 0.022)));
	vec3 clay = bright(fract(rnd(3.0) + 0.75));
	float k = rnd(8.0);
	if (k > 0.66) clay = mix(clay, pal[1], step(0.6, fract(y * 5.0)));
	else if (k > 0.33) clay = mix(clay, pal[0], step(0.5, fract(y * 4.0 + 0.25 * sin(p.x * 70.0))));
	col = mix(col, clay, fill(d));
	return mix(col, pal[1], 0.16 * fill(max(d, cx + wd * 0.25 - p.x)));
}
vec3 stones(vec2 p, float a, float px) {
	float n = 4.0 + 4.0 * rnd(1.0);
	vec2 q = p * n, id = floor(q); float d1 = 9.0, d2 = 9.0; vec2 who = vec2(0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 c = id + vec2(float(x), float(y));
		vec2 at = c + 0.15 + 0.7 * vec2(h2(c + 1.1), h2(c + 5.7));
		float d = length(q - at);
		if (d < d1) { d2 = d1; d1 = d; who = c; } else if (d < d2) d2 = d;
	}
	float edge = (d2 - d1) * 0.5, w = px * n;
	vec3 c = h2(who + 3.0) > 0.86 ? pal[1] : bright(h2(who + 9.0));
	c = mix(c, pal[0], 0.35 * step(0.7, h2(who + 21.0)) * step(0.5, fract((q.x + q.y) * 2.5)));
	return mix(pal[0], c, smoothstep(0.07 - w, 0.07 + w, edge));
}
vec3 boats(vec2 p, float a, float px) {
	float sea = 0.46;
	vec3 col = mix(bright(rnd(1.0)), pal[0], 0.35 + 0.6 * smoothstep(0.4, 1.0, p.y));
	vec2 s = vec2(a * (0.2 + 0.6 * rnd(2.0)), 0.66);
	col = mix(col, bright(fract(rnd(1.0) + 0.5)), fill(length(p - s) - 0.12));
	vec3 water = mix(bright(fract(rnd(1.0) + 0.27)), pal[1], 0.3);
	if (p.y < sea) {
		float t = (sea - p.y) / sea, line = fract(t * 11.0 + 0.12 * sin(p.x * (9.0 - 4.0 * t) + rnd(4.0) * 6.0));
		col = mix(water, mix(water, pal[0], 0.55), step(0.72, line));
		col = mix(col, bright(fract(rnd(1.0) + 0.5)), step(0.55, line) * step(line, 0.72) * smoothstep(0.13, 0.02, abs(p.x - s.x)));
	}
	for (int i = 0; i < 3; i++) {
		float f = float(i), k = 0.55 + 0.45 * f;
		vec2 q = (p - vec2(a * (0.18 + 0.3 * f + 0.1 * rnd(f + 5.0)), sea - 0.03 - 0.13 * f)) / k;
		float d = max(oval(q - vec2(0, 0.012), vec2(0.105, 0.05)), q.y - 0.012);
		col = mix(col, pal[1], fill(d * k));
		col = mix(col, pal[1], fill((max(abs(q.x) - 0.004, abs(q.y - 0.13) - 0.12)) * k));
		col = mix(col, bright(rnd(f + 8.0)), fill(tri(q, vec2(0.012, 0.03), vec2(0.1, 0.04), vec2(0.012, 0.24)) * k));
		col = mix(col, pal[0], fill(tri(q, vec2(-0.075, 0.045), vec2(-0.012, 0.03), vec2(-0.012, 0.2)) * k));
	}
	return col;
}
vec3 weave(vec2 p, float a, float px) {
	float n = 7.0 + floor(rnd(1.0) * 5.0);
	vec2 q = p * n, id = floor(q), f = fract(q) - 0.5;
	bool over = mod(id.x + id.y, 2.0) < 1.0;
	float w = px * n;
	vec3 cx = h2(vec2(id.x, 91.0)) > 0.75 ? pal[0] : bright(h2(vec2(id.x, 17.0))), cy = h2(vec2(id.y, 53.0)) > 0.7 ? pal[1] : bright(h2(vec2(id.y, 29.0)));
	vec3 top = over ? cx : cy, low = over ? cy : cx;
	float across = over ? f.x : f.y, along = over ? f.y : f.x;
	vec3 col = mix(pal[1], low * 0.72, smoothstep(0.4 + w, 0.4 - w, abs(along)));
	top *= 0.86 + 0.22 * cos(along * 3.1);
	return mix(col, top, smoothstep(0.42 + w, 0.42 - w, abs(across)));
}
vec3 stars(vec2 p, float a, float px) {
	vec3 col = mix(pal[1], bright(rnd(1.0)), 0.22 * fbm(p * 2.0));
	for (int k = 0; k < 2; k++) {
		float n = k == 0 ? 30.0 : 13.0; vec2 g = p * n + float(k) * 9.0; float s = h2(floor(g));
		if (s > 0.86) col = mix(col, pal[0], fill(length(fract(g) - 0.5) / n - (k == 0 ? 0.0024 : 0.005)));
	}
	vec2 o = vec2(a * (0.25 + 0.5 * rnd(2.0)), 0.3 + 0.4 * rnd(3.0));
	for (int i = 0; i < 3; i++) {
		float r = 0.2 + 0.13 * float(i), t = atan(p.y - o.y, p.x - o.x);
		col = mix(col, pal[0], fill(abs(length(p - o) - r) - 0.0018) * step(0.45, fract(t * r * 24.0)) * 0.8);
		float w = rnd(float(i) + 5.0) * 6.28;
		col = mix(col, bright(rnd(float(i) + 8.0)), fill(length(p - o - vec2(cos(w), sin(w)) * r) - 0.018 - 0.014 * rnd(float(i) + 11.0)));
	}
	vec2 q = p - o;
	col = mix(col, bright(rnd(4.0)), fill(length(q) - 0.095));
	col = mix(col, pal[0], fill(max(length(q) - 0.095, abs(fract((q.y + q.x * 0.35) * 14.0) - 0.5) * 0.07 - 0.012)) * 0.7);
	vec2 v = turn(q, 0.4);
	float ring = abs(oval(v, vec2(0.17, 0.034))) - 0.005;
	if (v.y < 0.0 || length(q) > 0.095) col = mix(col, bright(fract(rnd(4.0) + 0.5)), fill(ring));
	vec2 last = vec2(0);
	for (int i = 0; i < 7; i++) {
		float f = float(i);
		vec2 at = vec2(a * (0.1 + 0.8 * (f + rnd(f + 20.0)) / 7.0), 0.12 + 0.76 * rnd(f + 30.0));
		if (i > 0) col = mix(col, pal[0], fill(seg(p, last, at) - 0.0016) * 0.75);
		vec2 u = abs(p - at);
		col = mix(col, pal[0], fill(min(u.x + u.y * 4.5, u.y + u.x * 4.5) * 0.3 - 0.0075));
		last = at;
	}
	return col;
}
vec3 machine(vec2 p, float a, float px) {
	vec3 bg = bright(rnd(1.0));
	vec3 col = mix(bg, pal[0], 0.3);
	float k = rnd(2.0);
	if (k > 0.6) col = mix(col, bg, fill(length(fract(p * 9.0) - 0.5) / 9.0 - 0.024));
	else if (k > 0.3) col = mix(col, bg, step(0.5, fract((p.x + p.y) * 7.0)));
	else col = mix(col, bg, fill(length(p - vec2(a * 0.5, 0.52)) - 0.42));
	vec3 box = bright(fract(rnd(1.0) + 0.5)), body = bright(fract(rnd(1.0) + 0.75));
	vec2 q = p - vec2(a * 0.5, 0.5);
	col = mix(col, body, fill(rbox(q - vec2(0, -0.44), vec2(0.25, 0.17), 0.08)));
	col = mix(col, pal[1], fill(rbox(q - vec2(0, -0.28), vec2(0.055, 0.05), 0.01)));
	col = mix(col, pal[0], fill(rbox(q - vec2(-0.12, -0.42), vec2(0.05, 0.03), 0.006)));
	for (int i = 0; i < 3; i++) col = mix(col, bright(fract(rnd(3.0) + 0.3 * float(i))), fill(length(q - vec2(0.06 + 0.055 * float(i), -0.42)) - 0.017));
	if (rnd(4.0) > 0.5) { col = mix(col, pal[1], fill(seg(q, vec2(0, 0.25), vec2(0.03, 0.36)) - 0.007)); col = mix(col, bright(fract(rnd(1.0) + 0.27)), fill(length(q - vec2(0.03, 0.375)) - 0.03)); }
	else for (int i = 0; i < 3; i++) col = mix(col, mix(bright(0.9), pal[1], 0.35), fill(leaf(turn(q - vec2(0.02, 0.24), float(i - 1) * 0.7), 0.17, 0.035)));
	col = mix(col, box, fill(rbox(q - vec2(0, 0.02), vec2(0.29, 0.25), 0.06)));
	col = mix(col, mix(box, pal[1], 0.35), fill(rbox(q - vec2(0, 0.03), vec2(0.235, 0.19), 0.045)));
	col = mix(col, pal[1], fill(rbox(q - vec2(0, 0.03), vec2(0.222, 0.177), 0.04)));
	vec3 glow = mix(bright(fract(rnd(1.0) + 0.27)), pal[0], 0.55);
	float mood = rnd(5.0);
	for (int i = 0; i < 2; i++) {
		vec2 e = q - vec2(i == 0 ? -0.09 : 0.09, 0.07);
		float d = mood > 0.7 && i == 1 ? max(abs(e.y) - 0.007, abs(e.x) - 0.034) : (mood < 0.25 ? max(abs(length(e + vec2(0, 0.02)) - 0.034) - 0.008, -e.y - 0.01) : rbox(e, vec2(0.021, 0.036), 0.02));
		col = mix(col, glow, fill(d));
	}
	vec2 m = q - vec2(0, 0.0);
	float mouth = max(abs(length(m) - 0.075) - 0.008, m.y + 0.035);
	if (mood > 0.4 && mood < 0.55) mouth = length(m + vec2(0, 0.045)) - 0.026;
	col = mix(col, glow, fill(mouth));
	return mix(col, glow, 0.14 * step(0.6, fract(q.y * 60.0)) * fill(rbox(q - vec2(0, 0.03), vec2(0.22, 0.175), 0.04)));
}
vec3 fishes(vec2 p, float a, float px) {
	vec3 deep = mix(bright(rnd(1.0)), pal[1], 0.45);
	vec3 col = mix(deep, pal[1], 0.5 * (1.0 - p.y));
	col = mix(col, pal[0], fill(abs(fract(p.y * 7.0 + 0.16 * sin(p.x * 7.0 + floor(p.y * 7.0) * 2.0)) - 0.5) / 7.0 - 0.0018) * 0.28);
	float n = 4.0;
	for (int y = 0; y < 4; y++) for (int x = 0; x < 8; x++) {
		float f = float(y * 8 + x);
		vec2 c = vec2((float(x) + 0.5 + 0.5 * mod(float(y), 2.0)) * 0.27 - 0.04, 0.14 + float(y) * 0.235 + 0.05 * (rnd(f + 5.0) - 0.5));
		if (c.x > a + 0.1) continue;
		vec2 q = p - c;
		bool odd = int(floor(rnd(2.0) * floor(a / 0.27))) == x && y == 1 + int(rnd(3.0) * 2.0);
		if (odd) q.x = -q.x;
		float s = 0.82 + 0.35 * rnd(f + 40.0);
		q /= s;
		vec3 body = odd ? pal[0] : bright(fract(rnd(1.0) + 0.25 + 0.25 * floor(rnd(f + 60.0) * 3.0)));
		float d = oval(q, vec2(0.085, 0.045));
		d = min(d, tri(q, vec2(-0.075, 0.0), vec2(-0.13, 0.05), vec2(-0.13, -0.05)));
		d = min(d, tri(q, vec2(-0.12, -0.045), vec2(-0.068, 0.0), vec2(-0.12, 0.045)));
		d = min(d, tri(q, vec2(-0.03, 0.035), vec2(0.03, 0.035), vec2(-0.03, 0.07)));
		col = mix(col, body, fill(d * s));
		col = mix(col, mix(body, pal[1], 0.45), fill(max(oval(q, vec2(0.085, 0.045)), abs(fract(q.x * 21.0) - 0.5) * 0.047 - 0.008) * s) * step(q.x, 0.03));
		col = mix(col, pal[0], fill((length(q - vec2(0.05, 0.01)) - 0.011) * s));
		col = mix(col, pal[1], fill((length(q - vec2(0.053, 0.01)) - 0.006) * s));
	}
	return col;
}
vec3 balloons(vec2 p, float a, float px) {
	vec3 col = mix(pal[0], bright(rnd(1.0)), 0.45 * (1.0 - p.y));
	for (int i = 0; i < 4; i++) {
		vec2 q = p - vec2(a * rnd(float(i) + 50.0), 0.35 + 0.5 * rnd(float(i) + 60.0));
		float d = min(min(length(q) - 0.05, length(q - vec2(0.06, -0.012)) - 0.036), length(q - vec2(-0.06, -0.014)) - 0.034);
		col = mix(col, mix(pal[0], vec3(1.0), 0.65), fill(max(d, -q.y - 0.032)));
	}
	for (int i = 0; i < 4; i++) {
		float f = float(i), s = 0.65 + 0.7 * rnd(f + 5.0);
		vec2 q = (p - vec2(a * (0.14 + 0.24 * f + 0.06 * rnd(f + 9.0)), 0.48 + 0.34 * rnd(f + 14.0))) / s;
		float r = 0.115;
		float d = min(length(q) - r, tri(q, vec2(-0.1, -0.055), vec2(0.0, -0.215), vec2(0.1, -0.055)));
		d = max(d, -q.y - 0.165);
		float band = q.x / max(sqrt(max(r * r - q.y * q.y, 0.0002)), 0.028);
		vec3 c = mod(floor(asin(clamp(band, -1.0, 1.0)) * 2.4 + 20.5), 2.0) < 1.0 ? bright(fract(rnd(2.0) + 0.27 * f)) : (i % 2 == 0 ? pal[0] : bright(fract(rnd(2.0) + 0.27 * f + 0.5)));
		col = mix(col, pal[1], fill((min(seg(q, vec2(-0.027, -0.16), vec2(-0.02, -0.215)), seg(q, vec2(0.027, -0.16), vec2(0.02, -0.215))) - 0.0025) * s));
		col = mix(col, c, fill(d * s));
		col = mix(col, pal[1], fill(rbox(q - vec2(0, -0.235), vec2(0.026, 0.022), 0.006) * s));
	}
	for (int i = 0; i < 2; i++) { float f = float(i), h = 0.2 - 0.09 * f + 0.05 * sin(p.x * (3.0 + f) + rnd(f + 3.0) * 6.0); col = mix(col, mix(bright(fract(rnd(4.0) + 0.4 * f)), pal[1], 0.25 + 0.3 * f), fill(p.y - h)); }
	return col;
}
vec3 cables(vec2 p, float a, float px) {
	float n = 4.0 + floor(rnd(1.0) * 3.0);
	vec3 col = rnd(2.0) > 0.5 ? pal[1] : pal[0];
	vec2 q = p * n, id = floor(q), f = fract(q);
	float w = px * n;
	for (int k = 0; k < 2; k++) {
		vec2 g = f; if (h2(id + 3.0) > 0.5) g.x = 1.0 - g.x;
		vec2 c = k == 0 ? vec2(0.0) : vec2(1.0);
		float d = abs(length(g - c) - 0.5);
		vec3 ink = bright(h2(id + float(k) * 5.0 + 1.0));
		ink = bright(fract(floor(ns(p * 1.6 + float(k)) * 6.0) * 0.27 + rnd(3.0)));
		col = mix(col, rnd(2.0) > 0.5 ? pal[1] : pal[0], smoothstep(0.25 + w, 0.25 - w, d));
		vec3 tube = ink * (1.12 - 0.5 * smoothstep(0.02, 0.2, d));
		tube = mix(tube, mix(ink, pal[0], 0.6), smoothstep(0.035 + w, 0.035 - w, abs(length(g - c) - 0.44)) * 0.7);
		col = mix(col, tube, smoothstep(0.17 + w, 0.17 - w, d));
	}
	return col;
}

// p: x from 0 to the aspect, y from 0 (bottom) to 1.
vec3 picture(vec2 p, float a) {
	float px = max(fwidth(p.y), 0.0004) * 0.75;
	vec2 q = p + (vec2(ns(p * 34.0), ns(p * 34.0 + 50.0)) - 0.5) * 0.005;       // a hand, not a ruler
	q = clamp(q, vec2(0.0006), vec2(a, 1.0) - 0.0006);
	vec3 c;
	switch (style) {
		case 0: c = hills(q, a, px); break;
		case 1: c = blocks(p, a, px); break;
		case 2: c = flow(q, a, px); break;
		case 3: c = paper(q, a, px); break;
		case 4: c = night(q, a, px); break;
		case 5: c = circuit(p, a, px); break;
		case 6: c = skyline(p, a, px); break;
		case 7: c = scales(q, a, px); break;
		case 8: c = plant(q, a, px); break;
		case 9: c = rings(q, a, px); break;
		case 10: c = cat(q, a, px); break;
		case 11: c = vase(q, a, px); break;
		case 12: c = stones(q, a, px); break;
		case 13: c = boats(q, a, px); break;
		case 14: c = weave(p, a, px); break;
		case 15: c = stars(q, a, px); break;
		case 16: c = machine(q, a, px); break;
		case 17: c = fishes(q, a, px); break;
		case 18: c = balloons(q, a, px); break;
		default: c = cables(p, a, px); break;
	}
	// Brush strokes and canvas.
	float far = smoothstep(0.012, 0.003, px);
	c *= 1.0 + (fbm(vec2(p.x * 5.0 + p.y * 2.0, p.y * 60.0)) - 0.5) * 0.13;
	c *= 1.0 + 0.05 * far * (sin(p.x * 900.0) * sin(p.y * 900.0));
	return c;
}

// Wallpaper, wall paint and floors, for walls and floors only. Lengths are meters in the room. Kinds below 30 are the
// plain patterns of pattern.gdshaderinc. data/surfaces.json says which look uses which kind.
// Walls: 30 paint, 31 two halves, 32 stripes, 33 checks, 34 star chart, 35 waves, 36 fern, 37 terrazzo (also a floor),
// 38 brick, 39 slats, 40 scales, 41 circuit board, 42 fans, 43 lab panels, 44 marble
// Floors: 50 boards, 51 checkerboard, 52 cork, 53 carpet, 54 lawn, 55 herringbone, 56 hexagons, 57 courtyard tiles,
// 58 polished concrete, 59 cold aisle, 60 dance floor, 61 golden parquet
#include "pattern.gdshaderinc"

const float PI2 = 6.28318;

// Everything below gets px, the size of a pixel in meters. Edges are one pixel soft, and what is smaller than a pixel
// fades to its average, so nothing flickers from far away.
float inside(float d, float px) { return smoothstep(px, -px, d); }
float line(float d, float w, float px) { float r = max(w, px * 0.8); return smoothstep(r + px * 0.8, r - px * 0.8, abs(d)) * min(w / (px * 0.8), 1.0); }
float close_up(float size, float px) { return clamp(size / max(px, 1e-5) * 0.5 - 0.5, 0.0, 1.0); }     // 1 when details of this size can be seen
float every(float x, float n) { return (0.5 - abs(fract(x / n) - 0.5)) * n; }                       // distance to the next multiple of n
float half_of(float x, float n, float px) { return inside(abs(fract(x / n) - 0.5) * n - n * 0.25, px) * close_up(n * 0.5, px) + 0.5 * (1.0 - close_up(n * 0.5, px)); }
vec2 spin2(vec2 p, float a) { return vec2(p.x * cos(a) + p.y * sin(a), p.y * cos(a) - p.x * sin(a)); }
float stick(vec2 p, vec2 a, vec2 b) { vec2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / max(dot(d, d), 1e-5), 0.0, 1.0)); }
float plate(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float cloudy(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.28 + vnoise(p * 4.3 + 9.1) * 0.17; }
vec2 hash22(vec2 p) { return vec2(hash21(p + 1.7), hash21(p.yx + 9.2)); }
float leaf_at(vec2 p, float l, float w) { p.y -= l * 0.5; float r = (l * l * 0.25 + w * w) / (2.0 * w); return length(vec2(abs(p.x) + r - w, p.y)) - r; }
float star5(vec2 p, float r) {
	float a = abs(mod(atan(p.x, p.y) + PI2 / 10.0, PI2 / 5.0) - PI2 / 10.0);
	vec2 q = vec2(sin(a), cos(a)) * length(p) - vec2(0.0, r);
	vec2 n = normalize(vec2(0.62 * r, sin(PI2 / 10.0) * 0.45 * r));
	return dot(q, n);
}
// Wood: long soft streaks along x. Every board asks for another part of it.
float grain(vec2 p, float board, float px) { return mix(0.5, vnoise(vec2(p.x * 2.2 + board * 17.0, p.y * 46.0 + board * 5.0)) * 0.6 + vnoise(vec2(p.x * 5.0, p.y * 120.0 + board * 9.0)) * 0.4, close_up(0.02, px)); }


// --- Walls ----------------------------------------------------------------------------------------

vec3 paint(vec2 p, vec3 a, float px) { return a * (0.965 + 0.05 * cloudy(p * 1.4) + 0.02 * (vnoise(p * vec2(160.0, 34.0)) - 0.5) * close_up(0.012, px)); }

// Two colors with a thin line where a picture rail would be.
vec3 halves(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	float d = p.y - 1.08;
	vec3 col = mix(paint(p, a, px), paint(p, b, px), inside(d, px));
	return mix(col, c, inside(abs(d - 0.02) - 0.02, px));
}

vec3 stripes(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	float d = abs(fract(p.x / 0.5) - 0.5) * 0.5;
	vec3 col = mix(a, b, inside(d - 0.105, px));
	col = mix(col, c, line(d - 0.14, 0.006, px));
	return col * (0.98 + 0.03 * vnoise(p * vec2(8.0, 1.0)));
}

vec3 checks(vec2 p, vec3 a, vec3 b, float px) {
	float s = half_of(p.x, 0.3, px), t = half_of(p.y, 0.3, px);
	// Where the bands do not cross, the threads of both colors show.
	float weave = mix(1.0, 0.86 + 0.28 * half_of(p.x + p.y, 0.014, px), abs(s - t));
	return mix(a, b, (s + t) * 0.5) * mix(1.0, weave, close_up(0.014, px)) * (1.0 - 0.06 * s * t);
}

// Stars, some of them joined to signs nobody has named yet.
vec3 star_chart(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine) {
	vec2 id = floor(p / 0.28);
	float lines = 0.0, stars = 0.0, dust = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 n = id + vec2(float(x), float(y));
		vec2 at = (n + 0.5 + (hash22(n) - 0.5) * 0.62) * 0.28;
		float k = hash21(n + 3.3);
		vec2 q = p - at;
		vec2 right = (n + vec2(1.5, 0.5) + (hash22(n + vec2(1.0, 0.0)) - 0.5) * 0.62) * 0.28;
		vec2 above = (n + vec2(0.5, 1.5) + (hash22(n + vec2(0.0, 1.0)) - 0.5) * 0.62) * 0.28;
		if (hash21(n + 7.1) < 0.3) lines = max(lines, line(stick(p, at, right), 0.0028, px));
		if (hash21(n + 5.9) < 0.24) lines = max(lines, line(stick(p, at, above), 0.0028, px));
		stars = max(stars, k < 0.5 ? inside(star5(spin2(q, k * 9.0 - 1.8), 0.032 + 0.056 * k), px * 0.8) : inside(length(q) - 0.006 - 0.014 * (k - 0.5), px * 0.8));
		vec2 small = p - (n + hash22(n + 21.0)) * 0.28;
		dust = max(dust, inside(length(small) - 0.005, px) * close_up(0.012, px));
	}
	vec3 col = a * (0.9 + 0.2 * cloudy(p * 1.1));
	col = mix(col, b, 0.35 * smoothstep(0.45, 0.8, cloudy(p * 0.9 + 4.0)));
	col = mix(col, c, max(lines * 0.36, dust * 0.6));
	shine = stars;
	return mix(col, c, stars);
}

// Rows of overlapping circles. ring tells how far out a point is, from 0 to 1, and from where it is, seen from the middle.
// id is a number per circle, gap the way to the next circle that lies in front.
void scallops(vec2 p, float r, out float ring, out float gap, out vec2 id, out vec2 from) {
	float k = floor(p.y / (r * 0.5));
	ring = 0.0; gap = 1.0; id = vec2(0.0); from = vec2(0.0);
	for (int i = 1; i >= -2; i--) {
		float row = k + float(i);
		float side = mod(row, 2.0) * r;
		float n = floor((p.x - side) / (2.0 * r) + 0.5);
		vec2 q = p - vec2(n * 2.0 * r + side, row * r * 0.5);
		float d = length(q) / r;
		if (d < 1.0) { ring = d; gap = 1.0; id = vec2(n, row); from = q; }
		else gap = min(gap, d - 1.0);
	}
}

vec3 waves(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	float r, gap; vec2 id, q;
	scallops(p, 0.25, r, gap, id, q);
	float w = px / 0.25;
	float band = line(r - 0.95, 0.055, w) + line(r - 0.7, 0.05, w) + line(r - 0.46, 0.045, w) + inside(r - 0.2, w) + inside(gap, w);
	return mix(a, mix(b, c, 0.5 * hash21(id)), clamp(band, 0.0, 1.0)) * (0.98 + 0.03 * cloudy(p * 2.0));
}

// One branch with leaves on both sides, about half a meter tall.
float branch(vec2 p, float px, float lean) {
	p.x += lean * p.y * p.y;
	float d = stick(p, vec2(0.0, -0.24), vec2(0.0, 0.2)) - 0.0045;
	for (int i = 0; i < 6; i++) {
		float f = float(i), y = -0.17 + f * 0.066;
		vec2 q = vec2(abs(p.x), p.y - y - (p.x > 0.0 ? 0.03 : 0.0));
		d = min(d, leaf_at(spin2(q, f * 0.07 - 0.95), 0.135 - f * 0.012, 0.026 - f * 0.0018));
	}
	return min(d, leaf_at(p - vec2(0.0, 0.18), 0.1, 0.02));
}
vec3 fern(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px) {
	vec3 col = a * (0.98 + 0.04 * cloudy(p * 1.6));
	// Pale branches behind, green ones in front, and a few berries.
	for (int i = 0; i < 2; i++) {
		vec2 size = vec2(0.42, 0.62), q = p + (i == 0 ? vec2(0.21, 0.31) : vec2(0.0));
		float column = floor(q.x / size.x);
		q.y += mod(column, 2.0) * 0.31;
		vec2 id = vec2(column, floor(q.y / size.y));
		vec2 f = q - (id + 0.5) * size;
		float turn = (hash21(id + float(i) * 5.0) - 0.5) * 0.5;
		f = spin2(f, turn);
		float s = branch(f, px, turn);
		col = mix(col, i == 0 ? mix(a, b, 0.32) : mix(b, c, hash21(id + 2.0) * 0.6), inside(s, px));
		if (i == 1) for (int n = 0; n < 3; n++) {
			vec2 at = vec2(0.1 - float(n) * 0.022, 0.2 + float(n) * 0.026) * vec2(hash21(id) < 0.5 ? 1.0 : -1.0, 1.0);
			col = mix(col, d, inside(length(f - at) - 0.0125, px));
		}
	}
	return col;
}

// Chips of stone. Large ones on top of small ones.
vec3 terrazzo(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px) {
	vec3 col = a * (0.97 + 0.05 * cloudy(p * 3.0));
	for (int layer = 0; layer < 2; layer++) {
		float size = layer == 0 ? 0.085 : 0.17;
		vec2 q = p / size + float(layer) * 7.3, id = floor(q);
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 n = id + vec2(float(x), float(y));
			float k = hash21(n + 2.7);
			if (k < 0.3) continue;
			vec2 e = spin2(q - n - 0.5 - (hash22(n) - 0.5) * 0.55, k * 21.0);
			// A block with two corners cut off.
			float s = plate(e, vec2(0.36, 0.17 + 0.14 * hash21(n + 4.4)), 0.05);
			s = max(s, dot(e, vec2(0.8, 0.6)) - 0.23 - 0.1 * hash21(n + 8.1));
			s = max(s, dot(e, vec2(-0.5, 0.866)) - 0.17);
			float t = hash21(n + 6.6);
			vec3 chip = t < 0.4 ? b : (t < 0.72 ? c : d);
			col = mix(col, chip * (0.94 + 0.12 * hash21(n + 1.1)), inside(s * size, px));
		}
	}
	return col;
}

// Bricks painted white long ago. Here and there the old color comes through.
vec3 bricks(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	vec2 s = vec2(0.36, 0.125), q = p / s;
	float row = floor(q.y);
	q.x += mod(row, 2.0) * 0.5;
	vec2 id = vec2(floor(q.x), row), e = (fract(q) - 0.5) * s;
	float d = plate(e, s * 0.5 - 0.007, 0.012), k = hash21(id);
	float worn = smoothstep(0.66, 0.82, cloudy(p * 1.15 + 2.0) * 0.8 + k * 0.32) * (0.75 + 0.25 * vnoise(p * 60.0));
	vec3 brick = mix(a, c * (0.8 + 0.4 * hash21(id + 3.0)), worn) * (0.94 + 0.09 * k + 0.05 * (vnoise(p * 48.0) - 0.5) * close_up(0.02, px));
	brick *= 1.0 + 0.07 * smoothstep(0.02, 0.0, abs(d)) * clamp(e.y * 40.0, -1.0, 1.0) * close_up(0.012, px);
	return mix(b, brick, inside(d, px));
}

// Upright strips of wood in front of dark felt.
vec3 slats(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	float n = 0.115, id = floor(p.x / n), x = fract(p.x / n) - 0.5;
	float k = hash21(vec2(id, 4.0));
	vec3 wood = mix(a, b, k * 0.7 + 0.3 * grain(vec2(p.y, p.x), k * 20.0, px));
	wood *= mix(1.0, 1.07 - 0.9 * x * x - 0.12 * x, close_up(0.05, px));
	return mix(c, wood, mix(0.76, inside(abs(x) * n - n * 0.38, px), close_up(0.05, px)));
}

vec3 scales(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px, out float shine) {
	float r, gap; vec2 id, q;
	scallops(p, 0.13, r, gap, id, q);
	float k = hash21(id + 0.5);
	vec3 col = mix(a, k > 0.55 ? c : b, fract(k * 7.3) * 0.85);
	col *= 0.9 + 0.22 * (q.y / 0.13);                                  // glaze runs down and gets darker
	shine = 1.0 - max(line(r - 1.0, 0.055, px / 0.13), inside(gap - 0.02, px / 0.13));
	return mix(d, col, shine);
}

// Traces in bundles of three that turn at 45 degrees, chips, and golden pads.
vec3 circuit(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px, out float shine) {
	float n = 0.3, w = px / n;
	vec2 id = floor(p / n), f = fract(p / n);
	float k = hash21(id + 4.2), t = 1.0, pad = 1.0, chip = 1.0, legs = 1.0;
	if (k < 0.62) {
		// Two bundles, each around a corner of the cell.
		if (k < 0.31) f.x = 1.0 - f.x;
		float s = min(f.x + f.y, 2.0 - f.x - f.y);
		for (int i = 1; i <= 3; i++) t = min(t, abs(s - 0.25 * float(i)) * 0.7071);
	} else {
		if (k > 0.81) f = f.yx;
		// Everything ends in a pad or at a chip.
		bool has_chip = fract(k * 37.0) < 0.45;
		for (int i = 1; i <= 3; i++) {
			float at = 0.25 * float(i);
			vec2 e = vec2(min(f.x, 1.0 - f.x), f.y - at);
			if (has_chip) { t = min(t, stick(e, vec2(-0.1, 0.0), vec2(0.3, 0.0))); legs = min(legs, plate(vec2(e.x - 0.17, e.y), vec2(0.05, 0.03), 0.01)); legs = min(legs, plate(vec2(f.x - at, min(f.y, 1.0 - f.y) - 0.12), vec2(0.03, 0.05), 0.01)); t = min(t, stick(vec2(f.x - at, min(f.y, 1.0 - f.y)), vec2(0.0, -0.1), vec2(0.0, 0.1))); }
			else {
				float end = i == 2 ? 0.3 : 0.17;
				t = min(t, stick(e, vec2(-0.1, 0.0), vec2(end, 0.0)));
				pad = min(pad, abs(length(e - vec2(end, 0.0)) - 0.034) - 0.016);
				if (i == 2) { vec2 v = vec2(f.x - 0.5, min(f.y, 1.0 - f.y)); t = min(t, stick(v, vec2(0.0, -0.1), vec2(0.0, 0.17))); pad = min(pad, abs(length(v - vec2(0.0, 0.17)) - 0.034) - 0.016); }
				else { vec2 v = vec2(f.x - at, min(f.y, 1.0 - f.y)); t = min(t, stick(v, vec2(0.0, -0.1), vec2(0.0, 0.06))); pad = min(pad, abs(length(v - vec2(0.0, 0.06)) - 0.034) - 0.016); }
			}
		}
		if (has_chip) chip = plate(f - 0.5, vec2(0.32), 0.03);
	}
	vec3 col = a * (0.96 + 0.07 * cloudy(p * 2.0));
	col = mix(col, b, line(t, 0.026, w));
	shine = max(inside(pad, w), inside(legs, w));
	col = mix(col, c, shine);
	col = mix(col, d, inside(chip, w));
	col = mix(col, d * 1.9, inside(length(f - vec2(0.29, 0.71)) - 0.035, w) * step(chip, 0.0));
	shine *= 1.0 - inside(chip, w);
	return col;
}

// Golden fans.
vec3 fans(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine) {
	float r, gap; vec2 id, q;
	scallops(p, 0.4, r, gap, id, q);
	float w = px / 0.4;
	float angle = atan(q.x, q.y + 0.02);
	float rays = line(every(angle + 0.157, 0.314) * r, 0.0065, w) * smoothstep(0.24, 0.26, r) * smoothstep(0.8, 0.78, r);
	shine = clamp(line(r - 0.985, 0.013, w) + line(r - 0.8, 0.008, w) + line(r - 0.25, 0.009, w) + rays + inside(gap, w), 0.0, 1.0);
	vec3 col = mix(a, b, smoothstep(0.25, 1.0, r)) * (0.97 + 0.05 * cloudy(p * 3.0));
	return mix(col, c, shine);
}

// Dark plates with screws. A thin light runs through some of the gaps.
vec3 panels(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine, out float glow) {
	vec2 s = vec2(0.75, 0.5), q = p / s;
	q.x += mod(floor(q.y), 2.0) * 0.5;
	vec2 id = floor(q), e = (fract(q) - 0.5) * s;
	float d = plate(e, s * 0.5 - 0.012, 0.03), k = hash21(id + 0.9);
	vec3 col = mix(a, b, k) * (0.94 + 0.12 * (e.y / s.y + 0.5));
	col *= 1.0 + 0.35 * line(d + 0.012, 0.004, px) * clamp(e.y * 9.0, -1.0, 1.0);
	col = mix(col, b * 1.6, inside(length(abs(e) - s * 0.5 + 0.055) - 0.009, px));
	if (k > 0.72) for (int i = 0; i < 4; i++) col = mix(col, a * 0.45, inside(plate(e - vec2(0.0, 0.075 - float(i) * 0.05), vec2(0.17, 0.011), 0.01), px));
	// The light: along the top of every third row, and up at some plates.
	float row = floor(p.y / 0.5 + 0.5);
	glow = line(p.y - row * 0.5, 0.0075, px) * step(mod(row + 1.0, 3.0), 0.5);
	col = mix(mix(a * 0.3, col, inside(d, px)), c, glow);
	shine = 1.0 - glow;
	return col;
}

// Large plates of stone with gray and golden veins.
float vein(vec2 p, float bend, float w, float px) {
	vec2 q = p + vec2(cloudy(p * 1.7 + bend), cloudy(p * 1.7 + 31.0 + bend)) * 0.75;
	float n = vnoise(q * 1.5 + bend) - 0.5;
	return line(n * 0.42, w * (0.35 + 1.3 * vnoise(p * 3.0 + bend)), px);
}
vec3 marble(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine) {
	vec2 slab = floor(p / vec2(1.25, 1.3));
	vec2 q = p + slab * vec2(3.7, 5.1);
	vec3 col = mix(a, b, 0.3 * smoothstep(0.42, 0.85, cloudy(q * 1.5)) + 0.1 * vnoise(q * 9.0));
	col = mix(col, b, 0.6 * vein(q, 4.0, 0.006, px) + 0.35 * vein(q * 1.7, 9.0, 0.004, px));
	float gold = vein(q * 0.7, 17.0, 0.0065, px);
	col = mix(col, c, gold);
	float joint = max(line(every(p.x, 1.25), 0.003, px), line(every(p.y, 1.3), 0.003, px));
	shine = 1.0 - joint;
	return mix(col, b * 0.7, joint * 0.8);
}


// --- Floors ---------------------------------------------------------------------------------------

vec3 boards(vec2 p, vec3 a, vec3 b, float px) {
	vec2 s = vec2(2.0, 0.25);
	float row = floor(p.y / s.y);
	float x = p.x + hash21(vec2(row, 3.0)) * 7.0, n = floor(x / s.x), k = hash21(vec2(n, row));
	vec2 e = vec2(every(x, s.x), every(p.y, s.y));
	vec2 knot = vec2(x - (n + 0.2 + 0.6 * fract(k * 9.0)) * s.x, p.y - (row + 0.3 + 0.4 * fract(k * 5.0)) * s.y);
	float around = length(knot * vec2(0.45, 1.0));
	float bend = exp(-around * around * 260.0) * 0.022 * step(0.55, k);
	vec3 col = mix(a, b, k * 0.62 + 0.38 * grain(vec2(p.x, p.y + sign(knot.y) * bend), k * 13.0, px));
	col = mix(col, b * 0.62, inside(around - 0.009, px) * step(0.55, k) * 0.8);
	return col * (1.0 - 0.45 * max(line(e.x, 0.003, px), line(e.y, 0.004, px)));
}

vec3 checkerboard(vec2 p, vec3 a, vec3 b, float px, out float shine) {
	vec2 cell = floor(p / 0.5), e = vec2(every(p.x, 0.5), every(p.y, 0.5));
	float dark = mod(cell.x + cell.y, 2.0);
	vec2 q = p + cell * 3.3;
	vec3 col = mix(a, b, dark) * (0.95 + 0.09 * cloudy(q * 3.0));
	col = mix(col, mix(b, a, dark), 0.2 * vein(q * 1.4, 2.0, 0.006, px));
	float joint = max(line(e.x, 0.004, px), line(e.y, 0.004, px));
	shine = 1.0 - joint;
	return mix(col, mix(a, b, 0.45), joint * 0.8);
}

vec3 cork(vec2 p, vec3 a, vec3 b, vec3 c, float px) {
	vec2 cell = floor(p / 0.5);
	vec2 q = p + cell * 1.37;
	float f = close_up(0.02, px);
	// Small crumbs in three tones. Two turned grids hide each other's rows.
	float dark = smoothstep(0.6, 0.74, vnoise(spin2(q, 0.6) * 62.0) * 0.6 + vnoise(spin2(q, 1.3) * 47.0) * 0.4);
	float pale = smoothstep(0.58, 0.74, vnoise(spin2(q, 0.9) * 55.0 + 20.0) * 0.6 + vnoise(spin2(q, 0.2) * 71.0) * 0.4);
	vec3 col = mix(a, b, 0.1 + 0.35 * vnoise(q * 21.0));
	col = mix(col, b * 0.72, mix(0.12, dark, f) * 0.8);
	col = mix(col, c, mix(0.12, pale, f) * 0.7) * (0.97 + 0.06 * hash21(cell));
	return col * (1.0 - 0.22 * max(line(every(p.x, 0.5), 0.003, px), line(every(p.y, 0.5), 0.003, px)));
}

// Soft wool, freshly vacuumed: every lane lies the other way.
vec3 carpet(vec2 p, vec3 a, vec3 b, float px) {
	float lane = p.x + 0.03 * sin(p.y * 3.0);
	float light = half_of(lane, 1.0, max(px, 0.02));
	float wool = mix(0.5, vnoise(p * 95.0) * 0.6 + vnoise(p * 190.0) * 0.4, close_up(0.015, px));
	return mix(a, b, 0.25 + 0.4 * light + 0.35 * (cloudy(p * 5.0) - 0.5)) * (0.86 + 0.28 * wool);
}

// Mown in lanes, with daisies.
vec3 lawn(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px) {
	float light = half_of(p.x, 1.0, max(px, 0.03));
	float blades = mix(0.5, vnoise(p * vec2(120.0, 42.0)) * 0.55 + vnoise(p * vec2(60.0, 90.0) + 7.0) * 0.45, close_up(0.02, px));
	vec3 col = mix(a, b, 0.2 + 0.5 * light + 0.5 * (cloudy(p * 6.0) - 0.5)) * (0.72 + 0.56 * blades);
	vec2 id = floor(p / 0.4);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 n = id + vec2(float(x), float(y));
		if (hash21(n + 11.0) < 0.62) continue;
		vec2 q = p - (n + hash22(n + 2.0)) * 0.4;
		float r = length(q), petals = 0.02 + 0.008 * cos(atan(q.y, q.x) * 7.0 + hash21(n) * 6.0);
		col = mix(col, a * 0.6, 0.4 * inside(length(q - vec2(0.006, 0.01)) - 0.026, 0.01));
		col = mix(col, c, inside(r - petals, px));
		col = mix(col, d, inside(r - 0.009, px));
	}
	return col;
}

// Herringbone. e is the place on the board from its middle, id a number per board.
void zigzag(vec2 p, float w, out vec2 e, out vec2 id, out float upright) {
	const float N = 4.0;
	vec2 q = spin2(p, PI2 / 8.0) / w, i = floor(q);
	float k = mod(i.x - i.y, 2.0 * N);
	upright = step(N, k);
	if (k < N) { id = vec2(i.x - k, i.y); e = q - id - vec2(N * 0.5, 0.5); }
	else { id = vec2(i.x, i.y - (2.0 * N - 1.0 - k)); e = (q - id - vec2(0.5, N * 0.5)).yx; id += 50.0; }
	e *= w;
}
vec3 herringbone(vec2 p, vec3 a, vec3 b, float px) {
	vec2 e, id; float up;
	zigzag(p, 0.12, e, id, up);
	float k = hash21(id), d = max(abs(e.x) - 0.24, abs(e.y) - 0.06);
	vec3 col = mix(a, b, k * 0.6 + 0.4 * grain(e + id * 0.37, k * 11.0, px)) * mix(1.03, 0.94, up);
	return col * (1.0 - 0.42 * line(d, 0.0028, px));
}

vec3 hexagons(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px, out float shine) {
	vec2 s = vec2(1.0, 1.7320508) * 0.25;
	vec2 q1 = mod(p, s) - s * 0.5, q2 = mod(p + s * 0.5, s) - s * 0.5;
	vec2 q = dot(q1, q1) < dot(q2, q2) ? q1 : q2;
	vec2 id = floor((p - q) / s * 2.0 + 0.5);
	float e = 0.125 - max(abs(q.x), abs(dot(abs(q), vec2(0.5, 0.8660254))));
	float k = hash21(id + 1.3);
	vec3 col = (k < 0.6 ? a : (k < 0.84 ? b : c)) * (0.95 + 0.1 * hash21(id + 5.0));
	shine = 1.0 - line(e, 0.006, px);
	return mix(d, col, shine);
}

// Painted cement tiles. Four of them make a star.
vec3 courtyard(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float px) {
	vec2 cell = floor(p / 0.5), f = abs(fract(p) - 0.5);               // the pattern repeats every meter, mirrored both ways
	vec2 g = f.x > f.y ? f : f.yx;
	vec3 col = a;
	col = mix(col, b, inside(abs(length(f - 0.5) - 0.3) - 0.035, px));                   // rings around the corners
	col = mix(col, c, inside(length(f - 0.5) - 0.19, px));
	col = mix(col, a, inside(leaf_at(spin2(0.5 - f, -PI2 / 8.0), 0.17, 0.04), px));
	float star = min(max(f.x, f.y) - 0.15, (f.x + f.y) * 0.7071 - 0.15);
	col = mix(col, b, inside(star, px));
	col = mix(col, d, inside(star + 0.032, px));
	col = mix(col, a, inside(length(f) - 0.055, px));
	col = mix(col, b, inside(leaf_at(vec2(g.y, g.x - 0.235), 0.21, 0.035), px));           // a petal towards every side
	col = mix(col, col * 0.93, vnoise(p * 7.0 + cell));
	return col * (1.0 - 0.3 * max(line(every(p.x, 0.5), 0.003, px), line(every(p.y, 0.5), 0.003, px))) * (0.97 + 0.05 * hash21(cell));
}

vec3 concrete(vec2 p, vec3 a, vec3 b, float px, out float shine) {
	vec2 slab = floor(p / vec2(2.0, 2.0));
	vec2 q = p + slab * 5.3;
	float n = cloudy(q * 1.6) * 0.65 + cloudy(q * 5.0 + 8.0) * 0.35;
	vec3 col = mix(a, b, smoothstep(0.25, 0.75, n)) * (0.97 + 0.06 * vnoise(q * 70.0) * close_up(0.015, px));
	col *= 1.0 - 0.28 * vein(q * 0.7, 6.0, 0.0012, px) * step(0.45, vnoise(q * 0.8 + 3.0));
	float joint = max(line(every(p.x, 2.0), 0.005, px), line(every(p.y, 2.0), 0.005, px));
	shine = 1.0 - joint;
	return col * (1.0 - 0.5 * joint);
}

// Raised tiles of half a meter. Some let the air through, and the light from below.
vec3 cold_aisle(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine, out float glow) {
	vec2 id = floor(p / 0.5), e = (fract(p / 0.5) - 0.5) * 0.5;
	float open = step(mod(id.x + 2.0 * id.y, 4.0), 0.5), k = hash21(id);
	float d = plate(e, vec2(0.244), 0.012);
	vec3 col = mix(a, b, 0.3 * k + 0.25 * vnoise(p * 60.0) * close_up(0.02, px)) * (1.0 + 0.3 * line(d + 0.008, 0.004, px));
	// Five by five slots.
	vec2 h = (fract(e / 0.076 + 0.5) - 0.5) * 0.076;
	float slot = inside(plate(h, vec2(0.028, 0.0135), 0.0135), px) * step(max(abs(e.x), abs(e.y)), 0.19) * open;
	slot = mix(0.28 * open * step(max(abs(e.x), abs(e.y)), 0.19), slot, close_up(0.027, px));
	glow = slot * (0.65 + 0.35 * cloudy(p * 1.5));
	col = mix(col, c, slot);
	float gap = 1.0 - inside(d, px);
	shine = (1.0 - gap) * (1.0 - slot);
	return mix(col, a * 0.35, gap);
}

// Glass tiles that change their color slowly.
vec3 dance(vec2 p, vec3 a, vec3 b, vec3 c, vec3 d, float time, float px, out float shine, out float glow) {
	vec2 id = floor(p / 0.5), e = (fract(p / 0.5) - 0.5) * 0.5;
	float box = plate(e, vec2(0.232), 0.03);
	float t = time * 0.16 + hash21(id + 0.4) * 4.0 + 0.5 * (id.x + id.y), n = mod(floor(t), 3.0), f = smoothstep(0.72, 1.0, fract(t));
	vec3 now = n < 0.5 ? b : (n < 1.5 ? c : d), next = n < 0.5 ? c : (n < 1.5 ? d : b);
	vec3 lamp = mix(now, next, f);
	float on = inside(box, px);
	glow = on * (0.3 + 0.5 * exp(-dot(e, e) * 34.0));
	shine = on;
	return mix(a, lamp * (0.75 + 0.35 * exp(-dot(e, e) * 30.0)), on);
}

// Golden boards in arrows, brass between the columns.
vec3 parquet(vec2 p, vec3 a, vec3 b, vec3 c, float px, out float shine) {
	float n = 0.5, column = floor(p.x / n), x = fract(p.x / n) - 0.5;
	float side = mod(column, 2.0) < 0.5 ? 1.0 : -1.0;
	float y = p.y + side * x * n * 0.8, h = 0.125, id = floor(y / h), k = hash21(vec2(column, id));
	vec2 along = vec2(p.x, y);
	vec3 col = mix(a, b, 0.65 * k + 0.35 * grain(along, k * 7.0, px)) * (side > 0.0 ? 1.04 : 0.95);
	col *= 1.0 - 0.3 * line(every(y, h), 0.0025, px);
	float brass = line(every(p.x, n), 0.009, px);
	// A small diamond on every joint of the brass.
	vec2 q = vec2(every(p.x, n), every(p.y + 0.25, 0.5));
	float gem = (q.x + q.y) - 0.045;
	brass = max(brass, inside(gem, px));
	col = mix(col, b * 0.45, inside(gem + 0.02, px));
	shine = max(0.55, brass);
	return mix(col, c, brass * (1.0 - inside(gem + 0.02, px)));
}


// --- All of them ----------------------------------------------------------------------------------

// Returns the color, and in w how smooth the spot is. glow is light that comes out of the surface.
vec4 room_look(int kind, vec3 wp, vec3 wn, vec3 a, vec3 b, vec3 c, vec3 d, float time, out float glow) {
	glow = 0.0;
	if (kind < 30) return vec4(surface_pattern(kind, wp, wn, a, b), 1.0);
	vec2 p = abs(wn.y) > 0.5 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	vec2 size = fwidth(p);
	float px = max(max(size.x, size.y) * 0.7, 1e-5), s = 1.0;
	vec3 o = a;
	if (kind == 30) o = paint(p, a, px);
	else if (kind == 31) o = halves(p, a, b, c, px);
	else if (kind == 32) o = stripes(p, a, b, c, px);
	else if (kind == 33) o = checks(p, a, b, px);
	else if (kind == 34) o = star_chart(p, a, b, c, px, s);
	else if (kind == 35) o = waves(p, a, b, c, px);
	else if (kind == 36) o = fern(p, a, b, c, d, px);
	else if (kind == 37) o = terrazzo(p, a, b, c, d, px);
	else if (kind == 38) o = bricks(p, a, b, c, px);
	else if (kind == 39) o = slats(p, a, b, c, px);
	else if (kind == 40) o = scales(p, a, b, c, d, px, s);
	else if (kind == 41) o = circuit(p, a, b, c, d, px, s);
	else if (kind == 42) o = fans(p, a, b, c, px, s);
	else if (kind == 43) o = panels(p, a, b, c, px, s, glow);
	else if (kind == 44) o = marble(p, a, b, c, px, s);
	else if (kind == 50) o = boards(p, a, b, px);
	else if (kind == 51) o = checkerboard(p, a, b, px, s);
	else if (kind == 52) o = cork(p, a, b, c, px);
	else if (kind == 53) o = carpet(p, a, b, px);
	else if (kind == 54) o = lawn(p, a, b, c, d, px);
	else if (kind == 55) o = herringbone(p, a, b, px);
	else if (kind == 56) o = hexagons(p, a, b, c, d, px, s);
	else if (kind == 57) o = courtyard(p, a, b, c, d, px);
	else if (kind == 58) o = concrete(p, a, b, px, s);
	else if (kind == 59) o = cold_aisle(p, a, b, c, px, s, glow);
	else if (kind == 60) o = dance(p, a, b, c, d, time, px, s, glow);
	else if (kind == 61) o = parquet(p, a, b, c, px, s);
	return vec4(o, s);
}

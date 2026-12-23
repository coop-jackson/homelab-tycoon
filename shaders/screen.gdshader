shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "pattern.gdshaderinc"
uniform vec3 bg : source_color = vec3(0.03, 0.06, 0.09);
uniform vec3 ink : source_color = vec3(0.4, 1.0, 0.6);
uniform float energy = 1.3;
uniform int mode = 0; // 0 terminal, 1 graph, 2 sky with hills, 3 rainy dusk, 20 city by day, 21 city in the rain, 22 world map
uniform vec3 far : source_color = vec3(0.4, 0.5, 0.5);
uniform float snow = 0.0; // night windows: snowflakes instead of running drops
uniform sampler2D land : filter_nearest; // world map, see geo.gd
uniform vec2 pins[9]; // home first, then the cities with an office
uniform int pin_count = 0;
uniform float night = 0.0; // 0 by day, 1 at night. Only windows look at it.
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

// Evening sky: the day's colors sink into dark blue.
vec3 sky(vec2 uv, float share) {
	vec3 day = mix(bg, ink, smoothstep(0.0, 1.0, uv.y));
	return mix(day, mix(vec3(0.02, 0.035, 0.1), vec3(0.09, 0.13, 0.27), uv.y), night * 0.94 * share);
}

vec3 stars(vec2 p) {
	vec2 q = p * 24.0;
	float seed = hash21(floor(q) + 4.0);
	float blink = 0.7 + 0.3 * sin(TIME * 1.5 + seed * 60.0);
	return vec3(0.9, 0.94, 1.0) * step(0.9, seed) * smoothstep(0.16, 0.05, length(fract(q) - 0.5)) * blink * night * night;
}

float flakes(vec2 p) {
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		float depth = 1.0 + float(i) * 0.6;
		vec2 q = p * vec2(9.0, 7.0) * depth + vec2(0.4 * sin(TIME * 0.5 + float(i)), TIME * 0.55 / depth + float(i) * 5.3);
		vec2 cell = floor(q);
		vec2 at = 0.25 + 0.5 * vec2(hash21(cell), hash21(cell + 7.7));
		s += smoothstep(0.13, 0.04, length(fract(q) - at)) * step(0.45, hash21(cell + 3.3)) / depth;
	}
	return s;
}

// One row of buildings. x runs along the wall, so the city continues from window to window.
vec4 houses(vec2 p, float wide, float low, float high, float seed) {
	float id = floor(p.x / wide);
	float roof = low + (high - low) * hash21(vec2(id, seed));
	roof += 0.06 * step(0.7, hash21(vec2(id, seed + 3.0))) * step(abs(fract(p.x / wide) - 0.5), 0.12);
	float gap = step(0.04, fract(p.x / wide));
	vec2 cell = vec2(p.x / wide * 5.0, p.y * 13.0);
	vec2 e = fract(cell);
	float pane = step(0.28, e.x) * step(e.x, 0.78) * step(0.3, e.y) * step(e.y, 0.72);
	return vec4(step(p.y, roof) * gap, pane, hash21(floor(cell) + seed), hash21(vec2(id, seed + 9.0)));
}

void fragment() {
	vec2 uv = UV;
	vec3 c = bg;
	if (mode == 0) {
		float rows = 11.0;
		float r = floor(uv.y * rows + floor(TIME * 1.2));
		float len = 0.2 + 0.7 * hash21(vec2(r, 1.7));
		float word = step(0.28, hash21(vec2(floor(uv.x * 26.0), r)));
		float line = step(0.3, fract(uv.y * rows)) * step(fract(uv.y * rows), 0.8);
		c = mix(bg, ink, line * word * step(0.06, uv.x) * step(uv.x, len));
	} else if (mode == 1) {
		float x = uv.x * 6.0 + TIME * 0.25;
		float h = 0.25 + 0.5 * vnoise(vec2(x, 2.0)) + 0.1 * vnoise(vec2(x * 5.0, 9.0));
		float y = 1.0 - uv.y;
		c = mix(bg, ink * 0.35, step(y, h));
		c = mix(c, ink, smoothstep(0.05, 0.02, abs(y - h)));
	} else if (mode == 20 || mode == 21) {
		bool wet = mode == 21;
		c = sky(uv, wet ? 0.5 : 1.0);
		vec2 p = vec2(wpos.x - wpos.z, 1.0 - uv.y);
		c += stars(p * vec2(1.0, 2.0)) * (wet ? 0.0 : 1.0);
		if (wet) {
			vec2 drop = vec2(p.x * 11.0, p.y * 5.0 + TIME * (0.5 + hash21(vec2(floor(p.x * 11.0), 2.0))));
			float streak = smoothstep(0.75, 1.0, vnoise(drop)) * smoothstep(0.5, 0.1, abs(fract(drop.x) - 0.5));
			p += streak * 0.04 * (1.0 - snow);
			c += mix(streak * 0.2, flakes(p) * 0.7, snow);
		} else {
			float cloud = vnoise(vec2(p.x * 1.2 + TIME * 0.02, p.y * 9.0)) * vnoise(vec2(p.x * 2.8, p.y * 14.0));
			c = mix(c, vec3(1.0), smoothstep(0.32, 0.6, cloud) * 0.45 * (1.0 - 0.85 * night));
		}
		for (int row = 0; row < 3; row++) {
			float near = float(row);
			vec4 h = houses(p + near * 1.7, 0.62 - near * 0.1, 0.42 - near * 0.13, 0.86 - near * 0.24, 4.0 + near * 7.0);
			vec3 wall = mix(mix(far, ink, 0.36), far * 0.58, near * 0.5) * (0.9 + 0.2 * h.w);
			wall = mix(wall, vec3(0.035, 0.05, 0.11) * (1.3 - near * 0.3), night * (wet ? 0.5 : 0.93));
			float lit = step(wet ? 0.5 : mix(0.8, 0.55, night), h.z);
			vec3 pane = mix(wall * 0.8, vec3(1.0, 0.8, 0.48), lit * (wet ? 1.0 : 0.85));
			c = mix(c, mix(wall, pane, h.y), h.x);
		}
	} else if (mode == 22) {
		// Land made of dots, and traffic between home and the other cities.
		vec2 g = uv * vec2(96.0, 40.0);
		float ground = texture(land, (floor(g) + 0.5) / vec2(96.0, 40.0)).r;
		c = mix(bg, ink * 0.5, ground * smoothstep(0.44, 0.3, length(fract(g) - 0.5)));
		vec2 stretch = vec2(2.5, 1.0);
		for (int i = 1; i < pin_count; i++) {
			vec2 a = pins[0];
			vec2 b = pins[i];
			float bend = 0.16 * min(1.0, distance(a, b) * 2.0);
			// The line, found by where along the way this pixel is.
			float along = clamp((uv.x - a.x) / (b.x - a.x), 0.0, 1.0);
			vec2 on = mix(a, b, along) - vec2(0.0, bend * sin(along * 3.14159));
			float inside = step(min(a.x, b.x), uv.x) * step(uv.x, max(a.x, b.x));
			c += ink * 0.4 * smoothstep(0.012, 0.003, abs(uv.y - on.y)) * inside;
			for (int n = 0; n < 2; n++) {
				float t = fract(TIME * 0.17 + float(i) * 0.31 + float(n) * 0.5);
				if (n == 1) t = 1.0 - t;
				vec2 at = mix(a, b, t) - vec2(0.0, bend * sin(t * 3.14159));
				c += ink * smoothstep(0.024, 0.006, length((uv - at) * stretch));
			}
			float ring = abs(length((uv - b) * stretch) - 0.06 * fract(TIME * 0.4 + float(i) * 0.37));
			c += ink * smoothstep(0.009, 0.002, ring) * (1.0 - fract(TIME * 0.4 + float(i) * 0.37));
			c = mix(c, vec3(1.0, 0.72, 0.3), smoothstep(0.03, 0.022, length((uv - b) * stretch)));
		}
		c = mix(c, vec3(1.0, 0.45, 0.32), smoothstep(0.042, 0.032, length((uv - pins[0]) * stretch)));
	} else {
		c = sky(uv, mode == 2 ? 1.0 : 0.5);
		vec2 w = vec2(uv.x + float(int((NODE_POSITION_WORLD.x + UV2.x) * 7.0)) * 0.37, 1.0 - uv.y);
		if (mode == 2) {
			float cloud = vnoise(vec2(w.x * 3.0 + TIME * 0.02, w.y * 9.0)) * vnoise(vec2(w.x * 7.0, w.y * 14.0));
			c = mix(c, vec3(1.0), smoothstep(0.32, 0.6, cloud) * 0.5 * (1.0 - 0.85 * night));
			c += stars(w);
			vec3 dark = vec3(0.03, 0.05, 0.1);
			float back = step(w.y, 0.34 + 0.12 * sin(w.x * 4.0 + 1.0));
			c = mix(c, mix(mix(far, ink, 0.45), dark * 1.5, night * 0.93), back);
			float front = step(w.y, 0.2 + 0.09 * sin(w.x * 6.0 + 4.0));
			c = mix(c, mix(far, dark, night * 0.93), front);
			// Someone else is still awake over there.
			vec2 g = vec2(w.x * 16.0, w.y * 12.0);
			float hut = step(0.86, hash21(floor(g) + 2.0)) * step(length(fract(g) - 0.5), 0.2);
			c = mix(c, vec3(1.0, 0.75, 0.4), hut * back * night);
		} else {
			// Dark houses with a few lit windows, seen through running drops.
			vec2 drop = vec2(w.x * 26.0, w.y * 5.0 + TIME * (0.5 + hash21(vec2(floor(w.x * 26.0), 2.0))));
			float streak = smoothstep(0.75, 1.0, vnoise(drop)) * smoothstep(0.5, 0.1, abs(fract(drop.x) - 0.5));
			streak *= 1.0 - snow;
			w += streak * 0.05;
			float roof = 0.25 + 0.2 * hash21(vec2(floor(w.x * 5.0), 5.0));
			if (w.y < roof) {
				c = far;
				vec2 cell = vec2(w.x * 20.0, w.y * 14.0);
				vec2 e = fract(cell);
				float lit = step(0.72, hash21(floor(cell)));
				c = mix(c, vec3(0.85, 0.9, 1.0), snow * step(roof - 0.035, w.y) * 0.8);
				c = mix(c, vec3(1.0, 0.72, 0.36), lit * step(0.25, e.x) * step(e.x, 0.75) * step(0.3, e.y) * step(e.y, 0.8));
			}
			c += streak * 0.22 + flakes(vec2(w.x, w.y)) * 0.8 * snow;
		}
	}
	ALBEDO = c * energy;
}

shader_type spatial;
render_mode unshaded, shadows_disabled;
// Decor that shines by itself: the arcade game, lamp shades and lit panels.
#include "pattern.gdshaderinc"
uniform int mode = 0; // 0 arcade game, 1 lamp shade, 2 lit panel, brighter at the top
uniform vec3 bg : source_color = vec3(0.05, 0.05, 0.12);
uniform vec3 ink : source_color = vec3(1.0, 0.9, 0.6);
uniform vec3 extra : source_color = vec3(1.0, 0.4, 0.4);
uniform float energy = 1.0;
uniform vec2 span = vec2(0.0, 1.0); // lowest and highest point of a shade or panel
varying vec3 opos;
void vertex() { opos = VERTEX; }

const int ROWS[8] = { 24, 60, 126, 219, 255, 36, 90, 165 };

// One small monster, 8 by 8 dots. at counts dots from its top left corner.
float monster(vec2 at) {
	if (at.x < 0.0 || at.y < 0.0 || at.x >= 8.0 || at.y >= 8.0) return 0.0;
	return float((ROWS[int(at.y)] >> (7 - int(at.x))) & 1);
}

float saw(float t) { return abs(fract(t) * 2.0 - 1.0); }

void fragment() {
	vec3 c = bg;
	if (mode == 0) {
		vec2 p = floor(vec2(UV.x * 56.0, UV.y * 44.0));
		c += 0.05 * step(0.985, hash21(p + floor(TIME * 0.7)));
		// Three rows march from side to side. Some of them are gone already.
		vec2 q = p - vec2(4.0 + floor(saw(TIME * 0.09) * 5.0) * 2.0, 7.0);
		vec2 cell = floor(q / vec2(10.0, 9.0));
		if (cell.x >= 0.0 && cell.x < 4.0 && cell.y >= 0.0 && cell.y < 3.0) {
			float here = step(fract(TIME * 0.04), hash21(cell + 3.0) * 0.9 + 0.1);
			vec3 tone = cell.y < 0.5 ? extra : (cell.y < 1.5 ? ink : vec3(0.4, 0.95, 0.85));
			c = mix(c, tone, monster(q - cell * vec2(10.0, 9.0)) * here);
		}
		// The player and a shot.
		float ship = floor(8.0 + 36.0 * vnoise(vec2(TIME * 0.6, 4.0)));
		c = mix(c, ink, step(abs(p.x - ship), p.y > 39.5 ? 3.0 : 0.6) * step(38.5, p.y) * step(p.y, 41.5));
		float shot = floor(38.0 - fract(TIME * 1.3) * 34.0);
		c = mix(c, vec3(1.0), step(abs(p.x - floor(8.0 + 36.0 * vnoise(vec2(floor(TIME * 1.3) / 1.3 * 0.6, 4.0)))), 0.5) * step(abs(p.y - shot), 1.2));
		// Score.
		c = mix(c, extra, step(p.y, 3.5) * step(1.5, p.y) * step(3.0, p.x) * step(p.x, 6.0 + floor(fract(TIME * 0.04) * 26.0)));
	} else {
		float h = clamp((opos.y - span.x) / max(span.y - span.x, 0.001), 0.0, 1.0);
		float near = mode == 1 ? (1.0 - abs(h - 0.42) * 1.15) * (0.5 + 0.5 * clamp(dot(NORMAL, VIEW), 0.0, 1.0)) : h;
		c = mix(bg, ink, clamp(near, 0.0, 1.0));
	}
	ALBEDO = c * energy;
}

shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "pattern.gdshaderinc"
uniform vec3 bg : source_color = vec3(0.03, 0.06, 0.09);
uniform vec3 ink : source_color = vec3(0.4, 1.0, 0.6);
uniform float energy = 1.3;
uniform int mode = 0; // 0 terminal, 1 graph, 2 sky with hills, 3 rainy dusk
uniform vec3 far : source_color = vec3(0.4, 0.5, 0.5);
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
	} else {
		c = mix(bg, ink, smoothstep(0.0, 1.0, uv.y));
		vec2 w = vec2(uv.x + float(int(NODE_POSITION_WORLD.x * 7.0)) * 0.37, 1.0 - uv.y);
		if (mode == 2) {
			float cloud = vnoise(vec2(w.x * 3.0 + TIME * 0.02, w.y * 9.0)) * vnoise(vec2(w.x * 7.0, w.y * 14.0));
			c = mix(c, vec3(1.0), smoothstep(0.32, 0.6, cloud) * 0.5);
			c = mix(c, mix(far, ink, 0.45), step(w.y, 0.34 + 0.12 * sin(w.x * 4.0 + 1.0)));
			c = mix(c, far, step(w.y, 0.2 + 0.09 * sin(w.x * 6.0 + 4.0)));
		} else {
			// Dark houses with a few lit windows, seen through running drops.
			vec2 drop = vec2(w.x * 26.0, w.y * 5.0 + TIME * (0.5 + hash21(vec2(floor(w.x * 26.0), 2.0))));
			float streak = smoothstep(0.75, 1.0, vnoise(drop)) * smoothstep(0.5, 0.1, abs(fract(drop.x) - 0.5));
			w += streak * 0.05;
			float roof = 0.25 + 0.2 * hash21(vec2(floor(w.x * 5.0), 5.0));
			if (w.y < roof) {
				c = far;
				vec2 cell = vec2(w.x * 20.0, w.y * 14.0);
				vec2 e = fract(cell);
				float lit = step(0.72, hash21(floor(cell)));
				c = mix(c, vec3(1.0, 0.72, 0.36), lit * step(0.25, e.x) * step(e.x, 0.75) * step(0.3, e.y) * step(e.y, 0.8));
			}
			c += streak * 0.22;
		}
	}
	ALBEDO = c * energy;
}

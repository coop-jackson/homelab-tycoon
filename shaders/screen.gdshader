shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "pattern.gdshaderinc"
uniform vec3 bg : source_color = vec3(0.03, 0.06, 0.09);
uniform vec3 ink : source_color = vec3(0.4, 1.0, 0.6);
uniform float energy = 1.3;
uniform int mode = 0; // 0 terminal, 1 graph, 2 sky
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
	}
	ALBEDO = c * energy;
}

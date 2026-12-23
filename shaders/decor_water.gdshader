shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Water in the decor: a fish tank, a pool and threads that fall from above.
#include "pattern.gdshaderinc"
uniform int mode = 0; // 0 tank, 1 falling threads, 2 pool
uniform vec3 color : source_color = vec3(0.3, 0.7, 0.8);
uniform float glow = 0.2;
uniform float reach = 0.9; // where falling water meets the pool, from its middle
varying vec3 opos;
void vertex() { opos = VERTEX; }

void fragment() {
	vec3 c = color;
	float a = 0.3;
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
	if (mode == 0) {
		float light = vnoise(opos.xy * 9.0 + vec2(TIME * 0.35, TIME * 0.2)) * vnoise(opos.xy * 14.0 - vec2(TIME * 0.3, 0.0));
		c = mix(c, vec3(1.0), smoothstep(0.3, 0.55, light) * 0.35);
		a = 0.17 + smoothstep(0.3, 0.55, light) * 0.12;
	} else if (mode == 1) {
		float around = atan(opos.x, opos.z) * 7.0;
		float thread = vnoise(vec2(around * 2.0 + 7.0, opos.y * 2.2 + TIME * 3.4)) * 0.6 + vnoise(vec2(around * 5.0, opos.y * 5.0 + TIME * 5.2)) * 0.4;
		float drop = smoothstep(0.38, 0.62, thread);
		c = mix(c, vec3(1.0), drop * 0.75);
		a = drop * 0.75;
	} else {
		float r = length(opos.xz);
		float wave = 0.0;
		for (int i = 0; i < 7; i++) {
			float turn = float(i) * 0.8976 + 0.4;
			float d = length(opos.xz - vec2(sin(turn), cos(turn)) * reach);
			wave += sin(d * 46.0 - TIME * 7.0 + float(i) * 2.1) * exp(-d * 7.0);
		}
		wave += (vnoise(opos.xz * 9.0 + TIME * 0.5) - 0.5) * 0.5;
		c = mix(c, vec3(1.0), smoothstep(0.35, 0.95, wave) * 0.7);
		c = mix(c, c * 0.72, smoothstep(-0.2, -0.7, wave));
		a = 0.82;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(wave * 0.12, 0.0, wave * 0.09, 0.0)).xyz);
	}
	ALBEDO = c;
	EMISSION = c * glow;
	ALPHA = a;
}

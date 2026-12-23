shader_type spatial;
render_mode specular_disabled;
#include "pattern.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(0.5);
uniform int kind = 0;
uniform vec3 shade_tint : source_color = vec3(0.62, 0.55, 0.85);
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	ALBEDO = surface_pattern(kind, wpos, wnorm, color_a, color_b);
	ROUGHNESS = 1.0;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
		// Halftone dots bridge light and shadow, like cheap print.
		vec2 p = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * FRAGCOORD.xy / 7.0;
		float d = length(fract(p) - 0.5);
		float lit = step(0.42, l);
		float mid = step(0.1, l) * step(d, mix(0.12, 0.62, smoothstep(0.1, 0.42, l)));
		DIFFUSE_LIGHT += mix(shade_tint * 0.62, vec3(1.0), max(lit, mid)) * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += step(0.35, clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION) * LIGHT_COLOR / PI * 0.25;
	}
}

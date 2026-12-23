shader_type spatial;
#include "pattern.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(0.5);
uniform int kind = 0;
uniform float roughness = 0.85;
uniform float metallic = 0.0;
uniform float clay = 0.0; // dents and fingerprints
varying vec3 opos;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	opos = VERTEX + NODE_POSITION_WORLD * 0.37;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	ALBEDO = surface_pattern(kind, wpos, wnorm, color_a, color_b);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.35;
	if (clay > 0.0) {
		vec3 q = opos * 11.0;
		vec3 f = opos * 60.0;
		vec3 bump = vec3(vnoise(q.yz + 3.0), vnoise(q.zx + 7.0), vnoise(q.xy)) - 0.5;
		bump += (vec3(vnoise(f.yz), vnoise(f.zx), vnoise(f.xy)) - 0.5) * 0.35;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz * clay);
	}
}

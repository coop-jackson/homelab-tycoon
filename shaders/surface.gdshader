shader_type spatial;
#include "pattern.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(0.5);
uniform int kind = 0;
uniform float roughness = 0.85;
uniform float metallic = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	ALBEDO = surface_pattern(kind, wpos, wnorm, color_a, color_b);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.35;
}

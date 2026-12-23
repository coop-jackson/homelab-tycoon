shader_type spatial;
// The walls and the floor of the room: the look it came with, or one from the shop.
#include "wallpaper.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(0.5);
uniform vec3 color_c : source_color = vec3(0.5);
uniform vec3 color_d : source_color = vec3(0.5);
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
	float glow;
	vec4 look = room_look(kind, wpos, wnorm, color_a, color_b, color_c, color_d, TIME, glow);
	ALBEDO = look.rgb;
	ROUGHNESS = mix(max(roughness, 0.85), roughness, look.a);
	METALLIC = metallic * look.a;
	SPECULAR = 0.35;
	EMISSION = look.rgb * glow * 1.6;
	if (clay > 0.0) NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(dents(opos), 0.0)).xyz * clay);
}

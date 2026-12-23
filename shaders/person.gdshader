shader_type spatial;
// People and their clothes: every color is painted on the mesh, so a whole arm is one draw call.
// A lower alpha means shinier, for eyes and glasses.
#include "pattern.gdshaderinc"
uniform float roughness = 0.85;
uniform float clay = 0.0; // dents and fingerprints
varying vec3 opos;
void vertex() {
	opos = VERTEX;
}
void fragment() {
	ALBEDO = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	ROUGHNESS = mix(0.12, roughness, COLOR.a);
	SPECULAR = 0.3;
	EMISSION = ALBEDO * 0.06; // Faces stay readable in dark corners.
	if (clay > 0.0) {
		vec3 q = opos * 13.0;
		vec3 f = opos * 60.0;
		vec3 bump = vec3(vnoise(q.yz + 3.0), vnoise(q.zx + 7.0), vnoise(q.xy)) - 0.5;
		bump += (vec3(vnoise(f.yz), vnoise(f.zx), vnoise(f.xy)) - 0.5) * 0.35;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz * clay * 0.7);
	}
}

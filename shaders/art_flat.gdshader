shader_type canvas_item;
// The same paintings on a flat panel, for the shop.
#include "res://shaders/art.gdshaderinc"
uniform float aspect = 1.0;
uniform float mat = 0.0;       // width of the white border under the frame, as a part of the height
void fragment() {
	vec2 q = (vec2(UV.x * aspect, 1.0 - UV.y) - mat) / (1.0 - 2.0 * mat);
	float a = (aspect - 2.0 * mat) / (1.0 - 2.0 * mat);
	vec2 away = max(-q, q - vec2(a, 1.0));
	COLOR = vec4(mix(picture(clamp(q, vec2(0.0), vec2(a, 1.0)), a), vec3(0.93, 0.915, 0.88), step(0.00001, mat) * step(0.0, max(away.x, away.y))), 1.0);
}

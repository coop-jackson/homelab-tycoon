shader_type canvas_item;
// The same walls and floors on a flat card, for the shop.
#include "wallpaper.gdshaderinc"
uniform vec3 color_a : source_color = vec3(1.0);
uniform vec3 color_b : source_color = vec3(0.5);
uniform vec3 color_c : source_color = vec3(0.5);
uniform vec3 color_d : source_color = vec3(0.5);
uniform int kind = 0;
uniform bool is_floor = false;
uniform vec3 view = vec3(0.0, 0.0, 1.6);     // the lower left corner of what is shown and how wide it is, in meters
uniform vec2 card = vec2(160.0, 112.0);      // in pixels
uniform float corner = 8.0;
void fragment() {
	vec2 at = view.xy + vec2(UV.x, (1.0 - UV.y) * card.y / card.x) * view.z;
	float glow;
	vec4 look = room_look(kind, is_floor ? vec3(at.x, 0.0, at.y) : vec3(at, 0.0), is_floor ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0), color_a, color_b, color_c, color_d, TIME, glow);
	COLOR = vec4(look.rgb * (1.0 + 0.5 * glow), smoothstep(0.7, -0.7, plate((UV - 0.5) * card, card * 0.5, corner)));
}

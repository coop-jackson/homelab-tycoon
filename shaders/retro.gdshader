shader_type canvas_item;
// Fewer colors with an ordered dither, on top of a low-resolution 3D view.
uniform float levels = 9.0;
uniform float strength = 0.75;
const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
void fragment() {
	ivec2 p = ivec2(UV / TEXTURE_PIXEL_SIZE);
	float t = (float(bayer[(p.y % 4) * 4 + p.x % 4]) + 0.5) / 16.0 - 0.5;
	vec3 c = texture(TEXTURE, UV).rgb;
	c = floor(c * levels + 0.5 + t * strength) / levels;
	COLOR = vec4(c, 1.0);
}

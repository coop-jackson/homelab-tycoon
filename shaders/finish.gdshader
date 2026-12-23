shader_type canvas_item;
// Last touch on the 3D picture: darker corners and a gentle color balance.
uniform float vignette = 0.3;
uniform vec3 lift : source_color = vec3(0.0);
uniform vec3 gain : source_color = vec3(1.0);
uniform float saturation = 1.0;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	c = c * gain + lift * (1.0 - c);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	vec2 q = UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.85, length(q * vec2(1.15, 1.0)) * 1.25);
	COLOR = vec4(c, 1.0);
}

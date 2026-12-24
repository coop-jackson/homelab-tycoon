shader_type spatial;
render_mode skip_vertex_transform;
// Everything in the city and along the road. Each shape brings its color and four numbers:
// what to draw on it, a random number, the size of the detail, and how round its edges are.
uniform float night = 0.0;      // set by daylight.gd
uniform float gloom = 0.0;      // rain and snow make people switch the lights on by day
uniform float snow = 0.0;
uniform float wet = 0.0;
uniform float clay = 0.0;
uniform float unit = 1.0;       // how much larger everything stands here than on the map
uniform float asleep = 0.0;     // 1 turns it into a pale paper model, for places you cannot have yet
uniform float glee = 0.0;       // a soft light on everything, for the place under the mouse
uniform vec3 lamp : source_color = vec3(1.0, 0.7, 0.4);
uniform vec3 glass : source_color = vec3(0.4, 0.55, 0.62);
varying vec3 spot;              // where on the shape, in units, measured from its middle
varying vec3 way;               // which way the surface looks, before turning
varying flat vec3 box;          // size of the shape
varying float up;
varying flat vec4 info;
varying flat vec3 paint;
varying vec3 wpos;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float soft(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	box = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)) / unit;
	info = INSTANCE_CUSTOM;
	paint = pow(COLOR.rgb, vec3(2.2));
	vec3 at = VERTEX * box;
	vec3 n = normalize(NORMAL / box);
	if (info.w > 0.0) {
		// Edges keep the same roundness however much the box is stretched.
		float r = min(info.w, 0.45 * min(box.x, min(box.y, box.z)));
		n = NORMAL;
		at = sign(VERTEX) * (box * 0.5 - r) + n * r;
	}
	spot = at;
	way = n;
	vec4 world = MODEL_MATRIX * vec4(at / box, 1.0);
	vec3 wn = normalize(mat3(MODEL_MATRIX) * (n / box));
	up = wn.y;
	wpos = world.xyz / unit;
	VERTEX = (VIEW_MATRIX * world).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
}

// A window: x is 1 on the pane, y is 1 on the frame, z is a random number for this window.
vec3 window(vec2 p, float wide, float high, vec2 cell, vec2 share, float frame) {
	float columns = max(1.0, floor(wide / cell.x + 0.01));
	vec2 pitch = vec2(wide / columns, cell.y);
	vec2 q = vec2(p.x + wide * 0.5, p.y) / pitch;
	vec2 id = floor(q);
	vec2 d = abs(fract(q) - 0.5) * pitch - share * pitch * 0.5;
	float inside = max(d.x, d.y);
	float ok = step(id.y * pitch.y + pitch.y, high) * step(0.0, p.y);
	float aa = fwidth(inside) + 0.0001;
	return vec3((1.0 - smoothstep(-aa, aa, inside)) * ok, (1.0 - smoothstep(-aa, aa, inside - frame)) * ok, h21(id + floor(info.y * 97.0) + floor(way.xz * 3.0 + 0.5)));
}

void fragment() {
	int kind = int(info.x + 0.5);
	float size = max(info.z, 0.01);
	vec3 col = paint;
	vec3 glow = vec3(0.0);
	float rough = 0.85;
	bool side = abs(way.y) < 0.4;
	bool on_x = abs(way.x) > 0.5;
	vec2 p = vec2(on_x ? spot.z : spot.x, spot.y + box.y * 0.5);
	float wide = on_x ? box.z : box.x;
	float lights = max(night, gloom);
	if (side && (kind == 1 || kind == 2 || kind == 3 || kind == 12)) {
		vec3 w = vec3(0.0);
		vec2 q = p;
		float shop = 0.0;
		if (kind == 12 && p.y < 0.34) {
			w = window(p - vec2(0.0, 0.03), wide - 0.06, 0.4, vec2(0.34, 0.3), vec2(0.82, 0.78), 0.015);
			shop = 1.0;
		} else {
			q.y -= kind == 2 ? 0.02 : (kind == 12 ? 0.36 : size * 0.35);
			if (kind == 2) w = window(q, wide - 0.05, box.y - 0.04, vec2(size * 0.8, size), vec2(0.9, 0.74), 0.0);
			else if (kind == 3) w = window(q, wide - 0.1, box.y - 0.1, vec2(size, size * 1.05), vec2(0.58, 0.56), 0.0);
			else w = window(q, wide - 0.08, box.y - (kind == 12 ? 0.42 : 0.1), vec2(size, size * 1.3), vec2(0.5, 0.52), 0.022);
		}
		if (kind == 1 || kind == 12) col = mix(col, vec3(0.93, 0.9, 0.84), w.y * 0.9);
		// By day a pane shows some sky. In the evening somebody is home.
		float sheen = 0.75 + 0.4 * fract(w.z * 7.3) + 0.35 * smoothstep(0.0, box.y, p.y);
		vec3 pane = glass * sheen * mix(1.0, 0.24, lights);
		float home = step(1.0 - (0.62 - 0.12 * float(kind == 2)) * smoothstep(w.z * 0.55, w.z * 0.55 + 0.25, lights) - shop * 0.3 * lights, fract(w.z * 13.7));
		vec3 warm = mix(lamp, vec3(1.0, 0.76, 0.42), 0.35 + 0.65 * fract(w.z * 5.1)) * (0.62 + 0.5 * fract(w.z * 3.3));
		col = mix(col, pane, w.x);
		glow += warm * w.x * home * lights * 0.9;
		col = mix(col, warm * 0.3, w.x * home * lights);
		rough = mix(rough, 0.25, w.x);
	} else if (kind == 4) {
		float along = side ? p.x : spot.x;
		float ribs = 0.86 + 0.16 * smoothstep(0.25, 0.75, abs(fract(along / size) - 0.5) * 2.0);
		// Too small to see from here they would only flicker.
		col *= mix(ribs, 0.94, smoothstep(0.25, 0.6, fwidth(along / size)));
	} else if (kind == 5) {
		glow = paint * size * mix(0.12, 1.0, lights);
	} else if (kind == 6) {
		col *= 0.8 + 0.3 * soft(wpos.xz * 9.0 + wpos.y * 7.0) + 0.16 * up;
	} else if (kind == 7) {
		col *= 0.94 + 0.1 * soft(wpos.xz * 3.0);
		rough = mix(0.95, 0.3, wet * 0.8);
		col *= 1.0 - 0.3 * wet;
	} else if (kind == 8 && up > 0.5) {
		float row = smoothstep(0.2, 0.8, abs(fract(spot.x / size) - 0.5) * 2.0);
		col = mix(col * 0.78, col * 1.08, row) * (0.92 + 0.14 * soft(wpos.xz * 2.5));
	} else if (kind == 9 && up > 0.5) {
		col *= 0.88 + 0.12 * soft(wpos.xz * 1.1) + 0.12 * soft(wpos.xz * 4.3 + 7.0);
	} else if (kind == 10 && side) {
		// Data center: a dark band with rows of small lights.
		vec3 w = window(p - vec2(0.0, 0.08), wide - 0.12, box.y - 0.1, vec2(size, box.y - 0.2), vec2(0.34, 0.8), 0.0);
		vec2 dots = fract(p * 14.0) - 0.5;
		float led = step(length(dots), 0.3) * step(0.45, h21(floor(p * 14.0) + floor(TIME * 1.5 + h21(floor(p * 14.0)) * 9.0)));
		col = mix(col, vec3(0.05, 0.09, 0.12), w.x);
		glow += mix(vec3(0.25, 0.75, 1.0), vec3(0.35, 1.0, 0.6), step(0.6, w.z)) * w.x * (led * (0.7 + 1.3 * lights) + 0.12 * lights);
	} else if (kind == 11 && up > 0.3) {
		vec2 q = abs(fract(spot.xz / vec2(size, size * 1.6)) - 0.5);
		col = mix(vec3(0.05, 0.1, 0.2), vec3(0.5, 0.58, 0.66), step(0.45, max(q.x, q.y)));
		rough = 0.25;
	}
	if (clay > 0.0) col *= 0.93 + 0.14 * soft(wpos.xz * 5.0 + wpos.y * 6.0);
	float cover = snow * smoothstep(0.35, 0.75, up + 0.2 * soft(wpos.xz * 6.0) - 0.1) * (kind == 7 ? 0.22 : (kind == 5 ? 0.0 : 0.92));
	if (kind == 8 || kind == 9) cover *= 0.42 + 0.5 * smoothstep(0.3, 0.62, soft(wpos.xz * 0.9 + 3.0) * 0.6 + soft(wpos.xz * 3.1) * 0.4);
	col = mix(col, vec3(0.92, 0.95, 1.0), cover);
	// Whatever stands on the ground is a little darker at its feet.
	col *= 0.8 + 0.2 * smoothstep(0.0, 0.35, wpos.y + 0.12 + 0.3 * step(0.6, up));
	float grey = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col, vec3(0.62, 0.62, 0.6) * (0.45 + grey * 0.9), asleep * 0.86);
	glow *= 1.0 - asleep * 0.9;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	EMISSION = glow + col * glee * 0.3;
}

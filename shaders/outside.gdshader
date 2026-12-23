shader_type spatial;
render_mode cull_back, fog_disabled;     // The fog in the room only makes the sunbeam visible, and it is dark.
// Everything outside the room: houses, streets, trees, cars and people. All colors sit on the points, so
// a whole neighborhood is a few draw calls. UV.x is the thing a point belongs to (it can sink away when it
// would stand between the camera and the room), UV.y is what it is made of, UV2 are two free numbers.
#include "pattern.gdshaderinc"
const int GLASS = 1;
const int LAMP = 2;
const int LEAF = 3;
const int PAINT = 4;
const int LAWN = 5;
const int PAVE = 6;
const int TAIL = 7;
const int ROOF = 8;
const int SOIL = 9;
const int FACADE = 10;
const int SOLAR = 11;
const int WATER = 12;
const int CAR_GLASS = 13;
const int WING = 14;
const int WAG = 15;
const int ROAD = 16;
const int FIELD = 17;
const int SKIN = 18;
const int PLANKS = 19;

uniform vec4 things[240];                      // xyz: the foot, w: how much of it is shown
uniform vec4 room = vec4(0.0, 0.0, 5.0, 4.0);  // x and z of two corners
uniform vec2 reach = vec2(14.0, 34.0);         // where the world starts to fade and where it is gone
uniform vec3 depth = vec3(-1000.0, -1001.0, 0.0); // height where haze starts, where it is thickest, how thick
uniform vec3 haze : source_color = vec3(0.3);
uniform vec3 warm : source_color = vec3(1.0, 0.7, 0.4);
uniform vec3 pane : source_color = vec3(1.0, 0.76, 0.45);
uniform float air = 0.1;       // haze on things that are near
uniform float calm = 0.84;     // saturation
uniform float dim = 0.84;
uniform float night = 0.0;
uniform float lamps = 0.0;     // street lamps, 0 to 1
uniform float awake = 0.0;     // share of the windows with light
uniform float rain = 0.0;
uniform float snow = 0.0;
uniform float litter = 0.0;
uniform vec3 litter_a : source_color = vec3(1.0);
uniform vec3 litter_b : source_color = vec3(1.0);
uniform float clay = 0.0;
uniform float ground = -0.3;   // height of the lawn
uniform float pit = 0.0;       // for the basement: streets (1) and everything that moves (2) end where the ground is cut away
uniform float blocks[9];       // which parts of that ground are up

varying flat int kind;
varying vec3 wpos;
varying vec3 wnorm;
varying vec2 data;
varying vec3 paint;
varying float brake;

vec2 swing(vec2 p, vec2 at, float a) {
	vec2 q = p - at;
	return at + vec2(q.x * cos(a) - q.y * sin(a), q.x * sin(a) + q.y * cos(a));
}

void vertex() {
	kind = int(UV.y + 0.5);
	int id = int(UV.x + 0.5);
	data = UV2;
	paint = INSTANCE_CUSTOM.rgb;
	brake = INSTANCE_CUSTOM.a;
	if (kind == SKIN) {
		// Walking: first the lower half of a leg or arm turns around the knee, then all of it around the hip.
		float a1 = CUSTOM1.z * max(0.0, sin(INSTANCE_CUSTOM.x + CUSTOM1.w)) * INSTANCE_CUSTOM.y;
		float a0 = CUSTOM0.z * sin(INSTANCE_CUSTOM.x + CUSTOM0.w) * INSTANCE_CUSTOM.y;
		if (UV2.x > 0.5 && INSTANCE_CUSTOM.z > 0.5) {
			a0 = -0.75;
			a1 = CUSTOM1.z != 0.0 ? -1.5 : 0.0;
		}
		if (CUSTOM1.z != 0.0) {
			VERTEX.yz = swing(VERTEX.yz, CUSTOM1.xy, a1);
			NORMAL.yz = swing(NORMAL.yz, vec2(0.0), a1);
		}
		if (CUSTOM0.z != 0.0) {
			VERTEX.yz = swing(VERTEX.yz, CUSTOM0.xy, a0);
			NORMAL.yz = swing(NORMAL.yz, vec2(0.0), a0);
		}
		VERTEX.y += abs(cos(INSTANCE_CUSTOM.x)) * 0.02 * INSTANCE_CUSTOM.y;
	} else if (kind == WING) {
		VERTEX.y += abs(VERTEX.x) * sin(INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y;
	} else if (kind == WAG) {
		VERTEX.x += sin(TIME * 1.3 + UV2.x * 6.0) * UV2.y;
	}
	if (id > 0) {
		vec4 t = things[id];
		float wide = mix(0.75, 1.0, t.w);
		VERTEX = t.w < 0.004 ? t.xyz : t.xyz + (VERTEX - t.xyz) * vec3(wide, t.w, wide);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (kind == LEAF) {
		float high = max(0.0, wpos.y - ground - 0.5);
		float gust = sin(TIME * 1.1 + wpos.x * 0.5 + wpos.z * 0.35) + 0.5 * sin(TIME * 2.3 + wpos.z * 1.3);
		vec3 push = vec3(gust, 0.0, gust * 0.6) * 0.012 * min(high, 3.0);
		VERTEX += push;
		wpos += push;
	}
	wnorm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 linear(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }

void fragment() {
	if (pit > 1.5 || (pit > 0.5 && (kind == ROAD || kind == PAVE))) {
		int part = (wpos.x < room.x ? 0 : (wpos.x > room.z ? 2 : 1)) + 3 * (wpos.z < room.y ? 0 : (wpos.z > room.w ? 2 : 1));
		if (blocks[part] < 0.5) discard;
	}
	vec3 wn = normalize(wnorm);
	vec3 col = linear(COLOR.rgb);
	vec3 glow = vec3(0.0);
	float rough = 0.92;
	float spec = 0.25;
	float up = smoothstep(0.55, 0.85, wn.y);
	bool floor_like = kind == LAWN || kind == PAVE || kind == ROAD || kind == FIELD;
	float void_away = 0.0;
	float cover = snow * up;       // how much snow lies here
	vec2 side = abs(wn.x) > abs(wn.z) ? vec2(wpos.z, wpos.y) : vec2(wpos.x, wpos.y);
	if (kind == GLASS) {
		float on = smoothstep(0.0, 0.03, awake - data.x);
		col = mix(col, linear(vec3(0.62, 0.74, 0.8)), 0.35 + 0.3 * smoothstep(0.35, 0.65, vnoise(wpos.xz * 0.9 + wpos.y * 1.7)));
		col = mix(col * mix(1.0, 0.45, night), pane * 0.3, on);
		glow = pane * on * (0.45 + 0.4 * data.y);
		rough = 0.25;
		spec = 0.5;
	} else if (kind == LAMP) {
		glow = col * lamps * (2.2 + data.x);
	} else if (kind == TAIL) {
		glow = col * (lamps * 0.8 + brake * 1.4);
	} else if (kind == PAINT) {
		col = linear(paint);
		rough = 0.45;
		spec = 0.45;
	} else if (kind == CAR_GLASS) {
		rough = 0.2;
		spec = 0.6;
	} else if (kind == LEAF) {
		float tuft = vnoise(wpos.xz * 5.0 + wpos.y * 3.0);
		col *= 0.86 + 0.26 * tuft;
		col *= mix(0.78, 1.08, smoothstep(-0.7, 0.8, wn.y));
		cover *= 0.85;
	} else if (kind == ROOF) {
		float row = floor(wpos.y * 5.5);
		float along = side.x * 3.2 + 0.5 * mod(row, 2.0);
		col *= 0.88 + 0.2 * hash21(vec2(floor(along), row));
		col *= mix(0.8, 1.0, smoothstep(0.0, 0.16, fract(wpos.y * 5.5)));
		cover = snow * smoothstep(0.35, 0.6, wn.y) * smoothstep(0.06, 0.5, vnoise(wpos.xz * 1.1) + snow * 0.5);
	} else if (kind == SOIL) {
		// Layers of earth: humus, clay, gravel and rock, with wavy borders and stones.
		if (wn.y < 0.5) {
			float wave = (vnoise(vec2(side.x * 0.55, 3.0)) - 0.5) * 0.5 + (vnoise(vec2(side.x * 2.1, 8.0)) - 0.5) * 0.14;
			float h = (wpos.y - ground) + wave;
			vec3 clayey = col * vec3(1.45, 1.2, 0.98);
			vec3 rock = mix(col, vec3(dot(col, vec3(0.33))), 0.6) * 1.35;
			vec3 layer = col * 0.72;
			layer = mix(layer, clayey, smoothstep(-0.38, -0.44, h));
			layer = mix(layer, col * 1.15, smoothstep(-1.2, -1.26, h));
			layer = mix(layer, rock, smoothstep(-1.95, -2.02, h));
			vec2 g = vec2(side.x * 2.2, wpos.y * 3.1);
			vec2 cell = floor(g);
			vec2 at = fract(g) - 0.3 - 0.4 * vec2(hash21(cell + 1.3), hash21(cell + 7.7));
			float size = 0.12 + 0.2 * hash21(cell + 4.1);
			float stone = smoothstep(size, size - 0.05, length(at * vec2(1.0, 1.35))) * step(0.62, hash21(cell + 2.9)) * step(h, -0.45);
			layer = mix(layer, rock * (1.0 + 0.5 * at.y / size + 0.25 * hash21(cell)), stone);
			col = layer * (0.93 + 0.14 * vnoise(side * 9.0));
		} else {
			col = mix(col, vec3(dot(col, vec3(0.33))), 0.4) * (0.85 + 0.3 * vnoise(wpos.xz * 1.6));
			cover = 0.0;
			// Out here is nothing but rock, so it soon fades away.
			vec2 q = max(abs(wpos.xz - (room.xy + room.zw) * 0.5) - (room.zw - room.xy) * 0.5, vec2(0.0));
			void_away = 0.88 * smoothstep(0.5, 13.0, length(q));
			col *= 1.0 - 0.45 * exp(-length(q) * 1.7);
		}
	} else if (kind == FACADE) {
		if (abs(wn.y) < 0.5) {
			// data.y is the height of a floor. Far towers are plain boxes with painted windows.
			vec2 g = vec2(side.x / (data.y * 0.8), wpos.y / data.y);
			vec2 cell = floor(g);
			vec2 e = abs(fract(g) - 0.5);
			float glass = step(e.x, 0.33) * step(e.y, 0.3);
			float on = step(hash21(cell + floor(data.x * 97.0 + 0.5) + (abs(wn.x) > abs(wn.z) ? 11.0 : 0.0)), awake * 0.55);
			vec3 dark = mix(col * 0.55, linear(vec3(0.5, 0.64, 0.72)), 0.35) * mix(1.0, 0.5, night);
			col = mix(col, mix(dark, pane * 0.3, on), glass);
			glow = pane * on * glass * (0.35 + 0.35 * hash21(cell + 3.0));
		}
	} else if (kind == SOLAR) {
		vec2 g = abs(fract(data * vec2(1.0, 1.0)) - 0.5);
		col = mix(col * 2.2, col, step(max(g.x, g.y), 0.455));
		rough = 0.25;
		spec = 0.55;
	} else if (kind == PLANKS) {
		col = surface_pattern(1, wpos, vec3(0.0, 1.0, 0.0), col, col * 0.8);
	} else if (kind == WATER) {
		float w = vnoise(wpos.xz * 2.2 + TIME * 0.25) + vnoise(wpos.xz * 3.7 - TIME * 0.3);
		col = mix(col, haze * 1.25, 0.3 + 0.12 * w);
		rough = 0.15;
		spec = 0.5;
		cover = 0.0;
	}
	if (floor_like) {
		float patchy = vnoise(wpos.xz * 0.45) * 0.6 + vnoise(wpos.xz * 1.7 + 5.0) * 0.4;
		if (kind == LAWN) col *= 0.84 + 0.26 * patchy + 0.07 * vnoise(wpos.xz * 14.0);
		else if (kind == FIELD) col *= mix(0.72, 1.08, smoothstep(0.2, 0.8, 0.5 + 0.5 * sin((data.x > 0.5 ? wpos.x : wpos.z) * 9.0))) * (0.9 + 0.2 * patchy);
		else col *= 0.92 + 0.14 * patchy;
		if (kind == PAVE && data.x > 0.0) {
			vec2 e = abs(fract(wpos.xz / data.x) - 0.5);
			col *= mix(0.86, 1.0, step(max(e.x, e.y), 0.47));
		}
		if (kind == ROAD && abs(data.x) < 50.0) {
			// data.x: meters from the middle, data.y: meters along the road.
			float dash = step(abs(data.x), 0.035) * step(fract(data.y / 1.5), 0.5);
			col = mix(col, vec3(0.62), dash * 0.65);
		}
		vec2 middle = (room.xy + room.zw) * 0.5;
		vec2 q = abs(wpos.xz - middle) - (room.zw - room.xy) * 0.5;
		float edge = length(max(q, 0.0));
		if (wpos.y < 0.5) {
			// The room stands firmly on the ground and gives away some light at night.
			col *= 1.0 - 0.4 * exp(-edge * 1.7);
			glow += mix(col, vec3(dot(col, vec3(0.33))), 0.35) * warm * lamps * 0.75 * exp(-edge * 1.25);
		}
		if (rain > 0.0 && up > 0.5) {
			float hard = kind == LAWN || kind == FIELD ? 0.0 : 1.0;
			float puddle = hard * smoothstep(0.5, 0.62, vnoise(wpos.xz * 0.7 + 3.0));
			col *= mix(0.86, 0.62, hard);
			rough = mix(0.8, 0.12, puddle);
			spec = mix(0.3, 0.6, hard);
			float rings = 0.0;
			for (int i = 0; i < 2; i++) {
				vec2 q2 = wpos.xz * 1.9 + float(i) * 13.7;
				vec2 cell = floor(q2);
				float seed = hash21(cell + float(i));
				float t = fract(TIME * (0.6 + seed * 0.5) + seed * 9.0);
				vec2 at = fract(q2) - 0.3 - 0.4 * vec2(hash21(cell + 3.1), hash21(cell + 8.4));
				rings += smoothstep(0.03, 0.0, abs(length(at) - t * 0.28)) * (1.0 - t) * step(0.45, seed);
			}
			col += rings * 0.07 * rain * mix(0.35, 1.0, hard);
		}
		if (litter > 0.0 && up > 0.5) {
			for (int i = 0; i < 2; i++) {
				vec2 q3 = wpos.xz * (1.6 + float(i) * 0.6) + float(i) * 23.1;
				vec2 cell = floor(q3);
				float a = hash21(cell + float(i) * 3.0) * 40.0;
				vec2 p3 = fract(q3) - 0.3 - 0.4 * vec2(hash21(cell + 1.7), hash21(cell + 6.2));
				p3 = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p3;
				float leaf = step(abs(p3.y), 0.075 * (1.0 - pow(abs(p3.x) / 0.15, 2.0))) * step(abs(p3.x), 0.15) * step(1.0 - 0.55 * litter, hash21(cell + 9.4));
				col = mix(col, mix(litter_a, litter_b, hash21(cell + 2.2)) * 0.62, leaf * 0.85);
			}
		}
		// Snow is cleared from the road, and in a mild winter it only lies here and there.
		float deep = clamp(snow * 2.0 - 1.0, 0.0, 1.0);
		cover = up * min(snow * 1.6, 1.0) * smoothstep(mix(0.5, -0.1, deep), mix(0.62, 0.15, deep), vnoise(wpos.xz * 0.5 + 9.0) * 0.6 + vnoise(wpos.xz * 2.1) * 0.25);
		if (kind == ROAD) cover *= 0.3 * deep;
		else if (kind == PAVE) cover *= 0.6 * deep;
	}
	col = mix(col, vec3(0.6, 0.69, 0.84), cover * 0.9);
	col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, calm) * dim;
	float away = distance(wpos.xz, (room.xy + room.zw) * 0.5);
	float gone = max(smoothstep(reach.x, reach.y, away), smoothstep(depth.x, depth.y, wpos.y) * depth.z);
	gone = air + (1.0 - air) * max(gone, void_away);
	ALBEDO = col * (1.0 - gone);
	EMISSION = haze * gone + glow * (1.0 - 0.8 * gone);
	ROUGHNESS = mix(rough, 1.0, gone);
	SPECULAR = spec * (1.0 - gone);
	if (clay > 0.0 && kind != GLASS && kind != ROAD) {
		// Turned a little, so that flat walls do not get stripes.
		vec3 q = mat3(vec3(0.76, -0.49, 0.42), vec3(0.53, 0.85, 0.03), vec3(-0.37, 0.2, 0.91)) * wpos * 7.0;
		vec3 bump = vec3(vnoise(q.yz + 3.0), vnoise(q.zx + 7.0), vnoise(q.xy)) - 0.5;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz * clay * 0.8);
	}
}

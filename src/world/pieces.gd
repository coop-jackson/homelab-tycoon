extends RefCounted
## Furniture just for looks: a few fixed designs, rugs, and pieces that exist only once. A single piece comes from a
## number (see makers.gd): the number picks legs, shapes and colors here, so it looks the same every time.
## Fronts face +z. Called from decor_models.gd.

const Dress := preload("res://src/world/dress.gd")
const Kit := preload("res://src/world/kit.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const Shapes := preload("res://src/world/decor_models.gd")
const Makers := preload("res://src/core/makers.gd")
const Content := preload("res://src/core/content.gd")
const Album := preload("res://src/core/album.gd")
const ART := preload("res://shaders/art.gdshader")
const GOLD := Color("#e6b04a", 0.4)
const DIAL := Vector3(0, 1.36, 0.165)      ## the middle of the clock face
const GLOBE := Vector3(0, 0.62, 0)

static func build(k: Kit, type: String, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	var info: Dictionary = Content.item(type) if not type in ["clock_hour", "clock_minute", "pendulum", "globe_ball"] else {}
	if info.has("rug") or info.get("flat", false):
		_rug(k, type, info, more)
		return
	if info.has("kind"):
		var r := RandomNumberGenerator.new()
		r.seed = info.seed * 7919 + 13
		var pal: Array = Makers.data().palettes[r.randi() % Makers.data().palettes.size()].map(func(c): return Color(c))
		# A masterpiece has gold in it.
		if info.rank == 2: pal[2] = GOLD
		match info.kind:
			"chair": _chair(k, n, s, r, pal)
			"stool": _stool(s, r, pal)
			"table": _table(k, s, r, pal)
			"lamp": _lamp(k, s, r, pal, on, more)
			"vase": _vase(s, r, pal)
			"sculpture": _sculpture(s, r, pal)
			"planter": _planter(s, r, pal)
		return
	match type:
		"spool_table": _spool(k, n, s)
		"cactus": _cactus(k, s)
		"keycap_stool": _keycap(k, n, s)
		"mushroom_lamp": _mushroom(k, s, on, more)
		"floppy_table": _floppy(k, n, s)
		"moon_lamp": _moon(k, s, on, more)
		"marble_cat": _marble_cat(k, n, s)
		"donut_tower": _donuts(k, n, s)
		"egg_chair": _egg(k, s)
		"bonsai": _bonsai(k, n, s)
		"big_globe": _globe_stand(k, s)
		"globe_ball": _globe_ball(s)
		"tall_clock": _clock(k, n, s, on)
		"clock_hour": s.limb(Vector3.ZERO, Vector3(0, 0.055, 0), 0.007, 0.004, k.color("darker"))
		"clock_minute": s.limb(Vector3.ZERO, Vector3(0, 0.088, 0), 0.005, 0.003, k.color("darker"))
		"pendulum":
			s.limb(Vector3.ZERO, Vector3(0, -0.4, 0), 0.006, 0.006, GOLD)
			s.ball(Vector3(0, -0.43, 0), Vector3(0.05, 0.05, 0.014), GOLD)
		"cloud_sofa": _cloud(s)
		"piano": _piano(k, n, s)
		"golden_server": _golden_server(k, n, s)

## The material of a painting or a rug.
static func canvas(k: Kit, info: Dictionary, aspect: float, extra := {}) -> Material:
	if info.has("photo"): return _print(k, info.photo)
	var key := "art|%d|%.1f|%d|%.3f|%s" % [info.style, info.seed, info.pal, aspect, extra]
	if not k._materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = ART
		for p in [["style", int(info.style)], ["seed", float(info.seed)], ["aspect", aspect], ["pal", colors(int(info.pal))]]: m.set_shader_parameter(p[0], p[1])
		for p in extra: m.set_shader_parameter(p, extra[p])
		k._materials[key] = m
	return k._materials[key]

## A picture from the album. Gray when somebody deleted the file.
static func _print(k: Kit, file: String) -> Material:
	var key := "photo|%s|%s" % [Album.open_world, file]
	if not k._materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = Album.load_picture(Album.open_world, file)
		if m.albedo_texture == null: m.albedo_color = Color("#8a8f98")
		m.roughness = 0.6
		k._materials[key] = m
	return k._materials[key]

static func colors(pal: int) -> PackedColorArray:
	return PackedColorArray(Makers.data().palettes[pal].map(func(c): return Color(c)))


# --- Paintings ------------------------------------------------------------------------------------

## A framed picture. The back is at z = 0, the middle at the origin.
static func painting(k: Kit, type: String) -> Node3D:
	if Content.item(type).has("neon"): return _neon(k, type)
	return k.model("painting|%s|%s" % [type, Album.open_world if type.begins_with("art:photo") else ""], func(n: Node3D):
		var a: Dictionary = Content.item(type)
		var w: float = a.w
		var h: float = a.h
		var rim: float = [0.03, 0.05, 0.075, 0.035, 0.0][a.frame] * (1.25 if w > 1.5 else 1.0)
		var deep: float = [0.03, 0.04, 0.05, 0.03, 0.035][a.frame]
		var wood: Material = [k.surface("dark"), k.surface("wood"), k.surface("yellow", "", 0, 0.35, 0.45), k.surface("trim"), k.surface("trim")][a.frame]
		if a.frame == 4: k.box(n, Vector3(w, h, deep), Vector3(0, -h / 2, deep / 2), wood, 0.004)
		else:
			for side in [-1.0, 1.0]:
				k.box(n, Vector3(w, rim, deep), Vector3(0, side * (h / 2 - rim / 2) - rim / 2, deep / 2), wood, 0.008)
				k.box(n, Vector3(rim, h - rim * 1.9, deep), Vector3(side * (w / 2 - rim / 2), -h / 2 + rim * 0.95, deep / 2), wood, 0.008)
			if a.frame == 2:
				# A second, thinner rim inside the gold.
				for side in [-1.0, 1.0]:
					k.box(n, Vector3(w - rim * 2, 0.014, deep * 0.8), Vector3(0, side * (h / 2 - rim - 0.007) - 0.007, deep * 0.4), k.surface("dark"), 0.003)
					k.box(n, Vector3(0.014, h - rim * 2, deep * 0.8), Vector3(side * (w / 2 - rim - 0.007), -h / 2 + rim, deep * 0.4), k.surface("dark"), 0.003)
		var iw := w - rim * 2.0 + 0.004
		var ih := h - rim * 2.0 + 0.004
		if a.has("photo"):
			# White paper around the print.
			k.quad(n, Vector2(iw, ih), Vector3(0, 0, deep * 0.4), k.surface("#f7f3ea"))
			iw -= 0.1
			ih = iw * Album.SIZE.y / Album.SIZE.x
		k.quad(n, Vector2(iw, ih), Vector3(0, 0, deep + 0.001 if a.frame == 4 else deep * 0.45), canvas(k, a, iw / ih, {"mat": 0.09} if a.frame == 3 else {})))


## Glass tubes on two small holders, and their light on the wall behind.
static func _neon(k: Kit, type: String) -> Node3D:
	var a: Dictionary = Content.item(type)
	var tone: Dictionary = Dress.Colors.all("strip").get(a.neon, Dress.Colors.all("strip").pink)
	var n := k.model("painting|" + type, func(parts: Node3D):
		var lit: Material = Dress.glass(k, tone)
		var words := k.text(parts, a.words, Vector3.ZERO, 0.27, lit)
		# Letters are not all the same width, the sign is.
		var real: AABB = words.mesh.get_aabb()
		var fit := minf(1.0, (a.w - 0.12) / maxf(real.size.x, 0.01))
		words.scale = Vector3(fit, fit, 2.0)
		words.position = Vector3(-real.get_center().x * fit, -real.get_center().y * fit, 0.05)
		for x in [-0.3, 0.3]: k.box(parts, Vector3(0.012, 0.05, 0.05), Vector3(x * real.size.x * fit, -0.025, 0.02), k.surface("dark"), 0.003))
	Dress._put(k, n, Vector2(a.w + 0.9, 1.15), Vector3(0, 0, 0.012), Dress._material(k, tone, 1.0, 0.42))
	return n


# --- Rugs -----------------------------------------------------------------------------------------

static func _rug(k: Kit, type: String, info: Dictionary, more: Array) -> void:
	var a: Dictionary = info.get("rug", {})
	var is_round: bool = a.get("round", false)
	if a.is_empty():
		var r := RandomNumberGenerator.new()
		r.seed = info.seed * 7919 + 13
		is_round = info.size[0] == info.size[1] and r.randf() < 0.5
		a = {"style": [1, 2, 7, 9, 12, 14, 19, 3][r.randi() % 8], "seed": r.randi_range(100, 9999) / 10.0, "pal": r.randi() % Makers.data().palettes.size()}
	var w: float = info.size[0] - 0.16
	var d: float = info.size[1] - 0.16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := []
	if is_round:
		for i in 48: edge.append(Vector2(cos(i * TAU / 48.0) * w / 2, sin(i * TAU / 48.0) * d / 2))
	else:
		var c := 0.07
		for q in 4:
			var mid := Vector2((w / 2 - c) * [1, -1, -1, 1][q], (d / 2 - c) * [1, 1, -1, -1][q])
			for i in 5: edge.append(mid + Vector2.from_angle(q * PI / 2 + i * PI / 8) * c)
	for i in edge.size():
		for p in [Vector2.ZERO, edge[i], edge[(i + 1) % edge.size()]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x / w + 0.5, p.y / d + 0.5))
			st.add_vertex(Vector3(p.x, 0.022, p.y))
		for p in [[edge[i], 0.022], [edge[i], 0.0], [edge[(i + 1) % edge.size()], 0.022], [edge[(i + 1) % edge.size()], 0.022], [edge[i], 0.0], [edge[(i + 1) % edge.size()], 0.0]]:
			st.set_normal(Vector3(edge[i].x, 0, edge[i].y).normalized())
			st.set_uv(Vector2(p[0].x / w + 0.5, p[0].y / d + 0.5) * 0.98)
			st.add_vertex(Vector3(p[0].x, p[1], p[0].y))
	more.append([st.commit(), canvas(k, a, w / d, {"rug": true, "rim": not is_round})])


# --- Pieces that exist only once ------------------------------------------------------------------

## A soft line through a few points.
static func _bend(points: Array, steps := 5) -> Array:
	var out := []
	for i in points.size() - 1:
		var a: Vector3 = points[maxi(i - 1, 0)]
		var d: Vector3 = points[mini(i + 2, points.size() - 1)]
		for q in steps: out.append((points[i] as Vector3).cubic_interpolate(points[i + 1], a, d, q / float(steps)))
	out.append(points[-1])
	return out

static func _legs(s: Sculpt, r: RandomNumberGenerator, high: float, wide: float, color: Color) -> void:
	match r.randi() % 4:
		0:
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]: s.limb(Vector3(x * wide * 0.7, high, z * wide * 0.7), Vector3(x * wide, 0.012, z * wide), 0.026, 0.014, color)
		1:
			for x in [-1.0, 1.0]: s.wire([Vector3(x * wide, high, wide * 0.8), Vector3(x * wide, 0.05, wide), Vector3(x * wide, 0.016, wide * 0.8), Vector3(x * wide, 0.016, -wide * 0.8), Vector3(x * wide, 0.05, -wide), Vector3(x * wide, high, -wide * 0.8)], 0.014, color)
		2:
			s.lathe([Vector2(0, 0), Vector2(wide * 0.95, 0), Vector2(wide * 0.95, 0.02), Vector2(0.05, 0.05), Vector2(0.032, high * 0.6), Vector2(0.06, high)], color)
		_:
			for i in 3:
				var way := Vector3(sin(i * TAU / 3), 0, cos(i * TAU / 3))
				s.limb(Vector3(0, high, 0) + way * wide * 0.4, way * wide + Vector3(0, 0.014, 0), 0.026, 0.016, color)
				s.ball(way * wide + Vector3(0, 0.022, 0), Vector3.ONE * 0.022, color)

static func _chair(k: Kit, n: Node3D, s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	var cloth: Color = pal[2 + r.randi() % 4]
	var second: Color = pal[2 + r.randi() % 4]
	_legs(s, r, 0.2, 0.3, pal[1] if r.randf() < 0.5 else k.color("wood2"))
	s.ball(Vector3(0, 0.25, -0.01), Vector3(0.36, 0.085, 0.32), cloth, Vector3.ZERO, 4.5, true)
	match r.randi() % 4:
		0:         # one round shell
			s.ball(Vector3(0, 0.6, -0.27), Vector3(0.37, 0.36, 0.085), cloth, Vector3(-0.18, 0, 0), 2.6, true)
			s.ball(Vector3(0, 0.55, -0.19), Vector3(0.27, 0.22, 0.05), second, Vector3(-0.18, 0, 0), 2.6, true)
		1:         # stacked rolls
			for i in 4: s.ball(Vector3(0, 0.38 + i * 0.13, -0.24 - i * 0.022), Vector3(0.35 - i * 0.012, 0.075, 0.09), cloth if i % 2 == 0 else second, Vector3.ZERO, 3.4, true)
		2:         # upright slats
			for i in 5: s.limb(Vector3(-0.28 + i * 0.14, 0.26, -0.27), Vector3(-0.32 + i * 0.16, 0.86 + 0.05 * sin(i * PI / 4), -0.37), 0.024, 0.02, second if i % 2 else cloth)
			s.limb(Vector3(-0.34, 0.87, -0.372), Vector3(0.34, 0.87, -0.372), 0.034, 0.034, cloth)
			s.ball(Vector3(0, 0.325, 0.0), Vector3(0.31, 0.03, 0.28), second, Vector3.ZERO, 3.5, true)
		_:         # wings
			s.ball(Vector3(0, 0.62, -0.27), Vector3(0.33, 0.38, 0.085), cloth, Vector3(-0.12, 0, 0), 3.6, true)
			for x in [-1.0, 1.0]: s.ball(Vector3(x * 0.33, 0.62, -0.16), Vector3(0.055, 0.27, 0.15), cloth, Vector3(-0.1, x * 0.25, 0), 2.8, true)
	if r.randf() < 0.65:
		for x in [-1.0, 1.0]:
			s.ball(Vector3(x * 0.36, 0.42, 0.0), Vector3(0.055, 0.05, 0.3), second, Vector3.ZERO, 3.2, true)
			s.limb(Vector3(x * 0.36, 0.25, 0.2), Vector3(x * 0.36, 0.4, 0.22), 0.02, 0.02, pal[1])
	if r.randf() < 0.5: s.ball(Vector3(0.05, 0.45, -0.1), Vector3(0.15, 0.14, 0.05), pal[2 + r.randi() % 4], Vector3(-0.4, 0.1, 0.2), 3.2, true)

static func _stool(s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	var a: Color = pal[2 + r.randi() % 4]
	var b: Color = pal[(2 + r.randi() % 4) if r.randf() < 0.7 else 0]
	match r.randi() % 5:
		0: s.lathe([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.29, 0.06), Vector2(0.15, 0.2), Vector2(0.29, 0.34), Vector2(0.28, 0.4), Vector2(0, 0.41)], a, Transform3D.IDENTITY, 1.0, b, 0.07)
		1: s.lathe([Vector2(0, 0), Vector2(0.24, 0), Vector2(0.34, 0.12), Vector2(0.34, 0.27), Vector2(0.22, 0.4), Vector2(0, 0.39)], a, Transform3D.IDENTITY, 1.0, b, 0.09)
		2:
			for i in 3: s.ball(Vector3(0.02 * (i - 1), 0.07 + i * 0.13, 0), Vector3(0.3 - i * 0.02, 0.085, 0.3 - i * 0.02), [a, b, pal[1]][i], Vector3.ZERO, 3.0, true)
		3:
			for i in 8: s.ball(Vector3(sin(i * TAU / 8) * 0.2, 0.2, cos(i * TAU / 8) * 0.2), Vector3(0.1, 0.2, 0.1), a if i % 2 else b, Vector3.ZERO, 2.6)
			s.ball(Vector3(0, 0.37, 0), Vector3(0.27, 0.05, 0.27), pal[1], Vector3.ZERO, 2.8, true)
		_:
			_legs(s, r, 0.34, 0.2, pal[1])
			s.lathe([Vector2(0, 0.33), Vector2(0.24, 0.33), Vector2(0.27, 0.36), Vector2(0.25, 0.41), Vector2(0, 0.42)], a)

static func _table(k: Kit, s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	var top: Color = [pal[0], pal[2 + r.randi() % 4], k.color("wood")][r.randi() % 3]
	var leg: Color = [pal[1], pal[2 + r.randi() % 4]][r.randi() % 2]
	if r.randf() < 0.35:
		# A foot made of stacked shapes.
		var y := 0.0
		for i in 4:
			var high := 0.12
			if r.randf() < 0.5: s.ball(Vector3(0, y + high / 2, 0), Vector3(0.14, high / 2, 0.14), pal[2 + (i + r.randi()) % 4])
			else: s.lathe([Vector2(0, y), Vector2(0.17, y), Vector2(0.1, y + high), Vector2(0, y + high)], pal[2 + (i + r.randi()) % 4])
			y += high
	else: _legs(s, r, 0.47, 0.25, leg)
	match r.randi() % 3:
		0: s.lathe([Vector2(0, 0.46), Vector2(0.34, 0.46), Vector2(0.36, 0.475), Vector2(0.35, 0.5), Vector2(0, 0.5)], top)
		1: s.ball(Vector3(0, 0.48, 0), Vector3(0.36, 0.024, 0.33), top, Vector3.ZERO, 6.0, true)
		_:
			for i in 3: s.ball(Vector3(sin(i * TAU / 3) * 0.14, 0.48, cos(i * TAU / 3) * 0.14), Vector3(0.21, 0.02, 0.21), top)
	match r.randi() % 4:
		0:
			Shapes._pot(s, Vector3(0.08, 0.5, 0), 0.055, 0.08, pal[2 + r.randi() % 4])
			Shapes._sprig(s, Vector3(0.08, 0.57, 0), 0.16, k.color("leaf"))
		1:
			for i in 3: s.box(Vector3(-0.05, 0.515 + i * 0.026, 0.02), Vector3(0.19 - i * 0.02, 0.024, 0.13), pal[2 + i], Vector3(0, 0.3 * i + 0.2, 0), 0.004)
		2: Shapes._mug(s, Vector3(0.1, 0.5, 0.06), pal[2 + r.randi() % 4])

static func _lamp(k: Kit, s: Sculpt, r: RandomNumberGenerator, pal: Array, on: bool, more: Array) -> void:
	var base: Color = [pal[1], pal[2 + r.randi() % 4], GOLD][r.randi() % 3]
	var stand := r.randi() % 4
	if stand < 3: s.lathe([Vector2(0, 0), Vector2(0.18, 0), Vector2(0.19, 0.02), Vector2(0.12, 0.045), Vector2(0, 0.05)], base)
	var head := Vector3(0, 1.08, 0)
	match stand:
		0: s.limb(Vector3(0, 0.03, 0), head, 0.016, 0.013, base)
		1:
			var y := 0.05
			var i := 0
			while y < 1.0:
				var size := r.randf_range(0.05, 0.1)
				s.ball(Vector3(0, y + size, 0), Vector3(size, size, size) * (Vector3(1.15, 1, 1.15) if i % 2 else Vector3.ONE), pal[2 + i % 4])
				y += size * 1.9
				i += 1
			head.y = maxf(1.08, y)
		2:
			s.wire(_bend([Vector3(-0.02, 0.04, 0), Vector3(-0.15, 0.4, 0), Vector3(-0.19, 0.8, 0), Vector3(-0.1, 1.15, 0), Vector3(0.05, 1.27, 0), Vector3(0.12, 1.2, 0)]), 0.015, base)
			head = Vector3(0.12, 1.0, 0)
		_:
			for i in 3:
				var way := Vector3(sin(i * TAU / 3 + 0.5), 0, cos(i * TAU / 3 + 0.5))
				s.limb(way * 0.27 + Vector3(0, 0.012, 0), Vector3(0, 0.98, 0), 0.012, 0.016, base)
	var shade := Sculpt.new()
	var tint: Color = pal[2 + r.randi() % 4].lightened(0.25)
	var low := head.y - 0.02
	var at := Transform3D(Basis(), Vector3(head.x, 0, head.z))
	match r.randi() % 5:
		0: shade.lathe([Vector2(0.24, low), Vector2(0.13, low + 0.26), Vector2(0.0, low + 0.262)], Color.WHITE, at)
		1: shade.ball(head + Vector3(0, 0.13, 0), Vector3.ONE * 0.17, Color.WHITE, Vector3.ZERO, 2.0, true)
		2: shade.lathe([Vector2(0.19, low), Vector2(0.2, low + 0.02), Vector2(0.2, low + 0.22), Vector2(0.18, low + 0.24), Vector2(0, low + 0.24)], Color.WHITE, at)
		3: shade.lathe([Vector2(0.0, low), Vector2(0.27, low), Vector2(0.24, low + 0.1), Vector2(0.12, low + 0.19), Vector2(0, low + 0.21)], Color.WHITE, at)
		_:
			for i in 3: shade.lathe([Vector2(0, low + i * 0.09), Vector2(0.21 - i * 0.045, low + i * 0.09), Vector2(0.16 - i * 0.045, low + 0.075 + i * 0.09), Vector2(0, low + 0.08 + i * 0.09)], Color.WHITE, at)
	more.append([shade.mesh(), Shapes.glow(k, 1, tint.darkened(0.1), tint.lerp(Color("#fff3d0"), 0.72), Color.WHITE, 1.1, Vector2(low, low + 0.27)) if on else k.surface("fabric2", "", 8)])

static func _vase(s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	var line := [Vector2(0, 0)]
	var high := r.randf_range(0.42, 0.62)
	for i in 6: line.append(Vector2(r.randf_range(0.09, 0.25) if i > 0 and i < 5 else r.randf_range(0.08, 0.14), high * i / 5.0))
	line.append(Vector2(line[-1].x * 0.8, high))
	line.append(Vector2(line[-1].x * 0.85, high - 0.08))
	line.append(Vector2(0, high - 0.09))
	var a: Color = pal[[0, 1, 2, 3, 4, 5][r.randi() % 6]]
	var b: Color = pal[2 + r.randi() % 4]
	if r.randf() < 0.55: s.lathe(line, a, Transform3D.IDENTITY, 1.0, b, r.randf_range(0.04, 0.12))
	else: s.lathe(line, a)
	if r.randf() < 0.35:
		for x in [-1.0, 1.0]: s.wire([Vector3(x * line[4].x, high * 0.62, 0), Vector3(x * (line[4].x + 0.09), high * 0.7, 0), Vector3(x * (line[5].x + 0.08), high * 0.9, 0), Vector3(x * line[5].x, high * 0.88, 0)], 0.016, b)
	var how := r.randi() % 4
	if how == 3: return
	for i in 7:
		var way := r.randf() * TAU
		var out := r.randf_range(0.05, 0.24)
		var tip := Vector3(sin(way) * out, high + r.randf_range(0.2, 0.42), cos(way) * out)
		s.limb(Vector3(0, high - 0.08, 0), tip, 0.006, 0.004, Color("#7b6a4a"))
		match how:
			0: s.ball(tip, Vector3(0.035, 0.1, 0.035), pal[0].lerp(Color("#d9b98a"), 0.5), Vector3(cos(way) * out * 2.0, 0, -sin(way) * out * 2.0))
			1:
				for p in 5: s.ball(tip + Vector3(sin(p * TAU / 5), 0.2, cos(p * TAU / 5)) * 0.03, Vector3(0.026, 0.014, 0.026), b)
				s.ball(tip + Vector3(0, 0.014, 0), Vector3.ONE * 0.014, Color("#f3d36b"))
			2:
				for p in 5: s.ball(Vector3(0, high - 0.08, 0).lerp(tip, 0.4 + p * 0.15) + Vector3(0.02 * (1 if p % 2 else -1), 0, 0), Vector3(0.018, 0.034, 0.012), Color("#7fa06a"), Vector3(0, way, 0.7 * (1 if p % 2 else -1)))

static func _sculpture(s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	s.box(Vector3(0, 0.2, 0), Vector3(0.42, 0.4, 0.42), pal[0] if r.randf() < 0.6 else pal[1], Vector3.ZERO, 0.02)
	var mono := r.randf() < 0.3
	var one: Color = pal[2]
	var y := 0.4
	match r.randi() % 8:
		0, 1:      # a tower of whatever was there
			for i in 4:
				var c: Color = one if mono else pal[2 + i % 4]
				var size := r.randf_range(0.09, 0.16)
				var lean := Vector3(r.randf_range(-0.05, 0.05), 0, r.randf_range(-0.05, 0.05))
				match r.randi() % 4:
					0: s.ball(lean + Vector3(0, y + size, 0), Vector3.ONE * size, c, Vector3.ZERO, 2.0, true)
					1: s.box(lean + Vector3(0, y + size * 0.8, 0), Vector3(size * 1.7, size * 1.6, size * 1.7), c, Vector3(0, r.randf() * 1.5, 0), 0.014)
					2:
						s.wire(range(20).map(func(q): return lean + Vector3(cos(q * TAU / 20) * size, y + size * 0.4, sin(q * TAU / 20) * size)), size * 0.4, c, true)
						size *= 0.42
					_: s.lathe([Vector2(0, y), Vector2(size * 1.1, y), Vector2(0.012, y + size * 1.9)], c, Transform3D(Basis(), lean))
				y += size * 1.9
		2:         # rings that hold each other
			for i in 3:
				var size := 0.3 - i * 0.075
				var turn := Basis.from_euler(Vector3(r.randf() * 0.7, r.randf() * PI, 0))
				s.wire(range(28).map(func(q): return Vector3(0, y + 0.32, 0) + turn * Vector3(cos(q * TAU / 28) * size, sin(q * TAU / 28) * size, 0)), 0.032 - i * 0.006, one if mono else pal[2 + i], true)
			s.ball(Vector3(0, y + 0.32, 0), Vector3.ONE * 0.07, pal[1] if mono else pal[5])
		3:         # a ribbon that forgot where it was going
			var turns := r.randf_range(1.5, 3.0)
			s.wire(range(60).map(func(q): return Vector3(sin(q / 59.0 * TAU * turns) * (0.2 - 0.12 * q / 59.0), y + 0.03 + 0.75 * q / 59.0, cos(q / 59.0 * TAU * turns) * (0.2 - 0.12 * q / 59.0))), 0.034, one)
			s.ball(Vector3(0, y + 0.84, 0), Vector3.ONE * 0.07, pal[3])
		4:         # arches inside arches
			for i in 4:
				var size := 0.3 - i * 0.068
				s.wire(range(17).map(func(q): return Vector3(cos(q * PI / 16) * size, y + 0.3 + sin(q * PI / 16) * size, 0)), 0.03, one if mono else pal[2 + i % 4])
				for x in [-1.0, 1.0]: s.limb(Vector3(x * size, y, 0), Vector3(x * size, y + 0.3, 0), 0.03, 0.03, one if mono else pal[2 + i % 4])
		5:         # boxes that turn as they climb
			for i in 6: s.box(Vector3(0, y + 0.07 + i * 0.125, 0), Vector3(0.3 - i * 0.03, 0.12, 0.3 - i * 0.03), one if mono else pal[2 + i % 4], Vector3(0, i * r.randf_range(0.2, 0.35), 0), 0.01)
		6:         # a knot
			s.wire(range(72).map(func(q):
				var a: float = q / 72.0 * TAU
				return Vector3(sin(a) + 2.0 * sin(2.0 * a), cos(a) - 2.0 * cos(2.0 * a), -sin(3.0 * a)) * 0.092 + Vector3(0, y + 0.31, 0)), 0.045, one, true)
		_:         # a pebble with a hole
			var c0: Color = one
			s.wire(range(26).map(func(q): return Vector3(cos(q * TAU / 26) * 0.2, y + 0.34 + sin(q * TAU / 26) * 0.28, 0)), r.randf_range(0.075, 0.1), c0, true)
			s.ball(Vector3(0.0, y + 0.34, 0.0), Vector3.ONE * r.randf_range(0.05, 0.09), pal[1] if mono else pal[4])

static func _planter(s: Sculpt, r: RandomNumberGenerator, pal: Array) -> void:
	var high := r.randf_range(0.22, 0.4)
	var wide := r.randf_range(0.16, 0.24)
	var a: Color = pal[[0, 2, 3, 4, 5][r.randi() % 5]]
	var b: Color = pal[1 + r.randi() % 5]
	var base := 0.0
	if r.randf() < 0.5:
		base = 0.16
		_legs(s, r, base + 0.04, wide * 0.9, pal[1])
	s.lathe([Vector2(0, base), Vector2(wide * r.randf_range(0.6, 1.0), base), Vector2(wide, base + high * 0.6), Vector2(wide * r.randf_range(0.8, 1.05), base + high), Vector2(wide * 0.75, base + high), Vector2(0, base + high - 0.03)], a, Transform3D.IDENTITY, 1.0, b if r.randf() < 0.6 else a, r.randf_range(0.05, 0.1))
	s.ball(Vector3(0, base + high - 0.03, 0), Vector3(wide * 0.8, 0.02, wide * 0.8), Color("#5b4334"))
	var y := base + high - 0.02
	var green := Color("#4f8a55").lerp(Color("#9ab86a"), r.randf())
	match r.randi() % 4:
		0:
			for i in 9:
				var at := Transform3D(Basis.from_euler(Vector3(-r.randf_range(0.5, 1.2), i * 2.4, 0)), Vector3(0, y, 0))
				Shapes._leaf(s, at, r.randf_range(0.3, 0.45), r.randf_range(0.16, 0.24), green.darkened(0.1 * (i % 2)))
		1:
			for i in 11:
				var way := i * 2.4
				s.limb(Vector3(sin(way) * 0.04, y, cos(way) * 0.04), Vector3(sin(way) * 0.14, y + r.randf_range(0.35, 0.6), cos(way) * 0.14), 0.028, 0.006, green.lightened(0.1 * (i % 3)))
		2:
			s.limb(Vector3(0, y, 0), Vector3(0, y + 0.42, 0), 0.075, 0.07, green)
			for x in [-1.0, 1.0]: s.wire([Vector3(0, y + 0.14 + 0.06 * x, 0), Vector3(x * 0.14, y + 0.15 + 0.06 * x, 0), Vector3(x * 0.16, y + 0.32 + 0.06 * x, 0)], 0.045, green)
			s.ball(Vector3(0, y + 0.5, 0), Vector3.ONE * 0.035, b)
		_:
			s.limb(Vector3(0, y, 0), Vector3(0.02, y + 0.34, 0), 0.022, 0.016, Color("#7a5a3c"))
			for i in 8: s.ball(Vector3(0.02 + sin(i * 2.4) * 0.12, y + 0.4 + 0.06 * (i % 3), cos(i * 2.4) * 0.12), Vector3.ONE * r.randf_range(0.09, 0.13), green.lightened(0.06 * (i % 3)))


# --- Fixed designs --------------------------------------------------------------------------------

static func _spool(k: Kit, n: Node3D, s: Sculpt) -> void:
	var wood := k.surface("wood")
	for y in [0.0, 0.46]: k.cyl(n, 0.4, 0.045, Vector3(0, y, 0), wood)
	k.cyl(n, 0.2, 0.42, Vector3(0, 0.04, 0), k.surface("wood2"))
	for i in 9: s.wire(range(24).map(func(q): return Vector3(cos(q * TAU / 24) * 0.225, 0.085 + i * 0.042, sin(q * TAU / 24) * 0.225)), 0.021, k.color("accent2") if i < 6 else k.color("accent"), true)
	for i in 6: s.ball(Vector3(sin(i * TAU / 6) * 0.31, 0.507, cos(i * TAU / 6) * 0.31), Vector3(0.016, 0.006, 0.016), k.color("metal2"))
	Shapes._mug(s, Vector3(0.14, 0.505, 0.1), k.color("yellow"))
	s.box(Vector3(-0.1, 0.52, 0.02), Vector3(0.18, 0.03, 0.24), k.color("fabric"), Vector3(0, 0.4, 0), 0.006)

static func _cactus(k: Kit, s: Sculpt) -> void:
	Shapes._pot(s, Vector3.ZERO, 0.22, 0.3, k.color("accent"))
	s.lathe([Vector2(0.222, 0.2), Vector2(0.232, 0.2), Vector2(0.236, 0.25), Vector2(0.224, 0.25)], k.color("fabric2"))
	s.ball(Vector3(0, 0.27, 0), Vector3(0.19, 0.02, 0.19), Color("#5b4334"))
	var green := k.color("leaf").darkened(0.12)
	var arm := func(line: Array, wide: float) -> void:
		s.wire(line, wide, green)
		for q in 5: s.wire(line.map(func(p): return p + Vector3(sin(q * TAU / 5), 0, cos(q * TAU / 5)) * wide * 0.93), 0.007, green.lightened(0.22))
	arm.call([Vector3(0, 0.26, 0), Vector3(0, 0.6, 0), Vector3(0, 0.92, 0), Vector3(0, 1.12, 0)], 0.115)
	arm.call(_bend([Vector3(0.05, 0.55, 0), Vector3(0.24, 0.56, 0), Vector3(0.29, 0.68, 0), Vector3(0.29, 0.86, 0)]), 0.07)
	arm.call(_bend([Vector3(-0.05, 0.7, 0), Vector3(-0.22, 0.71, 0), Vector3(-0.26, 0.82, 0), Vector3(-0.26, 0.95, 0)]), 0.062)
	for at in [Vector3(0, 1.24, 0), Vector3(0.29, 0.94, 0), Vector3(-0.26, 1.02, 0)]:
		for p in 6: s.ball(at + Vector3(sin(p * TAU / 6), 0.15, cos(p * TAU / 6)) * 0.042, Vector3(0.034, 0.018, 0.034), Color("#f08aa8"))
		s.ball(at + Vector3(0, 0.02, 0), Vector3.ONE * 0.022, Color("#f6d86a"))

static func _keycap(k: Kit, n: Node3D, s: Sculpt) -> void:
	k.box(n, Vector3(0.6, 0.1, 0.6), Vector3(0, 0.0, 0), k.surface("darker"), 0.03)
	s.ball(Vector3(0, 0.24, 0), Vector3(0.34, 0.2, 0.34), k.color("accent"), Vector3.ZERO, 6.5, true)
	s.ball(Vector3(0, 0.41, 0), Vector3(0.265, 0.03, 0.26), k.color("accent").lightened(0.12), Vector3.ZERO, 5.0, true)
	var word := Node3D.new()
	word.rotation = Vector3(-PI / 2, 0, 0)
	word.position = Vector3(-0.04, 0.442, 0.03)
	n.add_child(word)
	k.text(word, "ESC", Vector3(0, -0.02, 0), 0.15, k.surface("trim"))

static func _mushroom(k: Kit, s: Sculpt, on: bool, more: Array) -> void:
	s.lathe([Vector2(0, 0), Vector2(0.17, 0), Vector2(0.16, 0.03), Vector2(0.075, 0.18), Vector2(0.06, 0.55), Vector2(0.085, 0.72), Vector2(0, 0.74)], k.color("fabric2"))
	var cap := Sculpt.new()
	cap.lathe([Vector2(0.05, 0.68), Vector2(0.3, 0.66), Vector2(0.33, 0.7), Vector2(0.29, 0.86), Vector2(0.17, 0.98), Vector2(0, 1.01)], Color.WHITE)
	more.append([cap.mesh(), Shapes.glow(k, 1, Color("#d9503f"), Color("#ffb08a"), Color.WHITE, 1.05, Vector2(0.62, 1.03)) if on else k.surface("accent")])
	for p in [Vector3(0.1, 0.985, 0.08), Vector3(-0.15, 0.95, 0.1), Vector3(0.0, 0.9, 0.24), Vector3(0.24, 0.88, 0.0), Vector3(-0.24, 0.87, -0.04), Vector3(0.08, 0.96, -0.16)]: s.ball(p, Vector3(0.045, 0.016, 0.045), Color("#fff6e6"), Vector3(p.z * 2.6, 0, -p.x * 2.6))
	s.lathe([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.03, 0.16), Vector2(0, 0.17)], k.color("fabric2"), Transform3D(Basis(), Vector3(0.24, 0, 0.14)))
	s.lathe([Vector2(0.02, 0.15), Vector2(0.11, 0.15), Vector2(0.09, 0.22), Vector2(0, 0.26)], k.color("yellow"), Transform3D(Basis(), Vector3(0.24, 0, 0.14)))

static func _floppy(k: Kit, n: Node3D, s: Sculpt) -> void:
	for x in [-0.32, 0.32]:
		for z in [-0.32, 0.32]: s.limb(Vector3(x, 0.4, z), Vector3(x * 1.06, 0.01, z * 1.06), 0.026, 0.018, k.color("metal2"))
	k.box(n, Vector3(0.84, 0.05, 0.84), Vector3(0, 0.4, 0), k.surface("accent2"), 0.02)
	k.box(n, Vector3(0.46, 0.008, 0.26), Vector3(0.03, 0.45, -0.28), k.metal(), 0.004)
	k.box(n, Vector3(0.12, 0.01, 0.2), Vector3(0.14, 0.45, -0.28), k.surface("darker"), 0.003)
	k.box(n, Vector3(0.6, 0.006, 0.42), Vector3(0, 0.45, 0.18), k.surface("paper"), 0.004)
	for i in 4: k.box(n, Vector3(0.5, 0.003, 0.008), Vector3(0, 0.456, 0.06 + i * 0.085), k.surface("accent"), 0.0)
	Shapes._mug(s, Vector3(-0.2, 0.455, 0.2), k.color("accent"))

static func _moon(k: Kit, s: Sculpt, on: bool, more: Array) -> void:
	for i in 3:
		var way := Vector3(sin(i * TAU / 3 + 0.3), 0, cos(i * TAU / 3 + 0.3))
		s.limb(way * 0.26 + Vector3(0, 0.012, 0), Vector3(0, 0.62, 0) + way * 0.05, 0.014, 0.016, k.color("wood2"))
	s.wire(range(20).map(func(q): return Vector3(cos(q * TAU / 20) * 0.13, 0.64, sin(q * TAU / 20) * 0.13)), 0.014, k.color("wood2"), true)
	var ball := Sculpt.new()
	# Craters are part of the shape.
	var dents := range(14).map(func(i): return Vector3(sin(i * 2.4) * sqrt(1.0 - pow(1.0 - (i + 0.5) / 7.0, 2)), 1.0 - (i + 0.5) / 7.0, cos(i * 2.4) * sqrt(1.0 - pow(1.0 - (i + 0.5) / 7.0, 2))))
	ball.add(Sculpt.grid(48, 30, func(d: Vector3) -> Vector3:
		var r := 0.26
		for i in dents.size():
			var a := d.angle_to(dents[i]) / (0.2 + 0.12 * (i % 3))
			if a < 1.3: r += 0.012 * (smoothstep(0.7, 1.0, a) - smoothstep(1.0, 1.3, a)) - 0.012 * smoothstep(0.9, 0.5, a)
		return d * r), Transform3D(Basis(), Vector3(0, 0.88, 0)), Color.WHITE)
	more.append([ball.mesh(), Shapes.glow(k, 1, Color("#e2d3b0"), Color("#fffbe8"), Color.WHITE, 1.05, Vector2(0.6, 1.2)) if on else k.surface("trim")])

static func _marble_cat(k: Kit, n: Node3D, s: Sculpt) -> void:
	k.box(n, Vector3(0.52, 0.1, 0.52), Vector3.ZERO, k.surface("dark"), 0.01)
	k.box(n, Vector3(0.42, 0.4, 0.42), Vector3(0, 0.1, 0), k.surface("trim"), 0.012)
	k.box(n, Vector3(0.48, 0.05, 0.48), Vector3(0, 0.5, 0), k.surface("trim"), 0.012)
	k.box(n, Vector3(0.26, 0.1, 0.008), Vector3(0, 0.26, 0.211), k.surface("yellow", "", 0, 0.35, 0.4), 0.004)
	var stone := Color("#f3f0ea", 0.55)
	s.ball(Vector3(0, 0.7, -0.02), Vector3(0.14, 0.16, 0.16), stone, Vector3(0.25, 0, 0), 2.0, true)
	s.ball(Vector3(0, 0.84, 0.03), Vector3(0.1, 0.16, 0.1), stone, Vector3(-0.1, 0, 0), 2.0, true)
	s.ball(Vector3(0, 1.03, 0.06), Vector3(0.105, 0.09, 0.095), stone, Vector3.ZERO, 2.0, true)
	for x in [-1.0, 1.0]:
		s.limb(Vector3(x * 0.062, 1.08, 0.05), Vector3(x * 0.078, 1.165, 0.045), 0.032, 0.004, stone)
		s.limb(Vector3(x * 0.05, 0.8, 0.1), Vector3(x * 0.05, 0.57, 0.14), 0.034, 0.03, stone)
		s.ball(Vector3(x * 0.05, 0.572, 0.16), Vector3(0.035, 0.024, 0.045), stone)
		s.ball(Vector3(x * 0.04, 1.04, 0.145), Vector3(0.018, 0.02, 0.01), stone.darkened(0.25))
	s.ball(Vector3(0, 1.01, 0.155), Vector3(0.013, 0.01, 0.01), stone.darkened(0.3))
	s.wire([Vector3(0.05, 0.6, -0.16), Vector3(0.18, 0.58, -0.12), Vector3(0.2, 0.575, 0.03), Vector3(0.14, 0.575, 0.14)], 0.026, stone)

static func _donuts(k: Kit, n: Node3D, s: Sculpt) -> void:
	k.cyl(n, 0.3, 0.06, Vector3.ZERO, k.surface("trim"))
	var y := 0.06
	for i in 5:
		var size := 0.24 - i * 0.028
		var at := Vector3(0.03 * sin(i * 2.1), y + 0.095, 0.03 * cos(i * 2.1))
		s.wire(range(24).map(func(q): return at + Vector3(cos(q * TAU / 24) * size * 0.68, 0, sin(q * TAU / 24) * size * 0.68)), 0.095, Color("#d9a066"), true)
		var icing: Color = [Color("#f28aa8"), Color("#6b3f2e"), Color("#7fcac0"), Color("#f6d06a"), Color("#f7efe2")][i]
		s.wire(range(24).map(func(q): return at + Vector3(cos(q * TAU / 24) * size * 0.68, 0.026 + 0.008 * sin(q * 2.2), sin(q * TAU / 24) * size * 0.68)), 0.087, icing, true)
		for q in 14: s.limb(at + Vector3(sin(q * 2.4 + i) * size * (0.55 + 0.25 * (q % 3) * 0.5), 0.112, cos(q * 2.4 + i) * size * (0.55 + 0.25 * (q % 3) * 0.5)), at + Vector3(sin(q * 2.4 + i) * size * (0.55 + 0.25 * (q % 3) * 0.5) + 0.02 * sin(q * 5.0), 0.112, cos(q * 2.4 + i) * size * (0.55 + 0.25 * (q % 3) * 0.5) + 0.02 * cos(q * 5.0)), 0.006, 0.006, [Color("#e4572e"), Color("#3f8f8a"), Color("#f7f3e8"), Color("#8e6bbf")][q % 4])
		y += 0.185

static func _egg(k: Kit, s: Sculpt) -> void:
	s.lathe([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.27, 0.018), Vector2(0.04, 0.045), Vector2(0.03, 0.2), Vector2(0, 0.2)], k.color("metal"))
	# A shell with the front cut away: thick at the rim, open where people sit.
	var shell := func(d: Vector3) -> Vector3:
		var p := Vector3(d.x * 0.42, d.y * 0.52, d.z * 0.42)
		var open := smoothstep(0.05, 0.6, d.z - 0.25 + 0.55 * smoothstep(-0.6, -1.0, d.y))
		p.z -= open * (0.5 * smoothstep(-0.75, -0.15, d.y))
		return p + Vector3(0, 0.67, 0)
	s.add(Sculpt.grid(48, 30, shell), Transform3D.IDENTITY, k.color("paper"))
	s.ball(Vector3(0, 0.3, 0.06), Vector3(0.33, 0.08, 0.3), k.color("accent"), Vector3.ZERO, 2.8, true)
	s.ball(Vector3(0, 0.62, -0.08), Vector3(0.29, 0.32, 0.06), k.color("accent"), Vector3(-0.16, 0, 0), 2.6, true)
	s.ball(Vector3(0.02, 0.5, 0.05), Vector3(0.14, 0.12, 0.05), k.color("yellow"), Vector3(-0.4, 0.2, 0.2), 3.2, true)

static func _bonsai(k: Kit, n: Node3D, s: Sculpt) -> void:
	for x in [-0.3, 0.3]: k.box(n, Vector3(0.05, 0.42, 0.34), Vector3(x, 0, 0), k.surface("wood2"), 0.01)
	k.box(n, Vector3(0.76, 0.04, 0.42), Vector3(0, 0.42, 0), k.surface("wood2"), 0.012)
	s.ball(Vector3(0, 0.51, 0), Vector3(0.24, 0.055, 0.14), k.color("accent2"), Vector3.ZERO, 4.0, true)
	s.ball(Vector3(0, 0.555, 0), Vector3(0.215, 0.018, 0.12), Color("#5d7a44"))
	var bark := Color("#7a563c")
	s.wire([Vector3(-0.06, 0.55, 0), Vector3(-0.02, 0.64, 0.02), Vector3(-0.1, 0.74, 0), Vector3(-0.02, 0.86, -0.02), Vector3(0.05, 0.98, 0)], 0.028, bark)
	s.wire([Vector3(-0.09, 0.73, 0), Vector3(-0.2, 0.78, 0.03), Vector3(-0.27, 0.8, 0.03)], 0.014, bark)
	s.wire([Vector3(-0.03, 0.85, 0), Vector3(0.12, 0.86, 0.03), Vector3(0.2, 0.84, 0.03)], 0.014, bark)
	for c in [[Vector3(-0.27, 0.84, 0.03), 0.12], [Vector3(0.21, 0.88, 0.03), 0.13], [Vector3(0.05, 1.03, 0), 0.15], [Vector3(-0.05, 0.95, 0.06), 0.09]]:
		for i in 7: s.ball(c[0] + Vector3(sin(i * 2.4) * c[1] * 0.7, 0.012 * (i % 3), cos(i * 2.4) * c[1] * 0.55), Vector3(c[1] * 0.5, c[1] * 0.3, c[1] * 0.46), k.color("leaf").lightened(0.05 * (i % 3)))
	for i in 3: s.ball(Vector3(0.12 + i * 0.03, 0.572, 0.04 - i * 0.03), Vector3(0.02, 0.014, 0.018), Color("#b9b4aa"))

static func _globe_stand(k: Kit, s: Sculpt) -> void:
	for i in 4:
		var way := Vector3(sin(i * TAU / 4 + PI / 4), 0, cos(i * TAU / 4 + PI / 4))
		s.wire([way * 0.32 + Vector3(0, 0.012, 0), way * 0.2 + Vector3(0, 0.16, 0), way * 0.36 + Vector3(0, 0.5, 0), way * 0.365 + Vector3(0, 0.62, 0)], 0.018, k.color("wood2"))
	s.wire(range(32).map(func(q): return Vector3(cos(q * TAU / 32) * 0.36, 0.62, sin(q * TAU / 32) * 0.36)), 0.02, k.color("wood"), true, 0.6)
	s.wire(range(33).map(func(q): return GLOBE + Vector3(sin(q * PI / 32) * 0.33, cos(q * PI / 32) * 0.33, 0).rotated(Vector3.BACK, -0.35)), 0.009, GOLD)
	s.lathe([Vector2(0, 0.14), Vector2(0.05, 0.15), Vector2(0.02, 0.2), Vector2(0.015, 0.28), Vector2(0, 0.3)], GOLD)

## Sea, land where the world map has dots, and ice at the ends.
static func _globe_ball(s: Sculpt) -> void:
	var Geo := preload("res://src/core/geo.gd")
	var map: Image = Geo.image()
	var w := map.get_width()
	var h := map.get_height()
	s.ball(Vector3.ZERO, Vector3.ONE * 0.29, Color("#4f8fae", 0.6), Vector3.ZERO, 2.0, true)
	for y in range(0, h, 2):
		var lat := PI * (0.5 - (y + 1.0) / h)
		var many := maxi(4, int(w * cos(lat) / 2.0))
		for x in many:
			if map.get_pixel(int((x + 0.5) * w / many), mini(y + 1, h - 1)).r < 0.5: continue
			var lon := TAU * (x + 0.5) / many
			var d := Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))
			s.ball(d * 0.285, Vector3(0.026, 0.026, 0.012), Color("#e3dcc4") if absf(lat) > 1.15 else Color("#7fa65e").lerp(Color("#d8b56a"), absf(sin(lon * 3.0 + lat * 5.0)) * 0.6), Vector3(-lat, lon, 0))

static func _clock(k: Kit, n: Node3D, s: Sculpt, _on: bool) -> void:
	var wood := k.surface("wood2")
	k.box(n, Vector3(0.5, 0.14, 0.34), Vector3.ZERO, wood, 0.012)
	k.box(n, Vector3(0.4, 1.0, 0.26), Vector3(0, 0.14, 0), wood, 0.012)
	k.box(n, Vector3(0.28, 0.72, 0.012), Vector3(0, 0.26, 0.126), k.surface("darker"), 0.004)
	k.box(n, Vector3(0.5, 0.05, 0.34), Vector3(0, 1.12, 0), k.surface("wood"), 0.012)
	k.box(n, Vector3(0.44, 0.42, 0.29), Vector3(0, 1.15, 0), wood, 0.014)
	k.box(n, Vector3(0.52, 0.05, 0.35), Vector3(0, 1.57, 0), k.surface("wood"), 0.014)
	s.ball(Vector3(0, 1.64, 0), Vector3(0.05, 0.05, 0.05), GOLD)
	for x in [-0.2, 0.2]: s.ball(Vector3(x, 1.63, 0), Vector3(0.03, 0.03, 0.03), GOLD)
	var face := Transform3D(Basis(Vector3.RIGHT, PI / 2), DIAL - Vector3(0, 0, 0.022))
	s.lathe([Vector2(0, 0), Vector2(0.155, 0), Vector2(0.155, 0.012), Vector2(0, 0.012)], Color("#fbf3e0"), face)
	s.wire(range(28).map(func(q): return DIAL + Vector3(cos(q * TAU / 28) * 0.155, sin(q * TAU / 28) * 0.155, -0.012)), 0.012, GOLD, true)
	for q in 12: s.ball(DIAL + Vector3(sin(q * TAU / 12) * 0.125, cos(q * TAU / 12) * 0.125, -0.009), Vector3.ONE * (0.011 if q % 3 == 0 else 0.006), k.color("darker"))
	for x in [-0.07, 0.07]:
		s.limb(Vector3(x, 0.94, 0.14), Vector3(x, 0.55 + x, 0.14), 0.003, 0.003, GOLD)
		s.limb(Vector3(x, 0.55 + x, 0.14), Vector3(x, 0.44 + x, 0.14), 0.018, 0.018, GOLD)

static func _cloud(s: Sculpt) -> void:
	var white := Color("#fdf9f2")
	for x in [-0.6, 0.6]:
		for z in [-0.22, 0.22]: s.limb(Vector3(x, 0.14, z), Vector3(x * 1.02, 0.01, z * 1.1), 0.024, 0.016, Color("#c9a26a"))
	s.ball(Vector3(0, 0.22, 0.02), Vector3(0.86, 0.12, 0.4), white, Vector3.ZERO, 3.4, true)
	for b in [[-0.62, 0.48, 0.24], [-0.24, 0.6, 0.3], [0.2, 0.56, 0.31], [0.6, 0.47, 0.25]]: s.ball(Vector3(b[0], b[1], -0.24), Vector3(b[2], b[2] * 0.95, 0.16), white, Vector3.ZERO, 2.1, true)
	for x in [-0.82, 0.82]: s.ball(Vector3(x, 0.36, 0.04), Vector3(0.12, 0.15, 0.32), white, Vector3.ZERO, 2.2, true)
	for x in [-0.38, 0.38]: s.ball(Vector3(x, 0.31, 0.08), Vector3(0.37, 0.07, 0.3), Color("#e9f1f7"), Vector3.ZERO, 3.2, true)
	s.ball(Vector3(-0.5, 0.46, 0.0), Vector3(0.14, 0.13, 0.05), Color("#8fc3e6"), Vector3(-0.35, 0.3, 0.1), 3.0, true)
	s.ball(Vector3(0.52, 0.46, 0.0), Vector3(0.14, 0.13, 0.05), Color("#f6d06a"), Vector3(-0.35, -0.3, -0.1), 3.0, true)

static func _piano(k: Kit, n: Node3D, s: Sculpt) -> void:
	var black := k.surface("darker", "", 0, 0.25)
	k.box(n, Vector3(1.6, 1.12, 0.3), Vector3(0, 0, -0.26), black, 0.014)
	k.box(n, Vector3(1.66, 0.04, 0.36), Vector3(0, 1.12, -0.25), black, 0.012)
	k.box(n, Vector3(1.6, 0.1, 0.34), Vector3(0, 0.6, 0.04), black, 0.012)
	for x in [-0.76, 0.76]: k.box(n, Vector3(0.07, 0.6, 0.08), Vector3(x, 0, 0.15), black, 0.012)
	k.box(n, Vector3(1.44, 0.022, 0.17), Vector3(0, 0.7, 0.09), k.surface("plastic", "", 0, 0.3), 0.003)
	for i in 35:
		var x := -0.7 + i * 0.0405
		k.box(n, Vector3(0.0025, 0.003, 0.168), Vector3(x, 0.722, 0.09), k.surface("dark"), 0.0)
		if i % 7 in [0, 1, 3, 4, 5]: k.box(n, Vector3(0.022, 0.018, 0.1), Vector3(x + 0.0405, 0.722, 0.052), black, 0.003)
	k.box(n, Vector3(0.7, 0.3, 0.012), Vector3(0, 0.76, -0.09), k.surface("wood2"), 0.006)
	for x in [-0.13, 0.13]: k.box(n, Vector3(0.24, 0.26, 0.004), Vector3(x, 0.79, -0.078), k.surface("paper"), 0.002)
	for x in [-0.13, 0.13]:
		for i in 5: k.box(n, Vector3(0.19, 0.003, 0.002), Vector3(x, 0.83 + i * 0.042, -0.0755), k.surface("dark"), 0.0)
	for x in [-0.08, 0.0, 0.08]: s.ball(Vector3(x, 0.05, -0.06), Vector3(0.02, 0.008, 0.05), GOLD)
	Shapes._pot(s, Vector3(0.55, 1.16, -0.25), 0.06, 0.09, k.color("accent"))
	Shapes._sprig(s, Vector3(0.55, 1.24, -0.25), 0.18, k.color("leaf"))
	s.limb(Vector3(-0.55, 1.16, -0.25), Vector3(-0.55, 1.3, -0.25), 0.05, 0.012, k.color("wood"))

static func _golden_server(k: Kit, n: Node3D, s: Sculpt) -> void:
	k.box(n, Vector3(0.7, 0.1, 0.7), Vector3.ZERO, k.surface("dark"), 0.012)
	k.box(n, Vector3(0.56, 0.5, 0.56), Vector3(0, 0.1, 0), k.surface("trim"), 0.014)
	k.box(n, Vector3(0.64, 0.05, 0.64), Vector3(0, 0.6, 0), k.surface("trim"), 0.012)
	var gold := k.surface("yellow", "", 0, 0.28, 0.6)
	k.box(n, Vector3(0.52, 0.03, 0.4), Vector3(0, 0.65, 0), k.surface("accent"), 0.01)
	for i in 3:
		var y := 0.68 + i * 0.12
		k.box(n, Vector3(0.5, 0.105, 0.38), Vector3(0, y, 0), gold, 0.012)
		for x in 6: k.box(n, Vector3(0.055, 0.07, 0.008), Vector3(-0.2 + x * 0.064, y + 0.018, 0.19), k.surface("yellow", "", 0, 0.5, 0.3), 0.004)
		k.box(n, Vector3(0.016, 0.016, 0.01), Vector3(0.215, y + 0.045, 0.19), k.led("led_ok", 1), 0.0)
	for a in [Vector3(0.3, 1.12, 0.1), Vector3(-0.28, 0.98, 0.2)]:
		for q in 4: s.limb(a, a + Vector3(cos(q * PI / 2), sin(q * PI / 2), 0) * 0.05, 0.01, 0.001, Color("#fff3c4"))

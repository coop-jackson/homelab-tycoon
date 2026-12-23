extends RefCounted
## Collects thousands of small shapes, like walls, roofs and tree tops, and draws each kind of shape in one go.
## The city map and the moving-day ride are built from it. Below: the buildings and plants both of them use.
## One unit is about the width of a small house. Every place is the middle of the bottom of a thing.

const Kit := preload("res://src/world/kit.gd")
const SHADER := preload("res://shaders/city.gdshader")

## What the shader draws on a shape, see city.gdshader.
enum {PLAIN, HOME, GLASS, GRID, RIBS, GLOW, LEAF, ROAD, ROWS, GRASS, STRIPS, SOLAR, SHOP}

static var _shapes := {}

var style: Dictionary
var season := "summer"
var rng := RandomNumberGenerator.new()
var shine: Array[Vector3] = []             ## where street lamps light up the ground
var _lists := {}                          ## shape -> list of numbers, 20 for each piece
var _base := Transform3D.IDENTITY         ## everything is placed relative to this, see at()

func _init(p_style: Dictionary, p_season: String, seed_value := 7) -> void:
	style = p_style
	season = p_season
	rng.seed = seed_value

func tone(key: String, change := 0.0) -> Color:
	var c := Color(style.colors[key]) if style.colors.has(key) else Color(key)
	return c.lightened(change) if change > 0.0 else c.darkened(-change)

## Places everything that follows relative to a spot, until the next call.
func at(pos: Vector3, turn := 0.0) -> void:
	_base = Transform3D(Basis(Vector3.UP, turn), pos)

func put(shape: String, pos: Vector3, size: Vector3, color: Color, kind := PLAIN, detail := 0.0, turn := 0.0, bevel := 0.03) -> void:
	var b := Basis(Vector3.UP, turn).scaled_local(size) if turn != 0.0 else Basis.from_scale(size)
	place(shape, Transform3D(b, pos + Vector3(0, size.y * 0.5, 0)), color, kind, detail, bevel)

## The same with any transform. Shapes are one unit big, with their middle at zero.
func place(shape: String, form: Transform3D, color: Color, kind := PLAIN, detail := 0.0, bevel := 0.0) -> void:
	var t := _base * form
	if not _lists.has(shape): _lists[shape] = []
	_lists[shape].append_array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
		t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, color.r, color.g, color.b, color.a, float(kind), rng.randf(), detail, bevel if shape == "box" else 0.0])

func count() -> int:
	var n := 0
	for s in _lists: n += _lists[s].size() / 20
	return n

func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("gloom", 0.6 if style.has("window") else 0.0)
	m.set_shader_parameter("snow", 1.0 if style.get("snow", false) else 0.0)
	m.set_shader_parameter("wet", 1.0 if style.get("rain", false) else 0.0)
	m.set_shader_parameter("clay", style.get("clay", 0.0))
	m.set_shader_parameter("lamp", Color(style.lamp))
	m.set_shader_parameter("glass", tone("sky2").lerp(Color("#5b8296"), 0.82))
	return m

## Turns everything collected so far into nodes under parent, and starts over.
func build(parent: Node3D, mat: Material, shadows := true) -> void:
	for shape in _lists:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _shape(shape)
		mm.instance_count = _lists[shape].size() / 20
		mm.buffer = PackedFloat32Array(_lists[shape])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = mat
		if not shadows: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	_lists.clear()

## Soft light on the ground under every lamp placed so far. It comes up with the evening.
func build_shine(parent: Node3D, size := 1.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/shine.gdshader")
	m.set_shader_parameter("color", Color(style.lamp).lerp(Color("#ffdc8c"), 0.6))
	m.set_shader_parameter("gloom", 0.5 if style.has("window") else 0.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	mm.mesh = plane
	mm.instance_count = shine.size()
	for i in shine.size(): mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, shine[i] + Vector3(0, 0.1, 0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	shine.clear()
	return m

static func _shape(id: String) -> Mesh:
	if not _shapes.has(id):
		match id:
			"box": _shapes[id] = _box()
			"cyl", "cone":
				var c := CylinderMesh.new()
				c.bottom_radius = 0.5
				c.top_radius = 0.5 if id == "cyl" else 0.0
				c.height = 1.0
				c.radial_segments = 16
				c.rings = 0
				_shapes[id] = c
			"ball":
				var b := SphereMesh.new()
				b.radius = 0.5
				b.height = 1.0
				b.radial_segments = 14
				b.rings = 7
				_shapes[id] = b
			"roof": _shapes[id] = _solid([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.0, 0.5)])
			"shed": _shapes[id] = _solid([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5)])
			"hip": _shapes[id] = _hip()
	return _shapes[id]

## A box with one narrow strip along every edge. The shader moves the strip to where the roundness should start.
## There are thousands of them, so it has far fewer corners than the boxes in kit.gd.
static func _box() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := [-0.5, -0.4, 0.4, 0.5]
	for axis in 3:
		for side in [-0.5, 0.5]:
			var points := []
			for a: float in steps:
				for b: float in steps:
					var p := Vector3.ZERO
					p[axis] = side
					p[(axis + 1) % 3] = a
					p[(axis + 2) % 3] = b
					points.append(p)
			for i in 3:
				for j in 3:
					var q := i * 4 + j
					var order := [q, q + 5, q + 4, q, q + 1, q + 5]
					if side < 0.0: order.reverse()
					for n: int in order:
						var p: Vector3 = points[n]
						st.set_normal((p - p.clampf(-0.4, 0.4)).normalized())
						st.add_vertex(p)
	st.index()
	return st.commit()

## A shape with the outline of a gable, stretched along z.
static func _solid(outline: Array) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outline.size()
	for i in n:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % n]
		var out := Vector3(b.y - a.y, a.x - b.x, 0.0).normalized()
		_face(st, [Vector3(a.x, a.y, 0.5), Vector3(b.x, b.y, 0.5), Vector3(b.x, b.y, -0.5), Vector3(a.x, a.y, -0.5)], out)
	for z in [0.5, -0.5]:
		var pts := outline.map(func(p): return Vector3(p.x, p.y, z))
		if z < 0.0: pts.reverse()
		_face(st, pts, Vector3(0, 0, signf(z)))
	return st.commit()

static func _hip() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := [Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.5, -0.5, -0.5), Vector3(-0.5, -0.5, -0.5)]
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var top := Vector3(0, 0.5, 0)
		_face(st, [a, b, top], (b - a).cross(top - a).normalized())
	return st.commit()

static func _face(st: SurfaceTool, pts: Array, normal: Vector3) -> void:
	for i in range(1, pts.size() - 1):
		for p in [pts[0], pts[i + 1], pts[i]]:
			st.set_normal(normal)
			st.add_vertex(p)


# --- Plants ---------------------------------------------------------------------------------------

func leaf() -> Color:
	var list: Array = {"spring": ["#f3b6c8", "#8fc06a", "#a4cf78", "leaf"], "summer": ["leaf", "leaf", "#7fae5a", "#4f8a55"],
		"autumn": ["#e08a3c", "#d9652f", "#e8b14a", "#a9893f"], "winter": ["#7d9a7a", "#8aa08a", "#6f8f7a", "#97a99a"]}[season]
	return tone(list[rng.randi() % list.size()], rng.randf_range(-0.08, 0.1))

func grass() -> Color:
	return tone({"spring": "#9cc46d", "summer": "#94b566", "autumn": "#b9a65a", "winter": "#a3b295"}[season]).lerp(tone("leaf"), 0.25)

func tree(pos: Vector3, size := 1.0) -> void:
	var s := size * rng.randf_range(0.85, 1.15)
	if rng.randf() < 0.24:
		fir(pos, s)
		return
	var c := leaf()
	put("cyl", pos, Vector3(0.09, 0.34, 0.09) * s, tone("wood2"))
	put("ball", pos + Vector3(0, 0.24 * s, 0), Vector3(0.58, 0.6, 0.58) * s, c, LEAF)
	put("ball", pos + Vector3(0.14, 0.2, 0.1) * s, Vector3(0.4, 0.4, 0.4) * s, c.darkened(0.07), LEAF)
	put("ball", pos + Vector3(-0.12, 0.42, -0.04) * s, Vector3(0.38, 0.4, 0.38) * s, c.lightened(0.08), LEAF)

func fir(pos: Vector3, s := 1.0) -> void:
	var c := tone("leaf", -0.22).lerp(Color("#3d6b58"), 0.4)
	put("cyl", pos, Vector3(0.08, 0.2, 0.08) * s, tone("wood2"))
	for i in 3:
		put("cone", pos + Vector3(0, 0.12 + i * 0.22, 0) * s, Vector3(0.56 - i * 0.13, 0.42, 0.56 - i * 0.13) * s, c.lightened(i * 0.05), LEAF)

func bush(pos: Vector3, s := 1.0) -> void:
	put("ball", pos - Vector3(0, 0.07 * s, 0), Vector3(0.3, 0.26, 0.3) * s, leaf().darkened(0.06), LEAF)

func lamp_post(pos: Vector3, turn := 0.0) -> void:
	var arm := Vector3(0.12, 0, 0).rotated(Vector3.UP, turn)
	put("cyl", pos, Vector3(0.03, 0.62, 0.03), tone("dark"))
	put("box", pos + arm * 0.5 + Vector3(0, 0.6, 0), Vector3(0.16, 0.02, 0.03), tone("dark"), PLAIN, 0.0, turn, 0.005)
	put("ball", pos + arm + Vector3(0, 0.54, 0), Vector3(0.08, 0.07, 0.08), Color("#fff2cf"), GLOW, 2.6)
	shine.append(_base * (pos + arm))


# --- Buildings. They look to +z before turning. ---------------------------------------------------

const WALLS := ["#f4ead8", "#f0d9b8", "#e8c4a8", "#d9e2dc", "#f2e2c4", "#e6d0c8", "#cfdde2", "wall"]
const ROOFS := ["accent", "brick", "#8d6e63", "#7d8a94", "accent2", "#c97b5a", "wood2"]

func pick(list: Array) -> Color:
	return tone(list[rng.randi() % list.size()], rng.randf_range(-0.05, 0.05))

## A small family house with a chimney, a door and something in the garden.
func house(pos: Vector3, turn := 0.0, big := 1.0, wall := Color.TRANSPARENT, roof := Color.TRANSPARENT) -> void:
	var keep := _base
	_base = keep * Transform3D(Basis(Vector3.UP, turn), pos)
	var w := rng.randf_range(0.86, 1.05) * big
	var d := rng.randf_range(0.7, 0.85) * big
	var h := (0.56 if rng.randf() < 0.45 else 0.86) * big
	if wall.a == 0.0: wall = pick(WALLS)
	if roof.a == 0.0: roof = pick(ROOFS)
	put("box", Vector3.ZERO, Vector3(w + 0.04, 0.06, d + 0.04), tone("concrete"))
	put("box", Vector3.ZERO, Vector3(w, h, d), wall, HOME, 0.3 * big)
	var rh := rng.randf_range(0.36, 0.5) * big
	if rng.randf() < 0.7:
		var along := rng.randf() < 0.6
		_gable(Vector3(0, h, 0), Vector3(w, rh, d), wall, roof, along)
		if not along:
			# A round window under the roof.
			for part in [[0.24, 0.02, Color("#fbf6ea")], [0.17, 0.035, tone("sky2").lerp(Color("#5b8296"), 0.82)]]:
				place("cyl", Transform3D(Basis(Vector3(1, 0, 0), PI / 2).scaled_local(Vector3(part[0] * big, part[1], part[0] * big)), Vector3(0, h + rh * 0.3, d * 0.5)), part[2])
	else:
		put("hip", Vector3(0, h - 0.01, 0), Vector3(w + 0.16 * big, rh, d + 0.16 * big), roof)
	put("box", Vector3(w * 0.24, h + rh * 0.2, -d * 0.2), Vector3(0.11, rh * 0.95, 0.11) * Vector3(big, 1, big), tone("brick"), PLAIN, 0.0, 0.0, 0.01)
	# Door with a step and a small roof.
	var x := rng.randf_range(-0.2, 0.2) * w
	put("box", Vector3(x, 0, d * 0.5), Vector3(0.17, 0.32, 0.03) * big, pick(["accent", "accent2", "wood2", "yellow"]), PLAIN, 0.0, 0.0, 0.01)
	put("box", Vector3(x, 0.35 * big, d * 0.5 + 0.05 * big), Vector3(0.28, 0.03, 0.16) * big, roof.lightened(0.1), PLAIN, 0.0, 0.0, 0.01)
	put("box", Vector3(x, 0, d * 0.5 + 0.09 * big), Vector3(0.24, 0.04, 0.14) * big, tone("concrete"), PLAIN, 0.0, 0.0, 0.01)
	_base = keep

## A roof with two sides, ends that match the wall, and eaves. along: the ridge runs along x.
func _gable(pos: Vector3, size: Vector3, wall: Color, roof: Color, along := true) -> void:
	var turn := PI / 2 if along else 0.0
	var wide := size.z if along else size.x
	var deep := size.x if along else size.z
	put("roof", pos - Vector3(0, 0.01, 0), Vector3(wide, size.y - 0.03, deep), wall, PLAIN, 0.0, turn)
	# Two slabs that lie on it and stick out a little.
	var slope := Vector2(wide * 0.5, size.y).length()
	var tilt := atan2(size.y, wide * 0.5)
	for side in [-1.0, 1.0]:
		var b := Basis(Vector3.UP, turn) * Basis(Vector3(0, 0, 1), -side * tilt)
		var mid := Basis(Vector3.UP, turn) * Vector3(side * (wide * 0.25 + 0.02), size.y * 0.5 + 0.005, 0)
		place("box", Transform3D(b.scaled_local(Vector3(slope + 0.12, 0.05, deep + 0.14)), pos + mid), roof if side > 0.0 else roof.darkened(0.05), PLAIN, 0.0, 0.015)

## A narrow house in a row, two to four floors, with a shop or a stoop.
func townhouse(pos: Vector3, turn: float, w: float, d := 0.95, floors := 0) -> void:
	var keep := _base
	_base = keep * Transform3D(Basis(Vector3.UP, turn), pos)
	if floors == 0: floors = rng.randi_range(2, 4)
	var h := floors * 0.42 + 0.12
	var wall := pick(["brick", "brick", "#c98e6b", "#e2c79f", "#b7685a", "#d8b48c", "wall2", "#9c7f8a"])
	put("box", Vector3.ZERO, Vector3(w, h, d), wall, SHOP if rng.randf() < 0.4 else HOME, 0.3)
	put("box", Vector3(0, h - 0.05, d * 0.5), Vector3(w, 0.07, 0.08), wall.lightened(0.25), PLAIN, 0.0, 0.0, 0.01)
	if rng.randf() < 0.6:
		_gable(Vector3(0, h, 0), Vector3(w, 0.42, d), wall, pick(ROOFS), true)
	else:
		put("box", Vector3(0, h, 0), Vector3(w - 0.1, 0.03, d - 0.1), tone("concrete2"), PLAIN, 0.0, 0.0, 0.01)
		put("box", Vector3(w * 0.2, h, -d * 0.2), Vector3(0.18, 0.2, 0.2), tone("concrete"), PLAIN, 0.0, 0.0, 0.01)
	put("box", Vector3(-w * 0.3, h, -d * 0.1), Vector3(0.12, 0.46, 0.14), wall.darkened(0.15), PLAIN, 0.0, 0.0, 0.01)
	if rng.randf() < 0.5:
		put("box", Vector3(0, 0.36, d * 0.5 + 0.07), Vector3(w * 0.8, 0.04, 0.2), pick(["accent", "accent2", "yellow", "plastic"]), RIBS, 0.12, 0.0, 0.01)
	_base = keep

const TOWERS := ["#dfe6ea", "#c8d6dc", "#e9dfcf", "#b9c7d0", "#d9cbb8", "#a9bcc6", "#e6d6c6"]

func tower(pos: Vector3, w: float, d: float, h: float, color := Color.TRANSPARENT, kind := -1) -> void:
	var keep := _base
	_base = keep * Transform3D(Basis.IDENTITY, pos)
	if color.a == 0.0: color = pick(TOWERS)
	if kind < 0: kind = GLASS if rng.randf() < 0.5 else GRID
	put("box", Vector3.ZERO, Vector3(w + 0.14, 0.34, d + 0.14), color.darkened(0.12), SHOP, 0.36)
	var steps := 1 if h < 2.4 else rng.randi_range(1, 3)
	var y := 0.3
	var sw := w
	var sd := d
	for i in steps:
		var part: float = (h - 0.3) * [[1.0], [0.68, 0.32], [0.55, 0.28, 0.17]][steps - 1][i]
		put("box", Vector3(0, y, 0), Vector3(sw, part, sd), color, kind, 0.27 if kind == GLASS else 0.3, 0.0, 0.05)
		y += part
		put("box", Vector3(0, y - 0.02, 0), Vector3(sw + 0.05, 0.06, sd + 0.05), color.lightened(0.18), PLAIN, 0.0, 0.0, 0.015)
		if i < steps - 1:
			sw *= 0.76
			sd *= 0.76
	y += 0.03
	match rng.randi() % 4:
		0:
			put("cyl", Vector3(sw * 0.2, y, 0), Vector3(0.03, 0.7, 0.03), tone("metal"))
			put("ball", Vector3(sw * 0.2, y + 0.68, 0), Vector3(0.07, 0.07, 0.07), Color("#ff5a48"), GLOW, 3.0)
		1:
			# A water tank on legs.
			put("cyl", Vector3(0, y + 0.1, 0), Vector3(0.34, 0.3, 0.34), tone("wood"))
			put("cone", Vector3(0, y + 0.4, 0), Vector3(0.4, 0.16, 0.4), tone("wood2"))
		2:
			for i in 3: tree(Vector3((i - 1) * sw * 0.28, y, (i % 2 - 0.5) * sd * 0.4), 0.45)
	for i in 2:
		put("box", Vector3((i - 0.5) * sw * 0.5, y, sd * 0.24), Vector3(0.2, 0.12, 0.16), tone("metal"), RIBS, 0.05, 0.0, 0.01)
	_base = keep

## A long hall. saw: a roof like the teeth of a saw.
func hall(pos: Vector3, turn: float, w: float, d: float, h: float, color := Color.TRANSPARENT, saw := false) -> void:
	var keep := _base
	_base = keep * Transform3D(Basis(Vector3.UP, turn), pos)
	if color.a == 0.0: color = pick(["#b9c2c4", "#c9b79c", "#a8b8b0", "brick", "#d2c8b8", "metal"])
	var roof := color.darkened(0.2).lerp(tone("metal"), 0.4)
	put("box", Vector3.ZERO, Vector3(w, h, d), color, RIBS, 0.12)
	if saw:
		var n := maxi(2, int(w / 0.8))
		for i in n:
			var x := -w * 0.5 + w * (i + 0.5) / n
			put("shed", Vector3(x, h - 0.01, 0), Vector3(w / n, 0.3, d), roof.lightened(0.1))
	else:
		_gable(Vector3(0, h, 0), Vector3(w, 0.3, d), color, roof, true)
	# Doors, big enough for a truck.
	for i in maxi(1, int(w / 1.1)):
		var x := -w * 0.5 + 0.6 + i * 1.05
		if x + 0.3 > w * 0.5: break
		put("box", Vector3(x, 0, d * 0.5), Vector3(0.5, minf(h * 0.7, 0.5), 0.03), color.lightened(0.35), RIBS, 0.07, 0.0, 0.01)
	_base = keep

func containers(pos: Vector3, columns: int, high := 3) -> void:
	for i in columns:
		for y in rng.randi_range(1, high):
			put("box", pos + Vector3(0, y * 0.26, i * 0.3), Vector3(0.95, 0.25, 0.26), pick(["accent", "accent2", "yellow", "#4f7f8c", "#b5524a", "#7a8f5a", "plastic"]), RIBS, 0.07, 0.0, 0.01)

func turbine_pole(pos: Vector3, high := 2.4) -> void:
	put("cyl", pos, Vector3(0.12, high, 0.12), tone("plastic"))
	put("box", pos + Vector3(0, high - 0.04, 0.02), Vector3(0.13, 0.13, 0.28), tone("plastic"))

func cow(pos: Vector3, turn: float) -> void:
	var keep := _base
	_base = keep * Transform3D(Basis(Vector3.UP, turn), pos)
	put("box", Vector3(0, 0.07, 0), Vector3(0.13, 0.13, 0.24), Color("#f6f1e8"), PLAIN, 0.0, 0.0, 0.04)
	put("box", Vector3(0.02, 0.1, 0.02), Vector3(0.12, 0.105, 0.1), Color("#4a3f3a"), PLAIN, 0.0, 0.0, 0.03)
	put("box", Vector3(0, 0.13, 0.15), Vector3(0.08, 0.09, 0.1), Color("#f6f1e8"), PLAIN, 0.0, 0.0, 0.03)
	for x in [-0.04, 0.04]:
		for z in [-0.08, 0.08]: put("box", Vector3(x, 0, z), Vector3(0.025, 0.1, 0.025), Color("#4a3f3a"), PLAIN, 0.0, 0.0, 0.0)
	_base = keep

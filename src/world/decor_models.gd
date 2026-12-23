extends RefCounted
## What every piece of decor looks like. Fronts face +z. Parts that move are put in place by decor.gd.
## Boards, metal and cloth come from the kit; round and colorful things from sculpt.gd. Both end up in
## one mesh each, so a full bookshelf is two objects.

const Kit := preload("res://src/world/kit.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const Figure := preload("res://src/world/person_model.gd")
const GLOW := preload("res://shaders/decor_glow.gdshader")
const WATER := preload("res://shaders/decor_water.gdshader")

## The parts of a model that stay still. on: has power.
static func still(k: Kit, type: String, on := true) -> Node3D:
	var key := "decor|%s|%s" % [type, on]
	if not k._models.has(key):
		var n := Node3D.new()
		var s := Sculpt.new()
		var more := []             # [mesh, material], for what does not fit into the other two
		_build(k, type, n, s, on, more)
		k.flatten(n)
		var list := [[(n.get_child(0) as MeshInstance3D).mesh, null], [s.mesh(), paint(k)]]
		k._models[key] = (list + more).filter(func(m): return m[0].get_surface_count() > 0)
		n.free()
	var out := Node3D.new()
	for m in k._models[key]:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.material_override = m[1]
		if m[1] is ShaderMaterial and m[1].shader in [GLOW, WATER, Kit.LED]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mi)
	return out

static func paint(k: Kit) -> Material:
	if not k._materials.has("paint"): k._materials["paint"] = Figure.paint(k)
	return k._materials["paint"]

## Something that shines. mode is explained in the shader.
static func glow(k: Kit, mode: int, bg: Color, ink: Color, extra := Color.WHITE, energy := 1.0, span := Vector2(0, 1)) -> Material:
	var key := "glow|%d|%s|%s|%s|%.2f|%s" % [mode, bg, ink, extra, energy, span]
	if not k._materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = GLOW
		for p in [["mode", mode], ["bg", bg], ["ink", ink], ["extra", extra], ["energy", energy], ["span", span]]: m.set_shader_parameter(p[0], p[1])
		k._materials[key] = m
	return k._materials[key]

static func water(k: Kit, mode: int, color: Color, shine: float, reach := 0.9) -> Material:
	var key := "water|%d|%s|%.2f|%.2f" % [mode, color, shine, reach]
	if not k._materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = WATER
		for p in [["mode", mode], ["color", color], ["glow", shine], ["reach", reach]]: m.set_shader_parameter(p[0], p[1])
		k._materials[key] = m
	return k._materials[key]

static func _build(k: Kit, type: String, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	match type:
		"big_plant": _big_plant(k, s)
		"floor_lamp": _floor_lamp(k, n, s, on, more)
		"beanbag": _beanbag(k, s)
		"cat_tree": _cat_tree(k, n, s)
		"bookshelf": _bookshelf(k, n, s)
		"robot_vacuum": _robot_house(k, n, s, on)
		"robot": _robot(k, s)
		"robot_lights": k.cyl(n, 0.052, 0.006, Vector3(0, 0.094, -0.03), k.led("led_ok", 0)) if on else k.cyl(n, 0.052, 0.006, Vector3(0, 0.094, -0.03), k.surface("dark"))
		"telescope": _telescope(k, s)
		"record_player": _record_player(k, n, s, on)
		"record": _record(k, s)
		"tonearm": _tonearm(s)
		"note": _note(k, s)
		"whiteboard": _whiteboard(k, n, s)
		"mini_fridge": _mini_fridge(k, n, s, on)
		"fridge_door": _fridge_door(k, s)
		"fish_tank": _fish_tank(k, n, s, on, more)
		"fish_a", "fish_b", "fish_c": _fish(k, s, type)
		"bubble": s.ball(Vector3.ZERO, Vector3.ONE * 0.014, Color("#e8fbff", 0.1))
		"arcade": _arcade(k, n, s, on)
		"coffee_corner": _coffee_corner(k, n, s, on)
		"puff": s.ball(Vector3.ZERO, Vector3.ONE * 0.05, Color("#fffaf0"))
		"sofa": _sofa(k, n, s)
		"ping_pong": _ping_pong(k, n, s)
		"paddles": _paddles(k, s)
		"ball": s.ball(Vector3.ZERO, Vector3.ONE * 0.026, Color("#fff6e0"))
		"neon_sign": _neon_sign(k, n, s, on, more)
		"neon_cursor": _neon_cursor(k, on, more)
		"vending": _vending(k, n, s, on, more)
		"lounge": _lounge(k, n, s)
		"rubber_duck": _duck_tub(k, n, s, more)
		"duck": _duck(s)
		"indoor_tree": _indoor_tree(k, n, s)
		"fallen_leaf": s.ball(Vector3.ZERO, Vector3(0.035, 0.008, 0.055), k.color("leaf").lightened(0.15))
		"fountain": _fountain(k, n, s, on, more)
		"statue": _statue(k, n, s)
		"statue_laptop": _bronze_laptop(s)
		_: load("res://src/world/pieces.gd").build(k, type, n, s, on, more)       # everything that is only there to look good


# --- Shapes ---------------------------------------------------------------------------------------

## A thin sheet through rows of points, visible from both sides. Good for leaves and blankets.
static func _sheet(s: Sculpt, rows: Array, color: Color, at := Transform3D.IDENTITY) -> void:
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var wide: int = rows[0].size()
	for side in [1.0, -1.0]:
		var start := points.size()
		for r in rows.size():
			for c in wide:
				var across: Vector3 = rows[r][mini(c + 1, wide - 1)] - rows[r][maxi(c - 1, 0)]
				var along: Vector3 = rows[mini(r + 1, rows.size() - 1)][c] - rows[maxi(r - 1, 0)][c]
				points.append(rows[r][c])
				norms.append(across.cross(along).normalized() * side)
		for r in rows.size() - 1:
			for c in wide - 1:
				var a := start + r * wide + c
				if side > 0.0: idx.append_array([a, a + wide, a + 1, a + 1, a + wide, a + wide + 1])
				else: idx.append_array([a, a + 1, a + wide, a + 1, a + wide + 1, a + wide])
	s.add([points, norms, idx], at, color)

## A big leaf with cuts on both sides, like a monstera. Starts at the origin, grows along +z, hangs at the tip.
static func _leaf(s: Sculpt, at: Transform3D, long: float, wide: float, color: Color, cuts := 4, droop := 0.35) -> void:
	for half in [-1.0, 1.0]:
		var rows := []
		for r in 25:
			var t := r / 24.0
			var w := wide * 0.5 * pow(sin(PI * pow(t, 0.68)), 0.7)
			if t > 0.2 and t < 0.92 and fposmod(t * cuts * 1.35, 1.0) > 0.72: w *= 0.5
			var mid := Vector3(0, -droop * long * t * t + 0.12 * long * sin(t * PI), long * (t - 0.12 * sin(t * PI)))
			var edge := mid + Vector3(half * w, w * 0.32 - droop * w * 0.25, w * 0.18)
			rows.append([mid, edge] if half > 0.0 else [edge, mid])
		_sheet(s, rows, color if half > 0.0 else color.lightened(0.06), at)
	s.wire(range(6).map(func(i): return at * Vector3(0, -droop * long * pow(i / 5.0, 2) + 0.12 * long * sin(i / 5.0 * PI) + 0.004, long * (i / 5.0 - 0.12 * sin(i / 5.0 * PI)))), 0.006, color.lightened(0.22))

## A small bush of simple leaves, for pots on shelves and tables.
static func _sprig(s: Sculpt, at: Vector3, size: float, color: Color, count := 9) -> void:
	for i in count:
		var a := i * 2.4
		var out := 0.35 + 0.65 * float((i * 4) % count) / count
		var dir := Vector3(cos(a) * out, 1.15 - out * 0.7, sin(a) * out).normalized()
		s.ball(at + dir * size * 0.55, Vector3(0.2, 0.62, 0.1) * size, color.darkened(0.12) if i % 3 == 0 else color.lightened(0.05 * (i % 2)), Basis(Quaternion(Vector3.UP, dir)).get_euler())

static func _pot(s: Sculpt, at: Vector3, radius: float, high: float, color: Color) -> void:
	s.lathe([Vector2(0, 0), Vector2(radius * 0.7, 0), Vector2(radius * 0.86, high * 0.4), Vector2(radius, high * 0.86), Vector2(radius * 1.04, high), Vector2(radius * 0.9, high), Vector2(radius * 0.86, high * 0.88), Vector2(0, high * 0.88)], color, Transform3D(Basis(), at))

static func _mug(s: Sculpt, at: Vector3, color: Color, coffee := true) -> void:
	s.lathe([Vector2(0, 0), Vector2(0.027, 0), Vector2(0.034, 0.012), Vector2(0.035, 0.06), Vector2(0.034, 0.068), Vector2(0.028, 0.066), Vector2(0.027, 0.054), Vector2(0, 0.054)], color, Transform3D(Basis(), at))
	s.wire([at + Vector3(0.032, 0.054, 0), at + Vector3(0.054, 0.047, 0), at + Vector3(0.054, 0.024, 0), at + Vector3(0.033, 0.016, 0)], 0.0065, color)
	if coffee: s.ball(at + Vector3(0, 0.055, 0), Vector3(0.027, 0.004, 0.027), Color("#5b3a28"))

## A board cut along an outline of (depth, height) points. thick goes sideways, x is its middle.
static func _board(n: Node3D, outline: PackedVector2Array, thick: float, x: float, mat: Material) -> void:
	var area := 0.0
	for i in outline.size(): area += outline[i].cross(outline[(i + 1) % outline.size()])
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()
	var tris := Geometry2D.triangulate_polygon(outline)
	for side in [1.0, -1.0]:
		var start := v.size()
		for p in outline:
			v.append(Vector3(x + side * thick * 0.5, p.y, p.x))
			nor.append(Vector3(side, 0, 0))
		for t in range(0, tris.size(), 3):
			var a := v[start + tris[t]]
			var flip: bool = ((v[start + tris[t + 2]] - a).cross(v[start + tris[t + 1]] - a)).x * side < 0.0
			idx.append_array([start + tris[t], start + tris[t + (2 if flip else 1)], start + tris[t + (1 if flip else 2)]])
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		var out := Vector2(q.y - p.y, p.x - q.x).normalized() * signf(area)
		var start := v.size()
		for e in [[p, -0.5], [p, 0.5], [q, -0.5], [q, 0.5]]:
			v.append(Vector3(x + e[1] * thick, e[0].y, e[0].x))
			nor.append(Vector3(0, out.y, out.x))
		var flip := (v[start + 2] - v[start]).cross(v[start + 1] - v[start]).dot(nor[start]) < 0.0
		idx.append_array([start, start + 2, start + 1, start + 1, start + 2, start + 3] if flip else [start, start + 1, start + 2, start + 1, start + 3, start + 2])
	var uv := PackedVector2Array()
	uv.resize(v.size())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var mi := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = mesh
	mi.material_override = mat
	n.add_child(mi)

static func _group(n: Node3D, at: Vector3, turn := Vector3.ZERO) -> Node3D:
	var g := Node3D.new()
	g.position = at
	g.rotation = turn
	n.add_child(g)
	return g

## Books side by side. The colors follow the room.
static func _books(k: Kit, n: Node3D, at: Vector3, wide: float, high: float, seed_value: int, deep := 0.2) -> void:
	var keys := ["accent", "fabric", "yellow", "accent2", "paper", "leaf", "fabric2", "wood2"]
	var x := 0.0
	var i := seed_value
	while x < wide - 0.05:
		i += 1
		var t := 0.034 + 0.014 * float((i * 5) % 4)
		var h := high * (0.74 + 0.26 * float((i * 7) % 5) / 4.0)
		var tone: String = keys[(i * 5 + seed_value) % keys.size()]
		if x + t > wide: break
		k.box(n, Vector3(t, h, deep), at + Vector3(x + t * 0.5, 0, -0.012 * float(i % 3)), k.surface(tone), 0.005)
		k.box(n, Vector3(t + 0.001, h * 0.07, deep), at + Vector3(x + t * 0.5, h * (0.16 if i % 2 else 0.76), 0.002 - 0.012 * float(i % 3)), k.surface("paper" if tone != "paper" else "accent"), 0.0)
		x += t + 0.002


# --- Bedroom --------------------------------------------------------------------------------------

static func _big_plant(k: Kit, s: Sculpt) -> void:
	var wood := k.color("wood2")
	for i in 4:
		var a := i * PI / 2 + PI / 4
		var d := Vector3(cos(a), 0, sin(a))
		s.limb(d * 0.265 + Vector3(0, 0.012, 0), d * 0.235 + Vector3(0, 0.3, 0), 0.016, 0.02, wood)
		s.limb(d * 0.245 + Vector3(0, 0.13, 0), Vector3(0, 0.13, 0), 0.014, 0.014, wood)
	var tone := k.color("plastic")
	s.lathe([Vector2(0, 0.14), Vector2(0.15, 0.142), Vector2(0.185, 0.17), Vector2(0.225, 0.33), Vector2(0.236, 0.41), Vector2(0.23, 0.425), Vector2(0.212, 0.42), Vector2(0.205, 0.4), Vector2(0, 0.4)], tone)
	s.lathe([Vector2(0.199, 0.225), Vector2(0.206, 0.226), Vector2(0.2235, 0.3), Vector2(0.215, 0.301)], k.color("accent"))
	s.lathe([Vector2(0.218, 0.322), Vector2(0.2265, 0.323), Vector2(0.23, 0.342), Vector2(0.22, 0.343)], k.color("yellow"))
	s.ball(Vector3(0, 0.398, 0), Vector3(0.205, 0.02, 0.205), k.color("soil"))
	var leaf := k.color("leaf")
	# [way around, height of the stem, how far out, size]
	for l in [[0.5, 0.95, 0.05, 1.15], [2.3, 0.88, 0.07, 1.0], [3.9, 0.9, 0.06, 1.05], [5.3, 0.82, 0.08, 1.05], [1.35, 0.68, 0.12, 0.95], [3.1, 0.66, 0.12, 0.85], [4.6, 0.64, 0.13, 0.95], [6.0, 0.62, 0.12, 0.9], [0.0, 1.06, 0.02, 0.7]]:
		var dir := Vector3(sin(l[0]), 0, cos(l[0]))
		var top: Vector3 = dir * l[2] + Vector3(0, l[1], 0)
		s.wire([dir * 0.02 + Vector3(0, 0.4, 0), dir * l[2] * 0.35 + Vector3(0, lerpf(0.4, l[1], 0.55), 0), top], 0.011, leaf.darkened(0.2))
		var tone_l := leaf.darkened(0.14) if l[1] < 0.7 else (leaf.lightened(0.12) if l[1] > 1.0 else leaf)
		_leaf(s, Transform3D(Basis(Vector3.UP, l[0]) * Basis(Vector3.RIGHT, -0.3 if l[1] > 0.8 else 0.0), top), 0.36 * l[3], 0.33 * l[3], tone_l)

static func _floor_lamp(k: Kit, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	var brass := k.color("yellow").darkened(0.15)
	s.lathe([Vector2(0, 0), Vector2(0.19, 0), Vector2(0.2, 0.014), Vector2(0.18, 0.034), Vector2(0.03, 0.05), Vector2(0.018, 0.09)], k.color("dark"))
	s.limb(Vector3(0, 0.04, 0), Vector3(0, 1.16, 0), 0.015, 0.013, brass)
	# A little table halfway up, with tonight's book and tea.
	k.cyl(n, 0.2, 0.028, Vector3(0, 0.53, 0), k.surface("wood"))
	s.lathe([Vector2(0.196, 0.55), Vector2(0.208, 0.55), Vector2(0.21, 0.578), Vector2(0.2, 0.58)], k.color("wood2"))
	s.lathe([Vector2(0.03, 0.47), Vector2(0.05, 0.53)], brass)
	s.box(Vector3(-0.08, 0.572, 0.05), Vector3(0.13, 0.028, 0.18), k.color("accent"), Vector3(0, 0.35, 0), 0.006)
	s.box(Vector3(-0.077, 0.597, 0.055), Vector3(0.12, 0.022, 0.16), k.color("fabric"), Vector3(0, 0.12, 0), 0.006)
	_mug(s, Vector3(0.09, 0.558, 0.075), k.color("plastic"))
	# The shade, open below, with a pull cord.
	var shade := Sculpt.new()
	shade.lathe([Vector2(0.25, 1.1), Vector2(0.253, 1.105), Vector2(0.176, 1.385), Vector2(0.172, 1.39), Vector2(0.0, 1.38)], Color.WHITE)
	var shade_mat := glow(k, 1, Color("#e88b3c"), Color("#fff0c4"), Color.WHITE, 1.12, Vector2(1.1, 1.39)) if on else k.surface("fabric2", "", 8)
	more.append([shade.mesh(), shade_mat])
	for r in [[0.2535, 1.1], [0.177, 1.38]]:
		s.wire(range(20).map(func(i): return Vector3(cos(i * TAU / 20) * r[0], r[1], sin(i * TAU / 20) * r[0])), 0.008, k.color("accent"), true)
	s.ball(Vector3(0, 1.16, 0), Vector3(0.05, 0.06, 0.05), Color("#fff3d0"))
	s.limb(Vector3(0.1, 1.12, 0.06), Vector3(0.1, 0.95, 0.06), 0.004, 0.004, brass)
	s.ball(Vector3(0.1, 0.94, 0.06), Vector3(0.014, 0.018, 0.014), brass)

## A pear-shaped bag with a dent where people sit.
static func _beanbag(k: Kit, s: Sculpt) -> void:
	var place := func(d: Vector3) -> Vector3:
		var around := atan2(d.x, d.z)
		var fold := 1.0 + 0.018 * sin(around * 9.0) * smoothstep(0.3, -0.4, d.y) + 0.012 * sin(around * 5.0 + 1.0)
		var p := Vector3(d.x * 0.445 * fold, d.y * 0.24 + 0.2, d.z * 0.43 * fold)
		var up := smoothstep(-0.1, 0.9, d.y)
		p.y += 0.26 * smoothstep(0.25, -0.75, d.z) * up
		p.z -= 0.05 * smoothstep(0.2, -0.8, d.z) * up
		p.y -= 0.17 * exp(-(p.x * p.x * 1.1 + (p.z - 0.1) * (p.z - 0.1)) * 17.0) * smoothstep(0.0, 0.5, d.y)
		p.y = maxf(p.y, 0.004 + 0.02 * smoothstep(0.75, 1.0, Vector2(d.x, d.z).length()))
		return p
	var tone := k.color("accent")
	s.add(Sculpt.grid(48, 26, place), Transform3D.IDENTITY, tone)
	# Seams run over the bag, piping around the seat.
	for i in 6:
		var a := i * TAU / 6.0 + 0.52
		s.wire(range(15).map(func(j): return (place.call(Vector3(sin(a) * cos(-0.55 + j * 0.14), sin(-0.55 + j * 0.14), cos(a) * cos(-0.55 + j * 0.14))) as Vector3) * Vector3(1.004, 1.004, 1.004)), 0.0075, tone.darkened(0.2))
	s.wire([Vector3(-0.05, 0.6, -0.3), Vector3(-0.035, 0.655, -0.315), Vector3(0.035, 0.655, -0.315), Vector3(0.05, 0.6, -0.3)], 0.013, tone.darkened(0.25))
	# A patch on the back. It has seen some naps.
	var patch := func(u: float, v: float, out: float) -> Vector3:
		var way := Vector3(sin(0.95 + u) * cos(0.62 + v), sin(0.62 + v), cos(0.95 + u) * cos(0.62 + v))
		return (place.call(way) as Vector3) + way * out
	_sheet(s, range(7).map(func(r): return range(7).map(func(c): return patch.call(c * 0.085 - 0.255, r * 0.075 - 0.225, 0.008))), k.color("yellow"))
	for i in 12:
		var a := i * TAU / 12.0 + 0.13
		var u := clampf(cos(a) * 1.5, -1.0, 1.0)
		var v := clampf(sin(a) * 1.5, -1.0, 1.0)
		s.limb(patch.call(u * 0.215, v * 0.19, 0.01), patch.call(u * 0.29, v * 0.26, 0.008), 0.006, 0.006, k.color("fabric2"))

const PERCH := Vector3(-0.13, 1.18, -0.12)      ## the bed on top of the cat tree
const DECK := Vector3(0.24, 0.74, 0.12)         ## the lower platform

static func _cat_tree(k: Kit, n: Node3D, s: Sculpt) -> void:
	var carpet := k.surface("fabric2", "", 8)
	k.box(n, Vector3(0.88, 0.05, 0.84), Vector3(0, 0, 0), k.surface("wood2"), 0.02)
	k.box(n, Vector3(0.84, 0.03, 0.8), Vector3(0, 0.04, 0), carpet, 0.015)
	# Posts wrapped in rope.
	var rope := Color("#cfa877")
	for p in [[PERCH.x, PERCH.z, 0.42, 1.12], [DECK.x, DECK.z, 0.06, 0.7]]:
		s.lathe([Vector2(0.05, p[2]), Vector2(0.052, p[2] + 0.01), Vector2(0.052, p[3] - 0.01), Vector2(0.05, p[3])], rope, Transform3D(Basis(), Vector3(p[0], 0, p[1])), 1.0, rope.darkened(0.16), 0.022)
	# The house with a round door and a felt roof.
	k.box(n, Vector3(0.5, 0.36, 0.46), Vector3(-0.14, 0.06, -0.12), k.surface("accent2", "", 8), 0.05)
	k.box(n, Vector3(0.54, 0.035, 0.5), Vector3(-0.14, 0.41, -0.12), carpet, 0.015)
	var ring := k.cyl(n, 0.142, 0.02, Vector3(-0.14, 0.24, 0.105), carpet)
	ring.rotation.x = PI / 2
	var hole := k.cyl(n, 0.115, 0.024, Vector3(-0.14, 0.24, 0.106), k.surface("darker"))
	hole.rotation.x = PI / 2
	for side in [-1, 1]:        # ears on the door frame
		s.ball(Vector3(-0.14 + side * 0.105, 0.365, 0.112), Vector3(0.036, 0.052, 0.012), k.color("fabric2"), Vector3(0, 0, -side * 0.6), 2.0)
	# Lower deck with a rim, top bed with a fluffy edge.
	k.cyl(n, 0.215, 0.04, DECK - Vector3(0, 0.04, 0), carpet)
	s.wire(range(24).map(func(i): return DECK + Vector3(cos(i * TAU / 24) * 0.205, 0.0, sin(i * TAU / 24) * 0.205)), 0.022, k.color("accent"), true)
	s.lathe([Vector2(0, -0.075), Vector2(0.2, -0.07), Vector2(0.27, -0.02), Vector2(0.282, 0.05), Vector2(0.262, 0.085), Vector2(0.232, 0.07), Vector2(0.21, 0.02), Vector2(0.0, 0.0)], k.color("accent2"), Transform3D(Basis(), PERCH))
	for i in 16:
		var a := i * TAU / 16.0
		s.ball(PERCH + Vector3(cos(a) * 0.262, 0.075, sin(a) * 0.262), Vector3(0.058, 0.042, 0.042), k.color("fabric2").darkened(0.03 * (i % 2)), Vector3(0, -a + PI / 2, 0))
	# A ball on the base.
	s.ball(Vector3(0.3, 0.11, -0.28), Vector3.ONE * 0.05, k.color("yellow"))
	s.wire(range(12).map(func(i): return Vector3(0.3 + cos(i * TAU / 12) * 0.05, 0.11 + sin(i * TAU / 12) * 0.03, -0.28 + sin(i * TAU / 12) * 0.04)), 0.005, k.color("accent"), true)

static func _bookshelf(k: Kit, n: Node3D, s: Sculpt) -> void:
	var wood := k.surface("wood")
	var side := k.surface("wood2")
	var z := -0.18
	for x in [-0.44, 0.44]:
		k.box(n, Vector3(0.04, 1.5, 0.3), Vector3(x, 0.04, z), wood, 0.012)
	k.box(n, Vector3(0.88, 1.46, 0.02), Vector3(0, 0.05, z - 0.14), side, 0.004)
	for y in [0.06, 0.43, 0.8, 1.14, 1.5]:
		k.box(n, Vector3(0.92 if y > 1.4 else 0.86, 0.035, 0.31), Vector3(0, y, z), wood, 0.01)
	for x in [-0.36, 0.36]:
		for dz in [-0.1, 0.1]: s.limb(Vector3(x, 0.07, z + dz), Vector3(x * 1.06, 0.012, z + dz * 1.15), 0.024, 0.016, k.color("wood2"))
	var front := z + 0.03
	# Four shelves: big books, a globe, a rocket and a jungle.
	_books(k, n, Vector3(-0.41, 0.095, front), 0.52, 0.29, 3)
	for i in 3: k.box(n, Vector3(0.2, 0.045, 0.17), Vector3(0.27, 0.095 + i * 0.045, front), k.surface(["accent2", "paper", "accent"][i]), 0.006)
	_mug(s, Vector3(0.26, 0.23, front), k.color("yellow"), false)
	_books(k, n, Vector3(-0.12, 0.465, front), 0.53, 0.28, 8)
	var globe := Vector3(-0.28, 0.6, front + 0.02)
	s.ball(globe + Vector3(0, 0.03, 0), Vector3.ONE * 0.085, k.color("fabric"), Vector3.ZERO, 2.0, true)
	for land in [[0.2, 0.4, 0.5], [0.9, -0.1, 0.42], [-0.7, 0.15, 0.55], [0.35, -0.5, 0.35]]:
		s.ball(globe + Vector3(0, 0.03, 0) + Vector3(sin(land[0]) * cos(land[1]), sin(land[1]), cos(land[0]) * cos(land[1])) * 0.068, Vector3.ONE * 0.085 * land[2] * 0.62, k.color("leaf"))
	s.wire(range(9).map(func(i): return globe + Vector3(cos(-1.9 + i * 0.42) * 0.1, 0.03 + sin(-1.9 + i * 0.42) * 0.1, 0)), 0.007, k.color("yellow"))
	s.lathe([Vector2(0, -0.1), Vector2(0.06, -0.1), Vector2(0.055, -0.085), Vector2(0.012, -0.078), Vector2(0.01, -0.05)], k.color("yellow"), Transform3D(Basis(), globe))
	_books(k, n, Vector3(-0.41, 0.835, front), 0.34, 0.24, 14)
	var leaning := _group(n, Vector3(-0.045, 0.836, front), Vector3(0, 0, 0.24))
	k.box(leaning, Vector3(0.04, 0.24, 0.19), Vector3(0.02, 0, 0), k.surface("yellow"), 0.005)
	# Rocket.
	s.lathe([Vector2(0, 0.02), Vector2(0.03, 0.02), Vector2(0.044, 0.07), Vector2(0.04, 0.14), Vector2(0.0, 0.22)], k.color("plastic"), Transform3D(Basis(), Vector3(0.2, 0.84, front)))
	s.lathe([Vector2(0.032, 0.158), Vector2(0.034, 0.16), Vector2(0.0, 0.226)], k.color("accent"), Transform3D(Basis(), Vector3(0.2, 0.84, front)))
	s.ball(Vector3(0.2, 0.95, front + 0.04), Vector3(0.016, 0.016, 0.008), k.color("fabric"))
	for i in 3: s.ball(Vector3(0.2 + sin(i * TAU / 3) * 0.045, 0.865, front + cos(i * TAU / 3) * 0.045), Vector3(0.012, 0.036, 0.024), k.color("accent"), Vector3(0, i * TAU / 3, 0))
	s.box(Vector3(0.34, 0.92, front), Vector3(0.09, 0.12, 0.09), k.color("accent2"), Vector3(0, 0.4, 0), 0.012)
	_books(k, n, Vector3(0.02, 1.175, front), 0.39, 0.23, 21)
	_pot(s, Vector3(-0.27, 1.178, front + 0.01), 0.07, 0.1, k.color("accent"))
	_sprig(s, Vector3(-0.27, 1.26, front + 0.01), 0.16, k.color("leaf"))
	# On top: a trailing plant and a box.
	_pot(s, Vector3(0.27, 1.533, z), 0.085, 0.11, k.color("fabric2"))
	_sprig(s, Vector3(0.27, 1.63, z), 0.17, k.color("leaf"), 11)
	for v in [[0.2, 0.42, 7], [0.33, 0.6, 10]]:
		for i in int(v[2]):
			s.ball(Vector3(v[0] + 0.02 * sin(i * 1.9), 1.6 - i * 0.052, z + 0.12 + minf(i, 2) * 0.03), Vector3(0.03, 0.034, 0.014), k.color("leaf").lightened(0.06 * (i % 2)), Vector3(0.2, 0, 0.6 if i % 2 else -0.6))
	k.box(n, Vector3(0.28, 0.15, 0.22), Vector3(-0.2, 1.535, z), k.surface("accent2"), 0.02)
	k.box(n, Vector3(0.1, 0.05, 0.006), Vector3(-0.2, 1.585, z + 0.11), k.surface("paper"), 0.0)
	# Books that did not make it back.
	for i in 3: s.box(Vector3(0.24 + 0.02 * i, 0.028 + i * 0.046, 0.22), Vector3(0.24 - i * 0.02, 0.042, 0.18), k.color(["fabric", "yellow", "accent"][i]), Vector3(0, 0.25 * i - 0.2, 0), 0.008)

const DOCK := Vector3(0, 0.022, -0.02)          ## where the robot sleeps

## A tiny garage. The robot is called Dusty.
static func _robot_house(k: Kit, n: Node3D, s: Sculpt, on: bool) -> void:
	k.box(n, Vector3(0.62, 0.02, 0.84), Vector3(0, 0, 0.02), k.surface("dark"), 0.01)
	for i in 2: k.box(n, Vector3(0.05, 0.004, 0.1), Vector3(0, 0.02, 0.24 + i * 0.14), k.surface("yellow"), 0.0)
	for x in [-0.27, 0.27]:
		k.box(n, Vector3(0.035, 0.235, 0.54), Vector3(x, 0.02, -0.12), k.surface("plastic"), 0.008)
	k.box(n, Vector3(0.55, 0.24, 0.03), Vector3(0, 0.02, -0.38), k.surface("plastic"), 0.006)
	# Front with an opening, gable and roof.
	k.box(n, Vector3(0.56, 0.05, 0.035), Vector3(0, 0.21, 0.145), k.surface("plastic"), 0.008)
	_gable(n, k.surface("plastic"), 0.145)
	_gable(n, k.surface("plastic"), -0.38)
	for side in [-1, 1]:
		var half := _group(n, Vector3(0, 0.476, -0.12), Vector3(0, 0, -side * 0.62))
		for i in 4: k.box(half, Vector3(0.108, 0.026, 0.68), Vector3(side * (0.05 + i * 0.098), -0.012 - 0.004 * i, 0), k.surface("accent"), 0.01)
	s.limb(Vector3(0, 0.485, -0.455), Vector3(0, 0.485, 0.215), 0.018, 0.018, k.color("accent").darkened(0.15))
	k.box(n, Vector3(0.24, 0.085, 0.018), Vector3(0, 0.255, 0.165), k.surface("wood"), 0.008)
	k.text(n, "DUSTY", Vector3(0, 0.297, 0.178), 0.075, k.surface("darker"))
	s.ball(Vector3(0, 0.385, 0.16), Vector3(0.026, 0.026, 0.012), k.color("fabric"))
	# Charging contacts, a lamp and a mailbox.
	k.quad(n, Vector2(0.1, 0.03), Vector3(0, 0.12, -0.372), k.led("led_ok", 0) if on else k.surface("darker"))
	s.limb(Vector3(0.36, 0, 0.22), Vector3(0.36, 0.2, 0.22), 0.014, 0.014, k.color("wood2"))
	s.box(Vector3(0.36, 0.235, 0.22), Vector3(0.1, 0.085, 0.15), k.color("accent2"), Vector3.ZERO, 0.03)
	s.box(Vector3(0.417, 0.268, 0.2), Vector3(0.012, 0.07, 0.03), k.color("accent"), Vector3.ZERO, 0.004)
	_pot(s, Vector3(-0.37, 0.0, 0.2), 0.06, 0.08, k.color("yellow"))
	_sprig(s, Vector3(-0.37, 0.065, 0.2), 0.13, k.color("leaf"), 8)

static func _gable(n: Node3D, mat: Material, z: float) -> void:
	var g := _group(n, Vector3(0, 0, z), Vector3(0, -PI / 2, 0))
	_board(g, PackedVector2Array([Vector2(-0.275, 0.25), Vector2(0.275, 0.25), Vector2(0, 0.452)]), 0.03, 0.0, mat)

static func _robot(k: Kit, s: Sculpt) -> void:
	s.lathe([Vector2(0, 0.012), Vector2(0.155, 0.014), Vector2(0.176, 0.026), Vector2(0.18, 0.06), Vector2(0.168, 0.084), Vector2(0.14, 0.092), Vector2(0, 0.096)], k.color("plastic"))
	s.lathe([Vector2(0.17, 0.022), Vector2(0.186, 0.026), Vector2(0.188, 0.054), Vector2(0.176, 0.06)], k.color("accent2"))
	s.lathe([Vector2(0.068, 0.094), Vector2(0.082, 0.098), Vector2(0.075, 0.103), Vector2(0.0, 0.1)], k.color("metal2"), Transform3D(Basis(), Vector3(0, 0, -0.03)))
	# Googly eyes. Nobody admits to gluing them on.
	for side in [-1, 1]:
		s.ball(Vector3(side * 0.05, 0.105, 0.11), Vector3(0.038, 0.034, 0.034), Color("#ffffff"))
		s.ball(Vector3(side * 0.045, 0.112, 0.138), Vector3(0.017, 0.017, 0.012), Color("#22252b", 0.1))
	for side in [-1, 1]:
		for i in 3:
			var a: float = side * 0.75 + (i - 1) * 0.5
			s.limb(Vector3(side * 0.13, 0.014, 0.12), Vector3(side * 0.13 + sin(a) * 0.075, 0.008, 0.12 + cos(a) * 0.075), 0.006, 0.003, k.color("yellow"))

static func _telescope(k: Kit, s: Sculpt) -> void:
	var wood := k.color("wood2")
	var brass := Color("#d9a441", 0.45)
	var hub := Vector3(0, 1.0, -0.04)
	for i in 3:
		var a := i * TAU / 3.0 + PI / 3.0
		var foot := Vector3(sin(a) * 0.37, 0.015, cos(a) * 0.37 - 0.04)
		var near := hub + Vector3(sin(a) * 0.05, -0.02, cos(a) * 0.05)
		var knee := near.lerp(foot, 0.55)
		var off := Vector3(cos(a), 0, -sin(a)) * 0.022
		for d in [off, -off]: s.limb(near + d, knee + d * 0.8, 0.014, 0.014, wood)
		s.limb(near.lerp(foot, 0.45), foot, 0.015, 0.012, wood.lightened(0.14))
		s.ball(knee, Vector3.ONE * 0.026, brass)
		s.ball(foot, Vector3(0.022, 0.016, 0.022), k.color("dark"))
	s.lathe([Vector2(0, -0.05), Vector2(0.062, -0.045), Vector2(0.07, 0.0), Vector2(0.045, 0.03), Vector2(0.03, 0.08)], brass, Transform3D(Basis(), hub))
	# The tube looks up and out over whatever is behind it.
	var tube := Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.62), hub + Vector3(0, 0.12, 0))
	var at := func(p: Vector3) -> Vector3: return tube * p
	s.lathe([Vector2(0, -0.36), Vector2(0.05, -0.355), Vector2(0.056, -0.33), Vector2(0.056, 0.1), Vector2(0.075, 0.13), Vector2(0.077, 0.5), Vector2(0.066, 0.505), Vector2(0.062, 0.47), Vector2(0.0, 0.465)], k.color("plastic"), tube)
	for ring in [[0.06, -0.3, 0.05], [0.06, 0.02, 0.035], [0.081, 0.14, 0.03], [0.082, 0.45, 0.055]]:
		s.lathe([Vector2(ring[0] - 0.008, ring[1]), Vector2(ring[0], ring[1] + 0.004), Vector2(ring[0], ring[1] + ring[2] - 0.004), Vector2(ring[0] - 0.008, ring[1] + ring[2])], brass, tube)
	s.ball(at.call(Vector3(0, 0.468, 0)), Vector3(0.06, 0.06, 0.02), Color("#6fb4d8", 0.1), tube.basis.get_euler() + Vector3(PI / 2, 0, 0))
	# Eyepiece, finder and focus wheel.
	s.limb(at.call(Vector3(0, -0.34, 0)), at.call(Vector3(0, -0.4, 0)), 0.03, 0.03, k.color("dark"))
	s.limb(at.call(Vector3(0, -0.4, 0)), at.call(Vector3(0, -0.44, 0)), 0.02, 0.024, brass)
	s.limb(at.call(Vector3(0, -0.2, 0.09)), at.call(Vector3(0, 0.02, 0.09)), 0.017, 0.022, k.color("dark"))
	for side in [-1, 1]: s.ball(at.call(Vector3(side * 0.07, -0.24, 0)), Vector3(0.012, 0.024, 0.024), brass)
	# A star chart, half rolled up, held down by an apple.
	_sheet(s, range(7).map(func(i): return [Vector3(-0.17, 0.004 + 0.05 * pow(maxf(0, i - 4) / 2.0, 2), 0.44 - i * 0.045), Vector3(0.15, 0.004 + 0.05 * pow(maxf(0, i - 4) / 2.0, 2), 0.47 - i * 0.045)]), k.color("fabric").darkened(0.2))
	for star in [[-0.1, 0.4], [-0.04, 0.36], [0.03, 0.41], [0.09, 0.37], [0.0, 0.31], [-0.12, 0.31]]: s.ball(Vector3(star[0], 0.007, star[1]), Vector3(0.009, 0.004, 0.009), Color("#fff2c0"))
	s.ball(Vector3(0.12, 0.035, 0.42), Vector3(0.034, 0.032, 0.034), k.color("accent"))
	s.limb(Vector3(0.12, 0.06, 0.42), Vector3(0.127, 0.08, 0.42), 0.004, 0.003, wood)

const TURNTABLE := Vector3(-0.12, 0.72, 0.0)    ## the middle of the record

static func _record_player(k: Kit, n: Node3D, s: Sculpt, on: bool) -> void:
	var wood := k.surface("wood")
	for x in [-0.78, 0.78]:
		for z in [-0.24, 0.24]: s.limb(Vector3(x, 0.17, z), Vector3(x * 1.05, 0.012, z * 1.12), 0.03, 0.017, k.color("wood2"))
	k.box(n, Vector3(1.84, 0.04, 0.68), Vector3(0, 0.57, 0), wood, 0.014)
	k.box(n, Vector3(1.84, 0.04, 0.66), Vector3(0, 0.15, 0), wood, 0.012)
	for x in [-0.9, -0.3, 0.32, 0.9]:
		k.box(n, Vector3(0.036, 0.4, 0.64), Vector3(x, 0.18, 0), wood, 0.008)
	k.box(n, Vector3(1.8, 0.4, 0.02), Vector3(0, 0.18, -0.31), k.surface("wood2"), 0.0)
	# Slatted doors left and right.
	for x in [-0.6, 0.61]:
		k.box(n, Vector3(0.56, 0.38, 0.02), Vector3(x, 0.19, 0.29), k.surface("wood2"), 0.004)
		for i in 9: k.box(n, Vector3(0.038, 0.37, 0.022), Vector3(x - 0.244 + i * 0.061, 0.195, 0.303), wood, 0.007)
		s.ball(Vector3(x + (0.2 if x < 0.0 else -0.2), 0.39, 0.33), Vector3.ONE * 0.017, k.color("yellow"))
	# Records in the middle, one of them pulled out.
	for i in 11:
		k.box(n, Vector3(0.03, 0.32 + 0.012 * (i % 2), 0.4), Vector3(-0.24 + i * 0.047, 0.19, 0.03 + (0.12 if i == 4 else 0.01 * (i % 3))), k.surface(["accent", "paper", "fabric", "yellow", "accent2", "dark"][(i * 5) % 6]), 0.003)
	# The player itself.
	var t := TURNTABLE
	k.box(n, Vector3(0.5, 0.075, 0.4), Vector3(t.x + 0.05, 0.61, 0), k.surface("accent"), 0.02)
	k.cyl(n, 0.168, 0.018, Vector3(t.x, 0.684, 0), k.metal("metal"))
	k.cyl(n, 0.034, 0.03, Vector3(t.x + 0.23, 0.68, -0.12), k.metal("metal"))
	for i in 2: k.cyl(n, 0.016, 0.02, Vector3(t.x + 0.2 + i * 0.05, 0.684, 0.15), k.surface("plastic"))
	k.quad(n, Vector2(0.016, 0.016), Vector3(t.x - 0.16, 0.65, 0.2005), k.led("led_ok", 0) if on else k.surface("darker"))
	# Speakers with soft round faces.
	for x in [-0.7, 0.6]:
		k.box(n, Vector3(0.26, 0.36, 0.26), Vector3(x, 0.61, -0.06), k.surface("wood2"), 0.02)
		k.box(n, Vector3(0.22, 0.32, 0.012), Vector3(x, 0.63, 0.068), k.surface("dark", "", 8), 0.01)
		for c in [[0.08, 0.72], [0.04, 0.875]]:
			s.lathe([Vector2(c[0], 0.0), Vector2(c[0] * 0.92, 0.014), Vector2(c[0] * 0.72, 0.0), Vector2(c[0] * 0.3, 0.004), Vector2(0, 0.012)], k.color("metal2"), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, c[1], 0.074)))
	# A sleeve on display and a small plant.
	var sleeve := _group(n, Vector3(0.31, 0.612, -0.16), Vector3(-0.2, 0, 0))
	k.box(sleeve, Vector3(0.29, 0.29, 0.014), Vector3.ZERO, k.surface("yellow"), 0.003)
	k.cyl(sleeve, 0.09, 0.008, Vector3(0, 0.145, 0.006), k.surface("accent")).rotation.x = PI / 2
	k.cyl(sleeve, 0.04, 0.012, Vector3(0, 0.145, 0.006), k.surface("paper")).rotation.x = PI / 2
	_pot(s, Vector3(0.82, 0.61, 0.12), 0.055, 0.08, k.color("fabric2"))
	_sprig(s, Vector3(0.82, 0.675, 0.12), 0.15, k.color("leaf"))

static func _record(k: Kit, s: Sculpt) -> void:
	var black := Color("#24222a", 0.25)
	s.lathe([Vector2(0, -0.003), Vector2(0.152, -0.003), Vector2(0.155, 0.0), Vector2(0.152, 0.004), Vector2(0.0, 0.004)], black)
	for r in [0.138, 0.115, 0.092]: s.wire(range(28).map(func(i): return Vector3(cos(i * TAU / 28) * r, 0.0035, sin(i * TAU / 28) * r)), 0.0022, Color("#4a4854", 0.25), true)
	s.lathe([Vector2(0.056, 0.0), Vector2(0.056, 0.006), Vector2(0, 0.006)], k.color("yellow"))
	s.box(Vector3(0.03, 0.006, 0.0), Vector3(0.03, 0.004, 0.05), k.color("accent"), Vector3.ZERO, 0.0)      # shows that it turns
	s.ball(Vector3(0, 0.008, 0), Vector3(0.008, 0.01, 0.008), Color("#d8dde2", 0.3))

## The arm turns around the origin and points at the record when it is turned by about 0.4.
static func _tonearm(s: Sculpt) -> void:
	var steel := Color("#d8dde2", 0.3)
	s.lathe([Vector2(0.022, 0.0), Vector2(0.024, 0.03), Vector2(0, 0.034)], steel)
	s.wire([Vector3(0, 0.026, -0.05), Vector3(0, 0.028, 0.04), Vector3(-0.012, 0.024, 0.14), Vector3(-0.04, 0.014, 0.19)], 0.007, steel)
	s.ball(Vector3(0, 0.026, -0.055), Vector3(0.018, 0.018, 0.022), Color("#4a4854", 0.4))
	s.box(Vector3(-0.047, 0.012, 0.2), Vector3(0.022, 0.014, 0.036), Color("#33313a"), Vector3(0, -0.6, 0), 0.004)

static func _note(k: Kit, s: Sculpt) -> void:
	var tone := k.color("accent")
	s.ball(Vector3(-0.02, 0.0, 0), Vector3(0.034, 0.026, 0.018), tone, Vector3(0, 0, 0.4))
	s.limb(Vector3(0.008, 0.006, 0), Vector3(0.008, 0.12, 0), 0.008, 0.008, tone)
	s.wire([Vector3(0.008, 0.12, 0), Vector3(0.036, 0.1, 0), Vector3(0.05, 0.066, 0)], 0.011, tone, false, 0.7)


# --- Garage ---------------------------------------------------------------------------------------

const BOARD_Z := 0.2                             ## how far forward the writing surface is

## A line of marker on the board, as thin flat boxes.
static func _ink(k: Kit, n: Node3D, points: Array, key: String, closed := false, wide := 0.013) -> void:
	for i in points.size() - (0 if closed else 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		var bar := k.box(n, Vector3(a.distance_to(b) + wide * 0.8, wide, 0.004), Vector3.ZERO, k.surface(key), 0.0)
		bar.position = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, BOARD_Z + 0.014)
		bar.rotation.z = (b - a).angle()

static func _whiteboard(k: Kit, n: Node3D, s: Sculpt) -> void:
	var steel := k.color("metal")
	for x in [-0.44, 0.44]:
		s.limb(Vector3(x, 0.08, BOARD_Z - 0.03), Vector3(x, 1.4, BOARD_Z - 0.03), 0.017, 0.017, steel)
		s.limb(Vector3(x, 0.075, BOARD_Z - 0.32), Vector3(x, 0.075, BOARD_Z + 0.2), 0.02, 0.02, steel)
		for z in [-0.31, 0.19]:
			s.ball(Vector3(x, 0.034, BOARD_Z + z), Vector3(0.018, 0.034, 0.034), k.color("dark"))
			s.ball(Vector3(x, 0.034, BOARD_Z + z), Vector3(0.021, 0.014, 0.014), k.color("accent"))
	s.limb(Vector3(-0.44, 0.3, BOARD_Z - 0.03), Vector3(0.44, 0.3, BOARD_Z - 0.03), 0.013, 0.013, steel)
	k.box(n, Vector3(0.86, 0.74, 0.024), Vector3(0, 0.64, BOARD_Z - 0.004), k.surface("wood"), 0.012)
	k.box(n, Vector3(0.8, 0.68, 0.02), Vector3(0, 0.67, BOARD_Z + 0.002), k.surface("trim"), 0.004)
	# The plan: internet, box, bigger box, profit?
	var cloud := range(14).map(func(i): return Vector2(-0.25 + cos(i * TAU / 14) * 0.085 * (1.0 + 0.12 * (i % 2)), 1.22 + sin(i * TAU / 14) * 0.052 * (1.0 + 0.2 * (i % 2))))
	_ink(k, n, cloud, "fabric", true)
	_ink(k, n, [Vector2(-0.34, 0.86), Vector2(-0.17, 0.86), Vector2(-0.17, 1.02), Vector2(-0.34, 1.02)], "dark", true)
	for y in [0.91, 0.965]: _ink(k, n, [Vector2(-0.31, y), Vector2(-0.2, y)], "accent2")
	_ink(k, n, [Vector2(-0.255, 1.155), Vector2(-0.255, 1.05)], "accent")
	_ink(k, n, [Vector2(-0.29, 1.085), Vector2(-0.255, 1.045), Vector2(-0.22, 1.085)], "accent")
	_ink(k, n, [Vector2(-0.14, 0.94), Vector2(0.03, 0.94)], "accent")
	_ink(k, n, [Vector2(-0.01, 0.975), Vector2(0.03, 0.94), Vector2(-0.01, 0.905)], "accent")
	_ink(k, n, [Vector2(0.07, 0.8), Vector2(0.33, 0.8), Vector2(0.33, 1.06), Vector2(0.07, 1.06)], "dark", true, 0.017)
	k.text(n, "?!", Vector3(0.2, 0.93, BOARD_Z + 0.014), 0.2, k.surface("accent"))
	_ink(k, n, [Vector2(-0.02, 1.27), Vector2(0.1, 1.29), Vector2(0.2, 1.27)], "accent2")
	_ink(k, n, [Vector2(-0.02, 1.21), Vector2(0.08, 1.22)], "accent2")
	for note in [[0.27, 1.24, "yellow", 0.08], [0.335, 1.13, "accent", -0.1], [-0.33, 0.74, "yellow", -0.06]]:
		k.box(n, Vector3(0.09, 0.09, 0.006), Vector3(note[0], note[1] - 0.045, BOARD_Z + 0.014), k.surface(note[2]), 0.0).rotation.z = note[3]
	# Tray with pens and a sponge.
	k.box(n, Vector3(0.5, 0.02, 0.07), Vector3(0, 0.625, BOARD_Z + 0.045), k.surface("metal"), 0.006)
	for i in 3: s.limb(Vector3(-0.19 + i * 0.1, 0.656, BOARD_Z + 0.05), Vector3(-0.12 + i * 0.1, 0.656, BOARD_Z + 0.056), 0.01, 0.01, k.color(["accent", "fabric", "leaf"][i]))
	s.box(Vector3(0.17, 0.66, BOARD_Z + 0.05), Vector3(0.09, 0.032, 0.045), k.color("yellow"), Vector3(0, 0.1, 0), 0.008)

const HINGE := Vector3(-0.29, 0.4, 0.2)          ## of the fridge door

static func _mini_fridge(k: Kit, n: Node3D, s: Sculpt, on: bool) -> void:
	var tone := k.color("accent2")
	# Shell around a lit inside: back, two sides, top and the part below the door.
	for x in [-0.27, 0.27]: s.box(Vector3(x, 0.61, -0.04), Vector3(0.05, 0.98, 0.5), tone, Vector3.ZERO, 0.024)
	s.box(Vector3(0, 1.08, -0.04), Vector3(0.59, 0.08, 0.5), tone, Vector3.ZERO, 0.036)
	s.box(Vector3(0, 0.6, -0.27), Vector3(0.56, 0.96, 0.05), tone, Vector3.ZERO, 0.02)
	s.box(Vector3(0, 0.23, -0.01), Vector3(0.59, 0.3, 0.52), tone, Vector3.ZERO, 0.035)
	s.box(Vector3(0, 0.235, 0.245), Vector3(0.54, 0.25, 0.04), tone.lightened(0.07), Vector3.ZERO, 0.02)
	s.limb(Vector3(-0.09, 0.325, 0.29), Vector3(0.09, 0.325, 0.29), 0.012, 0.012, Color("#dfe4e8", 0.25))
	for x in [-0.22, 0.22]:
		for z in [-0.22, 0.18]: s.limb(Vector3(x, 0.09, z), Vector3(x, 0.012, z), 0.026, 0.02, k.color("dark"))
	k.box(n, Vector3(0.48, 0.64, 0.02), Vector3(0, 0.4, -0.24), k.led("fairy", 0) if on else k.surface("metal2"), 0.0)
	for y in [0.4, 0.62, 0.82]: k.box(n, Vector3(0.5, 0.014, 0.4), Vector3(0, y, -0.04), k.surface("metal"), 0.0)
	for i in 5: s.lathe([Vector2(0.032, 0), Vector2(0.036, 0.01), Vector2(0.036, 0.11), Vector2(0.028, 0.125), Vector2(0, 0.125)], k.color(["accent", "yellow", "accent", "leaf", "yellow"][i]), Transform3D(Basis(), Vector3(-0.17 + i * 0.085, 0.632, 0.06)))
	for i in 3: s.lathe([Vector2(0.032, 0), Vector2(0.036, 0.01), Vector2(0.034, 0.1), Vector2(0.014, 0.14), Vector2(0.014, 0.18), Vector2(0, 0.182)], k.color(["fabric", "paper", "fabric"][i]), Transform3D(Basis(), Vector3(-0.12 + i * 0.12, 0.414, 0.06)))
	s.box(Vector3(0.08, 0.885, 0.04), Vector3(0.2, 0.09, 0.18), k.color("yellow"), Vector3(0, 0.2, 0), 0.01)
	# On top: snacks and a radio.
	s.lathe([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.13, 0.06), Vector2(0.14, 0.085), Vector2(0.125, 0.085), Vector2(0.11, 0.055), Vector2(0, 0.03)], k.color("wood"), Transform3D(Basis(), Vector3(0.13, 1.12, 0.0)))
	s.ball(Vector3(0.09, 1.2, 0.03), Vector3.ONE * 0.05, k.color("accent"))
	s.ball(Vector3(0.18, 1.2, 0.02), Vector3.ONE * 0.048, k.color("leaf").lightened(0.2))
	for i in 2: s.wire(range(7).map(func(j): return Vector3(0.05 + 0.03 * j, 1.225 + 0.045 * sin(j * PI / 6.0) + i * 0.016, -0.05 + i * 0.035)), 0.019, k.color("yellow"))
	s.box(Vector3(-0.14, 1.185, -0.03), Vector3(0.2, 0.13, 0.1), k.color("accent"), Vector3(0, 0.25, 0), 0.025)
	s.ball(Vector3(-0.165, 1.185, 0.022), Vector3(0.04, 0.04, 0.012), k.color("paper"), Vector3(0, 0.25, 0))
	s.limb(Vector3(-0.21, 1.24, -0.03), Vector3(-0.3, 1.4, -0.06), 0.005, 0.004, Color("#dfe4e8", 0.25))

## Hangs on its left edge, so the origin is the hinge.
static func _fridge_door(k: Kit, s: Sculpt) -> void:
	var tone := k.color("accent2").lightened(0.07)
	s.box(Vector3(0.29, 0.34, 0.035), Vector3(0.58, 0.67, 0.07), tone, Vector3.ZERO, 0.032)
	s.box(Vector3(0.29, 0.34, -0.004), Vector3(0.5, 0.6, 0.02), k.color("plastic"), Vector3.ZERO, 0.008)
	var chrome := Color("#dfe4e8", 0.25)
	s.limb(Vector3(0.52, 0.2, 0.095), Vector3(0.52, 0.44, 0.095), 0.013, 0.013, chrome)
	for y in [0.21, 0.43]: s.limb(Vector3(0.52, y, 0.06), Vector3(0.52, y, 0.095), 0.01, 0.01, chrome)
	s.ball(Vector3(0.13, 0.58, 0.072), Vector3(0.055, 0.02, 0.008), chrome)
	# Magnets, a drawing and a photo of the cat.
	s.box(Vector3(0.3, 0.43, 0.073), Vector3(0.17, 0.2, 0.006), k.color("paper"), Vector3(0, 0, 0.06), 0.0)
	s.ball(Vector3(0.29, 0.41, 0.076), Vector3(0.045, 0.034, 0.006), k.color("cat"))
	s.ball(Vector3(0.325, 0.45, 0.077), Vector3(0.026, 0.024, 0.006), k.color("cat"))
	s.ball(Vector3(0.3, 0.52, 0.08), Vector3(0.016, 0.016, 0.01), k.color("accent"))
	s.box(Vector3(0.13, 0.33, 0.073), Vector3(0.09, 0.09, 0.006), k.color("yellow"), Vector3(0, 0, -0.1), 0.0)
	s.ball(Vector3(0.4, 0.2, 0.076), Vector3(0.02, 0.02, 0.01), k.color("fabric"))
	s.ball(Vector3(0.2, 0.16, 0.076), Vector3(0.022, 0.016, 0.01), k.color("leaf"))

const TANK := AABB(Vector3(-0.82, 0.43, -0.23), Vector3(1.64, 0.47, 0.46))   ## the water

static func _fish_tank(k: Kit, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	var a: Vector3 = TANK.position
	var b: Vector3 = TANK.end
	k.box(n, Vector3(1.8, 0.34, 0.56), Vector3(0, 0.04, 0), k.surface("wood"), 0.015)
	k.box(n, Vector3(1.86, 0.03, 0.62), Vector3(0, 0.375, 0), k.surface("wood2"), 0.01)
	k.box(n, Vector3(1.74, 0.04, 0.5), Vector3.ZERO, k.surface("dark"), 0.0)
	for i in 3:
		k.box(n, Vector3(0.56, 0.28, 0.02), Vector3(-0.59 + i * 0.59, 0.07, 0.28), k.surface("wood2"), 0.008)
		s.ball(Vector3(-0.4 + i * 0.59, 0.3, 0.3), Vector3.ONE * 0.016, k.color("yellow"))
	# Backdrop that glows, sand, frame, lamp hood.
	var back := Sculpt.new()
	back.box(Vector3(0, a.y + 0.235, a.z + 0.006), Vector3(1.62, 0.46, 0.006), Color.WHITE, Vector3.ZERO, 0.0)
	more.append([back.mesh(), glow(k, 2, Color("#0f4a6b"), Color("#3fb4c4"), Color.WHITE, 1.0 if on else 0.35, Vector2(a.y, b.y))])
	k.box(n, Vector3(1.63, 0.05, 0.45), Vector3(0, a.y - 0.02, 0), k.surface("wood"), 0.0)
	for i in 9: s.ball(Vector3(-0.75 + i * 0.19, a.y + 0.02, 0.1 * sin(i * 2.3)), Vector3(0.12, 0.022, 0.09), Color("#d9b27a").lightened(0.1 * (i % 2)))
	var frame := k.surface("darker")
	for y in [a.y - 0.03, b.y + 0.005]:
		for z in [a.z - 0.005, b.z + 0.005]: k.box(n, Vector3(1.68, 0.026, 0.02), Vector3(0, y, z), frame, 0.004)
		for x in [a.x - 0.008, b.x + 0.008]: k.box(n, Vector3(0.02, 0.026, 0.48), Vector3(x, y, 0), frame, 0.004)
	for x in [a.x - 0.006, b.x + 0.006]:
		for z in [a.z - 0.004, b.z + 0.004]: k.box(n, Vector3(0.012, 0.48, 0.012), Vector3(x, a.y - 0.02, z), frame, 0.0)
	k.box(n, Vector3(1.66, 0.045, 0.2), Vector3(0, b.y + 0.02, -0.14), frame, 0.014)
	k.box(n, Vector3(1.5, 0.01, 0.1), Vector3(0, b.y + 0.012, -0.12), k.led("led_busy", 0) if on else k.surface("metal2"), 0.0)
	# Water weed, stones, and the server that sank.
	for w in [[-0.7, -0.1, 5, 0.34], [-0.6, -0.15, 4, 0.26], [0.08, -0.14, 5, 0.3], [0.66, -0.12, 6, 0.36], [0.74, 0.02, 4, 0.22]]:
		for i in int(w[2]):
			var dx: float = (i - w[2] * 0.5) * 0.035
			var high: float = w[3] * (0.65 + 0.35 * float((i * 3) % 4) / 3.0)
			s.wire(range(6).map(func(j): return Vector3(w[0] + dx + 0.018 * sin(j * 1.5 + i), a.y + 0.02 + high * j / 5.0, w[1] + 0.02 * cos(i * 2.0))), 0.012, k.color("leaf").lightened(0.1 * (i % 3)), false, 0.5)
	for r in [[-0.42, 0.03, 0.075, "metal"], [-0.32, 0.08, 0.05, "metal2"], [0.5, 0.05, 0.06, "metal"]]: s.ball(Vector3(r[0], a.y + r[2] * 0.6, r[1]), Vector3(r[2] * 1.2, r[2], r[2]), k.color(r[3]))
	var rack := _group(n, Vector3(0.3, a.y + 0.01, -0.02), Vector3(0.05, -0.3, 0.16))
	k.box(rack, Vector3(0.17, 0.27, 0.14), Vector3.ZERO, k.surface("dark"), 0.008)
	for i in 4:
		k.box(rack, Vector3(0.14, 0.045, 0.01), Vector3(0, 0.025 + i * 0.06, 0.07), k.surface("metal"), 0.003)
		k.quad(rack, Vector2(0.018, 0.018), Vector3(0.045, 0.048 + i * 0.06, 0.077), k.led("led_ok" if i % 2 else "yellow") if on else k.surface("darker"))
	# An arch to swim through.
	s.wire(range(9).map(func(i): return Vector3(-0.17 + cos(i * PI / 8) * 0.12, a.y + 0.02 + sin(i * PI / 8) * 0.17, 0.02)), 0.035, k.color("accent"))
	var sheet := Sculpt.new()
	sheet.box(Vector3(0, (a.y + b.y) * 0.5 - 0.012, 0.004), Vector3(1.64, 0.44, 0.45), Color.WHITE, Vector3.ZERO, 0.0)
	more.append([sheet.mesh(), water(k, 0, Color("#4fb4cc"), 0.1 if on else 0.0)])
	# Food on the side.
	s.lathe([Vector2(0.03, 0), Vector2(0.032, 0.07), Vector2(0.033, 0.072), Vector2(0.033, 0.09), Vector2(0, 0.092)], k.color("accent"), Transform3D(Basis(), Vector3(0.68, b.y + 0.065, -0.13)))

static func _fish(k: Kit, s: Sculpt, type: String) -> void:
	# Swims toward +z. Larger than a real one would be, to be seen from above.
	var tone: Color = {"fish_a": Color("#ff7f32"), "fish_b": Color("#ffd23f"), "fish_c": Color("#4a63d8")}[type]
	var mark: Color = {"fish_a": Color("#fff8ee"), "fish_b": Color("#ff9a3c"), "fish_c": Color("#ffd84a")}[type]
	s.ball(Vector3.ZERO, Vector3(0.024, 0.044 if type != "fish_c" else 0.052, 0.066), tone, Vector3.ZERO, 2.0, true)
	s.ball(Vector3(0, 0, 0.018), Vector3(0.0255, 0.0445 if type != "fish_c" else 0.05, 0.013), mark)
	if type == "fish_a": s.ball(Vector3(0, 0, -0.028), Vector3(0.0225, 0.04, 0.01), mark)
	for side in [-1, 1]:
		s.ball(Vector3(0, side * 0.02, -0.082), Vector3(0.007, 0.032, 0.02), mark if type != "fish_a" else tone, Vector3(side * -0.55, 0, 0))
		s.ball(Vector3(side * 0.021, 0.012, 0.042), Vector3(0.006, 0.009, 0.009), Color("#20232b", 0.1))
	s.ball(Vector3(0, 0.046, -0.012), Vector3(0.006, 0.02, 0.034), tone.darkened(0.12), Vector3(-0.3, 0, 0))

static func _arcade(k: Kit, n: Node3D, s: Sculpt, on: bool) -> void:
	# Sides, seen as (depth, height).
	var shape := PackedVector2Array([Vector2(-0.36, 0.0), Vector2(0.3, 0.0), Vector2(0.3, 0.55), Vector2(0.4, 0.63), Vector2(0.4, 0.69), Vector2(0.14, 0.79), Vector2(0.0, 1.27), Vector2(0.17, 1.35), Vector2(0.15, 1.56), Vector2(-0.3, 1.56), Vector2(-0.36, 1.48)])
	for side in [-1, 1]:
		_board(n, shape, 0.036, side * 0.335, k.surface("accent2"))
		var edge := range(shape.size()).map(func(i): return Vector3(side * 0.335, shape[i].y, shape[i].x))
		s.wire(edge, 0.021, k.color("yellow"), true)
		# Sunset stripes on the side.
		for i in 3:
			_board(n, PackedVector2Array([Vector2(-0.34, 0.2 + i * 0.13), Vector2(0.28, 0.02 + i * 0.13 + 0.1), Vector2(0.28, 0.02 + i * 0.13 + 0.17), Vector2(-0.34, 0.27 + i * 0.13)]), 0.006, side * 0.355, k.surface(["accent", "yellow", "paper"][i]))
		var sun := k.cyl(n, 0.13, 0.008, Vector3(side * 0.3555, 1.0, -0.12), k.surface("accent"))
		sun.rotation.z = PI / 2
	k.box(n, Vector3(0.64, 0.6, 0.62), Vector3(0, 0.02, -0.04), k.surface("dark"), 0.004)
	k.box(n, Vector3(0.64, 0.95, 0.24), Vector3(0, 0.58, -0.22), k.surface("dark"), 0.004)
	k.box(n, Vector3(0.64, 0.03, 0.44), Vector3(0, 1.52, -0.08), k.surface("dark"), 0.004)
	# Screen, leaning back.
	var face := _group(n, Vector3(0, 0.79, 0.12), Vector3(-0.283, 0, 0))
	k.box(face, Vector3(0.64, 0.5, 0.03), Vector3(0, 0, -0.03), k.surface("darker"), 0.0)
	var tube := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.52, 0.41)
	tube.mesh = q
	tube.position = Vector3(0, 0.25, 0.0)
	tube.material_override = glow(k, 0, Color("#11132b"), Color("#fff0b0"), Color("#ff6f7d"), 1.5) if on else k.surface("darker", "", 0, 0.2)
	face.add_child(tube)
	# Marquee.
	var sign_box := _group(n, Vector3(0, 1.355, 0.145), Vector3(-0.09, 0, 0))
	k.box(sign_box, Vector3(0.635, 0.19, 0.02), Vector3(0, 0, -0.012), glow(k, 2, Color("#ff8a3c"), Color("#ffd76a"), Color.WHITE, 1.25, Vector2(1.35, 1.56)) if on else k.surface("yellow"), 0.0)
	k.text(sign_box, "RACK ATTACK", Vector3(0, 0.1, 0.0), 0.086, k.surface("darker"))
	# Controls: stick, buttons, and a cup that should not be there.
	var desk := _group(n, Vector3(0, 0.735, 0.275), Vector3(0.367, 0, 0))
	k.box(desk, Vector3(0.64, 0.045, 0.27), Vector3(0, -0.035, 0), k.surface("darker"), 0.006)
	k.box(desk, Vector3(0.58, 0.004, 0.2), Vector3(0, 0.01, 0.01), k.surface("accent"), 0.0)
	var top := Transform3D(Basis(Vector3.RIGHT, 0.367), Vector3(0, 0.735, 0.275))
	s.lathe([Vector2(0.04, 0.012), Vector2(0.035, 0.024), Vector2(0, 0.026)], k.color("dark"), Transform3D(Basis(), top * Vector3(-0.16, 0, 0.01)))
	for i in 6: s.lathe([Vector2(0.03, 0.01), Vector2(0.03, 0.024), Vector2(0.022, 0.032), Vector2(0, 0.034)], [Color("#ff5a4d"), Color("#ffd23f"), Color("#4dc3ff"), Color("#6fdc7a"), Color("#fff4e0"), Color("#ff8fc7")][i], top * Transform3D(Basis(), Vector3(0.02 + (i % 3) * 0.085, 0, -0.03 + (i / 3) * 0.08 - 0.012 * (i % 3))))
	# Coin door.
	k.box(n, Vector3(0.3, 0.34, 0.02), Vector3(0, 0.12, 0.28), k.surface("metal2"), 0.008)
	for x in [-0.07, 0.07]:
		k.box(n, Vector3(0.09, 0.1, 0.016), Vector3(x, 0.3, 0.29), k.led("led_bad", 0) if on else k.surface("accent"), 0.006)
		k.box(n, Vector3(0.012, 0.05, 0.02), Vector3(x, 0.325, 0.294), k.surface("darker"), 0.0)
	k.box(n, Vector3(0.12, 0.07, 0.016), Vector3(0, 0.16, 0.288), k.surface("darker"), 0.006)


# --- Basement -------------------------------------------------------------------------------------

const CUP := Vector3(-0.17, 0.83, 0.1)           ## the cup under the spout

static func _coffee_corner(k: Kit, n: Node3D, s: Sculpt, on: bool) -> void:
	var wood := k.surface("wood")
	k.box(n, Vector3(0.86, 0.64, 0.5), Vector3(0, 0.05, -0.06), k.surface("accent2"), 0.012)
	k.box(n, Vector3(0.8, 0.05, 0.44), Vector3(0, 0, -0.06), k.surface("darker"), 0.0)
	for x in [-0.21, 0.21]:
		k.box(n, Vector3(0.38, 0.56, 0.02), Vector3(x, 0.09, 0.19), k.surface("accent2"), 0.012)
		k.box(n, Vector3(0.28, 0.44, 0.012), Vector3(x, 0.15, 0.198), k.surface("accent2", "", 8), 0.006)
		s.limb(Vector3(x * 0.35, 0.44, 0.222), Vector3(x * 0.35, 0.54, 0.222), 0.01, 0.01, k.color("yellow"))
	k.box(n, Vector3(0.94, 0.045, 0.6), Vector3(0, 0.69, -0.04), wood, 0.014)
	# Back board with a sign, hooks and a shelf.
	k.box(n, Vector3(0.9, 0.78, 0.03), Vector3(0, 0.73, -0.31), k.surface("wood2"), 0.01)
	k.box(n, Vector3(0.9, 0.03, 0.18), Vector3(0, 1.27, -0.22), wood, 0.008)
	k.box(n, Vector3(0.56, 0.17, 0.03), Vector3(0, 1.4, -0.285), k.surface("darker"), 0.01)
	k.text(n, "JAVA", Vector3(0, 1.488, -0.266), 0.14, k.led("fairy", 0) if on else k.surface("paper"))
	for i in 3:
		_mug_hanging(s, Vector3(0.08 + i * 0.13, 1.13, -0.23), k.color(["accent", "yellow", "plastic"][i]))
	for i in 3:
		s.lathe([Vector2(0.04, 0), Vector2(0.045, 0.01), Vector2(0.045, 0.09), Vector2(0.036, 0.1)], [Color("#6b4630"), Color("#e8d9bd"), Color("#8c5a3a")][i], Transform3D(Basis(), Vector3(-0.36 + i * 0.11, 1.3, -0.2)))
		s.lathe([Vector2(0.04, 0.098), Vector2(0.042, 0.115), Vector2(0, 0.118)], k.color("wood"), Transform3D(Basis(), Vector3(-0.36 + i * 0.11, 1.3, -0.2)))
	_pot(s, Vector3(0.34, 1.3, -0.2), 0.055, 0.075, k.color("fabric2"))
	_sprig(s, Vector3(0.34, 1.36, -0.2), 0.14, k.color("leaf"))
	# Espresso machine.
	k.box(n, Vector3(0.42, 0.06, 0.32), Vector3(-0.17, 0.735, 0.0), k.metal("metal"), 0.014)
	k.box(n, Vector3(0.36, 0.012, 0.18), Vector3(-0.17, 0.795, 0.06), k.surface("darker"), 0.0)
	k.box(n, Vector3(0.42, 0.3, 0.16), Vector3(-0.17, 0.79, -0.08), k.surface("accent"), 0.025)
	k.box(n, Vector3(0.42, 0.13, 0.32), Vector3(-0.17, 0.98, 0.0), k.surface("accent"), 0.035)
	k.box(n, Vector3(0.38, 0.02, 0.24), Vector3(-0.17, 1.105, -0.01), k.metal("metal"), 0.008)
	for i in 3: _mug(s, Vector3(-0.28 + i * 0.105, 1.124, -0.01), k.color("plastic"), false)
	k.cyl(n, 0.034, 0.05, Vector3(-0.17, 0.93, 0.1), k.metal("metal"))
	s.limb(Vector3(-0.17, 0.955, 0.12), Vector3(-0.17, 0.95, 0.235), 0.013, 0.015, k.color("dark"))
	for x in [-0.32, -0.02]: s.lathe([Vector2(0.026, 0), Vector2(0.026, 0.014), Vector2(0, 0.02)], k.color("dark"), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 1.045, 0.16)))
	k.quad(n, Vector2(0.03, 0.018), Vector3(-0.17, 1.05, 0.162), k.led("led_ok", 0) if on else k.surface("darker"))
	_mug(s, CUP - Vector3(0, 0.022, 0), k.color("yellow"))
	# Grinder with beans, a jar of cookies.
	k.box(n, Vector3(0.13, 0.2, 0.15), Vector3(0.16, 0.735, -0.06), k.surface("dark"), 0.02)
	s.lathe([Vector2(0.03, 0), Vector2(0.07, 0.09), Vector2(0.074, 0.12), Vector2(0, 0.12)], Color("#6b4630"), Transform3D(Basis(), Vector3(0.16, 0.935, -0.06)))
	s.lathe([Vector2(0.076, 0.115), Vector2(0.078, 0.135), Vector2(0, 0.14)], k.color("dark"), Transform3D(Basis(), Vector3(0.16, 0.935, -0.06)))
	s.lathe([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.085, 0.01), Vector2(0.0, 0.012)], k.color("plastic"), Transform3D(Basis(), Vector3(0.33, 0.736, 0.05)))
	for i in 5: s.ball(Vector3(0.33 + 0.035 * cos(i * 1.6) * minf(i, 1), 0.758 + 0.014 * (i % 2) + 0.012 * floorf(i / 3.0), 0.05 + 0.035 * sin(i * 1.6) * minf(i, 1)), Vector3(0.034, 0.011, 0.034), Color("#c98a4b"))

static func _mug_hanging(s: Sculpt, at: Vector3, color: Color) -> void:
	s.lathe([Vector2(0, -0.035), Vector2(0.03, -0.034), Vector2(0.036, -0.02), Vector2(0.036, 0.035), Vector2(0.028, 0.035), Vector2(0.026, -0.015), Vector2(0, -0.02)], color, Transform3D(Basis(Vector3.BACK, 0.5), at))
	s.wire([at + Vector3(0.028, 0.045, 0), at + Vector3(0.0, 0.075, 0), at + Vector3(-0.025, 0.055, 0)], 0.0065, color)
	s.limb(at + Vector3(0.0, 0.08, -0.06), at + Vector3(0.0, 0.074, 0.012), 0.006, 0.006, Color("#d9a441", 0.45))

static func _sofa(k: Kit, n: Node3D, s: Sculpt) -> void:
	var cloth := k.surface("fabric", "", 8)
	for x in [-0.78, 0.78]:
		for z in [-0.28, 0.28]: s.limb(Vector3(x, 0.12, z), Vector3(x * 1.03, 0.012, z * 1.08), 0.03, 0.02, k.color("wood2"))
	k.box(n, Vector3(1.8, 0.14, 0.74), Vector3(0, 0.1, 0), cloth, 0.04)
	k.box(n, Vector3(1.8, 0.62, 0.18), Vector3(0, 0.14, -0.3), cloth, 0.075)
	for x in [-0.84, 0.84]:
		k.box(n, Vector3(0.18, 0.4, 0.74), Vector3(x, 0.12, 0.0), cloth, 0.075)
	for x in [-0.375, 0.375]:
		k.box(n, Vector3(0.74, 0.14, 0.58), Vector3(x, 0.215, 0.08), cloth, 0.05)
		var back := _group(n, Vector3(x, 0.33, -0.2), Vector3(-0.16, 0, 0))
		k.box(back, Vector3(0.73, 0.4, 0.15), Vector3.ZERO, cloth, 0.07)
		s.ball(Vector3(x, 0.55, -0.128), Vector3(0.014, 0.014, 0.008), k.color("fabric").darkened(0.25))
	# Two cushions and a blanket over the arm.
	s.ball(Vector3(-0.63, 0.47, -0.02), Vector3(0.17, 0.16, 0.06), k.color("yellow"), Vector3(-0.42, 0.45, 0.12), 3.2, true)
	s.ball(Vector3(0.6, 0.465, -0.04), Vector3(0.165, 0.15, 0.06), k.color("accent"), Vector3(-0.4, -0.4, -0.15), 3.2, true)
	for i in 5:
		var z0 := -0.06 + i * 0.075
		var drape := func(z: float) -> Array: return [Vector3(0.735, 0.4, z), Vector3(0.755, 0.5, z), Vector3(0.8, 0.532, z), Vector3(0.88, 0.532, z), Vector3(0.93, 0.5, z), Vector3(0.945, 0.36, z), Vector3(0.948, 0.2 + 0.012 * sin(z * 40.0), z)]
		_sheet(s, [drape.call(z0), drape.call(z0 + 0.0755)], k.color("accent") if i % 2 == 0 else k.color("fabric2"))
	for i in 10: s.limb(Vector3(0.948, 0.2, -0.05 + i * 0.041), Vector3(0.95, 0.165, -0.05 + i * 0.041), 0.004, 0.003, k.color("fabric2"))

const TABLE := 0.56                              ## height of the ping-pong table

static func _ping_pong(k: Kit, n: Node3D, s: Sculpt) -> void:
	var top := k.surface("fabric", "", 0, 0.6)
	k.box(n, Vector3(1.84, 0.035, 0.94), Vector3(0, TABLE - 0.035, 0), top, 0.008)
	var line := k.surface("trim")
	for x in [-0.905, 0.905]: k.box(n, Vector3(0.02, 0.004, 0.93), Vector3(x, TABLE - 0.002, 0), line, 0.0)
	for z in [-0.455, 0.455]: k.box(n, Vector3(1.83, 0.004, 0.02), Vector3(0, TABLE - 0.002, z), line, 0.0)
	k.box(n, Vector3(1.8, 0.004, 0.012), Vector3(0, TABLE - 0.002, 0), line, 0.0)
	k.box(n, Vector3(1.7, 0.05, 0.8), Vector3(0, TABLE - 0.08, 0), k.surface("dark"), 0.008)
	for x in [-0.6, 0.6]:
		for z in [-0.34, 0.34]:
			s.limb(Vector3(x, TABLE - 0.07, z), Vector3(x + signf(x) * 0.12, 0.04, z), 0.022, 0.018, k.color("metal"))
			s.ball(Vector3(x + signf(x) * 0.12, 0.03, z), Vector3(0.022, 0.03, 0.03), k.color("dark"))
		s.limb(Vector3(x * 1.1, 0.26, -0.34), Vector3(x * 1.1, 0.26, 0.34), 0.012, 0.012, k.color("metal"))
	# Net.
	for z in [-0.48, 0.48]: s.limb(Vector3(0, TABLE - 0.05, z), Vector3(0, TABLE + 0.13, z), 0.011, 0.011, k.color("accent"))
	k.box(n, Vector3(0.012, 0.02, 0.96), Vector3(0, TABLE + 0.108, 0), line, 0.0)
	for i in 4: k.box(n, Vector3(0.005, 0.005, 0.96), Vector3(0, TABLE + 0.015 + i * 0.026, 0), k.surface("metal"), 0.0)
	for i in 24: k.box(n, Vector3(0.005, 0.11, 0.005), Vector3(0, TABLE, -0.46 + i * 0.04), k.surface("metal"), 0.0)

static func paddle(k: Kit, s: Sculpt, at: Transform3D, key: String) -> void:
	s.lathe([Vector2(0, -0.008), Vector2(0.074, -0.008), Vector2(0.078, 0.0), Vector2(0.074, 0.008), Vector2(0, 0.008)], k.color(key), at * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.11, 0)))
	s.limb(at * Vector3(0, 0.05, 0), at * Vector3(0, -0.035, 0), 0.014, 0.016, k.color("wood"))

## They wait on the table while nobody plays.
static func _paddles(k: Kit, s: Sculpt) -> void:
	paddle(k, s, Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, PI / 2), Vector3(-0.5, TABLE + 0.017, 0.1)), "accent")
	paddle(k, s, Transform3D(Basis(Vector3.UP, 2.6) * Basis(Vector3.RIGHT, PI / 2), Vector3(-0.38, TABLE + 0.017, -0.02)), "yellow")
	s.ball(Vector3(-0.3, TABLE + 0.026, 0.2), Vector3.ONE * 0.026, Color("#fff6e0"))


# --- Office suite ---------------------------------------------------------------------------------

## Letters drawn with a single line, in a box 1 wide and 1 high.
const STROKES := {
	"H": [[0, 0, 0, 1], [1, 0, 1, 1], [0, 0.5, 1, 0.5]], "E": [[0.95, 0, 0, 0, 0, 1, 0.95, 1], [0, 0.5, 0.75, 0.5]], "L": [[0, 1, 0, 0, 0.95, 0]],
	"O": [[0.5, 0, 0.15, 0.1, 0, 0.5, 0.15, 0.9, 0.5, 1, 0.85, 0.9, 1, 0.5, 0.85, 0.1, 0.5, 0]], "W": [[0, 1, 0.22, 0, 0.5, 0.7, 0.78, 0, 1, 1]],
	"R": [[0, 0, 0, 1, 0.65, 1, 0.95, 0.78, 0.65, 0.52, 0, 0.52], [0.5, 0.52, 1, 0]], "D": [[0, 0, 0, 1, 0.5, 1, 0.9, 0.8, 1, 0.5, 0.9, 0.2, 0.5, 0, 0, 0]]}

static func _neon_word(word: String, at: Vector3, size: Vector2, gap: float) -> Mesh:
	var s := Sculpt.new()
	for i in word.length():
		for stroke in STROKES[word[i]]:
			var points := []
			for j in range(0, stroke.size(), 2): points.append(at + Vector3(i * (size.x + gap) + stroke[j] * size.x, stroke[j + 1] * size.y, 0))
			s.wire(points, 0.0125, Color.WHITE)
	return s.mesh()

static func _neon_sign(k: Kit, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	for x in [-0.4, 0.4]:
		s.limb(Vector3(x, 0.03, 0), Vector3(x, 0.72, 0), 0.02, 0.02, k.color("metal2"))
		s.limb(Vector3(x, 0.03, -0.26), Vector3(x, 0.03, 0.26), 0.024, 0.024, k.color("metal2"))
	k.box(n, Vector3(0.96, 0.82, 0.05), Vector3(0, 0.7, 0), k.surface("darker"), 0.03)
	k.box(n, Vector3(0.9, 0.76, 0.01), Vector3(0, 0.73, 0.022), k.surface("dark", "", 0, 0.4), 0.01)
	var pink := Color("#ff5f9e")
	var blue := Color("#5fd0ff")
	more.append([_neon_word("HELLO", Vector3(-0.385, 1.2, 0.055), Vector2(0.115, 0.21), 0.05), _neon(k, pink, on)])
	more.append([_neon_word("WORLD", Vector3(-0.385, 0.9, 0.055), Vector2(0.115, 0.21), 0.05), _neon(k, blue, on)])
	# Cable to the floor and a power brick.
	s.wire([Vector3(0.3, 0.72, -0.03), Vector3(0.31, 0.4, -0.05), Vector3(0.24, 0.1, -0.08), Vector3(0.1, 0.025, -0.12), Vector3(0.0, 0.02, -0.1)], 0.01, k.color("accent"))
	s.box(Vector3(-0.06, 0.035, -0.1), Vector3(0.13, 0.06, 0.09), k.color("darker"), Vector3(0, 0.3, 0), 0.01)

static func _neon(k: Kit, tone: Color, on: bool) -> Material:
	return glow(k, 2, tone, tone, Color.WHITE, 1.5 + k.style.led * 0.25) if on else k.surface("metal2")

static func _neon_cursor(k: Kit, on: bool, more: Array) -> void:
	var s := Sculpt.new()
	s.wire([Vector3(-0.385, 0.8, 0.055), Vector3(-0.2, 0.8, 0.055)], 0.0135, Color.WHITE)
	more.append([s.mesh(), _neon(k, Color("#ffd23f"), on)])

static func _vending(k: Kit, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	var body := k.surface("accent", "", 0, 0.5)
	# A frame around the window, so that the snacks sit inside.
	k.box(n, Vector3(0.88, 0.42, 0.72), Vector3(0, 0.05, -0.02), body, 0.012)
	k.box(n, Vector3(0.88, 0.28, 0.72), Vector3(0, 1.53, -0.02), body, 0.012)
	k.box(n, Vector3(0.075, 1.4, 0.72), Vector3(-0.4025, 0.3, -0.02), body, 0.012)
	k.box(n, Vector3(0.24, 1.4, 0.72), Vector3(0.32, 0.3, -0.02), body, 0.012)
	k.box(n, Vector3(0.8, 1.4, 0.4), Vector3(0, 0.3, -0.1), body, 0.0)
	k.box(n, Vector3(0.82, 0.05, 0.62), Vector3.ZERO, k.surface("darker"), 0.0)
	var lit := Sculpt.new()
	lit.box(Vector3(-0.085, 1.0, 0.135), Vector3(0.57, 1.08, 0.006), Color.WHITE, Vector3.ZERO, 0.0)
	more.append([lit.mesh(), glow(k, 2, Color("#f0b46a"), Color("#ffe9bf"), Color.WHITE, 0.95 if on else 0.3, Vector2(0.45, 1.55))])
	var tones := ["#ff6b57", "#ffd23f", "#58c78f", "#4da6e8", "#ff9a3c", "#b57ae0", "#f7f1e3"]
	for row in 4:
		var y := 0.47 + row * 0.27
		k.box(n, Vector3(0.56, 0.018, 0.17), Vector3(-0.085, y, 0.225), k.surface("metal"), 0.0)
		k.box(n, Vector3(0.56, 0.03, 0.008), Vector3(-0.085, y - 0.006, 0.315), k.surface("darker"), 0.0)
		for i in 4:
			var at := Vector3(-0.295 + i * 0.14, y + 0.018, 0.25)
			var tone := Color(tones[(row * 3 + i * 2) % tones.size()])
			if row < 2: s.lathe([Vector2(0.036, 0), Vector2(0.041, 0.01), Vector2(0.041, 0.135), Vector2(0.032, 0.155), Vector2(0, 0.155)], tone, Transform3D(Basis(), at))
			else: s.ball(at + Vector3(0, 0.085, 0), Vector3(0.052, 0.083, 0.032), tone, Vector3.ZERO, 3.4)
			s.box(at + Vector3(0, 0.075, 0.034 if row < 2 else 0.027), Vector3(0.045, 0.045, 0.02), Color("#fff8ea") if i % 2 else tone.darkened(0.3), Vector3.ZERO, 0.004)
			k.box(n, Vector3(0.03, 0.018, 0.004), Vector3(at.x, y - 0.0, 0.32), k.surface("paper"), 0.0)
	k.box(n, Vector3(0.58, 1.08, 0.008), Vector3(-0.085, 0.46, 0.325), k.glass(), 0.0)
	# Keypad, coin slot, flap and name.
	k.box(n, Vector3(0.17, 0.5, 0.02), Vector3(0.325, 0.88, 0.335), k.surface("dark"), 0.01)
	k.quad(n, Vector2(0.12, 0.05), Vector3(0.325, 1.32, 0.347), k.led("led_ok", 0) if on else k.surface("darker"))
	for i in 9: k.box(n, Vector3(0.03, 0.03, 0.014), Vector3(0.285 + (i % 3) * 0.04, 1.14 + (i / 3) * 0.042, 0.34), k.surface("plastic"), 0.004)
	k.box(n, Vector3(0.05, 0.09, 0.02), Vector3(0.325, 0.98, 0.34), k.metal("metal"), 0.006)
	k.box(n, Vector3(0.008, 0.045, 0.024), Vector3(0.325, 1.0, 0.341), k.surface("darker"), 0.0)
	k.box(n, Vector3(0.5, 0.17, 0.02), Vector3(-0.085, 0.16, 0.335), k.surface("darker"), 0.012)
	k.box(n, Vector3(0.44, 0.11, 0.014), Vector3(-0.085, 0.19, 0.342), k.surface("metal2"), 0.008)
	k.box(n, Vector3(0.78, 0.17, 0.014), Vector3(0, 1.59, 0.338), glow(k, 2, Color("#fff0cc"), Color("#fffbe8"), Color.WHITE, 1.2, Vector2(1.59, 1.76)) if on else k.surface("paper"), 0.0)
	k.text(n, "SNACK_OVERFLOW", Vector3(0, 1.677, 0.348), 0.076, k.surface("accent"))
	for side in [-1, 1]:
		for i in 3: k.box(n, Vector3(0.006, 0.07, 0.6), Vector3(side * 0.441, 0.62 + i * 0.12, -0.02), k.surface(["paper", "yellow", "paper"][i]), 0.0)

static func _armchair(k: Kit, n: Node3D, s: Sculpt, at: Vector3, turn: float) -> void:
	var g := _group(n, at, Vector3(0, turn, 0))
	var form := Transform3D(Basis(Vector3.UP, turn), at)
	var cloth := k.surface("accent", "", 8)
	k.box(g, Vector3(0.6, 0.13, 0.58), Vector3(0, 0.18, 0.04), cloth, 0.05)
	var back := _group(g, Vector3(0, 0.26, -0.2), Vector3(-0.2, 0, 0))
	k.box(back, Vector3(0.6, 0.52, 0.14), Vector3.ZERO, cloth, 0.065)
	k.box(back, Vector3(0.4, 0.15, 0.09), Vector3(0, 0.38, 0.07), k.surface("fabric2", "", 8), 0.04)
	var wood := k.color("wood2")
	for side in [-1.0, 1.0]:
		var p := func(y: float, z: float) -> Vector3: return form * Vector3(side * 0.345, y, z)
		s.wire([p.call(0.012, 0.33), p.call(0.2, 0.3), p.call(0.4, 0.29), p.call(0.425, 0.2), p.call(0.43, -0.12), p.call(0.4, -0.24)], 0.021, wood)
		s.limb(p.call(0.4, -0.22), p.call(0.012, -0.34), 0.021, 0.017, wood)
		s.limb(p.call(0.16, 0.29), p.call(0.16, -0.28), 0.017, 0.017, wood)
	s.ball(form * Vector3(0.03, 0.4, -0.07), Vector3(0.15, 0.13, 0.05), k.color("yellow"), (form.basis * Basis.from_euler(Vector3(-0.3, 0, 0.1))).get_euler(), 3.0, true)

static func _lounge(k: Kit, n: Node3D, s: Sculpt) -> void:
	for i in 4: k.cyl(n, 0.98 - i * 0.15, 0.01 + i * 0.002, Vector3.ZERO, k.surface(["fabric2", "accent2", "fabric2", "yellow"][i], "", 8))
	_armchair(k, n, s, Vector3(-0.52, 0.012, -0.28), 0.42)
	_armchair(k, n, s, Vector3(0.52, 0.012, -0.28), -0.42)
	# Low table with magazines, cups and biscuits.
	k.cyl(n, 0.32, 0.035, Vector3(0, 0.28, 0.42), k.surface("wood"))
	s.wire(range(28).map(func(i): return Vector3(cos(i * TAU / 28) * 0.32, 0.3, 0.42 + sin(i * TAU / 28) * 0.32)), 0.016, k.color("wood2"), true)
	for i in 3:
		var a := i * TAU / 3.0 + 0.5
		s.limb(Vector3(cos(a) * 0.18, 0.28, 0.42 + sin(a) * 0.18), Vector3(cos(a) * 0.27, 0.02, 0.42 + sin(a) * 0.27), 0.022, 0.015, k.color("wood2"))
	for i in 3: s.box(Vector3(-0.09 + i * 0.015, 0.323 + i * 0.012, 0.38), Vector3(0.17, 0.011, 0.22), k.color(["accent2", "paper", "accent"][i]), Vector3(0, 0.3 + i * 0.35, 0), 0.0)
	s.box(Vector3(-0.055, 0.354, 0.375), Vector3(0.09, 0.003, 0.09), k.color("yellow"), Vector3(0, 1.0, 0), 0.0)
	_mug(s, Vector3(0.13, 0.316, 0.31), k.color("plastic"))
	_mug(s, Vector3(0.07, 0.316, 0.58), k.color("yellow"))
	_pot(s, Vector3(0.18, 0.316, 0.48), 0.05, 0.065, k.color("fabric2"))
	_sprig(s, Vector3(0.18, 0.37, 0.48), 0.12, k.color("leaf"), 8)
	# A plant between the chairs.
	_pot(s, Vector3(0, 0.012, -0.72), 0.15, 0.24, k.color("fabric2"))
	for i in 9:
		var a := i * 2.4
		_leaf(s, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.95 + 0.07 * i), Vector3(sin(a) * 0.03, 0.22 + 0.02 * (i % 3), -0.72 + cos(a) * 0.03)), 0.62 - 0.03 * i, 0.13, k.color("leaf").lightened(0.07 * (i % 3)), 0, 0.45)


# --- Warehouse ------------------------------------------------------------------------------------

static func _duck_tub(k: Kit, n: Node3D, s: Sculpt, more: Array) -> void:
	s.lathe([Vector2(0, 0), Vector2(0.42, 0), Vector2(0.455, 0.02), Vector2(0.47, 0.17), Vector2(0.475, 0.2), Vector2(0.455, 0.215), Vector2(0.43, 0.2), Vector2(0.42, 0.1), Vector2(0, 0.09)], k.color("plastic"))
	for y in [0.05, 0.135]: s.lathe([Vector2(0.45, y), Vector2(0.4745 + (y - 0.05) * 0.06, y + 0.002), Vector2(0.476 + (y - 0.05) * 0.06, y + 0.03), Vector2(0.45, y + 0.032)], k.color("accent2"))
	var pool := Sculpt.new()
	pool.lathe([Vector2(0.432, 0.17), Vector2(0.0, 0.17)], Color.WHITE)
	more.append([pool.mesh(), water(k, 2, Color("#63c6da"), 0.12, 0.36)])
	var note := _group(n, Vector3(0, 0.05, 0.478), Vector3.ZERO)
	k.box(note, Vector3(0.36, 0.1, 0.014), Vector3.ZERO, k.surface("wood"), 0.01)
	k.text(note, "ASK ME", Vector3(0, 0.05, 0.009), 0.082, k.surface("darker"))

## Floats around the origin.
static func _duck(s: Sculpt) -> void:
	var yellow := Color("#ffc928", 0.55)
	var body := func(d: Vector3) -> Vector3:
		var p := Vector3(d.x * 0.33, d.y * 0.26, d.z * 0.37)
		var tail := smoothstep(-0.55, -1.0, d.z)      # points up
		p += Vector3(0, 0.17, -0.05) * tail * tail
		p.x *= 1.0 - 0.45 * tail
		return p
	s.add(Sculpt.grid(36, 22, body), Transform3D(Basis(), Vector3(0, 0.24, -0.02)), yellow)
	s.ball(Vector3(0, 0.47, 0.13), Vector3(0.17, 0.16, 0.17), yellow, Vector3.ZERO, 2.0, true)
	s.ball(Vector3(0, 0.7, 0.15), Vector3(0.235, 0.225, 0.23), yellow, Vector3.ZERO, 2.1, true)
	# Beak: two lips with a smile.
	s.ball(Vector3(0, 0.672, 0.4), Vector3(0.105, 0.026, 0.085), Color("#ff8a2b", 0.55), Vector3(-0.16, 0, 0), 2.0, true)
	s.ball(Vector3(0, 0.645, 0.385), Vector3(0.088, 0.024, 0.07), Color("#f07420", 0.55), Vector3(0.12, 0, 0), 2.0, true)
	for side in [-1, 1]:
		s.ball(Vector3(side * 0.093, 0.768, 0.338), Vector3(0.034, 0.045, 0.02), Color("#26222a", 0.05), Vector3(-0.2, side * 0.42, 0))
		s.ball(Vector3(side * 0.086, 0.784, 0.355), Vector3(0.011, 0.013, 0.008), Color("#ffffff"))
		s.ball(Vector3(side * 0.305, 0.27, -0.03), Vector3(0.05, 0.11, 0.185), yellow.darkened(0.06), Vector3(0.28, side * 0.12, side * 0.1), 2.0, true)
		s.ball(Vector3(side * 0.3, 0.31, -0.18), Vector3(0.04, 0.045, 0.08), yellow.darkened(0.06), Vector3(0.5, side * 0.2, 0))
	# A tuft on the head.
	for i in 3: s.wire([Vector3(0, 0.9, 0.13), Vector3((i - 1) * 0.02, 0.95, 0.11), Vector3((i - 1) * 0.055, 0.975 + 0.012 * (i % 2), 0.075)], 0.014, yellow)

static func _indoor_tree(k: Kit, n: Node3D, s: Sculpt) -> void:
	# Round planter with a slatted bench.
	k.cyl(n, 0.5, 0.36, Vector3.ZERO, k.surface("plastic"), 0.53)
	s.lathe([Vector2(0.5, 0.33), Vector2(0.545, 0.335), Vector2(0.55, 0.38), Vector2(0.51, 0.395), Vector2(0.48, 0.37)], k.color("plastic").darkened(0.07))
	s.ball(Vector3(0, 0.34, 0), Vector3(0.49, 0.07, 0.49), k.color("soil"), Vector3.ZERO, 2.0, true)
	for i in 14:
		var a := i * 2.4
		s.ball(Vector3(cos(a) * (0.2 + 0.018 * i), 0.4, sin(a) * (0.2 + 0.018 * i)), Vector3(0.075, 0.03, 0.06), k.color("leaf").darkened(0.12 * (i % 3)), Vector3(0, a, 0))
	for i in 28:
		var a := (i + 0.5) * TAU / 28.0
		var slat := k.box(n, Vector3(0.147 + 0.03, 0.035, 0.31), Vector3(sin(a) * 0.72, 0.265, cos(a) * 0.72), k.surface("wood"), 0.008)
		slat.rotation.y = a
	for i in 7:
		var a := i * TAU / 7.0
		s.limb(Vector3(sin(a) * 0.79, 0.26, cos(a) * 0.79), Vector3(sin(a) * 0.79, 0.012, cos(a) * 0.79), 0.022, 0.022, k.color("metal2"))
	# Trunk, branches and a round crown.
	var bark := k.color("wood2")
	s.lathe([Vector2(0.17, 0.35), Vector2(0.115, 0.45), Vector2(0.085, 0.7), Vector2(0.075, 1.0), Vector2(0.07, 1.4)], bark)
	for r in 5: s.limb(Vector3(cos(r * 1.26) * 0.05, 0.47, sin(r * 1.26) * 0.05), Vector3(cos(r * 1.26) * 0.22, 0.38, sin(r * 1.26) * 0.22), 0.05, 0.02, bark)
	for b in [[0.4, 1.12, 0.42, 1.75], [2.4, 1.25, 0.46, 1.85], [4.3, 1.05, 0.44, 1.62], [5.5, 1.35, 0.3, 2.0]]:
		var d := Vector3(sin(b[0]), 0, cos(b[0]))
		s.wire([Vector3(0, b[1], 0), d * b[2] * 0.5 + Vector3(0, lerpf(b[1], b[3], 0.45), 0), d * b[2] + Vector3(0, b[3], 0)], 0.035, bark)
	var leaf := k.color("leaf")
	for c in [[0, 2.08, 0, 0.5, 0.06], [0.42, 1.84, 0.2, 0.37, 0.0], [-0.12, 1.86, 0.46, 0.38, 0.03], [-0.47, 1.8, 0.04, 0.37, -0.05], [-0.18, 1.84, -0.46, 0.38, -0.08], [0.34, 1.86, -0.34, 0.37, -0.04], [0.2, 2.32, 0.1, 0.32, 0.12], [-0.22, 2.28, -0.08, 0.32, 0.09]]:
		var tone := leaf.lightened(c[4]) if c[4] >= 0.0 else leaf.darkened(-c[4])
		var middle := Vector3(c[0], c[1], c[2])
		s.ball(middle, Vector3(c[3], c[3] * 0.82, c[3]), tone, Vector3.ZERO, 2.0, true)
		# Leaves that stand out, so the crown is not just balls.
		for i in 34:
			var y := 1.0 - (i + 0.5) / 34.0 * 1.75
			var a := i * 2.39996
			var r := sqrt(maxf(0.0, 1.0 - y * y))
			var d := Vector3(cos(a) * r, y, sin(a) * r)
			var tilt := Basis(Quaternion(Vector3.UP, d)) * Basis(Vector3.UP, a * 1.7) * Basis(Vector3.RIGHT, -0.85)
			s.ball(middle + d * Vector3(c[3], c[3] * 0.82, c[3]) * 1.02, Vector3(0.05, 0.018, 0.1), tone.lightened(0.05 * (i % 3)) if i % 4 else tone.darkened(0.08), tilt.get_euler())
	for f in [[0.75, 0.3], [2.0, 0.42], [3.3, 0.35], [4.7, 0.4], [5.7, 0.32]]:
		s.ball(Vector3(sin(f[0]) * 0.72, 1.66 + f[1] * 0.35, cos(f[0]) * 0.72), Vector3.ONE * 0.04, k.color("accent"))
	# A birdhouse for whoever finds the door.
	s.limb(Vector3(0.36, 1.62, 0.36), Vector3(0.36, 1.42, 0.36), 0.005, 0.005, bark)
	s.box(Vector3(0.36, 1.32, 0.36), Vector3(0.13, 0.15, 0.13), k.color("yellow"), Vector3(0, 0.78, 0), 0.01)
	s.ball(Vector3(0.405, 1.335, 0.405), Vector3(0.027, 0.027, 0.027), k.color("darker"))
	for side in [-1, 1]: s.box(Vector3(0.36, 1.415, 0.36) + Vector3(side * 0.037, 0, -side * 0.037), Vector3(0.13, 0.018, 0.18), k.color("accent"), Vector3(0, 0.78, -side * 0.65), 0.004)


# --- Data center ----------------------------------------------------------------------------------

static func _fountain(k: Kit, n: Node3D, s: Sculpt, on: bool, more: Array) -> void:
	var stone := k.color("concrete").lightened(0.12)
	s.lathe([Vector2(0.0, 0.0), Vector2(0.95, 0.0), Vector2(0.965, 0.03), Vector2(0.93, 0.06), Vector2(0.9, 0.1), Vector2(0.92, 0.22), Vector2(0.96, 0.25), Vector2(0.965, 0.3), Vector2(0.94, 0.32), Vector2(0.82, 0.32), Vector2(0.8, 0.29), Vector2(0.78, 0.1), Vector2(0.0, 0.08)], stone)
	for i in 16:
		var a := i * TAU / 16.0
		s.ball(Vector3(sin(a) * 0.905, 0.16, cos(a) * 0.905), Vector3(0.05, 0.05, 0.016), k.color("fabric"), Vector3(0, a, 0))
	# Lamps under water and coins of people who hoped for uptime.
	for i in 6:
		var a := i * TAU / 6.0 + 0.5
		k.cyl(n, 0.05, 0.02, Vector3(sin(a) * 0.52, 0.09, cos(a) * 0.52), k.led("led_busy", 0) if on else k.surface("metal2"))
	for i in 15: s.ball(Vector3(sin(i * 2.4) * (0.3 + 0.028 * i), 0.255, cos(i * 2.4) * (0.3 + 0.028 * i)), Vector3(0.022, 0.006, 0.022), Color("#ffcf4a", 0.3))
	var pool := Sculpt.new()
	pool.lathe([Vector2(0.81, 0.245), Vector2(0.0, 0.245)], Color.WHITE)
	more.append([pool.mesh(), water(k, 2, Color("#58c4dc"), 0.3 if on else 0.05, 0.36)])
	# A slim column carries the cloud.
	s.lathe([Vector2(0.2, 0.08), Vector2(0.17, 0.26), Vector2(0.1, 0.36), Vector2(0.075, 0.6), Vector2(0.07, 1.1), Vector2(0.12, 1.36), Vector2(0.2, 1.42)], stone)
	for y in [0.42, 1.22]: s.lathe([Vector2(0.08, y), Vector2(0.115, y + 0.012), Vector2(0.115, y + 0.04), Vector2(0.08, y + 0.052)], k.color("yellow"))
	for c in [[0, 1.6, 0, 0.32], [0.34, 1.53, 0.04, 0.24], [-0.35, 1.53, 0.0, 0.25], [0.14, 1.56, 0.25, 0.24], [-0.16, 1.55, 0.24, 0.23], [0.13, 1.56, -0.24, 0.24], [-0.17, 1.56, -0.22, 0.24], [0.17, 1.78, 0.02, 0.21], [-0.12, 1.8, 0.04, 0.2], [0.5, 1.48, -0.02, 0.15], [-0.52, 1.48, 0.03, 0.15]]:
		s.ball(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[3] * 0.85, c[3]), Color("#f4f6fa"), Vector3.ZERO, 2.0, true)
	if on:
		var rain := Sculpt.new()
		rain.lathe([Vector2(0.36, 0.25), Vector2(0.355, 0.8), Vector2(0.33, 1.44)], Color.WHITE)
		more.append([rain.mesh(), water(k, 1, Color("#9fe4f2"), 0.35)])
		for i in 7:
			var a := i * 0.8976 + 0.4
			s.ball(Vector3(sin(a) * 0.36, 0.25, cos(a) * 0.36), Vector3(0.05, 0.02, 0.05), Color("#f4fdff"))

static func _statue(k: Kit, n: Node3D, s: Sculpt) -> void:
	var stone := k.surface("trim")
	k.box(n, Vector3(0.94, 0.07, 0.94), Vector3.ZERO, k.surface("accent"), 0.012)
	k.box(n, Vector3(0.62, 0.1, 0.62), Vector3(0, 0.06, 0), stone, 0.02)
	k.box(n, Vector3(0.5, 0.52, 0.5), Vector3(0, 0.16, 0), stone, 0.015)
	k.box(n, Vector3(0.58, 0.06, 0.58), Vector3(0, 0.68, 0), stone, 0.02)
	k.cyl(n, 0.25, 0.035, Vector3(0, 0.74, 0), k.surface("wood2"))
	k.box(n, Vector3(0.38, 0.24, 0.012), Vector3(0, 0.33, 0.252), k.surface("yellow", "", 0, 0.4, 0.3), 0.008)
	k.text(n, "LAPTOP", Vector3(0, 0.495, 0.262), 0.078, k.surface("darker"))
	k.text(n, "2 cores", Vector3(0, 0.42, 0.262), 0.055, k.surface("darker"))
	k.text(n, "1 dream", Vector3(0, 0.365, 0.262), 0.055, k.surface("darker"))
	# Golden posts with a red rope.
	var gold := Color("#e6b04a", 0.4)
	for x in [-0.41, 0.41]:
		for z in [-0.41, 0.41]:
			s.lathe([Vector2(0.045, 0.07), Vector2(0.042, 0.085), Vector2(0.014, 0.1), Vector2(0.012, 0.42), Vector2(0.02, 0.44), Vector2(0.024, 0.46), Vector2(0, 0.485)], gold, Transform3D(Basis(), Vector3(x, 0, z)))
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		s.wire(range(9).map(func(i): return turn * Vector3(lerpf(-0.41, 0.41, i / 8.0), 0.42 - 0.12 * sin(i / 8.0 * PI), 0.41)), 0.014, Color("#b8323a"))

static func _bronze_laptop(s: Sculpt) -> void:
	var bronze := Color("#c98b3f", 0.4)
	s.box(Vector3(0, 0.02, 0.04), Vector3(0.5, 0.035, 0.34), bronze, Vector3.ZERO, 0.012)
	for r in 4: s.box(Vector3(0, 0.04, -0.05 + r * 0.04), Vector3(0.42, 0.01, 0.03), bronze.darkened(0.18), Vector3.ZERO, 0.003)
	s.box(Vector3(0, 0.04, 0.15), Vector3(0.13, 0.006, 0.07), bronze.darkened(0.12), Vector3.ZERO, 0.0)
	var lid := Transform3D(Basis(Vector3.RIGHT, -0.28), Vector3(0, 0.035, -0.125))
	var e := lid.basis.get_euler()
	s.box(lid * Vector3(0, 0.18, 0), Vector3(0.5, 0.35, 0.025), bronze, e, 0.012)
	s.box(lid * Vector3(0, 0.18, 0.0125), Vector3(0.44, 0.29, 0.006), bronze.darkened(0.35), e, 0.0)
	# The prompt is still waiting.
	var pale := bronze.lightened(0.45)
	s.wire([lid * Vector3(-0.16, 0.26, 0.018), lid * Vector3(-0.11, 0.225, 0.018), lid * Vector3(-0.16, 0.19, 0.018)], 0.009, pale)
	s.limb(lid * Vector3(-0.08, 0.19, 0.018), lid * Vector3(-0.0, 0.19, 0.018), 0.009, 0.009, pale)
	# And so is the crack.
	s.wire([lid * Vector3(0.22, 0.33, 0.0175), lid * Vector3(0.17, 0.27, 0.0175), lid * Vector3(0.185, 0.225, 0.0175), lid * Vector3(0.12, 0.16, 0.0175), lid * Vector3(0.135, 0.12, 0.0175)], 0.005, Color("#4a2f16"))
	s.wire([lid * Vector3(0.17, 0.27, 0.0175), lid * Vector3(0.11, 0.285, 0.0175)], 0.004, Color("#4a2f16"))

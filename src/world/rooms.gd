extends RefCounted
## Builds room shells and their decoration. Walls are separate so the ones facing the camera can hide.

const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const Styled := preload("res://src/world/rooms_styled.gd")
const Surfaces := preload("res://src/core/surfaces.gd")
const WALL_H := 2.6
const T := 0.14

## The walls and the floor a room comes with: two colors and a pattern from pattern.gdshaderinc.
static func look_of(k: Kit, room: String) -> Dictionary:
	var look: Dictionary = {
		"bedroom": {"wall": ["wall", "wall2", 4], "floor": ["floor", "floor2", 1]},
		"garage": {"wall": ["concrete", "concrete2", 0], "floor": ["concrete", "concrete2", 2]},
		"basement": {"wall": ["brick", "mortar", 3], "floor": ["concrete", "concrete2", 6]},
		"office": {"wall": ["paper", "wall", 4], "floor": ["accent2", "concrete", 20], "height": 2.8},
		"warehouse": {"wall": ["fabric2", "wall2", 21], "floor": ["concrete", "concrete2", 2], "height": 3.7},
		"datacenter": {"wall": ["dark", "darker", 8], "floor": ["plastic", "metal", 22], "height": 3.2},
	}[room]
	look.merge(Styled.of(k, room), true)     # The room design may change walls and floor.
	return look

## Makes a material show a look from data/surfaces.json. "" is what the room came with. Used for the skin of the room and
## for the cards in the shop.
static func dress(m: ShaderMaterial, k: Kit, room: String, part: String, id: String) -> void:
	var info := Surfaces.info(id)
	if info.is_empty():
		var plain: Array = look_of(k, room)[part]
		info = {"colors": plain.slice(0, 2), "kind": plain[2]}
	for i in 4: m.set_shader_parameter("color_" + "abcd"[i], k.color(info.colors[mini(i, info.colors.size() - 1)]))
	m.set_shader_parameter("kind", int(info.kind))
	m.set_shader_parameter("roughness", info.get("rough", k.style.roughness))
	m.set_shader_parameter("metallic", info.get("metal", 0.0))
	m.set_shader_parameter("clay", k.style.get("clay", 0.0))

static func build(k: Kit, room: Dictionary) -> Dictionary:
	var root := Node3D.new()
	k.counted = {}
	var w := float(room.size[0])
	var d := float(room.size[1])
	var look := look_of(k, room.id)
	var high: float = look.get("height", WALL_H)
	k.box(root, Vector3(w + T * 2, 0.3, d + T * 2), Vector3(w / 2, -0.32, d / 2), k.surface("trim"), 0.02)
	k.box(root, Vector3(w, 0.02, d), Vector3(w / 2, -0.02, d / 2), k.skin.floor, 0.0)

	var walls := []
	var specs := [
		{"id": "z0", "normal": Vector3(0, 0, 1), "pos": Vector3(w / 2, 0, 0), "rot": 0.0, "len": w},
		{"id": "x0", "normal": Vector3(1, 0, 0), "pos": Vector3(0, 0, d / 2), "rot": PI / 2, "len": d},
		{"id": "z1", "normal": Vector3(0, 0, -1), "pos": Vector3(w / 2, 0, d), "rot": PI, "len": w},
		{"id": "x1", "normal": Vector3(-1, 0, 0), "pos": Vector3(w, 0, d / 2), "rot": -PI / 2, "len": d},
	]
	for s in specs:
		# Wall space: x runs along the wall, y is up, +z points into the room.
		var wall := Node3D.new()
		wall.position = s.pos
		wall.rotation.y = s.rot
		wall.name = "Wall_" + s.id
		root.add_child(wall)
		k.box(wall, Vector3(s.len + T * 2, high, T), Vector3(0, 0, -T / 2), k.skin.wall, 0.0)
		k.box(wall, Vector3(s.len + T * 2, 0.05, T + 0.02), Vector3(0, high, -T / 2), k.surface("trim"), 0.01)
		if k.style.get("snow", false):
			# A little snow stays on top of the walls.
			k.box(wall, Vector3(s.len + T * 2 + 0.03, 0.07, T + 0.05), Vector3(0, high + 0.045, -T / 2), k.surface("#f7faff"), 0.03)
		k.box(wall, Vector3(s.len, 0.11, 0.025), Vector3(0, 0, 0.012), k.surface("trim"), 0.008)
		walls.append({"id": s.id, "node": wall, "normal": s.normal, "len": s.len})
	var by_id := {}
	for wall in walls:
		by_id[wall.id] = wall.node

	var lamps := []
	match room.id:
		"bedroom":
			lamps = [Vector3(1.6, 1.35, 0.7)]
			_bedroom(k, root, by_id, w, d)
		"garage":
			lamps = [Vector3(1.8, 2.2, 1.8), Vector3(5.2, 2.2, 2.4)]
			_garage(k, root, by_id, w, d)
		"basement":
			lamps = [Vector3(2.0, 2.2, 2.0), Vector3(6.0, 2.2, 3.0)]
			_basement(k, root, by_id, w, d)
		_:
			# The three business rooms have their own file. It uses the helpers in this one.
			lamps = load("res://src/world/rooms_late.gd").decorate(k, root, by_id, room)
	Styled.decorate(k, root, by_id, room.id, w, d)
	# What can be moved becomes one mesh of its own.
	var things := []
	for parent in [{"id": "", "node": root}] + walls:
		for n in parent.node.get_children():
			if not n.has_meta("fix"): continue
			if parent.id != "": _no_shadow(n)
			k.flatten(n, parent.id == "" and n.get_meta("fix").how != "rug")
			things.append(n.get_meta("fix").merged({"node": n, "home": parent.id}))
	# Walls must not block the sun, which shines in from the open side.
	for wall in walls:
		_no_shadow(wall.node)
		k.flatten(wall.node, false)
	k.flatten(root)
	# Sunlight through a window: [behind the glass, spot on the floor].
	var beam: Array = {
		"bedroom": [Vector3(0.6, 3.6, -2.6), Vector3(1.75, 0.0, 2.3)],
		"garage": [Vector3(1.0, 4.0, -2.8), Vector3(2.4, 0.0, 2.9)],
		"basement": [Vector3(-2.8, 4.2, 3.4), Vector3(3.0, 0.0, 4.4)],
		"office": [Vector3(4.4, 4.4, -3.0), Vector3(5.8, 0.0, 3.2)],
		"warehouse": [Vector3(5.2, 6.4, -3.2), Vector3(7.2, 0.0, 4.6)],
		"datacenter": [Vector3(-3.4, 5.6, 7.6), Vector3(4.2, 0.0, 6.2)],
	}.get(room.id, [])
	return {"root": root, "walls": walls, "lamps": lamps, "beam": beam, "height": high, "things": things}

static func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)

static func _window(k: Kit, wall: Node3D, x: float, y: float, w: float, h: float) -> void:
	k.quad(wall, Vector2(w, h), Vector3(x, y + h / 2, 0.012), k.screen(k.style.get("window", 2), "sky2", "sky", 1.15))
	var trim := k.surface("trim")
	for side in [-1, 1]:
		k.box(wall, Vector3(0.07, h + 0.14, 0.06), Vector3(x + side * (w / 2 + 0.03), y - 0.07, 0.02), trim, 0.012)
	k.box(wall, Vector3(w + 0.13, 0.07, 0.06), Vector3(x, y + h, 0.02), trim, 0.012)
	k.box(wall, Vector3(w + 0.26, 0.05, 0.16), Vector3(x, y - 0.08, 0.06), trim, 0.012)
	k.box(wall, Vector3(0.035, h, 0.03), Vector3(x, y, 0.02), trim, 0.0)
	k.box(wall, Vector3(w, 0.035, 0.03), Vector3(x, y + h * 0.5, 0.02), trim, 0.0)
	_sill(k, k.own(wall, "Window Decoration", "still"), x - w * 0.36, y - 0.03, 0.08, minf(1.0, h / 0.8))

## A small seasonal still life on a window sill. x is the left end.
static func _sill(k: Kit, wall: Node3D, x: float, y: float, z: float, size := 1.0) -> void:
	var s := Node3D.new()
	s.position = Vector3(x, y, z)
	s.scale = Vector3.ONE * size
	wall.add_child(s)
	match k.season:
		"spring":
			for i in 3:
				k.cyl(s, 0.032, 0.055, Vector3(i * 0.12, 0, 0), k.surface(["accent2", "yellow", "accent"][i]), 0.04)
				for n in 3:
					var a := n * TAU / 3.0 + i
					k.box(s, Vector3(0.006, 0.07, 0.006), Vector3(i * 0.12 + cos(a) * 0.014, 0.05, sin(a) * 0.012), k.surface("leaf"), 0.0)
					k.ball(s, 0.02, Vector3(i * 0.12 + cos(a) * 0.024, 0.13 + 0.012 * n, sin(a) * 0.018), k.surface(["#f2a0b5", "#fff3d9", "#b9a0e0"][i]), Vector3(1, 0.8, 1))
		"summer":
			# A sunflower and a glass of lemonade.
			k.cyl(s, 0.036, 0.06, Vector3.ZERO, k.surface("accent"), 0.045)
			k.box(s, Vector3(0.008, 0.19, 0.008), Vector3(0, 0.05, 0), k.surface("leaf"), 0.0)
			var flower := k.cyl(s, 0.06, 0.012, Vector3(0, 0.235, 0.012), k.surface("yellow"))
			flower.rotation.x = 1.2
			var heart := k.cyl(s, 0.03, 0.016, Vector3(0, 0.238, 0.02), k.surface("soil"))
			heart.rotation.x = 1.2
			k.cyl(s, 0.024, 0.07, Vector3(0.14, 0, 0.01), k.surface("yellow"), 0.03)
			k.box(s, Vector3(0.005, 0.1, 0.005), Vector3(0.15, 0.02, 0.01), k.surface("accent"), 0.0).rotation.z = -0.25
		"autumn":
			for p in [[0.02, 0.058], [0.15, 0.042], [0.235, 0.032]]:
				for n in 5:
					var a := n * TAU / 5.0
					k.ball(s, p[1] * 0.62, Vector3(p[0] + cos(a) * p[1] * 0.45, p[1] * 0.72, sin(a) * p[1] * 0.45), k.surface("#e07f2e"), Vector3(1, 1.15, 1))
				k.cyl(s, p[1] * 0.14, p[1] * 0.5, Vector3(p[0], p[1] * 1.3, 0), k.surface("leaf"))
		"winter":
			# Candles and a tiny tree.
			for i in 2:
				k.cyl(s, 0.02, 0.07 + i * 0.03, Vector3(i * 0.065, 0, 0.012), k.surface("paper"))
				k.ball(s, 0.012, Vector3(i * 0.065, 0.088 + i * 0.03, 0.012), k.led("fairy", 0), Vector3(0.8, 1.6, 0.8))
			k.cyl(s, 0.016, 0.03, Vector3(0.2, 0, 0), k.surface("wood2"))
			for n in 3:
				k.cyl(s, 0.066 - n * 0.016, 0.075, Vector3(0.2, 0.028 + n * 0.048, 0), k.surface("leaf"), 0.0)
			k.ball(s, 0.013, Vector3(0.2, 0.205, 0), k.led("yellow", 0))
			for n in 5:
				k.ball(s, 0.008, Vector3(0.2 + 0.045 * cos(n * 2.3), 0.05 + n * 0.022, 0.036 - n * 0.004), k.surface(["accent", "yellow", "accent2"][n % 3]))

## A wreath for the door, made of what the season offers.
static func _wreath(k: Kit, wall: Node3D, pos: Vector3, r := 0.13) -> void:
	var keys: Array = {"spring": ["leaf", "f2a0b5", "fff3d9"], "summer": ["leaf", "yellow", "leaf"], "autumn": ["d9652b", "e8b23c", "a8432b"], "winter": ["leaf", "leaf", "accent"]}[k.season]
	for i in 18:
		var a := i * TAU / 18.0
		var key: String = keys[[0, 1, 0, 0, 2, 0][i % 6]]
		k.ball(wall, r * 0.24, pos + Vector3(cos(a) * r, sin(a) * r, 0.01 * (i % 2)), k.surface(key if k.style.colors.has(key) else "#" + key), Vector3(1, 1, 0.6))
	if k.season == "winter":
		for side in [-1, 1]:
			var bow := k.box(wall, Vector3(0.07, 0.035, 0.02), pos + Vector3(side * 0.035, -r - 0.018, 0.03), k.surface("accent"), 0.006)
			bow.rotation.z = side * 0.4

## Small warm bulbs on a sagging wire, from x0 to x1 along a wall.
static func _fairy_lights(k: Kit, wall: Node3D, x0: float, x1: float, y: float, dips: int) -> void:
	if not k.style.get("fairy", false):
		return
	var steps := int((x1 - x0) / 0.17)
	var last := Vector3.ZERO
	for i in steps + 1:
		var t := float(i) / steps
		var p := Vector3(lerpf(x0, x1, t), y - 0.16 * absf(sin(t * PI * dips)), 0.05)
		if i > 0:
			var wire := k.box(wall, Vector3(p.distance_to(last), 0.006, 0.006), (p + last) / 2.0, k.surface("dark"), 0.0)
			wire.rotation.z = atan2(p.y - last.y, p.x - last.x)
		k.ball(wall, 0.02, p - Vector3(0, 0.026, 0), k.led("fairy", 0), Vector3(1, 1.3, 1))
		last = p

static func _plant(k: Kit, parent: Node3D, pos: Vector3, size := 1.0) -> void:
	var p := Node3D.new()
	p.position = pos
	p.scale = Vector3.ONE * size
	parent.add_child(p)
	k.cyl(p, 0.055, 0.1, Vector3.ZERO, k.surface("accent"), 0.07)
	k.cyl(p, 0.06, 0.01, Vector3(0, 0.095, 0), k.surface("soil"))
	for i in 6:
		var a := i * TAU / 6.0
		var leaf := k.ball(p, 0.06, Vector3(cos(a) * 0.07, 0.17 + 0.035 * (i % 2), sin(a) * 0.07), k.surface("leaf"), Vector3(0.55, 1.35, 0.55))
		leaf.rotation = Vector3(sin(a) * 0.6, 0, -cos(a) * 0.6)
	k.ball(p, 0.05, Vector3(0, 0.23, 0), k.surface("leaf"), Vector3(0.7, 1.5, 0.7))

static func _books(k: Kit, parent: Node3D, pos: Vector3, count: int) -> void:
	var keys := ["accent", "accent2", "yellow", "fabric", "paper", "leaf"]
	var x := 0.0
	for i in count:
		var h := 0.17 + 0.05 * float((i * 7) % 4) / 3.0
		var t := 0.028 + 0.012 * float((i * 5) % 3)
		k.box(parent, Vector3(t, h, 0.13), pos + Vector3(x + t / 2, 0, 0), k.surface(keys[(i * 5 + 1) % keys.size()]), 0.004)
		x += t + 0.003

static func _bedroom(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> void:
	# Bed fills tiles (3,0) to (4,2).
	var bed := Node3D.new()
	bed.position = Vector3(4.02, 0, 1.45)
	Kit.fix(root, "bed", "Bed", "floor").add_child(bed)
	k.box(bed, Vector3(1.7, 0.2, 2.7), Vector3(0, 0.1, 0), k.surface("wood2"), 0.03)
	k.box(bed, Vector3(1.75, 0.95, 0.09), Vector3(0, 0, -1.36), k.surface("wood"), 0.04)
	k.box(bed, Vector3(1.6, 0.2, 2.6), Vector3(0, 0.28, 0), k.surface("plastic"), 0.08)
	k.box(bed, Vector3(1.68, 0.16, 1.75), Vector3(0, 0.37, 0.47), k.surface("fabric"), 0.07)
	k.box(bed, Vector3(1.69, 0.1, 0.32), Vector3(0, 0.45, -0.38), k.surface("fabric2"), 0.045)
	for x in [-0.4, 0.4]:
		var pillow := k.box(bed, Vector3(0.62, 0.15, 0.4), Vector3(x, 0.46, -0.98), k.surface("fabric2"), 0.07)
		pillow.rotation.x = 0.22
	# Window above the desk. On this wall x = room x - w/2.
	_window(k, walls.z0, -1.25, 1.3, 1.15, 0.85)
	_plant(k, Kit.fix(walls.z0, "sill plant", "Little Plant", "still"), Vector3(-0.86, 1.27, 0.09), 0.8)
	_fairy_lights(k, Kit.fix(walls.z0, "lights", "Fairy Lights", "string"), -2.45, 2.45, 2.44, 4)
	# Door. On this wall x runs toward -z.
	var side := walls.x0 as Node3D
	k.box(side, Vector3(0.96, 2.08, 0.05), Vector3(-1.2, 0, 0.0), k.surface("trim"), 0.012)
	k.box(side, Vector3(0.82, 1.98, 0.05), Vector3(-1.2, 0.02, 0.02), k.surface("wood"), 0.01)
	for y in [0.2, 1.08]:
		k.box(side, Vector3(0.56, 0.72, 0.012), Vector3(-1.2, y, 0.045), k.surface("wood2"), 0.006)
	k.ball(side, 0.035, Vector3(-0.88, 1.0, 0.08), k.metal("yellow"))
	_wreath(k, Kit.fix(side, "wreath", "Wreath", "still"), Vector3(-1.2, 1.44, 0.075))
	var back := walls.z0 as Node3D
	match k.style.get("decor", "study"):
		"den": _decor_den(k, root, back, side)
		"loft": _decor_loft(k, root, back, side)
		"toybox": _decor_toybox(k, root, back, side)
		_: _decor_study(k, root, back, side)

static func _wall_shelf(k: Kit, wall: Node3D, x: float, y: float, w: float) -> void:
	k.box(wall, Vector3(w, 0.035, 0.2), Vector3(x, y, 0.1), k.surface("wood"), 0.01)

static func _round_rug(k: Kit, root: Node3D, colors: Array, r := 0.95) -> void:
	var rug := Kit.fix(root, "rug", "Rug", "rug")
	for i in colors.size():
		k.cyl(rug, r * (1.0 - i * 0.24), 0.01 + i * 0.002, Vector3(1.6, 0.0, 2.45), k.surface(colors[i], "", 8))

static func _decor_study(k: Kit, root: Node3D, back: Node3D, side: Node3D) -> void:
	k.box(Kit.fix(root, "rug", "Rug", "rug"), Vector3(2.0, 0.012, 1.3), Vector3(1.55, 0.0, 2.35), k.surface("fabric2", "accent", 5), 0.004)
	var shelf := Kit.fix(back, "study/shelf", "Bookshelf")
	_wall_shelf(k, shelf, 1.35, 1.62, 1.3)
	_books(k, shelf, Vector3(0.76, 1.655, 0.1), 11)
	_plant(k, shelf, Vector3(1.84, 1.655, 0.1), 0.95)
	k.box(shelf, Vector3(0.1, 0.12, 0.1), Vector3(1.45, 1.655, 0.1), k.surface("yellow"), 0.02)
	_poster(k, Kit.fix(back, "study/poster", "Poster"), Vector3(0.15, 1.28, 0.01), 0.52, 0.74)
	var flags := Kit.fix(side, "study/flags", "Bunting", "string")
	for i in 7:
		var flag := k.box(flags, Vector3(0.13, 0.15, 0.008), Vector3(-0.25 + i * 0.27, 1.98 - 0.09 * sin(PI * i / 6.0), 0.02), k.surface(["accent", "yellow", "accent2"][i % 3]), 0.0)
		flag.rotation.z = 0.785
	var board := Kit.fix(side, "study/board", "Small Picture")
	k.box(board, Vector3(0.62, 0.44, 0.03), Vector3(0.75, 1.2, 0.015), k.surface("dark"), 0.01)
	k.box(board, Vector3(0.56, 0.38, 0.012), Vector3(0.75, 1.23, 0.03), k.surface("accent2"), 0.0)

## Records, a map with pins and a lit moon.
static func _decor_den(k: Kit, root: Node3D, back: Node3D, side: Node3D) -> void:
	_round_rug(k, root, ["accent", "fabric2", "fabric"])
	var records := Kit.fix(back, "den/records", "Record Shelves")
	for row in 2:
		_wall_shelf(k, records, 1.35, 1.3 + row * 0.5, 1.45)
		for i in 5:
			if row == 1 and i == 3:
				continue
			var at := Vector3(0.78 + i * 0.285, 1.337 + row * 0.5, 0.05)
			var sleeve := k.box(records, Vector3(0.25, 0.25, 0.012), at, k.surface(["accent2", "yellow", "fabric", "accent", "paper"][(i * 2 + row) % 5]), 0.003)
			sleeve.rotation.x = -0.14
			var disc := k.cyl(records, 0.07, 0.006, at + Vector3(0, 0.125, 0.026), k.surface(["paper", "dark", "accent"][(i + row) % 3]))
			disc.rotation.x = PI / 2 - 0.14
	k.ball(records, 0.07, Vector3(1.635, 1.91, 0.1), k.led("yellow", 0))
	k.cyl(records, 0.05, 0.05, Vector3(1.635, 1.837, 0.1), k.surface("dark"))
	# The moon: a full circle with a wall-colored one in front.
	var night := Kit.fix(back, "den/moon", "Moon Light")
	var moon := k.cyl(night, 0.2, 0.02, Vector3(0.12, 1.95, 0.02), k.led("fairy", 0))
	moon.rotation.x = PI / 2
	var bite := k.cyl(night, 0.18, 0.02, Vector3(0.21, 2.0, 0.034), k.skin.wall)
	bite.rotation.x = PI / 2
	# World map.
	var map := Kit.fix(side, "den/map", "World Map")
	k.box(map, Vector3(1.5, 0.86, 0.03), Vector3(0.75, 1.15, 0.015), k.surface("wood2"), 0.01)
	k.box(map, Vector3(1.42, 0.78, 0.012), Vector3(0.75, 1.19, 0.03), k.surface("accent2"), 0.0)
	for land in [[-0.42, 0.52, 0.17, 0.75], [-0.3, 0.24, 0.1, 1.5], [0.08, 0.5, 0.12, 0.7], [0.12, 0.27, 0.12, 1.2], [0.42, 0.52, 0.2, 0.65], [0.55, 0.18, 0.09, 0.7]]:
		var l := k.cyl(map, land[2], 0.006, Vector3(0.75 + land[0], 1.19 + land[1], 0.04), k.surface("paper"))
		l.rotation.x = PI / 2
		l.scale.z = land[3]
	for pin in [[-0.38, 0.55], [0.1, 0.52], [0.47, 0.5], [0.14, 0.25]]:
		k.ball(map, 0.018, Vector3(0.75 + pin[0], 1.19 + pin[1], 0.055), k.surface("accent"))

## Hanging plants, a round mirror and pressed leaves.
static func _decor_loft(k: Kit, root: Node3D, back: Node3D, side: Node3D) -> void:
	_round_rug(k, root, ["accent2", "fabric2"], 0.98)
	for i in 3:
		var x := 0.85 + i * 0.5
		var leaves := Kit.fix(back, "loft/leaf%d" % i, "Pressed Leaf")
		k.box(leaves, Vector3(0.38, 0.52, 0.02), Vector3(x, 1.35, 0.01), k.surface("wood"), 0.006)
		k.box(leaves, Vector3(0.33, 0.47, 0.01), Vector3(x, 1.375, 0.022), k.surface("paper"), 0.0)
		k.box(leaves, Vector3(0.012, 0.3, 0.008), Vector3(x, 1.45, 0.03), k.surface("leaf"), 0.0)
		for n in 4 + i:
			var leaf := k.ball(leaves, 0.04, Vector3(x + (0.045 if n % 2 else -0.045), 1.52 + n * 0.045, 0.03), k.surface("leaf"), Vector3(1.0, 0.45, 0.12))
			leaf.rotation.z = 0.5 if n % 2 else -0.5
	var pot := Kit.fix(back, "loft/pot", "Plant on a Shelf")
	_plant(k, pot, Vector3(0.1, 1.12, 0.13), 1.0)
	_wall_shelf(k, pot, 0.1, 1.085, 0.42)
	# Pots in rope hangers.
	for h in [[0.2, 1.62, 1.15], [0.85, 1.42, 1.35], [1.5, 1.68, 1.05]]:
		var hanger := Kit.fix(side, "loft/hanger%d" % int(h[0] * 100.0), "Hanging Plant", "hanging")
		for r in [-0.06, 0.06]:
			var rope := k.box(hanger, Vector3(0.008, 2.55 - h[1], 0.008), Vector3(h[0] + r, h[1], 0.2), k.surface("paper"), 0.0)
			rope.rotation.z = r * 1.1
		_plant(k, hanger, Vector3(h[0], h[1], 0.2), h[2])
		for n in 3:
			k.ball(hanger, 0.035, Vector3(h[0] - 0.08 + n * 0.08, h[1] - 0.06 - 0.07 * (n % 2), 0.26), k.surface("leaf"), Vector3(0.6, 1.6, 0.6))
	# Mirror between door and plants.
	var mirror := Kit.fix(side, "loft/mirror", "Round Mirror")
	var frame := k.cyl(mirror, 0.27, 0.03, Vector3(-0.32, 1.45, 0.02), k.surface("wood"))
	frame.rotation.x = PI / 2
	var glass := k.cyl(mirror, 0.235, 0.02, Vector3(-0.32, 1.45, 0.036), k.surface("sky2", "", 0, 0.3, 0.1))
	glass.rotation.x = PI / 2

## Blocks, a rocket, clouds and a rainbow.
static func _decor_toybox(k: Kit, root: Node3D, back: Node3D, side: Node3D) -> void:
	_round_rug(k, root, ["yellow", "fabric2", "accent2"], 1.0)
	var toys := Kit.fix(back, "toybox/shelf", "Toy Shelf")
	_wall_shelf(k, toys, 1.35, 1.55, 1.4)
	for b in [[0.8, 0.0, "accent"], [0.98, 0.0, "yellow"], [0.89, 0.17, "accent2"], [1.2, 0.0, "fabric"]]:
		k.box(toys, Vector3(0.16, 0.16, 0.16), Vector3(b[0], 1.587 + b[1], 0.1), k.surface(b[2]), 0.012)
	k.ball(toys, 0.09, Vector3(1.45, 1.675, 0.11), k.surface("yellow"))
	# Rocket.
	k.cyl(toys, 0.06, 0.2, Vector3(1.8, 1.63, 0.1), k.surface("plastic"))
	k.cyl(toys, 0.06, 0.12, Vector3(1.8, 1.83, 0.1), k.surface("fabric"), 0.0)
	k.ball(toys, 0.025, Vector3(1.8, 1.75, 0.155), k.surface("accent2"))
	for s in [-1, 1]:
		k.box(toys, Vector3(0.03, 0.09, 0.05), Vector3(1.8 + s * 0.07, 1.587, 0.1), k.surface("fabric"), 0.008)
	_poster(k, Kit.fix(back, "toybox/poster", "Poster"), Vector3(0.15, 1.28, 0.01), 0.52, 0.66)
	# Clouds and stars on strings.
	var mobile := Kit.fix(side, "toybox/clouds", "Clouds and Stars")
	for i in 5:
		var x := -0.35 + i * 0.5
		var y: float = [2.15, 1.95, 2.2, 1.98, 2.14][i]
		k.box(mobile, Vector3(0.006, 2.6 - y, 0.006), Vector3(x, y, 0.12), k.surface("trim"), 0.0)
		if i % 2 == 0:
			for c in [[-0.08, 0.0, 0.07], [0.0, 0.03, 0.095], [0.09, 0.0, 0.065]]:
				k.ball(mobile, c[2], Vector3(x + c[0], y + c[1], 0.12), k.surface("plastic"), Vector3(1, 0.85, 0.6))
		else:
			for turn in 2:
				var star := k.box(mobile, Vector3(0.13, 0.13, 0.03), Vector3(x, y - 0.065, 0.12), k.surface("yellow"), 0.008)
				star.rotation.z = turn * PI / 4
	Styled._rainbow(k, Kit.fix(side, "toybox/rainbow", "Rainbow"), 0.78, 0.98)

static func _poster(k: Kit, wall: Node3D, pos: Vector3, w: float, h: float) -> void:
	k.box(wall, Vector3(w, h, 0.02), pos, k.surface("dark"), 0.006)
	k.box(wall, Vector3(w - 0.05, h - 0.05, 0.01), pos + Vector3(0, 0.025, 0.012), k.surface("paper"), 0.0)
	var sun := k.cyl(wall, w * 0.27, 0.008, pos + Vector3(0, h * 0.62, 0.02), k.surface("accent"))
	sun.rotation.x = PI / 2
	for i in 3:
		k.box(wall, Vector3((w - 0.05) * (1.0 - i * 0.22), 0.045, 0.012), pos + Vector3(0, h * 0.14 + i * 0.075, 0.014), k.surface(["accent2", "fabric", "yellow"][i]), 0.0)

static func _sign(k: Kit, wall: Node3D, text: String, pos: Vector3, size: float, key: String) -> void:
	var t := MeshInstance3D.new()
	var m := TextMesh.new()
	m.text = text
	m.font = load("res://assets/fonts/%s.ttf" % k.style.ui.bold)
	m.font_size = 64
	m.pixel_size = size / 64.0
	m.depth = 0.03
	t.mesh = m
	t.position = pos
	t.material_override = k.led(key, 0)
	wall.add_child(t)

static func _garage(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> void:
	# Workbench on tiles (5,0) and (6,0).
	var bench := Kit.fix(root, "bench", "Workbench", "floor")
	k.box(bench, Vector3(1.9, 0.07, 0.8), Vector3(6.0, 0.82, 0.45), k.surface("wood"), 0.012)
	for x in [5.12, 6.88]:
		k.box(bench, Vector3(0.08, 0.82, 0.7), Vector3(x, 0, 0.45), k.surface("wood2"), 0.01)
	k.box(bench, Vector3(1.7, 0.04, 0.6), Vector3(6.0, 0.25, 0.45), k.surface("wood2"), 0.01)
	for b in [[5.4, 0.29, 0.42, 0.3, "wood"], [5.95, 0.29, 0.5, 0.36, "paper"], [6.5, 0.29, 0.42, 0.26, "wood"]]:
		k.box(bench, Vector3(b[2], b[3], 0.42), Vector3(b[0], b[1], 0.45), k.surface(b[4]), 0.012)
	k.box(bench, Vector3(0.44, 0.2, 0.22), Vector3(5.5, 0.89, 0.4), k.surface("accent"), 0.02)
	k.box(bench, Vector3(0.3, 0.03, 0.03), Vector3(5.5, 1.1, 0.4), k.surface("dark"), 0.01)
	_plant(k, bench, Vector3(6.65, 0.89, 0.35), 1.1)
	# Pegboard with tools.
	var z := walls.z0 as Node3D
	var pegs := Kit.fix(z, "pegboard", "Tool Wall")
	k.box(pegs, Vector3(1.8, 0.9, 0.03), Vector3(2.5, 1.2, 0.015), k.surface("wood"), 0.008)
	for i in 6:
		k.box(pegs, Vector3(0.035, 0.34 + 0.08 * (i % 3), 0.03), Vector3(1.85 + i * 0.2, 1.4, 0.045), k.surface(["accent", "yellow", "accent2"][i % 3]), 0.008)
		k.box(pegs, Vector3(0.09, 0.08, 0.03), Vector3(1.85 + i * 0.2, 1.72 + 0.08 * (i % 3), 0.045), k.metal(), 0.008)
	_window(k, z, -2.0, 1.45, 1.1, 0.6)
	var words: Array = Styled.of(k, "garage").get("sign", ["UPTIME", "led_busy"])
	var sign := Kit.fix(z, "sign", "Neon Sign")
	if words.size() > 2: k.box(sign, Vector3(words[2], 0.4, 0.04), Vector3(-0.05, 2.04, 0.02), k.surface("dark"), 0.03)     # Light walls need a dark board behind it.
	_sign(k, sign, words[0], Vector3(-0.05, 2.24, 0.05), 0.3, words[1])
	# The way into the house, with a mat and a light for late nights.
	_house_door(k, z, 1.05)
	# Garage door on the side wall.
	var x0 := walls.x0 as Node3D
	k.box(x0, Vector3(3.1, 2.3, 0.05), Vector3(-0.2, 0, 0.0), k.surface("trim"), 0.012)
	for i in 5:
		k.box(x0, Vector3(2.9, 0.42, 0.05), Vector3(-0.2, 0.02 + i * 0.44, 0.02), k.surface("plastic"), 0.02)
		if i == 3:
			for j in 4:
				k.quad(x0, Vector2(0.5, 0.22), Vector3(-1.25 + j * 0.7, 0.02 + i * 0.44 + 0.21, 0.052), k.screen(k.style.get("window", 2), "sky2", "sky"))
	k.box(x0, Vector3(0.3, 0.05, 0.05), Vector3(-0.2, 0.3, 0.06), k.metal("dark"), 0.01)
	# Oil stain and strip lights.
	k.cyl(Kit.fix(root, "stain", "Oil Stain", "still"), 0.42, 0.004, Vector3(2.7, 0.0, 3.6), k.surface("concrete2"))
	for x in [1.8, 5.2]:
		_strip_light(k, z, Vector3(x - w / 2, 2.4, 0.16))

## A door inside: frame, panels, handle, a mat in front and a small lamp above it.
static func _house_door(k: Kit, wall: Node3D, x: float) -> void:
	k.box(wall, Vector3(0.98, 2.06, 0.05), Vector3(x, 0, 0.0), k.surface("trim"), 0.012)
	k.box(wall, Vector3(0.82, 1.96, 0.05), Vector3(x, 0.02, 0.02), k.surface("wood"), 0.01)
	for side in [-1, 1]:
		for y in [0.2, 0.86]: k.box(wall, Vector3(0.3, 0.52, 0.012), Vector3(x + side * 0.19, y, 0.045), k.surface("wood2"), 0.006)
	k.box(wall, Vector3(0.68, 0.36, 0.014), Vector3(x, 1.5, 0.045), k.surface("trim"), 0.006)
	k.box(wall, Vector3(0.62, 0.3, 0.012), Vector3(x, 1.53, 0.055), k.surface("yellow", "", 0, 0.3), 0.0)
	k.box(wall, Vector3(0.02, 0.3, 0.014), Vector3(x, 1.53, 0.058), k.surface("trim"), 0.0)
	k.ball(wall, 0.035, Vector3(x + 0.32, 1.0, 0.09), k.metal("yellow"))
	k.box(wall, Vector3(0.8, 0.014, 0.42), Vector3(x, 0.0, 0.3), k.surface("fabric", "", 8), 0.005)

static func _strip_light(k: Kit, wall: Node3D, pos: Vector3) -> void:
	k.box(wall, Vector3(1.3, 0.05, 0.12), pos, k.surface("metal"), 0.01)
	k.box(wall, Vector3(1.2, 0.03, 0.07), pos + Vector3(0, -0.03, 0.01), k.led("trim", 0), 0.0)

static func _basement(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> void:
	# Water heater on tile (8,0), breaker panel and boxes on (8,1).
	var heater := Kit.fix(root, "heater", "Water Heater", "floor")
	k.cyl(heater, 0.34, 1.7, Vector3(8.5, 0.08, 0.5), k.surface("plastic"))
	k.cyl(heater, 0.35, 0.05, Vector3(8.5, 0.5, 0.5), k.metal("metal2"))
	k.cyl(heater, 0.3, 0.08, Vector3(8.5, 1.78, 0.5), k.metal("metal2"), 0.12)
	k.cyl(heater, 0.045, 0.75, Vector3(8.4, 1.84, 0.45), k.metal("accent"))
	k.cyl(heater, 0.045, 0.75, Vector3(8.62, 1.84, 0.45), k.metal("fabric"))
	var crates := Kit.fix(root, "crates", "Crates", "floor")
	k.box(crates, Vector3(0.6, 0.45, 0.6), Vector3(8.5, 0, 1.5), k.surface("wood"), 0.015)
	k.box(crates, Vector3(0.45, 0.32, 0.45), Vector3(8.45, 0.45, 1.5), k.surface("paper"), 0.012)
	var z := walls.z0 as Node3D
	# Pipes along the ceiling line.
	for p in [[2.5, 0.05, "accent"], [2.4, 0.035, "fabric"]]:
		var pipe := k.cyl(z, p[1], w - 0.1, Vector3(0, p[0], 0.1), k.metal(p[2]))
		pipe.position = Vector3(0, p[0], 0.1)
		pipe.rotation.z = PI / 2
		for i in 5:
			var ring := k.cyl(z, p[1] + 0.012, 0.05, Vector3.ZERO, k.metal("metal2"))
			ring.position = Vector3(-w / 2 + 0.9 + i * 1.8, p[0], 0.1)
			ring.rotation.z = PI / 2
	var words: Array = Styled.of(k, "basement").get("sign", ["NO DOWNTIME BELOW", "rgb"])
	var sign := Kit.fix(z, "sign", "Neon Sign")
	if words.size() > 2: k.box(sign, Vector3(words[2], 0.32, 0.04), Vector3(0.3, 2.02, 0.02), k.surface("dark"), 0.03)
	_sign(k, sign, words[0], Vector3(0.3, 2.18, 0.05), 0.24, words[1])
	for x in [2.0, 6.0]:
		_strip_light(k, z, Vector3(x - w / 2, 1.95, 0.16))
	var x0 := walls.x0 as Node3D
	_window(k, x0, -1.4, 1.75, 1.0, 0.42)
	_window(k, x0, 1.2, 1.75, 1.0, 0.42)
	k.box(x0, Vector3(0.5, 0.75, 0.1), Vector3(-0.1, 1.0, 0.05), k.surface("metal"), 0.015)
	k.box(x0, Vector3(0.42, 0.66, 0.02), Vector3(-0.1, 1.045, 0.11), k.surface("metal2"), 0.008)
	k.quad(x0, Vector2(0.05, 0.05), Vector3(0.04, 1.62, 0.125), k.led("led_ok", 0))

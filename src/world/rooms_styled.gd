extends RefCounted
## What the four room designs change in the rooms after the bedroom: walls, floor, signs and things on the walls.
## The Warm Study is the plain version, so it has no entry here. rooms.gd and rooms_late.gd build the rest.
## Wall space: x runs along the wall from its middle, y is up, +z points into the room.

const Kit := preload("res://src/world/kit.gd")

## wall and floor: two colors and a pattern from pattern.gdshaderinc. sign: words, color, and the width of a dark board behind it. band: the painted
## lower part of the warehouse wall. glow: the light strips of the data center.
const LOOKS := {
	"den": {
		"garage": {"wall": ["#8a5f43", "#734c34", 9], "floor": ["#8f8780", "#7b746e", 2], "sign": ["ON AIR", "rgb"]},
		"basement": {"wall": ["#7f463a", "#54322b", 3], "floor": ["floor", "floor2", 1], "sign": ["THE UNDERGROUND", "fairy"]},
		"office": {"wall": ["#5b7590", "#536c86", 8], "floor": ["#6d4a56", "#553a47", 20]},
		"warehouse": {"wall": ["#9a7d6b", "#856a5b", 21], "floor": ["#958d86", "#7f7872", 2], "band": "#5a3f4e"},
		"datacenter": {"wall": ["#3c2c2a", "#33251f", 9], "floor": ["#b9aa98", "#8c7d6e", 22], "glow": "fairy"},
	},
	"loft": {
		"garage": {"wall": ["#f2f1ea", "#e2e6de", 9], "floor": ["floor", "floor2", 1], "sign": ["GROW", "led_ok", 1.15]},
		"basement": {"wall": ["#efebe3", "#d5cfc4", 3], "floor": ["#d9d4c9", "#bfb9ad", 6], "sign": ["DEEP ROOTS", "led_ok", 1.7]},
		"office": {"wall": ["wall", "wall2", 4], "floor": ["floor", "floor2", 1]},
		"warehouse": {"wall": ["#f3f2ec", "#dce2da", 21], "floor": ["concrete", "concrete2", 2], "band": "#9dc3a8"},
		"datacenter": {"wall": ["#4c645b", "#43584f", 8], "floor": ["#dde2da", "#b0bcb2", 22], "glow": "led_ok"},
	},
	"toybox": {
		"garage": {"wall": ["#f3cf8f", "#ef8f6b", 11], "floor": ["#fbeedd", "#9fd3c7", 10], "sign": ["BEEP BOOP", "#ff7fc4", 1.95]},
		"basement": {"wall": ["#e58f72", "#f7dcb9", 3], "floor": ["#8fbbe0", "#6f9fca", 6], "sign": ["PILLOW FORT", "yellow", 1.85]},
		"office": {"wall": ["#fbeedd", "#f7c9a8", 4], "floor": ["#efcf8c", "#f0e2c6", 10]},
		"warehouse": {"wall": ["#a5d0ea", "#8bbcdc", 21], "floor": ["#ecdcc4", "#dcc9ab", 2], "band": "#e8735f"},
		"datacenter": {"wall": ["#5a5596", "#504b8a", 11], "floor": ["#eadfd6", "#c4b8de", 22], "glow": "#ff8fd0"},
	},
}

static func of(k: Kit, room: String) -> Dictionary:
	return LOOKS.get(k.style.get("decor", "study"), {}).get(room, {})

static func _own(k: Kit, parent: Node3D, name: String, how := "wall") -> Node3D:
	return k.own(parent, name, how, str(k.style.get("decor", "study")) + "/")

static func decorate(k: Kit, root: Node3D, walls: Dictionary, room: String, w: float, d: float) -> void:
	var z: Node3D = walls.z0
	var x0: Node3D = walls.x0
	match "%s %s" % [k.style.get("decor", "study"), room]:
		"den garage":
			_guitar(k, _own(k, z, "Guitar"), Vector3(-1.05, 1.2, 0.05), "accent")
			_guitar(k, _own(k, z, "Guitar"), Vector3(-0.6, 1.2, 0.05), "accent2")
			_records(k, _own(k, z, "Records"), -0.14, 1.3, 2)
			_gig_poster(k, _own(k, x0, "Gig Poster"), Vector3(1.95, 1.05, 0.01), 0.62, 0.9, "accent2")
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(2.9, 0, 3.4), 1.05, ["accent", "fabric2", "fabric"])
		"den basement":
			_records(k, _own(k, z, "Records"), -3.9, 1.25, 6)
			_dartboard(k, _own(k, z, "Dartboard"), Vector3(-0.55, 1.42, 0.02))
			_guitar(k, _own(k, z, "Guitar"), Vector3(0.35, 1.05, 0.05), "yellow")
			for i in 3: _gig_poster(k, _own(k, x0, "Gig Poster"), Vector3(0.75 + i * 0.72, 0.72, 0.01), 0.56, 0.78, ["accent", "yellow", "fabric"][i])
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(4.6, 0, 4.5), 1.25, ["fabric", "fabric2", "accent"])
		"den office":
			_panels(k, walls, w, d, "#6b4934")
			_moon(k, _own(k, x0, "Moon Light"), Vector3(-3.0, 2.42, 0.03), 0.17)
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(5.0, 0, 5.7), 1.1, ["accent", "fabric2", "fabric"])
		"den warehouse":
			for i in 3: _disc(k, _own(k, z, "Giant Record"), Vector3(-6.25 + i * 0.85, 1.62, 0.05), 0.36, ["accent", "yellow", "accent2"][i])
			_guitar(k, _own(k, z, "Guitar"), Vector3(-3.95, 1.22, 0.06), "accent", 1.35)
			_moon(k, _own(k, x0, "Moon Light"), Vector3(1.3, 3.0, 0.04), 0.34)
		"den datacenter":
			_moon(k, _own(k, x0, "Moon Light"), Vector3(1.2, 2.5, 0.05), 0.26)
			_records(k, _own(k, z, "Records"), 4.55, 2.18, 5)
		"loft garage":
			_bike(k, _own(k, z, "Bicycle"), Vector3(-0.42, 1.1, 0.12))
			for p in [[1.62, 1.75, 1.2], [2.12, 1.35, 1.4]]: _hanging(k, _own(k, x0, "Hanging Plant", "hanging"), p[0], p[1], 2.6, p[2])
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(2.9, 0, 3.4), 1.05, ["accent2", "fabric2"])
		"loft basement":
			_herbs(k, _own(k, z, "Herb Shelf"), -3.15, 1.15, 1.7)
			_herbs(k, _own(k, x0, "Herb Shelf"), 1.7, 0.95, 1.6)
			for p in [[-1.35, 1.55, 1.3], [-0.5, 1.75, 1.0], [3.1, 1.5, 1.4]]: _hanging(k, _own(k, z, "Hanging Plant", "hanging"), p[0], p[1], 2.38, p[2])
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(4.6, 0, 4.5), 1.25, ["accent2", "fabric2"])
		"loft office":
			for x in [-5.42, -2.66, 0.12, 2.95]: _hanging(k, _own(k, z, "Hanging Plant", "hanging"), x, 1.95, 2.8, 1.35)
			_hanging(k, _own(k, x0, "Hanging Plant", "hanging"), 3.2, 1.9, 2.8, 1.5)
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(5.0, 0, 5.7), 1.1, ["accent2", "fabric2"])
		"loft warehouse":
			for i in 4: _vine(k, _own(k, z, "Ivy", "hanging"), -w / 2 + 0.06 + i * (w - 0.12) / 4.0, 3.6, i)
			_vine(k, _own(k, x0, "Ivy", "hanging"), 4.3, 3.6, 5)
			_herbs(k, _own(k, z, "Herb Shelf"), -5.2, 1.3, 2.2)
		"loft datacenter":
			_vine(k, _own(k, z, "Ivy", "hanging"), 4.45, 2.95, 1)
			_vine(k, _own(k, z, "Ivy", "hanging"), 8.6, 2.95, 2)
			_vine(k, _own(k, x0, "Ivy", "hanging"), 1.35, 2.95, 3)
			for x in [-6.4, -5.7, -5.0]: _hanging(k, _own(k, z, "Hanging Plant", "hanging"), x, 1.7, 3.0, 1.5)
		"toybox garage":
			_bunting(k, _own(k, x0, "Bunting", "string"), -2.35, 2.35, 2.5)
			_kite(k, _own(k, z, "Kite"), Vector3(-0.72, 1.65, 0.05))
			_cloud(k, _own(k, z, "Cloud"), Vector3(0.12, 1.55, 0.06), 1.0)
			_cloud(k, _own(k, x0, "Cloud"), Vector3(1.98, 1.75, 0.06), 0.9)
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(2.9, 0, 3.4), 1.05, ["yellow", "fabric2", "accent2"])
		"toybox basement":
			_train(k, _own(k, z, "Toy Train"), -4.2, 3.2, 1.22)
			_cloud(k, _own(k, z, "Cloud"), Vector3(-3.2, 1.75, 0.06), 0.8)
			_cloud(k, _own(k, z, "Cloud"), Vector3(0.2, 1.72, 0.06), 0.7)
			_rainbow(k, _own(k, x0, "Rainbow"), 1.75, 0.72)
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(4.6, 0, 4.5), 1.25, ["yellow", "fabric2", "fabric"])
		"toybox office":
			_bunting(k, _own(k, x0, "Bunting", "string"), -3.3, 3.3, 2.72)
			for p in [[-4.7, 2.12, 0.9], [-1.3, 2.2, 0.75], [1.9, 2.1, 0.9]]: _cloud(k, _own(k, z, "Cloud", "hanging"), Vector3(p[0], p[1], 0.3), p[2], 2.8 - p[1])
			_rug(k, _own(k, root, "Rug", "rug"), Vector3(5.0, 0, 5.7), 1.1, ["accent", "yellow", "accent2"])
		"toybox warehouse":
			_bunting(k, _own(k, z, "Bunting", "string"), -6.8, 3.6, 3.62)
			_kite(k, _own(k, z, "Kite"), Vector3(-5.2, 1.7, 0.06), 1.25)
			_rainbow(k, _own(k, x0, "Rainbow"), 2.6, 1.2, 0.8)
			_cloud(k, _own(k, x0, "Cloud"), Vector3(1.0, 3.0, 0.08), 1.2)
		"toybox datacenter":
			_train(k, _own(k, z, "Toy Train"), 4.4, 8.7, 2.3)
			_cloud(k, _own(k, x0, "Cloud"), Vector3(1.0, 2.5, 0.08), 1.2)
			_cloud(k, _own(k, z, "Cloud"), Vector3(-5.6, 1.9, 0.08), 1.3)


# --- Pieces ---------------------------------------------------------------------------------------

## A flat round piece on a wall.
static func _plate(k: Kit, wall: Node3D, pos: Vector3, r: float, thick: float, mat: Material) -> MeshInstance3D:
	var p := k.cyl(wall, r, thick, Vector3.ZERO, mat)
	p.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), pos)
	return p

static func _bar(k: Kit, wall: Node3D, a: Vector2, b: Vector2, z: float, thick: float, mat: Material) -> void:
	var c := k.cyl(wall, thick, a.distance_to(b), Vector3.ZERO, mat)
	var mid := (a + b) / 2.0
	c.transform = Transform3D(Basis(Vector3.BACK, (b - a).angle() - PI / 2), Vector3(mid.x, mid.y, z))

static func _rug(k: Kit, root: Node3D, at: Vector3, r: float, colors: Array) -> void:
	for i in colors.size():
		k.cyl(root, r * (1.0 - i * 0.24), 0.01 + i * 0.002, at, k.surface(colors[i], "", 8))

static func _panels(k: Kit, walls: Dictionary, w: float, d: float, color: String) -> void:
	for id: String in walls:
		var long := w if id.begins_with("z") else d
		k.box(walls[id], Vector3(long, 0.74, 0.02), Vector3(0, 0, 0.008), k.surface(color, "#5a3c2a", 9), 0.0)
		k.box(walls[id], Vector3(long, 0.04, 0.035), Vector3(0, 0.74, 0.014), k.surface("wood2"), 0.0)

static func _guitar(k: Kit, wall: Node3D, pos: Vector3, key: String, size := 1.0) -> void:
	var g := Node3D.new()
	g.position = pos
	g.scale = Vector3.ONE * size
	g.rotation.z = -0.1
	wall.add_child(g)
	_plate(k, g, Vector3(0, 0.15, 0), 0.155, 0.05, k.surface(key))
	_plate(k, g, Vector3(0, 0.32, 0), 0.118, 0.05, k.surface(key))
	_plate(k, g, Vector3(0, 0.26, 0.026), 0.05, 0.006, k.surface("darker"))
	k.box(g, Vector3(0.11, 0.02, 0.02), Vector3(0, 0.1, 0.03), k.surface("wood2"), 0.004)
	k.box(g, Vector3(0.042, 0.44, 0.025), Vector3(0, 0.36, 0.02), k.surface("wood2"), 0.004)
	k.box(g, Vector3(0.07, 0.12, 0.022), Vector3(0, 0.79, 0.015), k.surface("wood"), 0.01)
	for s in [-1, 1]:
		for i in 3: k.ball(g, 0.009, Vector3(s * 0.045, 0.81 + i * 0.032, 0.015), k.metal())
	k.box(g, Vector3(0.012, 0.7, 0.002), Vector3(0, 0.11, 0.037), k.surface("paper"), 0.0)

static func _disc(k: Kit, wall: Node3D, pos: Vector3, r: float, key: String) -> void:
	_plate(k, wall, pos, r, 0.012, k.surface("darker"))
	_plate(k, wall, pos + Vector3(0, 0, 0.004), r * 0.72, 0.012, k.surface("dark"))
	_plate(k, wall, pos + Vector3(0, 0, 0.008), r * 0.34, 0.012, k.surface(key))
	_plate(k, wall, pos + Vector3(0, 0, 0.012), r * 0.06, 0.012, k.surface("paper"))

## Framed records in a row. x is the middle of the first one.
static func _records(k: Kit, wall: Node3D, x: float, y: float, count: int) -> void:
	var keys := ["accent2", "yellow", "accent", "fabric", "paper", "leaf"]
	for i in count:
		var at := Vector3(x + i * 0.42, y + (0.0 if i % 2 else 0.1), 0.012)
		k.box(wall, Vector3(0.36, 0.36, 0.025), at, k.surface("dark"), 0.006)
		k.box(wall, Vector3(0.32, 0.32, 0.01), at + Vector3(0, 0.02, 0.012), k.surface(keys[i % keys.size()]), 0.0)
		_disc(k, wall, at + Vector3(0, 0.18, 0.02), 0.125, keys[(i + 2) % keys.size()])

static func _gig_poster(k: Kit, wall: Node3D, pos: Vector3, w: float, h: float, key: String) -> void:
	k.box(wall, Vector3(w, h, 0.02), pos, k.surface("wood2"), 0.006)
	k.box(wall, Vector3(w - 0.05, h - 0.05, 0.01), pos + Vector3(0, 0.025, 0.012), k.surface(key), 0.0)
	_disc(k, wall, pos + Vector3(0, h * 0.6, 0.024), w * 0.31, "paper")
	k.text(wall, "THE DAEMONS", pos + Vector3(0, h * 0.2, 0.022), w * 0.125, k.surface("paper"))
	k.text(wall, "LIVE ON PORT 80", pos + Vector3(0, h * 0.11, 0.022), w * 0.075, k.surface("paper"))

static func _dartboard(k: Kit, wall: Node3D, pos: Vector3) -> void:
	for r in [[0.25, "darker"], [0.21, "paper"], [0.16, "accent"], [0.11, "paper"], [0.06, "accent2"], [0.022, "accent"]]:
		_plate(k, wall, pos + Vector3(0, 0, 0.03 - r[0] * 0.08), r[0], 0.02, k.surface(r[1]))
	# Two good throws, and one in the wall.
	for p in [Vector2(0.03, 0.04), Vector2(-0.09, 0.02), Vector2(0.33, 0.12)]:
		var dart := k.cyl(wall, 0.006, 0.1, Vector3.ZERO, k.surface("yellow"), 0.014)
		dart.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.2), pos + Vector3(p.x, p.y, 0.08))

## A lit circle with a wall-colored one in front.
static func _moon(k: Kit, wall: Node3D, pos: Vector3, r: float) -> void:
	_plate(k, wall, pos, r, 0.02, k.led("fairy", 0))
	_plate(k, wall, pos + Vector3(r * 0.45, r * 0.25, 0.012), r * 0.9, 0.02, k.skin.wall)

static func _bike(k: Kit, wall: Node3D, pos: Vector3) -> void:
	var b := Node3D.new()
	b.position = pos
	b.rotation.z = 0.12
	wall.add_child(b)
	for x in [-0.42, 0.42]:
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.235
		t.outer_radius = 0.265
		t.rings = 32
		t.ring_segments = 8
		ring.mesh = t
		ring.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.26, 0))
		ring.material_override = k.surface("dark")
		b.add_child(ring)
		for i in 5:
			var a := i * PI / 5.0
			_bar(k, b, Vector2(x + cos(a) * 0.24, 0.26 + sin(a) * 0.24), Vector2(x - cos(a) * 0.24, 0.26 - sin(a) * 0.24), 0.0, 0.003, k.metal())
		_plate(k, b, Vector3(x, 0.26, 0), 0.025, 0.05, k.metal())
	var paint := k.surface("accent")
	var crank := Vector2(-0.04, 0.24)
	var seat := Vector2(-0.16, 0.62)
	var head := Vector2(0.28, 0.62)
	for l in [[Vector2(-0.42, 0.26), crank], [Vector2(-0.42, 0.26), seat], [crank, seat], [crank, head], [seat, head], [Vector2(0.42, 0.26), Vector2(0.26, 0.7)]]:
		_bar(k, b, l[0], l[1], 0.0, 0.014, paint)
	_plate(k, b, Vector3(crank.x, crank.y, 0.02), 0.06, 0.012, k.metal())
	k.box(b, Vector3(0.18, 0.035, 0.07), Vector3(-0.19, 0.65, 0), k.surface("wood2"), 0.014)
	_bar(k, b, Vector2(0.26, 0.7), Vector2(0.36, 0.74), 0.0, 0.012, k.metal())
	k.ball(b, 0.022, Vector3(0.37, 0.745, 0), k.surface("wood2"))
	# A basket with a plant, of course.
	k.box(b, Vector3(0.17, 0.13, 0.15), Vector3(0.45, 0.58, 0.02), k.surface("wood"), 0.015)
	load("res://src/world/rooms.gd")._plant(k, b, Vector3(0.45, 0.63, 0.02), 0.8)

## A pot in a rope hanger with a few long shoots. top is where the rope is fixed.
static func _hanging(k: Kit, wall: Node3D, x: float, y: float, top: float, size: float) -> void:
	for r in [-0.05, 0.05]:
		var rope := k.box(wall, Vector3(0.007, top - y, 0.007), Vector3(x + r * 0.6, y, 0.2), k.surface("paper"), 0.0)
		rope.rotation.z = r * 0.8
	load("res://src/world/rooms.gd")._plant(k, wall, Vector3(x, y, 0.2), size)
	for i in 4:
		for n in 2 + (i % 2) * 2:
			k.ball(wall, 0.032, Vector3(x - 0.1 + i * 0.067, y - 0.03 - n * 0.075, 0.24 + 0.02 * (n % 2)), k.surface("leaf"), Vector3(0.7, 1.4, 0.5))

## A shelf of herbs under a grow light.
static func _herbs(k: Kit, wall: Node3D, x: float, y: float, w: float) -> void:
	k.box(wall, Vector3(w, 0.035, 0.24), Vector3(x, y, 0.12), k.surface("wood"), 0.01)
	k.box(wall, Vector3(w, 0.03, 0.1), Vector3(x, y + 0.5, 0.12), k.surface("plastic"), 0.01)
	k.box(wall, Vector3(w - 0.08, 0.012, 0.05), Vector3(x, y + 0.485, 0.12), k.led("#ffc4e6", 0), 0.0)
	for s in [-1, 1]: k.box(wall, Vector3(0.025, 0.5, 0.025), Vector3(x + s * (w / 2 - 0.03), y + 0.02, 0.05), k.surface("plastic"), 0.0)
	var count := int(w / 0.27)
	for i in count:
		load("res://src/world/rooms.gd")._plant(k, wall, Vector3(x - w / 2 + 0.17 + i * (w - 0.34) / (count - 1), y + 0.035, 0.12), [1.2, 0.95, 1.35, 1.05][i % 4])

## Ivy from the top of a wall down to about knee height.
static func _vine(k: Kit, wall: Node3D, x: float, top: float, number: int) -> void:
	var y := top
	var n := number * 3
	while y > 0.75 + 0.2 * (number % 3):
		var side := sin(y * 5.0 + number) * 0.09
		for j in 2:
			var leaf := k.ball(wall, 0.075, Vector3(x + side + (j - 0.5) * 0.15, y - j * 0.04, 0.12 + 0.02 * ((n + j) % 3)), k.surface("leaf"), Vector3(1.0, 0.75, 0.35))
			leaf.rotation.z = (j - 0.5) * 1.2
		if n % 4 == 0: k.ball(wall, 0.03, Vector3(x + side + 0.05, y, 0.17), k.surface(["accent", "yellow", "plastic"][n % 3]))
		y -= 0.1
		n += 1

static func _bunting(k: Kit, wall: Node3D, x0: float, x1: float, y: float) -> void:
	var count := int((x1 - x0) / 0.24)
	var last := Vector2(x0, y)
	for i in count + 1:
		var t := float(i) / count
		var p := Vector2(lerpf(x0, x1, t), y - 0.13 * absf(sin(t * PI * roundf((x1 - x0) / 2.2))))
		if i > 0:
			_bar(k, wall, last, p, 0.05, 0.004, k.surface("dark"))
			var flag := k.cyl(wall, 0.0, 0.17, Vector3.ZERO, k.surface(["accent", "yellow", "accent2", "fabric", "plastic"][i % 5]), 0.082)
			flag.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, 0.08)), Vector3((p.x + last.x) / 2, (p.y + last.y) / 2 - 0.085, 0.055))
		last = p

static func _kite(k: Kit, wall: Node3D, pos: Vector3, size := 1.0) -> void:
	var n := Node3D.new()
	n.position = pos
	n.scale = Vector3.ONE * size
	n.rotation.z = -0.5
	wall.add_child(n)
	# Four colored triangles, each a very flat cone.
	for p in [[1, 1, "accent"], [-1, 1, "yellow"], [1, -1, "accent2"], [-1, -1, "fabric"]]:
		for i in 6:
			var part := (i + 0.5) / 6.0
			var tall := 0.26 if p[1] > 0 else 0.42
			k.box(n, Vector3(0.24 * (1.0 - part), tall / 6.0 + 0.002, 0.014), Vector3(p[0] * 0.12 * (1.0 - part), p[1] * part * tall - tall / 12.0, 0), k.surface(p[2]), 0.0)
	_bar(k, n, Vector2(-0.24, 0), Vector2(0.24, 0), 0.012, 0.007, k.surface("wood2"))
	_bar(k, n, Vector2(0, -0.42), Vector2(0, 0.26), 0.012, 0.007, k.surface("wood2"))
	for i in 5:
		var at := Vector2(0.05 * sin(i * 1.7), -0.5 - i * 0.11)
		for s in [-1, 1]:
			k.box(n, Vector3(0.06, 0.035, 0.01), Vector3(at.x + s * 0.035, at.y, 0), k.surface(["yellow", "accent", "accent2"][i % 3]), 0.004).rotation.z = s * 0.4

## cord: how long the string above it is, 0 for one that sticks to the wall.
static func _cloud(k: Kit, wall: Node3D, pos: Vector3, size: float, cord := 0.0) -> void:
	if cord > 0.0: k.box(wall, Vector3(0.006, cord, 0.006), pos, k.surface("trim"), 0.0)
	for c in [[-0.17, -0.02, 0.1], [-0.04, 0.045, 0.14], [0.11, 0.015, 0.115], [0.22, -0.03, 0.075]]:
		k.ball(wall, c[2] * size, pos + Vector3(c[0], c[1], 0) * size, k.surface("plastic"), Vector3(1, 0.85, 0.5))

static func _rainbow(k: Kit, wall: Node3D, x: float, y: float, size := 1.0) -> void:
	var bands := ["fabric", "accent", "yellow", "leaf", "accent2"]
	for b in bands.size():
		var r := (0.58 - b * 0.075) * size
		for n in 15:
			var a := PI * (n + 0.5) / 15.0
			var piece := k.box(wall, Vector3(0.075 * size, PI * r / 15.0 + 0.012, 0.03), Vector3.ZERO, k.surface(bands[b]), 0.006)
			piece.position = Vector3(x + cos(a) * r, y + sin(a) * r, 0.05)
			piece.rotation.z = a
	for s in [-1, 1]: _cloud(k, wall, Vector3(x + s * 0.44 * size, y - 0.02, 0.07), 0.8 * size)

## A wooden train on a shelf that runs along the wall.
static func _train(k: Kit, wall: Node3D, x0: float, x1: float, y: float) -> void:
	k.box(wall, Vector3(x1 - x0, 0.03, 0.2), Vector3((x0 + x1) / 2, y, 0.1), k.surface("wood"), 0.008)
	for z in [0.06, 0.15]: k.box(wall, Vector3(x1 - x0 - 0.04, 0.012, 0.012), Vector3((x0 + x1) / 2, y + 0.03, z), k.metal(), 0.0)
	var n := Node3D.new()
	n.position = Vector3(x0 + (x1 - x0) * 0.42, y + 0.042, 0.105)
	wall.add_child(n)
	k.box(n, Vector3(0.3, 0.06, 0.12), Vector3(0, 0.03, 0), k.surface("dark"), 0.01)
	var boiler := k.cyl(n, 0.055, 0.19, Vector3.ZERO, k.surface("accent2"))
	boiler.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.05, 0.145, 0))
	k.box(n, Vector3(0.11, 0.18, 0.13), Vector3(-0.1, 0.09, 0), k.surface("accent"), 0.012)
	k.box(n, Vector3(0.14, 0.025, 0.16), Vector3(-0.1, 0.27, 0), k.surface("yellow"), 0.01)
	k.cyl(n, 0.018, 0.08, Vector3(0.1, 0.19, 0), k.surface("dark"), 0.03)
	k.ball(n, 0.014, Vector3(0.15, 0.145, 0), k.led("yellow", 0))
	for i in 3: k.ball(n, 0.03 + i * 0.01, Vector3(0.09 - i * 0.07, 0.32 + i * 0.05, 0), k.surface("plastic"))
	for c in 4:
		var x := -0.33 - c * 0.31
		k.box(n, Vector3(0.26, 0.09 if c < 3 else 0.05, 0.13), Vector3(x, 0.04, 0), k.surface(["yellow", "fabric", "leaf", "wood2"][c]), 0.012)
		match c:
			0: for i in 3: k.ball(n, 0.035, Vector3(x - 0.07 + i * 0.07, 0.145, 0), k.surface(["accent", "accent2", "plastic"][i]))
			1: load("res://src/world/rooms.gd")._plant(k, n, Vector3(x, 0.11, 0), 0.6)
			2: k.box(n, Vector3(0.12, 0.1, 0.1), Vector3(x, 0.13, 0), k.surface("dark"), 0.01)     # Somebody ordered a server.
			3: k.ball(n, 0.05, Vector3(x, 0.13, 0), k.surface(load("res://src/core/pets.gd").coat(k.pet).main), Vector3(1.4, 0.9, 0.9))
	for i in 10:
		var wheel := k.cyl(n, 0.027, 0.15, Vector3.ZERO, k.surface("darker"))
		wheel.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.1 - i * 0.155, 0.028, 0))

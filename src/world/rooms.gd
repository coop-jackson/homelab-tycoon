extends RefCounted
## Builds room shells and their decoration. Walls are separate so the ones facing the camera can hide.

const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const WALL_H := 2.6
const T := 0.14

static func build(k: Kit, room: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var w := float(room.size[0])
	var d := float(room.size[1])
	var look: Dictionary = {
		"bedroom": {"wall": ["wall", "wall2", 4], "floor": ["floor", "floor2", 1]},
		"garage": {"wall": ["concrete", "concrete2", 0], "floor": ["concrete", "concrete2", 2]},
		"basement": {"wall": ["brick", "mortar", 3], "floor": ["concrete", "concrete2", 6]},
		"office": {"wall": ["paper", "wall", 4], "floor": ["accent2", "concrete", 20], "height": 2.8},
		"warehouse": {"wall": ["fabric2", "wall2", 21], "floor": ["concrete", "concrete2", 2], "height": 3.7},
		"datacenter": {"wall": ["dark", "darker", 8], "floor": ["plastic", "metal", 22], "height": 3.2},
	}[room.id]
	var high: float = look.get("height", WALL_H)
	var floor_mat := k.surface(look.floor[0], look.floor[1], look.floor[2])
	k.box(root, Vector3(w + T * 2, 0.3, d + T * 2), Vector3(w / 2, -0.32, d / 2), k.surface("trim"), 0.02)
	k.box(root, Vector3(w, 0.02, d), Vector3(w / 2, -0.02, d / 2), floor_mat, 0.0)

	var walls := []
	var wall_mat := k.surface(look.wall[0], look.wall[1], look.wall[2])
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
		k.box(wall, Vector3(s.len + T * 2, high, T), Vector3(0, 0, -T / 2), wall_mat, 0.0)
		k.box(wall, Vector3(s.len + T * 2, 0.05, T + 0.02), Vector3(0, high, -T / 2), k.surface("trim"), 0.01)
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
	return {"root": root, "walls": walls, "lamps": lamps, "beam": beam, "height": high}

static func _no_shadow(n: Node) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadow(c)

static func _window(k: Kit, wall: Node3D, x: float, y: float, w: float, h: float) -> void:
	k.quad(wall, Vector2(w, h), Vector3(x, y + h / 2, 0.012), k.screen(k.style.get("window", 2), "sky2", "sky", 1.15 if k.style.id != "neon" else 0.9))
	var trim := k.surface("trim")
	for side in [-1, 1]:
		k.box(wall, Vector3(0.07, h + 0.14, 0.06), Vector3(x + side * (w / 2 + 0.03), y - 0.07, 0.02), trim, 0.012)
	k.box(wall, Vector3(w + 0.13, 0.07, 0.06), Vector3(x, y + h, 0.02), trim, 0.012)
	k.box(wall, Vector3(w + 0.26, 0.05, 0.16), Vector3(x, y - 0.08, 0.06), trim, 0.012)
	k.box(wall, Vector3(0.035, h, 0.03), Vector3(x, y, 0.02), trim, 0.0)
	k.box(wall, Vector3(w, 0.035, 0.03), Vector3(x, y + h * 0.5, 0.02), trim, 0.0)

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
	root.add_child(bed)
	k.box(bed, Vector3(1.7, 0.2, 2.7), Vector3(0, 0.1, 0), k.surface("wood2"), 0.03)
	k.box(bed, Vector3(1.75, 0.95, 0.09), Vector3(0, 0, -1.36), k.surface("wood"), 0.04)
	k.box(bed, Vector3(1.6, 0.2, 2.6), Vector3(0, 0.28, 0), k.surface("plastic"), 0.08)
	k.box(bed, Vector3(1.68, 0.16, 1.75), Vector3(0, 0.37, 0.47), k.surface("fabric"), 0.07)
	k.box(bed, Vector3(1.69, 0.1, 0.32), Vector3(0, 0.45, -0.38), k.surface("fabric2"), 0.045)
	for x in [-0.4, 0.4]:
		var pillow := k.box(bed, Vector3(0.62, 0.15, 0.4), Vector3(x, 0.46, -0.98), k.surface("fabric2"), 0.07)
		pillow.rotation.x = 0.22
	# Rug.
	var rug := k.box(root, Vector3(2.0, 0.012, 1.3), Vector3(1.55, 0.0, 2.35), k.surface("fabric2", "accent", 5), 0.004)
	rug.rotation.y = 0.0
	# Back wall: window above the desk, pictures and a shelf above the bed. Wall x = room x - w/2.
	_window(k, walls.z0, -1.25, 1.3, 1.15, 0.85)
	_plant(k, walls.z0, Vector3(-0.86, 1.27, 0.09), 0.8)
	k.box(walls.z0, Vector3(1.3, 0.035, 0.2), Vector3(1.35, 1.62, 0.1), k.surface("wood"), 0.01)
	_books(k, walls.z0, Vector3(0.76, 1.655, 0.1), 11)
	_plant(k, walls.z0, Vector3(1.84, 1.655, 0.1), 0.95)
	k.box(walls.z0, Vector3(0.1, 0.12, 0.1), Vector3(1.45, 1.655, 0.1), k.surface("yellow"), 0.02)
	_poster(k, walls.z0, Vector3(0.15, 1.28, 0.01), 0.52, 0.74)
	_fairy_lights(k, walls.z0, -2.45, 2.45, 2.44, 4)
	# Side wall: door and pennants. Wall x runs toward -z on this side.
	var dw := walls.x0 as Node3D
	k.box(dw, Vector3(0.96, 2.08, 0.05), Vector3(-1.2, 0, 0.0), k.surface("trim"), 0.012)
	k.box(dw, Vector3(0.82, 1.98, 0.05), Vector3(-1.2, 0.02, 0.02), k.surface("wood"), 0.01)
	for y in [0.2, 1.08]:
		k.box(dw, Vector3(0.56, 0.72, 0.012), Vector3(-1.2, y, 0.045), k.surface("wood2"), 0.006)
	k.ball(dw, 0.035, Vector3(-0.88, 1.0, 0.08), k.metal("yellow"))
	for i in 7:
		var flag := k.box(dw, Vector3(0.13, 0.15, 0.008), Vector3(-0.25 + i * 0.27, 1.98 - 0.09 * sin(PI * i / 6.0), 0.02), k.surface(["accent", "yellow", "accent2"][i % 3]), 0.0)
		flag.rotation.z = 0.785
	k.box(dw, Vector3(0.62, 0.44, 0.03), Vector3(0.75, 1.2, 0.015), k.surface("dark"), 0.01)
	k.box(dw, Vector3(0.56, 0.38, 0.012), Vector3(0.75, 1.23, 0.03), k.surface("accent2"), 0.0)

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
	k.box(root, Vector3(1.9, 0.07, 0.8), Vector3(6.0, 0.82, 0.45), k.surface("wood"), 0.012)
	for x in [5.12, 6.88]:
		k.box(root, Vector3(0.08, 0.82, 0.7), Vector3(x, 0, 0.45), k.surface("wood2"), 0.01)
	k.box(root, Vector3(1.7, 0.04, 0.6), Vector3(6.0, 0.25, 0.45), k.surface("wood2"), 0.01)
	for b in [[5.4, 0.29, 0.42, 0.3, "wood"], [5.95, 0.29, 0.5, 0.36, "paper"], [6.5, 0.29, 0.42, 0.26, "wood"]]:
		k.box(root, Vector3(b[2], b[3], 0.42), Vector3(b[0], b[1], 0.45), k.surface(b[4]), 0.012)
	k.box(root, Vector3(0.44, 0.2, 0.22), Vector3(5.5, 0.89, 0.4), k.surface("accent"), 0.02)
	k.box(root, Vector3(0.3, 0.03, 0.03), Vector3(5.5, 1.1, 0.4), k.surface("dark"), 0.01)
	_plant(k, root, Vector3(6.65, 0.89, 0.35), 1.1)
	# Pegboard with tools.
	var z := walls.z0 as Node3D
	k.box(z, Vector3(1.8, 0.9, 0.03), Vector3(2.5, 1.2, 0.015), k.surface("wood"), 0.008)
	for i in 6:
		k.box(z, Vector3(0.035, 0.34 + 0.08 * (i % 3), 0.03), Vector3(1.85 + i * 0.2, 1.4, 0.045), k.surface(["accent", "yellow", "accent2"][i % 3]), 0.008)
		k.box(z, Vector3(0.09, 0.08, 0.03), Vector3(1.85 + i * 0.2, 1.72 + 0.08 * (i % 3), 0.045), k.metal(), 0.008)
	_window(k, z, -2.0, 1.45, 1.1, 0.6)
	_sign(k, z, "UPTIME", Vector3(0.2, 2.24, 0.05), 0.3, "led_busy")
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
	k.cyl(root, 0.42, 0.004, Vector3(2.7, 0.0, 3.6), k.surface("concrete2"))
	for x in [1.8, 5.2]:
		_strip_light(k, z, Vector3(x - w / 2, 2.4, 0.16))

static func _strip_light(k: Kit, wall: Node3D, pos: Vector3) -> void:
	k.box(wall, Vector3(1.3, 0.05, 0.12), pos, k.surface("metal"), 0.01)
	k.box(wall, Vector3(1.2, 0.03, 0.07), pos + Vector3(0, -0.03, 0.01), k.led("trim", 0), 0.0)

static func _basement(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> void:
	# Water heater on tile (8,0), breaker panel and boxes on (8,1).
	k.cyl(root, 0.34, 1.7, Vector3(8.5, 0.08, 0.5), k.surface("plastic"))
	k.cyl(root, 0.35, 0.05, Vector3(8.5, 0.5, 0.5), k.metal("metal2"))
	k.cyl(root, 0.3, 0.08, Vector3(8.5, 1.78, 0.5), k.metal("metal2"), 0.12)
	k.cyl(root, 0.045, 0.75, Vector3(8.4, 1.84, 0.45), k.metal("accent"))
	k.cyl(root, 0.045, 0.75, Vector3(8.62, 1.84, 0.45), k.metal("fabric"))
	k.box(root, Vector3(0.6, 0.45, 0.6), Vector3(8.5, 0, 1.5), k.surface("wood"), 0.015)
	k.box(root, Vector3(0.45, 0.32, 0.45), Vector3(8.45, 0.45, 1.5), k.surface("paper"), 0.012)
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
	_sign(k, z, "NO DOWNTIME BELOW", Vector3(0.3, 2.18, 0.05), 0.24, "rgb")
	for x in [2.0, 6.0]:
		_strip_light(k, z, Vector3(x - w / 2, 1.95, 0.16))
	var x0 := walls.x0 as Node3D
	_window(k, x0, -1.4, 1.75, 1.0, 0.42)
	_window(k, x0, 1.2, 1.75, 1.0, 0.42)
	k.box(x0, Vector3(0.5, 0.75, 0.1), Vector3(-0.1, 1.0, 0.05), k.surface("metal"), 0.015)
	k.box(x0, Vector3(0.42, 0.66, 0.02), Vector3(-0.1, 1.045, 0.11), k.surface("metal2"), 0.008)
	k.quad(x0, Vector2(0.05, 0.05), Vector3(0.04, 1.62, 0.125), k.led("led_ok", 0))

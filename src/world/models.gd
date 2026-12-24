extends RefCounted
## Every buildable thing, made from simple shapes. Fronts face +z.
## state: "ok", "bad" (needs repair) or "off" (no power).

const Kit := preload("res://src/world/kit.gd")
const Content := preload("res://src/core/content.gd")
const Decor := preload("res://src/world/decor.gd")

## Where each slot sits on a piece of furniture: bottom center of the slot, plus its height and width.
static func slot_info(type: String, slot: int) -> Dictionary:
	match type:
		"desk": return {"pos": Vector3(-0.62 + slot * 0.6, 0.74, -0.08), "w": 0.5, "h": 0.5, "d": 0.5}
		"shelf": return {"pos": Vector3(0, 0.14 + slot * 0.55, 0), "w": 0.76, "h": 0.5, "d": 0.5}
		"mini_rack": return {"pos": Vector3(0, 0.36 + slot * 0.17, 0.02), "w": 0.46, "h": 0.17, "d": 0.42}
		"open_rack": return {"pos": Vector3(0, 0.16 + slot * 0.22, 0.02), "w": 0.66, "h": 0.22, "d": 0.7}
		"full_rack": return {"pos": Vector3(0, 0.12 + slot * 0.15, 0.0), "w": 0.66, "h": 0.15, "d": 0.74}
	return {"pos": Vector3.ZERO, "w": 0.5, "h": 0.5, "d": 0.5}

static func is_rack(type: String) -> bool:
	return type.ends_with("_rack")

## Free slots of a rack that get a blank panel: small gaps next to machines. A rack that is mostly empty stays open.
static func gaps(type: String, slots: Array) -> Array:
	var out := []
	if not is_rack(type) or slots.count(0) == slots.size(): return out
	var most := 2 if type == "full_rack" else 1
	var run := []
	for i in slots.size() + 1:
		if i < slots.size() and slots[i] == 0:
			run.append(i)
			continue
		if run.size() <= most: out.append_array(run)
		run = []
	return out

## Those panels, in the color of the rack.
static func blanks(k: Kit, type: String, slots: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "Blanks"
	for slot in slots:
		var at := slot_info(type, slot)
		var n := k.model("blank:" + type, func(p):
			var z: float = at.d / 2.0 - 0.03
			k.box(p, Vector3(at.w - 0.02, at.h - 0.012, 0.022), Vector3(0, 0.006, z), k.surface("dark", "", 0, 0.5), 0.004)
			for i in 5: k.box(p, Vector3(at.w * 0.62, 0.007, 0.004), Vector3(0, at.h * (0.24 + i * 0.13), z + 0.011), k.surface("darker"), 0.0)
			for side in [-1, 1]: k.ball(p, 0.008, Vector3(side * (at.w * 0.5 - 0.035), at.h * 0.5, z + 0.012), k.metal()))
		n.position = at.pos
		root.add_child(n)
	return root

static func build_furniture(k: Kit, type: String, power := true) -> Node3D:
	if Content.is_decor(type):
		return Decor.build(k, type, power)
	if type in ["fan", "chiller"]:
		# These have moving parts.
		var n := Node3D.new()
		_furniture(k, n, type)
		k.flatten(n)
		return n
	return k.model(type, func(n): _furniture(k, n, type))

static func _furniture(k: Kit, n: Node3D, type: String) -> void:
	var info: Dictionary = Content.furniture()[type]
	if info.has("becomes"):
		_ready_made(k, n, info)
	match type:
		"desk": _desk(k, n)
		"shelf": _shelf(k, n)
		"mini_rack": _rack(k, n, 0.54, 0.48, 0.36, 5 * 0.17, false)
		"open_rack": _rack(k, n, 0.76, 0.74, 0.16, 8 * 0.22, false)
		"full_rack": _rack(k, n, 0.8, 0.86, 0.12, 14 * 0.15, true)
		"fan": _fan(k, n)
		"portable_ac": _portable_ac(k, n)
		"rack_ac": _rack_ac(k, n)
		"row_ac": _row_ac(k, n)
		"generator": _generator(k, n)
		"chiller": _chiller(k, n)
		"quantum": _quantum(k, n)

## A rack with its contents, for the shop picture and while placing.
static func _ready_made(k: Kit, n: Node3D, info: Dictionary) -> void:
	_furniture(k, n, info.becomes)
	var slot := 0
	for part in info.contains:
		var at := slot_info(info.becomes, slot)
		var span := int(Content.hardware()[part].slots)
		var holder := Node3D.new()
		holder.position = at.pos
		n.add_child(holder)
		_device(k, holder, part, at, true, span, "ok")
		slot += span

static func _desk(k: Kit, n: Node3D) -> void:
	var wood := k.surface("wood")
	k.box(n, Vector3(1.86, 0.05, 0.86), Vector3(0, 0.69, 0), wood, 0.02)
	for x in [-0.86, 0.86]:
		for z in [-0.36, 0.36]:
			k.box(n, Vector3(0.06, 0.69, 0.06), Vector3(x, 0, z), k.surface("wood2"), 0.01)
	# Drawer block.
	k.box(n, Vector3(0.42, 0.44, 0.72), Vector3(0.6, 0.24, 0), k.surface("wood2"), 0.015)
	for y in [0.27, 0.48]:
		k.box(n, Vector3(0.38, 0.17, 0.02), Vector3(0.6, y, 0.36), wood, 0.008)
		k.box(n, Vector3(0.1, 0.02, 0.03), Vector3(0.6, y + 0.08, 0.375), k.metal(), 0.005)
	# Mug and lamp share the back edge.
	k.cyl(n, 0.035, 0.09, Vector3(0.36, 0.74, 0.3), k.surface("accent"))
	k.cyl(n, 0.07, 0.02, Vector3(0.85, 0.74, -0.32), k.surface("accent2"))
	k.cyl(n, 0.012, 0.42, Vector3(0.85, 0.75, -0.32), k.metal("metal2"))
	var shade := k.cyl(n, 0.1, 0.12, Vector3(0.79, 1.12, -0.26), k.surface("accent2"), 0.045)
	shade.rotation = Vector3(0.35, 0, 0.35)
	k.ball(n, 0.04, Vector3(0.765, 1.12, -0.235), k.led("yellow", 0))

static func _shelf(k: Kit, n: Node3D) -> void:
	var pole := k.metal("metal")
	for x in [-0.42, 0.42]:
		for z in [-0.3, 0.3]:
			k.cyl(n, 0.016, 1.74, Vector3(x, 0, z), pole)
	for y in [0.1, 0.65, 1.2]:
		k.box(n, Vector3(0.88, 0.03, 0.64), Vector3(0, y, 0), k.surface("metal2"), 0.008)
		k.box(n, Vector3(0.88, 0.04, 0.015), Vector3(0, y + 0.01, 0.315), pole, 0.004)
	k.box(n, Vector3(0.88, 0.03, 0.64), Vector3(0, 1.7, 0), k.surface("metal2"), 0.008)
	# A storage bin on top.
	k.box(n, Vector3(0.36, 0.2, 0.3), Vector3(-0.18, 1.73, 0), k.surface("accent2"), 0.02)
	k.box(n, Vector3(0.24, 0.12, 0.26), Vector3(0.22, 1.73, 0.02), k.surface("wood"), 0.01)

static func _rack(k: Kit, n: Node3D, w: float, d: float, base: float, inner: float, closed: bool) -> void:
	var frame := k.surface("darker", "", 0, 0.5) if closed else k.surface("dark", "", 0, 0.5)
	var top := base + inner
	var post := 0.045
	for x in [-w * 0.5 + post * 0.5, w * 0.5 - post * 0.5]:
		for z in [-d * 0.5 + post * 0.5, d * 0.5 - post * 0.5]:
			k.box(n, Vector3(post, top + 0.05, post), Vector3(x, 0.03, z), frame, 0.006)
		k.box(n, Vector3(post, 0.045, d), Vector3(x, 0.03, 0), frame, 0.006)
		k.box(n, Vector3(post, 0.045, d), Vector3(x, top + 0.04, 0), frame, 0.006)
	for z in [-d * 0.5 + post * 0.5, d * 0.5 - post * 0.5]:
		k.box(n, Vector3(w, 0.045, post), Vector3(0, top + 0.04, z), frame, 0.006)
	k.box(n, Vector3(w, 0.05, d), Vector3(0, base - 0.055, 0), frame, 0.008)
	for x in [-w * 0.4, w * 0.4]:
		for z in [-d * 0.4, d * 0.4]:
			k.cyl(n, 0.025, 0.035, Vector3(x, 0, z), k.surface("metal2"))
	if closed:
		k.box(n, Vector3(w, 0.03, d), Vector3(0, top + 0.07, 0), frame, 0.01)
		for x in [-w * 0.5, w * 0.5]:
			k.box(n, Vector3(0.015, top - 0.05, d - 0.06), Vector3(x, 0.09, 0), k.surface("dark", "", 0, 0.5), 0.004)
		# Glass door. Closed, because long rows of open doors look busy.
		var door := Node3D.new()
		door.position = Vector3(-w * 0.5, 0.1, d * 0.5)
		door.rotation.y = 0.0
		n.add_child(door)
		k.box(door, Vector3(w - 0.05, top - 0.08, 0.012), Vector3(w * 0.5, 0, 0), k.glass(), 0.0)
		for y in [0.0, top - 0.1]:
			k.box(door, Vector3(w - 0.03, 0.03, 0.022), Vector3(w * 0.5, y, 0), frame, 0.004)
		for x in [0.02, w - 0.03]:
			k.box(door, Vector3(0.025, top - 0.08, 0.022), Vector3(x, 0, 0), frame, 0.004)
		k.quad(n, Vector2(w * 0.7, 0.012), Vector3(0, top + 0.085, d * 0.5 + 0.004), k.led("led_busy", 0))
	else:
		# Cable bundle down one side.
		k.cyl(n, 0.018, top - 0.1, Vector3(w * 0.5 + 0.01, 0.05, -d * 0.32), k.surface("accent2"))
		k.cyl(n, 0.014, top - 0.2, Vector3(w * 0.5 + 0.012, 0.05, -d * 0.24), k.surface("yellow"))

static func _fan(k: Kit, n: Node3D) -> void:
	k.cyl(n, 0.2, 0.04, Vector3.ZERO, k.surface("dark"))
	k.cyl(n, 0.02, 0.8, Vector3(0, 0.03, 0), k.metal("metal"))
	var head := Node3D.new()
	head.position = Vector3(0, 0.95, 0.04)
	n.add_child(head)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.24
	torus.outer_radius = 0.28
	torus.ring_segments = 12
	torus.rings = 32
	ring.mesh = torus
	ring.rotation.x = PI / 2
	ring.material_override = k.surface("plastic")
	head.add_child(ring)
	var hub := k.cyl(head, 0.06, 0.16, Vector3(0, -0.08, -0.03), k.surface("accent"))
	hub.rotation.x = PI / 2
	var blades := Node3D.new()
	blades.name = "Spin"
	head.add_child(blades)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = i * PI / 2
		blades.add_child(arm)
		var b := k.box(arm, Vector3(0.11, 0.19, 0.012), Vector3(0, 0.04, 0.03), k.surface("accent2"), 0.005)
		b.rotation.y = 0.5
	for i in 3:
		var bar := k.box(head, Vector3(0.012, 0.52, 0.012), Vector3(0, -0.26, 0.055), k.surface("plastic"), 0.0)
		bar.position = Vector3(0, 0, 0.06)
		bar.rotation.z = i * PI / 3

static func _portable_ac(k: Kit, n: Node3D) -> void:
	k.box(n, Vector3(0.48, 0.82, 0.42), Vector3(0, 0.05, 0), k.surface("plastic"), 0.05)
	for i in 5:
		k.box(n, Vector3(0.36, 0.018, 0.02), Vector3(0, 0.56 + i * 0.04, 0.205), k.surface("metal2"), 0.004)
	k.box(n, Vector3(0.36, 0.26, 0.012), Vector3(0, 0.16, 0.206), k.surface("metal"), 0.004)
	k.quad(n, Vector2(0.12, 0.04), Vector3(0, 0.5, 0.214), k.led("led_busy", 0))
	for i in 5:
		k.cyl(n, 0.075, 0.05, Vector3(0, 0.62 + i * 0.075, -0.25 - i * 0.012), k.surface("metal" if i % 2 else "plastic"))
	for x in [-0.18, 0.18]:
		for z in [-0.14, 0.14]:
			k.ball(n, 0.035, Vector3(x, 0.035, z), k.surface("darker"))

static func _rack_ac(k: Kit, n: Node3D) -> void:
	k.box(n, Vector3(0.62, 2.1, 0.86), Vector3(0, 0.03, 0), k.surface("plastic"), 0.02)
	k.box(n, Vector3(0.52, 1.5, 0.02), Vector3(0, 0.2, 0.425), k.surface("dark"), 0.005)
	for i in 14:
		k.box(n, Vector3(0.48, 0.03, 0.03), Vector3(0, 0.25 + i * 0.1, 0.435), k.surface("metal"), 0.004)
	k.quad(n, Vector2(0.3, 0.13), Vector3(0, 1.93, 0.432), k.screen(1, "screen_bg", "led_busy"))
	k.quad(n, Vector2(0.5, 0.014), Vector3(0, 1.8, 0.434), k.led("led_busy", 0))

## Two tiles wide. The snowman is not load-bearing.
static func _row_ac(k: Kit, n: Node3D) -> void:
	k.box(n, Vector3(1.86, 1.72, 0.8), Vector3(0, 0.08, 0), k.surface("plastic"), 0.04)
	k.box(n, Vector3(1.78, 0.08, 0.74), Vector3(0, 0.0, 0), k.surface("dark"), 0.01)
	k.box(n, Vector3(1.86, 0.07, 0.82), Vector3(0, 1.5, 0), k.surface("accent2"), 0.01)
	for x in [-0.46, 0.46]:
		k.box(n, Vector3(0.8, 1.16, 0.02), Vector3(x, 0.24, 0.395), k.surface("dark"), 0.01)
		for i in 9:
			var fin := k.box(n, Vector3(0.74, 0.07, 0.014), Vector3(x, 0.28 + i * 0.12, 0.412), k.surface("metal"), 0.004)
			fin.rotation.x = 0.5
		k.quad(n, Vector2(0.74, 0.016), Vector3(x, 0.215, 0.407), k.led("led_busy", 0))
	k.quad(n, Vector2(0.24, 0.11), Vector3(-0.7, 1.68, 0.402), k.screen(1, "screen_bg", "led_busy"))
	k.quad(n, Vector2(0.03, 0.03), Vector3(-0.5, 1.68, 0.402), k.led("led_ok", 0))
	for i in 2:
		var pipe := k.cyl(n, 0.05, 0.5, Vector3(0.62 + i * 0.16, 1.78, -0.24), k.metal(["accent", "fabric"][i]))
		pipe.position.y = 2.02
		k.cyl(n, 0.064, 0.05, Vector3(0.62 + i * 0.16, 1.8, -0.24), k.metal("metal2"))
	# Snowman.
	var snow := k.surface("plastic")
	k.ball(n, 0.1, Vector3(-0.3, 1.88, 0.1), snow, Vector3(1, 0.9, 1))
	k.ball(n, 0.07, Vector3(-0.3, 2.0, 0.1), snow)
	var nose := k.cyl(n, 0.013, 0.06, Vector3(-0.3, 1.97, 0.18), k.surface("accent"), 0.0)
	nose.rotation.x = PI / 2
	for side in [-1, 1]:
		k.ball(n, 0.009, Vector3(-0.3 + side * 0.025, 2.02, 0.163), k.surface("darker"))
	k.cyl(n, 0.074, 0.025, Vector3(-0.3, 1.93, 0.1), k.surface("fabric"))
	k.cyl(n, 0.065, 0.012, Vector3(-0.3, 2.055, 0.1), k.surface("dark"))
	k.cyl(n, 0.042, 0.06, Vector3(-0.3, 2.06, 0.1), k.surface("dark"))

static func _generator(k: Kit, n: Node3D) -> void:
	# Fuel tank with skids, then the engine box with louvers.
	for z in [-0.32, 0.32]:
		k.box(n, Vector3(1.88, 0.09, 0.1), Vector3(0, 0, z), k.surface("darker"), 0.01)
	k.box(n, Vector3(1.8, 0.24, 0.76), Vector3(0, 0.08, 0), k.surface("dark"), 0.02)
	k.box(n, Vector3(1.78, 0.86, 0.74), Vector3(0, 0.33, 0), k.surface("yellow"), 0.05)
	k.box(n, Vector3(1.8, 0.05, 0.76), Vector3(0, 1.17, 0), k.surface("dark"), 0.015)
	for x in [-0.28, 0.24]:
		k.box(n, Vector3(0.44, 0.6, 0.02), Vector3(x, 0.44, 0.368), k.surface("dark"), 0.01)
		for i in 7:
			var fin := k.box(n, Vector3(0.4, 0.06, 0.012), Vector3(x, 0.47 + i * 0.078, 0.38), k.surface("yellow"), 0.004)
			fin.rotation.x = 0.55
	# Control panel, warning stripes and a green light for good news.
	k.box(n, Vector3(0.32, 0.5, 0.03), Vector3(0.68, 0.52, 0.365), k.surface("metal"), 0.012)
	k.quad(n, Vector2(0.24, 0.13), Vector3(0.68, 0.91, 0.383), k.screen(1))
	for i in 3:
		k.ball(n, 0.018, Vector3(0.61 + i * 0.07, 0.76, 0.386), k.led(["led_ok", "yellow", "led_bad"][i], 0) if i == 0 else k.surface(["", "yellow", "accent"][i]))
	k.cyl(n, 0.03, 0.02, Vector3(0.68, 0.61, 0.375), k.surface("accent")).rotation.x = PI / 2
	for i in 6:
		var stripe := k.box(n, Vector3(0.07, 0.17, 0.012), Vector3(-0.78 + i * 0.11, 0.1, 0.378), k.surface("yellow" if i % 2 == 0 else "darker"), 0.0)
		stripe.rotation.z = -0.5
	k.box(n, Vector3(0.03, 0.44, 0.44), Vector3(-0.89, 0.52, 0), k.surface("dark"), 0.01)
	# Exhaust with a rain cap.
	k.cyl(n, 0.055, 0.42, Vector3(-0.62, 1.2, -0.14), k.metal("metal2"))
	k.cyl(n, 0.075, 0.18, Vector3(-0.62, 1.3, -0.14), k.metal("metal"))
	var cap := k.cyl(n, 0.075, 0.02, Vector3(-0.6, 1.66, -0.14), k.metal("metal2"))
	cap.rotation.z = -0.5
	# Someone left their lunch on it, to keep it warm.
	k.box(n, Vector3(0.26, 0.13, 0.17), Vector3(0.42, 1.22, 0.06), k.surface("accent"), 0.03)
	k.box(n, Vector3(0.1, 0.02, 0.03), Vector3(0.42, 1.355, 0.06), k.surface("dark"), 0.008)

static func _chiller(k: Kit, n: Node3D) -> void:
	k.box(n, Vector3(1.8, 0.1, 1.8), Vector3.ZERO, k.surface("dark"), 0.02)
	k.box(n, Vector3(1.86, 1.0, 1.86), Vector3(0, 0.1, 0), k.surface("plastic"), 0.05)
	k.box(n, Vector3(1.88, 0.06, 1.88), Vector3(0, 1.06, 0), k.surface("accent2"), 0.02)
	for side in 4:
		var face := Node3D.new()
		face.rotation.y = side * PI / 2
		n.add_child(face)
		k.box(face, Vector3(1.6, 0.68, 0.02), Vector3(0, 0.24, 0.925), k.surface("metal2"), 0.01)
		for i in 15:
			k.box(face, Vector3(0.05, 0.62, 0.02), Vector3(-0.72 + i * 0.103, 0.27, 0.938), k.surface("metal"), 0.004)
	k.quad(n, Vector2(0.26, 0.09), Vector3(-0.68, 1.0, 0.934), k.screen(1, "screen_bg", "led_busy"))
	for x in [-0.45, 0.45]:
		k.cyl(n, 0.42, 0.16, Vector3(x, 1.12, 0.0), k.surface("metal"), 0.39)
		k.cyl(n, 0.37, 0.012, Vector3(x, 1.27, 0.0), k.surface("darker"))
		var top := Node3D.new()
		top.position = Vector3(x, 1.3, 0.0)
		top.rotation.x = -PI / 2
		n.add_child(top)
		var blades := Node3D.new()
		blades.name = "Spin"
		top.add_child(blades)
		for i in 5:
			var arm := Node3D.new()
			arm.rotation.z = i * TAU / 5.0
			blades.add_child(arm)
			var b := k.box(arm, Vector3(0.15, 0.28, 0.012), Vector3(0, 0.07, 0), k.surface("accent2"), 0.005)
			b.rotation.y = 0.4
		k.flatten(blades)
		k.cyl(n, 0.07, 0.05, Vector3(x, 1.29, 0.0), k.surface("accent"))
		for i in 2:
			var bar := k.box(n, Vector3(0.8, 0.014, 0.02), Vector3(x, 1.345, 0.0), k.surface("metal2"), 0.0)
			bar.rotation.y = PI / 4 + i * PI / 2
	for i in 2:
		k.cyl(n, 0.07, 0.34, Vector3(0.6 + i * 0.2, 1.1, -0.72), k.metal(["accent", "fabric"][i]))
		k.cyl(n, 0.088, 0.04, Vector3(0.6 + i * 0.2, 1.4, -0.72), k.metal("metal2"))
	# A hat, blown off and landed.
	k.cyl(n, 0.13, 0.015, Vector3(-0.62, 1.12, 0.72), k.surface("wood"))
	k.cyl(n, 0.075, 0.08, Vector3(-0.62, 1.13, 0.72), k.surface("wood"), 0.06)
	k.cyl(n, 0.077, 0.02, Vector3(-0.62, 1.138, 0.72), k.surface("accent"))

## The golden chandelier that everybody photographs.
static func _quantum(k: Kit, n: Node3D) -> void:
	var gold := k.metal("yellow")
	k.cyl(n, 0.46, 0.08, Vector3.ZERO, k.surface("dark"))
	k.cyl(n, 0.42, 0.02, Vector3(0, 0.08, 0), k.surface("plastic"))
	k.quad(n, Vector2(0.3, 0.012), Vector3(0, 0.05, 0.462), k.led("led_busy", 0))
	for i in 3:
		var a := i * TAU / 3.0 + 0.5
		k.cyl(n, 0.022, 2.1, Vector3(cos(a) * 0.4, 0.08, sin(a) * 0.4), k.surface("dark"))
	k.cyl(n, 0.44, 0.07, Vector3(0, 2.16, 0), k.surface("dark"))
	k.cyl(n, 0.2, 0.05, Vector3(0, 2.23, 0), k.metal("metal"))
	var steps := [[1.92, 0.33], [1.62, 0.29], [1.34, 0.25], [1.08, 0.2], [0.84, 0.15]]
	for i in steps.size():
		k.cyl(n, steps[i][1], 0.028, Vector3(0, steps[i][0], 0), gold)
		var next: float = steps[i][0] + 0.02
		var above: float = steps[i - 1][0] if i > 0 else 2.16
		for j in 6:
			var a := j * TAU / 6.0 + i * 0.3
			var r: float = steps[i][1] * 0.8
			k.cyl(n, 0.009, above - next, Vector3(cos(a) * r, next, sin(a) * r), k.metal("accent" if j % 2 else "yellow"))
	k.cyl(n, 0.07, 0.2, Vector3(0, 0.62, 0), gold)
	k.ball(n, 0.055, Vector3(0, 0.58, 0), k.led("led_busy", 0))
	for i in 3:
		k.quad(n, Vector2(0.03, 0.03), Vector3(-0.05 + i * 0.05, 2.2, 0.445), k.led("led_ok"))
	# A small sign on a stand.
	k.box(n, Vector3(0.36, 0.13, 0.02), Vector3(0, 0.18, 0.43), k.surface("paper"), 0.006)
	k.text(n, "DO NOT OBSERVE", Vector3(0, 0.245, 0.445), 0.042, k.surface("dark"))


# --- Hardware -------------------------------------------------------------------------------------

## slot is a slot_info() result. The model is built to fit it. span is how many slots it uses.
static func build_device(k: Kit, type: String, slot: Dictionary, in_rack: bool, span := 1, state := "ok") -> Node3D:
	var key := "%s|%.2f|%.2f|%.2f|%s|%d|%s" % [type, slot.w, slot.h, slot.d, in_rack, span, state]
	return k.model(key, func(n): _device(k, n, type, slot, in_rack, span, state))

static func _device(k: Kit, n: Node3D, type: String, slot: Dictionary, in_rack: bool, span: int, state: String) -> void:
	var w: float = slot.w
	var h: float = slot.h * span
	var d: float = slot.d
	if in_rack and type in ["mini_pc", "nas", "firewall", "ups_small", "usb_drive", "laptop"]:
		_tray(k, n, w, d)
	match type:
		"laptop": _laptop(k, n, state, in_rack)
		"usb_drive": _usb(k, n, state)
		"mini_pc": _mini_pc(k, n, state)
		"firewall": _firewall(k, n, state)
		"nas": _nas(k, n, state, minf(h - 0.02, 0.24))
		"ups_small": _ups_small(k, n, state, minf(h - 0.02, 0.2))
		"tower": _tower(k, n, state, false)
		"gpu_tower": _tower(k, n, state, true)
		"server_1u": _server(k, n, w, h, d, state, 1)
		"server_2u": _server(k, n, w, h, d, state, 2)
		"storage_2u": _storage(k, n, w, h, d, state)
		"gpu_4u": _gpu_server(k, n, w, h, d, state)
		"ups_rack": _ups_rack(k, n, w, h, d, state)
		"switch": _switch(k, n, w, h, d, state)
		"blade_chassis": _blades(k, n, w, h, d, state)
		"storage_4u": _dense_storage(k, n, w, h, d, state)
		"gpu_liquid": _liquid(k, n, w, h, d, state)

static func _ok(k: Kit, state: String, key := "led_ok", blink := 1) -> Material:
	match state:
		"bad": return k.led("led_bad", 2)
		"off": return k.surface("darker")
	return k.led(key, blink)

static func _lights(k: Kit, n: Node3D, at: Vector3, count: int, step: Vector3, state: String, size := 0.016) -> void:
	for i in count:
		k.quad(n, Vector2(size, size), at + step * i, _ok(k, state, "led_ok" if i % 3 != 1 else "led_busy"))

static func _screen(k: Kit, state: String, mode: int) -> Material:
	return k.screen(mode) if state == "ok" else (k.screen(0, "darker", "led_bad") if state == "bad" else k.surface("darker"))

static func _tray(k: Kit, n: Node3D, w: float, d: float) -> void:
	k.box(n, Vector3(w, 0.012, d), Vector3.ZERO, k.metal("metal2"), 0.003)

static func _laptop(k: Kit, n: Node3D, state: String, flat: bool) -> void:
	k.box(n, Vector3(0.4, 0.025, 0.27), Vector3(0, 0.005, 0.05), k.surface("metal"), 0.008)
	k.box(n, Vector3(0.34, 0.004, 0.12), Vector3(0, 0.028, 0.02), k.surface("dark"), 0.0)
	k.box(n, Vector3(0.11, 0.003, 0.06), Vector3(0, 0.028, 0.13), k.surface("metal2"), 0.0)
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.03, -0.085)
	lid.rotation.x = -0.3 if not flat else 1.45
	n.add_child(lid)
	k.box(lid, Vector3(0.4, 0.26, 0.014), Vector3.ZERO, k.surface("metal"), 0.006)
	k.quad(lid, Vector2(0.36, 0.215), Vector3(0, 0.133, 0.009), _screen(k, state, 0))

static func _usb(k: Kit, n: Node3D, state: String) -> void:
	k.box(n, Vector3(0.13, 0.035, 0.18), Vector3(0, 0.005, 0.05), k.surface("dark"), 0.012)
	k.box(n, Vector3(0.09, 0.004, 0.13), Vector3(0, 0.038, 0.05), k.surface("accent"), 0.0)
	k.quad(n, Vector2(0.03, 0.01), Vector3(0.03, 0.024, 0.142), _ok(k, state, "led_busy"))

static func _mini_pc(k: Kit, n: Node3D, state: String) -> void:
	k.box(n, Vector3(0.24, 0.075, 0.24), Vector3(0, 0.012, 0.04), k.surface("dark"), 0.018)
	k.box(n, Vector3(0.2, 0.006, 0.2), Vector3(0, 0.085, 0.04), k.surface("metal2"), 0.004)
	k.quad(n, Vector2(0.018, 0.018), Vector3(0.09, 0.05, 0.162), _ok(k, state))
	k.quad(n, Vector2(0.03, 0.012), Vector3(-0.07, 0.05, 0.162), k.surface("darker"))
	k.quad(n, Vector2(0.03, 0.012), Vector3(-0.02, 0.05, 0.162), k.surface("darker"))

static func _firewall(k: Kit, n: Node3D, state: String) -> void:
	k.box(n, Vector3(0.34, 0.06, 0.2), Vector3(0, 0.012, 0.05), k.surface("accent"), 0.01)
	for i in 5:
		k.quad(n, Vector2(0.032, 0.024), Vector3(-0.11 + i * 0.042, 0.04, 0.152), k.surface("darker"))
	_lights(k, n, Vector3(0.11, 0.044, 0.152), 2, Vector3(0.026, 0, 0), state)

static func _nas(k: Kit, n: Node3D, state: String, h: float) -> void:
	k.box(n, Vector3(0.3, h, 0.26), Vector3(0, 0.012, 0.0), k.surface("dark"), 0.014)
	var face := h - 0.03
	for i in 4:
		var x := -0.105 + i * 0.062
		k.box(n, Vector3(0.054, face, 0.012), Vector3(x, 0.027, 0.13), k.surface("metal2"), 0.003)
		k.quad(n, Vector2(0.012, 0.012), Vector3(x, face, 0.139), _ok(k, state, "led_ok" if i else "led_busy"))
	k.quad(n, Vector2(0.012, face * 0.5), Vector3(0.137, 0.02 + face * 0.5, 0.132), _ok(k, state, "led_busy", 0))

static func _ups_small(k: Kit, n: Node3D, state: String, h: float) -> void:
	k.box(n, Vector3(0.17, h, 0.32), Vector3(0, 0.012, 0), k.surface("darker"), 0.02)
	k.quad(n, Vector2(0.09, h * 0.3), Vector3(0, h * 0.7, 0.162), _screen(k, state, 1))
	k.quad(n, Vector2(0.02, 0.02), Vector3(0, h * 0.35, 0.162), _ok(k, state, "yellow", 0))

static func _tower(k: Kit, n: Node3D, state: String, gpu: bool) -> void:
	var body := k.surface("darker" if gpu else "metal")
	k.box(n, Vector3(0.22, 0.45, 0.46), Vector3(0, 0.01, 0.0), body, 0.014)
	if gpu:
		k.quad(n, Vector2(0.16, 0.42), Vector3(0, 0.235, 0.231), k.surface("dark"))
		for i in 3:
			var ring := MeshInstance3D.new()
			var t := TorusMesh.new()
			t.inner_radius = 0.046
			t.outer_radius = 0.06
			t.rings = 20
			t.ring_segments = 6
			ring.mesh = t
			ring.rotation.x = PI / 2
			ring.position = Vector3(0, 0.1 + i * 0.135, 0.236)
			ring.material_override = _ok(k, state, "rgb", 0)
			n.add_child(ring)
		# Glass side with a lit graphics card.
		var side := k.quad(n, Vector2(0.4, 0.38), Vector3(0.112, 0.24, 0), k.surface("dark"))
		side.rotation.y = PI / 2
		k.box(n, Vector3(0.012, 0.07, 0.28), Vector3(0.115, 0.2, 0.02), k.surface("metal"), 0.004)
		var bar := k.quad(n, Vector2(0.26, 0.014), Vector3(0.124, 0.29, 0.02), _ok(k, state, "rgb", 0))
		bar.rotation.y = PI / 2
	else:
		k.box(n, Vector3(0.17, 0.05, 0.012), Vector3(0, 0.37, 0.228), k.surface("metal2"), 0.003)
		k.box(n, Vector3(0.17, 0.05, 0.012), Vector3(0, 0.31, 0.228), k.surface("metal2"), 0.003)
		for i in 5:
			k.box(n, Vector3(0.15, 0.012, 0.01), Vector3(0, 0.06 + i * 0.03, 0.228), k.surface("dark"), 0.0)
		k.cyl(n, 0.016, 0.012, Vector3(0, 0.255, 0.232), k.surface("dark")).rotation.x = PI / 2
		k.quad(n, Vector2(0.018, 0.018), Vector3(0.06, 0.262, 0.236), _ok(k, state))

static func _chassis(k: Kit, n: Node3D, w: float, h: float, d: float, key := "metal2") -> float:
	k.box(n, Vector3(w - 0.03, h - 0.02, d - 0.04), Vector3(0, 0.008, -0.01), k.surface(key, "", 0, 0.5), 0.005)
	k.box(n, Vector3(w, h - 0.02, 0.014), Vector3(0, 0.008, d * 0.5 - 0.03), k.surface("dark", "", 0, 0.5), 0.004)
	var z := d * 0.5 - 0.022
	for x in [-w * 0.5 + 0.025, w * 0.5 - 0.025]:
		k.box(n, Vector3(0.018, (h - 0.02) * 0.6, 0.03), Vector3(x, h * 0.2, d * 0.5 - 0.015), k.metal(), 0.004)
	return z + 0.001

static func _server(k: Kit, n: Node3D, w: float, h: float, d: float, state: String, rows: int) -> void:
	var z := _chassis(k, n, w, h, d)
	var row_h := (h - 0.04) / rows
	for r in rows:
		var y := 0.02 + row_h * (r + 0.5)
		for i in 5:
			var x := -w * 0.5 + 0.09 + i * 0.075
			k.box(n, Vector3(0.066, row_h * 0.72, 0.012), Vector3(x, y - row_h * 0.36, z), k.metal("metal2"), 0.003)
			k.quad(n, Vector2(0.01, 0.01), Vector3(x + 0.022, y + row_h * 0.2, z + 0.008), _ok(k, state, "led_ok"))
	_lights(k, n, Vector3(w * 0.5 - 0.14, h * 0.62, z + 0.002), 4, Vector3(0.024, 0, 0), state, 0.014)
	k.quad(n, Vector2(0.09, 0.008), Vector3(w * 0.5 - 0.105, h * 0.34, z + 0.002), _ok(k, state, "led_busy", 0))

static func _storage(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "dark")
	var cw := (w - 0.1) / 4.0
	var ch := (h - 0.04) / 3.0
	for r in 3:
		for c in 4:
			var x := -w * 0.5 + 0.05 + cw * (c + 0.5)
			var y := 0.02 + ch * r
			k.box(n, Vector3(cw * 0.92, ch * 0.86, 0.014), Vector3(x, y, z), k.surface("metal"), 0.003)
			k.quad(n, Vector2(0.014, 0.014), Vector3(x + cw * 0.36, y + ch * 0.45, z + 0.009), _ok(k, state, "led_ok" if (r + c) % 4 else "led_busy"))

static func _gpu_server(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "darker")
	for i in 4:
		var x := -w * 0.5 + 0.11 + i * (w - 0.22) / 3.0
		k.box(n, Vector3(0.115, h * 0.62, 0.016), Vector3(x, h * 0.2, z), k.surface("metal2"), 0.006)
		for b in 4:
			k.quad(n, Vector2(0.085, 0.01), Vector3(x, h * 0.3 + b * h * 0.12, z + 0.01), k.surface("darker"))
		k.quad(n, Vector2(0.095, 0.014), Vector3(x, h * 0.76, z + 0.01), _ok(k, state, "rgb", 0))
	k.quad(n, Vector2(w * 0.82, 0.012), Vector3(0, h * 0.1, z + 0.004), _ok(k, state, "rgb", 0))

static func _ups_rack(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "darker")
	k.quad(n, Vector2(0.14, h * 0.4), Vector3(0, h * 0.5, z + 0.003), _screen(k, state, 1))
	for i in 5:
		k.quad(n, Vector2(0.024, 0.024), Vector3(0.13 + i * 0.032, h * 0.5, z + 0.003), _ok(k, state, "led_ok" if i < 4 else "yellow", 0))
	for i in 4:
		k.box(n, Vector3(0.2, 0.012, 0.01), Vector3(-0.2, h * 0.28 + i * 0.03, z), k.surface("metal2"), 0.0)

static func _switch(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "metal2")
	for row in 2:
		for i in 12:
			var x := -w * 0.5 + 0.08 + i * 0.038
			k.quad(n, Vector2(0.028, 0.026), Vector3(x, h * (0.3 + row * 0.38), z + 0.002), k.surface("darker"))
			k.quad(n, Vector2(0.008, 0.008), Vector3(x, h * (0.3 + row * 0.38) + 0.021, z + 0.003), _ok(k, state, "led_ok" if (i + row) % 3 else "yellow"))
	k.quad(n, Vector2(0.06, 0.008), Vector3(w * 0.5 - 0.08, h * 0.5, z + 0.003), _ok(k, state, "led_busy", 0))
	# Patch cables: out of the port, then down.
	for i in 6:
		var x := -w * 0.5 + 0.08 + i * 0.076
		var mat := k.surface(["yellow", "accent2", "accent", "fabric", "yellow", "accent2"][i])
		var out := k.cyl(n, 0.008, 0.045, Vector3(x, h * 0.28, z), mat)
		out.rotation.x = PI / 2
		out.position = Vector3(x, h * 0.3, z + 0.02)
		var down := k.cyl(n, 0.008, h * 0.42, Vector3.ZERO, mat)
		down.position = Vector3(x, h * 0.1, z + 0.041)

static func _blades(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "dark")
	var bw := (w - 0.08) / 10.0
	for i in 10:
		var x := -w * 0.5 + 0.04 + bw * (i + 0.5)
		k.box(n, Vector3(bw * 0.88, h * 0.62, 0.02), Vector3(x, h * 0.31, z), k.surface("metal"), 0.004)
		k.box(n, Vector3(bw * 0.42, h * 0.3, 0.012), Vector3(x, h * 0.4, z + 0.012), k.surface("darker"), 0.003)
		k.box(n, Vector3(bw * 0.6, 0.02, 0.022), Vector3(x, h * 0.335, z + 0.012), k.surface("accent2"), 0.004)
		k.quad(n, Vector2(0.014, 0.014), Vector3(x - 0.01, h * 0.87, z + 0.022), _ok(k, state, "led_ok" if i % 4 != 1 else "led_busy"))
		k.quad(n, Vector2(0.014, 0.014), Vector3(x + 0.012, h * 0.87, z + 0.022), _ok(k, state, "led_busy"))
	# Fans below, status light in the middle.
	for i in 5:
		var x := -w * 0.5 + 0.1 + i * (w - 0.2) / 4.0
		var fan := k.cyl(n, h * 0.095, 0.012, Vector3.ZERO, k.surface("metal2"))
		fan.position = Vector3(x, h * 0.16, z + 0.006)
		fan.rotation.x = PI / 2
		var hub := k.cyl(n, h * 0.03, 0.014, Vector3.ZERO, k.surface("darker"))
		hub.position = Vector3(x, h * 0.16, z + 0.008)
		hub.rotation.x = PI / 2
	k.quad(n, Vector2(w * 0.8, 0.008), Vector3(0, h * 0.285, z + 0.004), _ok(k, state, "led_ok", 0))

## Two deep drawers with a window full of drive lights.
static func _dense_storage(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "metal2")
	var dh := (h - 0.05) / 2.0
	for r in 2:
		var y := 0.02 + r * (dh + 0.01)
		k.box(n, Vector3(w - 0.08, dh, 0.024), Vector3(0, y, z), k.surface("plastic"), 0.006)
		k.box(n, Vector3(w * 0.62, dh * 0.42, 0.006), Vector3(-w * 0.08, y + dh * 0.44, z + 0.022), k.surface("darker"), 0.0)
		for i in 20:
			var at := Vector3(-w * 0.08 - w * 0.275 + (i % 10) * w * 0.061, y + dh * (0.57 + 0.18 * (i / 10)), z + 0.027)
			k.quad(n, Vector2(0.013, 0.013), at, _ok(k, state, "led_ok" if (i + r) % 6 else "led_busy"))
		k.box(n, Vector3(w * 0.36, 0.016, 0.024), Vector3(-w * 0.08, y + dh * 0.17, z + 0.02), k.metal("metal2"), 0.006)
		# A handwritten label.
		k.box(n, Vector3(0.1, dh * 0.34, 0.004), Vector3(w * 0.33, y + dh * 0.4, z + 0.023), k.surface("yellow" if r else "paper"), 0.0)
		k.box(n, Vector3(0.06, 0.006, 0.005), Vector3(w * 0.33, y + dh * 0.55, z + 0.0245), k.surface("dark"), 0.0)

## Eight GPU sleds between a warm and a cold pipe.
static func _liquid(k: Kit, n: Node3D, w: float, h: float, d: float, state: String) -> void:
	var z := _chassis(k, n, w, h, d, "darker")
	for r in 2:
		var y := h * (0.1 + r * 0.42)
		for i in 4:
			var x := -w * 0.5 + 0.15 + i * (w - 0.3) / 3.0
			k.box(n, Vector3(0.105, h * 0.3, 0.02), Vector3(x, y, z), k.surface("metal2"), 0.006)
			k.box(n, Vector3(0.075, h * 0.12, 0.008), Vector3(x, y + h * 0.12, z + 0.018), k.surface("dark"), 0.0)
			k.quad(n, Vector2(0.06, h * 0.07), Vector3(x, y + h * 0.18, z + 0.0275), _ok(k, state, "rgb", 0))
			k.cyl(n, 0.008, h * 0.12, Vector3(x - 0.022, y + h * 0.28, z + 0.028), k.surface("accent"))
			k.cyl(n, 0.008, h * 0.12, Vector3(x + 0.022, y + h * 0.28, z + 0.028), k.surface("fabric"))
		for side in [-1, 1]:
			var hose := k.cyl(n, 0.012, w - 0.12, Vector3.ZERO, k.metal("accent" if side < 0 else "fabric"))
			hose.position = Vector3(0, y + h * (0.375 if side < 0 else 0.42), z + 0.03)
			hose.rotation.z = PI / 2
	for side in [-1, 1]:
		k.cyl(n, 0.018, h - 0.05, Vector3(side * (w * 0.5 - 0.045), 0.02, z + 0.03), k.metal("accent" if side < 0 else "fabric"))
	k.quad(n, Vector2(w * 0.7, 0.008), Vector3(0, h * 0.045, z + 0.004), _ok(k, state, "led_busy", 0))

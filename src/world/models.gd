extends RefCounted
## Every buildable thing, made from simple shapes. Fronts face +z.
## state: "ok", "bad" (needs repair) or "off" (no power).

const Kit := preload("res://src/world/kit.gd")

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

static func build_furniture(k: Kit, type: String) -> Node3D:
	var n := Node3D.new()
	match type:
		"desk": _desk(k, n)
		"shelf": _shelf(k, n)
		"mini_rack": _rack(k, n, 0.54, 0.48, 0.36, 5 * 0.17, false)
		"open_rack": _rack(k, n, 0.76, 0.74, 0.16, 8 * 0.22, false)
		"full_rack": _rack(k, n, 0.8, 0.86, 0.12, 14 * 0.15, true)
		"fan": _fan(k, n)
		"portable_ac": _portable_ac(k, n)
		"rack_ac": _rack_ac(k, n)
	return n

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
		# The glass door stands open, hinged on the left.
		var door := Node3D.new()
		door.position = Vector3(-w * 0.5, 0.1, d * 0.5)
		door.rotation.y = -1.95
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
	torus.ring_segments = 6 if k.style.id == "retro" else 12
	torus.rings = 10 if k.style.id == "retro" else 32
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


# --- Hardware -------------------------------------------------------------------------------------

## slot is a slot_info() result. The model is built to fit it. span is how many slots it uses.
static func build_device(k: Kit, type: String, slot: Dictionary, in_rack: bool, span := 1, state := "ok") -> Node3D:
	var n := Node3D.new()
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
	return n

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

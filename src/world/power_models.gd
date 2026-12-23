extends RefCounted
## What your own power looks like from outside: panels on the roof and in the field, and everything else in the yard.
## The places come from outside.gd. Nothing here changes the rules, see src/core/energy.gd for those.

const Content := preload("res://src/core/content.gd")

## Where things stand in the yard, about 1.5 by 1.5. The turbine gets the middle.
const CORNERS := [Vector3(-0.45, 0, 0.4), Vector3(0.45, 0, 0.4), Vector3(-0.45, 0, -0.45), Vector3(0.45, 0, -0.45)]

## Shows everything that is owned. Call again after something was bought.
static func show(k: RefCounted, outside: Node3D, own: Dictionary, room: int) -> void:
	for holder in [outside.roof, outside.yard, outside.field]:
		for c in holder.get_children(): c.queue_free()
	outside.turning.clear()
	var places: Array = outside.roof_spots().map(func(t): return [outside.roof, t]) + outside.field_spots.map(func(t): return [outside.field, t])
	var many := panels(own, room, places.size())
	for n in many:
		var p: Node3D = k.model("panel", func(parts): _panel(k, parts))
		p.transform = places[n][1]
		_put(p, places[n][0], outside.LAYER)
	var corner := 0
	for id in own:
		var kind: String = Content.table("power").sources[id].kind
		if own[id] <= 0 or kind == "sun": continue
		var thing := Node3D.new()
		if kind == "wind":
			thing.transform = outside.yard_spot()
			_turbine(k, thing, outside, 1.0 if id == "windmill" else 1.25)
			_put(thing, outside.yard, outside.LAYER)
			continue
		if corner >= CORNERS.size():
			thing.free()
			continue
		thing.transform = outside.yard_spot().translated_local(CORNERS[corner])
		corner += 1
		match id:
			"battery": _battery(k, thing, mini(int(own[id]), 3))
			"cabinet": _cabinet(k, thing)
			"generator": _generator(k, thing)
			"pedals": _bike(k, thing)
			"biogas": _biogas(k, thing)
			"fuel_cell": _fuel_cell(k, thing)
			"reactor": _reactor(k, thing)
		k.flatten(thing)
		_put(thing, outside.yard, outside.LAYER)

## The layer must be set before a thing enters the scene. Changing it while a lamp shines on it crashes the engine.
static func _put(n: Node3D, holder: Node3D, layer: int) -> void:
	for m: GeometryInstance3D in n.find_children("*", "MeshInstance3D", true, false): m.layers = layer
	holder.add_child(n)

## How many of the places carry a panel. Full when the shop has no more for this room.
static func panels(own: Dictionary, room: int, places: int) -> int:
	var share := 0.0
	for id in own:
		var s: Dictionary = Content.table("power").sources[id]
		if s.kind == "sun": share += float(own[id]) / maxf(s.most[room], 25.0 if s.most[room] == 0 else 1.0)
	return clampi(ceili(places * share), 0, places)

static func _panel(k: RefCounted, n: Node3D) -> void:
	k.box(n, Vector3(1.0, 0.045, 0.6), Vector3(0, 0.03, 0), k.metal("metal2"), 0.01)
	var cells: Material = k.surface("#2b4a73", "", 0, 0.25, 0.35)
	for x in 4:
		for z in 2:
			k.box(n, Vector3(0.225, 0.012, 0.265), Vector3(-0.36 + x * 0.24, 0.07, -0.142 + z * 0.284), cells, 0.004)

static func _turbine(k: RefCounted, n: Node3D, outside: Node3D, size: float) -> void:
	var white: Material = k.surface("paper", "", 0, 0.5)
	k.cyl(n, 0.16, 0.06, Vector3.ZERO, k.metal())
	k.cyl(n, 0.045, 1.75 * size, Vector3(0, 0.05, 0), white, 0.028)
	k.box(n, Vector3(0.11, 0.11, 0.3), Vector3(0, 1.75 * size, -0.02), white, 0.04)
	k.flatten(n)
	var hub := Node3D.new()
	hub.name = "Spin"
	hub.position = Vector3(0, 1.75 * size + 0.055, 0.17)
	n.add_child(hub)
	k.ball(hub, 0.055, Vector3(0, -0.055, 0), k.surface("accent"))
	for i in 3:
		var blade := Node3D.new()
		blade.rotation.z = TAU / 3.0 * i
		hub.add_child(blade)
		var b: Node3D = k.box(blade, Vector3(0.085, 0.58 * size, 0.018), Vector3(0.018, 0.04, 0), white, 0.008)
		b.rotation.y = 0.25
	outside.turning.append([hub, 2.4 / size])

static func _battery(k: RefCounted, n: Node3D, many: int) -> void:
	for i in many:
		var x := (i - (many - 1) / 2.0) * 0.24
		k.box(n, Vector3(0.21, 0.62, 0.2), Vector3(x, 0.03, 0), k.surface("paper", "", 0, 0.45), 0.035)
		k.box(n, Vector3(0.03, 0.3, 0.012), Vector3(x, 0.18, 0.1), k.led("led_ok", 0), 0.004)
	k.box(n, Vector3(0.24 * many + 0.06, 0.035, 0.28), Vector3.ZERO, k.metal(), 0.008)

static func _cabinet(k: RefCounted, n: Node3D) -> void:
	k.box(n, Vector3(0.66, 0.05, 0.5), Vector3.ZERO, k.surface("concrete"), 0.01)
	for x in [-0.155, 0.155]:
		k.box(n, Vector3(0.3, 1.0, 0.42), Vector3(x, 0.05, 0), k.surface("paper", "", 0, 0.45), 0.025)
		k.box(n, Vector3(0.24, 0.3, 0.012), Vector3(x, 0.62, 0.21), k.metal("metal2"), 0.006)
		k.box(n, Vector3(0.18, 0.025, 0.014), Vector3(x, 0.5, 0.21), k.led("led_ok", 0), 0.004)
	k.box(n, Vector3(0.61, 0.05, 0.43), Vector3(0, 1.05, 0), k.surface("accent2"), 0.01)

static func _generator(k: RefCounted, n: Node3D) -> void:
	k.box(n, Vector3(0.66, 0.05, 0.42), Vector3.ZERO, k.metal(), 0.01)
	k.box(n, Vector3(0.58, 0.34, 0.36), Vector3(0, 0.06, 0), k.surface("yellow"), 0.05)
	for i in 4: k.box(n, Vector3(0.3, 0.022, 0.012), Vector3(-0.08, 0.14 + i * 0.05, 0.18), k.metal(), 0.004)
	k.box(n, Vector3(0.1, 0.1, 0.014), Vector3(0.19, 0.2, 0.18), k.led("led_ok", 0), 0.01)
	k.cyl(n, 0.03, 0.16, Vector3(-0.2, 0.39, -0.08), k.metal())
	k.box(n, Vector3(0.3, 0.025, 0.03), Vector3(0.08, 0.46, 0), k.metal(), 0.01)
	for x in [-0.05, 0.21]: k.box(n, Vector3(0.025, 0.08, 0.03), Vector3(x, 0.39, 0), k.metal(), 0.006)

static func _bike(k: RefCounted, n: Node3D) -> void:
	var frame: Material = k.surface("accent")
	for z in [-0.28, 0.28]: k.box(n, Vector3(0.34, 0.035, 0.05), Vector3(0, 0, z), k.metal(), 0.01)
	k.box(n, Vector3(0.05, 0.05, 0.6), Vector3(0, 0.03, 0), frame, 0.015)
	var wheel: Node3D = k.cyl(n, 0.17, 0.04, Vector3.ZERO, k.metal("metal2"))
	wheel.rotation.z = PI / 2
	wheel.position = Vector3(0.0, 0.24, 0.18)
	k.box(n, Vector3(0.045, 0.42, 0.045), Vector3(0, 0.05, -0.12), frame, 0.012)
	k.box(n, Vector3(0.13, 0.05, 0.2), Vector3(0, 0.47, -0.13), k.surface("metal2"), 0.024)
	k.box(n, Vector3(0.04, 0.52, 0.04), Vector3(0, 0.05, 0.27), frame, 0.012)
	k.box(n, Vector3(0.3, 0.03, 0.03), Vector3(0, 0.57, 0.25), k.metal(), 0.01)
	k.box(n, Vector3(0.1, 0.07, 0.02), Vector3(0, 0.6, 0.27), k.screen(1), 0.006)

static func _biogas(k: RefCounted, n: Node3D) -> void:
	k.cyl(n, 0.36, 0.42, Vector3.ZERO, k.surface("paper"))
	k.cyl(n, 0.375, 0.05, Vector3(0, 0.4, 0), k.metal())
	k.ball(n, 0.36, Vector3(0, 0.12, 0), k.surface("leaf"), Vector3(1.0, 0.9, 1.0))
	k.cyl(n, 0.03, 0.5, Vector3(0.38, 0, 0.12), k.surface("yellow"))
	k.box(n, Vector3(0.22, 0.2, 0.05), Vector3(-0.05, 0.1, 0.35), k.metal("metal2"), 0.01)

static func _fuel_cell(k: RefCounted, n: Node3D) -> void:
	k.box(n, Vector3(0.74, 0.05, 0.5), Vector3.ZERO, k.surface("concrete"), 0.01)
	for x in [-0.23, 0.0, 0.23]:
		k.box(n, Vector3(0.21, 0.62, 0.42), Vector3(x, 0.05, 0), k.surface("paper", "", 0, 0.4), 0.02)
		k.box(n, Vector3(0.15, 0.36, 0.012), Vector3(x, 0.16, 0.21), k.surface("accent2"), 0.01)
		k.cyl(n, 0.07, 0.035, Vector3(x, 0.67, 0), k.metal())
	k.box(n, Vector3(0.66, 0.02, 0.014), Vector3(0, 0.57, 0.21), k.led("led_busy", 0), 0.004)

static func _reactor(k: RefCounted, n: Node3D) -> void:
	k.cyl(n, 0.42, 0.18, Vector3.ZERO, k.surface("concrete"))
	k.cyl(n, 0.3, 0.3, Vector3(0, 0.17, 0), k.surface("paper", "", 0, 0.4))
	k.ball(n, 0.3, Vector3(0, 0.17, 0), k.surface("paper", "", 0, 0.4))
	k.cyl(n, 0.315, 0.03, Vector3(0, 0.44, 0), k.led("led_busy", 0))
	k.box(n, Vector3(0.18, 0.14, 0.02), Vector3(0, 0.2, 0.3), k.surface("yellow"), 0.01)
	k.ball(n, 0.035, Vector3(0, 0.74, 0), k.led("led_bad", 1))

extends RefCounted
## Puts colors and strips of light on finished furniture. The shapes stay shared, only the materials change.

const Kit := preload("res://src/world/kit.gd")
const Colors := preload("res://src/core/colors.gd")
const STRIP := preload("res://shaders/strip.gdshader")
const RACKS := {"mini_rack": Vector3(0.54, 1.21, 0.48), "open_rack": Vector3(0.76, 1.92, 0.74), "full_rack": Vector3(0.8, 2.22, 0.86)}      ## width, height, depth

## The materials that take the color, each with how much darker it gets.
static func body(k: Kit, type: String) -> Dictionary:
	match type:
		"desk": return {k.surface("wood"): 0.0, k.surface("wood2"): 0.14}
		"shelf": return {k.surface("metal2"): 0.0, k.metal("metal"): 0.12}
		"mini_rack", "open_rack": return {k.surface("dark", "", 0, 0.5): 0.0}
		"full_rack": return {k.surface("darker", "", 0, 0.5): 0.0, k.surface("dark", "", 0, 0.5): 0.1}
		"generator": return {k.surface("yellow"): 0.0}
	return {k.surface("plastic"): 0.0}

static func color_of(k: Kit, type: String) -> Color:
	return k.color({"desk": "wood", "shelf": "metal2", "mini_rack": "dark", "open_rack": "dark", "full_rack": "darker", "generator": "yellow"}.get(type, "plastic"))

static func apply(k: Kit, n: Node3D, type: String, paint: String, strip: String) -> void:
	var parts := body(k, type)
	var info: Dictionary = Colors.all("paint").get(paint, {})
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.has_meta("glow") or not mi.mesh is ArrayMesh: continue
		for i in mi.mesh.get_surface_count():
			var from: Material = mi.mesh.surface_get_material(i)
			if parts.has(from): mi.set_surface_override_material(i, null if info.is_empty() else _coat(k, info, parts[from]))
	var old := n.get_node_or_null("Strip")
	if old:
		n.remove_child(old)
		old.queue_free()
	if strip != "" and Colors.fits(type, "strip"): _light(k, n, type, Colors.all("strip")[strip])

static func _coat(k: Kit, info: Dictionary, darker: float) -> Material:
	var a := Color(info.color).darkened(darker)
	var b := Color(info.get("second", info.color)).darkened(darker)
	return k.surface("#" + a.to_html(false), "#" + b.to_html(false), int(info.get("pattern", 0)), info.get("rough", 0.5), info.get("metal", 0.0))

static func _light(k: Kit, n: Node3D, type: String, info: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Strip"
	n.add_child(root)
	var bright := _material(k, info, 0.0, 0.7 + k.style.led * 0.45)
	var pool := _material(k, info, 1.0, 0.34)
	if RACKS.has(type):
		var s: Vector3 = RACKS[type]
		for x in [-1, 1]:
			_put(k, root, Vector2(0.02, s.y - 0.12), Vector3(x * (s.x / 2.0 - 0.014), s.y / 2.0, s.z / 2.0 + 0.026), bright)
			_put(k, root, Vector2(0.24, s.y + 0.1), Vector3(x * (s.x / 2.0 - 0.014), s.y / 2.0, s.z / 2.0 + 0.03), pool)
		_put(k, root, Vector2(s.x - 0.03, 0.02), Vector3(0, s.y - 0.055, s.z / 2.0 + 0.026), bright)
		_floor(k, root, Vector2(s.x + 0.9, 1.3), s.z / 2.0 + 0.12, pool)
	elif type == "shelf":
		for y in [0.098, 0.648, 1.198, 1.698]: _put(k, root, Vector2(0.86, 0.016), Vector3(0, y, 0.327), bright)
		_floor(k, root, Vector2(1.5, 1.1), 0.3, pool)
	else:
		_put(k, root, Vector2(1.82, 0.018), Vector3(0, 0.7, 0.434), bright)
		_floor(k, root, Vector2(2.3, 1.5), 0.25, pool)

static func _put(k: Kit, root: Node3D, size: Vector2, at: Vector3, m: Material) -> MeshInstance3D:
	var q := k.quad(root, size, at, m)
	q.set_meta("glow", true)       # The line of light around a selected thing leaves it out.
	return q

static func _floor(k: Kit, root: Node3D, size: Vector2, z: float, m: Material) -> void:
	_put(k, root, size, Vector3(0, 0.032, z), m).rotation.x = -PI / 2

## Bright letters that nothing shines through, for neon signs.
static func glass(k: Kit, info: Dictionary) -> Material:
	if not info.get("rainbow", false): return k.led("#" + Color(info.color).lightened(0.12).to_html(false), 0)
	if not k._materials.has("glass"):
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = STRIP.code.replace("blend_add, depth_draw_never, ", "")
		for p in [["energy", k.style.led], ["rainbow", 1.0], ["spread", 0.45]]: m.set_shader_parameter(p[0], p[1])
		k._materials.glass = m
	return k._materials.glass

static func _material(k: Kit, info: Dictionary, soft: float, energy: float) -> Material:
	var key := "strip|%s|%.1f|%.2f" % [info.color, soft, energy]
	if not k._materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = STRIP
		for p in [["color", Color(info.color)], ["soft", soft], ["energy", energy], ["rainbow", 1.0 if info.get("rainbow", false) else 0.0]]: m.set_shader_parameter(p[0], p[1])
		k._materials[key] = m
	return k._materials[key]

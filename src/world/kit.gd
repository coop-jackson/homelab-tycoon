extends RefCounted
## Building blocks for every model: beveled boxes, cylinders and style-aware materials.

const SURFACE := preload("res://shaders/surface.gdshader")
const SURFACE_TOON := preload("res://shaders/surface_toon.gdshader")
const LED := preload("res://shaders/led.gdshader")
const SCREEN := preload("res://shaders/screen.gdshader")

var style: Dictionary
var _materials := {}
static var _meshes := {}

func _init(p_style: Dictionary) -> void:
	style = p_style

func color(key: String) -> Color:
	return Color(style.colors[key]) if style.colors.has(key) else Color(key)

## kind is a pattern number from pattern.gdshaderinc.
func surface(a: String, b := "", kind := 0, rough := -1.0, metal := 0.0) -> Material:
	if kind == 0 and style.id.begins_with("cozy"):
		kind = {"wood": 7, "wood2": 7, "fabric": 8, "fabric2": 8}.get(a, 0)
	var key := "%s|%s|%d|%.2f|%.2f" % [a, b, kind, rough, metal]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = SURFACE_TOON if style.shading == "toon" else SURFACE
		m.set_shader_parameter("color_a", color(a))
		m.set_shader_parameter("color_b", color(b if b != "" else a))
		m.set_shader_parameter("kind", kind)
		if style.shading != "toon":
			m.set_shader_parameter("roughness", rough if rough >= 0.0 else style.roughness)
			m.set_shader_parameter("metallic", metal)
			m.set_shader_parameter("clay", style.get("clay", 0.0))
		_materials[key] = m
	return _materials[key]

func metal(a := "metal") -> Material:
	return surface(a, "", 0, minf(style.roughness, 0.45), 0.55 if style.id != "retro" else 0.0)

func led(key: String, blink := 1) -> Material:
	var id := "led|%s|%d" % [key, blink]
	if not _materials.has(id):
		var m := ShaderMaterial.new()
		m.shader = LED
		m.set_shader_parameter("color", color(key))
		m.set_shader_parameter("energy", style.led)
		m.set_shader_parameter("blink", float(blink))
		_materials[id] = m
	return _materials[id]

func screen(mode: int, bg := "screen_bg", ink := "screen_ink", energy := -1.0) -> Material:
	var id := "screen|%d|%s|%s" % [mode, bg, ink]
	if not _materials.has(id):
		var m := ShaderMaterial.new()
		m.shader = SCREEN
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("bg", color(bg))
		m.set_shader_parameter("ink", color(ink))
		m.set_shader_parameter("far", color("far" if style.colors.has("far") else "leaf"))
		m.set_shader_parameter("energy", energy if energy > 0.0 else (1.0 + style.led * 0.12))
		_materials[id] = m
	return _materials[id]

func glass() -> Material:
	if not _materials.has("glass"):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(color("led_busy"), 0.06)
		m.roughness = 0.1
		_materials["glass"] = m
	return _materials["glass"]

## A box whose origin is the center of its bottom face, so models stack easily.
func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, bevel := 0.012) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = rounded_box(size, bevel * style.bevel)
	mi.position = pos + Vector3(0, size.y * 0.5, 0)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "c%.3f|%.3f|%.3f|%d" % [radius, height, top, 8 if style.id == "retro" else 24]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.bottom_radius = radius
		c.top_radius = top if top >= 0.0 else radius
		c.height = height
		c.radial_segments = 8 if style.id == "retro" else 24
		c.rings = 1
		_meshes[key] = c
	mi.mesh = _meshes[key]
	mi.position = pos + Vector3(0, height * 0.5, 0)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func ball(parent: Node3D, radius: float, pos: Vector3, mat: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var low: bool = style.id == "retro"
	var key := "b%.3f|%s" % [radius, low]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = radius
		s.height = radius * 2.0
		s.radial_segments = 8 if low else 24
		s.rings = 4 if low else 12
		_meshes[key] = s
	mi.mesh = _meshes[key]
	mi.position = pos
	mi.scale = squash
	mi.material_override = mat
	parent.add_child(mi)
	return mi

## Flat rectangle facing +z, for screens and lights.
func quad(parent: Node3D, size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "q%.3f|%.3f" % [size.x, size.y]
	if not _meshes.has(key):
		var q := QuadMesh.new()
		q.size = size
		_meshes[key] = q
	mi.mesh = _meshes[key]
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func rounded_box(size: Vector3, radius: float) -> Mesh:
	radius = minf(radius, minf(size.x, minf(size.y, size.z)) * 0.49)
	var key := "r%.3f|%.3f|%.3f|%.4f" % [size.x, size.y, size.z, radius]
	if _meshes.has(key):
		return _meshes[key]
	if radius < 0.0015:
		var plain := BoxMesh.new()
		plain.size = size
		_meshes[key] = plain
		return plain
	var seg := 3 if radius > 0.03 else 2
	var h := size * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for axis in 3:
		for side in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var us := _ticks(h[u], radius, seg)
			var vs := _ticks(h[v], radius, seg)
			var start := verts.size()
			for a in us:
				for b in vs:
					var p := Vector3.ZERO
					p[axis] = h[axis] * side
					p[u] = a
					p[v] = b
					var inner := p.clamp(-h + Vector3.ONE * radius, h - Vector3.ONE * radius)
					var n := (p - inner).normalized()
					verts.append(inner + n * radius)
					norms.append(n)
					uvs.append(Vector2(a / size[u] + 0.5, b / size[v] + 0.5))
			var row := vs.size()
			for i in us.size() - 1:
				for j in vs.size() - 1:
					var q := start + i * row + j
					if side > 0.0:
						idx.append_array([q, q + row + 1, q + row, q, q + 1, q + row + 1])
					else:
						idx.append_array([q, q + row, q + row + 1, q, q + row + 1, q + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh

static func _ticks(half: float, r: float, seg: int) -> Array:
	var out := []
	for i in seg + 1:
		out.append(-half + r * i / seg)
	for i in seg + 1:
		out.append(half - r + r * i / seg)
	return out

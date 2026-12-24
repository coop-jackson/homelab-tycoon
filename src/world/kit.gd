extends RefCounted
## Building blocks for every model: beveled boxes, cylinders and style-aware materials.

const Content := preload("res://src/core/content.gd")
const Geo := preload("res://src/core/geo.gd")
const SURFACE := preload("res://shaders/surface.gdshader")
const LED := preload("res://shaders/led.gdshader")
const SCREEN := preload("res://shaders/screen.gdshader")
const ROOM := preload("res://shaders/room.gdshader")

var style: Dictionary
var pet := {}              ## who lives here, for pictures and signs, see core/pets.gd
var season := "summer"     ## for decoration on window sills and doors
var _materials := {}
var windows := []        ## materials that show the sky, see daylight.gd
var maps := []           ## materials that show the world map
var skin := {}           ## "wall" and "floor": their materials. dress() in rooms.gd says what they show
var counted := {}        ## how many things of a name own() has made in this room
var _models := {}          ## finished models, one mesh each, see model()
static var _meshes := {}

func _init(p_style: Dictionary) -> void:
	style = p_style
	for part in ["wall", "floor"]:
		skin[part] = ShaderMaterial.new()
		skin[part].shader = ROOM

func color(key: String) -> Color:
	return Color(style.colors[key]) if style.colors.has(key) else Color(key)

## kind is a pattern number from pattern.gdshaderinc.
func surface(a: String, b := "", kind := 0, rough := -1.0, metal := 0.0) -> Material:
	if kind == 0:
		kind = {"wood": 7, "wood2": 7, "fabric": 8, "fabric2": 8}.get(a, 0)
	var key := "%s|%s|%d|%.2f|%.2f" % [a, b, kind, rough, metal]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = SURFACE
		m.set_shader_parameter("color_a", color(a))
		m.set_shader_parameter("color_b", color(b if b != "" else a))
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("roughness", rough if rough >= 0.0 else style.roughness)
		m.set_shader_parameter("metallic", metal)
		m.set_shader_parameter("clay", style.get("clay", 0.0))
		_materials[key] = m
	return _materials[key]

func metal(a := "metal") -> Material:
	return surface(a, "", 0, minf(style.roughness, 0.45), 0.55)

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
		m.set_shader_parameter("snow", 1.0 if style.get("snow", false) else 0.0)
		m.set_shader_parameter("far", color("far" if style.colors.has("far") else "leaf"))
		m.set_shader_parameter("energy", energy if energy > 0.0 else (1.0 + style.led * 0.12))
		_materials[id] = m
		if mode in [2, 3, 20, 21]: windows.append(m)
		if mode == 22:
			m.set_shader_parameter("land", ImageTexture.create_from_image(Geo.image()))
			maps.append(m)
			show_sites({})
	return _materials[id]

## Puts the offices in other cities on every world map.
func show_sites(sites: Dictionary) -> void:
	var pins := PackedVector2Array([Geo.spot(Geo.HOME.x, Geo.HOME.y)])
	for id in sites: pins.append(Geo.site_spot(Content.sites()[id]))
	pins = pins.slice(0, 9)
	for m in maps:
		m.set_shader_parameter("pins", pins)
		m.set_shader_parameter("pin_count", pins.size())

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
	var key := "c%.3f|%.3f|%.3f|%d" % [radius, height, top, 24]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.bottom_radius = radius
		c.top_radius = top if top >= 0.0 else radius
		c.height = height
		c.radial_segments = 24
		c.rings = 1
		_meshes[key] = c
	mi.mesh = _meshes[key]
	mi.position = pos + Vector3(0, height * 0.5, 0)
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func ball(parent: Node3D, radius: float, pos: Vector3, mat: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "b%.3f" % radius
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = radius
		s.height = radius * 2.0
		s.radial_segments = 24
		s.rings = 12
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

func text(parent: Node3D, words: String, pos: Vector3, size: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := TextMesh.new()
	m.text = words
	m.font = load("res://assets/fonts/%s.ttf" % style.ui.bold)
	m.font_size = 48
	m.pixel_size = size / 48.0
	m.depth = 0.008
	mi.mesh = m
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## A lamp that only shines on the room, not on the grass outside (layer 2). It looks calmer and saves a lot of shadows.
## Always call it before the lamp enters the scene: changing layers while a lamp shines on something crashes the engine.
static func inside_only(l: Light3D) -> void:
	l.light_cull_mask = 0xFFFFFFFD
	l.shadow_caster_mask = 0xFFFFFFFD


# --- Merging --------------------------------------------------------------------------------------
# A server is made of 30 small parts, and a data center has hundreds of servers. Merging the parts
# into one mesh, shared by all copies, keeps the picture fast.

## A copy of a finished model. build fills an empty node with parts the first time.
func model(key: String, build: Callable) -> Node3D:
	if not _models.has(key):
		var parts := Node3D.new()
		build.call(parts)
		flatten(parts)
		_models[key] = parts.get_child(0).mesh
		parts.free()
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _models[key]
	n.add_child(mi)
	return n

## Something in a room that the player can move or put away. Everything that is built below this node belongs to it.
## how: wall, string (may cross a window), hanging (it keeps its height), floor, rug, or still for small things that can only be put away. Its id stays the same between versions.
## more: {"lamp": n} when the n-th lamp of the room belongs to it.
static func fix(parent: Node3D, id: String, name: String, how := "wall", more := {}) -> Node3D:
	var n := Node3D.new()
	n.name = "Fix"
	n.set_meta("fix", {"id": id, "name": name, "how": how}.merged(more))
	parent.add_child(n)
	return n

## The same with an id made of the name and a number, for rooms with several of a kind.
func own(parent: Node3D, name: String, how := "wall", design := "") -> Node3D:
	var id := design + name.to_lower()
	counted[id] = counted.get(id, 0) + 1
	return fix(parent, "%s %d" % [id, counted[id]], name, how)

## Replaces all parts below root with one mesh that has one surface per material.
## Nodes called "Spin" (they move), "Wall" (they hide) or "Fix" (they can be moved) are left alone, and so are lights.
func flatten(root: Node3D, shadows := true) -> void:
	var groups := {}
	var used := []
	_collect(root, Transform3D.IDENTITY, groups, used)
	for n in used:
		n.free()
	var mesh := ArrayMesh.new()
	for mat in groups:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, groups[mat])
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	root.move_child(mi, 0)

func _collect(n: Node3D, at: Transform3D, groups: Dictionary, used: Array) -> void:
	if n is MeshInstance3D and n.mesh and n.material_override:
		used.append(n)
		if not groups.has(n.material_override):
			var empty := []
			empty.resize(Mesh.ARRAY_MAX)
			empty[Mesh.ARRAY_VERTEX] = PackedVector3Array()
			empty[Mesh.ARRAY_NORMAL] = PackedVector3Array()
			empty[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
			empty[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
			empty[Mesh.ARRAY_INDEX] = PackedInt32Array()
			groups[n.material_override] = empty
		var all: Array = groups[n.material_override]
		var part: Array = n.mesh.surface_get_arrays(0)
		var start: int = all[Mesh.ARRAY_VERTEX].size()
		var count: int = part[Mesh.ARRAY_VERTEX].size()
		all[Mesh.ARRAY_VERTEX].append_array(at * (part[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		all[Mesh.ARRAY_NORMAL].append_array(Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (part[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		all[Mesh.ARRAY_TEX_UV].append_array(part[Mesh.ARRAY_TEX_UV])
		# The second coordinate tells parts of the same material apart, so lights do not blink in step.
		var tag := PackedVector2Array()
		tag.resize(count)
		tag.fill(Vector2(at.origin.x + at.origin.z, at.origin.y))
		all[Mesh.ARRAY_TEX_UV2].append_array(tag)
		var idx := PackedInt32Array(part[Mesh.ARRAY_INDEX])
		for i in idx.size():
			idx[i] += start
		all[Mesh.ARRAY_INDEX].append_array(idx)
	for c in n.get_children():
		if c is Node3D and not c.name.begins_with("Spin") and not c.name.begins_with("Wall") and not c.has_meta("fix"):
			_collect(c, at * c.transform, groups, used)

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

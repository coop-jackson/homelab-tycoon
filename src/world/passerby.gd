extends RefCounted
## People for the street. The body is the one from person_model.gd, melted into a single mesh. How far a
## point swings when they walk is stored with it, so the picture card moves the legs and a person costs
## one draw call and no work.

const Person := preload("res://src/world/person_model.gd")
const Looks := preload("res://src/core/looks.gd")
const Paint := preload("res://src/world/outside_paint.gd")

static var _made := {}         ## finished bodies, kept because the look of the room does not change them

## With riding it is only the points of someone on a bicycle, to be melted into that.
static func body(kit: RefCounted, seed_value: int, riding := false) -> Variant:
	var key := "%d|%s" % [seed_value, riding]
	if _made.has(key): return _made[key]
	var look := Looks.random_look(seed_value)
	var who := Person.new()
	who.dress(kit, look)
	if riding:
		who.hips = Vector3(0, 0.52, -0.08)
		who.turn = Vector3(0.42, 0, 0)
		who.gaze = Vector3(-0.36, 0, 0)
		who.feet = [Vector3(0.09, 0.2, 0.06), Vector3(-0.09, 0.12, 0.03)] as Array[Vector3]
		for side in 2: who.hands[side] = Vector3(0.17 - 0.34 * side, 0.22, 0.25)
	else:
		for side in 2: who.hands[side] = Vector3(0.19 - 0.38 * side, 0.06, 0.02)
	who.settle(100.0)
	var out := Paint.Part.new()
	var hip := Person.STAND + Person.HIP.y
	var none := PackedFloat32Array([0, 0, 0, 0])
	_melt(out, who._hips, Transform3D.IDENTITY, who, {
		who._arms[0][0]: [PackedFloat32Array([0.725, 0, 0.55, 0.0]), none, 0.0],
		who._arms[1][0]: [PackedFloat32Array([0.725, 0, 0.55, PI]), none, 1.0],
		who._arms[0][1]: [PackedFloat32Array([0.725, 0, 0.55, 0.0]), PackedFloat32Array([0.585, 0, -0.5, 0.0]), 0.0],
		who._arms[1][1]: [PackedFloat32Array([0.725, 0, 0.55, PI]), PackedFloat32Array([0.585, 0, -0.5, PI]), 1.0],
		who._legs[0][0]: [PackedFloat32Array([hip, 0, 0.5, PI]), none, 0.0],
		who._legs[1][0]: [PackedFloat32Array([hip, 0, 0.5, 0.0]), none, 0.0],
		who._legs[0][1]: [PackedFloat32Array([hip, 0, 0.5, PI]), PackedFloat32Array([hip - Person.THIGH, 0, 0.75, PI + 1.75]), 0.0],
		who._legs[1][1]: [PackedFloat32Array([hip, 0, 0.5, 0.0]), PackedFloat32Array([hip - Person.THIGH, 0, 0.75, 1.75]), 0.0],
	}, [none, none, 0.0], riding)
	who.free()
	_simplify(out)
	_made[key] = out if riding else Paint._mesh_of(out)
	return _made[key]

## Copies the parts of a body into one, each with the way it swings.
static func _melt(out: Paint.Part, n: Node3D, at: Transform3D, who: Node3D, joints: Dictionary, way: Array, still: bool) -> void:
	at = at * n.transform
	if joints.has(n) and not still: way = joints[n]
	for child: Node3D in n.get_children():
		if child is not MeshInstance3D or not who._meshes.has(child):
			_melt(out, child, at, who, joints, way, still)
			continue
		var part: Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)
		var form := at * child.transform
		var start := out.v.size()
		var count: int = part[Mesh.ARRAY_VERTEX].size()
		out.v.append_array(form * (part[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		out.n.append_array(Transform3D(form.basis.inverse().transposed(), Vector3.ZERO) * (part[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		out.c.append_array(part[Mesh.ARRAY_COLOR])
		var tag := PackedVector2Array()
		tag.resize(count)
		tag.fill(Vector2(0, Paint.SKIN))
		out.uv.append_array(tag)
		tag.fill(Vector2(way[2], 0))
		out.uv2.append_array(tag)
		for i in count:
			out.rig0.append_array(way[0])
			out.rig1.append_array(way[1])
		for i: int in part[Mesh.ARRAY_INDEX]: out.i.append(i + start)

## People in the room have about 18000 triangles. From across the street a quarter of that is plenty.
static func _simplify(out: Paint.Part) -> void:
	var full := Paint._mesh_of(out)
	var tool := ImporterMesh.new()
	tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, full.surface_get_arrays(0), [], {}, null, "", full.surface_get_format(0))
	tool.generate_lods(60.0, 25.0, [])
	for i in tool.get_surface_lod_count(0):
		var idx := tool.get_surface_lod_indices(0, i)
		if idx.size() < 5000 * 3:
			out.i = idx
			return

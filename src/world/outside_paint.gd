extends "res://src/world/sculpt.gd"
## Collects the scenery outside the room. Like the shapes of the people, the color sits on the points,
## but every point also knows what it is made of and which thing it belongs to. A thing can sink into the
## ground when it would stand in front of the room (see outside.gd).

enum {PLAIN, GLASS, LAMP, LEAF, PAINT, LAWN, PAVE, TAIL, ROOF, SOIL, FACADE, SOLAR, WATER, CAR_GLASS, WING, WAG, ROAD, FIELD, SKIN, PLANKS}
const MAX_THINGS := 240

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var i := PackedInt32Array()
	var rig0 := PackedFloat32Array()
	var rig1 := PackedFloat32Array()

var place := Transform3D.IDENTITY     ## where the next model stands
var kind := PLAIN
var data := Vector2.ZERO              ## the two free numbers, see the shader
var thing := 0
var home := 0                         ## what shapes belong to while no thing is being made
var foot := Vector3.ZERO              ## of the current thing
var things := []                      ## {at, half, high, block}: at is the foot, half the size on the ground
var block := -1                       ## which part of the ground things stand on, only for the basement
var level := -0.3                     ## height of the ground
var rough := false                    ## fewer triangles, for things far away
var middle := Vector2.ZERO            ## of the room
var far_from := 21.0                  ## things farther away throw no shadow
var rng := RandomNumberGenerator.new()
var rig := []                         ## [pivot y, z, amount, offset] for the hip and the knee, only for people
var pools := []                       ## light on the ground: [position, radius, color]
var smokes := []                      ## [position, size, rise, drift, thing]
var _parts := {}
static var _shapes := {}

func add(shape: Array, at: Transform3D, color: Color) -> void:
	var full := place * at
	var part := _part(full.origin)
	var start := part.v.size()
	var points: PackedVector3Array = shape[0]
	var count := points.size()
	part.v.append_array(full * points)
	part.n.append_array(Transform3D(full.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array))
	var tint := PackedColorArray()
	tint.resize(count)
	tint.fill(color)
	part.c.append_array(tint)
	var tag := PackedVector2Array()
	tag.resize(count)
	tag.fill(Vector2(thing, kind))
	part.uv.append_array(tag)
	if shape.size() > 3:
		part.uv2.append_array(shape[3])
	else:
		tag.fill(data)
		part.uv2.append_array(tag)
	var idx: PackedInt32Array = PackedInt32Array(shape[2])
	for i in idx.size():
		idx[i] += start
	part.i.append_array(idx)
	if not rig.is_empty():
		for i in count:
			part.rig0.append_array(rig[0])
			part.rig1.append_array(rig[1])

func _part(at: Vector3) -> Part:
	var spot := foot if thing != home else at
	var off := Vector2(spot.x, spot.z) - middle
	var key := (1 if off.x > 0.0 else 0) + (2 if off.y > 0.0 else 0) + (4 if off.length() > far_from else 0)
	if not _parts.has(key): _parts[key] = Part.new()
	return _parts[key]

## All meshes as [mesh, throws a shadow].
func meshes() -> Array:
	var out := []
	for key in _parts:
		out.append([_mesh_of(_parts[key]), key < 4])
	return out

## One mesh of everything, for models that move.
func mesh() -> ArrayMesh:
	var all := Part.new()
	for key in _parts:
		var p: Part = _parts[key]
		var start := all.v.size()
		all.v.append_array(p.v)
		all.n.append_array(p.n)
		all.c.append_array(p.c)
		all.uv.append_array(p.uv)
		all.uv2.append_array(p.uv2)
		all.rig0.append_array(p.rig0)
		all.rig1.append_array(p.rig1)
		for i in p.i: all.i.append(i + start)
	return _mesh_of(all)

static func _mesh_of(p: Part) -> ArrayMesh:
	var m := ArrayMesh.new()
	if p.v.is_empty(): return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p.v
	a[Mesh.ARRAY_NORMAL] = p.n
	a[Mesh.ARRAY_COLOR] = p.c
	a[Mesh.ARRAY_TEX_UV] = p.uv
	a[Mesh.ARRAY_TEX_UV2] = p.uv2
	a[Mesh.ARRAY_INDEX] = p.i
	var flags := 0
	if not p.rig0.is_empty():
		a[Mesh.ARRAY_CUSTOM0] = p.rig0
		a[Mesh.ARRAY_CUSTOM1] = p.rig1
		flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	return m


# --- Placing --------------------------------------------------------------------------------------

## The next shapes stand at this spot, turned by some angle.
func stand(x: float, z: float, turn := 0.0, y := NAN) -> void:
	place = Transform3D(Basis(Vector3.UP, turn), Vector3(x, level if is_nan(y) else y, z))

## Starts a thing that hides when it is in the way. size: how much ground it covers, measured before turning.
func begin(x: float, z: float, size: Vector2, high: float, turn := 0.0, y := NAN) -> int:
	stand(x, z, turn, y)
	var half := Vector2(absf(cos(turn)) * size.x + absf(sin(turn)) * size.y, absf(sin(turn)) * size.x + absf(cos(turn)) * size.y) / 2.0
	return begin_at(place.origin, half, high)

func begin_at(spot: Vector3, half: Vector2, high: float) -> int:
	assert(things.size() < MAX_THINGS - 1)
	foot = spot
	things.append({"at": spot, "half": half, "high": high, "block": block})
	thing = things.size()
	return thing

func end() -> void:
	thing = home
	kind = PLAIN
	data = Vector2.ZERO
	place = Transform3D.IDENTITY

func pick(list: Array) -> Variant:
	return list[rng.randi() % list.size()]


# --- Shapes ---------------------------------------------------------------------------------------
# All of them take the middle of the bottom, like the kit.

## A box with a soft edge. Much lighter than the ones in the room.
func brick(pos: Vector3, size: Vector3, color: Color, soft := 0.05, turn := Vector3.ZERO) -> void:
	add(soft_box(size, soft), Transform3D(Basis.from_euler(turn), pos + Vector3(0, size.y / 2.0, 0)), color)

## A plain box for thin parts.
func bar(pos: Vector3, size: Vector3, color: Color, turn := Vector3.ZERO) -> void:
	add(soft_box(Vector3.ONE, 0.0), Transform3D(Basis.from_euler(turn) * Basis.from_scale(size), pos + Vector3(0, size.y / 2.0, 0)), color)

## A plain bar between two points.
func beam(a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var up := b - a
	var h := up.length()
	up /= h
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	add(soft_box(Vector3.ONE, 0.0), Transform3D(Basis(side * thick, up * h, side.cross(up) * thick), (a + b) / 2.0), color)

## A cylinder or cone standing upright.
func drum(pos: Vector3, r0: float, r1: float, high: float, color: Color, turn := Vector3.ZERO, seg := 12) -> void:
	var key := "d%.3f|%d" % [r1 / r0, seg]
	if not _shapes.has(key):
		var k := r1 / r0
		var out := Vector2(1.0, 1.0 - k).normalized()
		_shapes[key] = _turned(PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(1, 0), Vector2(k, 1), Vector2(k, 1), Vector2(0, 1)]), seg,
			[Vector2(0, -1), Vector2(0, -1), out, out, Vector2(0, 1), Vector2(0, 1)])
	add(_shapes[key], Transform3D(Basis.from_euler(turn) * Basis.from_scale(Vector3(r0, high, r0)), pos), color)

## A pillow: soft and round, for car bodies, bushes and tree tops.
func puff_at(pos: Vector3, radii: Vector3, color: Color, square := 2.0, turn := Vector3.ZERO) -> void:
	add(unit_ball(square, 0 if rough else 1), Transform3D(Basis.from_euler(turn) * Basis.from_scale(radii), pos), color)

## The triangle under a roof, with the ridge along x.
func gable(pos: Vector3, w: float, d: float, high: float, color: Color) -> void:
	if not _shapes.has("gable"):
		var v := PackedVector3Array([Vector3(0.5, 0, 0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 1, 0), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 1, 0)])
		var n := PackedVector3Array([Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.LEFT, Vector3.LEFT, Vector3.LEFT])
		_shapes["gable"] = [v, n, PackedInt32Array([0, 2, 1, 3, 5, 4])]
	add(_shapes["gable"], Transform3D(Basis.from_scale(Vector3(w, high, d)), pos), color)

## A flat rectangle on the ground.
func pad(x0: float, z0: float, x1: float, z1: float, y: float, color: Color, thick := 0.0) -> void:
	var size := Vector3(x1 - x0, thick, z1 - z0)
	var from := place
	place = Transform3D.IDENTITY
	if thick > 0.0: brick(Vector3((x0 + x1) / 2.0, y - thick, (z0 + z1) / 2.0), size, color, 0.03)
	else: add(_flat(), Transform3D(Basis.from_scale(Vector3(size.x, 1, size.z)), Vector3((x0 + x1) / 2.0, y, (z0 + z1) / 2.0)), color)
	place = from

static func _flat() -> Array:
	if not _shapes.has("flat"):
		_shapes["flat"] = [PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]),
			PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]), PackedInt32Array([0, 1, 2, 0, 2, 3])]
	return _shapes["flat"]

## An upright rectangle facing +z.
## cells: how many fields a solar panel shows.
func pane(pos: Vector3, size: Vector2, color: Color, turn := Vector3.ZERO, cells := Vector2.ZERO) -> void:
	if not _shapes.has("pane"):
		_shapes["pane"] = [PackedVector3Array([Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0)]),
			PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]), PackedInt32Array([0, 1, 2, 0, 2, 3]),
			PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])]
	var shape: Array = _shapes["pane"]
	var with := shape.slice(0, 3)
	if cells != Vector2.ZERO: with.append(Transform2D(0.0, cells, 0.0, Vector2.ZERO) * (shape[3] as PackedVector2Array))
	add(with, Transform3D(Basis.from_euler(turn) * Basis.from_scale(Vector3(size.x, size.y, 1)), pos), color)

## A round patch on the ground.
func disc(pos: Vector3, rx: float, rz: float, color: Color, seg := 20) -> void:
	var key := "disc%d" % seg
	if not _shapes.has(key):
		var v := PackedVector3Array([Vector3.ZERO])
		var n := PackedVector3Array([Vector3.UP])
		var idx := PackedInt32Array()
		for i in seg:
			var a := TAU * i / seg
			v.append(Vector3(cos(a), 0, sin(a)))
			n.append(Vector3.UP)
			idx.append_array([0, 1 + i, 1 + (i + 1) % seg])
		_shapes[key] = [v, n, idx]
	add(_shapes[key], Transform3D(Basis.from_scale(Vector3(rx, 1, rz)), pos), color)

## A ribbon along a line on the ground, like a road. from and to are measured sideways, to the right of the line.
func ribbon(line: PackedVector2Array, from: float, to: float, y: float, color: Color, curb := 0.0) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var free := PackedVector2Array()
	var idx := PackedInt32Array()
	var along := 0.0
	for i in line.size():
		if i > 0: along += line[i].distance_to(line[i - 1])
		var side := side_of(line, i)
		var a := line[i] + side * from
		var b := line[i] + side * to
		var s := v.size()
		v.append_array([Vector3(a.x, y, a.y), Vector3(b.x, y, b.y)])
		n.append_array([Vector3.UP, Vector3.UP])
		free.append_array([Vector2(from, along), Vector2(to, along)])
		if curb > 0.0:
			var out := Vector3(side.x, 0, side.y)
			v.append_array([Vector3(a.x, y, a.y), Vector3(a.x, y - curb, a.y), Vector3(b.x, y, b.y), Vector3(b.x, y - curb, b.y)])
			n.append_array([-out, -out, out, out])
			free.append_array([Vector2(from, along), Vector2(from, along), Vector2(to, along), Vector2(to, along)])
		if i == line.size() - 1: break
		var row := 6 if curb > 0.0 else 2
		idx.append_array([s, s + row, s + 1, s + 1, s + row, s + row + 1])
		if curb > 0.0:
			idx.append_array([s + 2, s + 3, s + 2 + row, s + 3, s + 3 + row, s + 2 + row])
			idx.append_array([s + 4, s + 4 + row, s + 5, s + 5, s + 4 + row, s + 5 + row])
	var spot := place
	place = Transform3D.IDENTITY
	if kind == ROAD: add([v, n, idx, free], Transform3D.IDENTITY, color)
	else: add([v, n, idx], Transform3D.IDENTITY, color)
	place = spot

## The direction to the right of a line at one of its points.
static func side_of(line: PackedVector2Array, i: int) -> Vector2:
	var t := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
	return Vector2(-t.y, t.x)

## A line with round corners through some points.
static func round_line(points: Array, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array([points[0]])
	for i in range(1, points.size() - 1):
		var p: Vector2 = points[i]
		var a: Vector2 = p + ((points[i - 1] as Vector2) - p).normalized() * radius
		var b: Vector2 = p + ((points[i + 1] as Vector2) - p).normalized() * radius
		for s in 9:
			var t := s / 8.0
			out.append(a.lerp(p, t).lerp(p.lerp(b, t), t))
	out.append(points[-1])
	return out

static func soft_box(size: Vector3, soft: float) -> Array:
	soft = minf(soft, minf(size.x, minf(size.y, size.z)) * 0.49)
	var key := "s%.2f|%.2f|%.2f|%.3f" % [size.x, size.y, size.z, soft]
	if _shapes.has(key): return _shapes[key]
	if not _shapes.has("corners"): _shapes["corners"] = _corners()
	var signs: PackedVector3Array = _shapes["corners"][0]
	var out: PackedVector3Array = _shapes["corners"][1]
	if soft < 0.004:
		# Six plain sides.
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var idx := PackedInt32Array()
		for axis in 3:
			for s: float in [-1.0, 1.0]:
				var nn := Vector3.ZERO
				nn[axis] = s
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = s
				var w := Vector3.ZERO
				w[(axis + 2) % 3] = 1.0
				var k := v.size()
				for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
					v.append((nn + u * q.x + w * q.y) * size * 0.5)
					n.append(nn)
				idx.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
		_shapes[key] = [v, n, idx]
		return _shapes[key]
	var inner := size * 0.5 - Vector3.ONE * soft
	var points := PackedVector3Array()
	points.resize(signs.size())
	for i in signs.size():
		points[i] = signs[i] * inner + out[i] * soft
	_shapes[key] = [points, out, _shapes["corners"][2]]
	return _shapes[key]

## The points of a box with one step of rounding: which corner each belongs to, and where it faces.
static func _corners() -> Array:
	var signs := PackedVector3Array()
	var out := PackedVector3Array()
	var idx := PackedInt32Array()
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var start := signs.size()
			for a: float in [-1.0, -0.99, 0.99, 1.0]:
				for b: float in [-1.0, -0.99, 0.99, 1.0]:
					var s := Vector3.ZERO
					s[axis] = side
					s[u] = signf(a)
					s[v] = signf(b)
					var n := Vector3.ZERO
					n[axis] = side
					n[u] = signf(a) if absf(a) == 1.0 else 0.0
					n[v] = signf(b) if absf(b) == 1.0 else 0.0
					signs.append(s)
					out.append(n.normalized())
			for i in 3:
				for j in 3:
					var q := start + i * 4 + j
					if side > 0.0: idx.append_array([q, q + 5, q + 4, q, q + 1, q + 5])
					else: idx.append_array([q, q + 4, q + 5, q, q + 5, q + 1])
	return [signs, out, idx]

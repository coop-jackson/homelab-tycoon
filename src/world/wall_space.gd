extends RefCounted
## Knows what already is on a wall, so a picture never covers a window, a shelf or a pipe. Reads the finished shape of
## the wall into a grid of small cells. Each cell knows how far things stick out there.

const CELL := 0.05
const FLAT := 0.034        ## posters and panels up to this deep may be covered. The picture moves forward a little
const FRAME := 0.075
const BLOCKED := 9.0

var _across := 0
var _high := 0
var _long := 0.0
var _glass := []
var _depth := PackedFloat32Array()

## wall: null for an empty grid, see with().
func _init(wall: Node3D, length: float, height: float, glass: Array) -> void:
	_glass = glass
	_long = length
	_across = ceili(length / CELL)
	_high = ceili(height / CELL)
	_depth.resize(_across * _high)
	if wall: _read_all(wall, Transform3D.IDENTITY)

## A copy that also knows these things: [node, transform] each.
func with(things: Array) -> RefCounted:
	var out: RefCounted = get_script().new(null, _long, _high * CELL, _glass)
	out._depth = _depth.duplicate()
	for t in things: out._read_all(t[0], t[1])
	return out

func _read_all(root: Node3D, at: Transform3D) -> void:
	for n in root.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh: _read(n, at * n.transform)

func _read(n: MeshInstance3D, at: Transform3D) -> void:
	for i in n.mesh.get_surface_count():
		var material: Material = n.material_override if n.material_override else n.mesh.surface_get_material(i)
		var seen: bool = _glass.has(material)
		var arrays: Array = n.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var order: Variant = arrays[Mesh.ARRAY_INDEX]
		var count: int = order.size() if order != null else points.size()
		for t in range(0, count - 2, 3):
			var a := points[order[t] if order != null else t]
			var b := points[order[t + 1] if order != null else t + 1]
			var c := points[order[t + 2] if order != null else t + 2]
			var deep := maxf(a.z, maxf(b.z, c.z))
			if deep < 0.004: continue
			_mark(minf(a.x, minf(b.x, c.x)), maxf(a.x, maxf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), maxf(a.y, maxf(b.y, c.y)), BLOCKED if seen else deep)

func _mark(x0: float, x1: float, y0: float, y1: float, deep: float) -> void:
	for y in range(maxi(floori(y0 / CELL + 0.1), 0), mini(ceili(y1 / CELL - 0.1), _high)):
		for x in range(maxi(floori((x0 + _long / 2.0) / CELL + 0.1), 0), mini(ceili((x1 + _long / 2.0) / CELL - 0.1), _across)):
			_depth[y * _across + x] = maxf(_depth[y * _across + x], deep)

## How far a picture has to stand off the wall there, or INF when something is in the way.
## string: fairy lights and flags. They hang in front of windows and their frames.
func room_for(along: float, up: float, w: float, h: float, string := false) -> float:
	var most := 0.0
	for y in range(maxi(floori((up - h / 2.0) / CELL + 0.3), 0), mini(ceili((up + h / 2.0) / CELL - 0.3), _high)):
		for x in range(maxi(floori((along - w / 2.0 + _long / 2.0) / CELL + 0.3), 0), mini(ceili((along + w / 2.0 + _long / 2.0) / CELL - 0.3), _across)):
			var deep := _depth[y * _across + x]
			if not string or deep < BLOCKED: most = maxf(most, deep)
	return INF if most > (FLAT if not string else FRAME) else most

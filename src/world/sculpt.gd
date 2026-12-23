extends RefCounted
## Collects soft, colored shapes into one mesh. The kit makes furniture from boxes with one material
## each; people need rounder shapes, many colors and few draw calls, so the color sits on the points.

const Kit := preload("res://src/world/kit.gd")

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()
static var _units := {}          ## finished unit shapes: [points, normals, triangles]

func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if _v.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_INDEX] = _i
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

func add(shape: Array, at: Transform3D, color: Color) -> void:
	var start := _v.size()
	var points: PackedVector3Array = shape[0]
	_v.append_array(at * points)
	var turned: PackedVector3Array = Transform3D(at.basis.inverse().transposed(), Vector3.ZERO) * (shape[1] as PackedVector3Array)
	for i in turned.size():
		turned[i] = turned[i].normalized()
	_n.append_array(turned)
	var tint := PackedColorArray()
	tint.resize(points.size())
	tint.fill(color)
	_c.append_array(tint)
	var idx: PackedInt32Array = PackedInt32Array(shape[2])
	for i in idx.size():
		idx[i] += start
	_i.append_array(idx)

## An egg. square makes it boxier: 2 is round, 3 is like a soft pillow.
func ball(at: Vector3, radii: Vector3, color: Color, turn := Vector3.ZERO, square := 2.0, fine := false) -> void:
	var size := maxf(radii.x, maxf(radii.y, radii.z))
	add(unit_ball(square, 2 if fine else (1 if size > 0.058 else 0)), Transform3D(Basis.from_euler(turn) * Basis.from_scale(radii), at), color)

static func unit_ball(square: float, detail: int) -> Array:
	var key := "%.2f|%d" % [square, detail]
	if _units.has(key):
		return _units[key]
	var seg: int = [10, 16, 28][detail]
	var rows: int = [7, 10, 18][detail]
	var out := grid(seg, rows, func(d: Vector3) -> Vector3: return d * puff(d, square))
	_units[key] = out
	return out

## How far a boxy ball reaches in direction d, compared to a round one.
static func puff(d: Vector3, square: float) -> float:
	return pow(pow(absf(d.x), square) + pow(absf(d.y), square) + pow(absf(d.z), square), -1.0 / square)

## A closed surface around the origin. place gets a direction and returns a point; its x and z are
## (sin, cos) of the way around, starting at the front. Returns [points, normals, triangles].
static func grid(seg: int, rows: int, place: Callable) -> Array:
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var row := seg + 1
	for r in rows + 1:
		var el := PI * (float(r) / rows - 0.5)
		for s in row:
			var az := TAU * (s % seg) / seg
			points.append(place.call(Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))))
	norms.resize(points.size())
	for r in rows + 1:
		for s in row:
			var i := r * row + s
			var left := points[r * row + (s - 1 + seg) % seg]
			var right := points[r * row + (s + 1) % seg]
			var down := points[maxi(r - 1, 0) * row + s]
			var up := points[mini(r + 1, rows) * row + s]
			var n := (right - left).cross(up - down)
			norms[i] = n.normalized() if n.length_squared() > 1e-12 else Vector3(0, -1.0 if r == 0 else 1.0, 0)
	for r in rows:
		for s in seg:
			var a := r * row + s
			idx.append_array([a, a + row, a + 1, a + 1, a + row, a + row + 1])
	return [points, norms, idx]

## A round bar from a to b with a soft end on both sides, thicker at one end if you like.
func limb(a: Vector3, b: Vector3, ra: float, rb: float, color: Color) -> void:
	var along := b - a
	var h := along.length()
	var up := along / h if h > 0.0001 else Vector3.UP
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var line := PackedVector2Array()
	for i in 5:
		var t := -PI / 2 + PI / 2 * i / 4.0
		line.append(Vector2(cos(t) * ra, sin(t) * ra))
	for i in 5:
		var t := PI / 2 * i / 4.0
		line.append(Vector2(cos(t) * rb, h + sin(t) * rb))
	add(_turned(line, 12 if maxf(ra, rb) > 0.02 else 7), Transform3D(Basis(side, up, side.cross(up)), a), color)

## A shape from the potter's wheel. outline lists (radius, height) from bottom to top and is smoothed.
## flat squeezes the depth. stripes: a second color and the height of one stripe.
func lathe(outline: Array, color: Color, at := Transform3D.IDENTITY, flat := 1.0, stripe := Color.TRANSPARENT, stripe_h := 0.0) -> void:
	var line := _smooth(outline)
	var form := at * Transform3D(Basis.from_scale(Vector3(1, 1, flat)), Vector3.ZERO)
	var wide := 0.0
	for p in line: wide = maxf(wide, p.x)
	if stripe_h <= 0.0:
		add(_turned(line, 24 if wide > 0.08 else 14), form, color)
		return
	# One ring after the other, cut where the color changes.
	var all := _turned_normals(line)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var y := a.y
		while y < b.y - 0.0001:
			var next := minf(b.y, (floorf(y / stripe_h + 0.001) + 1.0) * stripe_h)
			var t0 := (y - a.y) / (b.y - a.y)
			var t1 := (next - a.y) / (b.y - a.y)
			var ring := _turned(PackedVector2Array([a.lerp(b, t0), a.lerp(b, t1)]), 24, [all[i].lerp(all[i + 1], t0), all[i].lerp(all[i + 1], t1)])
			add(ring, form, stripe if posmod(int(floorf(y / stripe_h + 0.001)), 2) else color)
			y = next

static func _smooth(outline: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in outline.size() - 1:
		var p0: Vector2 = outline[maxi(i - 1, 0)]
		var p1: Vector2 = outline[i]
		var p2: Vector2 = outline[i + 1]
		var p3: Vector2 = outline[mini(i + 2, outline.size() - 1)]
		for s in 3:
			var p := p1.cubic_interpolate(p2, p0, p3, s / 3.0)
			out.append(Vector2(maxf(p.x, 0.0), p.y))
	out.append(outline[-1])
	return out

static func _turned_normals(line: PackedVector2Array) -> Array:
	var out := []
	for i in line.size():
		var t := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		out.append(Vector2(t.y, -t.x).normalized())
	return out

static func _turned(line: PackedVector2Array, seg: int, slopes := []) -> Array:
	var norm := slopes if not slopes.is_empty() else _turned_normals(line)
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var row := seg + 1
	for r in line.size():
		for s in row:
			var a := TAU * s / seg
			points.append(Vector3(sin(a) * line[r].x, line[r].y, cos(a) * line[r].x))
			norms.append(Vector3(sin(a) * norm[r].x, norm[r].y, cos(a) * norm[r].x))
	for r in line.size() - 1:
		for s in seg:
			var a := r * row + s
			idx.append_array([a, a + row, a + 1, a + 1, a + row, a + row + 1])
	return [points, norms, idx]

## A soft wire through some points, for glasses, smiles and straps. closed joins the ends.
func wire(through: Array, radius: float, color: Color, closed := false, flat := 1.0) -> void:
	var seg := 8 if radius > 0.012 else 6
	var count := through.size()
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var last_side := Vector3.ZERO
	var rings := count + (1 if closed else 0)
	for r in rings:
		var here: Vector3 = through[r % count]
		var next: Vector3 = through[(r + 1) % count] if closed or r < count - 1 else here
		var back: Vector3 = through[(r - 1 + count) % count] if closed or r > 0 else here
		var t := (next - back).normalized()
		var side := t.cross(Vector3.FORWARD if absf(t.z) < 0.9 else Vector3.UP).normalized() if last_side == Vector3.ZERO else (last_side - t * last_side.dot(t)).normalized()
		last_side = side
		var up := side.cross(t)
		for s in seg + 1:
			var a := TAU * s / seg
			var n := side * cos(a) + up * sin(a)
			points.append(here + side * cos(a) * radius + up * sin(a) * radius * flat)
			norms.append(n)
	for r in rings - 1:
		for s in seg:
			var a := r * (seg + 1) + s
			idx.append_array([a, a + 1, a + seg + 1, a + 1, a + seg + 2, a + seg + 1])
	add([points, norms, idx], Transform3D.IDENTITY, color)
	if not closed:
		ball(through[0], Vector3.ONE * radius, color)
		ball(through[-1], Vector3.ONE * radius, color)

## at is the middle of the box.
func box(at: Vector3, size: Vector3, color: Color, turn := Vector3.ZERO, bevel := 0.012) -> void:
	var a: Array = Kit.rounded_box(size, bevel).surface_get_arrays(0)
	add([a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX]], Transform3D(Basis.from_euler(turn), at), color)

extends Node3D
## Everything that moves along a line outside: cars, buses, trains, people, dogs and cyclists.
## Each sort is one MultiMesh, so a full street is a handful of draw calls. Lines end where the world
## has faded away; whoever arrives there starts again at the beginning, maybe as somebody else.

const Paint := preload("res://src/world/outside_paint.gd")
const HALF := {"car": 1.25, "mini": 0.98, "van": 1.5, "bus": 2.4, "lorry": 2.4, "bike": 0.6, "forklift": 0.9}   ## half the length
const STEP := 0.5
const BEAM := Color(0.5, 0.43, 0.3, 1.0)

## A line with points at equal distances.
class Way:
	var points := PackedVector3Array()
	var total := 0.0
	var stops := []            ## [position, group]: cars wait here while the light is red for their group
	var halt := -1.0           ## where the bus stops
	var hides := 0             ## the thing that says whether the line is in the way of the camera

	func _init(line: PackedVector2Array, off: float, y: float, back: bool) -> void:
		var raw := PackedVector2Array()
		for i in line.size(): raw.append(line[i] + Paint.side_of(line, i) * off)
		if back: raw.reverse()
		var i := 0
		var at := raw[0]
		var left := 0.0
		while i < raw.size() - 1:
			var len := at.distance_to(raw[i + 1])
			if len < left:
				left -= len
				i += 1
				at = raw[i]
				continue
			if left > 0.0: at = at.move_toward(raw[i + 1], left)
			points.append(Vector3(at.x, y, at.y))
			left = STEP
		total = (points.size() - 1) * STEP

	func at(s: float) -> Vector3:
		var k := clampf(s / STEP, 0.0, points.size() - 1.001)
		var i := int(k)
		return points[i].lerp(points[i + 1], k - i)

	## The place on the line closest to a point.
	func near(x: float, z: float) -> float:
		var best := 0
		for i in points.size():
			if Vector2(points[i].x - x, points[i].z - z).length_squared() < Vector2(points[best].x - x, points[best].z - z).length_squared(): best = i
		return best * STEP

## All things of one shape. Each frame the visible ones are listed again from the start.
class Sort:
	var many: MultiMesh
	var used := 0

	func put(at: Transform3D, free: Color) -> void:
		if used >= many.instance_count: return
		many.set_instance_transform(used, at)
		many.set_instance_custom_data(used, free)
		used += 1

	func done() -> void:
		if many.visible_instance_count != used: many.visible_instance_count = used
		used = 0

class Mover:
	var way: Way
	var s := 0.0
	var v := 0.0
	var want := 1.0
	var kind := ""             ## "" while it stays at home
	var size := 1.0
	var tone := Color.WHITE
	var wait := 0.0
	var luck := 0.0            ## who goes out first when it gets quiet
	var side := 0.0
	var phase := 0.0
	var pace := 0.0
	var look := 0              ## which body; -1 for trains
	var only := ""             ## always this kind
	var dog := -1
	var ahead := -1            ## the number of the one in front; not the thing itself, a circle would never be freed
	var braking := false
	var halted := false

var data: Dictionary
var plan: Dictionary
var fleet: Array[Mover] = []         ## cars and trains
var walkers: Array[Mover] = []
var people := 1.0                    ## share of the people and cars that are out, set by outside.gd
var cars := 1.0
var dark := 0.0
var scale_all := 1.0                 ## the office looks down on small cars
var reach := 40.0
var middle := Vector2.ZERO
var things := PackedVector4Array()   ## from outside.gd, for lines that can hide
var clock := 0.0
var _sorts := {}                     ## kind -> Sort
var _looks: Array[Sort] = []
var _umbrellas: Sort
var _dogs: Sort
var _beams: Sort
var _birds: Sort
var _flock := Vector3.ZERO           ## middle of their circle
var _flock_r := 9.0
var _rng := RandomNumberGenerator.new()
var _colors: Array[Color] = []

func _init() -> void:
	_rng.seed = 11

func sort(kind: String, mesh: Mesh, mat: Material, count: int, shadow := true) -> Sort:
	var one := Sort.new()
	one.many = MultiMesh.new()
	one.many.transform_format = MultiMesh.TRANSFORM_3D
	one.many.use_custom_data = true
	one.many.mesh = mesh
	one.many.instance_count = count
	one.many.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = "Many_" + kind
	node.multimesh = one.many
	node.material_override = mat
	node.layers = 2
	node.custom_aabb = AABB(Vector3(-80, -30, -80), Vector3(180, 60, 180))
	if not shadow: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_sorts[kind] = one
	return one

## Cars for some lanes. count is per lane.
func add_cars(lanes: Array, count: int, colors: Array[Color], only := "") -> void:
	_colors = colors
	for way: Way in lanes:
		var first := fleet.size()
		for i in count:
			var m := Mover.new()
			m.way = way
			m.s = way.total * (i + _rng.randf_range(0.15, 0.85)) / count
			m.luck = _rng.randf()
			m.only = only
			if count > 1: m.ahead = first + (i + 1) % count
			fleet.append(m)

func add_train(way: Way, cars_kinds: Array) -> void:
	for i in cars_kinds.size():
		var m := Mover.new()
		m.way = way
		m.kind = cars_kinds[i]
		m.v = data.speeds.train[0]
		m.want = m.v
		m.wait = 0.0
		m.s = way.total * 0.62 - i * 4.45
		m.look = -1
		fleet.append(m)

func add_people(ways: Array, count: int, meshes: Array, mat: Material, umbrella: Mesh, dog: Mesh, dogs: int) -> void:
	if ways.is_empty() or count == 0: return
	var total := count * ways.size()
	for mesh: Mesh in meshes:
		_looks.append(sort("person%d" % _looks.size(), mesh, mat, ceili(float(total) / meshes.size())))
	if umbrella: _umbrellas = sort("umbrella", umbrella, mat, total)
	if dogs > 0: _dogs = sort("dog", dog, mat, dogs)
	for i in total:
		var m := Mover.new()
		m.way = ways[i % ways.size()]
		m.s = m.way.total * (i / ways.size() + _rng.randf_range(0.1, 0.9)) / count
		m.look = i % meshes.size()
		m.luck = (i * 0.618) - floorf(i * 0.618)
		m.size = 0.72 if i % 6 == 5 else _rng.randf_range(0.94, 1.04)
		m.want = _rng.randf_range(data.speeds.person[0], data.speeds.person[1])
		m.side = _rng.randf_range(-0.07, 0.07)
		m.phase = _rng.randf() * TAU
		m.kind = "person"
		m.tone = _colors[(i * 3) % _colors.size()] if not _colors.is_empty() else Color.WHITE
		# The first in line gets the dog, so that it can be seen often.
		if i < dogs: m.dog = i
		# Everybody on one way walks in a row, every n-th in the list is on the same one.
		if count > 1: m.ahead = i + ways.size() if i + ways.size() < total else i % ways.size()
		walkers.append(m)

func add_beams(mesh: Mesh, mat: Material) -> void:
	_beams = sort("beam", mesh, mat, fleet.size(), false)

func add_birds(mesh: Mesh, mat: Material, count: int, at: Vector3, r: float) -> void:
	_flock = at
	_flock_r = r
	_birds = sort("bird", mesh, mat, count, false)

## Everybody is somewhere right away.
func begin() -> void:
	for m in fleet:
		if m.look >= 0: _choose(m)
		m.v = m.want
	for m in walkers: m.kind = "person" if m.luck < people else ""
	step(0.0)

## A new car, or nobody when the street is quiet.
func _choose(m: Mover) -> void:
	m.kind = ""
	m.halted = false
	m.want = 3.0
	if m.luck > cars: return
	m.kind = m.only
	var sum := 0.0
	for id: String in plan.mix:
		if _sorts.has(id): sum += plan.mix[id]
	var dice := _rng.randf() * sum
	for id: String in plan.mix:
		if m.only != "": break
		if not _sorts.has(id): continue
		dice -= plan.mix[id]
		if dice <= 0.0:
			m.kind = id
			break
	var speeds: Array = data.speeds[m.kind]
	m.want = _rng.randf_range(speeds[0], speeds[1])
	m.tone = _colors[_rng.randi() % _colors.size()]

func step(delta: float) -> void:
	delta = minf(delta, 0.1)
	clock += delta
	for m in fleet: _drive(m, delta)
	for m in walkers: _walk(m, delta)
	if _birds: _fly()
	for kind in _sorts: (_sorts[kind] as Sort).done()

func _drive(m: Mover, delta: float) -> void:
	if m.look < 0:
		# Trains only roll. After the last car they take a long break.
		if m.wait > 0.0:
			m.wait -= delta
			return
		m.s += m.v * delta
		if m.s > m.way.total:
			m.s -= m.way.total
			m.wait = 34.0
		if m.s > 0.0: _put(m)
		return
	var free := INF
	var next: Mover = fleet[m.ahead] if m.ahead >= 0 else null
	if next and next.kind != "" and m.kind != "":
		free = fposmod(next.s - m.s, m.way.total) - (HALF[next.kind] + HALF[m.kind]) * scale_all - 0.55 * scale_all
	if not m.way.stops.is_empty():
		for stop: Array in m.way.stops:
			var ahead: float = stop[0] - m.s - (HALF.get(m.kind, 1.0) as float) * scale_all
			if ahead > -0.25 and ahead < free and not green(stop[1]): free = ahead
	if m.kind == "bus" and m.way.halt >= 0.0:
		if m.wait > 0.0:
			m.wait -= delta
			free = 0.0
		elif not m.halted:
			var ahead := m.way.halt - m.s
			if ahead > 0.0 and ahead < 5.0:
				free = minf(free, ahead)
				if ahead < 0.12:
					m.halted = true
					m.wait = 4.5
	var goal := minf(m.want * scale_all, maxf(0.0, free * 1.3))
	m.braking = goal < m.v - 0.08 or m.v < 0.06
	m.v = move_toward(m.v, goal, (5.0 if goal < m.v else 1.5) * scale_all * delta)
	m.s += m.v * delta
	if m.s > m.way.total:
		m.s -= m.way.total
		_choose(m)
	if m.kind != "": _put(m)

## Two groups take turns, with a moment of red for both.
func green(group: int) -> bool:
	var t := fposmod(clock, 18.0)
	return t < 7.0 if group == 0 else (t > 9.0 and t < 16.0)

func _put(m: Mover) -> void:
	var at := m.way.at(m.s)
	if Vector2(at.x, at.z).distance_to(middle) > reach: return
	var half: float = 0.8 * scale_all
	var dir := (m.way.at(m.s + half) - m.way.at(m.s - half)).normalized()
	var up := things[m.way.hides].w if m.way.hides > 0 and m.way.hides < things.size() else 1.0
	if up < 0.01: return
	var turned := Basis(Vector3.UP.cross(dir), Vector3.UP, dir)
	(_sorts[m.kind] as Sort).put(Transform3D(turned * Basis.from_scale(Vector3(scale_all, scale_all * up, scale_all)), at), Color(m.tone.r, m.tone.g, m.tone.b, 1.0 if m.braking else 0.0))
	if _beams and m.look >= 0 and dark > 0.05:
		_beams.put(Transform3D(turned * Basis.from_scale(Vector3.ONE * scale_all), at + dir * (HALF[m.kind] as float) * scale_all + Vector3(0, 0.05, 0)), BEAM)

func _walk(m: Mover, delta: float) -> void:
	var goal := m.want
	if m.wait > 0.0:
		m.wait -= delta
		goal = 0.0
	elif _rng.randf() < delta * 0.018:
		m.wait = _rng.randf_range(1.5, 5.0)
	# Nobody walks through somebody else.
	var next: Mover = walkers[m.ahead] if m.ahead >= 0 else null
	if next and next.kind != "" and fposmod(next.s - m.s, m.way.total) < 0.85: goal = minf(goal, next.v * 0.9)
	m.v = move_toward(m.v, goal, delta * 1.6)
	m.s += m.v * delta
	m.phase += m.v * delta * TAU / (0.62 * m.size)
	if m.s > m.way.total:
		m.s = 0.0
		m.kind = "person" if m.luck < people else ""
	if m.kind == "": return
	var at := m.way.at(m.s)
	if Vector2(at.x, at.z).distance_to(middle) > reach: return
	m.pace = m.v / m.want
	var dir := (m.way.at(m.s + 0.3) - m.way.at(m.s - 0.3)).normalized()
	var right := Vector3.UP.cross(dir)
	at += right * m.side
	var turned := Basis(right, Vector3.UP, dir)
	_looks[m.look].put(Transform3D(turned * Basis.from_scale(Vector3.ONE * m.size), at), Color(fposmod(m.phase, TAU), m.pace, 1.0 if _umbrellas else 0.0, 0.0))
	if _umbrellas: _umbrellas.put(Transform3D(turned * Basis(Vector3.RIGHT, 0.1), at + (turned * Vector3(-0.13, 1.18, 0.12)) * m.size), m.tone)
	if m.dog >= 0 and _dogs: _dogs.put(Transform3D(turned, at + turned * Vector3(0.42, 0, 0.4)), Color(fposmod(m.phase * 1.7, TAU), m.pace, 0, 0))

## A loose group that circles, up and down a little.
func _fly() -> void:
	for i in _birds.many.instance_count:
		var a := clock * 0.22 + i * 0.13 + 0.05 * sin(clock * 0.7 + i * 2.0)
		var r := _flock_r + 0.7 * sin(i * 2.4) + 0.4 * sin(clock * 0.4 + i)
		var at := _flock + Vector3(cos(a) * r, 0.5 * sin(clock * 0.5 + i * 1.7) + 0.25 * (i % 3), sin(a) * r * 0.8)
		var dir := Vector3(-sin(a), 0.0, cos(a) * 0.8).normalized()
		var right := Vector3.UP.cross(dir)
		var beat := 0.75 if fposmod(clock * 0.35 + i * 0.21, 1.0) < 0.7 else 0.08     # Now and then they glide.
		_birds.put(Transform3D(Basis(right, Vector3.UP, dir) * Basis(Vector3.BACK, -0.25), at), Color(fposmod(clock * 11.0 + i * 1.9, TAU), beat, 0, 0))

extends Node3D
## The city as a small model on a table: streets, houses, the river, the harbor and the six places the lab can
## live in. city_map.gd shows it. It is laid out by rules from a fixed random number, so it is always the same city.
## Positions on the map ("at" in data/city.json) are [right, up] as seen on screen, from the middle.

const Content := preload("res://src/core/content.gd")
const Parts := preload("res://src/world/city_parts.gd")

const YAW := 0.5                          ## how far the streets are turned from the view
const BLOCK := Vector2(5.2, 4.4)          ## from street to street
const STREET := 0.36                      ## half the width of a street
const WALK := 0.56                        ## the same with the pavement
const REACH := Vector2(36, 24)            ## how far the land goes, as seen on screen
const RIVER := [Vector2(-5.0, 26), Vector2(-2.6, 15), Vector2(-0.6, 9.5), Vector2(-0.4, 4.0), Vector2(0.4, 0.0), Vector2(0.0, -4.0), Vector2(1.0, -8.0), Vector2(1.8, -10.7)]
const RIVER_WIDE := 1.9
const SEA := [Vector2(-1.5, -26), Vector2(-0.6, -14.5), Vector2(0.75, -11.3), Vector2(2.9, -10.0), Vector2(5.0, -9.3), Vector2(12.0, -9.0), Vector2(19.0, -9.6), Vector2(26.0, -7.0), Vector2(38.0, -7.5), Vector2(38.0, -26)]
const CARS := 34
const LIFT := 0.4                         ## how high a place comes up under the mouse
## Room for things there is only one of: middle on the map and how much space they need.
const LANDMARKS := {"wheel": [Vector2(3.4, -4.4), 1.75], "tower": [Vector2(-3.0, -7.6), 0.75], "fountain": [Vector2(-2.6, 1.4), 0.9], "farm": [Vector2(18.4, 9.8), 1.9], "farm2": [Vector2(-15.2, 11.4), 1.9],
	"cows": [Vector2(14.5, -0.3), 1.9], "mill": [Vector2(8.6, 12.2), 0.7], "mill2": [Vector2(12.0, 13.6), 0.7], "mill3": [Vector2(-9.6, 12.6), 0.7]}

var style: Dictionary
var season := "summer"
var places := []                          ## ids from bedroom to data center
var materials := {}                       ## place id -> its own material, so that it can look asleep or lit up
var glowing := []                         ## every material that wants to know how dark it is
var tops := {}                            ## place id -> point above its roof, for the pin
var bounds := {}                          ## place id -> AABB
var roads := AStar2D.new()                ## crossings and the streets between them
var _parts: Parts
var _spots := {}                          ## place id -> middle on the ground
var _homes := {}                          ## place id -> its node
var _ground: Parts
var _spin := []                           ## [node, axis, speed]
var _cars := []
var _car_mesh: Array[MultiMesh] = []
var _boats := []
var _clouds := []
var _clock := 0.0

static func flat(at: Vector2) -> Vector3:
	return Vector3(cos(YAW), 0, -sin(YAW)) * at.x - Vector3(sin(YAW), 0, cos(YAW)) * at.y

static func seen(p: Vector3) -> Vector2:
	return Vector2(p.x * cos(YAW) - p.z * sin(YAW), -p.x * sin(YAW) - p.z * cos(YAW))

func setup(p_style: Dictionary, p_season: String) -> void:
	style = p_style
	season = p_season
	_parts = Parts.new(style, season, 21)
	_ground = Parts.new(style, season, 5)
	for r in Content.rooms():
		places.append(r.id)
		var info: Dictionary = Content.table("city").places[r.id]
		_spots[r.id] = flat(Vector2(info.at[0], info.at[1]))
	_water()
	_streets()
	_blocks()
	_landmarks()
	var mat := _parts.material()
	glowing.append(mat)
	_ground.build(self, mat)
	_parts.build(self, mat)
	glowing.append(_parts.build_shine(self))
	for id in places: _place(id)
	_traffic(mat)
	_sky(mat)

func spot(id: String) -> Vector3:
	return _spots[id]


# --- Land and water -------------------------------------------------------------------------------

static func wet(at: Vector2, margin := 0.0) -> bool:
	for i in RIVER.size() - 1:
		if Geometry2D.get_closest_point_to_segment(at, RIVER[i], RIVER[i + 1]).distance_to(at) < RIVER_WIDE * 0.5 + margin: return true
	if Geometry2D.is_point_in_polygon(at, PackedVector2Array(SEA)): return true
	if margin > 0.0:
		for i in SEA.size() - 1:
			if Geometry2D.get_closest_point_to_segment(at, SEA[i], SEA[i + 1]).distance_to(at) < margin: return true
	return false

## Where the river is at some height of the map.
static func _river_x(up: float) -> float:
	for i in RIVER.size() - 1:
		var a: Vector2 = RIVER[i]
		var b: Vector2 = RIVER[i + 1]
		if up <= a.y and up >= b.y: return lerpf(a.x, b.x, (a.y - up) / maxf(0.01, a.y - b.y))
	return RIVER[-1].x

func zone(at: Vector2) -> String:
	if at.y > 10.2 or at.x < -20.5 or (at.y < -11.5 and at.x < 0.0): return "fields"
	var side := at.x - _river_x(at.y)
	if side < 0.0:
		if side > -6.4: return "park" if at.y > 2.6 else "oldtown"
		return "suburb"
	if at.x > 10.6 and at.y > -2.2: return "fields"
	return "downtown" if at.y > -1.8 else "harbor"

func _water() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/city_water.gdshader")
	m.set_shader_parameter("color", _parts.tone("accent2").lerp(Color("#4a9fb0"), 0.55))
	m.set_shader_parameter("sky", _parts.tone("sky").lerp(Color.WHITE, 0.3))
	m.set_shader_parameter("lamp", Color(style.lamp))
	m.set_shader_parameter("gloom", 0.6 if style.has("window") else 0.0)
	m.set_shader_parameter("snow", 1.0 if style.get("snow", false) else 0.0)
	glowing.append(m)
	var line := _smooth(RIVER)
	_sheet(_ribbon(line, RIVER_WIDE), 0.1, m)
	var coast := _smooth(SEA.slice(1, -1))
	var shore := StandardMaterial3D.new()
	shore.albedo_color = _parts.tone("concrete", 0.2) if not style.get("snow", false) else Color("#dfe7f3")
	shore.roughness = 0.9
	_sheet(_ribbon(line, RIVER_WIDE + 0.5), 0.085, shore)
	var sea := PackedVector2Array([SEA[0]])
	sea.append_array(coast)
	sea.append(SEA[-1])
	var points := PackedVector3Array()
	for i in Geometry2D.triangulate_polygon(sea): points.append(flat(sea[i]))
	_sheet([points, PackedVector2Array()], 0.115, m)
	# The quay on both sides of the river mouth.
	for part in [SEA.slice(1, 3), SEA.slice(3, -1)]: _sheet(_ribbon(_smooth(part), 0.7), 0.13, shore)

func _smooth(through: Array) -> PackedVector2Array:
	var c := Curve2D.new()
	for i in through.size():
		var t: Vector2 = (through[mini(i + 1, through.size() - 1)] - through[maxi(i - 1, 0)]) / 6.0
		c.add_point(through[i], -t, t)
	return c.tessellate(4, 3.0)

## [triangles, uv] of a band along a line.
func _ribbon(line: PackedVector2Array, wide: float) -> Array:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var edge := []
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized().orthogonal() * wide * 0.5
		edge.append([flat(line[i] + way), flat(line[i] - way)])
	for i in line.size() - 1:
		for n in [[i, 0], [i + 1, 0], [i, 1], [i, 1], [i + 1, 0], [i + 1, 1]]:
			points.append(edge[n[0]][n[1]])
			uv.append(Vector2(n[1], n[0]))
	return [points, uv]

func _sheet(shape: Array, high: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: PackedVector3Array = shape[0]
	for i in range(0, pts.size(), 3):
		var order := [i, i + 1, i + 2]
		if (pts[i + 1] - pts[i]).cross(pts[i + 2] - pts[i]).y > 0.0: order.reverse()
		for n in order:
			st.set_normal(Vector3.UP)
			st.set_uv(shape[1][n] if not shape[1].is_empty() else Vector2(0.5, 0.5))
			st.add_vertex(pts[n] + Vector3(0, high, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Streets --------------------------------------------------------------------------------------

const SPAN := 9

static func crossing(i: int, j: int) -> Vector3:
	return Vector3(i * BLOCK.x, 0, j * BLOCK.y)

static func _key(i: int, j: int) -> int:
	return (i + 50) * 100 + j + 50

## Does a street belong here? The country has only the ones that lead somewhere.
func _has_street(a: Vector3, b: Vector3) -> bool:
	var mid := seen((a + b) * 0.5)
	if absf(mid.x) > REACH.x or absf(mid.y) > REACH.y: return false
	for id in places:
		if _yard(id).grow(-0.1).intersects(Rect2(Vector2(minf(a.x, b.x) - 0.3, minf(a.z, b.z) - 0.3), Vector2(absf(a.x - b.x) + 0.6, absf(a.z - b.z) + 0.6))): return false
	if wet(seen(a), 0.45) or wet(seen(b), 0.45): return false
	var over := false
	for k in range(1, 6): over = over or wet(seen(a.lerp(b, k / 6.0)), 0.3)
	if over: return a.z == b.z and zone(mid) != "fields"
	if zone(seen(a)) != "fields" and zone(seen(b)) != "fields": return true
	var home: Vector2 = seen(_spots["datacenter"])
	return mid.distance_to(home) < 7.0 and mid.x < home.x + 3.0 or (a.z == b.z and roundi(a.z / BLOCK.y) == 0)

## The ground a place needs for itself.
func _yard(id: String) -> Rect2:
	var s: float = Content.table("city").places[id].size
	var wide := Vector2(s, s * 0.78) if s > 3.0 else Vector2(s, s)
	return Rect2(Vector2(_spots[id].x, _spots[id].z) - wide * 0.5, wide)

func _streets() -> void:
	var tar := _ground.tone("dark", 0.32).lerp(_ground.tone("concrete"), 0.32)
	var paint := Color("#f4ecd8")
	for i in range(-SPAN, SPAN + 1):
		for j in range(-SPAN, SPAN + 1):
			roads.add_point(_key(i, j), Vector2(i * BLOCK.x, j * BLOCK.y))
	for i in range(-SPAN, SPAN):
		for j in range(-SPAN, SPAN):
			for step in [Vector2i(1, 0), Vector2i(0, 1)]:
				var a := crossing(i, j)
				var b := crossing(i + step.x, j + step.y)
				if not _has_street(a, b): continue
				roads.connect_points(_key(i, j), _key(i + step.x, j + step.y))
				var mid := (a + b) * 0.5
				var turn := 0.0 if step.x == 1 else PI / 2
				var long := a.distance_to(b)
				var bridge := wet(seen(mid), 0.3) or wet(seen(a.lerp(b, 0.25)), 0.3) or wet(seen(a.lerp(b, 0.75)), 0.3)
				_ground.put("box", mid, Vector3(long + STREET * 2.0, 0.05, STREET * 2.0), tar, Parts.ROAD, 0.0, turn, 0.0)
				for d in 5:
					var at := a.lerp(b, (d + 1.0) / 6.0)
					_ground.put("box", at + Vector3(0, 0.03, 0), Vector3(0.3, 0.026, 0.045), paint, Parts.ROAD, 0.0, turn, 0.0)
				if bridge: _bridge(mid, turn, long)
				elif zone(seen(mid)) != "fields":
					for side in [-1.0, 1.0]:
						_parts.lamp_post(mid + Vector3(0, 0.05, side * (STREET + 0.08)).rotated(Vector3.UP, turn), turn + side * PI / 2)

func _bridge(mid: Vector3, turn: float, long: float) -> void:
	_parts.at(mid, turn)
	var stone := _parts.tone("concrete", 0.25)
	_parts.put("box", Vector3(0, 0.16, 0), Vector3(long - 0.7, 0.09, 0.84), _parts.tone("dark", 0.36).lerp(stone, 0.3), Parts.ROAD, 0.0, 0.0, 0.0)
	for side in [-1.0, 1.0]:
		_parts.put("box", Vector3(0, 0.12, side * 0.46), Vector3(long - 0.6, 0.24, 0.08), stone, Parts.PLAIN, 0.0, 0.0, 0.015)
		for i in 5:
			_parts.put("box", Vector3((i - 2) * (long - 1.0) / 4.0, 0.1, side * 0.46), Vector3(0.13, 0.36, 0.13), stone.lightened(0.1))
		for i in 2: _parts.lamp_post(Vector3((i - 0.5) * (long - 1.2), 0.3, side * 0.46), side * PI / 2)
	_parts.at(Vector3.ZERO)

func _is_open(p: Vector3, half: float) -> bool:
	if wet(seen(p), half + 0.35): return false
	for id in places:
		if _yard(id).grow(half).has_point(Vector2(p.x, p.z)): return false
	for mark in LANDMARKS.values():
		if seen(p).distance_to(mark[0]) < mark[1] + half: return false
	return true


# --- Blocks ---------------------------------------------------------------------------------------

func _blocks() -> void:
	var land := _ground.grass()
	_ground.put("box", Vector3(0, -0.2, 0), Vector3(130, 0.2, 130), land, Parts.GRASS, 0.0, 0.0, 0.0)
	for i in range(-SPAN, SPAN):
		for j in range(-SPAN, SPAN):
			var mid := Vector3((i + 0.5) * BLOCK.x, 0, (j + 0.5) * BLOCK.y)
			var at := seen(mid)
			if absf(at.x) > REACH.x or absf(at.y) > REACH.y: continue
			var kind := zone(at)
			var pave := _ground.tone("concrete", 0.28)
			if kind != "fields":
				_ground.put("box", mid, Vector3(BLOCK.x - STREET * 2.0, 0.06, BLOCK.y - STREET * 2.0), pave, Parts.GRASS, 0.0, 0.0, 0.0)
				if kind in ["suburb", "park"]:
					_ground.put("box", mid, Vector3(BLOCK.x - WALK * 2.0, 0.075, BLOCK.y - WALK * 2.0), land.lightened(0.05), Parts.GRASS, 0.0, 0.0, 0.0)
			_parts.at(mid + Vector3(0, 0.06, 0))
			call("_fill_" + kind, mid)
	_parts.at(Vector3.ZERO)

func _put_tree(mid: Vector3, off: Vector3, size: float) -> void:
	if _is_open(mid + off, 0.12): _parts.tree(off, size)

func _fill_suburb(mid: Vector3) -> void:
	var r := _parts.rng
	for row in [-1.0, 1.0]:
		for n in 3:
			var off := Vector3((n - 1) * 1.42 + r.randf_range(-0.08, 0.08), 0, row * 0.82)
			if not _is_open(mid + off, 0.5): continue
			_parts.house(off, 0.0 if row > 0.0 or r.randf() < 0.35 else PI, 1.0)
			_put_tree(mid, off + Vector3(0.68, 0, row * r.randf_range(-0.5, 0.45)), 0.8)
			if r.randf() < 0.6: _parts.bush(off + Vector3(-0.52, 0, row * 0.55))
	# What happens between the houses.
	for n in 3:
		var off := Vector3((n - 1) * 1.42 + 0.35, 0, r.randf_range(-0.1, 0.1))
		if not _is_open(mid + off, 0.2): continue
		match r.randi() % 5:
			0:
				_parts.put("box", off, Vector3(0.62, 0.035, 0.36), Color("#f3efe4"))
				_parts.put("box", off + Vector3(0, 0.012, 0), Vector3(0.52, 0.035, 0.26), Color("#6fc4d6"), Parts.PLAIN, 0.0, 0.0, 0.0)
			1:
				# A flower bed.
				_parts.put("box", off, Vector3(0.5, 0.05, 0.3), _parts.tone("soil"))
				for f in 7: _parts.put("ball", off + Vector3(r.randf_range(-0.2, 0.2), 0.03, r.randf_range(-0.1, 0.1)), Vector3(0.09, 0.09, 0.09), _parts.pick(["accent", "yellow", "#f3b6c8", "#c79be0", "plastic"]))
			2: _parts.put("box", off, Vector3(0.3, 0.26, 0.26), _parts.tone("wood"), Parts.RIBS, 0.06)
			_: _put_tree(mid, off, 0.9)

func _fill_oldtown(mid: Vector3) -> void:
	var r := _parts.rng
	var w := BLOCK.x - WALK * 2.0
	var d := BLOCK.y - WALK * 2.0
	for side in [-1.0, 1.0]:
		var x := -w * 0.5
		while x < w * 0.5 - 0.6:
			var wide := minf(r.randf_range(0.72, 1.05), w * 0.5 - x)
			var off := Vector3(x + wide * 0.5, 0, side * (d * 0.5 - 0.47))
			if _is_open(mid + off, 0.42): _parts.townhouse(off, 0.0 if side > 0.0 else PI, wide, 0.94)
			x += wide
	for side in [-1.0, 1.0]:
		var off := Vector3(side * (w * 0.5 - 0.47), 0, 0)
		if _is_open(mid + off, 0.45) and r.randf() < 0.75: _parts.townhouse(off, side * PI / 2, d - 1.96, 0.94)
	for n in 3: _put_tree(mid, Vector3((n - 1) * 0.8, 0, r.randf_range(-0.25, 0.25)), 0.75)

func _fill_downtown(mid: Vector3) -> void:
	var r := _parts.rng
	var core := seen(mid).distance_to(Vector2(5.0, 4.5))
	var w := BLOCK.x - WALK * 2.0
	var d := BLOCK.y - WALK * 2.0
	for x in 3:
		for z in 2:
			var off := Vector3((x - 1) * w / 3.0, 0, (z - 0.5) * d / 2.0)
			if not _is_open(mid + off, 0.62): continue
			if r.randf() < 0.13:
				# A small square with trees.
				_parts.put("box", off, Vector3(1.1, 0.05, 1.3), _parts.grass(), Parts.GRASS)
				for n in 3: _put_tree(mid, off + Vector3((n - 1) * 0.32, 0, (n % 2 - 0.5) * 0.6), 0.75)
				continue
			var high := clampf(6.2 - core * 0.62 + r.randf_range(-1.5, 1.2), 1.3, 6.4)
			if z == 1: high *= 0.72       # Lower in front, so that the ones behind can be seen.
			var by := seen(mid + off) - seen(_spots["office"])
			if absf(by.x) < 2.6 and by.y < -1.0: high = minf(high, 1.5 + r.randf() * 0.7)
			_parts.tower(off, r.randf_range(0.95, 1.2), r.randf_range(1.0, 1.25), high)
	for x in 5:
		if r.randf() < 0.7: _put_tree(mid, Vector3((x - 2) * 0.95, 0, d * 0.5 + 0.1), 0.5)

func _fill_park(mid: Vector3) -> void:
	var r := _parts.rng
	for n in 26:
		var off := Vector3(r.randf_range(-0.5, 0.5) * (BLOCK.x - 1.5), 0, r.randf_range(-0.5, 0.5) * (BLOCK.y - 1.5))
		# A path stays free.
		if absf(off.z - 0.35 * sin(off.x * 1.4)) < 0.32: continue
		_put_tree(mid, off, r.randf_range(0.75, 1.15))
	for n in 12:
		var x := (n / 11.0 - 0.5) * (BLOCK.x - 1.2)
		_parts.put("cyl", Vector3(x, 0.0, 0.35 * sin(x * 1.4)), Vector3(0.52, 0.028, 0.44), _parts.tone("#ead9b0"))

func _fill_harbor(mid: Vector3) -> void:
	var r := _parts.rng
	for x in 2:
		var off := Vector3((x - 0.5) * 2.0, 0, 0.0)
		if r.randf() < 0.62:
			if _is_open(mid + off, 1.0): _parts.hall(off, 0.0, 1.75, r.randf_range(1.5, 2.4), r.randf_range(0.55, 0.85), Color.TRANSPARENT, r.randf() < 0.4)
		else:
			for z in 2:
				var at := off + Vector3(0, 0, (z - 0.5) * 1.3 - 0.45)
				if _is_open(mid + at, 0.7): _parts.containers(at, 3)
	if _is_open(mid + Vector3(0, 0, -1.2), 0.4) and r.randf() < 0.5:
		for n in 2: _parts.put("cyl", Vector3(n * 0.55 - 0.3, 0, -1.25), Vector3(0.48, 0.95, 0.48), _parts.tone("plastic"), Parts.RIBS, 0.1)

const CROPS := {"spring": ["#a9c866", "#8ebb5a", "#c7b48a", "#b8d07a", "#d9a7c4"], "summer": ["#e3c766", "#a7bf5e", "#c9a85e", "#9a86c4", "#8db257"],
	"autumn": ["#c79a52", "#a8804c", "#d8b45c", "#9a7a4e", "#b8973f"], "winter": ["#a89a80", "#9aa58a", "#b5a98c", "#8f9a82", "#a4a08c"]}

func _fill_fields(mid: Vector3) -> void:
	var r := _parts.rng
	if wet(seen(mid), 1.6): 
		for n in 5: _put_tree(mid, Vector3(r.randf_range(-2.2, 2.2), 0, r.randf_range(-1.8, 1.8)), 1.05)
		return
	if r.randf() < 0.24:
		# A little wood.
		for n in 22: _put_tree(mid, Vector3(r.randf_range(-2.4, 2.4), 0, r.randf_range(-2.0, 2.0)), r.randf_range(0.95, 1.4))
		return
	var split := r.randf_range(-0.7, 0.7)
	for side in [-1.0, 1.0]:
		var wide: float = BLOCK.x * 0.5 - 0.42 - side * split
		var off := Vector3(side * (wide * 0.5 + 0.1) + split, -0.06, 0)
		if not _is_open(mid + off, 0.9): continue
		var crop: Array = CROPS[season]
		_parts.put("box", off, Vector3(wide, 0.05 + r.randf() * 0.06, BLOCK.y - 0.8), _parts.tone(crop[r.randi() % crop.size()], r.randf_range(-0.06, 0.06)), Parts.ROWS, 0.26, 0.0, 0.02)
		if r.randf() < 0.35:
			for n in 4: _parts.put("cyl", off + Vector3(r.randf_range(-0.4, 0.4) * wide, 0.08, r.randf_range(-1.5, 1.5)), Vector3(0.22, 0.17, 0.22), _parts.tone("#e2c471"))
	for n in 4: _put_tree(mid, Vector3((n - 1.5) * 1.2 + r.randf_range(-0.3, 0.3), -0.06, -BLOCK.y * 0.5 + 0.1), 0.85)

## Things there is only one of. Those that move are nodes of their own.
func _landmarks() -> void:
	var p := _parts
	var white := p.tone("plastic")
	# A wheel by the river, with a view of everything.
	var at := flat(LANDMARKS.wheel[0])
	p.at(at, YAW)
	p.put("cyl", Vector3(0, 0.05, 0), Vector3(3.0, 0.06, 2.4), p.tone("#ead9b0"))
	for side in [-1.0, 1.0]:
		for lean in [-1.0, 1.0]:
			p.place("box", Transform3D(Basis(Vector3(0, 0, 1), lean * 0.42).scaled_local(Vector3(0.09, 2.05, 0.09)), Vector3(lean * 0.4, 1.0, side * 0.3)), white, Parts.PLAIN, 0.0, 0.01)
	p.put("box", Vector3(0.2, 0.08, 0.72), Vector3(0.5, 0.4, 0.36), p.tone("accent"), Parts.RIBS, 0.1)
	p.put("hip", Vector3(0.2, 0.48, 0.72), Vector3(0.62, 0.22, 0.48), p.tone("yellow"))
	for n in 5: p.tree(Vector3(cos(n * 1.1 + 2.0) * 1.35, 0.05, sin(n * 1.1 + 2.0) * 1.1), 0.7)
	_moving(at + Vector3(0, 1.95, 0), Vector3(0, YAW, 0), Vector3(0, 0, 0.16), _wheel)
	# A clock tower in the old town.
	p.at(flat(LANDMARKS.tower[0]))
	p.put("box", Vector3(0, 0.06, 0), Vector3(0.9, 3.0, 0.9), p.tone("#d9b98c"), Parts.HOME, 0.55)
	p.put("box", Vector3(0, 3.0, 0), Vector3(1.02, 0.8, 1.02), p.tone("trim"))
	for side in [Vector3(0, 3.4, 0.52), Vector3(0.52, 3.4, 0)]:
		var face := Basis(Vector3(1, 0, 0), PI / 2) if side.z > 0.0 else Basis(Vector3(0, 0, 1), PI / 2)
		p.place("cyl", Transform3D(face.scaled_local(Vector3(0.6, 0.03, 0.6)), side), Color("#fff4d8"), Parts.GLOW, 0.8)
		for hand in [[0.24, 0.6], [0.17, 2.6]]:
			var turn := (Basis(Vector3(0, 0, 1), hand[1]) if side.z > 0.0 else Basis(Vector3(1, 0, 0), hand[1])) as Basis
			p.place("box", Transform3D(turn.scaled_local(Vector3(0.035, hand[0], 0.035)), side + turn * Vector3(0, float(hand[0]) * 0.5, 0) + Vector3(0.03 if side.x > 0.0 else 0.0, 0, 0.03 if side.z > 0.0 else 0.0)), p.tone("darker"))
	p.put("hip", Vector3(0, 3.8, 0), Vector3(1.2, 1.2, 1.2), p.tone("accent2"))
	# The fountain that every taxi passes twice.
	p.at(flat(LANDMARKS.fountain[0]))
	p.put("cyl", Vector3(0, 0.06, 0), Vector3(1.5, 0.05, 1.5), p.tone("#ead9b0"))
	p.put("cyl", Vector3(0, 0.08, 0), Vector3(0.95, 0.16, 0.95), p.tone("concrete", 0.3))
	p.put("cyl", Vector3(0, 0.12, 0), Vector3(0.82, 0.14, 0.82), Color("#79c9d8"))
	p.put("cyl", Vector3(0, 0.2, 0), Vector3(0.14, 0.4, 0.14), p.tone("concrete", 0.3))
	p.put("cyl", Vector3(0, 0.56, 0), Vector3(0.42, 0.06, 0.42), p.tone("concrete", 0.3))
	p.put("ball", Vector3(0, 0.56, 0), Vector3(0.24, 0.3, 0.24), Color("#c9f0f5"))
	# Farms, with an audience of cows.
	for farm in ["farm", "farm2"]:
		p.at(flat(LANDMARKS[farm][0]))
		p.put("box", Vector3(0, 0, 0), Vector3(3.0, 0.03, 2.6), p.grass().lightened(0.1), Parts.GRASS)
		p.put("box", Vector3(-0.3, 0, -0.3), Vector3(1.3, 0.8, 1.5), p.tone("#b5483a"), Parts.RIBS, 0.12)
		p._gable(Vector3(-0.3, 0.8, -0.3), Vector3(1.3, 0.6, 1.5), p.tone("#b5483a"), p.tone("#f1ece0", -0.1), false)
		p.put("box", Vector3(-0.3, 0, 0.46), Vector3(0.5, 0.5, 0.03), white)
		p.put("cyl", Vector3(0.75, 0, -0.6), Vector3(0.5, 1.4, 0.5), p.tone("metal", 0.2), Parts.RIBS, 0.1)
		p.put("ball", Vector3(0.75, 1.16, -0.6), Vector3(0.5, 0.48, 0.5), p.tone("metal", 0.1))
		for n in 3: p.put("cyl", Vector3(0.6 + (n % 2) * 0.28, 0, 0.6 + n * 0.16), Vector3(0.24, 0.2, 0.24), p.tone("#e2c471"))
		p.tree(Vector3(-1.2, 0, 0.7), 1.2)
	p.at(flat(LANDMARKS.cows[0]))
	p.put("box", Vector3.ZERO, Vector3(3.3, 0.04, 2.6), p.grass(), Parts.GRASS)
	for n in 14:
		var x := (n % 7 - 3) * 0.54
		p.put("box", Vector3(x, 0, 1.3 if n < 7 else -1.3), Vector3(0.05, 0.24, 0.05), p.tone("wood"), Parts.PLAIN, 0.0, 0.0, 0.0)
	for z in [-1.3, 1.3]: p.put("box", Vector3(0, 0.15, z), Vector3(3.3, 0.04, 0.03), p.tone("wood"), Parts.PLAIN, 0.0, 0.0, 0.0)
	for n in 6: p.cow(Vector3(-1.1 + (n % 3) * 1.0 + p.rng.randf() * 0.4, 0.04, -0.6 + (n / 3) * 0.9 + p.rng.randf() * 0.3), p.rng.randf() * TAU)
	for mill in ["mill", "mill2", "mill3"]:
		at = flat(LANDMARKS[mill][0])
		p.at(at)
		p.turbine_pole(Vector3.ZERO, 3.0)
		_moving(at + Vector3(0, 3.02, 0.2), Vector3.ZERO, Vector3(0, 0, -1.1 - p.rng.randf() * 0.4), _blades)
	_harbor_front()
	p.at(Vector3.ZERO)

func _harbor_front() -> void:
	var p := _parts
	for u in [6.4, 11.4]:
		p.at(flat(Vector2(u, -8.75)), YAW)
		var c := p.tone("yellow") if u < 8.0 else p.tone("accent")
		for x in [-0.4, 0.4]:
			for z in [-0.35, 0.35]: p.put("box", Vector3(x, 0.1, z), Vector3(0.09, 1.7, 0.09), c, Parts.PLAIN, 0.0, 0.0, 0.01)
		p.put("box", Vector3(0, 1.75, 0), Vector3(1.0, 0.14, 0.85), c)
		p.put("box", Vector3(0, 1.88, 0.6), Vector3(0.16, 0.12, 3.0), c.lightened(0.1))
		p.put("box", Vector3(0.0, 1.88, -0.3), Vector3(0.36, 0.34, 0.36), p.tone("plastic"))
		p.place("box", Transform3D(Basis(Vector3(1, 0, 0), 0.95).scaled_local(Vector3(0.05, 1.5, 0.05)), Vector3(0, 2.3, 0.6)), c)
		p.put("box", Vector3(0, 1.0, 1.7), Vector3(0.02, 0.9, 0.02), p.tone("dark"), Parts.PLAIN, 0.0, 0.0, 0.0)
		p.put("box", Vector3(0, 0.78, 1.7), Vector3(0.7, 0.22, 0.24), p.tone("accent2"), Parts.RIBS, 0.07)
	# A ship that is always about to leave.
	p.at(flat(Vector2(9.2, -10.75)), YAW)
	p.put("box", Vector3(0, 0.02, 0), Vector3(5.0, 0.5, 1.0), p.tone("#2f4a5e"), Parts.PLAIN, 0.0, 0.0, 0.14)
	p.put("box", Vector3(2.5, 0.02, 0), Vector3(0.75, 0.56, 0.75), p.tone("#2f4a5e"), Parts.PLAIN, 0.0, PI / 4, 0.1)
	p.put("box", Vector3(0.2, 0.46, 0), Vector3(5.2, 0.07, 0.92), p.tone("accent"), Parts.PLAIN, 0.0, 0.0, 0.03)
	for x in 3: for z in 2:
		for y in p.rng.randi_range(1, 2): p.put("box", Vector3(-0.6 + x * 1.0, 0.54 + y * 0.24 - 0.24, (z - 0.5) * 0.4), Vector3(0.94, 0.23, 0.36), p.pick(["accent", "accent2", "yellow", "#4f7f8c", "plastic"]), Parts.RIBS, 0.07, 0.0, 0.01)
	p.put("box", Vector3(-1.95, 0.5, 0), Vector3(0.75, 1.0, 0.85), p.tone("plastic"), Parts.GRID, 0.26)
	p.put("box", Vector3(-1.95, 1.48, 0), Vector3(0.9, 0.07, 1.0), p.tone("plastic"))
	p.put("cyl", Vector3(-2.05, 1.5, 0), Vector3(0.24, 0.42, 0.24), p.tone("accent"))
	# A lighthouse on a rock.
	p.at(flat(Vector2(17.4, -11.4)))
	for n in 5: p.put("ball", Vector3(cos(n * 1.3) * 0.5, -0.2, sin(n * 1.3) * 0.45), Vector3(0.9, 0.55, 0.8), p.tone("concrete2"))
	for i in 4: p.put("cyl", Vector3(0, 0.2 + i * 0.42, 0), Vector3(0.56 - i * 0.05, 0.43, 0.56 - i * 0.05), p.tone("plastic") if i % 2 == 0 else p.tone("accent"))
	p.put("cyl", Vector3(0, 1.88, 0), Vector3(0.6, 0.05, 0.6), p.tone("dark"))
	p.put("cyl", Vector3(0, 1.93, 0), Vector3(0.32, 0.26, 0.32), Color("#ffe6a0"), Parts.GLOW, 2.6)
	p.put("cone", Vector3(0, 2.18, 0), Vector3(0.46, 0.26, 0.46), p.tone("accent"))

## A part of the model that turns. spin: radians per second around each axis.
func _moving(at: Vector3, turn: Vector3, spin: Vector3, fill: Callable) -> Node3D:
	var arm := Node3D.new()
	arm.position = at
	arm.rotation = turn
	add_child(arm)
	var node := Node3D.new()
	arm.add_child(node)
	var keep := _parts
	_parts = Parts.new(style, season, 3)
	fill.call()
	var mat := _parts.material()
	glowing.append(mat)
	_parts.build(node, mat)
	_parts = keep
	if spin != Vector3.ZERO: _spin.append([node, spin])
	return arm

func _wheel() -> void:
	var p := _parts
	var white := p.tone("plastic")
	for side in [-0.16, 0.16]:
		for i in 20:
			var a := TAU * i / 20.0
			p.place("box", Transform3D(Basis(Vector3(0, 0, 1), a).scaled_local(Vector3(0.05, 0.54, 0.05)), Vector3(cos(a), sin(a), 0) * 1.6 + Vector3(0, 0, side)), white)
	for i in 10:
		var a := TAU * i / 10.0
		p.place("box", Transform3D(Basis(Vector3(0, 0, 1), a).scaled_local(Vector3(1.6, 0.03, 0.03)), Vector3(cos(a), sin(a), 0) * 0.8), white)
		p.place("ball", Transform3D(Basis.from_scale(Vector3(0.34, 0.34, 0.34)), Vector3(cos(a), sin(a), 0) * 1.62), p.tone(["accent", "accent2", "yellow", "#c79be0", "#f3b6c8"][i % 5]), Parts.PLAIN)
		p.place("ball", Transform3D(Basis.from_scale(Vector3(0.09, 0.09, 0.09)), Vector3(cos(a + 0.31), sin(a + 0.31), 0.13) * 1.62), Color("#ffe6a0"), Parts.GLOW, 2.0)
	p.place("cyl", Transform3D(Basis(Vector3(1, 0, 0), PI / 2).scaled_local(Vector3(0.24, 0.5, 0.24)), Vector3.ZERO), p.tone("accent"))

func _blades() -> void:
	for i in 3:
		var turn := Basis(Vector3(0, 0, 1), TAU * i / 3.0)
		_parts.place("box", Transform3D(turn.scaled_local(Vector3(0.13, 1.5, 0.035)), turn * Vector3(0.02, 0.76, 0)), _parts.tone("plastic", 0.2), Parts.PLAIN, 0.0, 0.015)
	_parts.place("ball", Transform3D(Basis.from_scale(Vector3(0.17, 0.17, 0.2)), Vector3.ZERO), _parts.tone("accent"))


# --- The six places -------------------------------------------------------------------------------

func _place(id: String) -> void:
	var node := Node3D.new()
	node.name = id
	node.position = _spots[id]
	add_child(node)
	_homes[id] = node
	var keep := _parts
	_parts = Parts.new(style, season, 90 + places.find(id))
	call("_build_" + id)
	var mat := _parts.material()
	materials[id] = mat
	glowing.append(mat)
	_parts.build(node, mat)
	if not _parts.shine.is_empty(): glowing.append(_parts.build_shine(node))
	_parts = keep
	var yard := _yard(id)
	bounds[id] = AABB(Vector3(yard.position.x, 0, yard.position.y), Vector3(yard.size.x, tops[id], yard.size.y))

## Picks a place up from the table, 0 to 1. A spring may go a little over that.
func lift(id: String, amount: float) -> void:
	var size := 1.0 + 0.05 * amount
	_homes[id].position = _spots[id] + Vector3(0, LIFT * amount, 0)
	_homes[id].scale = Vector3.ONE * size
	materials[id].set_shader_parameter("unit", size)      # Windows and bricks keep their number.

func _lawn(w: float, d: float, color := Color.TRANSPARENT) -> void:
	_parts.put("box", Vector3.ZERO, Vector3(w, 0.09, d), color if color.a > 0.0 else _parts.grass().lightened(0.08), Parts.GRASS, 0.0, 0.0, 0.02)

func _build_bedroom() -> void:
	_lawn(2.1, 2.1)
	var wall := _parts.tone("#f6e3b4")
	var roof := _parts.tone("accent")
	_parts.put("box", Vector3(-0.1, 0.06, -0.1), Vector3(1.3, 1.02, 1.05), wall, Parts.HOME, 0.36)
	_parts._gable(Vector3(-0.1, 1.08, -0.1), Vector3(1.3, 0.62, 1.05), wall, roof, true)
	_parts.put("box", Vector3(0.2, 1.3, -0.4), Vector3(0.16, 0.62, 0.16), _parts.tone("brick"), Parts.PLAIN, 0.0, 0.0, 0.01)
	# The window of the room: a dormer that is always lit.
	_parts.put("box", Vector3(-0.25, 1.1, 0.3), Vector3(0.46, 0.4, 0.36), wall)
	_parts._gable(Vector3(-0.25, 1.5, 0.27), Vector3(0.46, 0.2, 0.44), wall, roof, false)
	_parts.put("box", Vector3(-0.25, 1.2, 0.49), Vector3(0.28, 0.24, 0.02), Color("#fff0c4"), Parts.GLOW, 1.5, 0.0, 0.0)
	_parts.put("box", Vector3(-0.25, 1.2, 0.5), Vector3(0.025, 0.24, 0.02), Color("#fdf8ec"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.put("box", Vector3(0.24, 0.06, 0.44), Vector3(0.24, 0.42, 0.04), _parts.tone("accent2"))
	_parts.put("box", Vector3(0.24, 0.06, 0.6), Vector3(0.4, 0.06, 0.3), _parts.tone("concrete"))
	_parts.put("box", Vector3(0.24, 0.53, 0.54), Vector3(0.46, 0.04, 0.3), roof.lightened(0.1))
	_parts.put("box", Vector3(0.24, 0.05, 0.85), Vector3(0.24, 0.05, 0.4), _parts.tone("#ead9b0"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.tree(Vector3(0.78, 0.08, -0.45), 1.25)
	for x in 4: _parts.bush(Vector3(-0.8 + x * 0.26, 0.08, 0.72), 0.8)
	_parts.put("cyl", Vector3(-0.55, 1.55, -0.1), Vector3(0.02, 0.4, 0.02), _parts.tone("metal"))
	_parts.put("box", Vector3(-0.55, 1.88, -0.1), Vector3(0.3, 0.015, 0.015), _parts.tone("metal"), Parts.PLAIN, 0.0, 0.0, 0.0)
	tops["bedroom"] = 2.0

func _build_garage() -> void:
	_lawn(2.4, 2.4)
	var wall := _parts.tone("#dfe6df")
	var roof := _parts.tone("#6f7f8a")
	_parts.put("box", Vector3(-0.45, 0.06, -0.35), Vector3(1.1, 1.0, 1.1), wall, Parts.HOME, 0.34)
	_parts._gable(Vector3(-0.45, 1.06, -0.35), Vector3(1.1, 0.5, 1.1), wall, roof, false)
	_parts.put("box", Vector3(0.52, 0.06, -0.05), Vector3(1.0, 0.72, 1.2), wall.darkened(0.06))
	_parts._gable(Vector3(0.52, 0.78, -0.05), Vector3(1.0, 0.36, 1.2), wall, roof, false)
	# The big door, half open, with light inside.
	_parts.put("box", Vector3(0.52, 0.06, 0.56), Vector3(0.78, 0.5, 0.02), Color("#ffd58a"), Parts.GLOW, 1.0, 0.0, 0.0)
	_parts.put("box", Vector3(0.52, 0.27, 0.57), Vector3(0.8, 0.32, 0.03), Color("#fbf7ee"), Parts.RIBS, 0.1, 0.0, 0.0)
	_parts.put("box", Vector3(0.52, 0.05, 0.92), Vector3(0.86, 0.05, 0.6), _parts.tone("concrete", 0.2), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.put("box", Vector3(-0.5, 0.06, 0.22), Vector3(0.22, 0.4, 0.03), _parts.tone("accent"))
	_parts.put("box", Vector3(-0.5, 0.05, 0.6), Vector3(0.22, 0.05, 0.9), _parts.tone("#ead9b0"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.tree(Vector3(-0.95, 0.08, 0.7), 1.0)
	_parts.tree(Vector3(0.9, 0.08, -0.95), 1.2)
	for x in 3: _parts.bush(Vector3(-0.2 + x * 0.16, 0.08, 0.95), 0.6)
	tops["garage"] = 1.65

func _build_basement() -> void:
	_lawn(2.5, 2.5, _parts.tone("concrete", 0.24))
	var brick := _parts.tone("brick")
	var w := 1.7
	_parts.put("box", Vector3(0, 0.06, -0.35), Vector3(w, 0.3, 1.5), _parts.tone("concrete2", 0.1))
	_parts.put("box", Vector3(0, 0.36, -0.35), Vector3(w, 2.0, 1.5), brick, Parts.HOME, 0.42)
	_parts.put("box", Vector3(0, 2.32, -0.35), Vector3(w + 0.12, 0.1, 1.62), _parts.tone("trim"))
	_parts.put("box", Vector3(0, 2.42, -0.35), Vector3(w - 0.1, 0.04, 1.4), _parts.tone("concrete2"))
	_parts.put("box", Vector3(-0.5, 2.42, -0.7), Vector3(0.22, 0.42, 0.22), brick.darkened(0.2))
	_parts.put("box", Vector3(0.45, 2.42, -0.5), Vector3(0.4, 0.25, 0.4), _parts.tone("metal"), Parts.RIBS, 0.06)
	# Low windows with the glow of machines behind them, and the way down.
	for x in [-0.6, -0.15]: _parts.put("box", Vector3(x, 0.13, 0.405), Vector3(0.32, 0.15, 0.02), Color("#7fe6ff"), Parts.GLOW, 1.8, 0.0, 0.0)
	_parts.put("box", Vector3(0.5, 0.06, 0.62), Vector3(0.56, 0.035, 0.6), _parts.tone("darker"), Parts.PLAIN, 0.0, 0.0, 0.0)
	for i in 4: _parts.put("box", Vector3(0.5, 0.06, 0.88 - i * 0.13), Vector3(0.5, 0.1 - i * 0.018, 0.1), _parts.tone("concrete", 0.1 - i * 0.08), Parts.PLAIN, 0.0, 0.0, 0.0)
	for x in [0.2, 0.8]:
		_parts.put("box", Vector3(x, 0.38, 0.65), Vector3(0.025, 0.025, 0.66), _parts.tone("dark"), Parts.PLAIN, 0.0, 0.0, 0.0)
		for z in 4: _parts.put("box", Vector3(x, 0.06, 0.34 + z * 0.2), Vector3(0.02, 0.34, 0.02), _parts.tone("dark"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.put("box", Vector3(-0.4, 0.06, 0.46), Vector3(0.3, 0.3, 0.2), _parts.tone("concrete"))
	_parts.lamp_post(Vector3(1.05, 0.08, 0.95), PI)
	_parts.tree(Vector3(-0.95, 0.08, 0.9), 0.9)
	tops["basement"] = 2.75

func _build_office() -> void:
	_lawn(2.7, 2.7, _parts.tone("concrete", 0.34))
	var body := _parts.tone("#dbe7ec")
	_parts.put("box", Vector3(0, 0.08, 0), Vector3(2.2, 0.5, 2.1), body.darkened(0.08), Parts.SHOP, 0.4)
	_parts.put("box", Vector3(-0.1, 0.56, -0.1), Vector3(1.55, 5.6, 1.5), body, Parts.GLASS, 0.36, 0.0, 0.08)
	_parts.put("box", Vector3(0.72, 0.56, 0.55), Vector3(0.62, 3.6, 0.7), _parts.tone("accent2", 0.15), Parts.GLASS, 0.36, 0.0, 0.06)
	_parts.put("box", Vector3(-0.1, 6.12, -0.1), Vector3(1.65, 0.12, 1.6), _parts.tone("trim"))
	_parts.put("box", Vector3(0.72, 4.14, 0.55), Vector3(0.7, 0.08, 0.78), _parts.tone("trim"))
	for n in 3: _parts.tree(Vector3(0.55 + n * 0.17, 4.2, 0.4 + (n % 2) * 0.3), 0.5)
	# The kettle. Nobody remembers why.
	var tin := _parts.tone("accent")
	var top := Vector3(-0.1, 6.24, -0.1)
	_parts.put("cyl", top, Vector3(0.78, 0.06, 0.78), _parts.tone("metal"))
	_parts.put("ball", top + Vector3(0, -0.02, 0), Vector3(0.86, 0.86, 0.86), tin)
	_parts.put("cyl", top + Vector3(0, 0.78, 0), Vector3(0.34, 0.05, 0.34), tin.lightened(0.15))
	_parts.put("ball", top + Vector3(0, 0.8, 0), Vector3(0.12, 0.12, 0.12), _parts.tone("dark"))
	_parts.place("cyl", Transform3D(Basis(Vector3(0, 0, 1), -0.85).scaled_local(Vector3(0.12, 0.5, 0.12)), top + Vector3(0.5, 0.48, 0)), tin.lightened(0.05))
	for i in 7:
		var a := PI * i / 6.0
		_parts.place("ball", Transform3D(Basis.from_scale(Vector3(0.09, 0.09, 0.09)), top + Vector3(cos(a) * 0.36, 0.72 + sin(a) * 0.42, 0)), _parts.tone("dark"))
	_parts.put("box", Vector3(0.1, 0.08, 1.06), Vector3(0.5, 0.36, 0.04), Color("#ffe9b8"), Parts.GLOW, 0.9, 0.0, 0.0)
	_parts.put("box", Vector3(0.1, 0.48, 1.18), Vector3(0.8, 0.05, 0.36), tin)
	for x in [-1.1, 1.15]: _parts.tree(Vector3(x, 0.08, 1.15), 0.7)
	tops["office"] = 7.6

func _build_warehouse() -> void:
	_lawn(4.5, 3.6, _parts.tone("concrete", 0.12))
	var wall := _parts.tone("#c96f4e").lerp(_parts.tone("brick"), 0.4)
	_parts.hall(Vector3(-0.45, 0.06, -0.55), 0.0, 3.2, 2.1, 1.05, wall, true)
	_parts.put("box", Vector3(1.55, 0.06, -0.75), Vector3(0.9, 1.7, 1.2), wall.lightened(0.1), Parts.GRID, 0.4)
	_parts.put("box", Vector3(1.55, 1.74, -0.75), Vector3(1.0, 0.08, 1.3), _parts.tone("trim"))
	_parts.put("box", Vector3(-0.45, 0.78, 0.53), Vector3(2.2, 0.26, 0.05), _parts.tone("yellow"))
	for x in 5: _parts.put("box", Vector3(-1.25 + x * 0.4, 0.83, 0.56), Vector3(0.22, 0.15, 0.03), _parts.tone("dark"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.put("cyl", Vector3(1.75, 1.8, -1.0), Vector3(0.24, 0.9, 0.24), wall.darkened(0.15), Parts.PLAIN)
	_parts.put("cyl", Vector3(1.75, 2.55, -1.0), Vector3(0.26, 0.12, 0.26), _parts.tone("trim"))
	_parts.containers(Vector3(-1.6, 0.06, 0.95), 2, 2)
	_parts.containers(Vector3(-0.5, 0.06, 1.2), 1, 2)
	# A truck that waits for a ramp.
	_parts.put("box", Vector3(0.75, 0.14, 1.05), Vector3(0.36, 0.44, 0.9), _parts.tone("plastic"))
	_parts.put("box", Vector3(0.75, 0.14, 1.62), Vector3(0.34, 0.32, 0.22), _parts.tone("accent2"))
	for x in [-1.0, 1.0]:
		for z in [0.8, 1.6]: _parts.put("box", Vector3(0.75 + x * 0.16, 0.08, z), Vector3(0.05, 0.13, 0.13), _parts.tone("darker"))
	for x in 2: _parts.lamp_post(Vector3(1.7, 0.08, 0.5 + x * 0.9), PI)
	tops["warehouse"] = 2.0

func _build_datacenter() -> void:
	_lawn(6.1, 4.7, _parts.tone("concrete", 0.3))
	var white := _parts.tone("#f1f4f4")
	for z in [-1.25, 0.65]:
		_parts.put("box", Vector3(-0.5, 0.08, z), Vector3(4.2, 1.05, 1.55), white, Parts.STRIPS, 0.36, 0.0, 0.05)
		_parts.put("box", Vector3(-0.5, 1.12, z), Vector3(4.3, 0.09, 1.65), _parts.tone("metal", 0.2))
		for x in 6:
			var at := Vector3(-2.2 + x * 0.68, 1.2, z - 0.32)
			_parts.put("box", at, Vector3(0.5, 0.2, 0.5), _parts.tone("metal", 0.3), Parts.RIBS, 0.05)
			_parts.put("cyl", at + Vector3(0, 0.19, 0), Vector3(0.36, 0.04, 0.36), _parts.tone("dark"))
		_parts.put("box", Vector3(-0.5, 1.2, z + 0.4), Vector3(3.8, 0.04, 0.5), _parts.tone("dark"), Parts.SOLAR, 0.24, 0.0, 0.0)
	_parts.put("box", Vector3(-0.5, 0.3, -0.3), Vector3(0.8, 0.5, 0.6), _parts.tone("#a9c9d6"), Parts.GLASS, 0.26)
	# The front building, with a door for people.
	_parts.put("box", Vector3(2.25, 0.08, 0.1), Vector3(1.2, 1.7, 2.3), white, Parts.GLASS, 0.42, 0.0, 0.08)
	_parts.put("box", Vector3(2.25, 1.76, 0.1), Vector3(1.32, 0.1, 2.42), _parts.tone("accent"))
	_parts.put("cyl", Vector3(2.3, 1.86, -0.6), Vector3(0.05, 0.36, 0.05), _parts.tone("metal"))
	_parts.place("cone", Transform3D(Basis(Vector3(1, 0, 1).normalized(), 2.3).scaled_local(Vector3(0.6, 0.18, 0.6)), Vector3(2.3, 2.3, -0.6)), _parts.tone("plastic"))
	_parts.put("cyl", Vector3(2.2, 1.86, 0.7), Vector3(0.03, 0.9, 0.03), _parts.tone("metal"))
	_parts.put("ball", Vector3(2.2, 2.74, 0.7), Vector3(0.09, 0.09, 0.09), Color("#ff5a48"), Parts.GLOW, 3.0)
	# Power comes in here.
	for x in 3:
		_parts.put("box", Vector3(-2.3 + x * 0.6, 0.08, 1.9), Vector3(0.36, 0.42, 0.36), _parts.tone("metal"), Parts.RIBS, 0.06)
		_parts.put("cyl", Vector3(-2.3 + x * 0.6, 0.5, 1.9), Vector3(0.07, 0.16, 0.07), _parts.tone("trim"))
	for n in 4: _parts.tree(Vector3(0.1 + n * 0.62, 0.08, 1.95), 0.75)
	for n in 2: _parts.lamp_post(Vector3(1.4, 0.08, 1.6 - n * 1.2), PI)
	tops["datacenter"] = 2.6


# --- Everything that moves ------------------------------------------------------------------------

const CAR_COLORS := ["#e9e6df", "#d95f4a", "#4f7f8c", "#f0b93f", "#7a8f5a", "#c9c2b5", "#3f4a58", "#e08a5a", "#8fb8c8"]

func _traffic(mat: Material) -> void:
	# Every car is five small boxes: body, cabin, wheels, lights in front and behind.
	var boxes := MultiMesh.new()
	boxes.transform_format = MultiMesh.TRANSFORM_3D
	boxes.use_colors = true
	boxes.use_custom_data = true
	boxes.mesh = Parts._shape("box")
	boxes.instance_count = CARS * 5
	var beams := MultiMesh.new()
	beams.transform_format = MultiMesh.TRANSFORM_3D
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.62, 0.95)
	beams.mesh = plane
	beams.instance_count = CARS
	_car_mesh = [boxes, beams]
	var light := ShaderMaterial.new()
	light.shader = preload("res://shaders/shine.gdshader")
	light.set_shader_parameter("color", Color("#ffe9b0"))
	light.set_shader_parameter("gloom", 0.5 if style.has("window") else 0.0)
	glowing.append(light)
	for i in 2:
		var node := MultiMeshInstance3D.new()
		node.multimesh = _car_mesh[i]
		node.material_override = [mat, light][i]
		node.custom_aabb = AABB(Vector3(-60, 0, -60), Vector3(120, 4, 120))
		if i == 1: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	var r := RandomNumberGenerator.new()
	r.seed = 12
	var starts := Array(roads.get_point_ids()).filter(func(id): return not roads.get_point_connections(id).is_empty() and absf(seen(_flat3(roads.get_point_position(id))).x) < 30.0)
	for i in CARS:
		var kind := i % 9
		var paint := Color("#f5b82e") if kind in [2, 6] else Color(CAR_COLORS[r.randi() % CAR_COLORS.size()])
		var size := Vector3(0.21, 0.13, 0.42)
		var cabin := Vector3(0.18, 0.11, 0.2)
		if kind == 4: size = Vector3(0.23, 0.26, 0.5); cabin = Vector3(0.2, 0.1, 0.12)       # van
		if kind == 8: size = Vector3(0.25, 0.3, 0.9); cabin = Vector3(0.26, 0.12, 0.8)       # bus
		var a: int = starts[r.randi() % starts.size()]
		var next := roads.get_point_connections(a)
		var b: int = next[r.randi() % next.size()]
		var from := _flat3(roads.get_point_position(a)).lerp(_flat3(roads.get_point_position(b)), r.randf())
		_cars.append({"a": a, "b": b, "at": from, "turn": 0.0, "speed": r.randf_range(0.75, 1.15), "size": size, "cabin": cabin, "high": 0.0})
		var car: Dictionary = _cars[-1]
		car.at = from + _lane(car)
		car.turn = atan2(_way(car).x, _way(car).z)
		for n in 5:
			boxes.set_instance_color(i * 5 + n, [paint, Color("#34454e") if kind != 8 else Color("#5b7f8c"), Color("#2b2c30"), Color("#fff2c8"), Color("#ff5a48")][n])
			boxes.set_instance_custom_data(i * 5 + n, Color(Parts.GLOW if n > 2 else Parts.PLAIN, 0.0, 2.2, [0.04, 0.03, 0.0, 0.0, 0.0][n]))
	_drive(0.0)

func _flat3(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.05, p.y)

func _way(car: Dictionary) -> Vector3:
	return (_flat3(roads.get_point_position(car.b)) - _flat3(roads.get_point_position(car.a))).normalized()

func _lane(car: Dictionary) -> Vector3:
	var w := _way(car)
	return Vector3(-w.z, 0, w.x) * STREET * 0.48

## Cars follow the street on the right side, and take any street at the next crossing.
func _drive(delta: float) -> void:
	for i in _cars.size():
		var car: Dictionary = _cars[i]
		var goal := _flat3(roads.get_point_position(car.b)) + _lane(car)
		var left: float = (goal - car.at).dot(_way(car))
		if left < 0.42:
			var next := Array(roads.get_point_connections(car.b))
			if next.size() > 1: next.erase(car.a)
			var on: int = next[randi() % next.size()]
			car.a = car.b
			car.b = on
			goal = _flat3(roads.get_point_position(car.b)) + _lane(car)
			left = (goal - car.at).dot(_way(car))
		var ahead := goal - _way(car) * maxf(0.0, left - 0.55)
		var to: Vector3 = ahead - car.at
		car.turn = lerp_angle(car.turn, atan2(to.x, to.z), 1.0 - exp(-delta * 7.0))
		car.at += Vector3(sin(car.turn), 0, cos(car.turn)) * delta * car.speed
		# Bridges are a little higher than the street.
		var over := 0.2 if wet(seen(car.at), 0.25) else 0.0
		car.high = lerpf(car.high, over, 1.0 - exp(-delta * 6.0)) if delta > 0.0 else over
		var b := Basis(Vector3.UP, car.turn)
		var o: Vector3 = car.at + Vector3(0, car.high, 0)
		var s: Vector3 = car.size
		var c: Vector3 = car.cabin
		var m := _car_mesh[0]
		m.set_instance_transform(i * 5, Transform3D(b.scaled_local(s), o + Vector3(0, 0.03 + s.y * 0.5, 0)))
		m.set_instance_transform(i * 5 + 1, Transform3D(b.scaled_local(c), o + b * Vector3(0, 0.03 + s.y + (c.y * 0.42 if s.y < 0.2 else -c.y * 0.6), -0.02 if s.y < 0.2 else s.z * 0.5 - c.z * 0.5 + 0.005 if s.z < 0.8 else 0.0)))
		m.set_instance_transform(i * 5 + 2, Transform3D(b.scaled_local(Vector3(s.x + 0.02, 0.08, s.z * 0.72)), o + Vector3(0, 0.05, 0)))
		m.set_instance_transform(i * 5 + 3, Transform3D(b.scaled_local(Vector3(s.x * 0.8, 0.035, 0.02)), o + b * Vector3(0, 0.1, s.z * 0.5)))
		m.set_instance_transform(i * 5 + 4, Transform3D(b.scaled_local(Vector3(s.x * 0.8, 0.03, 0.02)), o + b * Vector3(0, 0.1, -s.z * 0.5)))
		_car_mesh[1].set_instance_transform(i, Transform3D(b, o + b * Vector3(0, 0.02, s.z * 0.5 + 0.42)))

func _sky(mat: Material) -> void:
	# Boats: a sail, a tug and somebody's giant rubber duck.
	for i in 3:
		_boats.append([_moving(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, [_sail, _sail, _duck][i]), [Vector2(5.4, -12.9), Vector2(20.5, -9.9), Vector2(3.2, -10.8)][i], [Vector2(3.4, 0.55), Vector2(2.6, 0.5), Vector2(0.4, 0.25)][i], [0.07, -0.05, 0.12][i]])
	_boats.append([_moving(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, _balloon), Vector2(-9.6, 9.4), Vector2(3.0, 1.1), 0.045])
	for i in 7:
		var c := Node3D.new()
		add_child(c)
		var p := Parts.new(style, season, 40 + i)
		for n in 6: p.put("ball", Vector3((n - 2.5) * 0.85, p.rng.randf_range(-0.2, 0.3) - 0.5 * absf(n - 2.5) * 0.2, p.rng.randf_range(-0.5, 0.5)), Vector3.ONE * p.rng.randf_range(1.2, 2.1) * (1.0 - absf(n - 2.5) * 0.14) * Vector3(1.15, 0.8, 1.0), Color("#ffffff"), Parts.GRASS)
		p.build(c, mat)
		# Those over the middle are only seen as shadows, so they never hide a house.
		if i < 3:
			for part in c.get_children(): part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_clouds.append([c, [-20.0, 0.0, 17.0, -24.0, 6.0, 26.0, -4.0][i], [3.0, -3.0, 7.0, 13.8, 15.4, 12.6, -17.8][i], [0.5, 0.42, 0.46, 0.3, 0.36, 0.28, 0.4][i]])
	_float(0.0)

func _sail() -> void:
	_parts.put("box", Vector3(0, 0.08, 0), Vector3(0.34, 0.16, 0.86), _parts.tone("plastic"), Parts.PLAIN, 0.0, 0.0, 0.07)
	_parts.put("cyl", Vector3(0, 0.2, 0.06), Vector3(0.03, 1.1, 0.03), _parts.tone("wood"))
	_parts.place("shed", Transform3D(Basis(Vector3.UP, PI / 2).scaled_local(Vector3(0.5, 0.92, 0.02)), Vector3(0, 0.74, -0.2)), _parts.tone("trim", 0.2))
	_parts.place("shed", Transform3D(Basis(Vector3.UP, -PI / 2).scaled_local(Vector3(0.28, 0.7, 0.02)), Vector3(0, 0.62, 0.24)), _parts.tone("accent"))

func _duck() -> void:
	_parts.put("ball", Vector3(0, 0.02, 0), Vector3(0.6, 0.46, 0.76), Color("#ffd23f"))
	_parts.put("ball", Vector3(0, 0.36, 0.22), Vector3(0.38, 0.38, 0.38), Color("#ffd23f"))
	_parts.put("box", Vector3(0, 0.46, 0.44), Vector3(0.18, 0.06, 0.16), Color("#f08a3c"))
	for x in [-0.1, 0.1]: _parts.put("ball", Vector3(x, 0.58, 0.37), Vector3(0.05, 0.05, 0.05), Color("#2b2c30"))
	_parts.put("cone", Vector3(0, 0.2, -0.34), Vector3(0.24, 0.3, 0.2), Color("#ffd23f"))

func _balloon() -> void:
	var stripes := ["accent", "trim", "accent2", "trim"]
	for i in 8:
		var a := TAU * i / 8.0
		_parts.place("ball", Transform3D(Basis(Vector3.UP, a).scaled_local(Vector3(0.95, 1.75, 1.3)), Vector3(cos(-a) * 0.32, 5.6, sin(-a) * 0.32)), _parts.tone(stripes[i % 4]))
	_parts.put("cyl", Vector3(0, 4.55, 0), Vector3(0.44, 0.2, 0.44), _parts.tone("accent"))
	for x in [-0.14, 0.14]:
		for z in [-0.14, 0.14]: _parts.put("box", Vector3(x, 4.2, z), Vector3(0.015, 0.4, 0.015), _parts.tone("dark"), Parts.PLAIN, 0.0, 0.0, 0.0)
	_parts.put("box", Vector3(0, 3.95, 0), Vector3(0.36, 0.28, 0.36), _parts.tone("wood"), Parts.RIBS, 0.06)
	_parts.put("ball", Vector3(0, 4.34, 0), Vector3(0.1, 0.14, 0.1), Color("#ffc46a"), Parts.GLOW, 2.4)

func _float(delta: float) -> void:
	for b in _boats:
		var a: float = _clock * b[3] + b[1].x
		var at: Vector2 = b[1] + Vector2(cos(a), sin(a)) * b[2]
		var next: Vector2 = b[1] + Vector2(cos(a + 0.05 * signf(b[3])), sin(a + 0.05 * signf(b[3]))) * b[2]
		var way := flat(next) - flat(at)
		b[0].position = flat(at) + Vector3(0, 0.09 + 0.02 * sin(_clock * 1.7 + b[1].x), 0)
		b[0].rotation = Vector3(0.03 * sin(_clock * 1.3), atan2(way.x, way.z), 0.04 * sin(_clock * 1.1 + 1.0))
	for c in _clouds:
		c[1] = wrapf(c[1] + delta * c[3], -34.0, 34.0)
		c[0].position = flat(Vector2(c[1], c[2])) + Vector3(0, 8.0, 0)
		# They grow in and shrink away at the edges instead of popping up.
		c[0].scale = Vector3.ONE * smoothstep(34.0, 29.0, absf(c[1])) * 1.0001 + Vector3.ONE * 0.001
	for s in _spin: s[0].rotation += s[1] * delta

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_clock += delta
	_drive(delta)
	_float(delta)


## A frame of light on the ground around a place.
func frame(id: String, color: Color) -> Node3D:
	var node := Node3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	var b: AABB = bounds[id].grow(0.16)
	for side in [[Vector3(0, 0, 0.5), true], [Vector3(0, 0, -0.5), true], [Vector3(0.5, 0, 0), false], [Vector3(-0.5, 0, 0), false]]:
		for part in [[0.2, 0.13, Color.WHITE], [0.1, 0.16, color]]:
			var mi := MeshInstance3D.new()
			mi.mesh = Parts.Kit.rounded_box(Vector3(b.size.x + part[0], 0.05, part[0]) if side[1] else Vector3(part[0], 0.05, b.size.z + part[0]), 0.02)
			mi.position = side[0] * Vector3(b.size.x, 0, b.size.z) + Vector3(0, part[1], 0)
			mi.material_override = m if part[2] == color else null
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
	node.position = _spots[id]
	add_child(node)
	return node


# --- The way between two places -------------------------------------------------------------------

## Points on the ground from one place to another, along the streets.
func route(from: String, to: String) -> PackedVector3Array:
	var a := _entry(from)
	var b := _entry(to)
	var best := PackedVector3Array()
	var shortest := INF
	for i in a[1]:
		for j in b[1]:
			var way := PackedVector3Array([_spots[from], a[0]])
			for p in roads.get_point_path(i, j): way.append(_flat3(p))
			if roads.get_id_path(i, j).is_empty(): continue
			way.append(b[0])
			way.append(_spots[to])
			var long := 0.0
			for n in range(1, way.size()): long += way[n].distance_to(way[n - 1])
			if long < shortest:
				shortest = long
				best = way
	return best

## [closest point on a street, the two crossings of that street]
func _entry(id: String) -> Array:
	var at := Vector2(_spots[id].x, _spots[id].z)
	var out := [_spots[id], []]
	var near := INF
	for i in roads.get_point_ids():
		for j in roads.get_point_connections(i):
			if j < i: continue
			var p := Geometry2D.get_closest_point_to_segment(at, roads.get_point_position(i), roads.get_point_position(j))
			if p.distance_to(at) < near:
				near = p.distance_to(at)
				out = [_flat3(p), [i, j]]
	return out

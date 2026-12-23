extends Node3D
## Life outside the room: every room stands in its own surroundings, with traffic, people, weather and
## evening lights. What stands where is in outside_places.gd, the shapes are in outside_models.gd.
##
## Things that would stand between the camera and the room sink into the ground, see _look(). Everything is
## part of a few large meshes, and the shader moves the points of a hidden thing. The list of what is shown
## goes to the shader in one piece.

const Content := preload("res://src/core/content.gd")
const Paint := preload("res://src/world/outside_paint.gd")
const Models := preload("res://src/world/outside_models.gd")
const Places := preload("res://src/world/outside_places.gd")
const Traffic := preload("res://src/world/traffic.gd")
const Passerby := preload("res://src/world/passerby.gd")
const SCENERY := preload("res://shaders/outside.gdshader")
const GLOW := preload("res://shaders/outside_glow.gdshader")
const PUFF := preload("res://shaders/outside_puff.gdshader")
const LAYER := 2             ## lamps in the room do not shine on this layer, see inside_only() in kit.gd

var world: Node
var kit: RefCounted
var style: Dictionary
var season := ""
var quality := "high"
var room_id := ""
var size := Vector2.ZERO
var paint: Paint
var traffic: Traffic
var roof: Node3D             ## put things on roof_spots() in here, then they hide together with the roof
var yard: Node3D             ## the same for yard_spot()
var field: Node3D            ## for panels on open ground, always visible
var field_spots: Array[Transform3D] = []
var turning := []            ## [node, speed], for the rotor of your own turbine
var _roof_spots: Array[Transform3D] = []
var _yard_spot := Transform3D.IDENTITY
var _roof_thing := 0
var _yard_thing := 0
var _solid: ShaderMaterial   ## things that stay
var _moving: ShaderMaterial
var _glow: ShaderMaterial
var _puff: ShaderMaterial
var _things: Array = []      ## see outside_paint.gd
var _shown := PackedVector4Array()
var _goal := PackedFloat32Array()
var _blocks := PackedFloat32Array([1, 1, 1, 1, 0, 1, 1, 1, 1])
var _pools: MultiMeshInstance3D
var _spins := []             ## [node, speed, thing, height, axis]
var _seen := Vector3.INF     ## where the camera was
var _settled := false
var _light := Vector3(-1, -1, -1)
var _haze := Color.TRANSPARENT
var _busy: Dictionary

## Builds the surroundings of a room. Add the result below the room, so that it goes when the room goes.
static func build(p_world: Node, p_kit: RefCounted, p_style: Dictionary, p_season: String, room: Dictionary, p_quality := "high") -> Node3D:
	var o: Node3D = load("res://src/world/outside.gd").new()
	o.name = "Outside"
	o._setup(p_world, p_kit, p_style, p_season, room, p_quality)
	return o

func _setup(p_world: Node, p_kit: RefCounted, p_style: Dictionary, p_season: String, room: Dictionary, p_quality: String) -> void:
	world = p_world
	kit = p_kit
	style = p_style
	season = p_season
	quality = p_quality
	room_id = room.id
	size = Vector2(room.size[0], room.size[1])
	_busy = Content.table("outside").busy
	paint = Paint.new()
	paint.middle = size / 2.0
	paint.rng.seed = hash(room_id)
	traffic = Traffic.new()
	traffic.name = "Traffic"
	traffic.data = Content.table("outside")
	traffic.plan = traffic.data.traffic[room_id]
	traffic.middle = size / 2.0
	add_child(traffic)
	roof = Node3D.new()
	roof.name = "Roof"
	add_child(roof)
	yard = Node3D.new()
	yard.name = "Yard"
	add_child(yard)
	field = Node3D.new()
	field.name = "Field"
	add_child(field)
	_solid = _material(SCENERY)
	_moving = _material(SCENERY)
	_glow = _material(GLOW)
	_puff = _material(PUFF)
	var place := Places.new(self, Models.new(paint, style, season))
	place.build(room_id)
	_set_all("room", Vector4(0, 0, size.x, size.y))
	_set_all("reach", place.reach)
	traffic.reach = place.reach.y
	for m in [_solid, _moving]:
		m.set_shader_parameter("depth", place.depth)
		m.set_shader_parameter("ground", paint.level)
		m.set_shader_parameter("snow", _snow())
		m.set_shader_parameter("rain", 1.0 if style.get("rain", false) else 0.0)
		m.set_shader_parameter("clay", style.get("clay", 0.0) if quality == "high" else 0.0)
		m.set_shader_parameter("warm", Color(style.lamp))
		m.set_shader_parameter("pane", Color(style.lamp).lerp(Color("#ffd98f"), 0.5))
		var litter: Array = preload("res://src/world/atmosphere.gd").litter(style, season)
		if not litter.is_empty():
			m.set_shader_parameter("litter", 0.5 if season == "spring" else 1.0)
			m.set_shader_parameter("litter_a", Color(litter[0]))
			m.set_shader_parameter("litter_b", Color(litter[1]))
	if room_id == "basement":
		_solid.set_shader_parameter("pit", 1.0)
		_moving.set_shader_parameter("pit", 2.0)
		_glow.set_shader_parameter("pit", 1.0)
	for made in paint.meshes():
		var mi := MeshInstance3D.new()
		mi.mesh = made[0]
		mi.material_override = _solid
		mi.layers = LAYER
		if not made[1] or quality == "low": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_things = paint.things
	_shown.resize(Paint.MAX_THINGS)
	_goal.resize(Paint.MAX_THINGS)
	for i in _things.size():
		var at: Vector3 = _things[i].at
		_shown[i + 1] = Vector4(at.x, at.y, at.z, 1.0)
		_goal[i + 1] = 1.0
	_add_pools()
	_add_smoke()
	traffic.begin()
	_apply(1.0)

func _material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	return m

func _set_all(key: String, value: Variant) -> void:
	for m in [_solid, _moving, _glow, _puff]: m.set_shader_parameter(key, value)

## A snowy evening covers everything. On other winter days some of it is still there.
func _snow() -> float:
	return 1.0 if style.get("snow", false) else (0.5 if season == "winter" and not style.get("rain", false) else 0.0)


# --- For others -----------------------------------------------------------------------------------

## Places for panels, about 1.0 x 0.6. x runs along the roof, y points away from it, z runs down.
func roof_spots() -> Array[Transform3D]:
	return _roof_spots

## A free place of about 1.5 x 1.5 on the ground, for a wind turbine or batteries.
func yard_spot() -> Transform3D:
	return _yard_spot

## Used by outside_places.gd.
func set_roof(spots: Array[Transform3D], thing: int) -> void:
	_roof_spots = spots
	_roof_thing = thing

func set_yard(x: float, z: float, y := NAN, turn := 0.0) -> void:
	paint.begin(x, z, Vector2(0.85, 0.85), 2.0, turn, y)
	_yard_spot = paint.place
	_yard_thing = paint.thing
	paint.end()

## Something that turns: the mesh in m, at a height above the foot of a thing.
func add_spin(mesh: Mesh, at: Transform3D, thing: int, speed: float, axis := Vector3.BACK) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _moving
	n.layers = LAYER
	n.transform = at
	if quality == "low": n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	_spins.append([n, speed, thing, at, axis])


# --- Light, smoke ---------------------------------------------------------------------------------

func _add_pools() -> void:
	if paint.pools.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	mm.mesh = q
	mm.instance_count = paint.pools.size()
	for i in paint.pools.size():
		var pool: Array = paint.pools[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(pool[1], 1, pool[1])), pool[0]))
		var tone: Color = pool[2]
		mm.set_instance_custom_data(i, Color(tone.r * 0.42, tone.g * 0.36, tone.b * 0.28, 0.0))
	_pools = _add_many(mm, _glow)

func _add_smoke() -> void:
	if paint.smokes.is_empty(): return
	var each := 7 if quality == "high" else 4
	var list := []
	for s in paint.smokes:
		if s[2] <= 0.0: list.append([s[0], Color(paint.rng.randf(), s[1], 0.0, s[3]), 0])
		else:
			for i in each: list.append([s[0], Color((i + 0.3 * paint.rng.randf()) / each, s[1], s[2], s[3]), s[4]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	var q := QuadMesh.new()
	mm.mesh = q
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, list[i][0]))
		mm.set_instance_custom_data(i, list[i][1])
		mm.set_instance_color(i, Color(list[i][2] / 255.0, 0, 0, 0.5 if list[i][1].b > 0.0 else 0.42))
	_add_many(mm, _puff)

func _add_many(mm: MultiMesh, mat: Material) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.layers = LAYER
	node.custom_aabb = AABB(Vector3(-80, -30, -80), Vector3(180, 60, 180))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


# --- Every frame ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if world == null: return
	_look(delta)
	_shine()
	traffic.step(delta)
	for t in turning: t[0].rotate_z(t[1] * delta * (1.4 if style.get("rain", false) else 1.0))
	for s in _spins:
		var n: MeshInstance3D = s[0]
		var up := _shown[s[2]].w if s[2] > 0 else 1.0
		n.visible = up > 0.02
		if not n.visible: continue
		n.rotate_object_local(s[4], s[1] * delta)
		if up < 1.0 or n.scale.x < 0.999:
			var at: Transform3D = s[3]
			n.position = Vector3(at.origin.x, lerpf(_shown[s[2]].y, at.origin.y, up), at.origin.z)
			n.scale = Vector3.ONE * maxf(up, 0.02)

## The value of one of the daily curves in data/outside.json.
func _by_hour(key: String, hour: float) -> float:
	var curve: Array = _busy[key]
	for i in curve.size() - 1:
		if hour <= curve[i + 1][0]: return remap(hour, curve[i][0], curve[i + 1][0], curve[i][1], curve[i + 1][1])
	return curve[-1][1]

func _shine() -> void:
	var day: RefCounted = world.daylight
	var hour := fposmod(world.sim.hours, 24.0)
	var gloomy: bool = style.has("window")
	var lamps := smoothstep(0.2, 0.55, day.night)
	var awake := _by_hour("windows", hour) * smoothstep(0.03, 0.3, day.night)
	if gloomy:
		lamps = maxf(lamps, 0.8)
		awake = maxf(awake, 0.42 if hour > 7.0 and hour < 23.0 else 0.2)
	var weather: float = traffic.data.weather.rain if style.get("rain", false) else (traffic.data.weather.snow if style.get("snow", false) else 1.0)
	traffic.people = _by_hour("people", hour) * weather
	traffic.cars = _by_hour("cars", hour)
	var now := Vector3(day.night, lamps, awake)
	var haze: Color = world._env.environment.background_color
	if now.distance_to(_light) < 0.002 and haze.is_equal_approx(_haze): return
	_light = now
	_haze = haze
	traffic.dark = lamps
	if _pools: _pools.visible = lamps > 0.01
	for m in [_solid, _moving, _puff]:
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("night", day.night)
	for m in [_solid, _moving, _glow]: m.set_shader_parameter("lamps", lamps)
	for m in [_solid, _moving]: m.set_shader_parameter("awake", awake)

## Decides what stands in the way, and moves it there or back within a quarter of a second.
func _look(delta: float) -> void:
	var eye: Vector3 = world.camera.position
	if eye.distance_squared_to(_seen) > 0.0004:
		var first := _seen == Vector3.INF
		_seen = eye
		_settled = false
		var dir := Vector2(eye.x - world.focus.x, eye.z - world.focus.z).normalized()
		if room_id == "basement":
			# The ground is cut away on the sides where the walls are.
			var west := dir.x > -0.05
			var east := dir.x < 0.05
			var north := dir.y > -0.05
			var south := dir.y < 0.05
			var list := [north or west, north, north or east, west, false, east, south or west, south, south or east]
			for i in 9: _blocks[i] = 1.0 if list[i] else 0.0
			for m in [_solid, _moving, _glow]: m.set_shader_parameter("blocks", _blocks)
		for i in _things.size():
			var t: Dictionary = _things[i]
			var open := true
			if t.block >= 0 and _blocks[t.block] < 0.5: open = false
			elif t.high > 0.0: open = not in_the_way(eye, t.at, t.half, t.at.y + t.high)
			_goal[i + 1] = 1.0 if open else 0.0
		if first: delta = 10.0
	if _settled: return
	_apply(minf(1.0, delta * 5.0))

func _apply(by: float) -> void:
	_settled = true
	for i in range(1, _things.size() + 1):
		var v := _shown[i]
		if v.w == _goal[i]: continue
		v.w = move_toward(v.w, _goal[i], by)
		_shown[i] = v
		if v.w != _goal[i]: _settled = false
	# Ends softly. The list itself stays plain, so that the way back works the same.
	var soft := _shown.duplicate()
	for i in range(1, _things.size() + 1): soft[i].w = smoothstep(0.0, 1.0, soft[i].w)
	_solid.set_shader_parameter("things", soft)
	_moving.set_shader_parameter("things", soft)
	_puff.set_shader_parameter("things", soft)
	traffic.things = soft
	_follow(roof, _roof_thing, soft)
	_follow(yard, _yard_thing, soft)

func _follow(n: Node3D, thing: int, soft: PackedVector4Array) -> void:
	if thing <= 0: return
	var t := soft[thing]
	n.visible = t.w > 0.01
	var foot := Vector3(t.x, t.y, t.z)
	var wide := lerpf(0.75, 1.0, t.w)
	var form := Basis.from_scale(Vector3(wide, maxf(t.w, 0.01), wide))
	n.transform = Transform3D(form, foot - form * foot)

## True when something this large and high covers a part of the room, seen from the camera. Its outline is
## thrown onto the floor, away from the camera, and that shadow must not touch the room.
func in_the_way(eye: Vector3, at: Vector3, half: Vector2, top: float) -> bool:
	if top <= 0.02: return false
	var k := eye.y / (eye.y - top) if eye.y > top * 1.04 else 26.0
	var a := Vector2(at.x, at.z)
	var c := Vector2(eye.x, eye.z)
	var b := c + (a - c) * k
	var hb := half * k
	var mid := size / 2.0
	var hr := mid - Vector2(0.1, 0.1)
	if maxf(a.x + half.x, b.x + hb.x) < mid.x - hr.x or minf(a.x - half.x, b.x - hb.x) > mid.x + hr.x: return false
	if maxf(a.y + half.y, b.y + hb.y) < mid.y - hr.y or minf(a.y - half.y, b.y - hb.y) > mid.y + hr.y: return false
	var way := (b - a).normalized()
	var n := Vector2(-way.y, way.x)
	var off := n.dot(a - mid)
	var off_b := n.dot(b - mid)
	var ra := absf(n.x) * half.x + absf(n.y) * half.y
	var rb := absf(n.x) * hb.x + absf(n.y) * hb.y
	var rr := absf(n.x) * hr.x + absf(n.y) * hr.y
	return maxf(off + ra, off_b + rb) > -rr and minf(off - ra, off_b - rb) < rr

## 1 where the ground of the basement is up, 0 where it is cut away.
func block_at(x: float, z: float) -> float:
	return _blocks[(0 if x < 0.0 else (2 if x > size.x else 1)) + 3 * (0 if z < 0.0 else (2 if z > size.y else 1))]

## How much of a thing is shown right now, for tests.
func shown(thing: int) -> float:
	return _shown[thing].w

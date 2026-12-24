extends Node3D
## The road between two places, with everything along it, and the taxi, van or trucks that drive there.
## travel.gd shows it from the side. The road runs along +x, the scenery stands behind it at -z.

const Content := preload("res://src/core/content.gd")
const Looks := preload("res://src/core/looks.gd")
const Parts := preload("res://src/world/city_parts.gd")
const City := preload("res://src/world/city_model.gd")
const Kit := preload("res://src/world/kit.gd")
const PersonModel := preload("res://src/world/person_model.gd")
const Cat := preload("res://src/world/cat.gd")
const Pets := preload("res://src/core/pets.gd")

const BIG := 4.0                          ## how much larger the houses of the city map stand here
const LONG := 74.0                        ## from the old door to the new one
const WHEEL := 0.36

var style: Dictionary
var season := "summer"
var glowing := []
var kit: Kit
var lead: Node3D                          ## the vehicle with you and the cat in it
var others := []                          ## vehicles that follow
var sky_mat: ShaderMaterial
var _sky: MeshInstance3D
var _parts: Parts
var _wheels := []                         ## [node, radius]
var _load := []                           ## things on the roof: [node, height, own rhythm]
var _riders := []                         ## people: [model, seat, waves]
var _cat: Node3D
var _clock := 0.0

func setup(p_style: Dictionary, p_season: String, from: String, to: String, you: Dictionary, pet: Dictionary) -> void:
	style = p_style
	season = p_season
	kit = Kit.new(style)
	kit.season = season
	kit.pet = pet
	var places: Dictionary = Content.table("city").places
	_scenery(places[from].area, places[to].area, from, to)
	_backdrop()
	match places[to].ride:
		"taxi": lead = _taxi(you)
		"van": lead = _van(you, "accent2")
		_:
			lead = _truck(you, "accent", "")
			others.append(_truck({}, "accent2", "sales"))
	drive(0.0, 0.0, 0.0)


# --- Along the road -------------------------------------------------------------------------------

## x in city units along the road. The camera sees about 5 of them at once.
func _scenery(from_area: String, to_area: String, from: String, to: String) -> void:
	var root := Node3D.new()
	root.scale = Vector3.ONE * BIG
	add_child(root)
	_parts = Parts.new(style, season, hash(from + to))
	var p := _parts
	var long := LONG / BIG
	var grass := p.grass()
	p.put("box", Vector3(long * 0.5, -0.1, -8), Vector3(long + 30, 0.1, 19), grass, Parts.GRASS, 0.0, 0.0, 0.0)
	p.put("box", Vector3(long * 0.5, -0.1, 1.8), Vector3(long + 30, 0.1, 1.4), grass, Parts.GRASS, 0.0, 0.0, 0.0)
	var tar := p.tone("dark", 0.32).lerp(p.tone("concrete"), 0.32)
	p.put("box", Vector3(long * 0.5, -0.02, 0.1), Vector3(long + 30, 0.025, 1.3), tar, Parts.ROAD, 0.0, 0.0, 0.0)
	for n in int((long + 24) / 0.62): p.put("box", Vector3(-12 + n * 0.62, 0.0, 0.12), Vector3(0.28, 0.008, 0.035), Color("#f4ecd8"), Parts.ROAD, 0.0, 0.0, 0.0)
	for z in [-0.68, 0.9]: p.put("box", Vector3(long * 0.5, -0.02, z), Vector3(long + 30, 0.06, 0.3), p.tone("concrete", 0.25), Parts.GRASS, 0.0, 0.0, 0.0)
	var split := long * 0.44
	var gap := 1.5
	_area(from_area, -7.0, split - gap, 1.6, from)
	_area(to_area, split + gap, long + 8.0, long, to)
	_between(from_area, to_area, split, gap)
	# Lamps and trees close to the road, on both sides.
	var x := -6.0
	while x < long + 7.0:
		var over := absf(x - split) < gap + 0.2
		if not over: p.lamp_post(Vector3(x, 0.03, -0.62), -PI / 2)
		if p.rng.randf() < 0.75: p.bush(Vector3(x + 0.6, -0.04, 1.3), 1.1)
		if int(x / 1.9) % 4 == 1: p.lamp_post(Vector3(x + 1.0, 0.03, 0.98), PI / 2)
		x += 1.9
	var mat := p.material()
	mat.set_shader_parameter("unit", BIG)
	glowing.append(mat)
	p.build(root, mat)
	glowing.append(p.build_shine(root, 1.3))
	# Hills and towers far away need no shadows.
	_skyline(from_area, to_area, long)
	p.build(root, mat, false)
	_home(from, Vector3(1.6, 0, 0))
	_home(to, Vector3(long, 0, 0))

## A place from the city map, next to the road.
func _home(id: String, at: Vector3) -> void:
	var city := City.new()
	city.style = style
	city.season = season
	city._parts = Parts.new(style, season, 90)
	city.call("_build_" + id)
	var node := Node3D.new()
	node.scale = Vector3.ONE * BIG
	node.position = (at + Vector3(0, -0.04, -1.0 - _deep(id))) * BIG
	add_child(node)
	var mat: ShaderMaterial = city._parts.material()
	mat.set_shader_parameter("unit", BIG)
	glowing.append(mat)
	city._parts.build(node, mat)
	if not city._parts.shine.is_empty(): glowing.append(city._parts.build_shine(node))
	city.free()

static func _deep(id: String) -> float:
	var s: float = Content.table("city").places[id].size
	return s * (0.4 if s > 3.0 else 0.5)

## Fills one side of the road with a kind of neighborhood. free: where the place itself stands.
func _area(kind: String, from: float, to: float, free: float, id: String) -> void:
	var p := _parts
	var half: float = Content.table("city").places[id].size * 0.5 + 0.3
	var x := from
	while x < to:
		var clear := absf(x - free) > half
		match kind:
			"suburb":
				if absf(x - free) > half + 0.35:
					p.house(Vector3(x, 0, -1.75), 0.0)
					p.tree(Vector3(x + 0.72, 0, -1.3), 0.85)
					for n in 5: p.put("box", Vector3(x - 0.4 + n * 0.17, 0, -1.0), Vector3(0.05, 0.16, 0.02), p.tone("plastic"), Parts.PLAIN, 0.0, 0.0, 0.008)
				p.house(Vector3(x + 0.7, 0, -3.7), 0.0)
				p.tree(Vector3(x, 0, -3.0), 1.0)
				x += 1.5
			"oldtown":
				var w := p.rng.randf_range(0.85, 1.1)
				if absf(x + w * 0.5 - free) > half + 0.5: p.townhouse(Vector3(x + w * 0.5, 0, -1.55), 0.0, w, 0.95)
				p.townhouse(Vector3(x + w * 0.5, 0, -3.6), 0.0, w, 0.95, 4)
				x += w
			"downtown":
				if absf(x - free) > half + 0.6: p.tower(Vector3(x, 0, -1.85), 1.15, 1.15, p.rng.randf_range(1.8, 3.4))
				p.tower(Vector3(x + 0.6, 0, -3.9), 1.3, 1.2, p.rng.randf_range(3.2, 5.6))
				if clear: p.tree(Vector3(x + 0.68, 0, -0.95), 0.62)
				x += 1.42
			"harbor":
				if absf(x - free) > half + 0.9:
					if p.rng.randf() < 0.5: p.hall(Vector3(x, 0, -2.1), 0.0, 1.9, 1.6, 0.8, Color.TRANSPARENT, p.rng.randf() < 0.5)
					else:
						for n in 2: p.containers(Vector3(x - 0.5 + n * 1.0, 0, -1.8), 2)
				p.hall(Vector3(x + 0.8, 0, -4.4), 0.0, 1.9, 1.6, 1.1)
				x += 2.1
			_:
				if absf(x - free) > half + 0.5:
					p.put("box", Vector3(x, -0.02, -2.4), Vector3(1.5, 0.07, 2.4), p.tone((City.CROPS[season] as Array)[p.rng.randi() % 5]), Parts.ROWS, 0.26, 0.0, 0.02)
					for n in 3: p.put("box", Vector3(x - 0.6 + n * 0.6, 0, -0.98), Vector3(0.05, 0.22, 0.05), p.tone("wood"), Parts.PLAIN, 0.0, 0.0, 0.0)
					p.put("box", Vector3(x, 0.13, -0.98), Vector3(1.75, 0.035, 0.03), p.tone("wood"), Parts.PLAIN, 0.0, 0.0, 0.0)
					if p.rng.randf() < 0.5: p.cow(Vector3(x + p.rng.randf_range(-0.5, 0.5), 0.05, -1.5), p.rng.randf() * TAU)
				for n in 2: p.tree(Vector3(x + n * 0.8, 0, -4.2 - p.rng.randf()), 1.2)
				x += 1.75

## What lies in the middle: a park, or the river when the way leads over it.
func _between(from_area: String, to_area: String, at: float, gap: float) -> void:
	var p := _parts
	if to_area == "downtown":
		# The river, a little lower than the road, and a bridge with stone posts.
		p.put("box", Vector3(at, -0.09, -8), Vector3(gap * 2.0, 0.1, 19), p.tone("accent2").lerp(Color("#4a9fb0"), 0.55), Parts.GRASS, 0.0, 0.0, 0.0)
		for z in [-0.78, 0.86]:
			p.put("box", Vector3(at, 0.04, z), Vector3(gap * 2.0 + 0.5, 0.13, 0.08), p.tone("concrete", 0.3))
			for n in 7: p.put("box", Vector3(at + (n - 3) * gap / 3.0, 0.02, z), Vector3(0.12, 0.24, 0.12), p.tone("concrete", 0.4))
			for n in 2: p.lamp_post(Vector3(at + (n - 0.5) * gap, 0.2, z), 0.0)
		return
	for n in 12: p.tree(Vector3(at + p.rng.randf_range(-gap, gap), 0, p.rng.randf_range(-4.0, -1.1)), p.rng.randf_range(0.85, 1.3))
	for n in 3: p.bush(Vector3(at + (n - 1) * 0.5, 0, -0.95), 1.1)
	if to_area == "fields":
		for n in 2: p.put("cyl", Vector3(at + n * 0.5, 0, -0.98), Vector3(0.3, 0.24, 0.3), p.tone("#e2c471"))

## Things far away that hardly move: hills, and the towers of downtown when they are near.
func _skyline(from_area: String, to_area: String, long: float) -> void:
	var p := _parts
	for n in 26:
		var x := -16.0 + n * (long + 34.0) / 26.0
		var part := clampf((x - long * 0.2) / (long * 0.7), 0.0, 1.0)
		var city := lerpf(_towers(from_area), _towers(to_area), part)
		if p.rng.randf() < city:
			p.tower(Vector3(x, 0, -10.5 - p.rng.randf() * 2.5), 1.4, 1.2, 2.5 + city * p.rng.randf_range(1.0, 5.0))
		else:
			p.put("ball", Vector3(x, -1.6, -13.5 - p.rng.randf() * 2.0), Vector3(6.5, p.rng.randf_range(3.6, 5.4), 4.0), p.grass().lerp(Color(style.colors.sky2), 0.2), Parts.PLAIN)
		if p.rng.randf() < 0.75: p.tree(Vector3(x + 0.5, 0, -7.0 - p.rng.randf()), 1.5)
	if to_area == "fields":
		for n in 3: p.turbine_pole(Vector3(long - 1.0 + n * 2.4, 0, -8.0 - n), 3.6)

static func _towers(area: String) -> float:
	return {"suburb": 0.06, "oldtown": 0.4, "downtown": 1.0, "harbor": 0.55}.get(area, 0.0)

## The color of the air far away.
static func horizon(style: Dictionary) -> Color:
	return Color(style.colors.sky).lerp(Color("#dff0f2"), 0.0 if style.has("window") else 0.55)

func _backdrop() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/backdrop.gdshader")
	sky_mat.set_shader_parameter("low", horizon(style))
	sky_mat.set_shader_parameter("high", Color(style.colors.sky2).lerp(Color("#74bbdc"), 0.0 if style.has("window") else 0.72))
	sky_mat.set_shader_parameter("gloom", 0.7 if style.has("window") else 0.0)
	glowing.append(sky_mat)
	var q := QuadMesh.new()
	q.size = Vector2(230, 72)
	_sky = MeshInstance3D.new()
	_sky.mesh = q
	_sky.material_override = sky_mat
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sky)


# --- Vehicles. They look along +x and stand on y = 0. ---------------------------------------------

func _wheel(parent: Node3D, at: Vector3, r := WHEEL) -> void:
	for side in [1.0, -1.0]:
		var hub := Node3D.new()
		hub.position = at + Vector3(0, r, side * 0.66)
		parent.add_child(hub)
		var tire := kit.cyl(hub, r, 0.2, Vector3.ZERO, kit.surface("darker"))
		tire.position = Vector3.ZERO
		tire.rotation.x = PI / 2
		var rim := kit.cyl(hub, r * 0.55, 0.215, Vector3.ZERO, kit.metal())
		rim.position = Vector3.ZERO
		rim.rotation.x = PI / 2
		for n in 4:
			var bolt := kit.box(hub, Vector3(0.05, r * 0.8, 0.225), Vector3.ZERO, kit.surface("metal2"), 0.01)
			bolt.position = Vector3.ZERO
			bolt.rotation.z = n * PI / 4.0
		_wheels.append([hub, r])

func _lamps(parent: Node3D, front: float, back: float, high: float) -> void:
	for z in [0.48, -0.48]:
		var f := kit.ball(parent, 0.1, Vector3(front, high, z), kit.led("#fff0c4", 0), Vector3(0.5, 1, 1))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.box(parent, Vector3(0.05, 0.14, 0.18), Vector3(back, high - 0.07, z), kit.led("led_bad", 0))
	# Light on the road ahead, only seen in the dark.
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/shine.gdshader")
	m.set_shader_parameter("color", Color("#ffe9b0"))
	m.set_shader_parameter("strength", 0.8)
	m.set_shader_parameter("gloom", 0.5 if style.has("window") else 0.0)
	glowing.append(m)
	var beam := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5.0, 2.6)
	beam.mesh = plane
	beam.material_override = m
	beam.position = Vector3(front + 2.2, 0.12, 0)
	parent.add_child(beam)
	# A warm lamp inside, so that you can be seen at night.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.1, 1.5, 0.3)
	lamp.omni_range = 1.7
	lamp.light_energy = 0.5
	lamp.light_color = Color(style.lamp)
	parent.add_child(lamp)

func _rider(parent: Node3D, look: Dictionary, at: Vector3, waves := false, size := 1.0) -> void:
	var m := PersonModel.new()
	parent.add_child(m)
	m.position = at
	m.rotation.y = PI / 2
	m.scale = Vector3.ONE * size
	m.dress(kit, look)
	m.hips = Vector3(0, 0.12, 0)
	for i in 2:
		var side := 1.0 - 2.0 * i
		m.feet[i] = Vector3(side * 0.07, 0.0, 0.26)
		m.hands[i] = Vector3(side * 0.13, 0.17, 0.2)
	_riders.append([m, waves])

func _seat_cat(parent: Node3D, at: Vector3, turn: float) -> void:
	var c := Cat.new()
	c._build(kit)
	c._set_pose("sit")
	c.position = at
	c.rotation.y = turn
	c.scale = Vector3.ONE * 1.25
	parent.add_child(c)
	c.set_process(false)     # It does not walk around in here.
	_cat = c

## Boxes and hardware that were in a hurry. Each hops on its own when the road is bumpy.
func _pile(parent: Node3D, things: Array) -> void:
	for t in things:
		var node := Node3D.new()
		node.position = t[1]
		node.rotation.y = t[2]
		parent.add_child(node)
		_load.append([node, t[1].y, randf() * TAU])
		match t[0]:
			"box", "small":
				var s := Vector3(0.62, 0.46, 0.56) if t[0] == "box" else Vector3(0.42, 0.32, 0.4)
				kit.box(node, s, Vector3.ZERO, kit.surface("#c99a63"), 0.02)
				kit.box(node, Vector3(s.x + 0.006, 0.012, 0.09), Vector3(0, s.y - 0.006, 0), kit.surface("#e8d3a4"), 0.0)
				kit.box(node, Vector3(0.2, 0.12, 0.012), Vector3(0.05, s.y * 0.4, s.z * 0.5), kit.surface("paper"), 0.0)
			"server":
				kit.box(node, Vector3(0.8, 0.17, 0.62), Vector3.ZERO, kit.surface("dark"), 0.015)
				for n in 5: kit.box(node, Vector3(0.08, 0.06, 0.012), Vector3(-0.3 + n * 0.11, 0.055, 0.31), kit.surface("metal2"), 0.004)
				for n in 3: kit.box(node, Vector3(0.028, 0.028, 0.012), Vector3(0.22 + n * 0.055, 0.07, 0.31), kit.led(["led_ok", "led_busy", "led_ok"][n]), 0.0)
			"tower":
				kit.box(node, Vector3(0.52, 0.56, 0.26), Vector3.ZERO, kit.surface("plastic"), 0.02)
				kit.box(node, Vector3(0.3, 0.04, 0.012), Vector3(0, 0.44, 0.13), kit.surface("dark"), 0.0)
				kit.box(node, Vector3(0.03, 0.03, 0.012), Vector3(0.16, 0.3, 0.13), kit.led("led_ok"), 0.0)
			"screen":
				kit.box(node, Vector3(0.66, 0.44, 0.06), Vector3(0, 0.06, 0), kit.surface("dark"), 0.015)
				kit.box(node, Vector3(0.58, 0.35, 0.012), Vector3(0, 0.105, 0.03), kit.screen(1), 0.0)
				kit.box(node, Vector3(0.3, 0.05, 0.2), Vector3.ZERO, kit.surface("dark"), 0.01)
			"plant":
				kit.cyl(node, 0.1, 0.18, Vector3.ZERO, kit.surface("accent"), 0.13)
				for n in 6: kit.ball(node, 0.13, Vector3(cos(n * 1.05) * 0.11, 0.3 + (n % 2) * 0.1, sin(n * 1.05) * 0.11), kit.surface("leaf"), Vector3(0.7, 1.2, 0.7))
			"lamp":
				kit.cyl(node, 0.1, 0.03, Vector3.ZERO, kit.surface("dark"))
				kit.cyl(node, 0.015, 0.5, Vector3.ZERO, kit.surface("dark"))
				kit.cyl(node, 0.16, 0.18, Vector3(0, 0.44, 0), kit.surface("yellow"), 0.09)

## Body and roof with open windows between posts, so everybody inside can be seen.
func _cabin(parent: Node3D, from: float, to: float, low: float, high: float, posts: Array, paint: Material, wide := 1.3) -> void:
	var long := to - from
	kit.box(parent, Vector3(long, 0.1, wide), Vector3((from + to) * 0.5, high, 0), paint, 0.045)
	kit.box(parent, Vector3(long - 0.1, 0.03, wide - 0.14), Vector3((from + to) * 0.5, high - 0.03, 0), kit.surface("fabric2"), 0.0)
	for x in posts:
		for side in [1.0, -1.0]: kit.box(parent, Vector3(0.075, high - low + 0.02, 0.075), Vector3(x, low - 0.01, side * (wide * 0.5 - 0.045)), paint, 0.02)
	# The far windows show daylight, the near ones are open.
	var pane := kit.box(parent, Vector3(long - 0.1, high - low, 0.02), Vector3((from + to) * 0.5, low, -wide * 0.5 + 0.05), kit.glass(), 0.0)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The lower half of a car, open where people sit: two sides, a floor, and solid blocks in front of and behind the cabin.
func _tub(parent: Node3D, back: float, front: float, from: float, to: float, low: float, high: float, wide: float, paint: Material) -> void:
	for side in [1.0, -1.0]: kit.box(parent, Vector3(front - back, high - low, 0.13), Vector3((front + back) * 0.5, low, side * (wide * 0.5 - 0.065)), paint, 0.06)
	for block in [[back, from], [to, front]]:
		if block[1] - block[0] > 0.05: kit.box(parent, Vector3(block[1] - block[0], high - low, wide - 0.06), Vector3((block[0] + block[1]) * 0.5, low, 0), paint, 0.05)
	kit.box(parent, Vector3(to - from + 0.1, 0.14, wide - 0.2), Vector3((from + to) * 0.5, low + 0.02, 0), kit.surface("darker"), 0.0)

## A bench: the top of the cushion is at high.
func _bench(parent: Node3D, x: float, high: float, wide: float, floor_at: float) -> void:
	kit.box(parent, Vector3(0.46, high - floor_at, wide), Vector3(x, floor_at, 0), kit.surface("fabric"), 0.05)
	var back := kit.box(parent, Vector3(0.13, 0.62, wide), Vector3(x - 0.2, high - 0.08, 0), kit.surface("fabric"), 0.05)
	back.rotation.z = 0.08

## The cat gets a box, or it would see nothing.
func _cat_box(parent: Node3D, at: Vector3, high: float, turn: float) -> void:
	kit.box(parent, Vector3(0.34, high, 0.3), at, kit.surface("#c99a63"), 0.02)
	_seat_cat(parent, at + Vector3(0, high, 0), turn)

func _taxi(you: Dictionary) -> Node3D:
	var car := Node3D.new()
	add_child(car)
	var paint := kit.surface("#f6bd3a")
	var dark := kit.surface("dark")
	_tub(car, -1.95, 1.95, -1.36, 0.92, 0.34, 0.86, 1.4, paint)
	kit.box(car, Vector3(1.05, 0.12, 1.3), Vector3(1.36, 0.8, 0), paint, 0.05)
	kit.box(car, Vector3(0.6, 0.12, 1.3), Vector3(-1.62, 0.8, 0), paint, 0.05)
	_cabin(car, -1.4, 0.95, 0.86, 1.62, [-1.34, -0.34, 0.86], paint)
	# Windscreen and rear window lean a little.
	for part in [[1.0, -0.42], [-1.42, 0.3]]:
		var glass := kit.box(car, Vector3(0.03, 0.78, 1.18), Vector3(part[0], 0.88, 0), kit.glass(), 0.0)
		glass.rotation.z = -part[1]
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The checkered stripe.
	for n in 17:
		for row in 2: if (n + row) % 2 == 0: kit.box(car, Vector3(0.115, 0.075, 0.012), Vector3(-1.72 + n * 0.115, 0.56 + row * 0.075, 0.702), dark, 0.0)
	kit.box(car, Vector3(0.05, 0.1, 1.3), Vector3(1.95, 0.42, 0), kit.metal(), 0.02)
	kit.box(car, Vector3(0.05, 0.1, 1.3), Vector3(-1.95, 0.42, 0), kit.metal(), 0.02)
	for x in [-0.36, 0.5]: kit.box(car, Vector3(0.16, 0.035, 0.03), Vector3(x, 0.74, 0.71), kit.metal(), 0.008)
	kit.box(car, Vector3(0.5, 0.2, 0.26), Vector3(0.62, 1.72, 0), kit.surface("plastic"), 0.03)
	for side in [1.0, -1.0]:
		var sign := kit.text(car, "TAXI", Vector3(0.62, 1.825, side * 0.135), 0.15, kit.surface("dark"))
		if side < 0.0: sign.rotation.y = PI
	# The seats, the people on them and the cat, who has the window seat.
	for x in [0.34, -0.92]: _bench(car, x, 0.68, 1.08, 0.5)
	_rider(car, Looks.clean(Looks.random_look(11).merged({"hat": "none", "top": "shirt"}, true)), Vector3(0.36, 0.56, -0.22))
	_rider(car, you, Vector3(-0.86, 0.56, 0.02), true)
	_cat_box(car, Vector3(-0.34, 0.5, 0.36), 0.36, 0.35)
	_steering(car, Vector3(0.78, 0.98, -0.22))
	_wheel(car, Vector3(1.2, 0, 0))
	_wheel(car, Vector3(-1.2, 0, 0))
	_lamps(car, 1.94, -1.96, 0.66)
	kit.box(car, Vector3(1.7, 0.04, 1.1), Vector3(-0.5, 1.73, 0), kit.surface("wood"), 0.01)
	_pile(car, [["box", Vector3(-1.0, 1.77, 0.12), 0.06], ["server", Vector3(-0.22, 1.77, 0.12), -0.05], ["screen", Vector3(-0.22, 1.94, 0.1), 0.1], ["small", Vector3(-1.02, 2.23, 0.1), -0.2], ["plant", Vector3(-0.7, 2.23, 0.24), 0.0]])
	_rope(car, -1.0, 2.25)
	return car

func _steering(parent: Node3D, at: Vector3) -> void:
	var wheel := kit.cyl(parent, 0.17, 0.03, at, kit.surface("darker"))
	wheel.rotation.z = 1.1

func _rope(parent: Node3D, x: float, high: float) -> void:
	for side in [1.0, -1.0]:
		var line := kit.box(parent, Vector3(0.022, high - 1.68, 0.022), Vector3(x, 1.68, side * 0.46), kit.surface("wood2"), 0.0)
		line.rotation.x = side * 0.16

func _van(you: Dictionary, color: String) -> Node3D:
	var car := Node3D.new()
	add_child(car)
	var paint := kit.surface(color)
	var cream := kit.surface("plastic")
	_tub(car, -2.35, 2.35, 0.66, 2.0, 0.34, 0.96, 1.5, paint)
	kit.box(car, Vector3(3.0, 1.42, 1.46), Vector3(-0.82, 0.9, 0), cream, 0.1)
	kit.box(car, Vector3(3.02, 0.12, 1.48), Vector3(-0.82, 1.22, 0), paint, 0.02)
	_cabin(car, 0.62, 2.02, 0.94, 1.86, [0.7, 1.95], paint, 1.44)
	var glass := kit.box(car, Vector3(0.03, 0.95, 1.3), Vector3(2.08, 0.94, 0), kit.glass(), 0.0)
	glass.rotation.z = 0.12
	kit.box(car, Vector3(0.34, 0.14, 1.4), Vector3(2.18, 0.86, 0), paint, 0.05)
	kit.box(car, Vector3(0.06, 0.12, 1.4), Vector3(2.36, 0.4, 0), kit.metal(), 0.02)
	var words := kit.text(car, "HOMELAB MOVERS", Vector3(-0.82, 1.88, 0.735), 0.24, kit.surface("dark"))
	words.scale = Vector3.ONE * minf(1.0, 2.5 / maxf(0.1, words.mesh.get_aabb().size.x))
	var small := kit.text(car, "we also carry the " + str(Pets.kind(kit.pet).name).to_lower(), Vector3(-0.82, 1.58, 0.735), 0.14, kit.surface("metal2"))
	small.scale = Vector3.ONE * minf(1.0, 2.3 / maxf(0.1, small.mesh.get_aabb().size.x))
	_bench(car, 1.1, 0.86, 1.1, 0.5)
	_rider(car, you, Vector3(1.16, 0.74, -0.12), true)
	_steering(car, Vector3(1.66, 1.1, -0.12))
	_cat_box(car, Vector3(1.62, 0.5, 0.36), 0.44, 0.5)
	_wheel(car, Vector3(1.5, 0, 0), 0.38)
	_wheel(car, Vector3(-1.5, 0, 0), 0.38)
	_lamps(car, 2.34, -2.36, 0.68)
	_pile(car, [["tower", Vector3(-1.9, 2.36, 0.15), 0.1], ["box", Vector3(-1.2, 2.36, 0.1), -0.05], ["server", Vector3(-0.35, 2.36, 0.12), 0.04], ["server", Vector3(-0.33, 2.53, 0.1), -0.06], ["small", Vector3(-1.18, 2.82, 0.12), 0.2], ["lamp", Vector3(0.28, 2.36, 0.2), 0.0], ["plant", Vector3(-0.3, 2.7, 0.15), 0.0]])
	return car

## A truck with an open bed full of racks. job: who drives, "" when it is you.
func _truck(you: Dictionary, color: String, job: String) -> Node3D:
	var car := Node3D.new()
	add_child(car)
	var paint := kit.surface(color)
	kit.box(car, Vector3(6.6, 0.22, 1.3), Vector3(-0.4, 0.52, 0), kit.surface("dark"), 0.04)
	_tub(car, 1.35, 3.05, 1.42, 2.94, 0.5, 1.12, 1.56, paint)
	_cabin(car, 1.36, 2.96, 1.1, 2.08, [1.44, 2.88], paint, 1.5)
	kit.box(car, Vector3(0.1, 1.05, 1.44), Vector3(1.4, 1.08, 0), paint, 0.03)
	var glass := kit.box(car, Vector3(0.03, 0.98, 1.36), Vector3(3.0, 1.1, 0), kit.glass(), 0.0)
	glass.rotation.z = 0.08
	kit.box(car, Vector3(0.07, 0.4, 1.0), Vector3(3.06, 0.58, 0), kit.metal(), 0.02)
	kit.cyl(car, 0.06, 1.5, Vector3(1.26, 0.9, 0.62), kit.metal())
	kit.box(car, Vector3(4.6, 0.12, 1.6), Vector3(-1.35, 0.74, 0), kit.surface("wood"), 0.03)
	for x in [-3.6, -2.4, -1.2, 0.0, 0.9]: for side in [1.0, -1.0]: kit.box(car, Vector3(0.08, 0.42, 0.06), Vector3(x, 0.84, side * 0.77), kit.surface("wood2"), 0.01)
	for side in [1.0, -1.0]: kit.box(car, Vector3(4.6, 0.14, 0.05), Vector3(-1.35, 1.02, side * 0.79), kit.surface("wood"), 0.015)
	# Racks with their lights still on.
	for n in 4:
		var x := -3.05 + n * 0.86
		var high := 1.5 + 0.18 * (n % 2)
		kit.box(car, Vector3(0.74, high, 1.0), Vector3(x, 0.86, 0), kit.surface("dark" if (n + int(job != "")) % 2 == 0 else "metal2"), 0.03)
		for row in 6:
			kit.box(car, Vector3(0.6, 0.13, 0.012), Vector3(x, 1.0 + row * 0.2, 0.5), kit.surface("darker"), 0.004)
			for led in 3: kit.box(car, Vector3(0.03, 0.03, 0.012), Vector3(x + 0.12 + led * 0.055, 1.05 + row * 0.2, 0.508), kit.led(["led_ok", "led_busy", "led_ok"][(led + row + n) % 3]), 0.0)
	for x in [-2.6, -0.9]:
		kit.box(car, Vector3(0.09, 0.02, 1.08), Vector3(x, 2.56, 0), kit.surface("yellow"), 0.0)
		kit.box(car, Vector3(0.09, 1.7, 0.02), Vector3(x, 0.86, 0.53), kit.surface("yellow"), 0.0)
	_pile(car, [["box", Vector3(0.52, 0.86, 0.2), 0.1], ["small", Vector3(0.5, 1.32, 0.2), -0.2], ["plant", Vector3(0.5, 1.64, 0.2), 0.0], ["small", Vector3(-3.0, 2.38, 0.1), 0.15], ["tower", Vector3(-1.3, 2.4, 0.1), -0.1]])
	_bench(car, 1.86, 1.04, 1.1, 0.66)
	_rider(car, you if job == "" else Looks.clean(Looks.random_look(31)), Vector3(1.9, 0.92, -0.05), true)
	_steering(car, Vector3(2.48, 1.24, -0.12))
	if job == "": _cat_box(car, Vector3(2.44, 0.66, 0.38), 0.46, 0.5)
	_wheel(car, Vector3(2.1, 0, 0), 0.44)
	_wheel(car, Vector3(-1.9, 0, 0), 0.44)
	_wheel(car, Vector3(-2.85, 0, 0), 0.44)
	_lamps(car, 3.1, -3.7, 0.84)
	return car


# --- Driving --------------------------------------------------------------------------------------

## at: how far along the road, speed in units per second, push: above 0 while speeding up, below while braking.
func drive(at: float, speed: float, push: float, delta := 0.0) -> void:
	_clock += delta
	var rough := clampf(speed / 10.0, 0.0, 1.0)
	var all := [lead] + others
	for i in all.size():
		var v: Node3D = all[i]
		var t := _clock + i * 1.7
		var bump := rough * (0.022 * sin(t * 17.0) + 0.03 * maxf(0.0, sin(t * 3.1)) * absf(sin(t * 9.0)))
		v.position = Vector3(1.6 * BIG + at - i * 8.4, 0.08 + bump, 0.62)
		v.rotation = Vector3(0.012 * sin(t * 5.0) * rough, 0, clampf(push, -1.0, 1.0) * 0.035 + 0.008 * sin(t * 11.0) * rough)
	for w in _wheels: w[0].rotation.z = -at / w[1]
	for l in _load:
		var hop := maxf(0.0, sin(_clock * 8.5 + l[2])) * 0.035 * rough
		l[0].position.y = l[1] + hop
		l[0].rotation.z = 0.05 * sin(_clock * 6.0 + l[2]) * rough
	for r in _riders:
		var m: PersonModel = r[0]
		var hello := smoothstep(-0.2, 0.2, sin(_clock * 0.9 + 0.4)) if r[1] else 0.0
		m.gaze = Vector3(-0.05 + 0.04 * sin(_clock * 7.0) * rough, lerpf(-0.35, -1.05, hello), 0.05 * sin(_clock * 3.0))
		m.turn = Vector3(-0.05 - push * 0.08, -0.35 * hello, 0.0)
		m.elbows = Vector3(1.0, -0.4, -0.2)
		m.hands[1] = Vector3(-0.13, 0.17, 0.2).lerp(Vector3(-0.3 - 0.05 * sin(_clock * 12.0), 0.5, 0.08), hello)
		m.settle(delta if delta > 0.0 else 100.0)
	if _cat:
		_cat._tail.rotation = Vector3(-0.45, 0, sin(_clock * 3.0) * 0.4)
	var x: float = lead.position.x
	_sky.position = Vector3(x, 14.0, -90.0)

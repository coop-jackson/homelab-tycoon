extends RefCounted
## Where everything stands outside, for each of the six rooms. The room spans x 0..w and z 0..d, its walls
## z0 (north) and x0 (west) carry the decoration, and most pictures look at it from the south-east. The first
## meters around the walls are the ones people see most, everything farther away gets simpler and paler.

const Paint := preload("res://src/world/outside_paint.gd")
const Models := preload("res://src/world/outside_models.gd")
const Traffic := preload("res://src/world/traffic.gd")
const Passerby := preload("res://src/world/passerby.gd")

var o: Node3D                        ## outside.gd
var m: Models
var p: Paint
var w := 0.0
var d := 0.0
var reach := Vector2(15.0, 36.0)
var depth := Vector3(-1000.0, -1001.0, 0.0)
var lanes := []
var walks := []
var bikes := []
var train: Traffic.Way
var yard_truck: Traffic.Way          ## a forklift drives here in circles
var flock := [Vector3.ZERO, 8.0]
var inner := Color.WHITE             ## of paving

func _init(outside: Node3D, models: Models) -> void:
	o = outside
	m = models
	p = models.p
	w = o.size.x
	d = o.size.y
	inner = m.stone.lightened(0.05)

func build(id: String) -> void:
	match id:
		"bedroom": _bedroom()
		"garage": _garage()
		"basement": _basement()
		"office": _office()
		"warehouse": _warehouse()
		"datacenter": _datacenter()
	p.end()
	_traffic()


# --- Shared ---------------------------------------------------------------------------------------

func _ground(color: Color, y := NAN, far := 420.0) -> void:
	_backdrop()
	p.kind = Paint.LAWN
	p.pad(w / 2.0 - far, d / 2.0 - far, w / 2.0 + far, d / 2.0 + far, p.level if is_nan(y) else y, color)
	p.kind = Paint.PLAIN

## Four walls far away. Everything there has the color of the air, so the world ends in nothing at all.
func _backdrop() -> void:
	for side in 4:
		var turned := Basis(Vector3.UP, side * PI / 2)
		p.place = Transform3D(turned, Vector3(w / 2.0, -60.0, d / 2.0) + turned * Vector3(0, 0, -400.0))
		p.pane(Vector3.ZERO, Vector2(840.0, 320.0), m.stone)
	p.place = Transform3D.IDENTITY

## Paving stones, asphalt or gravel. tiles: size of the stones, 0 for none.
func _paved(x0: float, z0: float, x1: float, z1: float, color: Color, tiles := 0.0, up := 0.018) -> void:
	p.kind = Paint.PAVE
	p.data = Vector2(tiles, 0)
	p.pad(x0, z0, x1, z1, p.level + up, color)
	p.data = Vector2.ZERO
	p.kind = Paint.PLAIN

## A street along a line, with a sidewalk on each side, lamps, two lanes for cars and ways for people.
## left and right: how far the asphalt reaches from the middle.
func _street(line: PackedVector2Array, left := 1.6, right := 1.6, opt := {}) -> void:
	var y := p.level
	p.kind = Paint.ROAD
	p.ribbon(line, -left, right, y + 0.012, m.road)
	p.kind = Paint.PAVE
	var broad: float = opt.get("walk", 1.05)
	p.data = Vector2(0.55, 0)
	var sides: Array = opt.get("sides", [-1.0, 1.0])
	for s: float in sides:
		var edge := left if s < 0.0 else right
		p.ribbon(line, s * edge if s > 0 else -edge - broad, s * edge + broad if s > 0 else -edge, y + 0.08, inner, 0.08)
		for back in [false, true]:
			walks.append(Traffic.Way.new(line, s * (edge + broad * (0.32 if back == (s < 0.0) else 0.7)), y + 0.08, back))
	p.data = Vector2.ZERO
	p.kind = Paint.PLAIN
	lanes.append(Traffic.Way.new(line, 0.74, y + 0.012, false))
	lanes.append(Traffic.Way.new(line, -0.78, y + 0.012, true))
	# Lamps, one side after the other.
	var step: float = opt.get("lamps", 8.0)
	if step <= 0.0: return
	var way := Traffic.Way.new(line, 0.0, y, false)
	var from := fposmod(opt.get("shift", 0.0), step)
	var i := 0
	while from + i * step < way.total:
		var s := from + i * step
		var at := way.at(s)
		var dir := (way.at(s + 0.5) - way.at(s - 0.5)).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var one: float = sides[i % sides.size()]
		var edge := (left if one < 0.0 else right) + 0.14
		if Vector2(at.x - w / 2.0, at.z - d / 2.0).length() < reach.y * 0.92:
			m.street_lamp(at.x + side.x * one * edge, at.z + side.z * one * edge, atan2(-side.x * one, -side.z * one), y + 0.08)
		i += 1

func _parked(x: float, z: float, turn: float, color: String, sort := "car") -> void:
	p.begin(x, z, Vector2(1.2, 2.5), 1.15 if sort != "van" else 1.6, turn, p.level + 0.015)
	match sort:
		"van": m.van(m.c(color).darkened(0.05))
		"mini": m.car(m.c(color).darkened(0.05), 0.95)
		_: m.car(m.c(color).darkened(0.05))
	p.end()

func _traffic() -> void:
	var t: Traffic = o.traffic
	var plan: Dictionary = t.plan
	var much: float = t.data.quality[o.quality]
	var colors: Array[Color] = []
	for key in t.data.car_colors: colors.append(m.c(key).darkened(0.06).lerp(m.stone, 0.1))
	var cars := ceili(plan.cars * much)
	var many := cars * lanes.size()
	var shadow: bool = o.quality != "low" and t.scale_all == 1.0
	var style := func(make: Callable) -> Mesh:
		var brush := Paint.new()
		brush.rough = t.scale_all < 1.0
		var models := Models.new(brush, m.style, m.season)
		make.call(models)
		return brush.mesh()
	var shapes := {"car": func(q: Models): q.car(), "mini": func(q: Models): q.car(Color.TRANSPARENT, 0.95), "van": func(q: Models): q.van(), "bus": func(q: Models): q.bus(), "lorry": func(q: Models): q.lorry(m.c("plastic").darkened(0.08))}
	for kind: String in plan.mix:
		t.sort(kind, style.call(shapes[kind]), o._moving, many, shadow)
	t.add_cars(lanes, cars, colors)
	if train:
		for i in 4:
			t.sort("rail%d" % i, style.call(func(q: Models):
				if i == 0: q.locomotive()
				else: q.wagon(i - 1)), o._moving, 9, shadow)
		t.add_train(train, ["rail0", "rail1", "rail2", "rail3", "rail1", "rail2", "rail1", "rail3", "rail1"] if o.quality == "high" else ["rail0", "rail1", "rail2", "rail3", "rail1"])
	if yard_truck:
		t.sort("forklift", style.call(func(q: Models): q.forklift()), o._moving, 1, shadow)
		t.add_cars([yard_truck], 1, colors, "forklift")
	if o.quality != "low":
		if plan.bikes > 0 and not bikes.is_empty():
			var brush := Paint.new()
			brush.rig = [PackedFloat32Array([0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0])]
			Models.new(brush, m.style, m.season).bicycle()
			brush._parts[99] = Passerby.body(o.kit, 77, true)
			t.sort("bike", brush.mesh(), o._moving, t.fleet.size() + plan.bikes * bikes.size(), shadow)
			t.add_cars(bikes, plan.bikes, colors, "bike")
		var bodies := []
		for i in (9 if o.quality == "high" else 6): bodies.append(Passerby.body(o.kit, 31 + i * 7))
		var rainy: bool = m.style.get("rain", false)
		var shades: Array[Color] = []
		for key in t.data.umbrella_colors: shades.append(m.c(key))
		t._colors = shades
		t.add_people(walks, maxi(1, roundi(plan.people * much)) if plan.people > 0 else 0, bodies, o._moving, style.call(func(q: Models): q.umbrella()) if rainy else null,
			style.call(func(q: Models): q.dog(Color("#c98f55"))), plan.dogs)
		t._colors = colors
		t.add_birds(style.call(func(q: Models): q.bird(m.c("dark").lerp(m.stone, 0.45))), o._moving, ceili(plan.birds * much), flock[0], flock[1])
	var glow := QuadMesh.new()
	glow.size = Vector2(1.7, 3.4)
	glow.orientation = PlaneMesh.FACE_Y
	glow.center_offset = Vector3(0, 0, 1.75)
	t.add_beams(glow, o._glow)


# --- 1: A small house in a quiet street -----------------------------------------------------------

func _bedroom() -> void:
	_ground(m.grass)
	var line := Paint.round_line([Vector2(-50, -6.5), Vector2(13.4, -6.5), Vector2(13.4, 52)], 5.0)
	_street(line, 2.8, 1.6, {"shift": 3.0})
	bikes = [Traffic.Way.new(line, 1.46, p.level + 0.015, false)]
	lanes[0].halt = lanes[0].near(2.0, -5.5)
	# Our house: the room is cut out of its eastern side.
	var spots := m.house(-3.5, 1.9, 0.0, {"w": 6.1, "d": 6.4, "h": 2.7, "roof": 1.9, "wall": m.c("wall"), "top": m.roofs[0], "doors": [2], "blind": [1], "smoke": true, "door": m.c("accent2"), "shutters": m.c("accent2").darkened(0.08)})
	var own := p.things.size()
	o.set_roof(spots, own)
	p.thing = own
	p.foot = p.things[own - 1].at
	p.stand(0, 0)
	p.brick(Vector3(-0.3, 0, 2.0), Vector3(0.3, 2.82, 4.2), m.c("wall").darkened(0.05), 0.0)
	p.end()
	_floor_plan(-6.4, -1.1, -0.55, 4.9)
	# Front yard, toward the street.
	_paved(-3.75, -4.0, -3.0, -1.4, inner, 0.38)
	m.mailbox(-2.55, -3.45, PI)
	for x in [[-7.9, -4.2], [-2.7, 5.9], [8.35, 10.3]]: m.fence(x[0], -3.35, x[1], -3.35, m.trim)
	m.flowers(-6.3, -1.75, -4.2, -1.75, 8)
	m.flowers(-2.5, -1.75, -0.7, -1.75, 7)
	m.bush(0.5, -0.75, 1.0, "accent")
	m.bush(2.9, -0.7, 1.15, "yellow")
	m.bush(4.6, -0.75, 0.9, "paper")
	m.tree(3.9, -2.3, 0.95)
	m.cat_on(1.4, -3.35, PI, p.level + 0.68)
	# Driveway with the family car.
	_paved(6.1, -4.0, 8.2, 1.2, m.stone.lightened(0.02), 1.05)
	_parked(7.15, -0.9, PI, "accent2")
	m.hedge(8.6, -2.9, 9.05, 3.6)
	o.set_yard(7.2, 2.6)
	# Back yard.
	_paved(-1.6, 5.4, 1.9, 7.6, inner.darkened(0.03), 0.5)
	m.parasol(0.1, 6.5)
	for i in 5: _stone(2.6 + i * 0.75, 6.3 + 0.35 * sin(i * 1.3))
	m.pond(7.0, 7.2, 1.15, 0.85)
	m.bush(8.5, 6.2, 0.9)
	m.tree(9.3, 9.0, 1.15)
	m.tree(-5.6, 9.0, 1.2)
	m.laundry(-4.2, 6.6, 0.25)
	m.veg_bed(3.4, 9.2)
	m.veg_bed(1.1, 9.2)
	m.shed(-0.9, 10.0, 0.0, m.soft(m.c("accent2"), 0.35))
	m.flowers(5.45, -0.1, 5.45, 3.9, 10)
	m.flowers(0.2, 4.5, 4.8, 4.5, 12)
	m.fence(-7.9, 11.2, 10.3, 11.2, m.wood)
	m.fence(-7.9, -3.35, -7.9, 11.2, m.wood)
	m.fence(10.3, -3.35, 10.3, 11.2, m.trim)
	m.cat_on(10.3, 4.6, PI / 2, p.level + 0.68)
	# Neighbors: across both streets, next door and behind.
	_neighbor(-12.2, -13.6, 0.0, 6.0)
	_neighbor(-4.0, -14.0, 0.0, 5.4)
	_neighbor(4.4, -13.6, 0.0, 6.2, 2)
	_neighbor(12.6, -14.6, -0.35, 6.0)
	_neighbor(21.6, -7.0, -PI / 2, 6.0)
	_neighbor(21.0, 1.6, -PI / 2, 5.6)
	_neighbor(21.4, 10.4, -PI / 2, 6.4, 2)
	_neighbor(21.0, 19.0, -PI / 2, 5.6)
	_neighbor(-13.6, 1.4, PI, 5.8)
	_neighbor(-22.0, 1.0, PI, 6.2, 2)
	_neighbor(-9.0, 17.6, 0.3, 6.0)
	_neighbor(-0.4, 17.2, 0.0, 5.6)
	_neighbor(7.4, 18.0, PI / 2, 5.6)
	for t in [[-8.4, -9.95], [0.4, -10.2], [8.6, -10.4], [17.0, -11.5], [17.3, -2.6], [17.2, 6.2], [17.4, 14.6], [-10.0, 6.5], [-13.5, 9.0], [4.0, 14.2], [-5.0, 14.0], [11.0, 15.4], [-17.8, -3.0], [-20.0, -14.5], [-18.0, 8.0], [28.0, 5.0], [27.0, -12.0], [-3.0, 24.0], [12.0, 25.0], [-15.0, 24.0], [27.0, 24.0], [-29.0, -13.0], [9.0, -22.0], [-8.0, -22.0], [22.0, -21.0]]:
		m.tree(t[0], t[1], p.rng.randf_range(0.95, 1.35), "fir" if p.rng.randf() < 0.2 else "round")
	_parked(-1.6, -8.65, -PI / 2, "yellow")
	_parked(6.8, -8.65, -PI / 2, "fabric", "mini")
	_parked(15.55, 3.4, 0.0, "paper", "van")
	_parked(15.55, 9.4, 0.0, "brick")
	m.hydrant(4.9, -4.95, p.level + 0.08)
	m.bin(5.2, -3.75, PI, m.c("accent2").darkened(0.2))
	m.bin(-8.6, -3.8, PI, m.c("yellow").darkened(0.1))
	flock = [Vector3(-2.0, 5.6, -8.0), 8.0]

func _stone(x: float, z: float) -> void:
	p.kind = Paint.PAVE
	p.stand(x, z, x)
	p.drum(Vector3.ZERO, 0.27, 0.25, 0.05, inner, Vector3.ZERO, 7)
	p.end()

## What is left of the other rooms while the house is out of the way: floors, low walls and a few things.
func _floor_plan(x0: float, z0: float, x1: float, z1: float) -> void:
	var y := -0.06
	var mx := lerpf(x0, x1, 0.52)
	var mz := lerpf(z0, z1, 0.45)
	p.stand(0, 0, 0, 0)
	p.kind = Paint.PLANKS
	p.pad(x0, z0, x1, z1, y, m.c("floor").lerp(m.stone, 0.25))
	p.kind = Paint.PLAIN
	p.pad(x0, z0, mx, mz, y + 0.012, m.c("fabric2").darkened(0.08))
	var line := m.c("trim").darkened(0.05)
	for r in [[x0, z0, x1, z0], [x0, z1, x1, z1], [x0, z0, x0, z1], [mx, z0, mx, mz - 0.9], [x0, mz, mx - 0.9, mz], [mx, mz + 1.2, mx, z1]]:
		p.bar(Vector3((r[0] + r[2]) / 2.0, y, (r[1] + r[3]) / 2.0), Vector3(maxf(r[2] - r[0], 0.12), 0.2, maxf(r[3] - r[1], 0.12)), line)
	# Kitchen, table, sofa and a rug.
	p.brick(Vector3((x0 + mx) / 2.0, y, z0 + 0.42), Vector3(mx - x0 - 0.4, 0.5, 0.5), m.c("plastic").darkened(0.08), 0.03)
	p.drum(Vector3(lerpf(x0, mx, 0.5), y, lerpf(z0, mz, 0.68)), 0.42, 0.42, 0.42, m.wood, Vector3.ZERO, 14)
	p.disc(Vector3(lerpf(mx, x1, 0.45), y + 0.02, lerpf(mz, z1, 0.55)), 0.95, 0.95, m.c("accent").lerp(m.stone, 0.3))
	p.brick(Vector3(mx + 0.55, y, lerpf(mz, z1, 0.55)), Vector3(0.6, 0.34, 1.5), m.c("fabric"), 0.08)
	p.brick(Vector3(x0 + 1.0, y, z1 - 0.95), Vector3(1.3, 0.36, 1.6), m.c("fabric2").darkened(0.1), 0.08)
	p.end()

func _neighbor(x: float, z: float, turn: float, wide: float, floors := 1) -> void:
	m.house(x, z, turn, {"w": wide, "d": 5.2, "h": 2.6 if floors == 1 else 4.6, "roof": 1.7 if floors == 1 else 1.5, "floors": floors, "smoke": p.rng.randf() < 0.45, "boxes": false,
		"ridge": "x" if p.rng.randf() < 0.65 else "z", "shutters": m.soft(p.pick(m.roofs), 0.1) if p.rng.randf() < 0.4 else Color.TRANSPARENT})


# --- 2: The garage of another house, with a workshop yard ------------------------------------------

func _garage() -> void:
	_ground(m.grass)
	var line := Paint.round_line([Vector2(-10.4, 52), Vector2(-10.4, -10.6), Vector2(58, -10.6)], 5.0)
	_street(line, 2.8, 1.6, {"shift": 2.0})
	bikes = [Traffic.Way.new(line, 1.46, p.level + 0.015, false)]
	# Driveway from the garage door to the street.
	_paved(-7.75, 1.05, -0.2, 4.35, m.stone, 1.1)
	_paved(-8.8, 1.05, -7.6, 4.35, m.stone.darkened(0.04), 0.0, 0.083)
	_parked(-4.0, 2.75, -PI / 2, "accent")
	m.hoop(-1.7, 0.2, 0.0)
	p.stand(-1.2, 1.5)
	p.puff_at(Vector3(0, 0.14, 0), Vector3.ONE * 0.13, Color("#d97a3c"))
	p.end()
	for i in 3: m.bin(-0.62, 4.75 + i * 0.62, PI / 2, [m.c("accent2").darkened(0.2), m.c("yellow").darkened(0.12), m.c("metal2")][i])
	# The house, next to our back wall.
	var spots := m.house(6.9, -3.75, 0.0, {"w": 7.8, "d": 6.3, "h": 2.75, "roof": 2.0, "wall": m.walls[2], "top": m.roofs[2], "doors": [3], "blind": [0], "smoke": true, "door": m.c("yellow"), "shutters": m.c("trim").darkened(0.05)})
	var own := p.things.size()
	o.set_roof(spots, own)
	p.thing = own
	p.foot = p.things[own - 1].at
	p.stand(0, 0)
	p.brick(Vector3(5.1, 0, -0.38), Vector3(4.2, 2.86, 0.46), m.walls[2].darkened(0.05), 0.0)
	p.end()
	_floor_plan(3.2, -6.7, 10.6, -0.85)
	_paved(-7.6, -4.3, 1.0, -3.5, inner, 0.4)
	m.mailbox(-7.1, -3.1, -PI / 2)
	m.bush(0.4, -0.75, 1.0, "yellow")
	m.bush(2.2, -0.8, 1.1, "accent")
	m.flowers(-6.6, -3.2, -1.5, -3.2, 12)
	m.tree(-4.6, -5.8, 1.15)
	m.tree(-4.9, -1.2, 0.85)
	m.fence(-7.3, -7.6, -7.3, -4.5, m.trim)
	m.fence(-7.3, -3.3, -7.3, 0.7, m.trim)
	m.fence(-7.3, -7.6, 13.6, -7.6, m.trim)
	m.cat_on(-7.3, -1.3, -PI / 2, p.level + 0.68)
	# Workshop yard: gravel, wood, tires and a car that will run again one day.
	_paved(-0.6, 5.7, 8.4, 10.6, m.stone.lerp(m.c("wood"), 0.16).darkened(0.08), 0.0)
	m.wood_pile(0.6, 6.6, 0.1)
	m.tires(2.1, 6.4)
	m.tires(2.65, 6.75)
	m.crates(4.3, 6.5, 0.2)
	m.barrel(5.6, 6.5, m.c("accent"))
	m.barrel(6.1, 6.7, m.c("accent2"))
	m.pallet(7.3, 6.7, 0.15, m.c("wood").lightened(0.05))
	p.begin(3.2, 9.0, Vector2(1.3, 2.6), 1.4, 1.2)
	for q in 4: p.brick(Vector3(0.42 if q % 2 else -0.42, 0, 0.7 if q > 1 else -0.7), Vector3(0.26, 0.26, 0.26), m.wood, 0.02)
	p.place = p.place.translated_local(Vector3(0, 0.1, 0))
	m.car(m.c("fabric").lerp(m.c("brick"), 0.3))
	p.end()
	m.shed(7.3, 9.4, 0.0, m.soft(m.c("accent"), 0.3), Vector3(2.4, 1.8, 1.8))
	o.set_yard(8.9, 2.2)
	_paved(8.0, 1.3, 9.8, 3.1, inner, 0.45)
	m.flowers(7.5, 0.3, 7.5, 4.7, 11)
	m.veg_bed(11.4, 1.2, PI / 2)
	m.veg_bed(11.4, 3.6, PI / 2)
	m.tree(11.6, 7.6, 1.2)
	m.tree(-3.4, 8.4, 1.1)
	m.swing_set(-4.2, 11.3, 0.5)
	m.fence(13.6, -7.6, 13.6, 12.6, m.wood)
	m.fence(-7.3, 12.6, 13.6, 12.6, m.wood)
	m.fence(-7.3, 4.7, -7.3, 12.6, m.trim)
	for n in [[-18.6, 11.0, PI / 2, 5.8, 1], [-18.8, 2.0, PI / 2, 6.0, 2], [-18.6, -7.4, PI / 2, 5.6, 1], [-13.0, -18.2, 0.4, 6.0, 1], [-3.4, -18.4, 0.0, 6.2, 1], [5.4, -18.2, 0.0, 5.6, 2], [14.0, -18.6, 0.0, 6.0, 1], [23.0, -18.0, 0.0, 5.6, 1],
			[19.0, -3.0, PI, 5.8, 1], [19.4, 6.6, 0.0, 6.0, 2], [-3.0, 19.0, 0.0, 5.8, 1], [6.0, 19.4, 0.0, 6.2, 1], [15.4, 18.0, 0.3, 5.6, 1]]:
		_neighbor(n[0], n[1], n[2], n[3], n[4])
	for t in [[-14.4, 6.6], [-14.5, -2.8], [-8.6, -14.6], [1.2, -14.6], [9.8, -14.7], [18.6, -14.8], [15.6, 1.8], [16.0, 11.4], [1.6, 15.2], [10.8, 15.4], [-8.0, 16.0], [-14.6, 16.0], [27.0, 2.0], [26.0, 13.0], [-26.0, 7.0], [-26.0, -4.0], [-22.0, -20.0], [0.0, -26.0], [11.0, -26.0], [24.0, -26.0], [2.0, 27.0], [-12.0, 26.0], [16.0, 26.0]]:
		m.tree(t[0], t[1], p.rng.randf_range(0.95, 1.35), "fir" if p.rng.randf() < 0.25 else "round")
	_parked(-12.55, 7.4, PI, "yellow")
	_parked(-12.55, -0.6, PI, "paper", "mini")
	_parked(3.0, -12.75, -PI / 2, "accent2", "van")
	_parked(9.0, -12.75, -PI / 2, "metal")
	m.hydrant(-8.5, 5.3, p.level + 0.08)
	flock = [Vector3(-6.0, 6.4, -4.0), 8.5]


# --- 3: Below the street --------------------------------------------------------------------------

func _basement() -> void:
	p.level = 2.6
	p.far_from = 26.0
	var earth := m.c("soil").lerp(m.c("wood2"), 0.35).lightened(0.06)
	# What is left where the ground is cut away: rock.
	_backdrop()
	p.kind = Paint.SOIL
	p.pad(w / 2.0 - 420.0, d / 2.0 - 420.0, w / 2.0 + 420.0, d / 2.0 + 420.0, -0.33, earth.lerp(m.stone, 0.4).darkened(0.12))
	p.kind = Paint.PLAIN
	var e := 0.16
	var xs := [-60.0, -e, w + e, w + 60.0]
	var zs := [-60.0, -e, d + e, d + 60.0]
	var parts := []
	for i in 9:
		if i == 4:
			parts.append(0)
			continue
		var cx: int = i % 3
		@warning_ignore("integer_division")
		var cz: int = i / 3
		var mid := Vector3((xs[cx] + xs[cx + 1]) / 2.0, -0.33, (zs[cz] + zs[cz + 1]) / 2.0)
		var size := Vector3(xs[cx + 1] - xs[cx], 2.93, zs[cz + 1] - zs[cz])
		p.block = i
		p.begin_at(mid, Vector2(size.x, size.z) / 2.0, 0.0)
		parts.append(p.thing)
		p.kind = Paint.SOIL
		p.place = Transform3D(Basis.IDENTITY, mid)
		p.brick(Vector3.ZERO, size, earth, 0.0)
		p.kind = Paint.LAWN
		p.pad(xs[cx], zs[cz], xs[cx + 1], zs[cz + 1], p.level + 0.004, m.grass)
		p.end()
	var on := func(i: int) -> void:      # The next things stand on this part of the ground and go with it.
		p.block = i
		p.home = parts[i]
		p.thing = parts[i]
	_roots(parts, e)
	# A street on two sides. The shader cuts it where the ground is gone.
	var line := Paint.round_line([Vector2(-50, -4.6), Vector2(16.4, -4.6), Vector2(16.4, 54)], 5.0)
	p.kind = Paint.ROAD
	p.ribbon(line, -2.8, 1.6, p.level + 0.012, m.road)
	p.kind = Paint.PAVE
	p.data = Vector2(0.55, 0)
	p.ribbon(line, 1.6, 2.65, p.level + 0.08, inner, 0.08)
	p.ribbon(line, -3.85, -2.8, p.level + 0.08, inner, 0.08)
	p.data = Vector2.ZERO
	p.kind = Paint.PLAIN
	for s in [[1.0, 1.6], [-1.0, 2.8]]:
		for back in [false, true]: walks.append(Traffic.Way.new(line, s[0] * (s[1] + (0.32 if back == (s[0] < 0.0) else 0.72)), p.level + 0.08, back))
	lanes = [Traffic.Way.new(line, 0.74, p.level + 0.012, false), Traffic.Way.new(line, -0.78, p.level + 0.012, true)]
	lanes[0].halt = lanes[0].near(11.6, -3.8)
	bikes = [Traffic.Way.new(line, 1.46, p.level + 0.015, false)]
	for l in [[-9.0, -2.86, PI, 0], [-1.8, -7.54, 0.0, 0], [4.4, -2.86, PI, 1], [11.4, -7.54, 0.0, 2], [14.66, 3.6, PI / 2, 5], [19.34, 9.0, -PI / 2, 8], [14.66, 14.0, PI / 2, 8]]:
		on.call(l[3])
		m.street_lamp(l[0], l[1], l[2], p.level + 0.08)
	for h in [[-14.0, -11.8, 0.0, 5.8, 1, 0], [-5.4, -12.0, 0.0, 6.0, 2, 0], [4.4, -11.8, 0.0, 6.2, 1, 1], [14.6, -12.2, 0.0, 6.0, 2, 2], [23.6, -11.0, -0.5, 6.0, 1, 2], [24.4, 3.0, -PI / 2, 5.4, 1, 5], [24.2, 11.6, -PI / 2, 5.8, 2, 8], [24.4, 20.5, -PI / 2, 5.6, 1, 8], [4.6, 17.6, 0.0, 6.0, 1, 7], [-6.0, 18.4, 0.2, 5.8, 1, 6], [-14.2, 9.6, PI / 2, 5.6, 1, 6], [-18.0, 2.9, PI / 2, 5.4, 1, 3]]:
		on.call(h[5])
		_neighbor(h[0], h[1], h[2], h[3], h[4])
	# North: a railing above our wall, then the street and houses on the other side.
	on.call(1)
	_rail(0.1, -0.55, w - 0.1, -0.55)
	m.flowers(0.6, -1.2, 3.6, -1.2, 7)
	m.flowers(5.4, -1.2, 8.4, -1.2, 7)
	_parked(2.0, -6.75, -PI / 2, "accent2")
	# West: the house whose basement this is.
	on.call(3)
	var spots := m.house(-4.7, 3.0, 0.0, {"w": 5.6, "d": 5.2, "h": 2.6, "roof": 1.8, "wall": m.walls[3], "top": m.roofs[1], "doors": [1], "smoke": true, "door": m.c("accent")})
	o.set_roof(spots, p.things.size())
	_paved(-1.0, 2.5, -0.35, 3.5, inner, 0.4)
	m.bush(-0.9, 0.7, 0.8, "yellow")
	m.bush(-0.9, 5.4, 0.8, "accent")
	# South-west: a small square with a bench and a tree.
	on.call(6)
	_paved(-4.6, 7.0, -0.4, 10.4, inner, 0.5)
	m.bench(-2.4, 7.5, 0.0)
	m.flowers(-4.4, 6.7, -0.6, 6.7, 11)
	m.hydrant(-0.8, 9.9)
	# North-east: a bus stop and a free spot.
	on.call(2)
	m.bus_stop(11.8, -1.0, PI, p.level + 0.02)
	m.bin(13.2, -0.9, PI, m.c("accent2").darkened(0.2))
	_parked(11.2, -6.75, -PI / 2, "paper", "mini")
	_paved(9.4, -1.8, 11.0, -0.3, inner, 0.4)
	o.set_yard(10.2, -1.05)
	on.call(0)
	_parked(-6.4, -6.75, -PI / 2, "brick")
	# South and east: a park with a path that ends at the street.
	var path := Paint.round_line([Vector2(-44, 8.7), Vector2(14.2, 8.7), Vector2(14.2, 48)], 1.2)
	walks.append(Traffic.Way.new(path, 0.0, p.level + 0.03, false))
	walks.append(Traffic.Way.new(path, -0.4, p.level + 0.03, true))
	p.home = 0
	p.end()
	_paved(-50.0, 8.1, 13.75, 9.3, inner.darkened(0.05), 0.0, 0.014)
	on.call(7)
	m.bench(3.0, 7.6, 0.0)
	m.pond(7.2, 12.0, 1.4, 0.9)
	m.flowers(0.3, 6.7, 8.6, 6.7, 16)
	m.swing_set(4.2, 11.4, 0.3)
	m.slide(5.6, 14.6, 2.6)
	on.call(8)
	_parked(18.65, 8.6, 0.0, "yellow")
	for t in [[1.0, 11.2, 7], [8.0, 14.6, 7], [2.6, 14.0, 7], [11.4, 11.4, 8], [11.9, 7.0, 8], [12.6, 16.6, 8], [-3.9, 8.8, 6], [-1.1, 11.6, 6], [-7.6, 12.4, 6], [-10.0, 7.2, 6], [-1.4, 15.0, 6], [-9.6, 0.6, 3], [-10.4, 4.4, 3], [13.0, 3.4, 5], [-3.2, -9.2, 0], [-10.6, -9.4, 0], [10.4, -9.3, 2], [8.2, -9.6, 1], [0.6, -9.5, 1], [20.2, -8.6, 2], [20.6, 7.0, 8], [20.6, 16.0, 8], [-1.6, -1.1, 0], [-6.5, -1.3, 0], [3.0, -19.0, 1], [-12.0, -20.0, 0], [16.0, -21.0, 2], [28.0, 7.5, 8], [5.0, 25.0, 7], [-12.0, 22.0, 6]]:
		on.call(t[2])
		m.tree(t[0], t[1], p.rng.randf_range(0.9, 1.25), "fir" if p.rng.randf() < 0.2 else "round")
	p.block = -1
	p.home = 0
	p.end()
	flock = [Vector3(2.0, 7.4, -5.0), 8.0]

func _rail(x0: float, z0: float, x1: float, z1: float) -> void:
	var len := Vector2(x0, z0).distance_to(Vector2(x1, z1))
	p.stand((x0 + x1) / 2.0, (z0 + z1) / 2.0, -(Vector2(x1, z1) - Vector2(x0, z0)).angle())
	for y in [0.3, 0.62]: p.bar(Vector3(0, y, 0), Vector3(len, 0.045, 0.045), m.c("metal2"))
	var count := int(len / 1.1)
	for i in count + 1: p.bar(Vector3(i * len / count - len / 2.0, 0, 0), Vector3(0.05, 0.66, 0.05), m.c("metal2").darkened(0.1))

## Roots, pipes and old things that stick out of the earth where it is cut.
func _roots(parts: Array, e: float) -> void:
	# Each corner has two walls of earth: [part, along x or z, fixed coordinate, start, direction, facing].
	for f in [[2, 0, -e, w + e, 1.0, 1.0], [6, 1, -e, d + e, 1.0, 1.0], [0, 0, -e, -e, -1.0, 1.0], [0, 1, -e, -e, -1.0, 1.0], [8, 0, d + e, w + e, 1.0, -1.0], [8, 1, w + e, d + e, 1.0, -1.0], [2, 1, w + e, -e, -1.0, -1.0], [6, 0, d + e, -e, -1.0, -1.0]]:
		p.thing = parts[f[0]]
		p.foot = p.things[parts[f[0]] - 1].at
		# Local space: x runs along the wall away from the room, z points out of the earth.
		var basis := Basis(Vector3(f[4], 0, 0), Vector3.UP, Vector3(0, 0, f[5])) if f[1] == 0 else Basis(Vector3(0, 0, f[4]), Vector3.UP, Vector3(f[5], 0, 0))
		p.place = Transform3D(basis, Vector3(f[3], 0, f[2]) if f[1] == 0 else Vector3(f[2], 0, f[3]))
		if basis.determinant() < 0.0: p.place = p.place * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		var s := 1.0 if basis.determinant() > 0.0 else -1.0
		for i in 9:
			var x := 0.5 + i * 1.35 + 0.4 * sin(i * 2.7)
			var long := 0.45 + 0.35 * absf(sin(i * 4.1))
			var top := Vector3(s * x, 2.45, 0.01)
			var mid := top + Vector3(s * 0.12 * sin(i * 3.3), -long * 0.5, 0.04)
			p.limb(top, mid, 0.035, 0.022, m.bark)
			p.limb(mid, mid + Vector3(s * 0.16 * cos(i * 2.0), -long * 0.5, 0.0), 0.022, 0.006, m.bark)
			p.limb(mid, mid + Vector3(-s * 0.2, -long * 0.3, 0.0), 0.016, 0.005, m.bark)
		var pipe := m.c("accent").lerp(m.c("metal"), 0.3).darkened(0.1)
		p.beam(Vector3(s * 0.05, 1.18, 0.03), Vector3(s * 26.0, 1.18, 0.03), 0.17, pipe)
		for i in 9: p.brick(Vector3(s * (1.6 + i * 2.6), 1.07, 0.03), Vector3(0.14, 0.23, 0.23), m.c("metal2"), 0.02)
		p.beam(Vector3(s * 0.05, 0.86, 0.02), Vector3(s * 26.0, 0.86, 0.02), 0.09, m.c("fabric").lerp(m.c("metal"), 0.3))
		# A shell from an old sea.
		var shell := []
		for i in 20: shell.append(Vector3(s * (3.3 + cos(i * 0.62) * 0.02 * i), 0.28 + sin(i * 0.62) * 0.02 * i, 0.02))
		p.wire(shell, 0.045, m.c("paper").darkened(0.12))
		for i in 6: p.puff_at(Vector3(s * (1.0 + i * 2.1 + 0.5 * sin(i * 5.0)), 0.05 + 0.3 * absf(sin(i * 2.2)), 0.0), Vector3(0.2, 0.14, 0.09) * (1.0 + 0.3 * sin(i * 3.0)), m.stone.darkened(0.08 * (i % 3)), 2.5)
	p.end()


# --- 4: High above the city -----------------------------------------------------------------------

func _office() -> void:
	var low := -15.0
	p.level = low
	p.far_from = 34.0
	reach = Vector2(24.0, 60.0)
	depth = Vector3(-2.0, -17.0, 0.3)
	o.traffic.scale_all = 0.42
	_ground(m.stone.darkened(0.12), low)
	_our_tower(low)
	# Streets around square blocks. All of them have two lanes and lights at the crossings.
	var gx := [-34.0, -21.0, -8.0, 15.0, 28.0, 41.0]
	var gz := [-34.0, -21.0, -8.0, 11.0, 24.0, 37.0]
	for i in 6:
		_avenue(Vector2(-58, gz[i]), Vector2(68, gz[i]), gx, 0)
		_avenue(Vector2(gx[i], -58), Vector2(gx[i], 66), gz, 1)
	var tones := [m.c("paper"), m.c("wall"), m.c("concrete"), m.c("accent2").lerp(m.stone, 0.45), m.c("brick").lerp(m.stone, 0.35), m.c("fabric").lerp(m.stone, 0.45), m.c("wall2"), m.c("metal").lerp(m.stone, 0.3)]
	var edges_x := [-60.0, -47.0] + gx + [54.0, 67.0]
	var edges_z := [-60.0, -47.0] + gz + [50.0, 63.0]
	for i in edges_x.size() - 1:
		for j in edges_z.size() - 1:
			var x0: float = edges_x[i] + 1.25
			var x1: float = edges_x[i + 1] - 1.25
			var z0: float = edges_z[j] + 1.25
			var z1: float = edges_z[j + 1] - 1.25
			var cx := (x0 + x1) / 2.0
			var cz := (z0 + z1) / 2.0
			if x0 < w and x1 > 0.0 and z0 < d and z1 > 0.0: continue      # That is us.
			if Vector2(cx - w / 2.0, cz - d / 2.0).length() > 62.0: continue
			_paved(x0, z0, x1, z1, inner, 0.0, 0.05)
			if (i == 3 and j == 2) or (i == 6 and j == 6):
				_park(x0, z0, x1, z1)
				continue
			var near := Vector2(cx - w / 2.0, cz - d / 2.0).length() < 36.0
			var nx := 2 if x1 - x0 < 14.0 else 4
			var nz := 2 if z1 - z0 < 14.0 else 3
			for a in nx:
				for b in nz:
					if p.rng.randf() < 0.1: continue
					var bw := (x1 - x0) / nx
					var bd := (z1 - z0) / nz
					var high := p.rng.randf_range(3.0, 9.5)
					# A few really tall ones, but none right next to us.
					if p.rng.randf() < 0.2: high = p.rng.randf_range(11.0, 19.0)
					var x := x0 + (a + 0.5) * bw
					var z := z0 + (b + 0.5) * bd
					if x > -10.0 and x < w + 6.0 and z > -10.0 and z < d + 6.0: high = minf(high, 8.0)
					m.tower(x, z, bw * p.rng.randf_range(0.72, 0.9), bd * p.rng.randf_range(0.72, 0.9), high, (p.pick(tones) as Color).darkened(p.rng.randf_range(0.0, 0.14)), low + 0.05, p.rng.randf_range(0.5, 0.75), near and high > 13.0)
	for i in 9:
		p.smokes.append([Vector3(p.rng.randf_range(-30, 40), p.rng.randf_range(-6.5, -2.5), p.rng.randf_range(-34, 34)), p.rng.randf_range(6.0, 10.0), 0.0, 70.0])
	flock = [Vector3(-3.0, 3.6, -5.0), 9.0]

func _avenue(a: Vector2, b: Vector2, crossings: Array, group: int) -> void:
	var line := PackedVector2Array([a, b])
	p.kind = Paint.ROAD
	p.ribbon(line, -0.95, 0.95, p.level + (0.02 if group == 0 else 0.026), m.road)
	p.kind = Paint.PLAIN
	# Nobody would see the cars in the haze far away.
	if minf(absf(a.x - w / 2.0) if group else 99.0, absf(a.y - d / 2.0) if not group else 99.0) > 30.0: return
	if o.quality == "low" and group == 1: return
	for back in [false, true]:
		var way := Traffic.Way.new(line, -0.42 if back else 0.42, p.level + 0.03, back)
		for c: float in crossings:
			var s := way.near(c, a.y) if group == 0 else way.near(a.x, c)
			if s > 2.0 and s < way.total - 2.0: way.stops.append([s - 1.15, group])
		lanes.append(way)

func _park(x0: float, z0: float, x1: float, z1: float) -> void:
	p.kind = Paint.LAWN
	p.pad(x0 + 0.25, z0 + 0.25, x1 - 0.25, z1 - 0.25, p.level + 0.09, m.grass)
	p.kind = Paint.PLAIN
	p.stand(0, 0)
	var mid := Vector2((x0 + x1) / 2.0, (z0 + z1) / 2.0)
	p.ribbon(PackedVector2Array([Vector2(x0, z0), mid, Vector2(x1, z1)]), -0.25, 0.25, p.level + 0.11, inner.lightened(0.05))
	p.ribbon(PackedVector2Array([Vector2(x1, z0), mid, Vector2(x0, z1)]), -0.25, 0.25, p.level + 0.115, inner.lightened(0.05))
	p.stand(mid.x, mid.y - 2.4)
	p.kind = Paint.WATER
	p.disc(Vector3(0, 0.13, 0), 1.9, 1.1, m.c("accent2").lerp(Color("#4f8fa8"), 0.5))
	p.end()
	p.rough = true
	p.kind = Paint.LEAF
	for i in 34:
		var x := p.rng.randf_range(x0 + 0.6, x1 - 0.6)
		var z := p.rng.randf_range(z0 + 0.6, z1 - 0.6)
		if Vector2(x - mid.x, z - mid.y + 2.4).length() < 2.2: continue
		var s := p.rng.randf_range(0.32, 0.6)
		p.stand(x, z)
		p.puff_at(Vector3(0, s * 1.1, 0), Vector3(s, s * 1.15, s), p.pick(m.greens))
	p.rough = false
	p.end()

## The building under and behind the room. Floors get lower on the way down, which makes it look higher.
func _our_tower(low: float) -> void:
	var x0 := -4.8
	var z0 := -4.8
	var x1 := w + 0.34
	var z1 := d + 0.34
	var mid := Vector3((x0 + x1) / 2.0, 0, (z0 + z1) / 2.0)
	var wall := m.c("wall").lerp(m.stone, 0.25)
	var band := m.c("trim").darkened(0.1)
	var y := -0.34
	var highs := [2.5, 2.3, 2.1, 1.9, 1.7, 1.5, 1.4, 1.26]
	for f in highs.size():
		var h: float = highs[f]
		y -= h
		p.stand(0, 0, 0, 0)
		p.bar(Vector3(mid.x, y, mid.z), Vector3(x1 - x0 - 0.12, h, z1 - z0 - 0.12), wall)
		p.brick(Vector3(mid.x, y + h - 0.16, mid.z), Vector3(x1 - x0 + 0.1, 0.16, z1 - z0 + 0.1), band, 0.03)
		for side in 4:
			var len := (x1 - x0) if side % 2 == 0 else (z1 - z0)
			var out := ((z1 - z0) if side % 2 == 0 else (x1 - x0)) / 2.0 - 0.06
			p.place = Transform3D(Basis(Vector3.UP, side * PI / 2), mid + Basis(Vector3.UP, side * PI / 2) * Vector3(0, 0, out))
			var count := int(len / 1.32)
			for i in count:
				p.kind = Paint.GLASS
				p.data = Vector2(p.rng.randf() * 1.6, p.rng.randf())
				p.pane(Vector3((i - (count - 1) / 2.0) * len / count, y + h * 0.2, 0.012), Vector2(len / count * 0.8, h * 0.6), Color("#6b8794"))
			p.kind = Paint.PLAIN
			for i in count + 1: p.bar(Vector3((i - count / 2.0) * len / count, y, 0.03), Vector3(0.12, h, 0.08), wall.lightened(0.05))
	p.end()
	# The rest of our floor. Its roof hides on the side of the camera, then its carpets and desks can be seen.
	p.stand(0, 0, 0, 0)
	p.bar(Vector3(mid.x, -0.34, mid.z), Vector3(x1 - x0, 0.3, z1 - z0), band)
	for r in [[x0, z0, x1, -0.3], [x0, -0.3, -0.3, z1]]:
		p.kind = Paint.PAVE
		p.data = Vector2(1.0, 0)
		p.pad(r[0] + 0.2, r[1] + 0.2, r[2] - 0.2, r[3] - 0.2, -0.03, m.c("accent2").lerp(m.stone, 0.55))
		p.data = Vector2.ZERO
		p.kind = Paint.PLAIN
	for i in 5: _desk(-1.2 + i * 2.7, -2.7, 0.0)
	for i in 2: _desk(-2.7, 1.8 + i * 2.9, PI / 2)
	var top := 2.72
	var parts := [[(x0 + x1) / 2.0, (z0 - 0.18) / 2.0, x1 - x0, -0.18 - z0], [(x0 - 0.18) / 2.0, (z1 - 0.18) / 2.0, -0.18 - x0, z1 + 0.18]]
	for i in 2:
		var r: Array = parts[i]
		p.begin(r[0], r[1], Vector2(r[2], r[3]), top + 0.4, 0.0, -0.03)
		var thing := p.thing
		p.brick(Vector3.ZERO, Vector3(r[2], top, r[3]), wall, 0.03)
		p.brick(Vector3(0, top, 0), Vector3(r[2] + 0.1, 0.16, r[3] + 0.1), band, 0.03)
		p.kind = Paint.PAVE
		p.pad(r[0] - r[2] / 2.0 + 0.15, r[1] - r[3] / 2.0 + 0.15, r[0] + r[2] / 2.0 - 0.15, r[1] + r[3] / 2.0 - 0.15, top + 0.145, m.stone.darkened(0.06))
		p.kind = Paint.PLAIN
		for side in ([1, 2, 3] if i == 0 else [0, 3]):
			var len: float = r[2] if side % 2 == 0 else r[3]
			var out: float = (r[3] if side % 2 == 0 else r[2]) / 2.0
			p.place = Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(r[0], 0, r[1]) + Basis(Vector3.UP, side * PI / 2) * Vector3(0, 0, out))
			var count := int(len / 1.32)
			for n in count:
				p.kind = Paint.GLASS
				p.data = Vector2(p.rng.randf() * 1.3, p.rng.randf())
				p.pane(Vector3((n - (count - 1) / 2.0) * len / count, 0.55, 0.012), Vector2(len / count * 0.8, 1.6), Color("#6b8794"))
			p.kind = Paint.PLAIN
		# On the roof: machines on the north side, a garden with a view on the west side.
		var y0 := top + 0.12
		if i == 0:
			for n in 3: m.roof_unit(1.6 + n * 1.25, -3.9, y0, 1.0)
			p.place = Transform3D(Basis.IDENTITY, Vector3(10.2, y0, -3.7))
			p.bar(Vector3.ZERO, Vector3(0.07, 2.2, 0.07), m.dark)
			for n in 3: p.bar(Vector3(0, 1.1 + n * 0.4, 0), Vector3(0.8 - n * 0.2, 0.03, 0.03), m.dark)
			p.kind = Paint.LAMP
			p.puff_at(Vector3(0, 2.25, 0), Vector3.ONE * 0.07, m.c("accent"))
			p.kind = Paint.PLAIN
			p.drum(Vector3(-1.3, 0, 0.2), 0.05, 0.05, 0.5, m.dark, Vector3.ZERO, 8)
			p.drum(Vector3(-1.3, 0.55, 0.2), 0.12, 0.5, 0.22, m.c("plastic").darkened(0.08), Vector3(0.9, 0.5, 0), 16)
			var spots: Array[Transform3D] = []
			for n in 8: spots.append(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0.4 + (n % 4) * 1.25, y0 + 0.03, -2.35 + 0.95 * floorf(n / 4.0))))
			o.set_roof(spots, thing)
		else:
			p.kind = Paint.LAWN
			p.pad(-4.2, 0.6, -1.0, 6.6, y0 + 0.04, m.grass)
			p.kind = Paint.PLAIN
			p.place = Transform3D(Basis.IDENTITY, Vector3(0, y0, 0))
			for n in 7:
				p.kind = Paint.LEAF
				p.puff_at(Vector3(-4.35 + 0.1 * (n % 2), 0.25, 0.7 + n * 0.98), Vector3(0.4, 0.42, 0.42), p.pick(m.greens))
			p.limb(Vector3(-1.7, 0, 5.4), Vector3(-1.7, 0.8, 5.4), 0.07, 0.05, m.bark)
			p.puff_at(Vector3(-1.7, 1.15, 5.4), Vector3(0.62, 0.55, 0.62), p.pick(m.greens))
			p.kind = Paint.PLAIN
			for n in 3: p.brick(Vector3(-2.4, 0, 1.6 + n * 1.2), Vector3(1.1, 0.24, 0.42), m.wood, 0.04)
			for n in 9: p.bar(Vector3(-0.28, 0, 0.3 + n * 0.8), Vector3(0.05, 0.42, 0.05), m.dark)
			p.bar(Vector3(-0.28, 0.4, 3.5), Vector3(0.06, 0.05, 6.5), m.dark)
		p.end()
	# A free spot on the roof garden.
	p.begin(-3.1, -2.2, Vector2(1.3, 1.3), 2.2, 0.0, top + 0.12)
	o._yard_spot = p.place
	o._yard_thing = p.thing
	p.end()

func _desk(x: float, z: float, turn: float) -> void:
	p.stand(x, z, turn, -0.03)
	p.brick(Vector3(0, 0.36, 0), Vector3(1.5, 0.06, 0.7), m.wood, 0.02)
	for s: float in [-0.68, 0.68]: p.bar(Vector3(s, 0, 0), Vector3(0.05, 0.36, 0.6), m.trim)
	p.brick(Vector3(0, 0.44, -0.12), Vector3(0.55, 0.34, 0.04), m.dark, 0.02)
	p.brick(Vector3(0, 0, 0.62), Vector3(0.4, 0.42, 0.4), m.c("accent"), 0.06)
	p.end()


# --- 5: Loading yard, halls and a railway ---------------------------------------------------------

func _warehouse() -> void:
	reach = Vector2(20.0, 44.0)
	p.far_from = 26.0
	var asphalt := m.road.lerp(m.stone, 0.35)
	_ground(m.grass.lerp(m.stone, 0.12))
	_paved(-15.0, -3.0, 20.6, 17.0, asphalt.lightened(0.05), 0.0)
	# Road on the west and south side.
	var line := Paint.round_line([Vector2(-18.0, -60), Vector2(-18.0, 20.6), Vector2(70, 20.6)], 6.0)
	_street(line, 1.7, 1.7, {"shift": 5.0, "lamps": 10.0, "sides": [-1.0]})
	bikes = [Traffic.Way.new(line, 1.5, p.level + 0.015, false)]
	# Railway right behind our back wall, on its own bed of gravel.
	p.kind = Paint.PAVE
	p.pad(-75.0, -6.6, 90.0, -3.4, p.level + 0.03, m.stone.darkened(0.2).lerp(m.c("wood2"), 0.15))
	p.kind = Paint.PLAIN
	p.stand(0, 0)
	for i in 150: p.bar(Vector3(-52.0 + i * 0.8, 0.02, -5.0), Vector3(0.22, 0.07, 1.7), m.c("wood2").darkened(0.15))
	for z in [-5.5, -4.5]: p.bar(Vector3(7.0, 0.06, z), Vector3(130.0, 0.1, 0.07), m.c("metal").lightened(0.05))
	p.end()
	p.begin_at(Vector3(7.0, p.level, -5.0), Vector2(60.0, 0.75), 2.1)
	train = Traffic.Way.new(PackedVector2Array([Vector2(-85, -5.0), Vector2(95, -5.0)]), 0.0, p.level + 0.14, false)
	train.hides = p.thing
	p.end()
	for x in [-9.0, 6.0, 21.0]: _signal(x, -3.15)
	# Dock 1: a trailer stands at the gate of the west wall.
	for z in [5.1, 8.35]: p.begin(-0.55, z, Vector2(0.5, 0.35), 0.7); p.brick(Vector3.ZERO, Vector3(0.5, 0.7, 0.3), m.c("yellow"), 0.05); p.end()
	p.begin(-3.0, 6.7, Vector2(1.5, 5.0), 2.3, -PI / 2, p.level + 0.02)
	m.lorry(m.c("plastic").darkened(0.06), m.c("accent").darkened(0.05))
	p.end()
	for i in 4: _mark(-1.0 - i * 2.1, 5.1, 1.4, 0.08)
	for i in 4: _mark(-1.0 - i * 2.1, 8.4, 1.4, 0.08)
	m.pallet(-1.3, 9.6, 0.1, m.c("wood"))
	m.pallet(-2.7, 9.8, -0.1, m.c("paper").darkened(0.15))
	m.pallet(-4.0, 9.5, 0.2)
	# Containers, stacked by color.
	var boxes := [m.c("accent"), m.c("accent2"), m.c("yellow").darkened(0.08), m.c("fabric"), m.c("brick"), m.c("metal")]
	for q in [[-3.0, 0.4, 0, 1], [-4.7, 0.4, 0, 2], [-6.4, 0.4, 0, 1], [-10.6, 0.8, 0, 2], [-12.3, 0.8, 0, 2]]:
		p.begin(q[0], q[1], Vector2(1.6, 3.7), 1.45 * q[3])
		for s in q[3]: m.container(q[0], q[1], 0.0, m.soft(boxes[(int(absf(q[0])) + s * 2) % 6], 0.12), s)
		p.end()
	for q in [[-11.0, 12.6, 2], [-11.0, 14.3, 1]]:
		p.begin(q[0], q[1], Vector2(3.7, 1.6), 1.45 * q[2])
		for s in q[2]: m.container(q[0], q[1], PI / 2, m.soft(boxes[(int(q[1]) + s) % 6], 0.12), s)
		p.end()
	_parked(-8.6, 13.4, 0.3, "paper", "van")
	m.gate_hut(-13.4, 3.6, -PI / 2)
	_mark(-14.0, 6.8, 0.12, 4.4)
	# The forklift carries pallets from the containers to the dock, all day long.
	var loop := Paint.round_line([Vector2(-9.0, 10.8), Vector2(-12.0, 10.8), Vector2(-12.0, 3.4), Vector2(-6.9, 3.4), Vector2(-6.9, 10.8), Vector2(-9.0, 10.8)], 1.4)
	yard_truck = Traffic.Way.new(loop, 0.0, p.level + 0.02, false)
	walks.append(Traffic.Way.new(Paint.round_line([Vector2(4.0, 11.6), Vector2(17.6, 11.6), Vector2(17.6, -1.6), Vector2(18.9, -1.6), Vector2(18.9, 13.0), Vector2(-5.0, 13.0), Vector2(-5.0, 11.6), Vector2(4.0, 11.6)], 0.6), 0.0, p.level + 0.02, false))
	# South and east: parking and fence.
	for i in 6: _mark(1.4 + i * 2.0, 14.6, 0.08, 2.6)
	_parked(2.4, 14.6, PI, "yellow")
	_parked(6.4, 14.6, 0.0, "accent2", "mini")
	_parked(8.4, 14.6, PI, "brick")
	m.barrel(15.2, 1.0, m.c("accent"))
	m.barrel(15.7, 1.3, m.c("accent2"))
	m.barrel(15.3, 1.6, m.c("yellow"))
	m.crates(15.6, 7.6, 0.3)
	o.set_yard(16.2, 4.4)
	_paved(15.2, 3.4, 17.2, 5.4, inner, 0.5, 0.03)
	for f in [[20.4, -2.8, 20.4, 16.8], [-14.8, 16.8, 20.4, 16.8], [-14.8, -2.8, -14.8, 4.4], [-14.8, 9.2, -14.8, 16.8]]: m.wire_fence(f[0], f[1], f[2], f[3])
	# Our second hall on the other side of the tracks, and the neighbors.
	m.hall(5.2, -11.0, 0.0, {"w": 17.0, "d": 7.0, "h": 3.4, "wall": m.c("fabric2").lerp(m.stone, 0.25), "stripe": m.c("accent2"), "gates": 5, "windows": [1, 3]})
	var own := p.things.size()
	var spots: Array[Transform3D] = []
	for i in 12: spots.append(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(1.6 + (i % 6) * 1.35, p.level + 3.48, -9.0 - 1.0 * floorf(i / 6.0))))
	o.set_roof(spots, own)
	p.thing = own
	p.foot = p.things[own - 1].at
	for i in 3: m.roof_unit(-1.6 + i * 1.5, -12.8, p.level + 3.45, 1.2)
	m.roof_unit(11.6, -9.6, p.level + 3.45, 1.3)
	p.end()
	m.hall(22.6, -11.4, 0.0, {"w": 11.0, "d": 7.4, "h": 3.2, "wall": m.c("brick").lerp(m.stone, 0.3), "stripe": m.trim, "saw": 4, "gates": 2, "windows": [3]})
	m.hall(-26.6, 3.0, PI / 2, {"w": 13.0, "d": 8.0, "h": 3.6, "wall": m.c("fabric").lerp(m.stone, 0.45), "stripe": m.c("yellow"), "saw": 4, "gates": 3})
	m.hall(-27.0, 19.0, PI / 2, {"w": 11.0, "d": 7.0, "h": 3.0, "wall": m.c("wall"), "stripe": m.c("accent"), "gates": 3})
	m.hall(-10.6, -13.0, 0.0, {"w": 9.0, "d": 8.0, "h": 3.0, "wall": m.c("wall2"), "stripe": m.c("accent"), "saw": 3, "gates": 2})
	m.hall(4.0, 28.6, PI, {"w": 15.0, "d": 7.0, "h": 3.2, "wall": m.c("concrete").lightened(0.1), "stripe": m.c("accent2"), "saw": 5, "gates": 4})
	m.hall(23.0, 28.8, PI, {"w": 11.0, "d": 7.0, "h": 3.6, "wall": m.c("wall"), "stripe": m.c("brick"), "gates": 3})
	m.hall(30.0, 6.0, -PI / 2, {"w": 14.0, "d": 8.0, "h": 3.4, "wall": m.c("accent2").lerp(m.stone, 0.5), "stripe": m.trim, "gates": 4, "saw": 4})
	for x in [[-14.0, -21.0, 7.5], [-10.6, -21.8, 9.0], [32.0, -19.0, 8.0]]: m.smokestack(x[0], x[1], x[2])
	for x in [[24.0, -3.0], [26.0, -3.2]]: m.silo(x[0], x[1], 3.6, m.c("plastic").darkened(0.12))
	_crane(15.6, -20.5)
	for t in [[23.4, 12.0], [22.6, 16.4], [-21.4, 11.4], [-21.6, -6.8], [-16.0, 26.4], [-6.0, 24.2], [14.0, 24.4], [32.6, 17.0], [-17.4, -11.0], [14.8, -7.7], [-3.8, -8.0], [28.6, -5.4], [-33.0, 11.0], [12.6, 34.0], [-6.0, 34.0]]:
		m.tree(t[0], t[1], p.rng.randf_range(1.0, 1.4), "fir" if p.rng.randf() < 0.3 else "round")
	flock = [Vector3(1.0, 6.5, -7.0), 11.0]

func _mark(x: float, z: float, a: float, b: float) -> void:
	p.kind = Paint.PAVE
	p.pad(x - a / 2.0, z - b / 2.0, x + a / 2.0, z + b / 2.0, p.level + 0.026, m.c("yellow").darkened(0.05))
	p.kind = Paint.PLAIN

func _signal(x: float, z: float) -> void:
	p.begin(x, z, Vector2(0.3, 0.3), 2.2)
	p.bar(Vector3.ZERO, Vector3(0.07, 1.9, 0.07), m.dark)
	p.brick(Vector3(0, 1.6, 0.02), Vector3(0.24, 0.56, 0.12), m.dark, 0.04)
	p.kind = Paint.LAMP
	p.puff_at(Vector3(0, 1.98, 0.09), Vector3(0.07, 0.07, 0.03), Color("#e0503c"))
	p.end()

## A tower crane that turns slowly.
func _crane(x: float, z: float) -> void:
	var tone := m.c("yellow").darkened(0.08)
	var high := 8.2
	p.begin(x, z, Vector2(1.2, 1.2), high + 1.4)
	p.brick(Vector3.ZERO, Vector3(1.5, 0.35, 1.5), m.stone, 0.03)
	for q in 4: p.bar(Vector3(0.28 if q % 2 else -0.28, 0.3, 0.28 if q > 1 else -0.28), Vector3(0.07, high - 0.3, 0.07), tone)
	for i in 13:
		var a := 0.28 if i % 2 else -0.28
		for s: float in [-0.28, 0.28]:
			p.beam(Vector3(a, 0.35 + i * 0.6, s), Vector3(-a, 0.95 + i * 0.6, s), 0.035, tone)
			p.beam(Vector3(s, 0.35 + i * 0.6, a), Vector3(s, 0.95 + i * 0.6, -a), 0.035, tone)
	var thing := p.thing
	p.end()
	var brush := Paint.new()
	brush.brick(Vector3(0, 0, 0), Vector3(0.75, 0.6, 0.75), tone, 0.05)
	brush.bar(Vector3(0, 0.6, 0), Vector3(0.1, 1.2, 0.1), tone)
	for y in [0.35, 0.68]: brush.bar(Vector3(0, y, 1.6), Vector3(0.06, 0.06, 8.4), tone)
	for i in 14: brush.beam(Vector3(0, 0.38, -2.4 + i * 0.6), Vector3(0, 0.7, -2.1 + i * 0.6), 0.03, tone)
	brush.beam(Vector3(0, 1.75, 0), Vector3(0, 0.74, 5.6), 0.025, m.dark)
	brush.beam(Vector3(0, 1.75, 0), Vector3(0, 0.74, -2.4), 0.025, m.dark)
	brush.brick(Vector3(0, -0.2, -2.3), Vector3(0.55, 0.6, 0.6), m.stone, 0.04)
	brush.beam(Vector3(0, 0.35, 4.4), Vector3(0, -2.6, 4.4), 0.022, m.dark)
	brush.brick(Vector3(0, -3.2, 4.4), Vector3(0.9, 0.6, 0.9), m.wood, 0.03)
	brush.kind = Paint.LAMP
	brush.puff_at(Vector3(0, 1.85, 0), Vector3.ONE * 0.08, Color("#e0503c"))
	o.add_spin(brush.mesh(), Transform3D(Basis(Vector3.UP, 2.2), Vector3(x, p.level + high, z)), thing, 0.05, Vector3.UP)


# --- 6: At the edge of the city -------------------------------------------------------------------

func _datacenter() -> void:
	reach = Vector2(24.0, 52.0)
	p.far_from = 30.0
	_ground(m.grass)
	# Fields in the south and east.
	var crops := [m.c("yellow").lerp(m.grass, 0.45), m.c("leaf").lerp(m.grass, 0.4), m.c("wood").lerp(m.grass, 0.45), m.c("leaf").lightened(0.12), m.c("yellow").lerp(m.c("wood"), 0.4).lerp(m.grass, 0.25)]
	if m.season == "winter": crops = [m.c("soil").lerp(m.grass, 0.5), m.grass.darkened(0.08), m.c("wood2").lerp(m.grass, 0.5)]
	var n := 0
	for f in [[24.6, 3.0, 40.0, 15.0], [24.6, 15.6, 40.0, 32.0], [6.0, 19.0, 23.8, 34.0], [-12.0, 19.0, 5.2, 34.0], [-32.0, 18.0, -12.8, 34.0], [40.6, 0.0, 58.0, 22.0], [-12.0, 34.8, 24.0, 50.0]]:
		p.kind = Paint.FIELD
		p.data = Vector2(n % 2, 0)
		p.pad(f[0], f[1], f[2], f[3], p.level + 0.02, crops[n % crops.size()])
		n += 1
	p.data = Vector2.ZERO
	p.kind = Paint.PLAIN
	# Forecourt.
	_paved(-1.6, -8.2, 20.8, 12.8, inner.darkened(0.06), 1.4)
	_paved(18.3, 13.0, 20.4, 16.0, m.road, 0.0)
	# The highway behind the building, and a quiet road in the south.
	var far := PackedVector2Array([Vector2(-75, -12.4), Vector2(-20, -12.4), Vector2(34, -12.4), Vector2(95, -12.4)])
	p.kind = Paint.ROAD
	p.ribbon(far, -3.6, -0.35, p.level + 0.014, m.road)
	p.ribbon(far, 0.35, 3.6, p.level + 0.014, m.road)
	p.kind = Paint.LEAF
	p.stand(0, 0)
	for i in 46: p.brick(Vector3(-46.0 + i * 2.4, 0, -12.4), Vector3(2.2, 0.32, 0.42), m.c("leaf").darkened(0.12 + 0.03 * (i % 2)), 0.12)
	p.kind = Paint.PLAIN
	for z in [-16.15, -8.65]:
		p.bar(Vector3(10.0, 0.3, z), Vector3(110.0, 0.16, 0.05), m.c("metal").darkened(0.05))
		for i in 45: p.bar(Vector3(-44.0 + i * 2.4, 0, z), Vector3(0.07, 0.42, 0.07), m.c("metal2"))
	p.end()
	for off in [1.15, 2.75]:
		lanes.append(Traffic.Way.new(far, off, p.level + 0.02, false))
		lanes.append(Traffic.Way.new(far, -off, p.level + 0.02, true))
	for i in 8:
		var x := -26.0 + i * 9.5
		m.street_lamp(x, -8.5, PI)
		m.street_lamp(x + 4.7, -16.3, 0.0)
	var lane := PackedVector2Array([Vector2(-60, 16.9), Vector2(10, 16.9), Vector2(80, 16.9)])
	p.kind = Paint.PAVE
	p.ribbon(lane, -0.75, 0.75, p.level + 0.024, m.stone.lerp(m.c("wood"), 0.2))
	p.kind = Paint.PLAIN
	walks = [Traffic.Way.new(lane, 0.35, p.level + 0.024, false), Traffic.Way.new(lane, -0.35, p.level + 0.024, true)]
	bikes = [Traffic.Way.new(lane, 0.05, p.level + 0.024, false)]
	# Our own wing in the north, with machines on the roof.
	m.hall(11.2, -4.1, 0.0, {"w": 13.8, "d": 7.0, "h": 3.3, "wall": m.c("metal2").lerp(m.stone, 0.4), "stripe": m.c("led_busy").lerp(m.c("accent2"), 0.6), "windows": [1, 2]})
	var own := p.things.size()
	var spots: Array[Transform3D] = []
	for i in 14: spots.append(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(6.4 + (i % 7) * 1.32, p.level + 3.38, -1.6 - 0.98 * floorf(i / 7.0))))
	o.set_roof(spots, own)
	p.thing = own
	p.foot = p.things[own - 1].at
	for i in 6:
		p.thing = own
		m.roof_unit(5.8 + i * 1.75, -5.6, p.level + 3.35, 1.35)
	p.end()
	# Its floor, for the times when it is out of the way: pumps and pipes.
	p.pad(4.5, -7.5, 17.9, -0.7, p.level + 0.12, m.c("metal2").lerp(m.stone, 0.5), 0.1)
	p.stand(0, 0, 0.0, p.level + 0.1)
	for i in 5:
		p.brick(Vector3(6.0 + i * 2.4, 0, -5.2), Vector3(1.3, 0.42, 0.9), m.c("accent2").lerp(m.stone, 0.4), 0.05)
		p.drum(Vector3(6.4 + i * 2.4, 0.4, -5.2), 0.2, 0.2, 0.14, m.dark)
		p.beam(Vector3(6.0 + i * 2.4, 0.12, -4.7), Vector3(6.0 + i * 2.4, 0.12, -2.2), 0.12, m.c("fabric") if i % 2 else m.c("accent"))
	for z in [-2.2, -1.7]: p.beam(Vector3(4.9, 0.12, z), Vector3(17.5, 0.12, z), 0.14, m.c("fabric") if z < -2.0 else m.c("accent"))
	p.end()
	# Substation in the west: transformers behind a fence, and the line that feeds them.
	_paved(-10.6, -4.6, -2.6, 4.2, m.stone.lerp(m.c("wood"), 0.1), 0.0)
	for f in [[-10.6, -4.6, -2.6, -4.6], [-2.6, -4.6, -2.6, 4.2], [-10.6, 4.2, -2.6, 4.2], [-10.6, -4.6, -10.6, 4.2]]: m.wire_fence(f[0], f[1], f[2], f[3])
	for i in 3: m.transformer(-4.4, -2.7 + i * 2.6, PI / 2)
	for i in 2: m.transformer(-7.0, -1.6 + i * 2.8, PI / 2)
	var poles := [m.pylon(-9.2, -0.2, 0.0, 5.0), m.pylon(-16.4, 9.8, 0.62, 6.0), m.pylon(-24.6, 21.0, 0.62, 6.0), m.pylon(-33.0, 32.5, 0.62, 6.0)]
	for i in 3:
		p.thing = p.things.size() - 3 + i
		p.foot = p.things[p.thing - 1].at
		for q in 4: _wire(poles[i][q], poles[i + 1][q], p.thing)
	p.end()
	for i in 3:
		p.stand(0, 0, 0, 0)
		p.beam(poles[0][1] if i else poles[0][3], Vector3(-4.4, 1.2, -2.7 + i * 2.6), 0.018, m.dark)
	p.end()
	# A field for solar panels. The frames wait there, the panels come when they are bought.
	for row in 5:
		for i in 3:
			m.solar_frame(-13.0 + i * 3.3, 7.4 + row * 2.0, 3.0)
			for x in 3:
				for z in 2:
					var tilt := Basis(Vector3.RIGHT, 0.45)
					o.field_spots.append(Transform3D(tilt, Vector3(-13.0 + i * 3.3 + (x - 1) * 1.0, p.level + 0.55, 7.4 + row * 2.0) + tilt * Vector3(0, 0.0, (z - 0.5) * 0.62)))
	m.fence(-15.2, 6.2, -3.4, 6.2, m.wood, 0.5, 0.6)
	# Wind turbines on the hills.
	for t in [[26.6, -4.4, 6.6, 1.0], [32.4, 8.6, 7.2, 1.2], [-19.6, -4.6, 7.0, 0.9], [-26.4, 6.4, 7.4, 1.1], [14.6, 26.4, 6.8, 0.8]]: _turbine(t[0], t[1], t[2], t[3])
	o.set_yard(20.4, 3.6)
	_paved(19.3, 2.5, 21.5, 4.7, inner, 0.5, 0.03)
	# Power plant and city in the distance.
	m.cooling_tower(-15.0, -23.0, 6.4)
	m.cooling_tower(-22.4, -21.6, 5.8)
	m.hall(-7.4, -22.6, 0.0, {"w": 7.0, "d": 4.6, "h": 2.6, "wall": m.stone, "stripe": m.c("accent"), "windows": [0]})
	m.smokestack(-3.0, -23.6, 6.4)
	for i in 30:
		var a := i / 29.0
		var x := lerpf(4.0, 46.0, a) + p.rng.randf_range(-0.8, 0.8)
		var z := -27.0 - p.rng.randf_range(0.0, 8.0) + 10.0 * a * a
		m.tower(x, z, p.rng.randf_range(1.6, 2.6), p.rng.randf_range(1.6, 2.6), p.rng.randf_range(2.6, 6.0) + 4.0 * sin(a * PI), (p.pick(m.walls) as Color).lerp(m.stone, 0.4), p.level, 0.5, true)
	# Farm and trees.
	_neighbor(30.0, 19.0, PI, 5.4)
	m.silo(34.6, 19.6, 3.4, m.c("brick").lerp(m.stone, 0.2))
	m.shed(26.4, 21.6, PI / 2, m.soft(m.c("brick"), 0.15), Vector3(4.2, 2.4, 3.2))
	for t in [[22.6, -6.2], [23.6, 0.4], [22.8, 9.6], [23.4, 13.6], [-1.4, 14.6], [4.6, 14.4], [9.6, 14.7], [14.8, 14.5], [-5.8, 14.8], [-14.0, -7.0], [-12.4, 5.2], [-17.8, 2.4], [-18.6, 14.4], [2.4, -18.6], [10.6, -18.8], [19.6, -18.4], [28.6, -17.6], [-9.0, -18.6], [36.0, -9.0], [-28.0, -10.0], [22.0, 36.0], [0.0, 36.0], [42.0, 12.0]]:
		m.tree(t[0], t[1], p.rng.randf_range(1.0, 1.45), "fir" if p.rng.randf() < 0.3 else "round")
	m.bench(8.0, 13.6, PI)
	m.hedge(-1.4, 12.6, 6.0, 13.0, 0.5)
	m.hedge(8.6, 12.6, 17.0, 13.0, 0.5)
	flock = [Vector3(4.0, 7.4, -8.0), 12.0]

## Both ends of a wire can sink away, so it goes with the nearer pole.
func _wire(a: Vector3, b: Vector3, thing: int) -> void:
	var last := a
	p.place = Transform3D.IDENTITY
	p.thing = thing
	for i in range(1, 11):
		var t := i / 10.0
		var next := a.lerp(b, t) - Vector3(0, 0.7 * 4.0 * t * (1.0 - t), 0)
		p.beam(last, next, 0.02, m.dark)
		last = next

func _turbine(x: float, z: float, high: float, speed: float) -> void:
	p.begin(x, z, Vector2(3.0, 3.0), high + 2.0)
	p.drum(Vector3.ZERO, 0.3, 0.2, 0.3, m.stone, Vector3.ZERO, 12)
	p.drum(Vector3.ZERO, 0.19, 0.09, high, m.trim, Vector3.ZERO, 12)
	p.brick(Vector3(0, high - 0.1, -0.1), Vector3(0.28, 0.28, 0.7), m.trim, 0.09)
	p.kind = Paint.LAMP
	p.puff_at(Vector3(0, high + 0.22, -0.3), Vector3.ONE * 0.05, Color("#e0503c"))
	var thing := p.thing
	p.end()
	var brush := Paint.new()
	Models.new(brush, m.style, m.season).blades(2.1)
	o.add_spin(brush.mesh(), Transform3D(Basis(Vector3.BACK, x), Vector3(x, p.level + high + 0.04, z + 0.28)), thing, -speed)

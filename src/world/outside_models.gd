extends RefCounted
## Models for the world outside the room, made with outside_paint.gd: houses, trees, cars, street furniture.
## They are a little simpler and calmer than the things in the room. Fronts face +z.

const Paint := preload("res://src/world/outside_paint.gd")

var p: Paint
var style: Dictionary
var season := "summer"
var grass: Color
var trim: Color
var stone: Color
var wood: Color
var bark: Color
var dark: Color
var road: Color
var walls := []        ## colors for houses
var roofs := []
var greens := []

func _init(paint: Paint, p_style: Dictionary, p_season: String) -> void:
	p = paint
	style = p_style
	season = p_season
	var leaf := c("leaf")
	var ground := Color(style.bg_top)
	grass = leaf.lerp(Color("#8aa860"), 0.35).darkened(0.12).lerp(ground, 0.16)
	trim = c("trim").darkened(0.06)
	stone = c("concrete")
	wood = c("wood").lerp(stone, 0.15)
	bark = c("wood2").lerp(c("dark"), 0.25)
	dark = c("dark")
	road = c("metal2").lerp(c("dark"), 0.2).lerp(stone, 0.3)
	walls = [c("wall"), c("fabric2"), c("accent2").lerp(c("paper"), 0.55), c("yellow").lerp(c("paper"), 0.5), c("accent").lerp(c("paper"), 0.58), c("fabric").lerp(c("paper"), 0.55), c("brick").lerp(c("paper"), 0.2)]
	roofs = [c("brick").darkened(0.12), c("wood2"), c("metal2"), c("accent").darkened(0.25), c("accent2").darkened(0.3)]
	greens = [leaf, leaf.lerp(Color("#a8b84c"), 0.35), leaf.darkened(0.16)]
	match season:
		"autumn": greens = [Color("#cf7a35"), Color("#dba545"), Color("#b5533a"), leaf.lerp(Color("#b99a45"), 0.6)]
		"spring": greens = [leaf.lightened(0.08), leaf.lerp(Color("#b6cf62"), 0.45), Color("#eeb3c4"), leaf]
		"winter": greens = [leaf.lerp(Color("#7d8a72"), 0.5)]
	if style.get("leaves", false) and season != "autumn": greens = [Color("#cf7a35"), Color("#dba545"), Color("#b5533a"), leaf]

func c(key: String) -> Color:
	return Color(style.colors[key]) if style.colors.has(key) else Color(key)

func soft(color: Color, by := 0.25) -> Color:
	return color.lerp(stone, by)

## Something green that never changes its color.
func evergreen() -> Color:
	return c("leaf").darkened(0.22).lerp(Color("#3f6b58"), 0.4)


# --- Plants ---------------------------------------------------------------------------------------

func tree(x: float, z: float, size := 1.0, sort := "round") -> void:
	if sort == "round" and p.rng.randf() < 0.22: sort = "tall"
	var high := {"round": 2.75, "tall": 3.3, "fir": 3.1}[sort] as float * size
	p.begin(x, z, Vector2(1.5, 1.5) * size, high, p.rng.randf() * TAU)
	p.place = p.place.scaled_local(Vector3.ONE * size)
	match sort:
		"fir":
			p.drum(Vector3.ZERO, 0.11, 0.09, 0.5, bark, Vector3.ZERO, 7)
			p.kind = Paint.LEAF
			for i in 4:
				p.drum(Vector3(0, 0.38 + i * 0.58, 0), 0.82 - i * 0.17, 0.1 - i * 0.02, 0.98 - i * 0.06, evergreen().lightened(0.035 * i), Vector3(0.03, i, 0.03), 10)
		_:
			var bare := season == "winter"
			var green: Color = p.pick(greens)
			p.limb(Vector3.ZERO, Vector3(0.03, 1.25, 0), 0.115, 0.08, bark)
			for i in 3:
				var a := i * TAU / 3.0 + 0.4
				p.limb(Vector3(0.02, 0.95 + i * 0.12, 0), Vector3(cos(a) * 0.5, 1.75 + i * 0.13, sin(a) * 0.5), 0.05, 0.025, bark)
			if bare:
				for i in 6:
					var a := i * TAU / 6.0
					p.limb(Vector3(cos(a) * 0.3, 1.5, sin(a) * 0.3), Vector3(cos(a + 0.3) * 0.72, 2.05 + 0.2 * (i % 2), sin(a + 0.3) * 0.72), 0.026, 0.012, bark)
				p.limb(Vector3(0.03, 1.25, 0), Vector3(-0.05, 2.5, 0.05), 0.06, 0.015, bark)
				# Snow or frost stays in the crown.
				p.kind = Paint.LEAF
				for i in 3: p.puff_at(Vector3(cos(i * 2.1) * 0.42, 1.95 + 0.16 * i, sin(i * 2.1) * 0.42), Vector3(0.36, 0.24, 0.36), greens[0].lightened(0.25))
			elif sort == "tall":
				p.kind = Paint.LEAF
				p.puff_at(Vector3(0, 1.55, 0), Vector3(0.62, 0.75, 0.62), green)
				p.puff_at(Vector3(0.05, 2.3, 0.04), Vector3(0.52, 0.72, 0.52), green.lightened(0.05))
				p.puff_at(Vector3(-0.02, 2.85, 0), Vector3(0.33, 0.45, 0.33), green.lightened(0.09))
			else:
				p.kind = Paint.LEAF
				p.puff_at(Vector3(0, 1.95, 0), Vector3(0.82, 0.7, 0.82), green)
				p.puff_at(Vector3(0.48, 1.68, 0.22), Vector3(0.52, 0.45, 0.52), green.darkened(0.05))
				p.puff_at(Vector3(-0.46, 1.74, 0.26), Vector3(0.5, 0.46, 0.5), green.lightened(0.03))
				p.puff_at(Vector3(-0.05, 1.7, -0.5), Vector3(0.52, 0.44, 0.5), green.darkened(0.03))
				p.puff_at(Vector3(0.12, 2.36, 0.05), Vector3(0.52, 0.42, 0.52), green.lightened(0.07))
	p.end()

func bush(x: float, z: float, size := 1.0, flowers := "") -> void:
	p.stand(x, z, p.rng.randf() * TAU)
	p.kind = Paint.LEAF
	var green := c("leaf").darkened(0.08) if season != "autumn" else (p.pick(greens) as Color)
	p.puff_at(Vector3(0, 0.2, 0) * size, Vector3(0.36, 0.3, 0.34) * size, green)
	p.puff_at(Vector3(0.27, 0.15, 0.08) * size, Vector3(0.24, 0.21, 0.24) * size, green.lightened(0.05))
	p.puff_at(Vector3(-0.22, 0.15, 0.12) * size, Vector3(0.23, 0.2, 0.23) * size, green.darkened(0.04))
	p.kind = Paint.PLAIN
	if flowers != "" and season in ["spring", "summer"]:
		for i in 7:
			var a := i * 2.4
			p.puff_at(Vector3(cos(a) * 0.26, 0.34 + 0.06 * sin(a * 3.0), sin(a) * 0.26) * size, Vector3.ONE * 0.05 * size, c(flowers))
	p.end()

func hedge(x0: float, z0: float, x1: float, z1: float, high := 0.55) -> void:
	p.stand((x0 + x1) / 2.0, (z0 + z1) / 2.0)
	p.kind = Paint.LEAF
	var long := maxf(x1 - x0, z1 - z0)
	var steps := maxi(1, int(long / 1.1))
	for i in steps:
		var t := (i + 0.5) / steps - 0.5
		var size := Vector3((x1 - x0) / (steps if x1 - x0 == long else 1) + 0.03, high * (1.0 + 0.05 * sin(i * 2.3)), (z1 - z0) / (steps if z1 - z0 == long else 1) + 0.03)
		p.brick(Vector3(t * (x1 - x0) if x1 - x0 == long else 0.0, 0, t * (z1 - z0) if z1 - z0 == long else 0.0), size, c("leaf").darkened(0.12 + 0.03 * (i % 2)), 0.13)
	p.end()

## A row of flowers.
func flowers(x0: float, z0: float, x1: float, z1: float, count: int) -> void:
	p.stand(0, 0)
	var colors := [c("accent"), c("yellow"), c("paper"), c("fabric").lightened(0.2)]
	for i in count:
		var t := (i + 0.5) / count
		var at := Vector3(lerpf(x0, x1, t) + 0.05 * sin(i * 4.1), 0, lerpf(z0, z1, t) + 0.05 * cos(i * 2.7))
		p.kind = Paint.LEAF
		p.puff_at(at + Vector3(0, 0.06, 0), Vector3(0.1, 0.08, 0.1), c("leaf").darkened(0.05))
		p.kind = Paint.PLAIN
		if season != "winter": p.puff_at(at + Vector3(0, 0.17, 0), Vector3(0.055, 0.045, 0.055), colors[i % 4])
	p.end()


# --- Houses ---------------------------------------------------------------------------------------

## A window facing +z in the current place.
func window(pos: Vector3, w: float, h: float, shutters := Color.TRANSPARENT, box := false) -> void:
	p.kind = Paint.PLAIN
	p.bar(pos + Vector3(0, -0.06, 0.02), Vector3(w + 0.13, h + 0.12, 0.05), trim)
	p.kind = Paint.GLASS
	p.data = Vector2(p.rng.randf(), p.rng.randf())
	p.pane(pos + Vector3(0, 0, 0.05), Vector2(w, h), Color("#6d8794"))
	p.kind = Paint.PLAIN
	p.data = Vector2.ZERO
	p.bar(pos + Vector3(0, 0, 0.05), Vector3(0.035, h, 0.02), trim)
	p.bar(pos + Vector3(0, h * 0.55, 0.05), Vector3(w, 0.035, 0.02), trim)
	p.bar(pos + Vector3(0, -0.1, 0.06), Vector3(w + 0.22, 0.05, 0.14), trim)
	if shutters.a > 0.0:
		for s in [-1, 1]: p.bar(pos + Vector3(s * (w / 2.0 + 0.2), -0.04, 0.03), Vector3(0.24, h + 0.08, 0.05), shutters)
	if box:
		p.bar(pos + Vector3(0, -0.2, 0.12), Vector3(w, 0.13, 0.15), wood)
		p.kind = Paint.LEAF
		for i in 4: p.puff_at(pos + Vector3((i - 1.5) * w * 0.26, -0.03, 0.13), Vector3(0.1, 0.08, 0.09), c("leaf") if i % 2 else (c("accent") if season != "winter" else c("leaf")))
		p.kind = Paint.PLAIN

func door(pos: Vector3, color: Color, high := 1.75) -> void:
	p.bar(pos + Vector3(0, 0, 0.02), Vector3(0.96, high + 0.08, 0.05), trim)
	p.bar(pos + Vector3(0, 0, 0.05), Vector3(0.8, high, 0.03), color)
	p.kind = Paint.GLASS
	p.data = Vector2(0.12, 0.5)
	p.pane(pos + Vector3(0, high * 0.62, 0.072), Vector2(0.42, 0.36), Color("#6d8794"))
	p.kind = Paint.PLAIN
	p.data = Vector2.ZERO
	p.puff_at(pos + Vector3(0.3, high * 0.48, 0.09), Vector3.ONE * 0.035, c("yellow"))

## A family house. o: w, d (size on the ground), h (walls), roof (height), wall, top (colors), ridge ("x" or "z"),
## doors (list of sides), floors, chimney, porch, shutters. Sides: 0 front +z, 1 right +x, 2 back -z, 3 left -x.
## Returns the places on the roof for panels: two rows on the front slope.
func house(x: float, z: float, turn: float, o: Dictionary) -> Array[Transform3D]:
	var w: float = o.w
	var d: float = o.d
	var h: float = o.get("h", 2.6)
	var roof: float = o.get("roof", 1.7)
	var wall: Color = o.get("wall", Color.WHITE)
	if not o.has("wall"): wall = p.pick(walls)
	var top: Color = o.top if o.has("top") else p.pick(roofs)
	wall = wall.darkened(0.05)
	var y0: float = o.get("y", p.level)
	p.stand(x, z, turn, y0)
	p.brick(Vector3(0, 0, 0), Vector3(w + 0.16, 0.22, d + 0.16), stone.darkened(0.12), 0.03)
	if o.get("hides", true): p.begin(x, z, Vector2(w + 0.7, d + 0.7), h + roof + 0.35, turn, y0)
	var base := p.place
	p.brick(Vector3(0, 0.1, 0), Vector3(w, h - 0.1, d), wall, 0.04)
	var ridge_x: bool = o.get("ridge", "x") == "x"
	var long := w if ridge_x else d
	var wide := d if ridge_x else w
	if not ridge_x: p.place = base * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO)
	var on_roof := p.place
	p.gable(Vector3(0, h - 0.02, 0), long - 0.02, wide, roof, wall)
	var slope := atan2(roof, wide / 2.0)
	var reach := Vector2(wide / 2.0, roof).length() + 0.38
	p.kind = Paint.ROOF
	for s: float in [-1.0, 1.0]:
		var mid := Vector3(0, h + roof, 0) + Vector3(0, -sin(slope), s * cos(slope)) * reach / 2.0
		var turned := Basis(Vector3.RIGHT, s * slope)
		p.add(Paint.soft_box(Vector3(long + 0.5, 0.15, reach), 0.04), Transform3D(turned, mid + turned.y * 0.05), top)
	p.kind = Paint.PLAIN
	p.brick(Vector3(0, h + roof + 0.03, 0), Vector3(long + 0.54, 0.12, 0.2), top.darkened(0.12), 0.04)
	var spots: Array[Transform3D] = []
	var front := Basis(Vector3.RIGHT, slope)
	for row in 2:
		for i in 4:
			var at := Vector3((i - 1.5) * minf(1.18, (long - 0.4) / 4.0), h + roof, 0) + Vector3(0, -sin(slope), cos(slope)) * (reach * (0.32 + 0.36 * row)) + front.y * 0.15
			spots.append(on_roof * Transform3D(front, at))
	# Attic windows in the gables.
	for s in [-1.0, 1.0]:
		p.place = on_roof * Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(s * (long / 2.0 - 0.01), 0, 0))
		if roof > 1.2: window(Vector3(0, h + roof * 0.2, 0), 0.5, 0.5)
	if o.get("chimney", true):
		p.place = on_roof
		var cx: float = long * 0.28
		p.brick(Vector3(cx, h + roof * 0.35, -wide * 0.16), Vector3(0.46, roof * 0.65 + 0.55, 0.46), soft(c("brick")), 0.03)
		p.brick(Vector3(cx, h + roof + 0.52, -wide * 0.16), Vector3(0.56, 0.1, 0.56), stone, 0.03)
		if o.get("smoke", false): p.smokes.append([on_roof * Vector3(cx, h + roof + 0.65, -wide * 0.16), 0.55, 2.4, 0.8, p.thing])
	var doors: Array = o.get("doors", [0])
	var floors: int = o.get("floors", 1)
	for side in 4:
		var len := w if side % 2 == 0 else d
		var out := (d if side % 2 == 0 else w) / 2.0
		if side in o.get("blind", []): continue
		p.place = base * Transform3D(Basis(Vector3.UP, side * PI / 2), Basis(Vector3.UP, side * PI / 2) * Vector3(0, 0, out))
		var count := maxi(1, int((len - 0.5) / 1.55))
		for f in floors:
			for i in count:
				var at := (i - (count - 1) / 2.0) * (len / count)
				if side in doors and f == 0 and i == count / 2:
					door(Vector3(at, 0.12, 0), o.get("door", c("accent")).darkened(0.08))
					if o.get("porch", true): _porch(Vector3(at, 0, 0), top)
				else:
					window(Vector3(at, 0.95 + f * 2.2, 0), 0.72, 0.85, o.get("shutters", Color.TRANSPARENT), f == 0 and side == doors[0] and o.get("boxes", true))
	p.end()
	return spots

func _porch(at: Vector3, top: Color) -> void:
	p.brick(at + Vector3(0, 0, 0.55), Vector3(1.7, 0.14, 1.1), stone, 0.03)
	p.brick(at + Vector3(0, 0, 1.2), Vector3(1.0, 0.07, 0.3), stone, 0.02)
	for s in [-1, 1]: p.bar(at + Vector3(s * 0.75, 0.14, 1.0), Vector3(0.09, 1.95, 0.09), trim)
	p.kind = Paint.ROOF
	p.brick(at + Vector3(0, 2.12, 0.55), Vector3(1.95, 0.12, 1.25), top, 0.04, Vector3(0.16, 0, 0))
	p.kind = Paint.LAMP
	p.puff_at(at + Vector3(0.58, 1.75, 0.09), Vector3.ONE * 0.07, c("fairy"))
	p.kind = Paint.PLAIN

func shed(x: float, z: float, turn: float, color: Color, size := Vector3(1.9, 1.6, 1.5)) -> void:
	p.begin(x, z, Vector2(size.x + 0.3, size.z + 0.3), size.y + 0.6, turn)
	p.brick(Vector3.ZERO, size, color, 0.03)
	for i in 5: p.bar(Vector3((i - 2) * size.x / 5.0, 0.02, size.z / 2.0), Vector3(0.02, size.y - 0.05, 0.015), color.darkened(0.2))
	p.bar(Vector3(-0.2, 0, size.z / 2.0), Vector3(0.75, 1.35, 0.05), color.lightened(0.14))
	p.gable(Vector3(0, size.y - 0.02, 0), size.x - 0.02, size.z, 0.5, color)
	p.kind = Paint.ROOF
	var slope := atan2(0.5, size.z / 2.0)
	for s: float in [-1.0, 1.0]:
		var turned := Basis(Vector3.RIGHT, s * slope)
		var long := Vector2(size.z / 2.0, 0.5).length() + 0.18
		p.add(Paint.soft_box(Vector3(size.x + 0.3, 0.09, long), 0.03), Transform3D(turned, Vector3(0, size.y + 0.5, 0) + Vector3(0, -sin(slope), s * cos(slope)) * long / 2.0 + turned.y * 0.03), roofs[1])
	p.end()

## A large plain hall. o: w, d, h, wall, stripe, saw (roof with skylights), doors (dock gates on side 0).
func hall(x: float, z: float, turn: float, o: Dictionary) -> void:
	var w: float = o.w
	var d: float = o.d
	var h: float = o.h
	var wall: Color = o.wall
	var y0: float = o.get("y", p.level)
	var saw: int = o.get("saw", 0)
	p.begin(x, z, Vector2(w + 0.3, d + 0.3), h + (1.1 if saw else 0.35), turn, y0)
	var base := p.place
	p.brick(Vector3.ZERO, Vector3(w, h, d), wall, 0.05)
	p.brick(Vector3.ZERO, Vector3(w + 0.06, 0.5, d + 0.06), stone.darkened(0.1), 0.02)
	p.brick(Vector3(0, h - 0.75, 0), Vector3(w + 0.05, 0.3, d + 0.05), o.get("stripe", c("accent2")), 0.02)
	if saw:
		for i in saw:
			var len := w / saw
			var cx := (i + 0.5) * len - w / 2.0
			p.place = base * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(cx, h - 0.02, 0))
			var slope := atan2(1.0, len)
			p.kind = Paint.ROOF
			p.add(Paint.soft_box(Vector3(d + 0.1, 0.12, Vector2(len, 1.0).length()), 0.02), Transform3D(Basis(Vector3.RIGHT, slope), Vector3(0, 0.5, 0)), stone.darkened(0.05))
			p.kind = Paint.GLASS
			p.data = Vector2(0.1 + 0.6 * p.rng.randf(), 0.2)
			p.place = base * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(cx - len / 2.0 + 0.02, h, 0))
			p.pane(Vector3.ZERO, Vector2(d - 0.2, 0.98), Color("#7d97a2"))
			p.kind = Paint.PLAIN
			p.data = Vector2.ZERO
	else:
		p.kind = Paint.PAVE
		p.brick(Vector3(0, h, 0), Vector3(w - 0.3, 0.05, d - 0.3), stone.darkened(0.05), 0.02)
		p.kind = Paint.PLAIN
		for s: float in [-1.0, 1.0]:
			p.bar(Vector3(s * (w / 2.0 - 0.07), h, 0), Vector3(0.16, 0.2, d), trim.darkened(0.12))
			p.bar(Vector3(0, h, s * (d / 2.0 - 0.07)), Vector3(w, 0.2, 0.16), trim.darkened(0.12))
	p.place = base
	var gates: int = o.get("gates", 0)
	for i in gates:
		var cx := (i - (gates - 1) / 2.0) * (w / gates)
		p.bar(Vector3(cx, 0, d / 2.0), Vector3(1.9, 2.1, 0.06), dark)
		for r in 6: p.bar(Vector3(cx, 0.03 + r * 0.33, d / 2.0 + 0.02), Vector3(1.7, 0.29, 0.06), c("plastic").darkened(0.1))
	for side in o.get("windows", []):
		var len: float = w if side % 2 == 0 else d
		var out: float = (d if side % 2 == 0 else w) / 2.0
		p.place = base * Transform3D(Basis(Vector3.UP, side * PI / 2), Basis(Vector3.UP, side * PI / 2) * Vector3(0, 0, out))
		for i in int(len / 1.7): window(Vector3((i + 0.5) * 1.7 - len / 2.0 + fmod(len, 1.7) / 2.0, h * 0.52, 0), 1.1, 0.6)
	p.end()

## Machines on a flat roof.
func roof_unit(x: float, z: float, y: float, size := 1.0) -> void:
	p.place = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(x, y, z))
	p.brick(Vector3.ZERO, Vector3(0.95, 0.5, 0.75), c("plastic").darkened(0.12), 0.05)
	p.drum(Vector3(0, 0.5, 0), 0.29, 0.29, 0.05, dark, Vector3.ZERO, 14)
	for i in 4: p.bar(Vector3(0, 0.1 + i * 0.09, 0.376), Vector3(0.7, 0.035, 0.012), dark)

## A tower of a city, far away. Windows are painted on.
func tower(x: float, z: float, w: float, d: float, high: float, color: Color, y0: float, floor_h := 0.55, hides := false) -> void:
	if hides: p.begin(x, z, Vector2(w, d), high, 0.0, y0)
	else: p.stand(x, z, 0.0, y0)
	p.kind = Paint.FACADE
	p.data = Vector2(p.rng.randf(), floor_h)
	p.brick(Vector3.ZERO, Vector3(w, high, d), color, 0.06)
	p.kind = Paint.PLAIN
	p.data = Vector2.ZERO
	p.bar(Vector3(0, high, 0), Vector3(w * 0.96, 0.1, d * 0.96), color.darkened(0.2))
	match p.rng.randi() % 4:
		0: p.brick(Vector3(w * 0.1, high, 0), Vector3(w * 0.5, 0.5, d * 0.5), color.darkened(0.1), 0.05)
		1:
			p.brick(Vector3(-w * 0.15, high, d * 0.1), Vector3(w * 0.3, 0.35, d * 0.3), stone, 0.04)
			p.bar(Vector3(w * 0.2, high, -d * 0.2), Vector3(0.05, 1.3, 0.05), dark)
		2:
			# A water tank, because every city has one.
			for q in 4: p.bar(Vector3(w * 0.15 + (0.16 if q % 2 else -0.16), high, (0.16 if q > 1 else -0.16)), Vector3(0.04, 0.4, 0.04), dark)
			p.drum(Vector3(w * 0.15, high + 0.38, 0), 0.27, 0.27, 0.42, wood, Vector3.ZERO, 10)
			p.drum(Vector3(w * 0.15, high + 0.8, 0), 0.31, 0.03, 0.2, dark, Vector3.ZERO, 10)
	p.end()


# --- Street furniture -----------------------------------------------------------------------------

## The arm points toward +z.
func street_lamp(x: float, z: float, turn: float, y := NAN) -> void:
	p.begin(x, z, Vector2(0.2, 0.2), 2.95, turn, y)
	var pole := c("metal2").darkened(0.15)
	p.drum(Vector3.ZERO, 0.09, 0.06, 0.25, pole, Vector3.ZERO, 8)
	p.limb(Vector3(0, 0.1, 0), Vector3(0, 2.7, 0), 0.045, 0.035, pole)
	p.limb(Vector3(0, 2.7, 0), Vector3(0, 2.88, 0.45), 0.032, 0.028, pole)
	p.drum(Vector3(0, 2.76, 0.5), 0.17, 0.07, 0.14, pole, Vector3.ZERO, 10)
	p.kind = Paint.LAMP
	p.puff_at(Vector3(0, 2.76, 0.5), Vector3(0.13, 0.06, 0.13), c("fairy"))
	p.pools.append([p.place * Vector3(0, 0.05, 0.75), 2.3, c("fairy")])
	p.end()

## Pickets from one point to another.
func fence(x0: float, z0: float, x1: float, z1: float, color: Color, high := 0.62, step := 0.24) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var len := a.distance_to(b)
	p.stand((x0 + x1) / 2.0, (z0 + z1) / 2.0, -(b - a).angle())
	for y in [high * 0.28, high * 0.7]: p.bar(Vector3(0, y, 0), Vector3(len, 0.05, 0.035), color.darkened(0.06))
	var count := int(len / step)
	for i in count + 1:
		var post := i % 8 == 0
		p.bar(Vector3(i * len / count - len / 2.0, 0, 0.0 if post else 0.025), Vector3(0.085 if post else 0.1, high + (0.08 if post else 0.0), 0.085 if post else 0.025), color)
	p.end()

## Wire mesh on posts, for yards.
func wire_fence(x0: float, z0: float, x1: float, z1: float, high := 1.1) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var len := a.distance_to(b)
	var grey := c("metal").lerp(stone, 0.3)
	p.stand((x0 + x1) / 2.0, (z0 + z1) / 2.0, -(b - a).angle())
	for y in [0.12, high * 0.5, high - 0.04]: p.bar(Vector3(0, y, 0), Vector3(len, 0.022, 0.022), grey)
	var count := maxi(1, int(len / 1.5))
	for i in count + 1: p.bar(Vector3(i * len / count - len / 2.0, 0, 0), Vector3(0.06, high, 0.06), grey.darkened(0.15))
	for i in int(len / 0.3): p.bar(Vector3(i * 0.3 - len / 2.0, 0.1, 0), Vector3(0.012, high - 0.12, 0.012), grey)
	p.end()

func mailbox(x: float, z: float, turn: float) -> void:
	p.stand(x, z, turn)
	p.bar(Vector3.ZERO, Vector3(0.07, 0.62, 0.07), wood)
	p.brick(Vector3(0, 0.6, 0.05), Vector3(0.24, 0.22, 0.42), c("accent2"), 0.09)
	p.bar(Vector3(0.13, 0.72, 0.1), Vector3(0.02, 0.16, 0.05), c("accent"))
	p.end()

func bench(x: float, z: float, turn: float, y := NAN) -> void:
	p.stand(x, z, turn, y)
	for i in 3: p.bar(Vector3(0, 0.3, -0.12 + i * 0.13), Vector3(1.2, 0.04, 0.1), wood)
	for i in 2: p.bar(Vector3(0, 0.44 + i * 0.13, -0.22), Vector3(1.2, 0.1, 0.035), wood, Vector3(-0.12, 0, 0))
	for s in [-1, 1]: p.bar(Vector3(s * 0.48, 0, -0.02), Vector3(0.05, 0.32, 0.36), dark)
	p.end()

func bin(x: float, z: float, turn: float, color: Color) -> void:
	p.begin(x, z, Vector2(0.5, 0.55), 0.8, turn)
	p.brick(Vector3(0, 0.05, 0), Vector3(0.44, 0.68, 0.46), color, 0.05)
	p.brick(Vector3(0, 0.71, 0.02), Vector3(0.48, 0.09, 0.53), color.darkened(0.15), 0.03)
	for s in [-1, 1]: p.drum(Vector3(s * 0.2 - 0.03, 0.09, -0.21), 0.08, 0.08, 0.06, dark, Vector3(0, 0, -PI / 2), 8)
	p.end()

func hydrant(x: float, z: float, y := NAN) -> void:
	p.stand(x, z, 0.3, y)
	p.drum(Vector3.ZERO, 0.1, 0.09, 0.32, c("accent"), Vector3.ZERO, 10)
	p.puff_at(Vector3(0, 0.33, 0), Vector3(0.1, 0.09, 0.1), c("accent"))
	p.drum(Vector3(-0.14, 0.22, 0), 0.045, 0.045, 0.28, c("accent").darkened(0.1), Vector3(0, 0, -PI / 2), 8)
	p.end()

## A shelter where the bus stops.
func bus_stop(x: float, z: float, turn: float, y := NAN) -> void:
	p.begin(x, z, Vector2(2.2, 0.9), 1.9, turn, y)
	for s in [-1, 1]:
		p.bar(Vector3(s * 0.95, 0, -0.3), Vector3(0.06, 1.75, 0.06), dark)
		p.bar(Vector3(s * 0.95, 0, 0.25), Vector3(0.06, 1.75, 0.06), dark)
	p.brick(Vector3(0, 1.74, -0.02), Vector3(2.2, 0.09, 0.9), c("accent2"), 0.03)
	p.bar(Vector3(0, 0.35, -0.3), Vector3(1.86, 1.2, 0.03), c("accent2").lerp(c("paper"), 0.5))
	p.bar(Vector3(0, 0.36, -0.16), Vector3(1.4, 0.05, 0.24), wood)
	p.bar(Vector3(1.35, 0, 0.3), Vector3(0.05, 1.9, 0.05), dark)
	p.drum(Vector3(1.35, 1.7, 0.27), 0.17, 0.17, 0.05, c("yellow"), Vector3(PI / 2, 0, 0), 14)
	p.end()

func cat_on(x: float, z: float, turn: float, y: float) -> void:
	p.stand(x, z, turn, y)
	var fur := c("dark").lightened(0.12)
	p.puff_at(Vector3(0, 0.12, 0), Vector3(0.075, 0.13, 0.09), fur)
	p.puff_at(Vector3(0, 0.28, 0.04), Vector3(0.08, 0.07, 0.072), fur)
	for s in [-1, 1]: p.drum(Vector3(s * 0.045, 0.32, 0.04), 0.028, 0.004, 0.06, fur, Vector3.ZERO, 6)
	p.puff_at(Vector3(0, 0.14, 0.07), Vector3(0.04, 0.07, 0.03), c("paper"))
	p.kind = Paint.WAG
	p.data = Vector2(0.4, 0.035)
	p.limb(Vector3(0, 0.03, -0.09), Vector3(0.02, -0.24, -0.12), 0.024, 0.018, fur)
	p.end()


# --- Gardens and yards ----------------------------------------------------------------------------

func parasol(x: float, z: float) -> void:
	p.begin(x, z, Vector2(1.7, 1.7), 1.75)
	p.drum(Vector3(0, 0.44, 0), 0.48, 0.48, 0.05, c("plastic").darkened(0.05), Vector3.ZERO, 16)
	p.drum(Vector3.ZERO, 0.05, 0.05, 1.6, trim, Vector3.ZERO, 8)
	if season != "winter":
		for i in 8:
			var a := i * TAU / 8.0
			var one := c("accent") if i % 2 else c("paper")
			var v := PackedVector3Array([Vector3(0, 1.74, 0), Vector3(cos(a), 1.42, sin(a)), Vector3(cos(a + TAU / 8.0), 1.42, sin(a + TAU / 8.0))])
			var n := (v[2] - v[0]).cross(v[1] - v[0]).normalized()
			p.add([v, PackedVector3Array([n, n, n]), PackedInt32Array([0, 1, 2, 0, 2, 1])], Transform3D.IDENTITY, one)
	for i in 3:
		var a := i * TAU / 3.0 + 0.5
		p.brick(Vector3(cos(a) * 0.85, 0.22, sin(a) * 0.85), Vector3(0.36, 0.06, 0.36), c("accent2"), 0.02, Vector3(0, -a, 0))
		p.brick(Vector3(cos(a) * 1.02, 0.26, sin(a) * 1.02), Vector3(0.05, 0.36, 0.36), c("accent2"), 0.02, Vector3(0, -a, 0))
		p.bar(Vector3(cos(a) * 0.85, 0, sin(a) * 0.85), Vector3(0.06, 0.22, 0.06), dark)
	p.end()

func pond(x: float, z: float, rx: float, rz: float) -> void:
	p.stand(x, z)
	p.kind = Paint.WATER
	p.disc(Vector3(0, 0.03, 0), rx, rz, c("accent2").lerp(Color("#4f8fa8"), 0.5).darkened(0.15), 24)
	p.kind = Paint.PLAIN
	var count := int((rx + rz) * 6.5)
	for i in count:
		var a := i * TAU / count
		var r := 0.13 + 0.05 * sin(i * 5.3)
		p.puff_at(Vector3(cos(a) * (rx + 0.03), 0.02, sin(a) * (rz + 0.03)), Vector3(r, r * 0.7, r), stone.lightened(0.05 * sin(i * 3.1)), 2.6, Vector3(0, i, 0))
	p.kind = Paint.LEAF
	for i in 3: p.disc(Vector3(cos(i * 2.2) * rx * 0.5, 0.045, sin(i * 2.2) * rz * 0.5), 0.13, 0.12, c("leaf"), 9)
	for i in 5: p.limb(Vector3(rx * 0.75 + 0.05 * i, 0, rz * 0.5 - 0.06 * i), Vector3(rx * 0.75 + 0.07 * i, 0.5 + 0.09 * (i % 3), rz * 0.5 - 0.05 * i), 0.015, 0.008, c("leaf").darkened(0.1))
	p.end()

func laundry(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(2.8, 0.3), 1.55, turn)
	for s in [-1, 1]:
		p.bar(Vector3(s * 1.35, 0, 0), Vector3(0.07, 1.5, 0.07), wood)
	p.beam(Vector3(-1.35, 1.42, 0), Vector3(1.35, 1.42, 0), 0.012, trim)
	if not style.get("rain", false):
		var x0 := -1.1
		for cloth in [["accent", 0.42, 0.5], ["paper", 0.62, 0.72], ["fabric", 0.36, 0.44], ["yellow", 0.42, 0.52]]:
			p.kind = Paint.WAG
			p.data = Vector2(x0, 0.012)
			p.bar(Vector3(x0 + cloth[1] / 2.0, 1.42 - cloth[2], 0), Vector3(cloth[1], cloth[2], 0.02), c(cloth[0]))
			p.kind = Paint.PLAIN
			x0 += cloth[1] + 0.1
	p.end()

func veg_bed(x: float, z: float, turn := 0.0) -> void:
	p.stand(x, z, turn)
	p.brick(Vector3.ZERO, Vector3(1.9, 0.2, 0.85), wood, 0.02)
	p.brick(Vector3(0, 0.02, 0), Vector3(1.78, 0.2, 0.73), c("soil"), 0.02)
	p.kind = Paint.LEAF
	for i in 12:
		var at := Vector3(-0.75 + 0.3 * (i % 6), 0.26, -0.17 if i < 6 else 0.17)
		p.puff_at(at, Vector3(0.1, 0.09, 0.1), c("leaf").lightened(0.08 * (i % 3)) if season != "winter" else c("soil"))
	p.kind = Paint.PLAIN
	if season == "autumn":
		for i in 3: p.puff_at(Vector3(-0.5 + i * 0.45, 0.28, 0.05), Vector3(0.15, 0.12, 0.15), Color("#d97f35"))
	p.end()

func swing_set(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(2.2, 1.2), 1.75, turn)
	for s: float in [-1.0, 1.0]:
		for q: float in [-0.5, 0.5]: p.limb(Vector3(s * 1.0, 0, q), Vector3(s * 0.9, 1.65, 0), 0.04, 0.035, c("accent"))
	p.limb(Vector3(-0.98, 1.65, 0), Vector3(0.98, 1.65, 0), 0.04, 0.04, c("accent"))
	for s: float in [-0.42, 0.42]:
		for q: float in [-0.14, 0.14]: p.beam(Vector3(s + q, 1.65, 0), Vector3(s + q, 0.42, 0.06), 0.014, dark)
		p.brick(Vector3(s, 0.4, 0.06), Vector3(0.36, 0.05, 0.2), c("yellow"), 0.02)
	p.end()

func slide(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(0.8, 2.4), 1.5, turn)
	p.brick(Vector3(0, 0.95, -0.7), Vector3(0.6, 0.07, 0.6), c("yellow"), 0.02)
	for s: float in [-0.26, 0.26]:
		for q: float in [-0.95, -0.45]: p.bar(Vector3(s, 0, q), Vector3(0.06, 1.45, 0.06), c("accent2"))
	for i in 4: p.bar(Vector3(0, 0.2 + i * 0.22, -1.02), Vector3(0.5, 0.05, 0.05), c("accent2"))
	p.brick(Vector3(0, 0.49, 0.34), Vector3(0.52, 0.06, 1.75), c("accent"), 0.02, Vector3(0.55, 0, 0))
	for s: float in [-0.27, 0.27]: p.brick(Vector3(s, 0.52, 0.34), Vector3(0.05, 0.13, 1.75), c("accent").darkened(0.1), 0.02, Vector3(0.55, 0, 0))
	p.end()

func hoop(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(0.9, 0.9), 2.65, turn)
	p.brick(Vector3(0, 0, -0.1), Vector3(0.7, 0.16, 0.5), dark, 0.05)
	p.limb(Vector3(0, 0.1, -0.1), Vector3(0, 2.0, 0), 0.05, 0.045, c("metal2"))
	p.brick(Vector3(0, 1.9, 0.08), Vector3(1.1, 0.72, 0.05), c("plastic"), 0.02)
	p.bar(Vector3(0, 2.02, 0.11), Vector3(0.4, 0.3, 0.01), c("accent"))
	p.bar(Vector3(0, 2.05, 0.115), Vector3(0.34, 0.24, 0.01), c("plastic"))
	var ring := []
	for i in 12: ring.append(Vector3(cos(i * TAU / 12.0) * 0.21, 1.98, 0.35 + sin(i * TAU / 12.0) * 0.21))
	p.wire(ring, 0.018, c("accent"), true)
	for i in 8:
		var a := i * TAU / 8.0
		p.beam(Vector3(cos(a) * 0.21, 1.98, 0.35 + sin(a) * 0.21), Vector3(cos(a + 0.3) * 0.13, 1.68, 0.35 + sin(a + 0.3) * 0.13), 0.01, c("paper"))
	p.end()

func wood_pile(x: float, z: float, turn: float) -> void:
	p.stand(x, z, turn)
	for row in 3:
		for i in 5 - row:
			p.drum(Vector3((i - (4 - row) / 2.0) * 0.23, 0.11 + row * 0.2, -0.4), 0.11, 0.11, 0.8, wood.darkened(0.08 * ((i + row) % 3)), Vector3(PI / 2, 0, 0), 8)
	p.end()

func tires(x: float, z: float) -> void:
	p.stand(x, z)
	for i in 3: p.wire(range(12).map(func(q: int): return Vector3(cos(q * TAU / 12.0) * 0.2 + 0.02 * i, 0.09 + i * 0.17, sin(q * TAU / 12.0) * 0.2)), 0.09, dark, true)
	p.end()

func crates(x: float, z: float, turn: float, count := 3) -> void:
	p.stand(x, z, turn)
	for i in count:
		var s := 0.5 - 0.06 * i
		p.brick(Vector3(0.55 * (i % 2) - 0.2, 0.5 if i == 2 else 0.0, 0.1 * i), Vector3(s, s, s), wood.lightened(0.04 * i), 0.02, Vector3(0, 0.2 * i, 0))
	p.end()

func pallet(x: float, z: float, turn: float, load := Color.TRANSPARENT) -> void:
	p.stand(x, z, turn)
	for i in 4: p.bar(Vector3(0, 0.09, -0.36 + i * 0.24), Vector3(1.0, 0.04, 0.17), wood)
	for i in 3: p.bar(Vector3(-0.42 + i * 0.42, 0, 0), Vector3(0.1, 0.09, 0.9), wood.darkened(0.15))
	if load.a > 0.0:
		for i in 4: p.brick(Vector3(-0.24 + 0.48 * (i % 2), 0.13, -0.2 + 0.4 * floorf(i / 2.0)), Vector3(0.45, 0.42, 0.37), load, 0.03)
		p.brick(Vector3(0.05, 0.55, 0), Vector3(0.6, 0.34, 0.5), load.lightened(0.06), 0.03, Vector3(0, 0.2, 0))
	p.end()

func container(x: float, z: float, turn: float, color: Color, stack := 0) -> void:
	p.stand(x, z, turn, p.level + stack * 1.45)
	p.brick(Vector3(0, 0.02, 0), Vector3(1.5, 1.42, 3.6), color, 0.03)
	for s: float in [-1.0, 1.0]:
		for i in 12: p.bar(Vector3(s * 0.755, 0.14, -1.6 + i * 0.29), Vector3(0.03, 1.18, 0.12), color.darkened(0.09))
		p.bar(Vector3(0.0, 0.1, s * 1.8), Vector3(1.36, 1.26, 0.03), color.darkened(0.12))
		for i in 4: p.bar(Vector3(-0.5 + i * 0.33, 0.14, s * 1.82), Vector3(0.035, 1.18, 0.03), trim.darkened(0.25))

func barrel(x: float, z: float, color: Color) -> void:
	p.stand(x, z)
	p.drum(Vector3.ZERO, 0.2, 0.2, 0.55, color, Vector3.ZERO, 12)
	for y in [0.0, 0.26, 0.52]: p.drum(Vector3(0, y, 0), 0.215, 0.215, 0.04, color.darkened(0.15), Vector3.ZERO, 12)
	p.end()

## A table of solar panels leaning toward +z.
func solar_table(x: float, z: float, turn: float, w := 3.0) -> void:
	p.stand(x, z, turn)
	for s: float in [-0.35, 0.35]:
		p.bar(Vector3(s * w, 0, -0.35), Vector3(0.06, 0.75, 0.06), c("metal"))
		p.bar(Vector3(s * w, 0, 0.3), Vector3(0.06, 0.35, 0.06), c("metal"))
	p.brick(Vector3(0, 0.52, 0), Vector3(w, 0.05, 1.3), c("metal").lightened(0.1), 0.01, Vector3(0.45, 0, 0))
	p.kind = Paint.SOLAR
	var up := Basis(Vector3.RIGHT, 0.45)
	p.pane(Vector3(0, 0.545, 0) + up * Vector3(0, 0.03, 0.62), Vector2(w - 0.06, 1.24), Color("#274468").lerp(Color(style.bg_bottom), 0.15), Vector3(0.45 - PI / 2, 0, 0), Vector2(roundf(w * 2.0), 3))
	p.end()

## A lattice tower for power lines. Returns where the wires hang.
func pylon(x: float, z: float, turn: float, high := 5.2) -> Array:
	p.begin(x, z, Vector2(1.0, 1.0), high, turn)
	var grey := c("metal").lerp(stone, 0.25).darkened(0.1)
	var rings := [[0.0, 0.5], [0.3, 0.34], [0.55, 0.22], [0.78, 0.13], [1.0, 0.04]]
	for i in 4:
		for q in 4:
			var a := Vector3(1 if q % 2 else -1, 0, 1 if q > 1 else -1)
			var b := Vector3(-a.x, 0, a.z) if (q == 0 or q == 3) else Vector3(a.x, 0, -a.z)
			var low := Vector3(0, rings[i][0] * high, 0)
			var top := Vector3(0, rings[i + 1][0] * high, 0)
			p.beam(low + a * rings[i][1], top + a * rings[i + 1][1], 0.05, grey)
			p.beam(low + a * rings[i][1], top + b * rings[i + 1][1], 0.025, grey)
			p.beam(top + a * rings[i + 1][1], top + b * rings[i + 1][1], 0.025, grey)
	var hang := []
	for y in [0.74, 0.9]:
		p.beam(Vector3(-1.05, y * high, 0), Vector3(1.05, y * high, 0), 0.055, grey)
		for s: float in [-1.0, 1.0]:
			p.beam(Vector3(s * 1.0, y * high, 0), Vector3(0, (y + 0.07) * high, 0), 0.025, grey)
			p.bar(Vector3(s * 1.0, y * high - 0.24, 0), Vector3(0.05, 0.24, 0.05), c("accent").darkened(0.2))
			hang.append(p.place * Vector3(s * 1.0, y * high - 0.24, 0))
	p.end()
	return hang

## A wire that hangs through between two points.
func cable(a: Vector3, b: Vector3, dip := 0.5) -> void:
	p.stand(0, 0, 0, 0)
	var last := a
	for i in range(1, 9):
		var t := i / 8.0
		var next := a.lerp(b, t) - Vector3(0, dip * 4.0 * t * (1.0 - t), 0)
		p.beam(last, next, 0.018, dark)
		last = next
	p.end()

func transformer(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(1.5, 1.2), 1.9, turn)
	p.brick(Vector3.ZERO, Vector3(1.6, 0.12, 1.3), stone, 0.02)
	p.brick(Vector3(0, 0.12, 0), Vector3(1.1, 0.9, 0.75), c("metal").lerp(c("accent2"), 0.25), 0.05)
	for i in 6: p.bar(Vector3(-0.45 + i * 0.18, 0.2, 0.44), Vector3(0.05, 0.72, 0.14), c("metal2"))
	for i in 3:
		p.drum(Vector3(-0.34 + i * 0.34, 1.0, 0), 0.07, 0.05, 0.42, soft(c("accent"), 0.1), Vector3.ZERO, 8)
		for y in 3: p.drum(Vector3(-0.34 + i * 0.34, 1.06 + y * 0.12, 0), 0.1, 0.1, 0.03, soft(c("accent"), 0.1).lightened(0.1), Vector3.ZERO, 8)
	p.end()

func cooling_tower(x: float, z: float, high := 6.0, y := NAN) -> void:
	p.begin(x, z, Vector2(high * 0.95, high * 0.95), high, 0.0, y)
	var k := high / 6.0
	p.lathe([Vector2(2.75, 0) * k, Vector2(2.35, 1.4) * k, Vector2(1.85, 3.4) * k, Vector2(1.72, 4.4) * k, Vector2(1.95, 6.0) * k, Vector2(1.8, 5.95) * k, Vector2(1.6, 4.8) * k], stone.lightened(0.12))
	p.drum(Vector3(0, high * 0.955, 0), 1.93 * k, 1.95 * k, 0.16, c("accent"), Vector3.ZERO, 24)
	for i in 3: p.smokes.append([p.place * Vector3((i - 1) * 0.6 * k, high * 0.98, 0.3 * (i % 2)), 3.4 * k, 5.0, 2.6, p.thing])
	p.end()

func smokestack(x: float, z: float, high: float, y := NAN) -> void:
	p.begin(x, z, Vector2(1.0, 1.0), high, 0.0, y)
	var part := high / 5.0
	for i in 5: p.drum(Vector3(0, i * part, 0), 0.52 - i * 0.05, 0.47 - i * 0.05, part, soft(c("brick"), 0.15) if i % 2 == 0 or i < 2 else trim.darkened(0.1), Vector3.ZERO, 14)
	p.smokes.append([p.place * Vector3(0, high + 0.1, 0), 1.3, 3.6, 2.0, p.thing])
	p.end()

func silo(x: float, z: float, high: float, color: Color) -> void:
	p.begin(x, z, Vector2(1.7, 1.7), high + 0.6)
	p.drum(Vector3.ZERO, 0.85, 0.85, high, color, Vector3.ZERO, 18)
	p.puff_at(Vector3(0, high, 0), Vector3(0.85, 0.5, 0.85), color.darkened(0.08))
	for i in 4: p.drum(Vector3(0, high * (0.2 + 0.2 * i), 0), 0.875, 0.875, 0.05, color.darkened(0.15), Vector3.ZERO, 18)
	p.end()


# --- Things that move, each one mesh around the origin ---------------------------------------------

func _wheels(half: float, zs: Array, r: float) -> void:
	for z in zs:
		for s: float in [-1.0, 1.0]:
			p.drum(Vector3(s * half - 0.08, r, z), r, r, 0.16, dark.darkened(0.25), Vector3(0, 0, -PI / 2), 12)
			p.drum(Vector3(s * half - (0.085 if s > 0 else 0.085), r, z), r * 0.5, r * 0.5, 0.17, c("metal").lightened(0.15), Vector3(0, 0, -PI / 2), 8)

## Parked cars have their lights off.
func _lights(half: float, y: float, front: float, back: float, parked := false) -> void:
	for s: float in [-1.0, 1.0]:
		p.kind = Paint.LAMP if not parked else Paint.PLAIN
		p.puff_at(Vector3(s * half, y, front), Vector3(0.1, 0.08, 0.05), Color("#fff0cf"))
		p.kind = Paint.TAIL if not parked else Paint.PLAIN
		p.puff_at(Vector3(s * half, y + 0.02, back), Vector3(0.11, 0.07, 0.045), Color("#c93a30"))
	p.kind = Paint.PLAIN

## A small round car. paint_at: a fixed color, or transparent for one that takes the color of its instance.
func car(paint_at := Color.TRANSPARENT, long := 1.22) -> void:
	var body := func() -> void: p.kind = Paint.PAINT if paint_at.a == 0.0 else Paint.PLAIN
	var tone := paint_at if paint_at.a > 0.0 else Color.WHITE
	body.call()
	p.puff_at(Vector3(0, 0.45, 0), Vector3(0.58, 0.27, long), tone, 4.2)
	p.puff_at(Vector3(0, 0.98, -0.14), Vector3(0.45, 0.09, long * 0.46), tone, 3.4)
	p.kind = Paint.CAR_GLASS
	p.puff_at(Vector3(0, 0.76, -0.12), Vector3(0.49, 0.28, long * 0.58), Color("#33454f"), 3.4)
	p.kind = Paint.PLAIN
	p.brick(Vector3(0, 0.2, 0), Vector3(1.1, 0.14, long * 2.0 - 0.02), dark, 0.05)
	_wheels(0.5, [long * 0.6, -long * 0.6], 0.22)
	_lights(0.38, 0.5, long - 0.03, -long + 0.03, paint_at.a > 0.0)

func van(paint_at := Color.TRANSPARENT) -> void:
	p.kind = Paint.PAINT if paint_at.a == 0.0 else Paint.PLAIN
	var tone := paint_at if paint_at.a > 0.0 else Color.WHITE
	p.puff_at(Vector3(0, 0.86, -0.32), Vector3(0.64, 0.66, 1.18), tone, 6.0)
	p.puff_at(Vector3(0, 0.52, 0.72), Vector3(0.62, 0.32, 0.78), tone, 4.5)
	p.kind = Paint.CAR_GLASS
	p.puff_at(Vector3(0, 1.0, 0.72), Vector3(0.58, 0.32, 0.42), Color("#33454f"), 3.6)
	p.kind = Paint.PLAIN
	p.brick(Vector3(0, 0.62, -0.5), Vector3(1.3, 0.28, 1.4), c("paper"), 0.02)
	p.brick(Vector3(0, 0.2, 0), Vector3(1.16, 0.14, 2.9), dark, 0.05)
	_wheels(0.55, [0.92, -0.95], 0.24)
	_lights(0.42, 0.52, 1.47, -1.46, paint_at.a > 0.0)

func bus() -> void:
	var tone := c("yellow").lerp(c("accent"), 0.18)
	p.puff_at(Vector3(0, 0.98, 0), Vector3(0.72, 0.78, 2.35), tone, 7.0)
	p.puff_at(Vector3(0, 1.72, 0), Vector3(0.66, 0.1, 2.2), c("paper"), 4.0)
	p.kind = Paint.GLASS
	p.data = Vector2(0.05, 0.4)
	for i in 6:
		for s: float in [-1.0, 1.0]: p.pane(Vector3(s * 0.728, 0.95, -1.72 + i * 0.62), Vector2(0.5, 0.48), Color("#4d6571"), Vector3(0, s * PI / 2, 0))
	p.pane(Vector3(0, 0.85, 2.36), Vector2(1.1, 0.62), Color("#4d6571"))
	p.pane(Vector3(0, 0.95, -2.36), Vector2(1.0, 0.45), Color("#4d6571"), Vector3(0, PI, 0))
	p.kind = Paint.LAMP
	p.bar(Vector3(0, 1.5, 2.33), Vector3(0.8, 0.14, 0.03), c("fairy"))
	p.kind = Paint.PLAIN
	p.data = Vector2.ZERO
	p.brick(Vector3(0, 0.2, 0), Vector3(1.38, 0.18, 4.6), dark, 0.05)
	p.brick(Vector3(0, 0.6, 0), Vector3(1.475, 0.09, 4.3), c("accent2"), 0.02)
	_wheels(0.62, [1.45, -1.35], 0.27)
	_lights(0.5, 0.52, 2.33, -2.33)

## A lorry with a box. The cab takes the instance color.
func lorry(box: Color, paint_at := Color.TRANSPARENT) -> void:
	p.brick(Vector3(0, 0.55, -0.75), Vector3(1.4, 1.5, 3.3), box, 0.05)
	for s: float in [-1.0, 1.0]: p.brick(Vector3(s * 0.7, 1.0, -0.75), Vector3(0.03, 0.34, 2.9), c("accent2"), 0.01)
	p.kind = Paint.PAINT if paint_at.a == 0.0 else Paint.PLAIN
	p.puff_at(Vector3(0, 0.92, 1.62), Vector3(0.66, 0.68, 0.62), paint_at if paint_at.a > 0.0 else Color.WHITE, 5.0)
	p.kind = Paint.CAR_GLASS
	p.puff_at(Vector3(0, 1.17, 1.76), Vector3(0.6, 0.29, 0.52), Color("#33454f"), 4.0)
	p.kind = Paint.PLAIN
	p.brick(Vector3(0, 0.3, -0.15), Vector3(1.2, 0.2, 4.6), dark, 0.05)
	_wheels(0.58, [1.6, -1.4, -2.0], 0.28)
	_lights(0.45, 0.55, 2.24, -2.4, paint_at.a > 0.0)

func bicycle() -> void:
	var line := c("accent")
	for z: float in [-0.36, 0.36]: p.wire(range(14).map(func(q: int): return Vector3(0, 0.23 + sin(q * TAU / 14.0) * 0.21, z + cos(q * TAU / 14.0) * 0.21)), 0.02, dark, true)
	p.limb(Vector3(0, 0.23, -0.36), Vector3(0, 0.26, 0.0), 0.018, 0.018, line)
	p.limb(Vector3(0, 0.26, 0.0), Vector3(0, 0.5, -0.12), 0.018, 0.018, line)
	p.limb(Vector3(0, 0.26, 0.0), Vector3(0, 0.52, 0.27), 0.018, 0.018, line)
	p.limb(Vector3(0, 0.48, -0.1), Vector3(0, 0.5, 0.26), 0.018, 0.018, line)
	p.limb(Vector3(0, 0.23, 0.36), Vector3(0, 0.62, 0.26), 0.018, 0.018, line)
	p.limb(Vector3(-0.17, 0.63, 0.24), Vector3(0.17, 0.63, 0.24), 0.018, 0.018, dark)
	p.puff_at(Vector3(0, 0.53, -0.13), Vector3(0.06, 0.03, 0.11), dark)
	p.brick(Vector3(0, 0.46, -0.42), Vector3(0.24, 0.2, 0.22), wood, 0.03)
	p.kind = Paint.LAMP
	p.puff_at(Vector3(0, 0.55, 0.32), Vector3.ONE * 0.035, Color("#fff0cf"))
	p.kind = Paint.PLAIN

## Four legs swing in pairs, see the shader.
func dog(fur: Color) -> void:
	p.kind = Paint.SKIN
	p.rig = [PackedFloat32Array([0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0])]
	p.puff_at(Vector3(0, 0.3, 0), Vector3(0.1, 0.105, 0.21), fur, 2.4)
	p.puff_at(Vector3(0, 0.45, 0.21), Vector3(0.095, 0.09, 0.09), fur)
	p.puff_at(Vector3(0, 0.42, 0.31), Vector3(0.05, 0.045, 0.07), fur.lightened(0.2))
	p.puff_at(Vector3(0, 0.44, 0.375), Vector3.ONE * 0.022, dark)
	for s: float in [-1.0, 1.0]:
		p.puff_at(Vector3(s * 0.09, 0.45, 0.19), Vector3(0.03, 0.08, 0.05), fur.darkened(0.25))
		p.puff_at(Vector3(s * 0.045, 0.475, 0.285), Vector3.ONE * 0.014, dark)
	p.puff_at(Vector3(0, 0.36, 0.13), Vector3(0.085, 0.09, 0.05), c("accent"))
	for q in 4:
		var z := 0.13 if q < 2 else -0.13
		p.rig = [PackedFloat32Array([0.28, z, 0.55, PI * float(q in [1, 2])]), PackedFloat32Array([0, 0, 0, 0])]
		p.limb(Vector3(0.06 if q % 2 else -0.06, 0.27, z), Vector3(0.06 if q % 2 else -0.06, 0.03, z), 0.035, 0.03, fur)
	p.rig = [PackedFloat32Array([0.36, -0.19, 0.5, 0.0]), PackedFloat32Array([0, 0, 0, 0])]
	p.limb(Vector3(0, 0.36, -0.19), Vector3(0, 0.52, -0.27), 0.026, 0.016, fur)
	p.rig = []
	p.kind = Paint.PLAIN

func bird(tone: Color) -> void:
	p.puff_at(Vector3(0, 0, 0), Vector3(0.05, 0.045, 0.13), tone)
	p.puff_at(Vector3(0, 0.03, 0.12), Vector3(0.04, 0.038, 0.045), tone)
	p.drum(Vector3(0, 0.028, 0.15), 0.014, 0.002, 0.05, c("yellow"), Vector3(PI / 2, 0, 0), 5)
	p.kind = Paint.WING
	for s: float in [-1.0, 1.0]:
		var v := PackedVector3Array([Vector3(s * 0.02, 0.02, 0.06), Vector3(s * 0.2, 0.02, 0.04), Vector3(s * 0.36, 0.02, -0.05), Vector3(s * 0.02, 0.02, -0.07)])
		var n := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		p.add([v, n, PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 2, 1, 0, 3, 2])], Transform3D.IDENTITY, tone.lightened(0.12))
	p.kind = Paint.PLAIN

func umbrella() -> void:
	p.beam(Vector3(0, -0.45, 0), Vector3(0, 0.36, 0), 0.02, dark)
	p.kind = Paint.PAINT
	for i in 8:
		var a := i * TAU / 8.0
		var b := (i + 1) * TAU / 8.0
		var ring := func(t: float, r: float, y: float) -> Vector3: return Vector3(cos(t) * r, y, sin(t) * r)
		var v := PackedVector3Array([Vector3(0, 0.36, 0), ring.call(a, 0.3, 0.27), ring.call(b, 0.3, 0.27), ring.call(a, 0.5, 0.1), ring.call(b, 0.5, 0.1)])
		var n := PackedVector3Array([Vector3.UP, ring.call(a, 0.6, 0.8), ring.call(b, 0.6, 0.8), ring.call(a, 0.9, 0.4), ring.call(b, 0.9, 0.4)])
		p.add([v, n, PackedInt32Array([0, 1, 2, 1, 3, 4, 1, 4, 2, 0, 2, 1, 1, 4, 3, 1, 2, 4])], Transform3D.IDENTITY, Color.WHITE)
	p.kind = Paint.PLAIN

## The three blades and the hub of a wind turbine, turning around z.
func blades(r: float) -> void:
	p.puff_at(Vector3(0, 0, 0.05), Vector3(0.14, 0.14, 0.2) * r * 0.45, trim)
	for i in 3:
		var turned := Basis(Vector3.BACK, i * TAU / 3.0)
		p.add(Paint.soft_box(Vector3(0.2, 1.0, 0.05), 0.02), Transform3D(turned * Basis.from_scale(Vector3(r * 0.4, r * 0.93, 1)) * Basis(Vector3.UP, 0.3), turned * Vector3(0.03 * r, r * 0.5, 0.05)), trim)

func locomotive() -> void:
	var tone := c("accent")
	p.puff_at(Vector3(0, 1.1, 0.1), Vector3(0.68, 0.78, 2.1), tone, 7.0)
	p.brick(Vector3(0, 0.75, 0.1), Vector3(1.42, 0.22, 4.1), c("paper"), 0.03)
	p.kind = Paint.CAR_GLASS
	p.puff_at(Vector3(0, 1.45, 1.75), Vector3(0.56, 0.24, 0.42), Color("#33454f"), 4.5)
	p.kind = Paint.PLAIN
	for i in 5: p.bar(Vector3(0, 1.15, -1.3 + i * 0.42), Vector3(1.4, 0.4, 0.2), dark)
	p.brick(Vector3(0, 0.3, 0), Vector3(1.2, 0.3, 4.2), dark, 0.05)
	_wheels(0.5, [1.5, 1.0, -1.0, -1.5], 0.22)
	_lights(0.42, 0.62, 2.18, -2.0)

func wagon(sort: int) -> void:
	p.brick(Vector3(0, 0.36, 0), Vector3(1.3, 0.16, 4.1), dark, 0.03)
	_wheels(0.5, [1.5, 1.05, -1.05, -1.5], 0.2)
	match sort:
		0: p.brick(Vector3(0, 0.52, 0), Vector3(1.34, 1.3, 3.9), c("accent2"), 0.05)
		1:
			p.brick(Vector3(0, 0.52, 0), Vector3(1.3, 0.75, 3.8), soft(c("brick"), 0.2), 0.04)
			for i in 5: p.puff_at(Vector3(0.1 * (i % 2), 1.26, -1.4 + i * 0.7), Vector3(0.55, 0.28, 0.5), dark.lightened(0.1))
		_:
			p.drum(Vector3(0, 1.08, -1.85), 0.58, 0.58, 3.7, c("plastic").darkened(0.12), Vector3(PI / 2, 0, 0), 16)
			p.drum(Vector3(0, 1.55, 0), 0.2, 0.2, 0.2, dark, Vector3.ZERO, 10)
	if sort == 0:
		for s: float in [-1.0, 1.0]:
			for i in 9: p.bar(Vector3(s * 0.67, 0.6, -1.7 + i * 0.42), Vector3(0.03, 1.12, 0.08), c("accent2").darkened(0.12))

func forklift() -> void:
	var tone := c("yellow")
	p.puff_at(Vector3(0, 0.48, -0.25), Vector3(0.38, 0.26, 0.55), tone, 4.5)
	p.brick(Vector3(0, 0.68, -0.2), Vector3(0.4, 0.1, 0.36), dark, 0.03)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.5, 0.2]: p.bar(Vector3(s * 0.33, 0.6, z), Vector3(0.05, 0.85, 0.05), dark)
		p.bar(Vector3(s * 0.2, 0.1, 0.42), Vector3(0.06, 1.5, 0.08), dark)
		p.bar(Vector3(s * 0.2, 0.3, 0.8), Vector3(0.09, 0.04, 0.75), dark.lightened(0.15))
	p.brick(Vector3(0, 1.43, -0.15), Vector3(0.74, 0.07, 0.8), tone, 0.02)
	_wheels(0.34, [0.18, -0.55], 0.18)
	for i in 3: p.bar(Vector3(0, 0.34, 0.6 + i * 0.22), Vector3(0.8, 0.05, 0.16), wood)
	p.brick(Vector3(-0.02, 0.39, 0.82), Vector3(0.62, 0.42, 0.56), wood.lightened(0.1), 0.03)
	p.kind = Paint.LAMP
	p.puff_at(Vector3(0.2, 1.55, 0.1), Vector3.ONE * 0.06, c("accent"))
	p.kind = Paint.PLAIN
	# The driver.
	p.puff_at(Vector3(0, 0.95, -0.18), Vector3(0.17, 0.22, 0.14), c("accent"), 2.5)
	p.puff_at(Vector3(0, 1.2, -0.16), Vector3(0.14, 0.14, 0.14), Color("#d9a27c"))
	p.puff_at(Vector3(0, 1.28, -0.16), Vector3(0.155, 0.1, 0.16), c("yellow").lightened(0.15))

## A hut for the guard and a barrier that is always open.
func gate_hut(x: float, z: float, turn: float) -> void:
	p.begin(x, z, Vector2(1.6, 1.4), 1.95, turn)
	p.brick(Vector3.ZERO, Vector3(1.3, 1.7, 1.1), c("wall"), 0.04)
	p.brick(Vector3(0, 1.68, 0), Vector3(1.6, 0.13, 1.4), c("accent2"), 0.04)
	window(Vector3(0, 0.85, 0.55), 0.85, 0.6)
	p.brick(Vector3(1.0, 0, 0.5), Vector3(0.24, 0.7, 0.24), c("yellow"), 0.03)
	for i in 5: p.brick(Vector3(1.0, 0.72 + i * 0.4, 0.5), Vector3(0.09, 0.4, 0.09), c("paper") if i % 2 else c("accent"), 0.01)
	p.end()

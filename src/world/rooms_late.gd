extends RefCounted
## Decoration for the office suite, the warehouse and the data center. rooms.gd builds the shell.
## Wall space: x runs along the wall from its middle, y is up, +z points into the room.
## On wall z0, room x = wall x + width / 2. On wall x0, room z = depth / 2 - wall x.

const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const PetModel := preload("res://src/world/pet_model.gd")
const Pets := preload("res://src/core/pets.gd")
const Rooms := preload("res://src/world/rooms.gd")
const Styled := preload("res://src/world/rooms_styled.gd")

## Returns where the lamps hang.
static func decorate(k: Kit, root: Node3D, walls: Dictionary, room: Dictionary) -> Array:
	var w := float(room.size[0])
	var d := float(room.size[1])
	match room.id:
		"office": return _office(k, root, walls, w, d)
		"warehouse": return _warehouse(k, root, walls, w, d)
	return _datacenter(k, root, walls, w, d)


# --- Shared pieces --------------------------------------------------------------------------------

static func _node(parent: Node3D, pos: Vector3, turn := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = turn
	parent.add_child(n)
	return n

static func _mug(k: Kit, parent: Node3D, pos: Vector3, key := "accent") -> void:
	k.cyl(parent, 0.034, 0.075, pos, k.surface(key))
	k.cyl(parent, 0.028, 0.004, pos + Vector3(0, 0.073, 0), k.surface("soil"))
	k.box(parent, Vector3(0.022, 0.04, 0.012), pos + Vector3(0.042, 0.018, 0), k.surface(key), 0.004)

## A tall plant with a woven pot.
static func _tree(k: Kit, parent: Node3D, pos: Vector3, size := 1.0) -> void:
	var n := _node(parent, pos)
	n.scale = Vector3.ONE * size
	k.cyl(n, 0.15, 0.26, Vector3.ZERO, k.surface("fabric2"), 0.19)
	k.cyl(n, 0.18, 0.03, Vector3(0, 0.12, 0), k.surface("wood"))
	k.cyl(n, 0.17, 0.01, Vector3(0, 0.255, 0), k.surface("soil"))
	for i in 3:
		var stem := k.cyl(n, 0.016, 0.66 + 0.16 * i, Vector3(-0.05 + i * 0.05, 0.25, 0.03 * (i - 1)), k.surface("wood2"))
		stem.rotation.z = 0.1 - i * 0.1
	for i in 13:
		var a := i * 2.4
		var y := 0.62 + 0.085 * float((i * 5) % 9)
		var r := 0.21 - 0.012 * float(i % 4)
		var leaf := k.ball(n, 0.13, Vector3(cos(a) * r, y, sin(a) * r), k.surface("leaf"), Vector3(1.25, 0.28, 0.75))
		leaf.rotation = Vector3(0.0, -a, 0.35)

## A lamp shade on a cord or arm. The light itself comes from the list of lamps.
static func _shade(k: Kit, parent: Node3D, pos: Vector3, radius: float, key := "accent") -> void:
	k.cyl(parent, radius, radius * 0.75, pos, k.surface(key), radius * 0.3)
	k.cyl(parent, radius * 0.86, 0.012, pos - Vector3(0, 0.008, 0), k.led("yellow", 0))

static func _frame(k: Kit, wall: Node3D, x: float, y: float, w: float, h: float, inside: Material, border := "wood") -> void:
	k.box(wall, Vector3(w + 0.07, h + 0.07, 0.025), Vector3(x, y - 0.035, 0.012), k.surface(border), 0.008)
	k.box(wall, Vector3(w, h, 0.01), Vector3(x, y, 0.024), inside, 0.0)

static func _line(k: Kit, parent: Node3D, a: Vector2, b: Vector2, z: float, mat: Material, thick := 0.012) -> void:
	var mid := (a + b) / 2.0
	var bar := k.box(parent, Vector3(a.distance_to(b), thick, 0.004), Vector3.ZERO, mat, 0.0)
	bar.position = Vector3(mid.x, mid.y, z)
	bar.rotation.z = (b - a).angle()

static func _monitor(k: Kit, parent: Node3D, pos: Vector3, w: float, mode: int, turn := 0.0) -> void:
	var n := _node(parent, pos, turn)
	k.box(n, Vector3(0.18, 0.012, 0.13), Vector3.ZERO, k.surface("dark"), 0.004)
	k.box(n, Vector3(0.03, 0.14, 0.02), Vector3(0, 0, -0.02), k.surface("dark"), 0.004)
	k.box(n, Vector3(w, w * 0.6, 0.02), Vector3(0, 0.12, 0), k.surface("dark"), 0.006)
	k.quad(n, Vector2(w - 0.03, w * 0.6 - 0.03), Vector3(0, 0.12 + w * 0.3, 0.012), k.screen(mode))

static func _chair(k: Kit, parent: Node3D, pos: Vector3, turn: float, key: String) -> void:
	var n := _node(parent, pos, turn)
	for i in 5:
		var foot := k.box(n, Vector3(0.24, 0.025, 0.035), Vector3(cos(i * TAU / 5.0) * 0.12, 0.02, sin(i * TAU / 5.0) * 0.12), k.surface("dark"), 0.006)
		foot.rotation.y = -i * TAU / 5.0
	k.cyl(n, 0.022, 0.36, Vector3(0, 0.03, 0), k.metal())
	k.box(n, Vector3(0.42, 0.08, 0.4), Vector3(0, 0.38, 0), k.surface(key), 0.035)
	var back := k.box(n, Vector3(0.4, 0.46, 0.07), Vector3(0, 0.5, -0.2), k.surface(key), 0.03)
	back.rotation.x = -0.12


# --- Office suite ---------------------------------------------------------------------------------

static func _office(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> Array:
	var z := walls.z0 as Node3D
	var x0 := walls.x0 as Node3D
	# Three panorama windows with the city behind them.
	for i in 3:
		_city_window(k, z, -4.05 + i * 2.78, 0.82, 2.5, 1.52)
	k.text(k.own(z, "Lettering"), "EST. IN A BEDROOM", Vector3(-1.27, 2.56, 0.02), 0.2, k.surface("accent"))
	# Things that collect on window sills.
	Rooms._plant(k, k.own(z, "Little Plant", "still"), Vector3(-3.1, 0.8, 0.1), 1.0)
	Rooms._plant(k, k.own(z, "Little Plant", "still"), Vector3(-0.25, 0.8, 0.1), 1.15)
	Rooms._books(k, k.own(z, "Books", "still"), Vector3(0.72, 0.8, 0.1), 6)
	_mug(k, k.own(z, "Mug", "still"), Vector3(2.2, 0.8, 0.12), "yellow")
	Rooms._fairy_lights(k, k.own(z, "Fairy Lights", "string"), -5.4, 3.3, 2.46, 6)

	_meeting_corner(k, Kit.fix(root, "meeting", "Meeting Corner", "floor", {"lamp": 0}))
	Rooms._poster(k, k.own(z, "Poster"), Vector3(4.45, 1.2, 0.01), 0.6, 0.85)
	_coffee_corner(k, root, x0, d)
	_whiteboard(k, k.own(x0, "Whiteboard"), 0.55, 1.0)

	# The first dollar, a clock, and the employee of the month.
	var dollar := k.own(x0, "First Dollar")
	_frame(k, dollar, 2.15, 1.62, 0.34, 0.2, k.surface("leaf"))
	k.cyl(dollar, 0.05, 0.006, Vector3.ZERO, k.surface("paper")).transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(2.15, 1.72, 0.032))
	var best := k.own(x0, "Employee of the Month")
	_frame(k, best, 2.62, 1.42, 0.32, 0.4, k.surface("accent2"))
	var star := PetModel.portrait(k, k.pet)
	star.name = "SpinFace"      # It keeps its own mesh.
	star.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.2)), Vector3(2.62, 1.585, 0.035))
	best.add_child(star)
	k.text(best, "EMPLOYEE OF THE MONTH", Vector3(2.62, 1.38, 0.02), 0.04, k.surface("dark"))
	var time := k.own(x0, "Clock")
	var clock := k.cyl(time, 0.17, 0.03, Vector3.ZERO, k.surface("plastic"))
	clock.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-1.05, 2.3, 0.015))
	var rim := k.cyl(time, 0.19, 0.02, Vector3.ZERO, k.surface("dark"))
	rim.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-1.05, 2.3, 0.01))
	_line(k, time, Vector2(-1.05, 2.3), Vector2(-1.05, 2.42), 0.034, k.surface("dark"))
	_line(k, time, Vector2(-1.05, 2.3), Vector2(-0.97, 2.27), 0.034, k.surface("accent"))
	return [Vector3(10.0, 1.75, 1.0), Vector3(0.85, 1.7, 5.9), Vector3(5.0, 2.3, 3.6)]

static func _city_window(k: Kit, wall: Node3D, x: float, y: float, w: float, h: float) -> void:
	k.quad(wall, Vector2(w, h), Vector3(x, y + h / 2, 0.012), k.screen(21 if k.style.get("window", 2) == 3 else 20, "sky2", "sky", 1.1))
	var dark := k.surface("dark")
	for side in [-1, 1]:
		k.box(wall, Vector3(0.06, h + 0.1, 0.07), Vector3(x + side * (w / 2 + 0.02), y - 0.05, 0.025), dark, 0.01)
	for i in 2:
		k.box(wall, Vector3(0.035, h, 0.04), Vector3(x - w / 6.0 + i * w / 3.0, y, 0.02), dark, 0.0)
	k.box(wall, Vector3(w + 0.1, 0.06, 0.07), Vector3(x, y + h, 0.025), dark, 0.01)
	k.box(wall, Vector3(w + 0.2, 0.05, 0.24), Vector3(x, y - 0.07, 0.1), k.surface("wood"), 0.012)
	Rooms._sill(k, k.own(wall, "Window Decoration", "still"), x + w * 0.2, y - 0.02, 0.13, 1.1)

static func _whiteboard(k: Kit, wall: Node3D, x: float, y: float) -> void:
	k.box(wall, Vector3(2.3, 1.2, 0.03), Vector3(x, y, 0.015), k.metal(), 0.01)
	k.box(wall, Vector3(2.2, 1.1, 0.01), Vector3(x, y + 0.05, 0.032), k.surface("plastic"), 0.0)
	k.box(wall, Vector3(1.0, 0.025, 0.08), Vector3(x, y - 0.02, 0.05), k.metal(), 0.005)
	for i in 3:
		var pen := k.cyl(wall, 0.011, 0.12, Vector3.ZERO, k.surface(["accent", "accent2", "fabric"][i]))
		pen.position = Vector3(x - 0.3 + i * 0.2, y + 0.017, 0.06)
		pen.rotation.z = PI / 2
	# The network plan: internet, firewall, switch, racks.
	var f := 0.042
	var at := {"cloud": Vector2(x - 0.8, y + 0.86), "wall": Vector2(x - 0.8, y + 0.4), "switch": Vector2(x - 0.12, y + 0.4),
		"a": Vector2(x + 0.42, y + 0.82), "b": Vector2(x + 0.42, y + 0.48), "c": Vector2(x + 0.42, y + 0.14)}
	var ink := k.surface("fabric")
	for pair in [["cloud", "wall"], ["wall", "switch"], ["switch", "a"], ["switch", "b"], ["switch", "c"]]:
		_line(k, wall, at[pair[0]], at[pair[1]], f, ink)
	for i in 3:
		k.ball(wall, 0.1, Vector3(at.cloud.x - 0.1 + i * 0.1, at.cloud.y + (0.03 if i == 1 else 0.0), f), k.surface("accent2"), Vector3(1, 0.8, 0.06))
	k.box(wall, Vector3(0.2, 0.15, 0.008), Vector3(at.wall.x, at.wall.y - 0.075, f), k.surface("accent"), 0.0)
	k.box(wall, Vector3(0.26, 0.1, 0.008), Vector3(at.switch.x, at.switch.y - 0.05, f), ink, 0.0)
	for id in ["a", "b", "c"]:
		k.box(wall, Vector3(0.17, 0.22, 0.008), Vector3(at[id].x, at[id].y - 0.11, f), k.surface("dark"), 0.0)
		for j in 3:
			k.box(wall, Vector3(0.12, 0.022, 0.01), Vector3(at[id].x, at[id].y - 0.07 + j * 0.055, f), k.surface("yellow"), 0.0)
	k.text(wall, "PLAN: MORE", Vector3(x + 0.8, y + 0.95, f), 0.09, k.surface("accent"))
	_line(k, wall, Vector2(x + 0.58, y + 0.88), Vector2(x + 1.02, y + 0.89), f, k.surface("accent"))
	# Sticky notes.
	for i in 5:
		var note := k.box(wall, Vector3(0.12, 0.12, 0.004), Vector3(x + 0.7 + (i % 3) * 0.15, y + 0.52 - (i / 3) * 0.17, f), k.surface(["yellow", "accent", "leaf", "yellow", "accent2"][i]), 0.0)
		note.rotation.z = [0.08, -0.05, 0.03, -0.09, 0.06][i]

## A glass-walled corner with a round table, on tiles (9,0) to (10,1).
static func _meeting_corner(k: Kit, root: Node3D) -> void:
	var dark := k.surface("dark")
	var glass := k.glass()
	k.cyl(root, 0.82, 0.012, Vector3(10.05, 0.0, 0.98), k.surface("fabric2"))
	k.cyl(root, 0.72, 0.015, Vector3(10.05, 0.0, 0.98), k.surface("accent"))
	# Two glass walls with a gap for a door.
	for p in [Vector3(9.03, 0, 0.06), Vector3(9.03, 0, 1.0), Vector3(9.03, 0, 1.96), Vector3(10.0, 0, 1.96), Vector3(10.94, 0, 1.96)]:
		k.box(root, Vector3(0.045, 2.2, 0.045), p, dark, 0.008)
	k.box(root, Vector3(0.05, 0.05, 1.95), Vector3(9.03, 2.2, 1.0), dark, 0.008)
	k.box(root, Vector3(1.95, 0.05, 0.05), Vector3(9.99, 2.2, 1.96), dark, 0.008)
	k.box(root, Vector3(0.012, 2.1, 0.9), Vector3(9.03, 0.05, 0.53), glass, 0.0)
	k.box(root, Vector3(0.012, 2.1, 0.9), Vector3(9.03, 0.05, 1.48), glass, 0.0)
	k.box(root, Vector3(0.92, 2.1, 0.012), Vector3(10.47, 0.05, 1.96), glass, 0.0)
	# Frosted stripes so nobody walks into the glass. Again.
	for i in 2:
		k.box(root, Vector3(0.016, 0.03, 0.86), Vector3(9.03, 1.15 + i * 0.08, 0.53), k.surface("plastic"), 0.0)
		k.box(root, Vector3(0.016, 0.03, 0.86), Vector3(9.03, 1.15 + i * 0.08, 1.48), k.surface("plastic"), 0.0)
		k.box(root, Vector3(0.88, 0.03, 0.016), Vector3(10.47, 1.15 + i * 0.08, 1.96), k.surface("plastic"), 0.0)
	k.cyl(root, 0.24, 0.03, Vector3(10.05, 0.0, 0.98), dark)
	k.cyl(root, 0.035, 0.7, Vector3(10.05, 0.0, 0.98), dark)
	k.cyl(root, 0.46, 0.04, Vector3(10.05, 0.7, 0.98), k.surface("wood"))
	_mug(k, root, Vector3(9.82, 0.74, 1.14), "accent2")
	_mug(k, root, Vector3(10.32, 0.74, 0.82), "yellow")
	k.box(root, Vector3(0.24, 0.006, 0.17), Vector3(10.1, 0.74, 1.12), k.surface("paper"), 0.0).rotation.y = 0.3
	k.cyl(root, 0.1, 0.012, Vector3(10.02, 0.74, 0.88), k.surface("plastic"))
	for i in 4:
		k.ball(root, 0.03, Vector3(9.98 + (i % 2) * 0.07, 0.77, 0.85 + (i / 2) * 0.06), k.surface("wood2"), Vector3(1, 0.6, 1))
	_chair(k, root, Vector3(10.05, 0, 0.36), 0.0, "accent2")
	_chair(k, root, Vector3(9.42, 0, 1.12), 1.75, "fabric")
	_chair(k, root, Vector3(10.68, 0, 1.12), -1.75, "fabric")
	# Pendant lamp above the table.
	k.cyl(root, 0.008, 0.55, Vector3(10.05, 2.2, 0.98), dark)
	_shade(k, root, Vector3(10.05, 1.95, 0.98), 0.24, "yellow")
	_tree(k, root, Vector3(10.72, 0, 0.26), 0.82)

## Counter, coffee machine and water cooler on tiles (0,5) and (0,6).
static func _coffee_corner(k: Kit, root: Node3D, x0: Node3D, d: float) -> void:
	var own := Kit.fix(root, "coffee", "Coffee Counter", "floor")
	var c := _node(own, Vector3(0.36, 0, 5.72), PI / 2)     # +z points into the room, x toward -z
	k.box(c, Vector3(1.42, 0.8, 0.58), Vector3(0, 0.06, -0.02), k.surface("plastic"), 0.015)
	k.box(c, Vector3(1.38, 0.07, 0.5), Vector3(0, 0, -0.03), k.surface("dark"), 0.0)
	k.box(c, Vector3(1.5, 0.05, 0.66), Vector3(0, 0.86, 0.0), k.surface("wood"), 0.015)
	for i in 3:
		k.box(c, Vector3(0.43, 0.7, 0.015), Vector3(-0.465 + i * 0.465, 0.11, 0.275), k.surface("fabric2"), 0.01)
		k.box(c, Vector3(0.12, 0.018, 0.03), Vector3(-0.465 + i * 0.465, 0.72, 0.29), k.metal("yellow"), 0.005)
	# The coffee machine is the most reliable device in the building.
	k.box(c, Vector3(0.4, 0.42, 0.34), Vector3(-0.36, 0.91, -0.08), k.surface("accent"), 0.035)
	k.box(c, Vector3(0.3, 0.17, 0.12), Vector3(-0.36, 0.95, 0.08), k.surface("darker"), 0.01)
	k.box(c, Vector3(0.36, 0.035, 0.2), Vector3(-0.36, 0.91, 0.12), k.metal(), 0.008)
	k.box(c, Vector3(0.1, 0.05, 0.08), Vector3(-0.36, 1.1, 0.11), k.metal(), 0.008)
	_mug(k, c, Vector3(-0.36, 0.945, 0.13), "plastic")
	for i in 3:
		k.ball(c, 0.014, Vector3(-0.42 + i * 0.06, 1.25, 0.092), k.led("led_ok", 0) if i == 0 else k.surface("paper"))
	k.cyl(c, 0.11, 0.09, Vector3(-0.42, 1.33, -0.08), k.surface("wood2"), 0.12)
	# Mugs, cookies and a plant.
	for i in 4:
		_mug(k, c, Vector3(0.0 + (i % 2) * 0.1, 0.91 + (i / 2) * 0.078, -0.12), ["accent2", "yellow", "fabric", "accent"][i])
	k.cyl(c, 0.075, 0.15, Vector3(0.28, 0.91, -0.08), k.surface("fabric2"))
	k.cyl(c, 0.08, 0.025, Vector3(0.28, 1.06, -0.08), k.surface("wood"))
	Rooms._plant(k, c, Vector3(0.54, 0.91, -0.06), 1.1)
	# Water cooler next to it.
	var tank := _node(own, Vector3(0.3, 0, 6.68), PI / 2)
	k.box(tank, Vector3(0.32, 0.9, 0.32), Vector3.ZERO, k.surface("plastic"), 0.03)
	k.box(tank, Vector3(0.2, 0.16, 0.03), Vector3(0, 0.6, 0.155), k.surface("dark"), 0.008)
	k.cyl(tank, 0.06, 0.06, Vector3(0, 0.9, 0), k.surface("fabric"), 0.09)
	k.cyl(tank, 0.14, 0.34, Vector3(0, 0.95, 0), k.surface("led_busy", "", 0, 0.15))
	# Shelf, lamp and a word of motivation above the counter.
	var wx := d / 2.0 - 5.72
	var shelf := k.own(x0, "Coffee Shelf")
	k.box(shelf, Vector3(1.4, 0.035, 0.2), Vector3(wx, 1.72, 0.1), k.surface("wood"), 0.01)
	Rooms._books(k, shelf, Vector3(wx - 0.62, 1.755, 0.1), 5)
	for i in 3:
		k.cyl(shelf, 0.045, 0.12, Vector3(wx + 0.02 + i * 0.13, 1.755, 0.1), k.surface(["accent2", "fabric2", "yellow"][i]))
	Rooms._plant(k, shelf, Vector3(wx + 0.52, 1.755, 0.1), 0.9)
	k.text(k.own(x0, "Lettering"), "COFFEE FIRST, THEN UPTIME", Vector3(wx, 2.14, 0.02), 0.085, k.surface("wood2"))
	var lamp := Kit.fix(x0, "coffee lamp", "Wall Lamp", "wall", {"lamp": 1})
	k.box(lamp, Vector3(0.03, 0.03, 0.5), Vector3(wx, 2.52, 0.25), k.surface("dark"), 0.005)
	k.cyl(lamp, 0.006, 0.2, Vector3(wx, 2.32, 0.48), k.surface("dark"))
	_shade(k, lamp, Vector3(wx, 2.16, 0.48), 0.16, "accent2")


# --- Warehouse ------------------------------------------------------------------------------------

static func _warehouse(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> Array:
	var z := walls.z0 as Node3D
	var x0 := walls.x0 as Node3D
	# Painted lower band on every wall.
	for id in walls:
		var long: float = w if id.begins_with("z") else d
		k.box(walls[id], Vector3(long, 1.05, 0.02), Vector3(0, 0.0, 0.008), k.surface(Styled.of(k, "warehouse").get("band", "accent2")), 0.0)
		k.box(walls[id], Vector3(long, 0.05, 0.03), Vector3(0, 1.05, 0.012), k.surface("yellow"), 0.0)
	# Steel beams between the wall sheets.
	for i in 5:
		k.box(z, Vector3(0.12, 3.7, 0.09), Vector3(-w / 2 + 0.06 + i * (w - 0.12) / 4.0, 0, 0.04), k.surface("metal2"), 0.01)
	for i in 2:
		k.box(x0, Vector3(0.12, 3.7, 0.09), Vector3([-4.44, 0.0][i] if i == 0 else 4.44, 0, 0.04), k.surface("metal2"), 0.01)
	# Factory windows high up.
	for i in 3:
		_grid_window(k, z, -5.2 + i * 3.45, 2.1, 2.4, 1.05)
	k.text(k.own(z, "Lettering"), "HALL 05", Vector3(-1.75, 1.5, 0.05), 0.34, k.surface("wood2"))
	_days_board(k, k.own(z, "Safety Board"), 1.75, 1.35)
	Rooms._fairy_lights(k, k.own(z, "Fairy Lights", "string"), -6.8, 6.8, 3.4, 8)
	_dock_door(k, x0, -2.5)
	_hoop(k, k.own(x0, "Basketball Hoop"), 2.6)
	_pallet_rack(k, Kit.fix(root, "pallets", "Pallet Rack", "floor"), w)
	_forklift(k, Kit.fix(root, "forklift", "Forklift", "floor"), Vector3(0.95, 0, 7.05))
	# Fire extinguisher and a fuse box.
	var red := k.own(x0, "Fire Extinguisher")
	k.cyl(red, 0.075, 0.42, Vector3(0.35, 0.5, 0.12), k.surface("accent"))
	k.cyl(red, 0.03, 0.06, Vector3(0.35, 0.92, 0.12), k.surface("dark"))
	k.box(red, Vector3(0.2, 0.2, 0.012), Vector3(0.35, 1.2, 0.01), k.surface("accent"), 0.005)
	k.box(x0, Vector3(0.5, 0.75, 0.1), Vector3(1.15, 1.3, 0.05), k.surface("metal"), 0.015)
	k.quad(x0, Vector2(0.05, 0.05), Vector3(1.3, 1.92, 0.105), k.led("led_ok", 0))
	# Gooseneck lamps on both walls, and two hanging plants because someone insisted.
	var lamps := []
	for x in [-3.45, 0.05, 3.5]:
		_gooseneck(k, z, x)
	_gooseneck(k, x0, 1.0)
	for x in [-5.9, 5.55]:
		var pot := k.own(z, "Hanging Plant", "hanging")
		k.cyl(pot, 0.005, 0.5, Vector3(x, 2.9, 0.3), k.surface("dark"))
		k.box(pot, Vector3(0.02, 0.02, 0.32), Vector3(x, 3.4, 0.16), k.surface("dark"), 0.0)
		Rooms._plant(k, pot, Vector3(x, 2.62, 0.3), 1.7)
	lamps = [Vector3(3.55, 2.7, 1.4), Vector3(10.5, 2.7, 1.6), Vector3(7.05, 2.8, 1.2), Vector3(2.4, 2.6, 6.6)]
	# Painted floor lanes.
	var paint := k.surface("yellow")
	var lines := k.own(root, "Floor Markings", "still")
	for lane in [[Vector3(7.0, 0, 5.5), Vector2(13.6, 0.07)], [Vector3(7.9, 0, 8.45), Vector2(11.8, 0.07)], [Vector3(2.05, 0, 6.97), Vector2(0.07, 3.0)]]:
		k.box(lines, Vector3(lane[1].x, 0.004, lane[1].y), lane[0], paint, 0.0)
	for i in 9:
		var hatch := k.box(lines, Vector3(0.5, 0.0045, 0.08), Vector3(0.32 + i * 0.2, 0, 8.62), k.surface("yellow" if i % 2 == 0 else "darker"), 0.0)
		hatch.rotation.y = 0.8
	for i in 3:
		var tip := _node(lines, Vector3(5.0 + i * 3.4, 0, 7.0))
		k.box(tip, Vector3(0.7, 0.004, 0.09), Vector3.ZERO, paint, 0.0)
		for side in [-1, 1]:
			var arm := k.box(tip, Vector3(0.36, 0.004, 0.09), Vector3(0.26, 0, side * 0.115), paint, 0.0)
			arm.rotation.y = side * 0.75
	return lamps

static func _grid_window(k: Kit, wall: Node3D, x: float, y: float, w: float, h: float) -> void:
	k.quad(wall, Vector2(w, h), Vector3(x, y + h / 2, 0.012), k.screen(k.style.get("window", 2), "sky2", "sky", 1.15))
	var steel := k.surface("dark")
	for i in 6:
		k.box(wall, Vector3(0.05 if i in [0, 5] else 0.022, h + 0.05, 0.05), Vector3(x - w / 2 + i * w / 5.0, y - 0.025, 0.02), steel, 0.0)
	for i in 4:
		k.box(wall, Vector3(w + 0.05, 0.05 if i in [0, 3] else 0.022, 0.05), Vector3(x, y - 0.02 + i * h / 3.0, 0.02), steel, 0.0)

static func _gooseneck(k: Kit, wall: Node3D, x: float) -> void:
	var steel := k.surface("dark")
	k.cyl(wall, 0.07, 0.03, Vector3.ZERO, steel).transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 3.3, 0.02))
	var arm := k.cyl(wall, 0.022, 0.85, Vector3.ZERO, steel)
	arm.transform = Transform3D(Basis(Vector3.RIGHT, 1.35), Vector3(x, 3.38, 0.42))
	k.cyl(wall, 0.05, 0.16, Vector3(x, 3.32, 0.84), steel)
	_shade(k, wall, Vector3(x, 3.1, 0.84), 0.3, "accent")

static func _days_board(k: Kit, wall: Node3D, x: float, y: float) -> void:
	k.box(wall, Vector3(1.5, 0.62, 0.04), Vector3(x, y, 0.03), k.surface("wood"), 0.012)
	k.box(wall, Vector3(1.4, 0.52, 0.01), Vector3(x, y + 0.05, 0.052), k.surface("paper"), 0.0)
	k.box(wall, Vector3(1.4, 0.14, 0.012), Vector3(x, y + 0.43, 0.054), k.surface("accent"), 0.0)
	k.text(wall, "SAFETY FIRST", Vector3(x, y + 0.5, 0.068), 0.1, k.surface("plastic"))
	k.box(wall, Vector3(0.24, 0.3, 0.012), Vector3(x - 0.5, y + 0.09, 0.058), k.surface("dark"), 0.01)
	k.text(wall, "3", Vector3(x - 0.5, y + 0.24, 0.072), 0.24, k.surface("yellow"))
	k.text(wall, "DAYS SINCE SOMEONE", Vector3(x + 0.14, y + 0.3, 0.062), 0.075, k.surface("dark"))
	k.text(wall, "RACED THE FORKLIFT", Vector3(x + 0.14, y + 0.17, 0.062), 0.075, k.surface("dark"))

static func _dock_door(k: Kit, wall: Node3D, x: float) -> void:
	k.box(wall, Vector3(3.3, 2.95, 0.07), Vector3(x, 0, 0.02), k.surface("dark"), 0.012)
	for i in 9:
		k.box(wall, Vector3(3.0, 0.285, 0.05), Vector3(x, 0.02 + i * 0.305, 0.045), k.surface("plastic"), 0.03)
		if i == 5:
			for j in 5:
				k.quad(wall, Vector2(0.42, 0.17), Vector3(x - 1.12 + j * 0.56, 0.02 + i * 0.305 + 0.142, 0.073), k.screen(k.style.get("window", 2), "sky2", "sky"))
	k.box(wall, Vector3(3.4, 0.34, 0.3), Vector3(x, 2.8, 0.15), k.surface("metal"), 0.05)
	k.text(wall, "DOCK 1", Vector3(x, 2.97, 0.31), 0.2, k.surface("dark"))
	# Hazard stripes on both posts.
	for side in [-1, 1]:
		for i in 12:
			k.box(wall, Vector3(0.12, 0.2, 0.012), Vector3(x + side * 1.58, 0.12 + i * 0.22, 0.062), k.surface("yellow" if i % 2 == 0 else "darker"), 0.0)
		k.cyl(wall, 0.07, 0.75, Vector3(x + side * 1.62, 0, 0.32), k.surface("yellow"))
	k.box(wall, Vector3(0.5, 0.05, 0.05), Vector3(x, 0.32, 0.09), k.metal("dark"), 0.01)

static func _hoop(k: Kit, wall: Node3D, x: float) -> void:
	k.box(wall, Vector3(1.0, 0.68, 0.03), Vector3(x, 2.2, 0.12), k.surface("plastic"), 0.01)
	for r in [[Vector3(x, 2.36, 0.138), Vector2(0.36, 0.26)]]:
		for side in [-1, 1]:
			k.box(wall, Vector3(0.025, r[1].y, 0.006), r[0] + Vector3(side * r[1].x / 2, 0, 0), k.surface("accent"), 0.0)
		for y in [0.0, r[1].y]:
			k.box(wall, Vector3(r[1].x, 0.025, 0.006), r[0] + Vector3(0, y, 0), k.surface("accent"), 0.0)
	k.box(wall, Vector3(0.1, 0.1, 0.12), Vector3(x, 2.44, 0.05), k.surface("dark"), 0.0)
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.17
	t.outer_radius = 0.195
	t.rings = 24
	t.ring_segments = 6
	ring.mesh = t
	ring.position = Vector3(x, 2.32, 0.33)
	ring.material_override = k.surface("accent")
	wall.add_child(ring)
	for i in 10:
		var a := i * TAU / 10.0
		var cord := k.cyl(wall, 0.005, 0.26, Vector3(x + cos(a) * 0.145, 2.05, 0.33 + sin(a) * 0.145), k.surface("plastic"))
		cord.rotation = Vector3(-sin(a) * 0.25, 0, cos(a) * 0.25)

## Shelving for pallets on tiles (11,0) to (13,0).
static func _pallet_rack(k: Kit, root: Node3D, w: float) -> void:
	var n := _node(root, Vector3(w - 1.5, 0, 0.5))
	for x in [-1.42, 0.0, 1.42]:
		for z in [-0.4, 0.4]:
			k.box(n, Vector3(0.07, 2.7, 0.07), Vector3(x, 0, z), k.surface("fabric"), 0.008)
		for i in 4:
			var brace := k.box(n, Vector3(0.03, 0.03, 0.95), Vector3(x, 0.4 + i * 0.6, 0), k.surface("fabric"), 0.0)
			brace.rotation.x = 0.65 if i % 2 else -0.65
	for y in [0.95, 1.9]:
		for z in [-0.4, 0.4]:
			k.box(n, Vector3(2.9, 0.1, 0.05), Vector3(0, y, z), k.surface("accent"), 0.008)
		k.box(n, Vector3(2.8, 0.03, 0.8), Vector3(0, y + 0.1, 0), k.surface("wood"), 0.0)
	# Pallets with boxes. Each load is a little different.
	var loads := [[-0.72, 0.0, 0], [0.72, 0.0, 1], [-0.72, 1.05, 2], [0.72, 1.05, 3], [-0.72, 2.0, 4], [0.72, 2.0, 5]]
	for l in loads:
		_pallet(k, n, Vector3(l[0], l[1], 0), l[2])

static func _pallet(k: Kit, parent: Node3D, pos: Vector3, load_: int) -> void:
	var n := _node(parent, pos)
	for i in 3:
		k.box(n, Vector3(0.09, 0.07, 0.72), Vector3(-0.44 + i * 0.44, 0, 0), k.surface("wood2"), 0.0)
	for i in 5:
		k.box(n, Vector3(1.0, 0.025, 0.11), Vector3(0, 0.07, -0.3 + i * 0.15), k.surface("wood"), 0.004)
	match load_:
		0, 3:
			for i in 5:
				var s := Vector3(0.44, 0.28, 0.6) if i < 4 else Vector3(0.4, 0.2, 0.4)
				k.box(n, s, Vector3(-0.24 + (i % 2) * 0.48 if i < 4 else 0.05, 0.095 + (i / 2) * 0.285, 0), k.surface("wood"), 0.012)
				k.box(n, Vector3(0.07, s.y + 0.003, s.z + 0.004), Vector3(-0.24 + (i % 2) * 0.48 if i < 4 else 0.05, 0.095 + (i / 2) * 0.285, 0), k.surface("paper"), 0.0)
		1:
			k.box(n, Vector3(0.92, 0.62, 0.66), Vector3(0, 0.095, 0), k.surface("fabric2"), 0.05)
			for i in 3:
				k.box(n, Vector3(0.93, 0.02, 0.67), Vector3(0, 0.2 + i * 0.18, 0), k.surface("metal"), 0.0)
		2:
			# Old friends from the first rooms.
			k.box(n, Vector3(0.5, 0.4, 0.5), Vector3(-0.2, 0.095, 0), k.surface("wood"), 0.012)
			k.text(n, "OLD NAS", Vector3(-0.2, 0.3, 0.256), 0.085, k.surface("dark"))
			k.box(n, Vector3(0.32, 0.26, 0.34), Vector3(0.28, 0.095, 0.05), k.surface("accent2"), 0.02)
			Rooms._plant(k, n, Vector3(0.3, 0.355, 0.05), 1.1)
		4:
			k.cyl(n, 0.2, 0.42, Vector3(-0.24, 0.095, 0), k.surface("wood2"))
			k.cyl(n, 0.29, 0.03, Vector3(-0.24, 0.095, 0), k.surface("wood"))
			k.cyl(n, 0.29, 0.03, Vector3(-0.24, 0.51, 0), k.surface("wood"))
			k.cyl(n, 0.23, 0.33, Vector3(-0.24, 0.14, 0), k.surface("yellow"))
			k.box(n, Vector3(0.36, 0.3, 0.4), Vector3(0.28, 0.095, 0), k.surface("paper"), 0.012)
		5:
			k.box(n, Vector3(0.44, 0.3, 0.5), Vector3(-0.2, 0.095, 0), k.surface("wood"), 0.012)
			k.ball(n, 0.12, Vector3(0.22, 0.215, 0.08), k.surface("accent"))
			k.box(n, Vector3(0.4, 0.2, 0.36), Vector3(-0.2, 0.395, 0), k.surface("fabric"), 0.03)

## Parked on tiles (0,6) to (1,7), nose toward the room.
static func _forklift(k: Kit, root: Node3D, pos: Vector3) -> void:
	var n := _node(root, pos, PI / 2 - 0.12)     # model faces +z
	var body := k.surface("yellow")
	var dark := k.surface("darker")
	for side in [-1, 1]:
		for z in [-0.42, 0.34]:
			var wheel := k.cyl(n, 0.16 if z > 0 else 0.13, 0.12, Vector3.ZERO, dark)
			wheel.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 0.34, 0.16 if z > 0 else 0.13, z))
			var hub := k.cyl(n, 0.07, 0.13, Vector3.ZERO, k.surface("metal"))
			hub.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(side * 0.34, 0.16 if z > 0 else 0.13, z))
	k.box(n, Vector3(0.62, 0.26, 1.05), Vector3(0, 0.14, -0.04), body, 0.05)
	k.box(n, Vector3(0.6, 0.34, 0.36), Vector3(0, 0.36, -0.42), body, 0.07)
	k.box(n, Vector3(0.42, 0.05, 0.05), Vector3(0, 0.44, -0.61), k.surface("accent"), 0.01)
	k.box(n, Vector3(0.4, 0.1, 0.34), Vector3(0, 0.44, -0.12), dark, 0.03)
	k.box(n, Vector3(0.38, 0.32, 0.08), Vector3(0, 0.52, -0.28), dark, 0.03)
	for side in [-1, 1]:
		for z in [-0.5, 0.26]:
			k.box(n, Vector3(0.035, 1.0, 0.035), Vector3(side * 0.27, 0.42, z), k.surface("dark"), 0.006)
	k.box(n, Vector3(0.62, 0.04, 0.84), Vector3(0, 1.42, -0.12), k.surface("dark"), 0.012)
	for i in 4:
		k.box(n, Vector3(0.5, 0.012, 0.05), Vector3(0, 1.455, -0.38 + i * 0.17), body, 0.0)
	k.cyl(n, 0.04, 0.05, Vector3(0.2, 1.46, -0.44), k.led("accent", 2))
	var column := k.cyl(n, 0.016, 0.3, Vector3(0, 0.4, 0.2), dark)
	column.rotation.x = -0.5
	var wheel2 := k.cyl(n, 0.11, 0.018, Vector3.ZERO, dark)
	wheel2.transform = Transform3D(Basis(Vector3.RIGHT, 1.1), Vector3(0, 0.7, 0.12))
	# Mast, forks and a pallet with a pizza on it.
	for side in [-1, 1]:
		k.box(n, Vector3(0.05, 1.5, 0.06), Vector3(side * 0.18, 0.06, 0.55), k.surface("metal2"), 0.006)
		k.box(n, Vector3(0.08, 0.025, 0.72), Vector3(side * 0.15, 0.2, 0.95), k.metal("metal"), 0.004)
	for y in [0.3, 0.9, 1.48]:
		k.box(n, Vector3(0.4, 0.05, 0.05), Vector3(0, y, 0.56), k.surface("metal2"), 0.006)
	k.box(n, Vector3(0.5, 0.24, 0.03), Vector3(0, 0.22, 0.6), k.surface("metal2"), 0.006)
	for i in 3:
		k.box(n, Vector3(0.62, 0.045, 0.08), Vector3(0, 0.225, 0.78 + i * 0.2), k.surface("wood2"), 0.0)
	k.box(n, Vector3(0.62, 0.02, 0.56), Vector3(0, 0.27, 0.98), k.surface("wood"), 0.004)
	k.box(n, Vector3(0.36, 0.045, 0.36), Vector3(-0.05, 0.29, 0.98), k.surface("paper"), 0.006).rotation.y = 0.2
	k.box(n, Vector3(0.36, 0.045, 0.36), Vector3(-0.04, 0.335, 0.97), k.surface("accent"), 0.006).rotation.y = -0.1


# --- Data center ----------------------------------------------------------------------------------

static func _datacenter(k: Kit, root: Node3D, walls: Dictionary, w: float, d: float) -> Array:
	var glow: String = Styled.of(k, "datacenter").get("glow", "led_busy")
	var z := walls.z0 as Node3D
	var x0 := walls.x0 as Node3D
	# Cold light strips on the walls, wood in between, so it still feels like yours.
	for id in walls:
		var long: float = w if id.begins_with("z") else d
		k.box(walls[id], Vector3(long, 0.4, 0.03), Vector3(0, 0.08, 0.012), k.surface("wood"), 0.01)
		k.quad(walls[id], Vector2(long, 0.025), Vector3(0, 0.52, 0.018), k.led(glow, 0))
		var count := int(long / 3.0)
		for i in count + 1:
			var x := -long / 2 + 0.1 + i * (long - 0.2) / count
			# Leave out the ones that would run through the screens, the shelf or the cloud sign.
			if (id == "z0" and (absf(x) < 4.0 or absf(x - 5.9) < 0.2)) or (id == "x0" and absf(x + 1.8) < 0.2):
				continue
			k.box(walls[id], Vector3(0.14, 2.55, 0.05), Vector3(x, 0.55, 0.02), k.surface("dark"), 0.012)
			k.quad(walls[id], Vector2(0.03, 2.4), Vector3(x, 1.82, 0.048), k.led(glow, 0))
	_status_wall(k, k.own(z, "Wall of Screens"))
	_console(k, Kit.fix(root, "console", "Operator Desk", "floor", {"lamp": 0}))
	_cable_tray(k, z, w, [-6.5, 3.95, 8.2])
	_cable_tray(k, x0, d, [-4.2, 2.3, 4.5])
	_first_laptop(k, k.own(x0, "First Laptop"), 3.35)
	k.text(k.own(x0, "Lettering"), "THIS IS THE CLOUD", Vector3(-1.75, 2.36, 0.05), 0.32, k.led(glow, 0))
	_air_lock(k, x0, -2.6)
	_shelf_of_history(k, k.own(z, "Trophy Shelf"), 6.0)
	# Reading corner on the left, for long updates.
	_frame(k, k.own(z, "Picture"), -8.0, 1.5, 0.75, 0.55, k.screen(20, "sky2", "sky"))
	var calm := k.own(z, "Poster")
	_frame(k, calm, -7.1, 1.45, 0.46, 0.6, k.surface("accent"))
	k.text(calm, "KEEP CALM", Vector3(-7.1, 1.85, 0.034), 0.072, k.surface("plastic"))
	k.text(calm, "AND CHECK", Vector3(-7.1, 1.75, 0.034), 0.072, k.surface("plastic"))
	k.text(calm, "THE CABLE", Vector3(-7.1, 1.65, 0.034), 0.072, k.surface("plastic"))
	Rooms._fairy_lights(k, k.own(z, "Fairy Lights", "string"), -8.8, -4.1, 2.4, 3)
	Rooms._fairy_lights(k, k.own(z, "Fairy Lights", "string"), 4.1, 8.8, 2.4, 3)
	# Light lines in the floor mark the cold aisles.
	for at in [2.0, 5.0, 8.0]:
		k.box(root, Vector3(w - 0.4, 0.005, 0.035), Vector3(w / 2, 0, at), k.led(glow, 0), 0.0)
	# Soft cold light from above, next to the warm lamps.
	for at in [Vector3(4.5, 2.9, 5.5), Vector3(13.5, 2.9, 5.5)]:
		var cold := OmniLight3D.new()
		Kit.inside_only(cold)
		cold.position = at
		cold.light_color = k.color(glow)
		cold.light_energy = 0.7 * k.style.lamp_energy
		cold.omni_range = 8.0
		cold.omni_attenuation = 1.2
		root.add_child(cold)
	return [Vector3(9.0, 1.7, 1.2), Vector3(1.0, 2.2, 3.4), Vector3(15.0, 2.3, 1.6), Vector3(3.0, 2.3, 1.4)]

## The big status wall: world map in the middle, graphs and logs around it.
static func _status_wall(k: Kit, wall: Node3D) -> void:
	k.box(wall, Vector3(7.5, 1.6, 0.05), Vector3(0, 0.92, 0.02), k.surface("wood"), 0.02)
	k.box(wall, Vector3(7.36, 1.46, 0.06), Vector3(0, 0.99, 0.03), k.surface("darker"), 0.01)
	k.quad(wall, Vector2(3.5, 1.38), Vector3(0, 1.72, 0.064), k.screen(22))
	for side in [-1, 1]:
		var x: float = side * 2.72
		k.quad(wall, Vector2(1.76, 0.67), Vector3(x, 2.075, 0.064), k.screen(1, "screen_bg", "screen_ink" if side < 0 else "led_busy"))
		k.quad(wall, Vector2(0.85, 0.67), Vector3(x - 0.455, 1.365, 0.064), k.screen(0))
		k.quad(wall, Vector2(0.85, 0.67), Vector3(x + 0.455, 1.365, 0.064), k.screen(1, "screen_bg", "yellow"))
	k.text(wall, "99.9%% UPTIME, 0.1%% %s" % str(Pets.kind(k.pet).name).to_upper(), Vector3(0, 2.66, 0.05), 0.24, k.led("yellow", 0))

## Operator desk on tiles (7,0) to (10,0).
static func _console(k: Kit, root: Node3D) -> void:
	var n := _node(root, Vector3(9.0, 0, 0.5))
	k.box(n, Vector3(3.7, 0.05, 0.62), Vector3(0, 0.7, -0.06), k.surface("wood"), 0.02)
	k.box(n, Vector3(3.5, 0.62, 0.05), Vector3(0, 0.08, 0.16), k.surface("fabric2"), 0.015)
	for x in [-1.72, 0.0, 1.72]:
		k.box(n, Vector3(0.06, 0.7, 0.54), Vector3(x, 0, -0.06), k.surface("wood2"), 0.01)
	# Seen from behind the room, the screens face the wall of screens. People love screens.
	_monitor(k, n, Vector3(-0.95, 0.75, -0.18), 0.52, 0, 0.12)
	_monitor(k, n, Vector3(-0.38, 0.75, -0.2), 0.52, 1)
	_monitor(k, n, Vector3(0.95, 0.75, -0.18), 0.6, 1, -0.12)
	k.box(n, Vector3(0.34, 0.012, 0.12), Vector3(-0.62, 0.75, 0.16), k.surface("plastic"), 0.004)
	k.box(n, Vector3(0.34, 0.012, 0.12), Vector3(0.9, 0.75, 0.16), k.surface("dark"), 0.004)
	_mug(k, n, Vector3(-0.25, 0.75, 0.1), "accent")
	_mug(k, n, Vector3(0.5, 0.75, 0.06), "yellow")
	k.box(n, Vector3(0.2, 0.006, 0.26), Vector3(0.25, 0.75, 0.04), k.surface("paper"), 0.0).rotation.y = 0.25
	Rooms._plant(k, n, Vector3(1.58, 0.75, -0.12), 1.2)
	# A rubber duck, the best debugger on the team.
	k.ball(n, 0.05, Vector3(0.02, 0.79, 0.12), k.surface("yellow"), Vector3(1.2, 0.8, 1))
	k.ball(n, 0.032, Vector3(0.045, 0.85, 0.12), k.surface("yellow"))
	k.cyl(n, 0.012, 0.03, Vector3(0.085, 0.835, 0.12), k.surface("accent"), 0.0).rotation.z = -PI / 2
	# Desk lamp.
	k.cyl(n, 0.07, 0.02, Vector3(-1.5, 0.75, -0.12), k.surface("accent2"))
	k.cyl(n, 0.012, 0.36, Vector3(-1.5, 0.76, -0.12), k.metal("metal2"))
	_shade(k, n, Vector3(-1.46, 1.08, -0.08), 0.1, "accent2")

static func _cable_tray(k: Kit, wall: Node3D, long: float, drops: Array) -> void:
	var steel := k.metal("metal")
	for off in [0.08, 0.34]:
		k.box(wall, Vector3(long - 0.1, 0.05, 0.02), Vector3(0, 3.04, off), steel, 0.0)
	for i in int(long / 0.4):
		k.box(wall, Vector3(0.03, 0.015, 0.26), Vector3(-long / 2 + 0.3 + i * 0.4, 3.04, 0.21), steel, 0.0)
	var keys := ["yellow", "accent", "fabric2", "accent2", "leaf"]
	for i in keys.size():
		var cable := k.cyl(wall, 0.024, long - 0.12, Vector3.ZERO, k.surface(keys[i]))
		cable.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 3.082, 0.115 + i * 0.05))
	# Bundles that drop down the wall.
	for i in drops.size():
		var x: float = drops[i]
		for j in 3:
			k.cyl(wall, 0.018, 2.52, Vector3(x + j * 0.04, 0.53, 0.075), k.surface(keys[(i + j) % keys.size()]))
		k.box(wall, Vector3(0.16, 0.03, 0.05), Vector3(x + 0.04, 1.3, 0.075), k.surface("dark"), 0.0)
		k.box(wall, Vector3(0.16, 0.03, 0.05), Vector3(x + 0.04, 2.0, 0.075), k.surface("dark"), 0.0)

## The spare laptop, behind glass, where everybody can see it.
static func _first_laptop(k: Kit, wall: Node3D, x: float) -> void:
	k.box(wall, Vector3(1.0, 0.06, 0.42), Vector3(x, 1.12, 0.21), k.surface("wood"), 0.015)
	k.box(wall, Vector3(1.02, 1.0, 0.02), Vector3(x, 1.1, 0.02), k.surface("accent2"), 0.01)
	k.box(wall, Vector3(0.6, 0.05, 0.3), Vector3(x, 1.18, 0.21), k.surface("fabric2"), 0.02)
	var holder := _node(wall, Vector3(x, 1.23, 0.2))
	Models._laptop(k, holder, "ok", false)
	var glass := k.glass()
	k.box(wall, Vector3(0.96, 0.7, 0.008), Vector3(x, 1.18, 0.405), glass, 0.0)
	for side in [-1, 1]:
		k.box(wall, Vector3(0.008, 0.7, 0.38), Vector3(x + side * 0.48, 1.18, 0.21), glass, 0.0)
		k.box(wall, Vector3(0.015, 0.7, 0.015), Vector3(x + side * 0.48, 1.18, 0.405), k.metal("yellow"), 0.0)
	k.box(wall, Vector3(1.0, 0.03, 0.42), Vector3(x, 1.88, 0.21), k.surface("wood"), 0.01)
	k.quad(wall, Vector2(0.6, 0.012), Vector3(x, 1.872, 0.3), k.led("yellow", 0)).rotation.x = PI / 2
	k.box(wall, Vector3(0.7, 0.13, 0.015), Vector3(x, 0.94, 0.03), k.metal("yellow"), 0.008)
	k.text(wall, "WHERE IT ALL STARTED", Vector3(x, 1.005, 0.042), 0.055, k.surface("dark"))

static func _air_lock(k: Kit, wall: Node3D, x: float) -> void:
	k.box(wall, Vector3(1.5, 2.15, 0.08), Vector3(x, 0, 0.03), k.surface("dark"), 0.03)
	for side in [-1, 1]:
		k.box(wall, Vector3(0.62, 1.95, 0.03), Vector3(x + side * 0.33, 0.05, 0.07), k.surface("metal"), 0.015)
		k.box(wall, Vector3(0.34, 0.7, 0.012), Vector3(x + side * 0.33, 1.05, 0.085), k.screen(2, "led_busy", "screen_bg", 0.7), 0.0)
		k.box(wall, Vector3(0.03, 0.5, 0.05), Vector3(x + side * 0.07, 0.75, 0.1), k.metal("yellow"), 0.01)
	k.box(wall, Vector3(0.2, 0.3, 0.04), Vector3(x + 0.98, 1.05, 0.03), k.surface("dark"), 0.015)
	k.quad(wall, Vector2(0.12, 0.09), Vector3(x + 0.98, 1.25, 0.052), k.screen(1))
	k.quad(wall, Vector2(0.03, 0.03), Vector3(x + 0.98, 1.12, 0.052), k.led("led_ok", 0))
	k.box(wall, Vector3(0.9, 0.02, 0.5), Vector3(x, 0.0, 0.32), k.surface("accent"), 0.006)

## Trophies and small memories to the right of the screens.
static func _shelf_of_history(k: Kit, wall: Node3D, x: float) -> void:
	for y in [1.0, 1.62]:
		k.box(wall, Vector3(2.2, 0.04, 0.24), Vector3(x, y, 0.13), k.surface("wood"), 0.01)
	Rooms._books(k, wall, Vector3(x - 1.02, 1.04, 0.13), 9)
	Rooms._plant(k, wall, Vector3(x - 0.42, 1.04, 0.13), 1.2)
	k.cyl(wall, 0.055, 0.02, Vector3(x - 0.1, 1.04, 0.13), k.surface("dark"))
	k.cyl(wall, 0.012, 0.08, Vector3(x - 0.1, 1.06, 0.13), k.metal("yellow"))
	k.cyl(wall, 0.03, 0.1, Vector3(x - 0.1, 1.13, 0.13), k.metal("yellow"), 0.06)
	_mug(k, wall, Vector3(x + 0.2, 1.04, 0.13), "accent2")
	Rooms._plant(k, wall, Vector3(x + 0.85, 1.04, 0.13), 1.3)
	k.box(wall, Vector3(0.26, 0.2, 0.18), Vector3(x + 0.5, 1.04, 0.13), k.surface("accent"), 0.02)
	Rooms._plant(k, wall, Vector3(x - 0.9, 1.66, 0.13), 1.1)
	Rooms._books(k, wall, Vector3(x - 0.55, 1.66, 0.13), 7)
	k.box(wall, Vector3(0.3, 0.22, 0.02), Vector3(x + 0.12, 1.66, 0.1), k.surface("wood2"), 0.006)
	k.box(wall, Vector3(0.24, 0.16, 0.01), Vector3(x + 0.12, 1.69, 0.112), k.surface("accent2"), 0.0)
	k.ball(wall, 0.03, Vector3(x + 0.12, 1.76, 0.118), k.surface(Pets.coat(k.pet).main), Vector3(1.4, 0.9, 0.2))
	k.cyl(wall, 0.05, 0.16, Vector3(x + 0.6, 1.66, 0.13), k.surface("yellow"))
	k.cyl(wall, 0.04, 0.12, Vector3(x + 0.75, 1.66, 0.13), k.surface("fabric2"))

extends Node3D
## One piece of decor: the still model and the parts that move. People and the cat tell it when they use it.

const Kit := preload("res://src/world/kit.gd")
const Shapes := preload("res://src/world/decor_models.gd")
const Robot := preload("res://src/world/robot.gd")
const Content := preload("res://src/core/content.gd")
const Pieces := preload("res://src/world/pieces.gd")

## [kind, middle of its round, how far it swims, speed, start]
const SCHOOL := [["fish_a", Vector3(-0.2, 0.68, 0.08), Vector3(0.48, 0.09, 0.07), 0.42, 0.0], ["fish_a", Vector3(-0.3, 0.6, 0.06), Vector3(0.4, 0.06, 0.08), 0.38, 0.9],
	["fish_b", Vector3(0.25, 0.75, 0.09), Vector3(0.42, 0.06, 0.06), 0.55, 2.0], ["fish_c", Vector3(0.0, 0.7, 0.07), Vector3(0.6, 0.1, 0.08), 0.3, 3.6], ["fish_b", Vector3(-0.35, 0.78, 0.09), Vector3(0.36, 0.05, 0.06), 0.6, 4.4]]
## [color or "lamp", place, strength, reach]
const LIGHTS := {"mushroom_lamp": ["#ff9a70", Vector3(0, 0.6, 0.3), 0.6, 2.2], "moon_lamp": ["#fff0cc", Vector3(0, 0.9, 0.35), 0.6, 2.4], "floor_lamp": ["lamp", Vector3(0, 1.02, 0), 0.8, 3.0], "arcade": ["#8fb4ff", Vector3(0, 1.0, 0.62), 0.5, 1.5], "fish_tank": ["#6fe0e8", Vector3(0, 0.6, 0.75), 0.3, 1.6],
	"neon_sign": ["#ff6fb0", Vector3(0, 1.0, 0.7), 0.7, 2.6], "vending": ["#ffe2b0", Vector3(-0.08, 0.8, 1.0), 0.45, 2.0], "fountain": ["#6fdcf2", Vector3(0, 0.75, 0), 0.45, 2.0]}
const RALLY := 0.62                       ## seconds from one paddle to the other

var type := ""
var on := true
var kit: Kit
var robot: Robot
var _world: Node                          ## for the clock, which shows the time of the game
var rally := false                        ## two people play ping-pong
var juggle := Vector3.INF                 ## one person keeps the ball up, here
var beat := 0.0                           ## time of the ball
var _t := randf() * 30.0
var _touch := 0.0                         ## seconds that a door stays open, a duck squeaks, or fish come up to eat
var _open := 0.0
var _part := {}

static func build(k: Kit, p_type: String, p_on := true) -> Node3D:
	var n: Node3D = new()
	n.setup(k, p_type, p_on)
	return n

## Dark decor looks different while the power is out. The robot has a battery.
static func needs_power(p_type: String) -> bool:
	return Content.is_decor(p_type) and Content.item(p_type).get("watts", 0) > 0 and p_type != "robot_vacuum"

func setup(k: Kit, p_type: String, p_on: bool) -> void:
	kit = k
	type = p_type
	on = p_on
	add_child(Shapes.still(k, type, on))
	match type:
		"record_player":
			_add("record", Shapes.TURNTABLE)
			_add("tonearm", Shapes.TURNTABLE + Vector3(0.23, 0.0, -0.12))
			if on:
				for i in 2: _add("note", Vector3.ZERO, "note%d" % i)
		"mini_fridge": _add("fridge_door", Shapes.HINGE)
		"fish_tank":
			for i in SCHOOL.size(): _add(SCHOOL[i][0], SCHOOL[i][1], "fish%d" % i).scale = Vector3.ONE * 1.35
			for i in 5: _add("bubble", Vector3.ZERO, "bubble%d" % i)
		"coffee_corner":
			if on:
				for i in 3: _add("puff", Vector3.ZERO, "puff%d" % i)
		"ping_pong":
			_add("paddles", Vector3.ZERO)
			_add("ball", Vector3.ZERO).visible = false
		"neon_sign": _add("neon_cursor", Vector3.ZERO)
		"rubber_duck": _add("duck", Vector3.ZERO)
		"indoor_tree":
			for i in 3: _add("fallen_leaf", Vector3.ZERO, "leaf%d" % i)
		"big_globe":
			_add("globe_ball", Pieces.GLOBE)
			_part.globe_ball.rotation.z = -0.35
		"tall_clock":
			_add("clock_hour", Pieces.DIAL)
			_add("clock_minute", Pieces.DIAL + Vector3(0, 0, 0.006))
			_add("pendulum", Vector3(0, 0.93, 0.142))
		"statue": _add("statue_laptop", Vector3(0, 0.775, 0)).scale = Vector3.ONE * 1.2
		"robot_vacuum":
			robot = Robot.new()
			robot.position = Shapes.DOCK
			robot.add_child(Shapes.still(k, "robot"))
			robot.add_child(Shapes.still(k, "robot_lights"))
			add_child(robot)
	var shines: Array = LIGHTS.get(type, ["lamp", Vector3(0, 1.0, 0), 0.6, 2.4] if type.begins_with("piece:lamp") else [])
	if on and not shines.is_empty():
		var l := shines
		var lamp := OmniLight3D.new()
		Kit.inside_only(lamp)
		lamp.position = l[1]
		lamp.light_color = Color(k.style.lamp if l[0] == "lamp" else l[0])
		lamp.light_energy = l[2] * (k.style.lamp_energy * 0.7 if l[0] == "lamp" else k.style.led * 0.4)
		lamp.omni_range = l[3]
		lamp.omni_attenuation = 1.3
		add_child(lamp)
	set_process(not _part.is_empty())
	_process(0.0)

func _add(shape: String, at: Vector3, id := "") -> Node3D:
	var n := Shapes.still(kit, shape, on)
	n.position = at
	add_child(n)
	_part[id if id != "" else shape] = n
	return n

## Called once it stands in the room. Its transform is already set.
func live(world: Node) -> void:
	_world = world
	if robot: robot.live(world, transform)

## Someone uses it for a moment.
func touch(seconds: float) -> void:
	_touch = maxf(_touch, seconds)

func _process(delta: float) -> void:
	_t += delta
	_touch = maxf(0.0, _touch - delta)
	match type:
		"record_player": _music(delta)
		"mini_fridge":
			_open = move_toward(_open, 1.0 if _touch > 0.0 else 0.0, delta * 3.0)
			_part.fridge_door.rotation.y = -1.75 * smoothstep(0.0, 1.0, _open)
		"fish_tank": _swim(delta)
		"coffee_corner":
			if on:
				for i in 3:
					var u := fposmod(_t * 0.32 + i / 3.0, 1.0)
					_part["puff%d" % i].position = Shapes.CUP + Vector3(0.025 * sin(_t * 1.7 + i * 2.0) * u, 0.06 + 0.3 * u, 0.01)
					_part["puff%d" % i].scale = Vector3.ONE * maxf(0.01, sin(u * PI) * (0.35 + 0.65 * u))
		"ping_pong": _play_ball(delta)
		"neon_sign": _part.neon_cursor.visible = not on or fmod(_t, 1.1) < 0.65
		"rubber_duck":
			var squeak := 0.09 * sin(_t * 22.0) * clampf(_touch, 0.0, 1.0)
			_part.duck.position.y = 0.012 * sin(_t * 1.5)
			_part.duck.rotation = Vector3(0.03 * sin(_t * 1.5 + 1.0), 0.12 * sin(_t * 0.37), 0.035 * sin(_t * 1.1))
			_part.duck.scale = Vector3(1.0 + squeak, 1.0 - squeak, 1.0 + squeak)
		"indoor_tree":
			for i in 3:
				# Falls, lies there for a while, and then someone tidy must have been there.
				var u := fposmod(_t / 14.0 + i * 0.37, 1.0)
				var way := i * 2.1 + floorf(_t / 14.0 + i * 0.37) * 1.3
				var fall := minf(u / 0.38, 1.0)
				var leaf: Node3D = _part["leaf%d" % i]
				leaf.position = Vector3(sin(way) * 0.87, lerpf(1.75, 0.012, fall), cos(way) * 0.87) + Vector3(0.09 * sin(fall * 9.0), 0, 0.06 * cos(fall * 7.0)) * (1.0 - fall)
				leaf.rotation = Vector3(0.6 * sin(fall * 9.0) * (1.0 - fall), way + fall * 3.0, 0.5 * cos(fall * 8.0) * (1.0 - fall))
				leaf.scale = Vector3.ONE * maxf(0.01, smoothstep(0.0, 0.05, u) * smoothstep(1.0, 0.94, u))
		"statue": _part.statue_laptop.rotation.y = _t * 0.35
		"big_globe": _part.globe_ball.rotate_object_local(Vector3.UP, delta * 0.25)
		"tall_clock":
			var h: float = _world.sim.hours if is_instance_valid(_world) else 10.15
			_part.clock_hour.rotation.z = -h / 12.0 * TAU
			_part.clock_minute.rotation.z = -h * TAU
			_part.pendulum.rotation.z = 0.12 * sin(_t * 3.2)

func _music(delta: float) -> void:
	if on: _part.record.rotation.y -= delta * 3.5
	_part.tonearm.rotation.y = lerpf(-0.62, -0.95, fposmod(_t / 90.0, 1.0)) if on else 0.0
	if not on:
		return
	for i in 2:
		var u := fposmod(_t * 0.23 + i * 0.5, 1.0)
		var note: Node3D = _part["note%d" % i]
		note.position = Shapes.TURNTABLE + Vector3(-0.1 + 0.32 * i + 0.09 * sin(_t * 2.2 + i * 2.0), 0.1 + 0.62 * u, 0.08)
		note.rotation = Vector3(0, PI / 4 - global_rotation.y if is_inside_tree() else 0.0, 0.25 * sin(_t * 3.1 + i))
		note.scale = Vector3.ONE * maxf(0.01, sin(u * PI)) * 1.15

func _swim(delta: float) -> void:
	for i in SCHOOL.size():
		var f: Array = SCHOOL[i]
		var fish: Node3D = _part["fish%d" % i]
		var at := _swim_at(f, _t)
		var ahead := _swim_at(f, _t + 0.08)
		if _touch > 0.0:
			# Dinner is at the surface, in the middle.
			var there := Vector3(-0.32 + i * 0.16, 0.845 - 0.012 * (i % 2), 0.07 + 0.05 * sin(i * 2.0))
			at = fish.position.lerp(there, 1.0 - exp(-delta * 1.6))
			ahead = there + Vector3(0.05 * sin(_t * 3.0 + i), 0.02, 0.02)
		elif delta > 0.0: at = fish.position.lerp(at, 1.0 - exp(-delta * 2.0))
		var way := ahead - at
		if delta > 0.0 and way.length() > 0.002:
			fish.rotation.y = lerp_angle(fish.rotation.y, atan2(way.x, way.z), 1.0 - exp(-delta * 6.0))
			fish.rotation.x = lerpf(fish.rotation.x, clampf(-way.y * 3.0, -0.5, 0.5), 1.0 - exp(-delta * 4.0))
		elif delta <= 0.0: fish.rotation.y = atan2(way.x, way.z)
		fish.rotation.z = 0.0
		fish.position = at + fish.basis.x * 0.006 * sin(_t * 9.0 + i)
	for i in 5:
		var u := fposmod(_t * 0.4 + i * 0.2, 1.0)
		var b: Node3D = _part["bubble%d" % i]
		b.position = Vector3(0.42 + 0.018 * sin(_t * 4.0 + i * 1.7), lerpf(0.62, 0.87, u), 0.05)
		b.scale = Vector3.ONE * (0.5 + 0.8 * u) * (1.0 if on else 0.01)

static func _swim_at(f: Array, t: float) -> Vector3:
	var a: float = t * f[3] + f[4]
	return f[1] + f[2] * Vector3(sin(a), sin(a * 1.7 + 1.0), cos(a))

## Where the ball is, in the space of the table. beat counts crossings: 0 leaves the left side, 1 the right side.
func _play_ball(delta: float) -> void:
	var ball: Node3D = _part.ball
	_part.paddles.visible = not rally and juggle == Vector3.INF
	ball.visible = not _part.paddles.visible
	if rally:
		beat += delta / RALLY
		ball.position = ball_at(beat)
	elif juggle != Vector3.INF:
		beat += delta / 0.55
		var u := fposmod(beat, 1.0)
		ball.global_position = juggle + Vector3(0, 0.03 + 1.0 * u * (1.0 - u), 0)
	else: beat = 0.0

static func ball_at(b: float) -> Vector3:
	var u := fposmod(b, 1.0)
	var go := 1.0 if int(floorf(b)) % 2 == 0 else -1.0
	var z0 := 0.2 * sin(floorf(b) * 2.3)
	var z1 := 0.2 * sin((floorf(b) + 1.0) * 2.3)
	# Over the net, one bounce on the other side.
	var y := 0.2 + 0.62 * u * (0.95 - u) if u < 0.72 else 0.026 + 1.5 * (u - 0.72) * (1.22 - u)
	if u < 0.72: y = lerpf(0.2, 0.026, u / 0.72) + 0.75 * (u / 0.72) * (1.0 - u / 0.72) * 0.5
	return Vector3(lerpf(-1.0, 1.0, u) * go, Shapes.TABLE + y, lerpf(z0, z1, u))

## How close the ball is to the player on a side (-1 or 1): 1 at the moment of the hit. Second value: where along the table edge.
func swing(side: float) -> Vector2:
	var hits := beat if side < 0.0 else beat - 1.0        # The left side hits at every even beat, the right side at every odd one.
	var near := absf(fposmod(hits + 1.0, 2.0) - 1.0)
	var which := roundf(hits * 0.5) * 2.0 + (0.0 if side < 0.0 else 1.0)
	return Vector2(smoothstep(0.55, 0.0, near), 0.2 * sin(which * 2.3))

## A coin flies into the fountain.
func toss(from: Vector3) -> void:
	var coin := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.025
	m.bottom_radius = 0.025
	m.height = 0.008
	coin.mesh = m
	coin.material_override = kit.metal("yellow")
	add_child(coin)
	coin.position = to_local(from)
	var to := coin.position.normalized() * Vector3(0.55, 0, 0.55) + Vector3(0, 0.24, 0)
	var start := coin.position
	var t := coin.create_tween()
	t.tween_method(func(u: float):
		coin.position = start.lerp(to, u) + Vector3(0, 1.4 * u * (1.0 - u), 0)
		coin.rotation.x = u * 25.0, 0.0, 1.0, 0.7)
	t.tween_callback(coin.queue_free)

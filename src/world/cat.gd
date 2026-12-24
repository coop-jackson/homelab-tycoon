extends Node3D
## The lab cat, or whatever animal the player picked. Naps, wanders between favorite spots, sits on a machine when the sim says so,
## and enjoys being petted. It only decorates: nothing here changes the rules.

const Kit := preload("res://src/world/kit.gd")
const Sim := preload("res://src/core/sim.gd")
const PetModel := preload("res://src/world/pet_model.gd")
const Content := preload("res://src/core/content.gd")

const SPEED := 0.75                   ## tiles per second
const NAP_SECONDS := [25.0, 55.0]     ## how long it stays in one place
## Special places per room: where the cat lies, the floor tile it jumps from, and the thing from data/rooms.json it lies on.
const PERCHES := {
	"bedroom": [[Vector3(4.38, 0.53, 2.2), Vector2i(2, 2), "bed"], [Vector3(3.75, 0.53, 1.75), Vector2i(2, 1), "bed"]],
	"garage": [[Vector3(6.05, 0.89, 0.48), Vector2i(6, 1), "bench"]],
	"basement": [[Vector3(8.45, 0.77, 1.5), Vector2i(7, 1), "crates"]],
	"office": [[Vector3(10.22, 0.745, 1.15), Vector2i(10, 2), "meeting"], [Vector3(10.05, 0.46, 0.38), Vector2i(10, 2), "meeting"]],
	"warehouse": [[Vector3(0.84, 0.54, 7.05), Vector2i(2, 7), "forklift"], [Vector3(11.58, 1.545, 0.5), Vector2i(11, 1), "pallets"]],
	"datacenter": [[Vector3(9.9, 0.765, 0.58), Vector2i(9, 1), "console"], [Vector3(7.86, 0.75, 0.55), Vector2i(7, 1), "console"]],
}

var sim: Sim
var world: Node
var pose := "sleep"                   ## sleep, sit or walk
var kind := "cat"                     ## see data/pets.json
var _curled: Node3D
var _standing: Node3D
var _legs := []
var _tail: Node3D
var _path := []                       ## points still to visit
var _then := "sleep"                  ## pose at the end of the path
var _wait := 12.0
var _on_device := 0                   ## uid of the machine it is sitting on because of a problem
var _tile := Vector2i(2, 2)           ## last floor tile
var _happy := 0.0
var _alert := 0.0                     ## 0 to 1: the mouse is on it
var _noticed := 0.0
var _on := {}                         ## the piece of decor it is on or walks to: its uid and place
var _face: Variant = null             ## where to look when it gets there
var _robot: Node3D                    ## the vacuum it plays with
var _ride := false                    ## on top of it, or behind it
var _fun := 0.0                       ## seconds until that gets boring
var _crumbs: Array[Vector3] = []      ## where the robot went, still to run along

func setup(p_sim: Sim, p_world: Node, k: Kit) -> void:
	sim = p_sim
	world = p_world
	_build(k)
	var spots := _spots()
	var spot: Array = spots[0] if not spots.is_empty() else [_floor(_tile), _tile]
	position = spot[0]
	_tile = spot[1]
	if spot.size() > 4 and spot[4] is String: _on = {"own": spot[4], "mark": sim.builtin.carried(spot[4])}
	rotation.y = 0.5
	_set_pose("sleep")
	sim.layout_changed.connect(_floor_changed)

func _build(k: Kit) -> void:
	kind = k.pet.get("kind", "cat")
	var m := PetModel.build(k, self, k.pet)
	_curled = m.curled
	_standing = m.standing
	_legs = m.legs
	_tail = m.tail

## Becomes another animal and goes on with what it was doing.
func dress(k: Kit) -> void:
	for n in [_curled, _standing]: n.queue_free()
	_build(k)
	_set_pose(pose)
	_happy = 2.0


# --- Deciding -------------------------------------------------------------------------------------

func _spots() -> Array:
	var out := []
	for p in PERCHES.get(sim.room_data().id, []):
		var by: Variant = sim.builtin.carried(p[2])
		if by == null: continue
		var from: Vector3 = by * _floor(p[1])
		out.append([by * p[0], Vector2i(floori(from.x), floori(from.z)), "", null, p[2]])
	# Any free floor tile will do too, and next to a warm rack is best.
	var free := _free_tiles()
	for f in sim.furniture:
		if f.slots.size() > 0 and f.slots.count(0) < f.slots.size():
			for step in [Vector2i(0, 1), Vector2i(1, 0)]:
				var near: Vector2i = Vector2i(f.x, f.y) + step
				if free.has(near): out.append([_floor(near), near])
	if not free.is_empty():
		var any: Vector2i = free.pick_random()
		out.append([_floor(any), any])
	if world.people.uses: out.append_array(world.people.uses.cat_spots())
	# Every animal has its own idea of a good place.
	var best := []
	match kind:
		"dog": best = _next_to(world.people.you.here(), free)
		"penguin":
			for f in sim.furniture:
				if Content.furniture()[f.type].has("cooling"): best.append_array(_next_to(Vector2i(f.x, f.y), free))
	if not best.is_empty():
		best.shuffle()
		for n in maxi(1, out.size() / 2): out.append(best[n % best.size()])
	return out

func _next_to(tile: Vector2i, free: Array) -> Array:
	return [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT].map(func(d): return tile + d).filter(func(t): return free.has(t)).map(func(t): return [_floor(t), t])

func _floor(tile: Vector2i) -> Vector3:
	return Vector3(tile.x + 0.5, 0.0, tile.y + 0.5)

func _grid() -> AStarGrid2D:
	var room := sim.room_data()
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, int(room.size[0]), int(room.size[1]))
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	for c in sim.builtin.blocked():
		if g.is_in_boundsv(c): g.set_point_solid(c)
	for f in sim.furniture:
		if sim.is_flat(f.type): continue
		for c in sim.footprint(f.type, f.x, f.y, f.rot):
			if g.is_in_boundsv(c): g.set_point_solid(c)
	return g

func _free_tiles() -> Array:
	var g := _grid()
	var out := []
	for x in g.region.size.x:
		for y in g.region.size.y:
			if not g.is_point_solid(Vector2i(x, y)): out.append(Vector2i(x, y))
	return out

## Walks along free tiles and jumps the last bit. If there is no way, it takes the shortcut only cats know.
func _go(target: Vector3, from_tile: Vector2i, then: String) -> void:
	var g := _grid()
	_path.clear()
	if g.is_in_boundsv(_tile) and g.is_in_boundsv(from_tile) and not g.is_point_solid(from_tile):
		g.set_point_solid(_tile, false)
		for tile in g.get_id_path(_tile, from_tile):
			_path.append(_floor(tile))
	if _path.is_empty() or _path[-1].distance_to(target) > 0.05:
		_path.append(target)
	_tile = from_tile
	_then = then
	_face = null
	_on = {}
	_set_pose("walk")

func _process(delta: float) -> void:
	_happy = maxf(0.0, _happy - delta)
	_noticed = maxf(0.0, _noticed - delta)
	_alert = lerpf(_alert, 1.0 if _noticed > 0.0 else 0.0, 1.0 - exp(-delta * 9.0))
	_animate()
	if not _path.is_empty():
		_walk(delta)
		return
	_check_problem()
	if _robot:
		_play(delta)
		return
	if _noticed > 0.0 and pose == "sit" and _on_device == 0: rotation.y = lerp_angle(rotation.y, world.yaw, 1.0 - exp(-delta * 5.0))
	elif _face != null: rotation.y = lerp_angle(rotation.y, _face, 1.0 - exp(-delta * 7.0))
	if _on_device == 0:
		_wait -= delta
		if _wait <= 0.0:
			_wait = randf_range(NAP_SECONDS[0], NAP_SECONDS[1])
			var robots: Array = world.people.uses.robots()
			if not robots.is_empty() and randf() < 0.4:
				_stalk(robots.pick_random())
				return
			var spot: Array = _spots().pick_random()
			if spot[0].distance_to(position) > 0.3 and not world.people.anyone_on(spot[1]) and not _taken(spot[0]):
				_go(spot[0], spot[1], spot[2] if spot.size() > 2 and spot[2] != "" else ("sleep" if randf() < 0.75 else "sit"))
				if spot.size() > 2:
					_face = spot[3]
					_on = {"own": spot[4], "mark": sim.builtin.carried(spot[4])} if spot[4] is String else {"of": spot[4].uid, "mark": world.people._mark(spot[4])}

## "Cat on the keyboard" is a real problem in the rules. Here the cat goes and sits there.
func _check_problem() -> void:
	var on := 0
	for i in sim.incidents:
		if i.type == "cat": on = int(i.target)
	if on == _on_device:
		return
	_leave_robot()
	_on_device = on
	if on == 0:
		_wait = 1.5
		return
	var at: Vector3 = world.device_top(on)
	if at == Vector3.INF:
		return
	var free := _free_tiles()
	free.sort_custom(func(a, b): return _floor(a).distance_to(at) < _floor(b).distance_to(at))
	_go(at, free[0] if not free.is_empty() else _tile, "sit")


# --- Decor ----------------------------------------------------------------------------------------

func _taken(at: Vector3) -> bool:
	return world.people.everyone().any(func(p): return p.visible and (p.plan.get("at", p.position) as Vector3).distance_to(at * Vector3(1, 0, 1)) < 0.5)

## Furniture moved. Jumps off when its place is gone, or when something stands where it was going.
func _floor_changed() -> void:
	if _robot or _on_device != 0 or world.people.kit == null:
		return
	var free := _free_tiles()
	var lost: bool = not _on.is_empty() and not world.people.still_there(_on)
	if position.y < 0.1 and _path.is_empty() and _on.is_empty() and not free.has(_tile): lost = true
	for p in _path:
		if p.y < 0.1 and not free.has(Vector2i(floori(p.x), floori(p.z))): lost = true
	if lost: _down()

func riding() -> bool:
	return _robot != null

## Sneaks up on the robot vacuum, which holds its breath.
func _stalk(robot: Node3D) -> void:
	robot.hold(14.0)
	_go(robot.position, robot.tile(), "sit")
	var before: Vector3 = _path[-2] if _path.size() > 1 else position
	_path[-1] = robot.position + ((before - robot.position) * Vector3(1, 0, 1)).limit_length(0.3)
	_robot = robot
	_ride = randf() < 0.6
	_fun = 0.0

func _play(delta: float) -> void:
	if not is_instance_valid(_robot) or not _robot.out:
		_robot = null            # Someone put the toy away.
		_down()
		return
	if _fun <= 0.0:
		_fun = randf_range(16.0, 28.0) if _ride else randf_range(7.0, 11.0)
		_crumbs.clear()
		_robot.trail.clear()
		_robot.hold(0.4 if _ride else 0.0)
		if _ride: _robot.guest = self
		else: _robot.scared = _fun
	_fun -= delta
	if _fun <= 0.0:
		_leave_robot()
		return
	_tile = _robot.tile()
	if _ride:
		position = _robot.top() if position.distance_to(_robot.top()) < 0.04 else position.move_toward(_robot.top(), delta * 2.2)
		rotation.y = lerp_angle(rotation.y, _robot.rotation.y, 1.0 - exp(-delta * 5.0))
		if pose != "sit": _set_pose("sit")
		return
	# Runs where the robot has been, so it never cuts through a rack.
	if not _robot.trail.is_empty() and (_crumbs.is_empty() or _crumbs[-1] != _robot.trail[-1]): _crumbs.append(_robot.trail[-1])
	var near := position.distance_to(_robot.position) < 0.38
	while not near and _crumbs.size() > 1 and position.distance_to(_crumbs[0]) < 0.03: _crumbs.pop_front()
	var goal: Vector3 = _robot.position if near or _crumbs.is_empty() else _crumbs[0]
	if (goal - position).length() > 0.02: rotation.y = lerp_angle(rotation.y, atan2(goal.x - position.x, goal.z - position.z), 1.0 - exp(-delta * 9.0))
	if pose != ("sit" if near else "walk"): _set_pose("sit" if near else "walk")
	if not near and not _crumbs.is_empty(): position = position.move_toward(goal, delta * SPEED * 1.35)

## Steps off to a side with space.
func _leave_robot() -> void:
	if _robot == null:
		return
	if is_instance_valid(_robot) and _path.is_empty():
		var from := position
		_robot.guest = null
		_robot.scared = 0.0
		_robot.stop(1.5)
		_down()
		for i in 8:
			var p: Vector3 = _robot.position * Vector3(1, 0, 1) + Vector3(sin(i * PI / 4.0), 0, cos(i * PI / 4.0)) * 0.45
			if from.y > 0.05 and world.people._clear(p, p):
				_path.assign([p])
				_tile = Vector2i(floori(p.x), floori(p.z))
				break
	elif is_instance_valid(_robot): _robot.hold(0.0)
	_robot = null

## To the nearest free floor, from wherever it is.
func _down() -> void:
	var free := _free_tiles()
	if free.is_empty(): return
	free.sort_custom(func(a, b): return _floor(a).distance_to(position) < _floor(b).distance_to(position))
	_tile = free[0]
	_go(_floor(free[0]), free[0], "sit")
	_wait = randf_range(3.0, 6.0)


# --- Moving ---------------------------------------------------------------------------------------

func _set_pose(p: String) -> void:
	pose = p
	_curled.visible = p == "sleep"
	_standing.visible = p != "sleep"
	_standing.rotation = Vector3({"penguin": 0.0, "rabbit": -0.3}.get(kind, -0.5) if p == "sit" else 0.0, 0, 0)
	_standing.position.y = -0.03 if p == "sit" and kind != "penguin" else 0.0
	if p != "walk":
		for l in _legs: l.rotation.x = 0.0

func _walk(delta: float) -> void:
	var goal: Vector3 = _path[0]
	var flat := Vector3(goal.x - position.x, 0, goal.z - position.z)
	if flat.length() > 0.02:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 1.0 - exp(-delta * 9.0))
	var jump := absf(goal.y - position.y) > 0.05
	position = position.move_toward(goal, delta * SPEED * (2.6 if jump else 1.0))
	if position.distance_to(goal) < 0.01:
		_path.pop_front()
		if _path.is_empty():
			_set_pose(_then)

func _animate() -> void:
	var t := Time.get_ticks_msec() * 0.001
	if pose == "sleep":
		_curled.scale = Vector3(1.0 - 0.05 * _alert, 1.0 + 0.035 * sin(t * 2.2) + 0.16 * _alert, 1.0 - 0.05 * _alert)
		return
	if pose == "walk":
		match kind:
			"rabbit":
				# Hops: both hind legs push, and the front follows.
				var hop := fmod(t * 2.6, 1.0)
				_standing.position.y = 0.075 * sin(hop * PI)
				_standing.rotation.x = 0.22 * cos(hop * PI)
				for i in _legs.size(): _legs[i].rotation.x = (0.7 if i % 2 == 0 else -0.6) * sin(hop * PI)
			"penguin":
				_standing.rotation.z = 0.16 * sin(t * 9.0)
				for i in _legs.size(): _legs[i].rotation.x = maxf(0.0, sin(t * 9.0 + PI * i)) * -0.5
			_:
				for i in _legs.size(): _legs[i].rotation.x = sin(t * 13.0 + (PI if i in [1, 2] else 0.0)) * 0.55
	_tail.rotation = Vector3(-0.45, 0, sin(t * (5.0 if _happy > 0.0 else 1.6)) * (0.4 + 0.25 * _alert))

## A box around the cat, for the mouse.
func bounds() -> AABB:
	return AABB(global_position + Vector3(-0.24, -0.02, -0.24), Vector3(0.48, 0.42 if pose != "sleep" or kind == "penguin" else 0.28, 0.48))

## How high its back is, for a hand.
func back() -> float:
	return 0.38 if kind == "penguin" else (0.17 if pose == "sleep" else 0.34)

## The mouse is on it: it stretches in its sleep, or looks up.
func notice() -> void:
	_noticed = 0.3

func pet() -> void:
	_happy = 3.0
	_wait = maxf(_wait, 6.0)

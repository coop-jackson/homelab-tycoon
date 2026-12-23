extends Node3D
## Dusty, the robot vacuum. Leaves its little house, drives over the free floor, waits for people,
## and carries the cat. It only decorates. Everything here runs in real time.

const SPEED := 0.42                 ## tiles per second
const REST := [9.0, 22.0]           ## seconds at home between two rounds
const ROOM := 0.44                  ## how close it gets to people

var world: Node                     ## null in the shop picture
var home := Transform3D()           ## where it sleeps
var guest: Node3D                   ## the cat, while it rides
var trail: Array[Vector3] = []      ## where it has been, newest last. The cat runs along it
var scared := 0.0                   ## seconds that it drives faster, because something with claws is behind it
var out := false                    ## on the free floor, not in its house
var _path: Array[Vector3] = []
var _going_home := false
var _left := 2.5
var _legs := 0                      ## rooms to clean before it goes home
var _wait := 0.0

func live(p_world: Node, base: Transform3D) -> void:
	world = p_world
	home = base * Transform3D(Basis(), position)
	top_level = true
	transform = home
	_left = randf_range(2.0, 6.0)

func tile() -> Vector2i:
	return Vector2i(floori(position.x), floori(position.z))

## Where a passenger sits.
func top() -> Vector3:
	return position + Vector3(0, 0.1, 0)

## Stands still for a moment, so the cat can climb on.
func hold(seconds: float) -> void:
	_wait = seconds

## Forgets where it was going, and thinks for a moment.
func stop(seconds: float) -> void:
	_path.clear()
	_wait = seconds

func _step_out() -> Vector3:
	return home * Vector3(0, -home.origin.y, 1.05)

func _process(delta: float) -> void:
	if world == null or world.people.kit == null:
		return
	if guest and not is_instance_valid(guest): guest = null
	scared = maxf(0.0, scared - delta)
	if out and not world.people.is_open(tile()) and not (_going_home and _path.size() == 1):
		_carried_home()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if not _path.is_empty():
		_drive(delta)
	elif out:
		_next_leg()
	else:
		_left -= delta
		if _left <= 0.0:
			_left = 3.0
			if world.people.is_open(_front_tile()): _leave()

func _front_tile() -> Vector2i:
	var p := _step_out()
	return Vector2i(floori(p.x), floori(p.z))

func _leave() -> void:
	_going_home = false
	_legs = randi_range(4, 8)
	_path.assign([_step_out()])

func _next_leg() -> void:
	var people: Node = world.people
	_legs -= 1
	_going_home = _legs <= 0 and guest == null and scared <= 0.0
	var to := _front_tile()
	if not _going_home:
		var near: Array = people._area.keys().filter(func(t): return people._area[t] == people._area[tile()] and t != tile() and not people.anyone_on(t))
		if near.is_empty():
			_legs = 0
			_wait = 1.5
			return
		to = near.pick_random()
	if not people.is_open(to) or people._area[to] != people._area[tile()]:
		_going_home = false      # Something stands in front of the house. It keeps cleaning.
		_wait = 1.0
		return
	var goal: Vector3 = _step_out() if _going_home else people.middle(to) + Vector3(randf_range(-0.22, 0.22), 0, randf_range(-0.22, 0.22))
	_path = people.path(tile(), to, position, goal)
	if _going_home: _path.append(home.origin)

func _drive(delta: float) -> void:
	var goal := _path[0]
	var inside := not out or (_going_home and _path.size() == 1)
	var flat := Vector3(goal.x - position.x, 0, goal.z - position.z)
	var back := inside and _going_home          # Parks backwards, so its eyes look out of the door.
	if flat.length() > 0.02:
		var dir := flat.normalized()
		if not inside and _someone_ahead(dir):
			# Polite: waits, then looks for another way.
			_wait = 0.6
			_path.clear()
			return
		if not inside and not world.people.is_open(Vector2i(floori(position.x + dir.x * 0.25), floori(position.z + dir.z * 0.25))):
			_path.clear()
			return
		var want := atan2(dir.x, dir.z) + (PI if back else 0.0)
		var off := wrapf(want - rotation.y, -PI, PI)
		rotation.y += clampf(off, -delta * 3.2, delta * 3.2)
		if absf(off) > 0.35: return             # Turns on the spot first.
	var pace := SPEED * (2.1 if scared > 0.0 else (0.8 if guest else 1.0))
	position = position.move_toward(goal, delta * pace)
	if out and (trail.is_empty() or trail[-1].distance_to(position) > 0.12):
		trail.append(position)
		if trail.size() > 40: trail.pop_front()
	if position.distance_to(goal) < 0.01:
		_path.pop_front()
		if not out:
			out = true
			trail.clear()
		elif _going_home and _path.is_empty():
			out = false
			rotation.y = home.basis.get_euler().y
			_left = randf_range(REST[0], REST[1])

func _someone_ahead(dir: Vector3) -> bool:
	for p in world.people.everyone():
		if p.visible and p.position.distance_to(position + dir * 0.2) < ROOM: return true
	return false

## Furniture landed on it. Somebody carries it home.
func _carried_home() -> void:
	guest = null
	out = false
	_path.clear()
	trail.clear()
	transform = home
	_left = randf_range(REST[0], REST[1])
	scale = Vector3.ONE * 0.1
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

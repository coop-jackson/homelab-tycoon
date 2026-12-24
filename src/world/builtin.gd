extends RefCounted
## The things a place comes with, in the 3D view: where they are now, what the mouse hits, and where they may go.
## rooms.gd builds each of them as a node of its own (Kit.fix). The rules and the save are in src/core/fixtures.gd.

const Fixtures := preload("res://src/core/fixtures.gd")
const Content := preload("res://src/core/content.gd")
const WallSpace := preload("res://src/world/wall_space.gd")

const FIRST := 1000000           ## their numbers, far above those of bought things
const NEAR := 0.09               ## closer to the first place than this snaps to it

var world: Node
var sim: RefCounted
var glow: Node
var list := {}                   ## number -> {id, name, how, node, home, box, size, shown}
var _held := 0
var _lamps := []                 ## [lamp, its first place]

func _init(p_world: Node, p_sim: RefCounted) -> void:
	world = p_world
	sim = p_sim

## things: from Rooms.build().
func begin(things: Array) -> void:
	list.clear()
	_lamps = []
	_held = 0
	var first := Fixtures.standing(sim.room_data())
	for i in things.size():
		var t: Dictionary = things[i].duplicate()
		var box := AABB()
		for n in t.node.get_children():
			if not n is MeshInstance3D: continue
			var part: AABB = n.transform * n.mesh.get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
		if box.size == Vector3.ZERO: continue       # Fairy lights in a design without them.
		t.box = box
		if t.how == "floor":
			t.merge(first[t.id], true)      # Its tiles.
		t.shown = "new"
		list[FIRST + i] = t
	refresh()

func has(uid: int) -> bool:
	return list.has(uid)

func number(id: String) -> int:
	for uid in list: if list[uid].id == id: return uid
	return 0

## Puts everything where it belongs. Says whether something changed.
func refresh() -> bool:
	var changed := false
	for uid in list:
		var t: Dictionary = list[uid]
		var gone := away(uid)
		t.node.visible = not gone and uid != _held
		var now := "gone" if gone else str(where(uid))
		if now == t.shown: continue
		changed = true
		t.shown = now
		var at := where(uid)
		if at.has("wall"):
			var wall: Node3D = world._wall(at.wall).node
			if t.node.get_parent() != wall:
				t.node.get_parent().remove_child(t.node)
				wall.add_child(t.node)
		t.node.transform = shape(uid, at)
		if world.glow: world.glow.moved(t.node, t.node.transform)
	if changed:
		world._wall_full = {}      # What was known about the walls is old now.
		_light()
	return changed

## The lamps of the room. Some hang above a table, and go along with it.
func light(lamps: Array) -> void:
	_lamps = lamps.map(func(n): return [n, n.position])
	_light()

func _light() -> void:
	for uid in list:
		var t: Dictionary = list[uid]
		if not t.has("lamp") or t.lamp >= _lamps.size() or away(uid): continue
		var from: Transform3D = world._wall(t.home).node.transform if on_wall(uid) else Transform3D.IDENTITY
		var to: Transform3D = t.node.get_parent().transform if on_wall(uid) else Transform3D.IDENTITY
		_lamps[t.lamp][0].position = to * t.node.transform * (from.affine_inverse() * _lamps[t.lamp][1])

## Put away by the player, or a picture hangs in its place. That happens when a room changes its design.
func away(uid: int) -> bool:
	var t: Dictionary = list[uid]
	if sim.builtin.gone(t.id): return true
	if not on_wall(uid) or uid == _held: return false
	var at := where(uid)
	var near: Array = sim.art.filter(func(a): return a.wall == at.wall)
	var sign := str(at, near)
	if t.get("sign", "") != sign:
		t.sign = sign
		t.covered = not near.is_empty() and _behind_picture(uid, at)
	return t.covered

## Whether it would stick out through a picture. The flat space around a string of lights does not count.
func _behind_picture(uid: int, at: Dictionary) -> bool:
	var t: Dictionary = list[uid]
	var alone: RefCounted = null
	for a in sim.art:
		var info := Content.item(a.type)
		if a.wall != at.wall or absf(a.along - at.along) >= (info.w + t.box.size.x) / 2.0 or absf(a.up - at.up) >= (info.h + t.box.size.y) / 2.0: continue
		if alone == null:
			var mid: Vector3 = t.box.get_center()
			alone = WallSpace.new(null, world._wall(at.wall).len, world._wall_high, []).with([[t.node, Transform3D(Basis(), Vector3(at.along - mid.x, at.up - mid.y, 0))]])
		if alone.room_for(a.along, a.up, info.w, info.h) == INF: return true
	return false

func on_wall(uid: int) -> bool:
	return list[uid].home != ""

## Where it is: {wall, along, up} on a wall, {x, y, rot} on the floor. For a rug x and y are steps from its first place.
func where(uid: int) -> Dictionary:
	var t: Dictionary = list[uid]
	if on_wall(uid):
		var hung: Dictionary = sim.builtin.hung(t.id)
		return hung if not hung.is_empty() else first_place(uid)
	var at: Array = sim.builtin.spot(t.id)
	return {"x": at[0], "y": at[1], "rot": at[2]}

func first_place(uid: int) -> Dictionary:
	var t: Dictionary = list[uid]
	var mid: Vector3 = t.box.get_center()
	return {"wall": t.home, "along": mid.x, "up": mid.y}

func at_first(uid: int, at: Dictionary) -> bool:
	var home := first_place(uid)
	return at.wall == home.wall and absf(at.along - home.along) < 0.001 and absf(at.up - home.up) < 0.001

## Its transform at a place, inside the wall or the room.
func shape(uid: int, at: Dictionary) -> Transform3D:
	var t: Dictionary = list[uid]
	if on_wall(uid):
		var mid: Vector3 = t.box.get_center()
		var off := 0.0
		if not at_first(uid, at):
			off = world._space(at.wall, t.id).room_for(at.along, at.up, t.box.size.x, t.box.size.y, t.how == "string")
			if off == INF: off = 0.0
		return Transform3D(Basis(), Vector3(at.along - mid.x, at.up - mid.y, off))
	if t.how != "floor":
		var c: Vector3 = t.box.get_center() * Vector3(1, 0, 1)
		return Transform3D(Basis(), c + Vector3(at.x, 0, at.y)) * Transform3D(Basis(Vector3.UP, at.rot * PI / 2), Vector3.ZERO) * Transform3D(Basis(), -c)
	return Fixtures.carry(t, at.x, at.y, at.rot)

## [transform, box] for the mouse, like the other things in world.gd.
func bounds(uid: int) -> Array:
	var t: Dictionary = list[uid]
	var base: Transform3D = t.node.get_parent().transform if on_wall(uid) else Transform3D.IDENTITY
	return [base * shape(uid, where(uid)), t.box.grow(0.01)]

func seen(uid: int) -> bool:
	return list[uid].node.visible and (not on_wall(uid) or list[uid].node.get_parent().visible)

## The nearest one on the ray: {d, uid}.
func pick(ray: Array) -> Dictionary:
	var best := {"d": INF, "uid": 0}
	for uid in list:
		if not seen(uid): continue
		var hit: float = world._ray_box(ray, bounds(uid))
		if hit < best.d: best = {"d": hit, "uid": uid}
	return best

## What is on a wall now, for wall_space.gd: [node, transform]. but: the id of one to leave out.
func on(wall: String, but := "") -> Array:
	var out := []
	for uid in list:
		var t: Dictionary = list[uid]
		if not on_wall(uid) or t.id == but or away(uid): continue
		if t.node.get_parent() == world._wall(wall).node: out.append([t.node, t.node.transform])
	return out

## Hanging things keep their height, and so does what is nearly as tall as the wall.
func _keeps_height(uid: int) -> bool:
	return list[uid].how == "hanging" or list[uid].box.size.y > world._wall_high - 0.6

## The place on the wall for a point there. Close to the first one it snaps to it.
func along_wall(uid: int, wall: String, long: float, at: Vector2) -> Dictionary:
	var box: AABB = list[uid].box
	var home := first_place(uid)
	if wall == home.wall and absf(at.x - home.along) < NEAR and (_keeps_height(uid) or absf(at.y - home.up) < NEAR): return home
	var side := maxf(long / 2.0 - box.size.x / 2.0 - 0.05, 0.0)
	var up: float = home.up if _keeps_height(uid) else clampf(snappedf(at.y, 0.05), box.size.y / 2.0 + 0.2, world._wall_high - box.size.y / 2.0 - 0.1)
	return {"wall": wall, "along": clampf(snappedf(at.x, 0.05), -side, side), "up": up}

func fits_wall(uid: int, at: Dictionary) -> bool:
	var t: Dictionary = list[uid]
	var fixed := _keeps_height(uid)
	var home := at_first(uid, at)
	# The first place was made for it, so only what came there later can be in the way.
	if home: return not _behind_picture(uid, at) and not list.keys().any(func(other): return other != uid and _came_here(other, at.wall, t.box))
	if not sim.fits_wall(t.box.size.x - (0.08 if t.how == "string" else 0.0), t.box.size.y, at.wall, at.along, at.up, 0, fixed): return false
	var top := 0.3 if t.how == "hanging" else 0.0      # Its rope may pass a pipe.
	return world._space(at.wall, t.id).room_for(at.along, at.up - top / 2.0, t.box.size.x, t.box.size.y - top, t.how == "string") < INF

## Something else from this room was moved in front of that part of the wall.
func _came_here(uid: int, wall: String, part: AABB) -> bool:
	if not on_wall(uid) or away(uid): return false
	var at := where(uid)
	var box: AABB = list[uid].box
	return at.wall == wall and not at_first(uid, at) and absf(at.along - part.get_center().x) < (box.size.x + part.size.x) / 2.0 and absf(at.up - part.get_center().y) < (box.size.y + part.size.y) / 2.0

## Moving: the thing itself hides, a copy follows the mouse.
func hold(uid: int) -> Node3D:
	_held = uid
	list[uid].node.visible = false
	var copy := Node3D.new()
	for n in list[uid].node.get_children():
		if not n is MeshInstance3D: continue
		var part := MeshInstance3D.new()
		part.mesh = n.mesh
		part.transform = n.transform
		copy.add_child(part)
	return copy

func let_go() -> void:
	if list.has(_held): list[_held].node.visible = not away(_held)
	_held = 0

## Back from the boxes to its last place. Says no when something is there now.
func bring_back(uid: int) -> bool:
	var t: Dictionary = list[uid]
	return (not on_wall(uid) or fits_wall(uid, where(uid))) and sim.builtin.bring_back(t.id)

## What is not in the room now: [number, name].
func stored() -> Array:
	return list.keys().filter(away).map(func(uid): return [uid, list[uid].name])

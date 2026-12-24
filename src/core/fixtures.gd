extends RefCounted
## Things a place comes with, like the bed or a guitar on the wall. They can be moved and put away, but they belong to
## their place and stay there when the lab moves on. What stands on the floor is listed in data/rooms.json, because it
## takes up tiles. What hangs on a wall depends on the room design and is only known to the 3D view, by its id.

const Content := preload("res://src/core/content.gd")

## The door to the house came to the garage with version 0.10.0. Pictures from older saves may hang there.
const HOUSE_DOOR := Rect2(0.52, 0.0, 1.06, 2.1)

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

## What stands on the floor of a room at first: id -> {id, name, at, size}.
static func standing(room: Dictionary) -> Dictionary:
	var out := {}
	for t in room.get("things", []): out[t.id] = t
	return out

func _here() -> Dictionary:
	return sim.fixtures.get(sim.room_data().id, {})

func _note(id: String) -> Dictionary:
	return sim.fixtures.get_or_add(sim.room_data().id, {}).get_or_add(id, {})

func gone(id: String) -> bool:
	return _here().get(id, {}).get("gone", false)

## Nobody has touched it yet.
func untouched(id: String) -> bool:
	return not _here().has(id)

## [x, y, quarter turns] of something on the floor. home: where it was at first, for things the rules do not know (rugs).
func spot(id: String, home := Vector2i.ZERO) -> Array:
	var note: Dictionary = _here().get(id, {})
	var first := standing(sim.room_data())
	if first.has(id): home = Vector2i(int(first[id].at[0]), int(first[id].at[1]))
	return [int(note.get("x", home.x)), int(note.get("y", home.y)), int(note.get("rot", 0))]

## {wall, along, up} of something on a wall, {} while it hangs where it always did.
func hung(id: String) -> Dictionary:
	var note: Dictionary = _here().get(id, {})
	return note if note.has("wall") else {}

static func cells(size: Array, x: int, y: int, rot: int) -> Array:
	var out := []
	for a in int(size[0] if rot % 2 == 0 else size[1]):
		for b in int(size[1] if rot % 2 == 0 else size[0]): out.append(Vector2i(x + a, y + b))
	return out

## Tiles that are taken by what came with the room: tile -> id.
func blocked(but := "") -> Dictionary:
	var out := {}
	var first := standing(sim.room_data())
	for id in first:
		if id == but or gone(id): continue
		var at := spot(id)
		for c in cells(first[id].size, at[0], at[1], at[2]): out[c] = id
	return out

## How everything that belongs to a floor thing moves with it, from its first place to another one.
## t: its entry in data/rooms.json.
static func carry(t: Dictionary, x: int, y: int, rot: int) -> Transform3D:
	var from := Vector3(t.at[0] + t.size[0] / 2.0, 0, t.at[1] + t.size[1] / 2.0)
	var to := Vector3(x + t.size[rot % 2] / 2.0, 0, y + t.size[1 - rot % 2] / 2.0)
	return Transform3D(Basis(Vector3.UP, rot * PI / 2), to) * Transform3D(Basis(), -from)

## The same for where it is now. null when it was put away, or belongs to another room.
func carried(id: String) -> Variant:
	if gone(id) or not standing(sim.room_data()).has(id): return null
	var at := spot(id)
	return carry(standing(sim.room_data())[id], at[0], at[1], at[2])

func can_stand(id: String, x: int, y: int, rot: int) -> bool:
	var first := standing(sim.room_data())
	if not first.has(id): return false
	var room: Dictionary = sim.room_data()
	var taken := blocked(id)
	for f in sim.furniture:
		if sim.is_flat(f.type): continue
		for c in sim.footprint(f.type, f.x, f.y, f.rot): taken[c] = f.type
	return cells(first[id].size, x, y, rot).all(func(c): return c.x >= 0 and c.y >= 0 and c.x < room.size[0] and c.y < room.size[1] and not taken.has(c))

func stand(id: String, x: int, y: int, rot: int) -> bool:
	if standing(sim.room_data()).has(id) and not can_stand(id, x, y, rot): return false
	var note := _note(id)
	note.erase("gone")
	note.merge({"x": x, "y": y, "rot": rot}, true)
	sim.layout_changed.emit()
	return true

func hang(id: String, wall: String, along: float, up: float) -> void:
	var note := _note(id)
	note.erase("gone")
	note.merge({"wall": wall, "along": along, "up": up}, true)
	sim.layout_changed.emit()

func put_away(id: String) -> void:
	_note(id).gone = true
	sim.layout_changed.emit()
	sim.economy_changed.emit()

## Back to where it was in the end, if nothing stands there now.
func bring_back(id: String) -> bool:
	if not gone(id): return false
	var at := spot(id)
	if standing(sim.room_data()).has(id) and not can_stand(id, at[0], at[1], at[2]): return false
	var note := _note(id)
	note.erase("gone")
	if note.is_empty(): sim.fixtures[sim.room_data().id].erase(id)
	sim.layout_changed.emit()
	sim.economy_changed.emit()
	return true

## For saves: what makes no sense is forgotten, and the thing is back where it was.
func clean() -> void:
	if sim.room_data().id == "garage":
		for a in sim.art.duplicate():
			var info := Content.item(a.type)
			if a.wall == "z0" and Rect2(a.along - info.w / 2.0, a.up - info.h / 2.0, info.w, info.h).intersects(HOUSE_DOOR): sim.take_down(a.uid)
	var rooms := {}
	for r in Content.rooms(): rooms[r.id] = r
	for room in sim.fixtures.keys():
		if not rooms.has(room) or not sim.fixtures[room] is Dictionary:
			sim.fixtures.erase(room)
			continue
		for id in sim.fixtures[room].keys():
			var note: Variant = sim.fixtures[room][id]
			if not note is Dictionary or (note.has("wall") and not (note.wall in ["x0", "x1", "z0", "z1"] and note.has_all(["along", "up"]))): sim.fixtures[room].erase(id)

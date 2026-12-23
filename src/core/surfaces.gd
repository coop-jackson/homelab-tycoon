extends RefCounted
## Wallpaper, wall paint and floors. Bought once and kept for good. Every room remembers what is on its walls and its floor.

const Content := preload("res://src/core/content.gd")
const PARTS := {"wall": "walls", "floor": "floors"}

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

## Everything there is for "wall" or "floor": id -> its entry in data/surfaces.json.
static func all(part: String) -> Dictionary:
	return Content.surfaces()[PARTS[part]]

## "wall", "floor", or "" for an id that does not exist.
static func part_of(id: String) -> String:
	for part in PARTS:
		if all(part).has(id): return part
	return ""

static func info(id: String) -> Dictionary:
	return all(part_of(id))[id] if part_of(id) != "" else {}

func owns(id: String) -> bool:
	return sim.surfaces.has(id)

func unlocked(id: String) -> bool:
	return info(id).get("tier", INF) <= sim.room_data().tier

## What is on the walls or the floor of this room. "" is the look the room came with.
func used(part: String) -> String:
	return sim.painted.get(sim.room_data().id, {}).get(part, "")

func comfort() -> float:
	return PARTS.keys().reduce(func(sum, part): return sum + info(used(part)).get("comfort", 0.0), 0.0)

## Pays and puts it up at once.
func buy(id: String) -> bool:
	if owns(id) or not unlocked(id) or not sim._spend(info(id).price): return false
	sim.surfaces[id] = true
	return use(id)

func use(id: String) -> bool:
	if not owns(id): return false
	_put(part_of(id), id)
	return true

## Back to how the room was.
func restore(part: String) -> void:
	_put(part, "")

func _put(part: String, id: String) -> void:
	var here: Dictionary = sim.painted.get_or_add(sim.room_data().id, {})
	if id == "": here.erase(part)
	else: here[part] = id
	sim.layout_changed.emit()
	sim.economy_changed.emit()

## For saves: what this version does not know is left out. A color is no reason to refuse a save.
func clean() -> void:
	for id in sim.surfaces.keys():
		if part_of(id) == "": sim.surfaces.erase(id)
	var rooms: Array = Content.rooms().map(func(r): return r.id)
	for room in sim.painted.keys():
		if not room in rooms or not sim.painted[room] is Dictionary:
			sim.painted.erase(room)
			continue
		for part in sim.painted[room].keys():
			var id: String = str(sim.painted[room][part])
			if part_of(id) != part or not owns(id): sim.painted[room].erase(part)

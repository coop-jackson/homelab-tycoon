extends Node3D
## Everyone in the lab: the player's character and, from the office on, some of the employees.
## Knows the free floor, finds ways and good places to stand, and hands out things to do.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const Looks := preload("res://src/core/looks.gd")
const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const Person := preload("res://src/world/person.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const DecorUse := preload("res://src/world/decor_use.gd")

signal said(text: String, who: Node3D)      ## a short line for a speech bubble

const MAX_STAFF := 4
const MAX_GUESTS := 5
const STAY_SECONDS := 35.0                   ## guests stay at least this long, however fast the days go
const STAFF_ROOM := 3                        ## the office suite
const CLOSE := 0.2                           ## from the edge of a tile to someone who works on what stands next to it
const QUIET_SECONDS := 90.0                  ## between lines that nobody asked for
## Decor worth wiping, and how high. Nobody dusts a beanbag.
const DUSTY := {"record_player": 0.66, "mini_fridge": 0.85, "arcade": 0.8, "coffee_corner": 0.76, "vending": 0.9, "statue": 0.72}

## Places that belong to the rooms. window: what to look at. power: where the breakers are. counter: coffee.
## bench: something to tinker with. console: keyboards to stand at.
## seats: free tile, points on the way in, the seat, its height, and the direction it faces.
## own: which thing from data/rooms.json they belong to. They move with it, and are gone when it is put away.
const PLACES := {
	"bedroom": {"own": {"bed": "bed", "seats": "bed"}, "bed": {"tile": Vector2i(2, 1), "at": Vector3(3.27, 0, 1.35), "seat": 0.52, "face": -PI / 2, "lie": Vector3(3.62, 0.61, 1.31)}, "window": [Vector3(1.25, 1.7, 0)], "power": Vector3(0, 1.4, 1.25),
		"seats": [[Vector2i(2, 2), [], Vector3(3.26, 0, 2.25), 0.52, -PI / 2], [Vector2i(3, 3), [], Vector3(3.75, 0, 2.7), 0.52, 0.0]]},
	"garage": {"own": {"bench": "bench"}, "window": [Vector3(1.5, 1.7, 0)], "power": Vector3(5.6, 1.35, 0.85), "bench": [Vector3(5.8, 0.93, 0.85), Vector3(6.4, 0.93, 0.85)]},
	"basement": {"own": {"bench": "crates"}, "window": [Vector3(0, 1.9, 4.4), Vector3(0, 1.9, 1.8)], "power": Vector3(0, 1.3, 3.1), "bench": [Vector3(8.4, 0.75, 1.75)]},
	"office": {"own": {"counter": "coffee", "seats": "meeting"}, "window": [Vector3(1.45, 1.5, 0), Vector3(4.2, 1.5, 0), Vector3(7.0, 1.5, 0), Vector3(0, 1.5, 2.95)], "power": Vector3(0, 1.4, 4.4), "counter": [Vector3(0.69, 0.95, 5.5)],
		"seats": [[Vector2i(9, 2), [Vector3(9.5, 0, 1.72)], Vector3(9.42, 0, 1.12), 0.44, 1.75], [Vector2i(9, 2), [Vector3(9.52, 0, 1.7), Vector3(10.2, 0, 1.68)], Vector3(10.68, 0, 1.12), 0.44, -1.75]]},
	"warehouse": {"own": {"bench": "pallets"}, "window": [Vector3(1.8, 2.6, 0), Vector3(5.25, 2.6, 0), Vector3(8.7, 2.6, 0)], "power": Vector3(0, 1.5, 3.35), "bench": [Vector3(11.7, 1.15, 0.85), Vector3(13.1, 1.15, 0.85)]},
	"datacenter": {"own": {"console": "console"}, "window": [Vector3(9.0, 1.8, 0.9), Vector3(6.4, 1.8, 0), Vector3(12.0, 1.8, 0)], "power": Vector3(0, 1.25, 7.1),
		"console": [Vector3(8.38, 0.765, 0.7), Vector3(9.9, 0.765, 0.7)]},
}

var sim: Sim
var world: Node                              ## world.gd
var you: Person                              ## the player's character
var uses: DecorUse                           ## what to do with the decor
var crew: Array[Person] = []
var guests := {}                             ## who came to visit: key -> {who, since}
var _all: Array[Person] = []
var kit: Kit
var _room := ""
var _places := {}                            ## PLACES for this room, with everything where it is now
var _size := Vector2i.ONE
var _grid := AStarGrid2D.new()
var _area := {}                              ## free tile -> number of the connected floor it belongs to
var _dirty := false
var _last_uid := 0                           ## newest thing the sim had when we looked last
var _news := 0                               ## new hardware nobody has looked at yet
var _mat: Material
var _quiet := 0.0
var _roll_call := 0.0
var _stool: Node3D
var _keys: Node3D
var _duvet: Node3D                           ## the part of the blanket over someone asleep
var _stool_at := 0.0                         ## 0 under the desk, 1 pulled out

func setup(p_sim: Sim, p_world: Node) -> void:
	sim = p_sim
	world = p_world
	uses = DecorUse.new(self)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_last_uid = sim.next_uid
	sim.layout_changed.connect(func(): _dirty = true)
	you = _add("", 0)

func _add(job: String, number: int) -> Person:
	var p := Person.new()
	p.setup(sim, self, job, number)
	p.visible = false
	add_child(p)
	_all.append(p)
	return p

## The room was built, for the first time, anew or in other light.
func enter(p_kit: Kit) -> void:
	kit = p_kit
	_mat = Person.paint(kit)
	var room := sim.room_data()
	var moved: bool = _room != room.id
	_room = room.id
	_size = Vector2i(int(room.size[0]), int(room.size[1]))
	_survey()
	you.wear(kit, sim.character)
	for p in crew: p.wear(kit, Looks.crew_look(p.job, p.number))
	for g in guests.values(): g.who.wear(kit, g.look)
	_furnish()
	if moved:
		_last_uid = sim.next_uid
		_news = 0
		you.arrive(nearest_free(Vector3(_size.x * 0.5, 0, _size.y * 0.72), you))
		for p in crew: p.arrive(_any_tile(p))
		for g in guests.values(): g.who.arrive(_any_tile(g.who))
	_call_crew()

## Changes the player's character on the spot.
func dress(look: Dictionary) -> void:
	if kit: you.wear(kit, look)

func _process(delta: float) -> void:
	if kit == null:
		return
	if _dirty:
		_survey()
		_place_stool()
		for p in everyone(): p.floor_changed()
		_look_for_news()
	_quiet -= delta
	_roll_call -= delta
	if _roll_call <= 0.0:
		_roll_call = 1.0
		_call_crew()
		_call_guests()
	uses.step(delta)
	_slide_stool(delta)

func everyone() -> Array[Person]:
	return _all

## Employees show up when there is an office for them. The night crew are several people.
func _call_crew() -> void:
	var due := []
	if sim.room >= STAFF_ROOM:
		for job in sim.staff:
			due.append([job, 0])
		for n in [1, 2, 3]:
			if sim.staff.has("night_crew"): due.append(["night_crew", n])
		due = due.slice(0, MAX_STAFF)
	for p in crew.duplicate():
		if not due.any(func(d): return d[0] == p.job and d[1] == p.number):
			crew.erase(p)
			_all.erase(p)
			p._drop_steps()
			p.queue_free()
	for d in due:
		if not crew.any(func(p): return d[0] == p.job and d[1] == p.number):
			var p := _add(d[0], d[1])
			crew.append(p)
			p.wear(kit, Looks.crew_look(p.job, p.number))
			p.arrive(_any_tile(p))


## Visitors from the story events. They hop in from the edge of the room, and out again when their time is over.
func _call_guests() -> void:
	var due := {}
	for g in sim.story.state.guests:
		for n in g.count:
			if due.size() < MAX_GUESTS: due["%s %d %d" % [g.kind, g.seed, n]] = [g, n]
	var now := Time.get_ticks_msec() * 0.001
	for key in guests.keys():
		var g: Dictionary = guests[key]
		if not due.has(key) and not g.who.leaving and now - g.since > STAY_SECONDS:
			g.who.leaving = true
			g.who._left = 0.0
			g.since = now
		elif g.who.leaving and now - g.since > 14.0: gone(g.who)        # Found no way out. It happens.
	for key in due:
		if guests.has(key) or not world.controls: continue
		var edge := _edge_tile()
		if edge.x < 0: return
		var made := Looks.guest(due[key][0].kind, due[key][1], due[key][0].seed)
		var p := _add("guest", due[key][1])
		p.kind = due[key][0].kind
		guests[key] = {"who": p, "since": now, "look": made.look}
		p.wear(kit, made.look)
		p.scale = Vector3.ONE * float(made.size)
		p.arrive(edge)
		p._hop = {"from": _outside(edge), "to": middle(edge), "tile": edge, "t": 0.0}
		p.position = p._hop.from
		if due[key][1] == 0: _greet_soon(p)
		return           # One after the other.

func _greet_soon(p: Person) -> void:
	var t := p.create_tween()
	t.tween_interval(0.9)
	t.tween_callback(func():
		_quiet = QUIET_SECONDS
		greet(p))

## A free tile on one of the two open sides of the room, or (-1, -1).
func _edge_tile() -> Vector2i:
	var list := _area.keys().filter(func(t): return (t.x == _size.x - 1 or t.y == _size.y - 1) and not anyone_on(t))
	if list.is_empty(): list = _area.keys().filter(func(t): return not anyone_on(t))
	return list.pick_random() if not list.is_empty() else Vector2i(-1, -1)

func _outside(t: Vector2i) -> Vector3:
	return middle(t) + (Vector3(0, -0.3, 1.3) if t.y == _size.y - 1 else Vector3(1.3, -0.3, 0))

func way_out(who: Person) -> Dictionary:
	var list := _area.keys().filter(func(t): return (t.x == _size.x - 1 or t.y == _size.y - 1) and usable(who, t))
	if list.is_empty(): return {"act": "leave"}
	var t: Vector2i = _some_nearby(who, list, middle)
	return {"act": "leave", "tile": t, "at": middle(t), "face": 0.0 if t.y == _size.y - 1 else PI / 2}

func see_off(who: Person) -> void:
	who._hop = {"from": who.position, "to": _outside(who.here()), "tile": who.here(), "t": 0.0, "gone": true}

func gone(who: Person) -> void:
	for key in guests.keys():
		if guests[key].who == who: guests.erase(key)
	_all.erase(who)
	who._drop_steps()
	who.queue_free()


# --- Floor ----------------------------------------------------------------------------------------

func _survey() -> void:
	_dirty = false
	_find_places()
	var blocked := {}
	for c in sim.builtin.blocked(): blocked[c] = true
	for f in sim.furniture:
		if sim.is_flat(f.type): continue
		for c in sim.footprint(f.type, f.x, f.y, f.rot):
			blocked[c] = true
	_grid.region = Rect2i(Vector2i.ZERO, _size)
	_grid.update()
	_area.clear()
	var number := 0
	for x in _size.x:
		for y in _size.y:
			var at := Vector2i(x, y)
			_grid.set_point_solid(at, blocked.has(at))
			if blocked.has(at) or _area.has(at):
				continue
			# Fill everything that can be reached from here.
			number += 1
			var open: Array[Vector2i] = [at]
			_area[at] = number
			while not open.is_empty():
				var t: Vector2i = open.pop_back()
				for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var n: Vector2i = t + d
					if n.x >= 0 and n.y >= 0 and n.x < _size.x and n.y < _size.y and not blocked.has(n) and not _area.has(n):
						_area[n] = number
						open.append(n)

func middle(t: Vector2i) -> Vector3:
	return Vector3(t.x + 0.5, 0, t.y + 0.5)

func _tile(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x), floori(at.z))

func is_open(t: Vector2i) -> bool:
	return _area.has(t)

func anyone_on(t: Vector2i, except: Person = null) -> bool:
	return everyone().any(func(p): return p != except and p.visible and p.tile == t)

## Free, can be walked to, and nobody else stands there or is on the way.
func usable(who: Person, t: Vector2i) -> bool:
	if not _area.has(t) or _area.get(who.here(), _area[t]) != _area[t]:
		return false
	return not anyone_on(t, who)

## The best free tile for someone at this point. (-1, -1) in a full room.
func nearest_free(at: Vector3, who: Person) -> Vector2i:
	var best := Vector2i(-1, -1)
	var cost := INF
	for t in _area:
		var d := middle(t).distance_squared_to(at)
		if anyone_on(t, who): d += 3.0
		if d < cost:
			cost = d
			best = t
	return best

func _any_tile(who: Person) -> Vector2i:
	var list := _area.keys().filter(func(t): return usable(who, t))
	return list.pick_random() if not list.is_empty() else nearest_free(who.position, who)

## The nearest of a few random ones, so that nobody marches across the whole hall all the time.
func _some_nearby(who: Person, list: Array, place: Callable) -> Variant:
	var best: Variant = null
	for i in 4:
		var one: Variant = list.pick_random()
		if best == null or (place.call(one) as Vector3).distance_to(who.position) < (place.call(best) as Vector3).distance_to(who.position): best = one
	return best

func _nearby_furniture(who: Person, list: Array) -> Dictionary:
	return _some_nearby(who, list, func(f): return Vector3(f.x + 0.5, 0, f.y + 0.5))

## Points from a place on tile a to a place on tile b, around furniture and the sleeping cat.
func path(a: Vector2i, b: Vector2i, from: Vector3, to: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var cat_tile: Vector2i = _tile(world._cat.position)
	var avoid: bool = _area.has(cat_tile) and world._cat.position.y < 0.2 and cat_tile != b
	if avoid: _grid.set_point_weight_scale(cat_tile, 6.0)
	var tiles: Array[Vector2i] = []
	if _area.has(a) and _area.has(b): tiles = _grid.get_id_path(a, b)
	if avoid: _grid.set_point_weight_scale(cat_tile, 1.0)
	var points: Array[Vector3] = [from]
	for i in range(1, tiles.size() - 1):
		points.append(middle(tiles[i]))
	points.append(to)
	# Straight lines wherever nothing is in the way.
	var i := 0
	while i < points.size() - 1:
		var far := points.size() - 1
		while far > i + 1 and not (_clear(points[i], points[far]) and not (avoid and _near_cat(points[i], points[far]))):
			far -= 1
		out.append(points[far])
		i = far
	return out

func _near_cat(a: Vector3, b: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(world._cat.position, a, b).distance_to(world._cat.position) < 0.42

## True when someone can walk in a straight line without touching anything.
func _clear(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.15))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for side in [Vector3(0.18, 0, 0), Vector3(-0.18, 0, 0), Vector3(0, 0, 0.18), Vector3(0, 0, -0.18)]:
			var t := _tile(p + side)
			if not _area.has(t) and t.x >= 0 and t.y >= 0 and t.x < _size.x and t.y < _size.y:
				return false
	return true

## Is the rest of a walk still open? The first and last points can lie on furniture that has seats.
func way_free(from: Vector3, points: Array[Vector3], skip_first: int, skip_last: int) -> bool:
	var at := from
	for i in points.size() - skip_last:
		if i >= skip_first and not _clear(at, points[i]):
			return false
		at = points[i]
	return true


# --- Places ---------------------------------------------------------------------------------------

## Where to stand to work on a point in the room, best at the front. {} when nobody can get near.
func spot(who: Person, point: Vector3, front := Vector2i.ZERO) -> Dictionary:
	var home := _tile(point).clamp(Vector2i.ZERO, _size - Vector2i.ONE)
	var best := {}
	var cost := INF
	for d in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
		var t: Vector2i = home + d
		if not usable(who, t):
			continue
		var c := middle(t).distance_to(who.position) * 0.1 + (0.0 if d == front or d == Vector2i.ZERO else 3.0)
		if c >= cost:
			continue
		cost = c
		var at := middle(t)
		if d == Vector2i.ZERO:      # The point is on a wall or above the floor.
			if point.x < 0.06: at = Vector3(0.36, 0, clampf(point.z, t.y + 0.25, t.y + 0.75))
			elif point.z < 0.06: at = Vector3(clampf(point.x, t.x + 0.25, t.x + 0.75), 0, 0.36)
		elif d.x == 0:
			at = Vector3(clampf(point.x, t.x + 0.24, t.x + 0.76), 0, at.z - d.y * (0.5 - CLOSE))
		else:
			at = Vector3(at.x - d.x * (0.5 - CLOSE), 0, clampf(point.z, t.y + 0.24, t.y + 0.76))
		best = {"tile": t, "at": at}
	if best.is_empty():
		for t in _area:
			var d := middle(t).distance_to(point * Vector3(1, 0, 1))
			if d < cost and usable(who, t):
				cost = d
				best = {"tile": t, "at": middle(t)}
	if best.is_empty():
		return {}
	best.point = point
	best.face = atan2(point.x - best.at.x, point.z - best.at.z)
	return best

func _front(rot: int) -> Vector2i:
	return [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)][rot % 4]

## At a piece of furniture. height is where the hands go.
func _at_furniture(who: Person, f: Dictionary, id: String, height: float) -> Dictionary:
	var s: Array = Content.furniture()[f.type].size
	var x := randf_range(-0.3, 0.3) * (float(s[0]) - 1.0)
	return _with(spot(who, world._furniture_transform(f.type, f.x, f.y, f.rot) * Vector3(x, height, float(s[1]) * 0.36), _front(f.rot)), id, f)

## At the front of a device. Heights are measured from the floor.
func plan_device(who: Person, uid: int, id: String) -> Dictionary:
	if not sim.devices.has(uid):
		return {}
	var d: Dictionary = sim.devices[uid]
	var f := sim.find_furniture(d.holder)
	var info := Models.slot_info(f.type, d.slot)
	var high: float = info.h * int(Content.hardware()[d.type].slots) * 0.5 if Models.is_rack(f.type) else 0.12
	var p := _with(spot(who, world._furniture_transform(f.type, f.x, f.y, f.rot) * (info.pos + Vector3(0, high, info.d * 0.45)), _front(f.rot)), id, f)
	if not p.is_empty(): p.seconds = 3.2 if id == "admire" else 3600.0
	return p

func _with(p: Dictionary, id: String, f := {}) -> Dictionary:
	if not p.is_empty():
		p.act = id
		if not f.is_empty(): p.merge({"of": f.uid, "mark": _mark(f)})
	return p

func _mark(f: Dictionary) -> String:
	return "%s|%.2f|%.2f" % [f.wall, f.along, f.up] if f.has("wall") else "%d|%d|%d" % [f.x, f.y, f.rot]

func still_there(p: Dictionary) -> bool:
	if p.has("own"): return sim.builtin.carried(p.own) == p.mark
	var f := sim.find_furniture(p.of)
	if f.is_empty(): f = sim.find_art(p.of)
	return not f.is_empty() and _mark(f) == p.mark


# --- Things to do ---------------------------------------------------------------------------------

## A plan for one of the ideas in person.gd, or {} when it is not possible right now.
func plan(who: Person, id: String) -> Dictionary:
	var places := _places
	match id:
		"type": return _desk(who)
		"look":
			var full := sim.furniture.filter(func(f): return f.slots.any(func(u): return u != 0) and f.type != "desk")
			if full.is_empty(): full = sim.furniture.filter(func(f): return not Content.is_decor(f.type))
			return _at_furniture(who, _nearby_furniture(who, full), id, 0.9) if not full.is_empty() else {}
		"wipe":
			if places.has("bench") and randf() < 0.4: return _with(spot(who, places.bench.pick_random(), Vector2i(0, 1)), id)
			var dusty := sim.furniture.filter(func(f): return not Content.is_decor(f.type) or DUSTY.has(f.type))
			if dusty.is_empty(): return {}
			var f := _nearby_furniture(who, dusty)
			return _at_furniture(who, f, id, DUSTY.get(f.type, 0.0) if DUSTY.has(f.type) else {"desk": 0.78, "shelf": 0.72, "fan": 0.95, "generator": 0.85, "portable_ac": 0.85}.get(f.type, randf_range(0.7, 1.0)))
		"coffee":
			if places.has("counter") and randf() < 0.7: return _with(spot(who, places.counter.pick_random(), Vector2i(1, 0)), id)
			return _wander(who, id)
		"window": return _with(spot(who, _some_nearby(who, places.window, func(p): return p), Vector2i(0, 1)), id)
		"pet": return _pet(who)
		"sit": return _seat(who)
		"sleep": return _nap(who)
		"enjoy": return uses.plan(who)
		"chat": return _company(who)
		"selfie":
			var racks := sim.furniture.filter(func(f): return Models.is_rack(f.type) and f.slots.any(func(u): return u != 0))
			if racks.is_empty(): return {}
			var p := _at_furniture(who, _nearby_furniture(who, racks), id, 0.9)
			if not p.is_empty(): p.face += PI + 0.25
			return p
		"floor", "workout":
			# These need room around them.
			var free := _area.keys().filter(func(t): return usable(who, t) and [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT].filter(func(d): return is_open(t + d)).size() >= 3)
			if free.is_empty(): return {}
			var t: Vector2i = _some_nearby(who, free, middle)
			return {"act": id, "tile": t, "at": middle(t), "face": randf_range(0.0, 1.5)}
	return _wander(who, id)

func _wander(who: Person, id: String) -> Dictionary:
	if randf() < 0.3:
		return {"act": id}
	var list := _area.keys().filter(func(t): return usable(who, t) and t != who.here())
	if list.is_empty(): return {"act": id}
	var t: Vector2i = _some_nearby(who, list, middle)
	return {"act": id, "tile": t, "at": middle(t), "face": randf_range(-0.6, 2.2)}

## The first desk has a stool and a keyboard. Later there are standing desks too.
func _desk(who: Person) -> Dictionary:
	for f in sim.furniture:
		if f.type != "desk":
			continue
		var room: Transform3D = world._furniture_transform("desk", f.x, f.y, f.rot)
		var at := room * Vector3(_desk_x(f), 0, 0.62)
		if usable(who, _tile(at)):
			return _with({"tile": _tile(at), "at": at, "face": f.rot * PI / 2 + PI, "seat": 0.5, "stool": true, "point": room * Vector3(_desk_x(f), 0.745, 0.29)}, "type", f)
		break
	for at in _places.get("console", []):
		# Behind the desk, whichever way it stands now.
		var turn: int = sim.builtin.spot("console")[2]
		var way := Vector3(0, 0, 1).rotated(Vector3.UP, turn * PI / 2)
		var t := _tile(at + way * 0.8)
		if usable(who, t):
			var stand: Vector3 = at * Vector3(1, 0, 1) + way * 0.34
			return {"act": "type", "tile": t, "at": stand, "face": PI + turn * PI / 2, "point": at, "own": "console", "mark": sim.builtin.carried("console")}
	return {}

## Where the keyboard is, in desk space: in front of the first computer, or where there is room to sit.
func _desk_x(f: Dictionary) -> float:
	var x := -0.02
	for uid in f.slots:
		if uid != 0 and sim.devices.has(uid) and Content.hardware()[sim.devices[uid].type].cores > 0:
			x = minf(Models.slot_info("desk", sim.devices[uid].slot).pos.x, -0.02)
			break
	var room: Transform3D = world._furniture_transform("desk", f.x, f.y, f.rot)
	for other in [x, 0.17, -0.3]:
		if is_open(_tile(room * Vector3(other, 0, 0.62))): return other
	return x

func _seat(who: Person) -> Dictionary:
	if randf() < 0.65:
		var soft := uses.plan(who, true)
		if not soft.is_empty(): return soft
	var seats: Array = _places.get("seats", []).duplicate()
	seats.shuffle()
	for s in seats:
		if usable(who, s[0]) and world._cat.position.distance_to(s[2] + Vector3(0, s[3], 0)) > 0.45:
			var p := {"act": "relax" if randf() < 0.4 else "sit", "tile": s[0], "at": s[2], "seat": s[3], "face": s[4], "via": s[1]}
			p.seconds = randf_range(14.0, 28.0)
			p.merge({"own": _places.own.seats, "mark": sim.builtin.carried(_places.own.seats)})
			return p
	var desk := _desk(who)
	if desk.has("stool"):
		# Turned around on the stool.
		desk.merge({"act": "sit", "face": desk.face + PI * 0.8, "seconds": randf_range(9.0, 16.0)}, true)
		return desk
	return {}

## Somebody to talk to: not working, not sitting, standing around anyway.
func _company(who: Person) -> Dictionary:
	for p in everyone():
		if p == who or not p.visible or p.walking() or p.want != "idle" or p._greet > 0.0 or p.plan.has("seat") or not p.act in ["idle", "look", "coffee", "tablet", "window", "stretch", "eat", "wipe"]: continue
		var best := {}
		var cost := INF
		for i in 8:
			var a := i * TAU / 8.0
			var at: Vector3 = p.position * Vector3(1, 0, 1) + Vector3(sin(a), 0, cos(a)) * 0.78
			if usable(who, _tile(at)) and _clear(at, at) and at.distance_to(who.position) < cost:
				cost = at.distance_to(who.position)
				best = {"act": "chat", "tile": _tile(at), "at": at, "face": a + PI, "with": p, "opens": true, "seconds": randf_range(8.0, 13.0)}
		if not best.is_empty(): return best
	return {}

## Two lines, one after the other. The other one stops what it was doing, or was just leaving.
func small_talk(a: Person, b: Person) -> void:
	if not is_instance_valid(b) or b.walking() or b.want != "idle" or b.position.distance_to(a.position) > 1.0:
		a.start({"act": "idle"})
		return
	b.start({"act": "chat", "seconds": a._left, "tile": b.tile, "at": b.position * Vector3(1, 0, 1), "face": a.plan.face + PI})
	if _quiet > 0.0 or not world.controls: return
	_quiet = QUIET_SECONDS
	var tour := a.job == "guest" or b.job == "guest"
	var talk: Array = Content.table("chatter")["tours" if tour else "talks"].pick_random()
	if tour and b.job == "guest": talk = [talk[2], talk[3]] if talk.size() > 3 else ["Mind the cables.", "Which ones? Oh. All of them."]
	said.emit(talk[0], a)
	var answer := b.create_tween()        # Ends by itself when the other one leaves the lab for good.
	answer.tween_interval(2.6)
	answer.tween_callback(func(): if b.act == "chat": said.emit(talk[1], b))

## What there is to eat. Warm days are for ice cream.
func snack(taste: float) -> String:
	if sim.season().id == "summer" and taste > 3.0: return "ice_cream"
	return ["pizza", "apple", "noodles"][int(taste) % 3]

## A camera flash.
func flash(at: Vector3) -> void:
	var l := OmniLight3D.new()
	Kit.inside_only(l)
	l.position = at
	l.light_energy = 3.5
	l.omni_range = 3.0
	add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.22)
	t.tween_callback(l.queue_free)

## The bed of this room, or {}.
func bed() -> Dictionary:
	return _places.get("bed", {})

func _nap(who: Person) -> Dictionary:
	var b := bed()
	if b.is_empty() or who != you or not usable(who, b.tile) or world._cat.position.distance_to(b.lie) < 0.42:
		return {}
	return {"act": "sleep", "tile": b.tile, "at": b.at, "seat": b.seat, "face": b.face, "via": [], "own": "bed", "mark": sim.builtin.carried("bed")}

## Draws the blanket over whoever lies in the bed. k: 0 flat, 1 all the way.
func tuck_in(k: float) -> void:
	if _duvet == null: return
	_duvet.visible = k > 0.3
	_duvet.scale = Vector3(1, clampf((k - 0.3) / 0.7, 0.05, 1.0) * (1.0 + 0.035 * sin(Time.get_ticks_msec() * 0.0017)), 1)

func _pet(who: Person) -> Dictionary:
	var cat: Node3D = world._cat
	if cat.pose == "walk" or cat.riding() or cat.position.y > 0.95 or sim.incidents.any(func(i): return i.type == "cat"):
		return {}
	var best := {}
	var cost := INF
	for i in 8:
		var a := i * TAU / 8.0
		var at: Vector3 = cat.position * Vector3(1, 0, 1) + Vector3(sin(a), 0, cos(a)) * 0.4
		var t := _tile(at)
		if usable(who, t) and _clear(at, at) and at.distance_to(who.position) < cost:
			cost = at.distance_to(who.position)
			best = {"act": "pet", "tile": t, "at": at, "face": a + PI}
	return best

## Work that the sim asks for. Repairs without a broken device lead to the breakers, the network or the desk.
func plan_work(who: Person, kind: String, ref: int) -> Dictionary:
	var place := {}
	if kind == "fix":
		var i := sim.find_incident(ref)
		var effect: String = Content.incidents()[i.type].effect if not i.is_empty() else ""
		match effect:
			"device": place = plan_device(who, int(i.target), "fix")
			"power": place = _with(spot(who, _places.power), "fix")
			"network", "slow": place = _first_device(who, ["firewall", "switch"], "fix")
			"cooling":
				for f in sim.furniture:
					if place.is_empty() and Content.furniture()[f.type].has("cooling"): place = _at_furniture(who, f, "fix", 0.6)
		if not place.is_empty():
			place.seconds = 3600.0
			return place
	place = _desk(who)
	if place.is_empty():
		var computers := sim.devices.values().filter(func(d): return Content.hardware()[d.type].cores > 0)
		if not computers.is_empty(): place = plan_device(who, computers[0].uid, "tablet")
	if place.is_empty(): place = {"act": "tablet"}
	place.seconds = 40.0
	return place

func _first_device(who: Person, types: Array, id: String) -> Dictionary:
	for d in sim.devices.values():
		if d.type in types: return plan_device(who, d.uid, id)
	return {}

func _look_for_news() -> void:
	if sim.next_uid == _last_uid:
		return
	_last_uid = sim.next_uid
	var newest: Variant = null
	for uid in sim.devices: newest = uid
	if newest != null and sim.next_uid - int(newest) <= 2 and randf() < 0.65: _news = newest

## New hardware for someone without work. Each piece is admired once.
func take_news(who: Person) -> int:
	var uid := _news
	if who.job == "guest": return 0
	if who == you or randf() < 0.05: _news = 0
	else: uid = 0
	return uid


# --- Meeting people -------------------------------------------------------------------------------

## The way someone has to face to look at the player.
func camera_side() -> float:
	return world.yaw

func cat_back() -> Vector3:
	return world._cat.global_position + Vector3(0, 0.17 if world._cat.pose == "sleep" else 0.34, 0)

func pet_cat() -> void:
	world._cat.pet()

## Who the ray hits first, or null.
func hit(ray: Array) -> Person:
	var best: Person = null
	var near := INF
	for p in everyone():
		if not p.visible:
			continue
		var high: float = p.hips.y + 0.86
		var at: Variant = AABB(p.global_position + Vector3(-0.17, 0, -0.17), Vector3(0.34, high, 0.34)).intersects_ray(ray[0], ray[1])
		if at != null and (at as Vector3).distance_to(ray[0]) < near:
			near = (at as Vector3).distance_to(ray[0])
			best = p
	return best

## A click: wave and say something.
func greet(who: Person) -> void:
	who.wave()
	said.emit(line(who), who)

## A line that nobody asked for. They stay rare.
func say(who: Person, kind: String, chance: float) -> void:
	if _quiet > 0.0 or randf() > chance or not world.controls:
		return
	var lines: Array = Content.table("chatter").get(kind, [])
	if lines.is_empty(): return
	_quiet = QUIET_SECONDS
	said.emit(lines.pick_random(), who)

## Something that fits the state of the lab.
func line(who: Person) -> String:
	var all: Dictionary = Content.table("chatter")
	var kinds := []
	var hour := fmod(sim.hours, 24.0)
	if who.job == "guest": return (all.guests[who.kind] as Array).pick_random()
	if who.want == "fix": kinds = ["fixing"]
	elif sim.lab_down(): kinds = ["dark"]
	elif who.want == "gig": kinds = ["gig"]
	elif sim.devices.is_empty(): kinds = ["empty"]
	elif not sim.incidents.is_empty(): kinds = ["trouble"]
	elif sim.throttle() < 1.0: kinds = ["hot"]
	else:
		kinds = ["fine", "fine"]
		if hour > 21.0 or hour < 6.0: kinds.append("night")
		if world.style.get("rain", false): kinds.append("rain")
		if who.act == "pet": kinds = ["cat"]
		var item := uses.model(who.plan.get("of", 0))
		if item and all.has(item.type) and not who.walking(): kinds = [item.type]
		if all.crew.has(who.job): return ((all.crew[who.job] + all.fine) as Array).pick_random() if randf() < 0.4 else (all.crew[who.job] as Array).pick_random()
	return (all[kinds.pick_random()] as Array).pick_random()


# --- Props ----------------------------------------------------------------------------------------

func _finish(s: Sculpt) -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = s.mesh()
	mi.material_override = _mat
	n.add_child(mi)
	return n

## Things for the right hand. The origin is the palm, y is up and z points forward.
func tool(id: String) -> Node3D:
	var s := Sculpt.new()
	var steel := Color("#b9c2cc", 0.45)
	match id:
		"wrench":
			s.limb(Vector3(0, 0.03, 0), Vector3(0, -0.075, 0), 0.0125, 0.0125, kit.color("accent"))
			s.limb(Vector3(0, -0.07, 0), Vector3(0, -0.13, 0), 0.0085, 0.0085, steel)
			for side in [-1, 1]:
				s.limb(Vector3(side * 0.012, -0.135, 0), Vector3(side * 0.017, -0.162, 0), 0.0085, 0.0075, steel)
		"cloth":
			s.ball(Vector3(0, -0.005, 0.035), Vector3(0.058, 0.05, 0.016), kit.color("yellow"), Vector3(0.1, 0, 0.3), 2.8)
			s.ball(Vector3(0.02, -0.04, 0.03), Vector3(0.035, 0.035, 0.013), kit.color("yellow").darkened(0.1), Vector3(0, 0, 0.7), 2.6)
		"mug":
			var tone := kit.color("accent")
			s.lathe([Vector2(0.0, -0.032), Vector2(0.03, -0.032), Vector2(0.036, -0.02), Vector2(0.037, 0.03), Vector2(0.036, 0.04), Vector2(0.03, 0.038), Vector2(0.029, 0.024), Vector2(0.0, 0.024)], tone, Transform3D(Basis(), Vector3(0.02, 0.004, 0.04)))
			s.ball(Vector3(0.02, 0.026, 0.04), Vector3(0.029, 0.004, 0.029), Color("#5b3a28"))
			s.wire([Vector3(-0.014, 0.024, 0.04), Vector3(-0.034, 0.018, 0.04), Vector3(-0.036, -0.004, 0.04), Vector3(-0.015, -0.014, 0.04)], 0.0065, tone)
		"tablet":
			s.box(Vector3(0.09, 0.0, 0.015), Vector3(0.21, 0.15, 0.012), kit.color("dark"), Vector3.ZERO, 0.006)
			s.box(Vector3(0.09, 0.0, 0.0075), Vector3(0.18, 0.12, 0.002), kit.color("led_busy").lerp(Color.WHITE, 0.25), Vector3.ZERO, 0.0)
		"torch":
			s.limb(Vector3(0, 0, -0.04), Vector3(0, 0, 0.05), 0.015, 0.015, kit.color("yellow"))
			s.limb(Vector3(0, 0, 0.055), Vector3(0, 0, 0.075), 0.017, 0.026, kit.color("dark"))
		"phone":
			s.box(Vector3(0.0, 0.03, 0.012), Vector3(0.05, 0.1, 0.012), kit.color("dark"), Vector3.ZERO, 0.005)
			s.box(Vector3(0.0, 0.03, 0.019), Vector3(0.042, 0.086, 0.002), kit.color("led_busy").lerp(Color.WHITE, 0.3), Vector3.ZERO, 0.0)
			s.ball(Vector3(0.013, 0.065, 0.004), Vector3(0.006, 0.006, 0.003), Color("#1d1d22"))
		"laptop":
			# On the lap: the right hand rests on its corner.
			s.box(Vector3(0.08, -0.025, 0.03), Vector3(0.27, 0.014, 0.18), kit.color("metal"), Vector3.ZERO, 0.005)
			s.box(Vector3(0.08, -0.0165, 0.045), Vector3(0.22, 0.003, 0.09), kit.color("dark"), Vector3.ZERO, 0.0)
			s.box(Vector3(0.08, 0.065, 0.143), Vector3(0.27, 0.175, 0.011), kit.color("metal"), Vector3(0.24, 0, 0), 0.005)
			s.box(Vector3(0.08, 0.066, 0.1365), Vector3(0.245, 0.15, 0.002), kit.color("screen_ink").lerp(kit.color("screen_bg"), 0.55), Vector3(0.24, 0, 0), 0.0)
		"broom":
			var stick := kit.color("wood")
			s.limb(Vector3(0, 0.3, 0.02), Vector3(0, -0.45, 0.02), 0.0115, 0.0115, stick)
			s.box(Vector3(0, -0.46, 0.02), Vector3(0.17, 0.035, 0.04), kit.color("accent"), Vector3.ZERO, 0.01)
			for i in 7: s.limb(Vector3(-0.069 + i * 0.023, -0.47, 0.02), Vector3(-0.081 + i * 0.027, -0.55, 0.02), 0.013, 0.015, kit.color("yellow").darkened(0.04 * (i % 2)))
		"pizza":
			var tip := Vector3(0.02, 0.012, 0.115)
			for i in 5:
				var t := i / 4.0
				s.box(Vector3(0.02, 0.012, lerpf(0.035, 0.108, t)), Vector3(lerpf(0.085, 0.012, t), 0.009, 0.022), Color("#f0c050"), Vector3.ZERO, 0.002)
			s.limb(Vector3(-0.025, 0.014, 0.022), Vector3(0.065, 0.014, 0.022), 0.0115, 0.0115, Color("#c98a45"))
			for p in [Vector3(0.0, 0.018, 0.045), Vector3(0.036, 0.018, 0.052), Vector3(0.017, 0.018, 0.074)]: s.ball(p, Vector3(0.011, 0.003, 0.011), Color("#c4442f"))
			s.ball(tip, Vector3(0.006, 0.005, 0.006), Color("#f0c050"))
		"apple":
			s.ball(Vector3(0.015, 0.02, 0.05), Vector3(0.036, 0.034, 0.036), Color("#d0463c", 0.7))
			s.limb(Vector3(0.015, 0.05, 0.05), Vector3(0.02, 0.07, 0.05), 0.004, 0.0035, Color("#6b4a32"))
			s.ball(Vector3(0.03, 0.062, 0.05), Vector3(0.016, 0.004, 0.009), Color("#6a9a56"), Vector3(0, 0, 0.4))
		"noodles":
			s.lathe([Vector2(0.0, -0.035), Vector2(0.026, -0.035), Vector2(0.038, 0.03), Vector2(0.036, 0.034), Vector2(0.0, 0.028)], kit.color("accent"), Transform3D(Basis(), Vector3(0.015, 0.0, 0.045)))
			s.lathe([Vector2(0.0305, -0.012), Vector2(0.0345, 0.01), Vector2(0.0335, 0.012)], kit.color("paper"), Transform3D(Basis(), Vector3(0.015, 0.0, 0.045)))
			for i in 5: s.ball(Vector3(0.015 + 0.016 * sin(i * 2.2), 0.034, 0.045 + 0.016 * cos(i * 2.2)), Vector3(0.013, 0.007, 0.013), Color("#f2d58c"))
			for i in 2: s.limb(Vector3(0.022 + i * 0.008, 0.03, 0.05), Vector3(0.055 + i * 0.01, 0.1, 0.06), 0.003, 0.0035, Color("#b5794a"))
		"ice_cream":
			s.lathe([Vector2(0.0, -0.05), Vector2(0.008, -0.045), Vector2(0.03, 0.03), Vector2(0.027, 0.034), Vector2(0.0, 0.03)], Color("#dba35c"), Transform3D(Basis(), Vector3(0.012, 0.0, 0.04)))
			s.ball(Vector3(0.012, 0.045, 0.04), Vector3(0.034, 0.03, 0.034), Color("#f6b6bd"))
			s.ball(Vector3(0.014, 0.083, 0.04), Vector3(0.027, 0.025, 0.027), Color("#fbf0dc"))
			s.ball(Vector3(0.016, 0.111, 0.04), Vector3(0.009, 0.009, 0.009), Color("#c4304a", 0.4))
		_: uses.tool(id, s, kit)
	var n := _finish(s)
	if id == "torch":
		kit.quad(n, Vector2(0.036, 0.036), Vector3(0, 0, 0.103), kit.led("fairy", 0))
		var beam := SpotLight3D.new()
		Kit.inside_only(beam)
		beam.position = Vector3(0, 0, 0.09)
		beam.rotation = Vector3(0.12, PI, 0)
		beam.light_color = kit.color("fairy")
		beam.light_energy = 4.0
		beam.spot_range = 4.5
		beam.spot_angle = 30.0
		n.add_child(beam)
	return n

## Steps to reach the top of a rack. The top is at the origin, the way up is behind it.
func steps(high: float) -> Node3D:
	var s := Sculpt.new()
	var wood := kit.color("wood")
	var side_color := kit.color("yellow")
	var count := roundi(high / 0.2)
	for i in count:
		var y := (i + 1) * 0.2
		var z := -(count - 1 - i) * 0.15
		s.box(Vector3(0, y - 0.0125, z), Vector3(0.36, 0.025, 0.21 if i == count - 1 else 0.15), wood, Vector3.ZERO, 0.008)
	for x in [-0.19, 0.19]:
		s.limb(Vector3(x, high - 0.02, 0.07), Vector3(x, 0.015, 0.1), 0.014, 0.014, side_color)
		s.limb(Vector3(x, high - 0.02, -0.06), Vector3(x, 0.015, -(count - 1) * 0.15 - 0.1), 0.014, 0.014, side_color)
	var n := _finish(s)
	add_child(n)
	return n

## A stool under the first desk, and a keyboard on it.
func _furnish() -> void:
	for n in [_stool, _keys, _duvet]:
		if n: n.queue_free()
	_duvet = null
	var s := Sculpt.new()
	s.lathe([Vector2(0.0, 0.445), Vector2(0.12, 0.446), Vector2(0.15, 0.462), Vector2(0.15, 0.488), Vector2(0.12, 0.502), Vector2(0.0, 0.5)], kit.color("accent"))
	for i in 4:
		var d := Vector3(cos(i * PI / 2 + PI / 4), 0, sin(i * PI / 2 + PI / 4))
		s.limb(d * 0.085 + Vector3(0, 0.45, 0), d * 0.145 + Vector3(0, 0.012, 0), 0.0155, 0.013, kit.color("wood2"))
	s.wire(range(20).map(func(i): return Vector3(cos(i * TAU / 20) * 0.116, 0.2, sin(i * TAU / 20) * 0.116)), 0.009, kit.color("wood2"), true)
	_stool = _finish(s)
	add_child(_stool)
	s = Sculpt.new()
	var pale := kit.color("plastic")
	s.box(Vector3(0, 0.008, 0), Vector3(0.29, 0.016, 0.1), pale, Vector3.ZERO, 0.006)
	for r in 3:
		s.box(Vector3(0, 0.0165, -0.028 + r * 0.028), Vector3(0.26, 0.006, 0.02), pale.darkened(0.16), Vector3.ZERO, 0.0)
	s.ball(Vector3(-0.19, 0.01, 0.005), Vector3(0.022, 0.014, 0.032), pale)
	_keys = _finish(s)
	add_child(_keys)
	_place_stool()
	if not bed().is_empty():
		s = Sculpt.new()
		s.ball(Vector3.ZERO, Vector3(0.36, 0.27, 0.58), kit.color("fabric"))
		s.ball(Vector3(0, 0.0, -0.44), Vector3(0.31, 0.235, 0.17), kit.color("fabric2"))
		_duvet = _finish(s)
		_duvet.transform = _by_bed(Vector3(0, -0.1, -0.1))
		_duvet.visible = false
		add_child(_duvet)

## Everything from PLACES, moved along with the furniture it belongs to.
func _find_places() -> void:
	_places = PLACES[_room].duplicate(true)
	var own: Dictionary = _places.own
	for key in own:
		var by: Variant = sim.builtin.carried(own[key])
		if by == null:
			_places.erase(key)
			continue
		var turn: float = sim.builtin.spot(own[key])[2] * PI / 2
		match key:
			"bed":
				_places.bed.merge({"tile": _tile(by * middle(_places.bed.tile)), "at": by * _places.bed.at, "lie": by * _places.bed.lie, "face": _places.bed.face + turn, "turn": turn}, true)
			"seats":
				_places.seats = _places.seats.map(func(s): return [_tile(by * middle(s[0])), s[1].map(func(p): return by * p), by * s[2], s[3], s[4] + turn])
			_: _places[key] = _places[key].map(func(p): return by * p)
	if _duvet and _places.has("bed"): _duvet.transform = _by_bed(Vector3(0, -0.1, -0.1))

func _by_bed(off: Vector3) -> Transform3D:
	var b := bed()
	return Transform3D(Basis(Vector3.UP, b.turn), b.lie) * Transform3D(Basis(), off)

func _place_stool() -> void:
	_stool.visible = false
	_keys.visible = false
	for f in sim.furniture:
		if f.type == "desk":
			var room: Transform3D = world._furniture_transform("desk", f.x, f.y, f.rot)
			_stool.visible = true
			_keys.visible = true
			_stool.transform = room * Transform3D(Basis(), Vector3(_desk_x(f), 0, lerpf(0.05, 0.62, smoothstep(0.0, 1.0, _stool_at))))
			_keys.transform = room * Transform3D(Basis(), Vector3(_desk_x(f), 0.742, 0.29))
			return

## Pulled out while somebody sits on it or is about to.
func _slide_stool(delta: float) -> void:
	var out := false
	for p in everyone():
		if p.plan.has("stool") and p.visible and p.position.distance_to(p.plan.at) < 0.9: out = true
		elif not p._exit.is_empty() and p.position.distance_to(_stool.position) < 0.3: out = true
	var to := move_toward(_stool_at, 1.0 if out else 0.0, delta * 2.6)
	if to != _stool_at:
		_stool_at = to
		_place_stool()

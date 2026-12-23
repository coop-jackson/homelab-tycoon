extends RefCounted
## What people, the cat and their guests do with the decor. people.gd and cat.gd ask here for ideas.
## All places are measured in the space of the item, whose front faces +z.

const Content := preload("res://src/core/content.gd")
const Decor := preload("res://src/world/decor.gd")
const Shapes := preload("res://src/world/decor_models.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const Makers := preload("res://src/core/makers.gd")

## Ways to use each item. seat: where someone sits (y is the height), from: the floor in front of it, face: which way.
## at: where someone stands, look: the point to work on. A look without a place works from any side.
const USES := {
	"beanbag": [{"seat": Vector3(0, 0.19, 0.06), "from": Vector3(0, 0, 1)}],
	"sofa": [{"seat": Vector3(-0.37, 0.33, 0.12), "from": Vector3(-0.5, 0, 1)}, {"seat": Vector3(0.37, 0.33, 0.12), "from": Vector3(0.5, 0, 1)}],
	"lounge": [{"seat": Vector3(-0.49, 0.3, -0.2), "from": Vector3(-0.5, 0, 1.5), "face": 0.42}, {"seat": Vector3(0.49, 0.3, -0.2), "from": Vector3(0.5, 0, 1.5), "face": -0.42}],
	"indoor_tree": [{"seat": Vector3(0.5, 0.29, 0.56), "from": Vector3(0.5, 0, 1.5), "face": 0.4}, {"seat": Vector3(-0.5, 0.29, 0.56), "from": Vector3(-0.5, 0, 1.5), "face": -0.4},
		{"seat": Vector3(0.74, 0.29, 0.1), "from": Vector3(1.5, 0, 0.5), "face": 1.45}, {"act": "water", "look": Vector3(0.3, 0.55, 0.7), "seconds": [5, 8]}],
	"arcade": [{"act": "play", "at": Vector3(0, 0, 0.63), "look": Vector3(0, 0.76, 0.31), "seconds": [14, 26]}],
	"telescope": [{"act": "stargaze", "at": Vector3(0.0, 0, 0.68), "look": Vector3(0, 0.87, 0.32), "seconds": [9, 16]}],
	"big_plant": [{"act": "water", "look": Vector3(0, 0.6, 0.3), "seconds": [4, 7]}],
	"mini_fridge": [{"act": "drink", "at": Vector3(0.06, 0, 0.66), "look": Vector3(0, 0.75, 0.2), "seconds": [9, 14]}],
	"vending": [{"act": "drink", "at": Vector3(0.1, 0, 0.7), "look": Vector3(0.3, 0.98, 0.36), "seconds": [9, 14]}],
	"coffee_corner": [{"act": "coffee", "at": Vector3(-0.05, 0, 0.66), "look": Vector3(-0.1, 0.9, 0.0), "seconds": [9, 15]}],
	"fish_tank": [{"act": "feed", "at": Vector3(-0.25, 0, 0.66), "look": Vector3(-0.08, 0.95, 0.12), "seconds": [7, 11]}, {"act": "look", "at": Vector3(0.4, 0, 0.72), "look": Vector3(0.3, 0.66, 0.1), "seconds": [6, 10]}],
	"record_player": [{"act": "groove", "at": Vector3(-0.1, 0, 0.8), "look": Vector3(-0.1, 0.7, 0), "seconds": [7, 12]}],
	"bookshelf": [{"act": "read", "at": Vector3(0.05, 0, 0.7), "look": Vector3(0, 0.95, 0.0), "seconds": [10, 18]}],
	"whiteboard": [{"act": "draw", "at": Vector3(0.02, 0, 0.6), "look": Vector3(0.05, 0.93, 0.22), "seconds": [8, 14]}],
	"neon_sign": [{"act": "look", "at": Vector3(0, 0, 0.95), "look": Vector3(0, 1.1, 0), "seconds": [4, 7]}],
	"rubber_duck": [{"act": "explain", "at": Vector3(0, 0, 0.85), "look": Vector3(0, 0.7, 0.3), "seconds": [9, 15]}],
	"fountain": [{"act": "toss", "look": Vector3(0, 0.3, 0.9), "seconds": [4, 6]}],
	"statue": [{"act": "look", "look": Vector3(0, 0.9, 0.4), "seconds": [5, 8]}],
	"ping_pong": [{"act": "rally", "at": Vector3(-1.2, 0, 0.1), "look": Vector3(0, 0.7, 0), "seconds": [18, 30]}],
	"egg_chair": [{"seat": Vector3(0, 0.35, 0.16), "from": Vector3(0, 0, 1)}],
	"keycap_stool": [{"seat": Vector3(0, 0.43, 0.19), "from": Vector3(0, 0, 1)}],
	"cloud_sofa": [{"seat": Vector3(-0.38, 0.35, 0.18), "from": Vector3(-0.5, 0, 1)}, {"seat": Vector3(0.38, 0.35, 0.18), "from": Vector3(0.5, 0, 1)}],
	"piano": [{"act": "play", "at": Vector3(0, 0, 0.55), "look": Vector3(0, 0.74, 0.09), "seconds": [12, 22]}],
	"marble_cat": [{"act": "look", "look": Vector3(0, 0.8, 0.3), "seconds": [5, 8]}],
	"golden_server": [{"act": "look", "look": Vector3(0, 0.7, 0.3), "seconds": [6, 10]}],
	"big_globe": [{"act": "look", "look": Vector3(0, 0.62, 0.3), "seconds": [6, 10]}],
	"tall_clock": [{"act": "look", "at": Vector3(0, 0, 0.95), "look": Vector3(0, 1.36, 0.16), "seconds": [3, 6]}],
	"bonsai": [{"act": "water", "look": Vector3(0, 0.6, 0.3), "seconds": [4, 7]}],
	"cactus": [{"act": "water", "look": Vector3(0, 0.5, 0.25), "seconds": [2, 4]}],
}
## The same for pieces from the gallery, by what kind of thing they are.
const KINDS := {
	"chair": [{"seat": Vector3(0, 0.33, 0.15), "from": Vector3(0, 0, 1)}],
	"stool": [{"seat": Vector3(0, 0.41, 0.18), "from": Vector3(0, 0, 1)}],
	"sculpture": [{"act": "look", "look": Vector3(0, 0.75, 0.3), "seconds": [5, 9]}],
	"vase": [{"act": "look", "look": Vector3(0, 0.5, 0.3), "seconds": [3, 6]}],
	"planter": [{"act": "water", "look": Vector3(0, 0.45, 0.3), "seconds": [4, 7]}],
}
## Where the cat likes to be. spot: the place, from: the floor it jumps from, or -1 for any side. sit: awake and looking somewhere.
const CAT := {
	"cat_tree": [{"spot": Shapes.PERCH + Vector3(0, 0.02, 0)}, {"spot": Shapes.PERCH + Vector3(0, 0.02, 0)}, {"spot": Shapes.DECK, "sit": true}],
	"beanbag": [{"spot": Vector3(0, 0.27, 0.08)}],
	"sofa": [{"spot": Vector3(0.37, 0.35, 0.1)}, {"spot": Vector3(-0.37, 0.35, 0.1)}],
	"lounge": [{"spot": Vector3(-0.49, 0.33, -0.2)}, {"spot": Vector3(0.49, 0.33, -0.2)}],
	"indoor_tree": [{"spot": Vector3(-0.68, 0.3, 0.24)}],
	"record_player": [{"spot": Vector3(-0.47, 0.61, 0.14)}],
	"fish_tank": [{"spot": Vector3(0.1, 0, 0.78), "sit": true, "look": Vector3(0.1, 0, 0)}, {"spot": Vector3(-0.35, 0, 0.8), "sit": true, "look": Vector3(-0.2, 0, 0)}],
	"cloud_sofa": [{"spot": Vector3(0.36, 0.36, 0.1)}],
	"egg_chair": [{"spot": Vector3(0, 0.37, 0.12)}],
}

var people: Node                  ## people.gd

func _init(p_people: Node) -> void:
	people = p_people

func _place(f: Dictionary) -> Transform3D:
	return people.world._furniture_transform(f.type, f.x, f.y, f.rot)

## The model of a piece of decor, or null when it is gone.
func model(uid: int) -> Decor:
	var entry: Dictionary = people.world._nodes.get(uid, {})
	return entry.node if not entry.is_empty() and entry.node is Decor else null

func all_decor() -> Array:
	return people.sim.furniture.filter(func(f): return Content.is_decor(f.type))

## What can be done with a kind of furniture.
static func ways(type: String) -> Array:
	return KINDS.get(Content.item(type).kind, []) if Makers.is_piece(type) else USES.get(type, [])

static func cat_ways(type: String) -> Array:
	if CAT.has(type): return CAT[type]
	if Content.item(type).get("flat", false): return [{"spot": Vector3(0, 0.024, 0)}]        # A rug is a very large bed.
	return [{"spot": Vector3(0, 0.36, 0.08)}] if Makers.is_piece(type) and Content.item(type).kind == "chair" else []

## How much there is to enjoy, as the weight of the idea in person.gd.
func appeal() -> float:
	var kinds := {}
	for f in people.sim.furniture:
		if not ways(f.type).is_empty(): kinds[f.type] = true
	if not people.sim.art.is_empty(): kinds.art = true
	return 0.0 if kinds.is_empty() else minf(3.0 + kinds.size(), 9.0)


# --- People ---------------------------------------------------------------------------------------

## Something to do with one of the items, or {} when nothing is within reach. seats: only places to sit.
func plan(who: Node, seats := false) -> Dictionary:
	var found := []
	for f in people.sim.furniture:
		for use in ways(f.type):
			if not seats or use.has("seat"): found.append([f, use, _place(f).origin.distance_to(who.position) + randf() * 7.0 + (6.0 if who.last_fun == f.uid else 0.0)])
	if not seats:
		for a in people.sim.art: found.append([a, {}, (people.world._wall(a.wall).node.transform * Vector3(a.along, 0, 1)).distance_to(who.position) + randf() * 7.0 + (6.0 if who.last_fun == a.uid else 0.0)])
	found.sort_custom(func(a, b): return a[2] < b[2])
	for w in found:
		var p := use_plan(who, w[0], w[1]) if not w[1].is_empty() else picture_plan(who, w[0])
		if not p.is_empty():
			who.last_fun = w[0].uid
			return p
	return {}

## Standing in front of a picture for a while.
func picture_plan(who: Node, a: Dictionary) -> Dictionary:
	var wall: Transform3D = people.world._wall(a.wall).node.transform
	for step in [1.15, 0.7, 1.7]:
		var at: Vector3 = wall * Vector3(a.along, 0, step)
		if not people.usable(who, people._tile(at)): continue
		var look: Vector3 = wall * Vector3(a.along, a.up, 0)
		return people._with({"tile": people._tile(at), "at": at, "face": atan2(look.x - at.x, look.z - at.z), "via": [], "point": look, "seconds": randf_range(5.0, 9.0)}, "look", a)
	return {}

func use_plan(who: Node, f: Dictionary, use: Dictionary) -> Dictionary:
	if people.sim.lab_down() and use.get("act", "") in ["play", "groove", "coffee"]: return {}
	var room := _place(f)
	var p := {}
	if use.has("seat"):
		var seat: Vector3 = room * use.seat
		p = {"act": "relax" if randf() < 0.45 else "sit", "tile": people._tile(room * use.from), "at": seat * Vector3(1, 0, 1), "seat": use.seat.y, "face": f.rot * PI / 2 + use.get("face", 0.0), "via": []}
		# With no way in from the front, a seat can be reached from its sides.
		for turn in [PI / 2, -PI / 2]:
			if not people.usable(who, p.tile): p.tile = people._tile(room * (Basis(Vector3.UP, turn) * use.from))
		if people.world._cat.position.distance_to(seat) < 0.45: return {}
		p.seconds = randf_range(14.0, 30.0)
	else:
		var look: Vector3 = room * use.look
		if use.has("at"):
			var at: Vector3 = room * use.at
			# via: the last step may come close to the item.
			p = {"tile": people._tile(at), "at": at, "face": atan2(look.x - at.x, look.z - at.z), "via": []}
		else:
			p = people.spot(who, look, people._front(f.rot))
			if p.is_empty() or (p.at as Vector3).distance_to(look * Vector3(1, 0, 1)) > 1.0: return {}
		p.merge({"act": use.act, "point": look, "seconds": randf_range(use.seconds[0], use.seconds[1])}, true)
	if not people.usable(who, p.tile): return {}
	people._with(p, p.act, f)
	if p.act == "rally": return _match(who, f, room, p)
	return p

## Ping-pong with whoever has nothing better to do. Alone, someone just keeps the ball up.
func _match(who: Node, f: Dictionary, room: Transform3D, p: Dictionary) -> Dictionary:
	var ends := []
	for side in [-1.0, 1.0]:
		var at: Vector3 = room * Vector3(side * 1.2, 0, 0.1 * -side)
		var end := p.duplicate()
		end.merge({"side": side, "at": at, "tile": people._tile(at), "face": f.rot * PI / 2 - side * PI / 2, "with": who}, true)
		ends.append(end)
	ends.sort_custom(func(a, b): return (a.at as Vector3).distance_to(who.position) < (b.at as Vector3).distance_to(who.position))
	for other in people.everyone():
		if other == who or not other.visible or other.want != "idle" or other._greet > 0.0 or other.plan.get("act", "") == "rally": continue
		if people.usable(who, ends[0].tile) and people.usable(other, ends[1].tile):
			ends[0].with = other
			ends[0].seconds = 60.0
			ends[1].seconds = 60.0
			ends[1].until = p.seconds
			ends[0].until = p.seconds
			other.start(ends[1])
			return ends[0]
	for end in ends:
		if people.usable(who, end.tile):
			end.act = "juggle"
			return end
	return {}

## Keeps matches going, and ends them when one side leaves. Called every frame.
func step(delta: float) -> void:
	var playing := {}
	for p in people.everyone():
		if p.plan.get("act", "") != "rally" or not p.plan.has("with"): continue
		var other: Node = p.plan.with if is_instance_valid(p.plan.with) else null
		if other == null or other.plan.get("act", "") != "rally" or other.plan.get("of", 0) != p.plan.of:
			if p.act == "rally" and not p.walking(): p._left = minf(p._left, 0.4)
			else:
				p.plan.act = "juggle"
				p._left = minf(p._left, 9.0)
			continue
		if p.act == "rally" and other.act == "rally" and not p.walking() and not other.walking() and p._greet <= 0.0 and other._greet <= 0.0:
			playing[p.plan.of] = true
			p.plan.until -= delta
			if p.plan.until <= 0.0: p._left = 0.0
	for f in people.sim.furniture:
		if f.type == "ping_pong":
			var table := model(f.uid)
			if table == null: continue
			table.rally = playing.has(f.uid)
			if not people.everyone().any(func(p): return p.act == "juggle" and not p.walking() and p.plan.get("of", 0) == f.uid): table.juggle = Vector3.INF

## Someone has arrived and begins. Doors open, ducks squeak.
func began(who: Node) -> void:
	if not who.plan.has("of"): return
	if not people.sim.find_art(who.plan.of).is_empty(): people.say(who, "art", 0.4)
	var item := model(who.plan.of)
	if item == null: return
	match who.act:
		"drink": item.touch(1.7)
		"feed": item.touch(who._left)
	people.say(who, item.type, 0.4)


# --- The cat --------------------------------------------------------------------------------------

## Places for the cat: [where, floor tile to come from, pose, direction or null, furniture].
func cat_spots() -> Array:
	var out := []
	for f in people.sim.furniture:
		for c in cat_ways(f.type):
			var room := _place(f)
			var at: Vector3 = room * c.spot
			var tile: Vector2i = people._tile(at)
			var on_floor: bool = c.spot.y < 0.05
			if on_floor and not people.is_open(tile): continue
			if not on_floor:
				var best := 9.0
				var home: Vector2i = tile
				for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
					for far in [1, 2]:
						var t: Vector2i = home + d * far
						var way: float = people.middle(t).distance_to(at)
						if people.is_open(t) and way < best:
							best = way
							tile = t
				if best > 2.2: continue
			var face: Variant = null
			if c.has("look"):
				var to: Vector3 = room * c.look - at
				face = atan2(to.x, to.z)
			elif c.has("sit"): face = f.rot * PI / 2 + 0.4
			out.append([at, tile, "sit" if c.has("sit") else "sleep", face, f])
	return out

## The robots that are out on the floor.
func robots() -> Array:
	var out := []
	for f in people.sim.furniture:
		if f.type == "robot_vacuum":
			var item := model(f.uid)
			if item and item.robot.out: out.append(item.robot)
	return out


# --- Things to hold -------------------------------------------------------------------------------

## Adds a tool to a shape. The origin is the palm, y is up and z points forward. Returns false for unknown ones.
func tool(id: String, s: Sculpt, kit: RefCounted) -> bool:
	match id:
		"soda":
			s.lathe([Vector2(0, -0.045), Vector2(0.024, -0.044), Vector2(0.029, -0.034), Vector2(0.029, 0.034), Vector2(0.023, 0.046), Vector2(0, 0.046)], kit.color("accent"), Transform3D(Basis(), Vector3(0.016, 0.0, 0.038)))
			s.lathe([Vector2(0.0285, -0.012), Vector2(0.0302, -0.01), Vector2(0.0302, 0.014), Vector2(0.0285, 0.016)], kit.color("paper"), Transform3D(Basis(), Vector3(0.016, 0.0, 0.038)))
		"can":
			var tone: Color = kit.color("accent2")
			s.lathe([Vector2(0, -0.07), Vector2(0.05, -0.07), Vector2(0.056, -0.05), Vector2(0.05, 0.03), Vector2(0.044, 0.034), Vector2(0, 0.02)], tone, Transform3D(Basis(), Vector3(0.0, -0.05, 0.07)))
			s.limb(Vector3(0, -0.09, 0.115), Vector3(0, 0.005, 0.215), 0.013, 0.01, tone)
			s.ball(Vector3(0, 0.012, 0.222), Vector3(0.024, 0.024, 0.012), tone.darkened(0.15), Vector3(-0.8, 0, 0))
			s.wire([Vector3(0, -0.018, 0.105), Vector3(0, 0.024, 0.07), Vector3(0, 0.012, 0.012), Vector3(0, -0.05, 0.008), Vector3(0, -0.09, 0.022)], 0.0095, tone.darkened(0.15))
		"food":
			s.lathe([Vector2(0, -0.04), Vector2(0.025, -0.04), Vector2(0.026, 0.02), Vector2(0.028, 0.022), Vector2(0.028, 0.042), Vector2(0, 0.044)], kit.color("accent"), Transform3D(Basis(), Vector3(0.012, 0, 0.034)))
			s.ball(Vector3(0.012, -0.008, 0.061), Vector3(0.014, 0.011, 0.004), kit.color("yellow"))
		"book":
			for side in [-1.0, 1.0]:
				s.box(Vector3(0.09 + side * 0.058, 0.002, 0.018), Vector3(0.118, 0.165, 0.01), kit.color("accent2"), Vector3(0, side * -0.16, 0), 0.004)
				s.box(Vector3(0.09 + side * 0.055, 0.002, 0.008), Vector3(0.108, 0.15, 0.012), kit.color("paper"), Vector3(0, side * -0.16, 0), 0.004)
				for i in 4: s.box(Vector3(0.09 + side * 0.055, 0.045 - i * 0.026, 0.0008 + 0.002), Vector3(0.076, 0.006, 0.001), kit.color("metal"), Vector3(0, side * -0.16, 0), 0.0)
		"marker":
			s.limb(Vector3(0, -0.01, -0.03), Vector3(0, 0.012, 0.06), 0.011, 0.011, kit.color("plastic"))
			s.limb(Vector3(0, 0.012, 0.06), Vector3(0, 0.019, 0.086), 0.009, 0.004, kit.color("accent"))
		"paddle": Shapes.paddle(kit, s, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 0.0, 0.02)), "accent")
		_: return false
	return true

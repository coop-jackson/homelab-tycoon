extends RefCounted
## The color of a rack or a desk, and the strip of light on it. Paid for each piece. It is only there because it looks good.

const Content := preload("res://src/core/content.gd")
const PARTS := ["paint", "strip"]
const LIT := ["desk", "shelf", "mini_rack", "open_rack", "full_rack"]      ## what can carry a strip of light
const PLAIN := ["quantum"]                                                 ## what nobody dares to paint

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

## Everything there is for "paint" or "strip": id -> its entry in data/colors.json.
static func all(part: String) -> Dictionary:
	return Content.table("colors")[part]

static func fits(type: String, part: String) -> bool:
	if part == "strip": return LIT.has(type)
	return Content.furniture().has(type) and not Content.is_decor(type) and not PLAIN.has(type) and not Content.item(type).has("becomes")

func unlocked(part: String, id: String) -> bool:
	return id == "" or all(part)[id].tier <= sim.room_data().tier

## "" is how it came out of the box, and that is free.
static func price(type: String, part: String, id: String) -> float:
	if id == "": return 0.0
	var p: float = Content.item(type).price * all(part)[id].factor
	return maxf(5.0, snappedf(p, 5.0 if p < 1000.0 else 50.0))

func put(uid: int, part: String, id: String) -> bool:
	var f: Dictionary = sim.find_furniture(uid)
	if f.is_empty() or not fits(f.type, part) or not (id == "" or all(part).has(id)) or not unlocked(part, id): return false
	if f.get(part, "") == id or not sim._spend(price(f.type, part, id)): return false
	_wear(f, part, id)
	_done()
	return true

## Things of the same kind that look different.
func others(f: Dictionary) -> Array:
	return sim.furniture.filter(func(o): return o.type == f.type and PARTS.any(func(part): return o.get(part, "") != f.get(part, "")))

func price_for_others(f: Dictionary) -> float:
	var sum := 0.0
	for o in others(f):
		for part in PARTS:
			if o.get(part, "") != f.get(part, ""): sum += price(f.type, part, f.get(part, ""))
	return sum

func match_others(uid: int) -> bool:
	var f: Dictionary = sim.find_furniture(uid)
	if f.is_empty() or others(f).is_empty() or not sim._spend(price_for_others(f)): return false
	for o in others(f):
		for part in PARTS: _wear(o, part, f.get(part, ""))
	_done()
	return true

func _wear(f: Dictionary, part: String, id: String) -> void:
	if id == "": f.erase(part)
	else: f[part] = id

func _done() -> void:
	sim.stats.colored = maxi(int(sim.stats.get("colored", 0)), sim.furniture.filter(func(f): return PARTS.any(func(part): return f.has(part))).size())
	sim.layout_changed.emit()
	sim.economy_changed.emit()

## In a box a thing keeps its look, and it still has it when it comes out again.
func pack(f: Dictionary) -> void:
	if f.has("paint") or f.has("strip"): sim.packed_looks.get_or_add(f.type, []).append([f.get("paint", ""), f.get("strip", "")])

func unpack(f: Dictionary) -> void:
	var waiting: Array = sim.packed_looks.get(f.type, [])
	if waiting.is_empty(): return
	var look: Array = waiting.pop_back()
	for i in 2: _wear(f, PARTS[i], look[i])
	if waiting.is_empty(): sim.packed_looks.erase(f.type)

## For saves: what this version does not know is left out.
func clean() -> void:
	for f in sim.furniture:
		for part in PARTS:
			if f.has(part) and (not fits(f.type, part) or not all(part).has(str(f[part]))): f.erase(part)
	for type in sim.packed_looks.keys():
		var looks: Variant = sim.packed_looks[type]
		if not looks is Array or not Content.known(type) or not looks.all(func(l): return l is Array and l.size() == 2 and (l[0] == "" or all("paint").has(str(l[0]))) and (l[1] == "" or all("strip").has(str(l[1])))):
			sim.packed_looks.erase(type)

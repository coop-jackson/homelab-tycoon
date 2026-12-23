extends RefCounted
## The workbench: what is inside every machine, and better parts for it. Texts and prices are in data/parts.json.
##
## Parts are bought once per model and then sit in every machine of that kind, the ones you own and the ones you buy later.
## So nobody has to open forty servers by hand.

const Content := preload("res://src/core/content.gd")
const ORDER := ["Processor", "Memory", "Graphics", "Drives", "Network", "Power supply", "Cooling", "Noise", "Built"]

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed
var _cache := {}

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

func forget() -> void:
	_cache = {}

static func model(type: String) -> Dictionary:
	return Content.table("parts").models.get(type, {})

static func kind(part: String) -> Dictionary:
	return Content.table("parts").kinds[part]

static func price(type: String, part: String) -> float:
	return float(model(type).parts[part][0])

func has(type: String, part: String) -> bool:
	return sim.fitted.has(type + ":" + part)

## The numbers of a machine with its better parts. Use this instead of the raw data for cores, storage, watts and heat.
func hw(type: String) -> Dictionary:
	if _cache.has(type): return _cache[type]
	var out: Dictionary = Content.hardware()[type]
	for part in model(type).get("parts", {}):
		if has(type, part): out = _with(out, part)
	_cache[type] = out
	return out

static func _with(base: Dictionary, part: String) -> Dictionary:
	var out := base.duplicate()
	var effect: Dictionary = kind(part).effect
	# Heat follows the watts unless the machine says otherwise.
	if effect.has("heat"): out.heat = out.get("heat", out.watts)
	for key in effect:
		if not out.has(key): continue
		var v: float = out[key] * effect[key]
		out[key] = v if key == "net_boost" else (snappedf(v, 0.05) if v < 1.5 else (snappedf(v, 0.1) if v < 10.0 and key == "tb" else roundf(v)))
	return out

func buy(type: String, part: String) -> bool:
	if has(type, part) or not model(type).get("parts", {}).has(part) or not sim.owns_model(type):
		return false
	# Parts can need more power. Never let them trip the breaker.
	var more: float = (_with(hw(type), part).watts - hw(type).watts) * sim.sums().types.get(type, 0)
	if more > 0.0 and not sim.power_ok(more): return false
	if not sim._spend(price(type, part)): return false
	sim.fitted[type + ":" + part] = true
	forget()
	sim.message.emit("%s: %s fitted in every one of them." % [Content.hardware()[type].name, kind(part).name], "good")
	sim.layout_changed.emit()
	sim.economy_changed.emit()
	return true

## What the data sheet says, in a fixed order: [name of the row, text, true when a better part is in].
func sheet(type: String) -> Array:
	var rows := []
	var texts: Dictionary = model(type).get("sheet", {}).duplicate()
	var better := {}
	for part in model(type).get("parts", {}):
		if has(type, part):
			texts[kind(part).row] = model(type).parts[part][1]
			better[kind(part).row] = true
	for row in ORDER:
		if texts.has(row): rows.append([row, texts[row], better.has(row)])
	return rows

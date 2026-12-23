extends RefCounted
## The workbench: what is inside every machine, and better parts for it. Texts and prices are in data/parts.json.
##
## Parts are bought once per model and then sit in every machine of that kind, the ones you own and the ones you buy later.
## So nobody has to open forty servers by hand. Parts for later machines come in two or three stages.

const Content := preload("res://src/core/content.gd")
const STAGE_PRICE := [1.0, 5.0, 22.0]
const STAGE_EFFECT := [1.0, 0.8, 0.6]         ## later stages bring a little less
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

## How many stages a part has: everything after the price is a line for the data sheet.
static func most(type: String, part: String) -> int:
	return model(type).parts[part].size() - 1

func stage(type: String, part: String) -> int:
	return int(sim.fitted.get(type + ":" + part, 0))

## What the next stage costs.
func price(type: String, part: String) -> float:
	return float(model(type).parts[part][0]) * STAGE_PRICE[mini(stage(type, part), STAGE_PRICE.size() - 1)]

## Nothing better to be had.
func has(type: String, part: String) -> bool:
	return stage(type, part) >= most(type, part)

## The numbers of a machine with its better parts. Use this instead of the raw data for cores, storage, watts and heat.
func hw(type: String) -> Dictionary:
	if _cache.has(type): return _cache[type]
	var out: Dictionary = Content.hardware()[type]
	for part in model(type).get("parts", {}):
		for n in stage(type, part): out = _with(out, part, n)
	_cache[type] = out
	return out

static func _with(base: Dictionary, part: String, at := 0) -> Dictionary:
	var out := base.duplicate()
	var effect: Dictionary = kind(part).effect
	# Heat follows the watts unless the machine says otherwise.
	if effect.has("heat"): out.heat = out.get("heat", out.watts)
	for key in effect:
		if not out.has(key): continue
		var v: float = out[key] * (1.0 + (effect[key] - 1.0) * STAGE_EFFECT[at])
		out[key] = v if key == "net_boost" else (snappedf(v, 0.05) if v < 1.5 else (snappedf(v, 0.1) if v < 10.0 and key == "tb" else roundf(v)))
	return out

func buy(type: String, part: String) -> bool:
	if not model(type).get("parts", {}).has(part) or has(type, part) or not sim.owns_model(type):
		return false
	# Parts can need more power. Never let them trip the breaker.
	var more: float = (_with(hw(type), part, stage(type, part)).watts - hw(type).watts) * sim.sums().types.get(type, 0)
	if more > 0.0 and not sim.power_ok(more): return false
	if not sim._spend(price(type, part)): return false
	sim.fitted[type + ":" + part] = stage(type, part) + 1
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
		if stage(type, part) > 0:
			texts[kind(part).row] = model(type).parts[part][stage(type, part)]
			better[kind(part).row] = true
	for row in ORDER:
		if texts.has(row): rows.append([row, texts[row], better.has(row)])
	return rows

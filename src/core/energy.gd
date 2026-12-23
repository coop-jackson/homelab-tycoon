extends RefCounted
## Your own power: solar panels, wind turbines, generators and batteries. What can be bought is in data/power.json.
##
## Every source has one number, its watts averaged over a year. That number raises the power limit of the
## room, and it never changes, so a cloudy week cannot switch anything off. Season, weather and the time of day only
## decide how much of the bill it saves.

const Content := preload("res://src/core/content.gd")

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

static func sources() -> Dictionary: return Content.table("power")["sources"]

func count(id: String) -> int:
	return int(sim.own_power.get(id, 0))

## How many of one kind fit at the current room.
func most(id: String) -> int:
	return int(sources()[id].most[sim.room])

func unlocked(id: String) -> bool:
	return sources()[id].tier <= sim.room_data().tier

## Things for small rooms leave the shop once better ones are there.
func on_offer(id: String) -> bool:
	return count(id) > 0 or most(id) > 0 or not unlocked(id)

func buy(id: String) -> bool:
	if not unlocked(id) or count(id) >= most(id) or not sim._spend(sources()[id].price):
		return false
	sim.own_power[id] = count(id) + 1
	sim.message.emit("%s installed. The limit is now %s W." % [sources()[id].name, sim.commas(sim.power_max())], "good")
	sim.layout_changed.emit()
	sim.economy_changed.emit()
	return true

func _sum(kinds: Array) -> float:
	var total := 0.0
	for id in sim.own_power:
		if sources()[id].kind in kinds: total += sources()[id].watts * count(id)
	return total

## Averages over a year, in watts.
func weather_power() -> float: return _sum(["sun", "wind"])
func steady_power() -> float: return _sum(["steady"])
func stored() -> float: return _sum(["battery"])

## What the own power adds to the limit. Sun and wind only count in full with batteries for the quiet hours.
func added() -> float:
	var changing := weather_power()
	var sure: float = changing * Content.table("power").without_battery
	return steady_power() + sure + minf(changing - sure, stored())

## Share of sun and wind that is lost at night because there is no battery for it, in watts.
func wasted() -> float:
	return weather_power() + steady_power() - added()

## How good today is for a kind of source. 1.0 is an average day.
func today_factor(kind: String) -> float:
	if not kind in ["sun", "wind"]: return 1.0
	var rules: Dictionary = Content.table("power")
	return rules[kind + "_by_season"].get(sim.season().id, 1.0) * rules[kind + "_by_sky"].get(sim.sky, 1.0)

## Everything made today, as an average in watts.
func today() -> float:
	return _sum(["sun"]) * today_factor("sun") + _sum(["wind"]) * today_factor("wind") + steady_power()

## Made at this very hour. Only for looking at.
func now(kinds := ["sun", "wind", "steady"]) -> float:
	var h: float = fmod(sim.hours, 24.0)
	var total := 0.0
	if "sun" in kinds: total += _sum(["sun"]) * today_factor("sun") * maxf(0.0, sin(PI * (h - 6.0) / 14.0)) / 0.371 * float(h > 6.0 and h < 20.0)
	if "wind" in kinds: total += _sum(["wind"]) * today_factor("wind") * (1.0 + 0.25 * sin(sim.hours * 0.7))
	if "steady" in kinds: total += steady_power()
	return total

func fuel() -> float:
	var total := 0.0
	for id in sim.own_power: total += sources()[id].get("daily", 0.0) * count(id)
	return total

## The daily bill at a price per kilowatt. What is left over goes to the grid for a small thank-you.
func bill(used: float, price: float) -> float:
	var open := used - today()
	return maxf(open, 0.0) / 1000.0 * price - maxf(-open, 0.0) / 1000.0 * price * Content.table("power").sold_for

## A battery carries the lab over flickers. A longer outage needs something that runs by itself.
func covers(kind: String) -> bool:
	match kind:
		"power": return stored() > 0.0
		"grid": return steady_power() >= sim.power_used() * 0.5 and steady_power() > 0.0
	return false

## 1.0 means the lab makes as much power as it uses.
func share() -> float:
	return today() / maxf(1.0, sim.power_used())

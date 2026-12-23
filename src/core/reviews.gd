extends RefCounted
## What customers write about the lab. A review follows how well things run, so it is a friendly way to say what is wrong.

const Content := preload("res://src/core/content.gd")
const EVERY_DAYS := 2.0
const KEEP := 6

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

func step(h: float) -> void:
	sim.review_clock += h
	if sim.review_clock < EVERY_DAYS * 24.0: return
	sim.review_clock = 0.0
	write()

## Someone who uses one of the services says what they think.
func write() -> void:
	var paths := {}
	for id in sim.units:
		if sim.customers.get(id, 0.0) >= 1.0: paths[Content.services()[id].path] = id
	if paths.is_empty(): return
	var path: String = paths.keys()[sim.rng.randi() % paths.size()]
	var health: float = sim.service_health(paths[path])
	var mood := "good"
	if sim.throttle() < 0.9: mood = "hot"
	elif health < 0.7: mood = "bad"
	elif sim.pricing.get(path, 1) == 2: mood = "dear"
	elif sim.pricing.get(path, 1) == 0: mood = "cheap"
	elif health < 0.97: mood = "slow"
	var texts: Dictionary = Content.table("reviews")
	var lines: Array = texts[mood] if mood != "good" else texts.good + texts[path]
	# Not the same words twice in a row.
	var said: Array = sim.reviews.map(func(r): return r.text)
	var fresh := lines.filter(func(l): return not said.has(l))
	var text: String = (fresh if not fresh.is_empty() else lines)[sim.rng.randi() % (fresh if not fresh.is_empty() else lines).size()]
	sim.reviews.push_front({"who": texts.names[sim.rng.randi() % texts.names.size()], "text": text, "stars": {"good": 5, "cheap": 5, "dear": 4, "slow": 3, "hot": 2, "bad": 1}[mood], "path": path, "day": sim.day()})
	if sim.reviews.size() > KEEP: sim.reviews.resize(KEEP)

## 0 when there is none yet.
func average() -> float:
	if sim.reviews.is_empty(): return 0.0
	return sim.reviews.reduce(func(sum, r): return sum + float(r.stars), 0.0) / sim.reviews.size()

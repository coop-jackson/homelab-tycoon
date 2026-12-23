extends Node
## Takes pictures of big moments for the album, without the interface in them. Owned by main.gd.

const Sim := preload("res://src/core/sim.gd")
const Album := preload("res://src/core/album.gd")

const SETTLE := 1.4              ## seconds between a moment and its picture, so things have landed
const PAUSE := 20.0              ## at most one ordinary picture in this many seconds
const DAY_STEP := 30             ## a picture for every so many days

var host: Node
var sim: Sim
var world: Node
var _before: Image               ## the old room, kept ready while a move is within reach
var _before_day := 0
var _next := 0.0                 ## earliest time for the next ordinary picture
var _waiting := {}               ## {text, keep, at}
var _day := 0

func attach(p_sim: Sim, p_world: Node) -> void:
	sim = p_sim
	world = p_world
	_before = null
	_waiting = {}
	_day = sim.day()
	sim.achievement_unlocked.connect(func(a): moment(a.name))
	world.room_entered.connect(_moved)

func moment(text: String, keep := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not keep and (now < _next or not _waiting.is_empty()):
		return
	_next = now + PAUSE
	_waiting = {"text": text, "keep": keep, "at": now + SETTLE}

func _process(_delta: float) -> void:
	if sim == null or not host.playing:
		return
	if host.moving.busy():
		if not _waiting.is_empty(): _waiting.at = Time.get_ticks_msec() / 1000.0 + SETTLE
		return
	if not _waiting.is_empty() and Time.get_ticks_msec() / 1000.0 >= _waiting.at:
		var w := _waiting
		_waiting = {}
		keep_picture(w.text, w.keep)
	if sim.day() != _day:
		_day = sim.day()
		if _day % DAY_STEP == 0:
			moment("Day %d" % _day)
		var n := sim.next_room()
		# Reading a picture back costs a moment, so only do it when moving out is close.
		if not n.is_empty() and sim.money > n.price * 0.75:
			_before = _look()
			_before_day = _day

func keep_picture(text: String, keep := false) -> bool:
	return Album.add(host.world_path, _look(), sim.day(), text, keep) if host.persist else false

func _look() -> Image:
	return world.view.get_texture().get_image() if DisplayServer.get_name() != "headless" else null

## The last look at a place, right before the ride to the next one.
func before_moving() -> void:
	if not host.persist: return
	_before = _look()
	_before_day = sim.day()

func _moved(room: Dictionary) -> void:
	if _before and host.persist:
		Album.add(host.world_path, _before, _before_day, "Last days in the old place", true)
	_before = null
	moment("Moved into the %s" % room.name.to_lower(), true)

extends Control
## Everything about moving to another place: the city map, the ride there and the welcome. Owned by main.gd, which
## only calls open_map() and asks busy(). The lab waits while any of it is on screen.

const Sim := preload("res://src/core/sim.gd")
const CityMap := preload("res://src/ui/city_map.gd")
const Travel := preload("res://src/ui/travel.gd")
const Arrival := preload("res://src/ui/arrival.gd")

var host: Node                      ## main.gd
var map: CityMap
var ride: Travel
var welcome: Arrival
var _had_hud := true

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func busy() -> bool:
	return map != null or ride != null or welcome != null

## Call when another world is opened.
func attach() -> void:
	_clear()
	host.world.room_entered.connect(_on_room_entered)

func _clear() -> void:
	for part in [map, ride, welcome]:
		if is_instance_valid(part): part.queue_free()
	map = null
	ride = null
	welcome = null


# --- Map ------------------------------------------------------------------------------------------

## place: shows the card of this place at once, "next" for the one to buy or move to next.
func open_map(place := "") -> void:
	if busy() or not host.playing or host.hud.card.is_open(): return
	host.world.cancel_placement()
	_had_hud = host.hud.visible
	map = CityMap.new()
	add_child(map)
	map.setup(host.sim, host.world.style, host.settings.quality, host.settings.nights)
	map.put_exit(host.hud._dock_buttons.map.button)
	map.close_pressed.connect(close_map)
	map.travel_pressed.connect(travel)
	map.bought.connect(func():
		host.audio.play("cash")
		host.audio.play("place_furniture"))
	if place == "next": place = map.suggested()
	if place != "": map.pick(place)
	_show_lab(false)
	host.audio.play("ui_open")

func close_map() -> void:
	if map == null: return
	var old := map
	map = null
	old.set_process(false)
	old.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	var t := old.create_tween()
	t.tween_property(old, "modulate:a", 0.0, 0.18)
	t.tween_callback(old.queue_free)
	_show_lab(true)

## The room behind is not drawn while something covers it.
func _show_lab(on: bool) -> void:
	host.world.visible = on
	host.world.controls = on
	host.hud.visible = on and _had_hud


# --- Ride and welcome -----------------------------------------------------------------------------

func travel(index: int) -> void:
	if ride != null or not host.sim.can_travel(index): return
	host.photographer.before_moving()
	if map == null: _had_hud = host.hud.visible
	_show_lab(false)
	ride = Travel.new()
	add_child(ride)
	ride.setup(host.sim, host.world.style, host.settings.quality, host.settings.nights, index)
	ride.arrived.connect(_arrive.bind(index))
	host.audio.play("ride")
	if map:
		map.queue_free()
		map = null

## The screen is covered now, so building the new room is not seen.
func _arrive(index: int) -> void:
	host.world.visible = true
	host.sim.travel(index)

func _on_room_entered(room: Dictionary) -> void:
	if ride == null: return      # Only tests move without a ride. effects.gd shows a short card for that.
	host.world.visible = true
	host.world.controls = false
	host.hud.visible = false
	if is_instance_valid(welcome): welcome.queue_free()
	welcome = Arrival.new()
	add_child(welcome)
	welcome.setup(host.sim, host.world, room)
	welcome.done.connect(_settle)
	host.audio.fade("ride")
	get_tree().create_timer(0.55).timeout.connect(func(): if welcome: host.audio.play("confetti"))
	ride.fade_out()
	ride = null

func _settle() -> void:
	welcome = null
	_show_lab(true)

## Returns true when the key was for one of these screens.
func key(code: Key) -> bool:
	if code in [KEY_F11, KEY_F12]: return false
	if ride:
		ride.skip()
		return true
	if welcome:
		welcome.finish()
		return true
	if map:
		map.key(code)
		return true
	if code == KEY_M and host.playing and not host.hud.card.is_open():
		open_map()
		return true
	return false

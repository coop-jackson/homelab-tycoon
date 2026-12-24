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
var _kept: Control                  ## the city, built and waiting for the next look at the map
var _kept_key := ""
var _warming := false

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


# The first look at the city needs a lot of preparation. It happens while something covers the screen anyway.

func _key() -> String:
	return "%s|%s|%s|%s" % [host.world.style.hash(), host.sim.season().id, host.settings.quality, host.sim.world.design]

func warm() -> void:
	if map or _warming or (_kept and _kept_key == _key()): return
	_drop_kept()
	_warming = true
	var key := _key()
	var stage := CityMap.build(host.world.style, host.sim.season().id, host.settings.quality)
	add_child(stage)
	stage.modulate.a = 0.01        # Drawn, so that everything is ready, but not seen.
	stage.fit(Rect2(0, 0, 320, 180))
	stage.camera.look_at_from_position(Vector3(0, 55, 47), Vector3.ZERO)
	for n in 3: await get_tree().process_frame
	_warming = false
	if not is_instance_valid(stage): return
	remove_child(stage)
	stage.modulate.a = 1.0
	if _kept: stage.free()
	else:
		_kept = stage
		_kept_key = key

func _take_kept() -> Control:
	if _kept == null or _kept_key != _key():
		_drop_kept()
		_kept_key = _key()
		return null
	var stage := _kept
	_kept = null
	return stage

func _put_away(old: CityMap) -> void:
	var stage := old.give_back()
	if _kept == null and _kept_key == _key(): _kept = stage
	else: stage.queue_free()
	old.queue_free()

func _drop_kept() -> void:
	if _kept: _kept.queue_free()
	_kept = null

func _exit_tree() -> void:
	if _kept: _kept.free()
	_kept = null


# --- Map ------------------------------------------------------------------------------------------

## place: shows the card of this place at once, "next" for the one to buy or move to next.
func open_map(place := "") -> void:
	if busy() or not host.playing or host.hud.card.is_open(): return
	host.world.cancel_placement()
	_had_hud = host.hud.visible
	host.hud.map_seen()
	map = CityMap.new()
	add_child(map)
	map.setup(host.sim, host.world.style, host.settings.quality, host.settings.nights, _take_kept())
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
	t.tween_callback(func(): _put_away(old))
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
		# The number keys lead from the map straight to a panel.
		if code >= KEY_1 and code < KEY_1 + host.hud.DOCK.size():
			close_map()
			if code != KEY_1 + host.hud.DOCK.size() - 1: host.hud.shortcut(code)
			return true
		map.key(code)
		return true
	if code == KEY_M and host.playing and not host.hud.card.is_open():
		open_map()
		return true
	return false

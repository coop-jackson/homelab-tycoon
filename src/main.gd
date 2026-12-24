extends Node
## Starts the game and connects the rules, the 3D view and the interface.

const Album := preload("res://src/core/album.gd")
const Sim := preload("res://src/core/sim.gd")
const World := preload("res://src/world/world.gd")
const Hud := preload("res://src/ui/hud.gd")
const Menu := preload("res://src/ui/menu.gd")
const Thumbs := preload("res://src/ui/thumbs.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Styles := preload("res://src/world/styles.gd")
const Pets := preload("res://src/core/pets.gd")
const Audio := preload("res://src/audio.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Photographer := preload("res://src/photographer.gd")
const Moving := preload("res://src/ui/moving.gd")
const Gamepad := preload("res://src/ui/gamepad.gd")

const SETTINGS := "user://settings.json"
const HOURS_PER_SECOND := [0.0, 0.5, 1.0, 2.5]      ## a day takes 48, 24 or 10 seconds
const TEMPO := [1.0, 1.0, 1.4, 2.4]    ## fast play leaves more days between story events, so they do not pile up in real time
const AWAY_AFTER := 40.0               ## seconds without mouse or keys after which an open card no longer stops the lab

var sim: Sim
var world: World
var world_path := "":        ## file of the open world, "" when there is none yet
	set(path):
		world_path = path
		Album.open_world = path
var hud: Hud
var menu: Menu
var thumbs: Thumbs
var audio: Audio
var photographer: Photographer
var moving: Moving           ## the city map, the ride to a new place and the welcome there
var pad: Gamepad             ## playing with a gamepad
var settings := {"quality": "high", "size": 1.0, "nights": true, "awards": [], "volume_music": 0.7, "volume_effects": 0.8, "volume_ambience": 0.7, "on_problem": "slow", "rumble": true}    ## on_problem: go, slow or pause
var speed := 1
var playing := false
var persist := true          ## tests turn this off so they never touch the player's save
var _last_day := 1
var _look_shown := ""
var _away_checked := false
var _fresh := true          ## nobody has played in this world since it was opened
var _hold := ""              ## "slow" or "pause" while a problem waits for the player
var _go_on := false          ## the player picked a speed anyway
var _still := 0.0            ## seconds since the last input

func _ready() -> void:
	get_tree().auto_accept_quit = false
	if persist and FileAccess.file_exists(SETTINGS):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
		if data is Dictionary:
			settings.merge(data, true)
	audio = Audio.new()
	add_child(audio)
	for channel in Audio.BUSES:
		audio.set_volume(channel, float(settings["volume_" + channel]))
	photographer = Photographer.new()
	photographer.host = self
	add_child(photographer)
	thumbs = Thumbs.new()
	add_child(thumbs)
	moving = Moving.new()
	moving.host = self
	add_child(moving)
	menu = Menu.new()
	menu.host = self
	add_child(menu)
	pad = Gamepad.new()
	pad.host = self
	add_child(pad)
	_restore_window()
	get_window().content_scale_factor = clampf(float(settings.size), 0.9, 1.15)
	if persist: Worlds.adopt_old_save()
	_open_latest()
	show_title()
	if persist: moving.warm.call_deferred()

## Builds the view and interface for a sim. The menu stays on top.
func start_session(p_sim: Sim) -> void:
	if world:
		world.queue_free()
		hud.queue_free()
	sim = p_sim
	Pets.speak(sim.world.pet)
	sim.story.patient = true
	speed = 1
	_hold = ""
	_go_on = false
	_last_day = sim.day()
	world = World.new()
	add_child(world)
	move_child(world, 0)
	world.setup(sim)
	hud = Hud.new()
	add_child(hud)
	move_child(hud, 1)
	hud.setup(sim, world, thumbs)
	hud.speed_requested.connect(set_speed)
	hud.menu_requested.connect(show_menu)
	hud.map_requested.connect(open_map)
	audio.attach(sim, hud)
	photographer.attach(sim, world)
	moving.attach()
	_open_wardrobe(sim.achieved.keys())
	sim.achievement_unlocked.connect(func(a): _open_wardrobe([a.id]))
	world.cat_petted.connect(func(_at): audio.play(Pets.kind(sim.world.pet).sound))
	world.touched.connect(audio.hover)
	apply_look()
	if sim.story.state.pending != "":
		hud.card.ask(sim.story.state.pending)


## Clothes that came with an award stay open in every world.
func _open_wardrobe(awards: Array) -> void:
	if not settings.awards is Array: settings.awards = []
	var before: int = settings.awards.size()
	for id in awards:
		if not id in settings.awards: settings.awards.append(id)
	if settings.awards.size() > before: _store_settings()


# --- Worlds ---------------------------------------------------------------------------------------

func worlds() -> Array:
	return Worlds.list() if persist else []

func has_world() -> bool:
	return world_path != ""

## Loads the world played last, or shows an empty first room.
func _open_latest() -> void:
	var list := worlds()
	world_path = ""
	menu.note = ""
	if not list.is_empty() and _load(list[0].path):
		return
	var fresh := Sim.new()
	fresh.new_game()
	start_session(fresh)

func _load(path: String) -> bool:
	var loaded := Sim.new()
	var ok := loaded.load_file(path)
	menu.note = loaded.load_note
	if ok:
		world_path = path
		_away_checked = false
		_fresh = true
		start_session(loaded)
	return ok

func open_world(path: String) -> void:
	if _load(path):
		menu.page = "main"
		resume()
	else:
		menu.open("main")

func remove_world(path: String) -> void:
	Worlds.remove(path)
	if path == world_path:
		_open_latest()
	show_title()
	if has_world(): menu.open("worlds")

## Shows a fresh first room behind the page where the player names it and picks its look.
func begin_new_world() -> void:
	var fresh := Sim.new()
	fresh.new_game()
	start_session(fresh)
	_fresh = true
	show_title()
	menu.open("new")

func cancel_new_world() -> void:
	_open_latest()
	show_title()

func start_new_world() -> void:
	if sim.world.name == "": sim.world.name = Menu.NAMES[0]
	world_path = Worlds.new_path(sim.world.name) if persist else "test"
	_away_checked = true
	save()
	menu.page = "main"
	resume()

func exit_to_title() -> void:
	save()
	show_title()


# --- Look -----------------------------------------------------------------------------------------

## The look on screen, as an id for styles.gd. "auto" follows the weather of the current day.
func look() -> String:
	return "%s+%s" % [sim.world.room, Styles.weather(sim.day(), sim.season().id, sim.world.room) if sim.world.light == "auto" else str(sim.world.light)]

func set_look(id: String) -> void:
	sim.world.room = id.get_slice("+", 0)
	sim.world.light = id.get_slice("+", 1)
	apply_look()

## Picking a room also picks the light that suits it, unless the weather is changing anyway.
func set_room(id: String) -> void:
	sim.world.room = id
	if sim.world.light != "auto": sim.world.light = Styles.entry(Styles.ROOMS, id).light
	apply_look()

func set_light(id: String) -> void:
	sim.world.light = id
	apply_look()

func set_character(who: Dictionary) -> void:
	world.apply_look(who)

func set_pet(pet: Dictionary) -> void:
	sim.world.pet = pet
	Pets.speak(pet)
	world.apply_pet()

## The interface design only affects the interface, so the room is not rebuilt.
func set_design(id: String) -> void:
	sim.world.design = id
	_apply_interface()

## Size of the interface: 0.9, 1.0 or 1.15.
func set_interface_size(value: float) -> void:
	settings.size = value
	get_window().content_scale_factor = value
	_store_settings()
	menu.build.call_deferred(menu.k)

func set_quality(id: String) -> void:
	settings.quality = id
	apply_look()
	_store_settings()

## How often things break, for this world only.
func set_trouble(id: String) -> void:
	sim.world.trouble = id
	menu.build.call_deferred(menu.k)

func set_nights(on: bool) -> void:
	settings.nights = on
	world.daylight.on = on
	_store_settings()
	menu.build.call_deferred(menu.k)

## Vibration of the gamepad.
func set_rumble(on: bool) -> void:
	settings.rumble = on
	_store_settings()
	pad.tick()
	menu.build.call_deferred(menu.k)

func apply_look() -> void:
	_look_shown = look()
	world.quality = settings.quality
	world.daylight.on = settings.nights
	world.apply_style(_look_shown)
	audio.raining = world.style.get("rain", false)
	sim.sky = _look_shown.get_slice("+", 1)
	thumbs.apply_style(world.style)
	_apply_interface()

func _apply_interface() -> void:
	UiKit.design = sim.world.design
	hud.apply_style(world.style)
	menu.build(UiKit.new(world.style))
	if playing: world.side_shift = hud.view_shift()

## A short fade hides the moment the room is rebuilt in a new light.
func _change_weather() -> void:
	_look_shown = look()
	var cover := ColorRect.new()
	cover.color = Color(Styles.by_id(_look_shown).bg_bottom, 0.0)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover)
	var t := create_tween()
	t.tween_property(cover, "color:a", 1.0, 0.45)
	t.tween_callback(func():
		apply_look()
		if persist: moving.warm())
	t.tween_interval(0.1)
	t.tween_property(cover, "color:a", 0.0, 0.7)
	t.tween_callback(cover.queue_free)

func set_volume(channel: String, value: float, done: bool) -> void:
	settings["volume_" + channel] = value
	audio.set_volume(channel, value)
	if done:
		_store_settings()
		if channel == "effects":
			audio.play("cash")      # so you can hear what you picked

func save() -> void:
	if persist and world_path != "" and not sim.save_file(world_path):
		hud.toast("Could not write the save file. Is the disk full?", "bad")

func _store_settings() -> void:
	if not persist:
		return
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	f.store_string(JSON.stringify(settings))
	f.close()

## The city map. place: the card to open at once, "next" for the place to buy or move to next.
func open_map(place := "") -> void:
	moving.open_map(place)

func set_speed(value: int) -> void:
	speed = value
	world.tempo = value
	sim.tempo = TEMPO[value]
	_go_on = sim.needs_you()
	_hold = ""
	hud.set_speed(value)

func set_on_problem(id: String) -> void:
	settings.on_problem = id
	menu.build(menu.k)
	_store_settings()

func set_guide(on: bool) -> void:
	sim.world.guide = on
	menu.build(menu.k)

## Fast time would turn every problem into a lost day, so it waits for an answer. The settings can change that.
func _check_hold() -> void:
	var need := sim.needs_you()
	if not need: _go_on = false
	var now := ""
	if need and not _go_on and speed > 0:
		if settings.on_problem == "pause": now = "pause"
		elif settings.on_problem == "slow" and speed > 1: now = "slow"
	if now != _hold:
		_hold = now
		hud.set_speed({"": speed, "slow": 1, "pause": 0}[now])

func _input(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventKey: _still = 0.0

func show_title() -> void:
	playing = false
	world.controls = false
	menu.is_title = true
	menu.open("main")
	menu.visible = true
	hud.visible = false
	world.side_shift = -2.2

func show_menu() -> void:
	playing = false
	world.controls = false
	world.cancel_placement()
	save()
	menu.is_title = false
	menu.note = ""
	menu.open("main")
	menu.visible = true
	audio.play("ui_open")

func resume() -> void:
	menu.visible = false
	hud.visible = true
	world.side_shift = hud.view_shift()
	world.controls = true
	playing = true
	if persist and _fresh:
		world.open_shot()
		hud.warm()
		moving.warm()
	_fresh = false
	if not _away_checked:
		_away_checked = true
		var earned := sim.earn_while_away(sim.away_seconds)
		if earned > 0.0 and not hud.card.is_open():
			hud.card.note("clock", "Welcome back", "Your lab earned $%s while you were away." % Sim.commas(earned))
			audio.play("cash")

func quit() -> void:
	if not menu.is_title or playing:
		save()
	if not settings.get("fullscreen", false): _remember_window()
	_store_settings()
	# A short pause lets the sound fade instead of cutting off.
	audio.silence()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()

func _process(delta: float) -> void:
	_still += delta
	if playing: _check_hold()
	if playing and speed > 0 and not moving.busy() and (not hud.card.is_open() or _still > AWAY_AFTER):
		# A long hitch must not skip hours of game time.
		sim.advance(minf(delta, 0.1) * HOURS_PER_SECOND[{"": speed, "slow": 1, "pause": 0}[_hold]])
		if sim.day() != _last_day:
			_last_day = sim.day()
			save()
			if (look() != _look_shown or sim.season().id != world.season) and world.mode == "": _change_weather()
	elif menu.visible and menu.is_title:
		world.yaw_target += delta * 0.06

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or moving.key(event.keycode):
		return
	match event.keycode:
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6:
			set_light(Styles.LIGHTS[event.keycode - KEY_F1].id)
		KEY_F11:
			set_fullscreen(not settings.get("fullscreen", false))
		KEY_ESCAPE:
			if not playing:
				if menu.visible and not menu.back() and not menu.is_title: resume()
			elif hud.card.is_open(): pass
			elif not hud.visible: hud.visible = true
			elif world.mode != "": world.cancel_placement()
			elif hud.tab_open(): hud.close_tab()
			else: show_menu()
		KEY_H when playing:
			hud.visible = not hud.visible
		KEY_F12:
			_take_picture()
		KEY_SPACE when playing:
			set_speed(speed if _hold == "pause" else 0 if speed > 0 else 1)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD when playing:
			set_speed(mini(speed + 1, 3))
		KEY_MINUS, KEY_KP_SUBTRACT when playing:
			set_speed(maxi(speed - 1, 0))
		_ when playing and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			hud.shortcut(event.keycode)


## Saves what is on screen to the player's Pictures folder.
func _take_picture() -> void:
	if not persist:
		return
	var image := get_viewport().get_texture().get_image()
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if folder == "": folder = OS.get_user_data_dir()
	var name := "Homelab Tycoon %s.png" % Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")
	if image.save_png(folder.path_join(name)) == OK:
		photographer.keep_picture("A picture you took", true)
		hud.toast("Picture saved in your album and your Pictures folder", "good")


# --- Window ---------------------------------------------------------------------------------------

func set_fullscreen(on: bool) -> void:
	if on: _remember_window()
	settings.fullscreen = on
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED
	if not on: _place_window()
	_store_settings()

func _restore_window() -> void:
	if not persist or DisplayServer.get_name() == "headless":
		return
	_place_window()
	if settings.get("fullscreen", false): get_window().mode = Window.MODE_FULLSCREEN

## Puts the window back to its remembered size, but never larger than the screen.
func _place_window() -> void:
	var size: Variant = settings.get("window")
	if not (size is Array and size.size() == 2):
		return
	var w := get_window()
	var area := DisplayServer.screen_get_usable_rect(w.current_screen)
	w.size = Vector2i(int(size[0]), int(size[1])).clamp(Vector2i(960, 540), area.size.max(Vector2i(960, 540)))
	w.position = area.position + (area.size - w.size) / 2
	if settings.get("maximized", false): w.mode = Window.MODE_MAXIMIZED

func _remember_window() -> void:
	var w := get_window()
	settings.maximized = w.mode == Window.MODE_MAXIMIZED
	if w.mode == Window.MODE_WINDOWED: settings.window = [w.size.x, w.size.y]

extends Node
## Starts the game and connects the rules, the 3D view and the interface.

const Sim := preload("res://src/core/sim.gd")
const World := preload("res://src/world/world.gd")
const Hud := preload("res://src/ui/hud.gd")
const Menu := preload("res://src/ui/menu.gd")
const Thumbs := preload("res://src/ui/thumbs.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Styles := preload("res://src/world/styles.gd")
const Audio := preload("res://src/audio.gd")

const SETTINGS := "user://settings.json"
const HOURS_PER_SECOND := [0.0, 0.8, 1.6, 3.2]

var sim: Sim
var world: World
var hud: Hud
var menu: Menu
var thumbs: Thumbs
var audio: Audio
var settings := {"style": "cozy", "volume_music": 0.7, "volume_effects": 0.8, "volume_ambience": 0.7}
var speed := 1
var playing := false
var persist := true          ## tests turn this off so they never touch the player's save
var _last_day := 1
var _away_checked := false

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
	thumbs = Thumbs.new()
	add_child(thumbs)
	menu = Menu.new()
	menu.continue_pressed.connect(resume)
	menu.new_pressed.connect(new_game)
	menu.quit_pressed.connect(quit)
	menu.style_picked.connect(set_style)
	menu.volume_changed.connect(set_volume)
	menu.settings = settings
	add_child(menu)
	menu.has_save = persist and FileAccess.file_exists("user://save.json")
	start_session(Sim.new(), true)
	show_title()

## Builds the view and interface for a sim. The menu stays on top.
func start_session(p_sim: Sim, load_save: bool) -> void:
	if world:
		world.queue_free()
		hud.queue_free()
	sim = p_sim
	if not (load_save and persist and sim.load_file()):
		sim.new_game()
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
	audio.attach(sim, hud)
	set_style(settings.style)
	if sim.story.state.pending != "":
		hud.card.ask(sim.story.state.pending)

func set_style(id: String) -> void:
	settings.style = id
	var style := Styles.by_id(id)
	world.apply_style(id)
	thumbs.apply_style(style)
	hud.apply_style(style)
	menu.style_id = id
	menu.build(UiKit.new(style))
	_store_settings()

func set_volume(channel: String, value: float, done: bool) -> void:
	settings["volume_" + channel] = value
	audio.set_volume(channel, value)
	if done:
		_store_settings()
		if channel == "effects":
			audio.play("cash")      # so you can hear what you picked

func save() -> void:
	if persist:
		sim.save_file()

func _store_settings() -> void:
	if not persist:
		return
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	f.store_string(JSON.stringify(settings))
	f.close()

func set_speed(value: int) -> void:
	speed = value
	hud.set_speed(value)

func show_title() -> void:
	playing = false
	menu.is_title = true
	menu.build(UiKit.new(Styles.by_id(settings.style)))
	menu.visible = true
	hud.visible = false
	world.side_shift = -2.2

func show_menu() -> void:
	playing = false
	world.cancel_placement()
	save()
	menu.is_title = false
	menu.has_save = true
	menu.build(UiKit.new(Styles.by_id(settings.style)))
	menu.visible = true
	audio.play("ui_open")

func resume() -> void:
	menu.visible = false
	hud.visible = true
	world.side_shift = 1.0 if hud.tab_open() else 0.0
	playing = true
	if not _away_checked:
		_away_checked = true
		var earned := sim.earn_while_away(sim.away_seconds)
		if earned > 0.0 and not hud.card.is_open():
			hud.card.note("clock", "Welcome back", "Your lab kept running at half pace while you were away and earned $%s." % Sim.commas(earned))
			audio.play("cash")

func new_game() -> void:
	_away_checked = true
	start_session(Sim.new(), false)
	resume()

func quit() -> void:
	if not menu.is_title or playing:
		save()
	# A short pause lets the sound fade instead of cutting off.
	audio.silence()
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()

func _process(delta: float) -> void:
	if playing and speed > 0 and not hud.card.is_open():
		# A long hitch must not skip hours of game time.
		sim.advance(minf(delta, 0.1) * HOURS_PER_SECOND[speed])
		if sim.day() != _last_day:
			_last_day = sim.day()
			save()
	elif menu.visible and menu.is_title:
		world.yaw_target += delta * 0.06

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F1, KEY_F2, KEY_F3, KEY_F4:
			set_style(Styles.LIST[event.keycode - KEY_F1].id)
		KEY_SPACE when playing:
			set_speed(0 if speed > 0 else 1)
		KEY_1, KEY_2, KEY_3 when playing:
			set_speed(event.keycode - KEY_0)
		KEY_ESCAPE:
			if menu.visible and menu.in_settings: menu.show_settings(false)
			elif playing and hud.card.is_open(): pass
			elif playing and hud.tab_open(): hud.close_tab()
			elif playing: show_menu()
			elif menu.visible and not menu.is_title: resume()

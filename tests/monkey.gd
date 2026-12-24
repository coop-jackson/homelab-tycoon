extends SceneTree
## Clicks around at random, like a cat on the keyboard, to find errors that nobody thought of. Prints what it did last
## when something goes wrong. Run: godot --headless --path . -s tests/monkey.gd -- seed=1 steps=1500 stage=2
## Errors show up in the output as SCRIPT ERROR. The steps before them are printed with log=1.

const Sim := preload("res://src/core/sim.gd")
const KEYS := [KEY_B, KEY_I, KEY_V, KEY_J, KEY_U, KEY_T, KEY_C, KEY_M, KEY_SPACE, KEY_1, KEY_2, KEY_3, KEY_R, KEY_ENTER, KEY_F, KEY_X, KEY_DELETE, KEY_H, KEY_ESCAPE, KEY_ESCAPE, KEY_LEFT, KEY_RIGHT, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_Q, KEY_W, KEY_TAB]
const NEVER := ["Quit", "New world", "Worlds", "Title screen", "Save and quit", "Save and exit", "Play"]

var main: Node
var dice := RandomNumberGenerator.new()
var args := {"seed": "1", "steps": "1500", "stage": "2", "log": "0"}
var held := Vector2(800, 450)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()

func say(what: String) -> void:
	if args.log == "1": print(what)

func _run() -> void:
	dice.seed = int(args.seed)
	root.size = Vector2i(1600, 900)
	main = load("res://scenes/main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await process_frame
	var sim := Sim.new(int(args.seed))
	sim.new_game()
	main.start_session(sim)
	if int(args.stage) > 0: load("res://tests/screenshots.gd").demo_lab(sim, int(args.stage), true)
	main.resume()
	for n in 5: await process_frame
	for n in int(args.steps):
		if main.sim == null:
			print("the monkey left the game at step ", n)
			break
		if n % 200 == 0: main.sim.money += 2000.0 * pow(12.0, main.sim.room)
		if n % 97 == 0: main.sim.advance(dice.randf_range(1.0, 30.0))
		var what := dice.randf()
		var holds: bool = main.world.mode != ""      # Something in the hand wants to be put down.
		if what < (0.25 if holds else 0.6): await _button()
		elif what < 0.85: await _click(Vector2(dice.randf_range(300, 1150), dice.randf_range(120, 780)), MOUSE_BUTTON_RIGHT if dice.randf() < 0.12 else MOUSE_BUTTON_LEFT, "room")
		elif what < 0.95: await _key(KEYS[dice.randi() % KEYS.size()])
		else: await _move(Vector2(dice.randf_range(0, 1600), dice.randf_range(0, 900)))
	print("MONKEY DONE seed %s stage %s: day %d, room %d, $%d, %d devices, %d pictures, moved: %s" % [args.seed, args.stage, main.sim.day(), main.sim.room, main.sim.money, main.sim.devices.size(), main.sim.art.size(), main.sim.fixtures])
	var copy := Sim.new(1)
	print("the world can be saved and loaded: ", copy.from_save(JSON.parse_string(JSON.stringify(main.sim.to_save()))))
	quit()

func _button() -> void:
	var all := main.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion() and not ("text" in b and b.text in NEVER))
	if all.is_empty(): return
	var b: BaseButton = all[dice.randi() % all.size()]
	var parent := b.get_parent()
	while parent:
		if parent is ScrollContainer: parent.ensure_control_visible(b)
		parent = parent.get_parent()
	await process_frame
	if not is_instance_valid(b) or not b.is_inside_tree(): return
	await _click(b.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, "button '%s' %s" % [b.text if "text" in b else "", b.tooltip_text.left(40)])

func _move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = at - held
	held = at
	root.push_input(e, true)
	await process_frame

func _click(at: Vector2, button: MouseButton, name: String) -> void:
	say("click %s at %s" % [name, at.round()])
	await _move(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.global_position = at
		e.pressed = down
		e.shift_pressed = dice.randf() < 0.1
		root.push_input(e, true)
		await process_frame

func _key(code: Key) -> void:
	say("key " + OS.get_keycode_string(code))
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = code if code < 128 else 0
		e.pressed = down
		root.push_input(e, true)
		await process_frame

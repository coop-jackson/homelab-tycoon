extends SceneTree
## Plays the first minutes through real mouse and key events, to catch wiring mistakes.
## Run: godot --headless --path . -s tests/ui_smoke.gd   (uses a throwaway sim, never the player's save)

const Sim := preload("res://src/core/sim.gd")
var main: Node
var failed := 0

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: failed += 1

func _initialize() -> void:
	_run()

func frames(n := 3) -> void:
	for i in n: await process_frame

func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	await frames(1)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await frames(1)
	await frames(2)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)
	await frames(2)

func find_button(text: String, node: Node = null, skip := 0) -> Button:
	var hits := []
	_collect(node if node else root, text, hits)
	return hits[skip] if hits.size() > skip else null

func _collect(n: Node, text: String, hits: Array) -> void:
	if n is Button and n.is_visible_in_tree() and not n.disabled:
		var match_tip: bool = n.tooltip_text.begins_with(text)
		var match_child := n.find_children("*", "Label", true, false).any(func(l): return l.text == text)
		if (text != "" and n.text.begins_with(text)) or match_tip or match_child: hits.append(n)
	for c in n.get_children(): _collect(c, text, hits)

func press(text: String, node: Node = null, skip := 0) -> bool:
	var b := find_button(text, node, skip)
	if b == null:
		check(false, "button exists: " + text)
		return false
	await click(b.get_global_rect().get_center())
	return true

func slot_on_screen(n: int) -> Vector2:
	var w: Node = main.world
	return w.camera.unproject_position(w._slots[n].pos) * w.stretch_shrink

func _run() -> void:
	root.size = Vector2i(1600, 900)
	main = load("res://scenes/main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await frames(5)
	check(main.menu.visible, "title screen shows")
	await press("New game")
	if main.menu.visible: await press("This replaces")
	var sim: Sim = main.sim
	sim.rng.seed = 7
	main.set_speed(0)
	check(main.playing and not main.menu.visible, "game starts")
	await frames(40)
	await press("Inventory")
	await press("Place")
	check(main.world.mode == "device" and main.world._slots.size() == 3, "laptop placement offers three desk spots")
	await click(slot_on_screen(1))
	check(sim.devices.size() == 1, "clicking a spot places the laptop")
	await press("Place")
	await click(slot_on_screen(0))
	check(sim.devices.size() == 2, "external drive placed")
	await press("Services")
	await press("Launch one more unit")
	check(sim.units.get("personal_sites", 0) == 1, "service launched")
	main.set_speed(3)
	await key(KEY_SPACE)
	check(main.speed == 0, "space pauses")
	sim.advance(30.0)
	check(sim.goal_index >= 3, "first goals completed")
	await press("Jobs")
	await press("Take it")
	check(sim.jobs.size() == 1, "gig accepted")
	sim.money = 900.0
	await press("Shop")
	await press("Racks")
	await press("$95")
	check(main.world.mode == "furniture", "buying a shelf starts placement")
	var w: Node = main.world
	await click(w.camera.unproject_position(Vector3(1.5, 0, 2.5)) * w.stretch_shrink)
	check(sim.furniture.size() == 2, "shelf placed on the floor")
	await key(KEY_ESCAPE)
	await click(w.camera.unproject_position(Vector3(1.5, 0.9, 2.5)) * w.stretch_shrink)
	check(w.selection.kind == "furniture", "clicking the shelf selects it")
	await press("Move")
	check(w.mode == "move", "move mode starts")
	await click(w.camera.unproject_position(Vector3(0.5, 0, 2.5)) * w.stretch_shrink)
	check(sim.furniture[1].x == 0 and w.mode == "", "shelf moved")
	var lap: int = sim.furniture[0].slots[1]
	sim.start_incident("crash", lap)
	await frames(5)
	check(main.hud._badges.has(lap), "broken device gets a badge")
	await press("Pay $")
	check(sim.incidents.is_empty(), "paying from the alert card fixes it")
	for id in ["neon", "comic", "retro", "cozy"]:
		main.set_style(id)
		await frames(4)
	check(main.world._nodes.size() == sim.furniture.size() + sim.devices.size(), "style switch rebuilds the lab")
	for tab in ["shop", "inventory", "services", "leasing", "jobs", "upgrades", "awards", "finance", "inspect"]:
		main.hud.open_tab(tab)
		await frames(3)
	main.hud.close_tab()
	sim.story._ask("heat_wave")
	await frames(3)
	check(main.hud.card.is_open(), "story event opens a card")
	main.set_style("neon")
	await frames(3)
	check(main.hud.card.is_open(), "event card survives a style change")
	sim.room = 2
	check(main.hud.card._scaled("Pay $1,200 or $60.") == "Pay $6,000 or $300.", "event prices grow with the room")
	sim.room = 0
	await press("Open a window")
	await press("Continue", main.hud.card)
	check(not main.hud.card.is_open() and sim.story.factor("cooling") < 1.0, "choice applies and the card closes")
	sim.money = 5000.0
	sim.move_room()
	await frames(5)
	check(w._room_id == "garage", "garage builds")
	await key(KEY_ESCAPE)
	check(main.menu.visible, "escape opens the menu")
	await press("Continue")
	check(main.playing, "continue resumes")
	main.queue_free()
	await frames(3)
	print("UI smoke test: %s" % ("all good" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)

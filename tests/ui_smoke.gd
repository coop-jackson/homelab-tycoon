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
	return on_screen(main.world._slots[n].pos)

func on_screen(at: Vector3) -> Vector2:
	var w: Node = main.world
	return w.to_screen(w.camera.unproject_position(at))

func wheel(at: Vector2, times := 1, button := MOUSE_BUTTON_WHEEL_DOWN) -> void:
	for n in times:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.factor = 1.0
			e.position = at
			e.global_position = at
			root.push_input(e, true)
	await frames(2)

func hold(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e, true)
	await frames(1)

func move_mouse(from: Vector2, to: Vector2, mask := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - from
	e.button_mask = mask as MouseButtonMask
	root.push_input(e, true)
	await frames(2)

func _run() -> void:
	# Without a real window the first size is ignored unless it changes.
	root.size = Vector2i(1280, 720)
	await frames(2)
	root.size = Vector2i(1600, 900)
	await frames(2)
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
	await click(on_screen(Vector3(1.5, 0, 2.5)))
	check(sim.furniture.size() == 2, "shelf placed on the floor")
	await key(KEY_ESCAPE)
	await click(on_screen(Vector3(1.5, 0.9, 2.5)))
	check(w.selection.kind == "furniture", "clicking the shelf selects it")
	await press("Move")
	check(w.mode == "move", "move mode starts")
	await click(on_screen(Vector3(0.5, 0, 2.5)))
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
	await _edge_cases(sim)
	main.queue_free()
	await frames(3)
	print("UI smoke test: %s" % ("all good" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)

## Things players do that the happy path above never does.
func _edge_cases(sim: Sim) -> void:
	var w: Node = main.world
	var hud: Node = main.hud
	sim.rng.seed = 11
	sim.money = 5000.0
	while hud.tab_open(): hud.close_tab()
	await frames(60)

	# Escape cancels placing before it does anything else.
	sim.inventory["fan"] = 1
	w.start_placement("fan")
	await key(KEY_ESCAPE)
	check(w.mode == "" and not main.menu.visible, "escape while placing only cancels placing")
	if main.menu.visible: await key(KEY_ESCAPE)

	# A replaced save needs two clicks every time the menu opens.
	await key(KEY_ESCAPE)
	await press("New game")
	await press("Continue")
	await key(KEY_ESCAPE)
	await press("New game")
	check(main.sim == sim, "new game asks again after the menu was closed")
	if main.sim != sim: return
	var yaw: float = w.yaw_target
	await key(KEY_Q)
	check(w.yaw_target == yaw, "camera keys do nothing behind the menu")
	await press("Continue")

	# The mouse wheel over a panel must not move the camera.
	hud.open_tab("shop")
	await frames(20)
	var zoom: float = w.dist_target
	await wheel(hud._drawer.get_global_rect().get_center(), 60)
	check(hud._drawer.scroll.scroll_vertical > 100, "wheel scrolls the shop")
	await wheel(Vector2(120, 60), 3)
	check(is_equal_approx(w.dist_target, zoom), "wheel over panels leaves the camera alone")
	w.dist_target = zoom

	# A rebuild keeps the scroll position.
	var at: int = hud._drawer.scroll.scroll_vertical
	sim.economy_changed.emit()
	await frames(6)
	check(absi(hud._drawer.scroll.scroll_vertical - at) < 4, "rebuilding a tab keeps the scroll position")

	# Clicking a panel does not reach the room behind it.
	hud.open_tab("services")
	await frames(3)
	await click(Vector2(1300, 860))
	check(w.selection.uid == 0 and hud._open_tab == "services", "clicks stay on the panel")

	# Letting go of the middle button over a panel ends the drag.
	var free := on_screen(Vector3(3, 0, 3))
	await hold(free, true, MOUSE_BUTTON_MIDDLE)
	await hold(hud._drawer.get_global_rect().get_center(), false, MOUSE_BUTTON_MIDDLE)
	yaw = w.yaw_target
	await move_mouse(free, free + Vector2(60, 0))
	check(is_equal_approx(w.yaw_target, yaw), "camera drag ends when the button is released over a panel")
	w._dragging = false

	# Shortcuts open tabs, focus the camera and put things away.
	hud.close_tab()
	await key(KEY_B)
	check(hud._open_tab == "shop", "B opens the shop")
	await key(KEY_B)
	check(not hud.tab_open(), "B closes it again")
	var device: int = sim.devices.keys()[0]
	var count := sim.devices.size()
	w.select("device", device)
	await key(KEY_F)
	check(w.dist_target < 6.0, "F moves the camera to the selection")
	await key(KEY_X)
	check(sim.devices.size() == count - 1 and w.selection.uid == 0, "X puts a device in the inventory")
	await key(KEY_F)
	check(w.dist_target > 10.0, "F without a selection shows the whole room")
	var full: Dictionary = sim.furniture.filter(func(f): return f.slots.count(0) < f.slots.size())[0]
	w.select("furniture", full.uid)
	await key(KEY_X)
	check(not sim.find_furniture(full.uid).is_empty(), "furniture with devices on it needs a second press")
	w.select("", 0)

	# Shift buys and places several, and never buys what cannot be placed.
	await frames(60)
	sim.money = 5000.0
	hud.close_tab()
	hud.buy("fan")
	await frames(2)
	var had := sim.furniture.size()
	for tile in [Vector3(3.5, 0, 3.5), Vector3(4.5, 0, 3.5)]:
		w._mouse = on_screen(tile)
		w._hover(w._mouse)
		w._click(w._mouse, true)
	check(sim.furniture.size() == had + 2 and w.mode == "furniture", "shift-click places one after another")
	await key(KEY_ESCAPE)
	check(sim.inventory.get("fan", 0) >= 1, "the last one bought is in the inventory")
	for f in sim.furniture.slice(had): sim.store_furniture(f.uid)
	sim.inventory["fan"] = 1

	# The tag at the mouse names what is under it.
	await frames(40)
	await move_mouse(Vector2.ZERO, on_screen(Vector3(1.0, 0.4, 0.9)))
	check(w.hovered.uid != 0, "hovering finds the desk or what stands on it")

	# Selling the item that is being placed ends placement.
	w.start_placement("fan")
	sim.sell("fan")
	await frames(3)
	check(w.mode == "", "selling the held item cancels placing")
	w.cancel_placement()

	# Putting away furniture that is being moved ends the move.
	sim.inventory["shelf"] = 1
	sim.place_furniture("shelf", 4, 3, 0)
	var shelf: int = sim.furniture[-1].uid
	w.start_move(shelf)
	sim.store_furniture(shelf)
	await frames(3)
	check(w.mode == "", "putting away the moved item cancels the move")
	w.cancel_placement()

	# The hover outline goes away with its object.
	sim.place_furniture("shelf", 4, 3, 0)
	await frames(3)
	hud.close_tab()
	await frames(60)
	await move_mouse(Vector2.ZERO, on_screen(Vector3(4.5, 0.9, 3.5)))
	check(w._hover_box.visible, "hovering outlines the shelf")
	sim.store_furniture(sim.furniture[-1].uid)
	await frames(3)
	check(not w._hover_box.visible, "the outline disappears with the shelf")

	# The placement help survives an art style switch.
	sim.inventory["fan"] = 1
	w.start_placement("fan")
	main.set_style("neon")
	await frames(3)
	check(hud._place_bar.visible, "placement help stays after a style switch")
	w.cancel_placement()
	main.set_style("cozy")

	# An expired offer leaves the list right away.
	sim.lease_offers = [{"uid": 9001, "who": "Test", "need": "x", "cores": 1, "tb": 0, "gpu": 0, "mbps": 1, "pay": 5.0, "days_total": 3, "expires": sim.hours + 1.0, "level": 1}]
	hud.open_tab("leasing")
	sim.advance(2.0)
	await frames(3)
	check(not sim.lease_offers.any(func(o): return o.uid == 9001), "expired offers are removed on time")

	# Four problems still fit on the screen, in every style.
	sim.incidents.clear()
	for t in ["crash", "isp", "attack", "bad_update"]: sim.start_incident(t)
	for id in ["cozy", "neon", "comic", "retro"]:
		main.set_style(id)
		await frames(8)
		var last: Control = hud._alerts.get_child(-1)
		check(hud._alerts.get_child_count() == 4 and last.get_global_rect().end.y <= 890.0, "four problems fit on screen: %s (%d)" % [id, last.get_global_rect().end.y])
	while not sim.incidents.is_empty(): sim.end_incident(sim.incidents[0].uid, true)

	# Every window shape: panels stay on screen, and the 3D picture has as many pixels as the window.
	main.set_style("cozy")
	for shape in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 768), Vector2i(1600, 900)]:
		root.size = shape
		hud.open_tab("shop")
		await frames(6)
		var all := root.get_visible_rect()
		check(all.encloses(hud._drawer.get_global_rect()) and w.view.size == shape and w.to_screen(w.to_view(Vector2(40, 50))).is_equal_approx(Vector2(40, 50)), "window %s fits, view %s" % [shape, w.view.size])

	# Retro draws at a third of the size; picking must still hit.
	main.set_style("retro")
	hud.close_tab()
	await frames(60)
	await click(on_screen(Vector3(1.0, 0.72, 0.9)))
	check(w.selection.kind != "", "picking works in the retro style")
	main.set_style("cozy")
	hud.close_tab()

	# Nothing piles up when styles and games change.
	await frames(10)
	var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for n in 3:
		for id in ["neon", "comic", "retro", "cozy"]:
			main.set_style(id)
			await frames(2)
	await frames(10)
	var grown := Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - before
	check(absf(grown) < 40, "no nodes pile up over style switches (%d)" % grown)
	main.new_game()
	await frames(10)
	before = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for n in 5:
		main.new_game()
		await frames(5)
	grown = Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - before
	check(absf(grown) < 40, "no nodes pile up over new games (%d)" % grown)
	grown = Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	check(absf(grown) < 200, "no objects pile up over new games (%d)" % grown)

extends SceneTree
## Plays the first minutes through real mouse and key events, to catch wiring mistakes.
## Run: godot --headless --path . -s tests/ui_smoke.gd   (uses a throwaway sim, never the player's save)

const Sim := preload("res://src/core/sim.gd")
const Looks := preload("res://src/core/looks.gd")
const Content := preload("res://src/core/content.gd")
var main: Node
var failed := 0
var heard := {}              ## sound id -> times played since the last clear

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

## Waits for the panel, and moves there first: a new mouse pointer makes the engine report the real mouse once.
func calm_click(b: Button) -> void:
	await create_timer(0.6).timeout
	var at := b.get_global_rect().get_center()
	await move_mouse(at + Vector2(3, 3), at)
	await frames(4)
	await click(at)

func drag(from: Vector2, to: Vector2) -> void:
	await hold(from, true)
	for step in 5:
		_slide(from.lerp(to, (step + 1) / 5.0), (to - from) / 5.0)
		await frames(1)
	await hold(to, false)

func _slide(at: Vector2, by: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = by
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(move, true)

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)
	await frames(2)

## The middle of the first piece of furniture, in room coordinates.
func sim_spot(sim: Sim) -> Vector3:
	return main.world._nodes[sim.furniture[0].uid].node.global_position + Vector3(0, 0.5, 0)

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
	# A player scrolls to it.
	var list: ScrollContainer = main.hud._drawer.scroll
	if list and list.is_ancestor_of(b):
		list.ensure_control_visible(b)
		await frames(2)
	# Panels may still be moving. Click once the button has come to rest.
	var at := Rect2()
	for i in 30:
		if is_instance_valid(b) and b.get_global_rect() == at: break
		if not is_instance_valid(b): b = find_button(text, node, skip)
		at = b.get_global_rect() if b else Rect2()
		await frames(1)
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

## Forgets the sounds so far, and lets the short pause between equal sounds pass.
func hush() -> void:
	main.audio._ready_at.clear()
	heard.clear()

func check_sound(id: String, what: String) -> void:
	check(heard.has(id), "%s: %s" % [what, id])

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
	main.audio.played.connect(func(id: String): heard[id] = heard.get(id, 0) + 1)
	var mix: Dictionary = preload("res://src/core/content.gd").table("audio")
	check(mix.sounds.keys().all(func(id): return main.audio._sounds.has(id)), "every sound file is there")
	check(main.audio._music.size() == mix.music.size() and main.audio._decks[0].playing, "music plays")
	check(main.audio._music.all(func(m): return m.loop and m.get_length() > 60.0), "music tracks loop")
	var heard_tracks := [main.audio._decks[0].stream]
	for n in mix.music.size() * 2 - 1:
		main.audio._track_left = 0.0
		main.audio._step_music(0.1)
		check(main.audio._decks[0].stream != heard_tracks[-1], "never the same track twice in a row")
		heard_tracks.append(main.audio._decks[0].stream)
	check(main.audio._music.all(func(m): return heard_tracks.count(m) == 2), "every track has its turn")
	await press("New world")
	check(main.menu.page == "new", "new world page opens")
	await press("Fresh Loft")
	check(main.look() == "loft+morning" and main.world.style.id == "loft+morning", "a room brings its light")
	await press("Notebook")
	await press("Your character")
	check(main.menu.page == "character", "the character page opens")
	var editor: Control = main.menu.find_child("Character", true, false)
	check(Rect2(Vector2.ZERO, main.menu.size).encloses(editor.get_global_rect()) and editor.size.x <= 860.0 and editor.size.y <= 560.0, "the editor fits (%s)" % editor.size)
	await press("Next hair")
	await press("Next hat")
	await press("Berry")
	var dressed: Dictionary = main.sim.character
	check(dressed.hair != "messy" and dressed.hat != "none" and dressed.hat_color == "berry" and editor.look == dressed, "picked clothes reach the room")
	await press("Surprise me")
	check(main.sim.character != dressed and Looks.clean(main.sim.character) == main.sim.character, "surprise me finds another valid look")
	editor._pick("hat", "none")
	editor._pick("hat", "crown")
	check(editor._shown.hat == "crown" and main.sim.character.hat == "none" and "locked" in editor._hint.text, "a locked hat can be tried on, not kept")
	editor._pick("top", "tshirt")
	check(editor._shown.hat == "none" and main.sim.character.top == "tshirt", "picking something else puts it back")
	main._open_wardrobe(["number_one"])
	editor._pick("hat", "crown")
	check(main.sim.character.hat == "crown", "with the award it is yours")
	editor._pick("hat", "none")
	await key(KEY_ESCAPE)
	check(main.menu.page == "new", "back from the character to the new world")
	dressed = main.sim.character
	await press("Your pet")
	var choice: Control = main.menu.find_child("Pet", true, false)
	check(choice != null and Rect2(Vector2.ZERO, main.menu.size).encloses(choice.get_global_rect()), "the pet page opens and fits")
	await press("Dog", choice)
	await press("Shiba", choice)
	check(main.sim.world.pet == {"kind": "dog", "coat": "shiba"} and main.world._cat.kind == "dog", "a dog lives here now")
	await press("Surprise me", choice)
	check(main.sim.world.pet != {"kind": "dog", "coat": "shiba"} and main.world._cat.kind == main.sim.world.pet.kind, "or something else")
	await press("Cat", choice)
	await key(KEY_ESCAPE)
	check(main.menu.page == "new" and main.world._cat.kind == "cat", "back to the new world with a cat")
	await press("Another name")
	check(main.sim.world.name != "My homelab" and main.sim.world.design == "notebook", "name and interface are picked")
	await press("Warm Study")
	await press("Floating Cards")
	await press("Move in")
	var sim: Sim = main.sim
	check(sim.character == dressed, "the character moves in")
	sim.rng.seed = 7
	main.set_speed(0)
	check(main.playing and not main.menu.visible, "game starts")
	await frames(40)
	check(main.hud._dock_buttons.shop.button.visible and not main.hud._dock_buttons.services.button.visible and not main.hud._dock_buttons.offers.button.visible, "a new game starts with one button")
	await press("Shop")
	await press("Boxes (")
	await press("Place")
	check(main.world.mode == "device" and main.world._slots.size() == 3, "laptop placement offers three desk spots")
	await click(slot_on_screen(1))
	check(sim.devices.size() == 1, "clicking a spot places the laptop")
	check_sound("ui_open", "opening a panel is heard")
	check_sound("place_device", "placing is heard")
	await press("Place")
	await click(slot_on_screen(0))
	check(sim.devices.size() == 2, "external drive placed")
	check(main.hud._dock_buttons.services.button.visible, "a placed computer opens the services")
	await press("Services")
	await press("Launch one more unit")
	check(sim.units.get("personal_sites", 0) == 1, "service launched")
	main.set_speed(3)
	await key(KEY_SPACE)
	check(main.speed == 0, "space pauses")
	sim.advance(30.0)
	await frames(3)
	check(sim.goal_index >= 3, "first goals completed")
	check(heard.has("goal") or heard.has("achievement"), "progress is heard")
	check(main.audio._seen.hum > 0.0, "running hardware hums")
	hush()
	open_all(sim)
	await frames(3)
	check(main.hud._dock_buttons.values().all(func(b): return b.button.visible), "the rest opens up later")
	await press("Offers")
	await press("Take it for $")
	check(sim.jobs.size() == 1, "gig accepted")
	check_sound("ui_click", "buttons click")
	sim.money = 900.0
	await press("Shop")
	await press("Racks")
	await press("$95")
	check(main.world.mode == "furniture", "buying a shelf starts placement")
	check_sound("buy", "buying is heard")
	hush()
	var w: Node = main.world
	await click(on_screen(Vector3(1.5, 0, 2.5)))
	check(sim.furniture.size() == 2, "shelf placed on the floor")
	check_sound("place_furniture", "furniture is heard")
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
	check_sound("problem", "a problem is heard")
	await press("Pay $", main.hud._alerts)
	check(sim.incidents.is_empty(), "paying from the alert card fixes it")
	check_sound("fixed", "a repair is heard")
	hush()
	sim.start_incident("breaker")
	await frames(3)
	check(heard.has("power_down") and not heard.has("problem") and main.audio._seen.hum == 0.0, "the lab goes dark and quiet")
	sim.end_incident(sim.incidents[0].uid, true)
	await frames(3)
	check(heard.has("power_up") and not heard.has("fixed"), "the lab comes back")
	var xp: float = sim.path_xp.hosting
	sim.path_xp.hosting = 250.0
	main.hud.open_tab("services")
	await frames(3)
	await press("Lean Code")
	check(sim.picked_specialties("hosting").size() == 1, "a specialty can be picked in the panel")
	sim.path_xp.hosting = xp
	var cat: Node = main.world._cat
	var pets: int = sim.stats.pets
	w.select("", 0)
	while main.hud.tab_open(): main.hud.close_tab()
	await create_timer(1.0).timeout
	await click(on_screen(cat.global_position + Vector3(0, 0.12, 0)))
	check(sim.stats.pets == pets + 1 and w.selection.uid == 0, "the cat can be petted")
	check_sound("cat", "the cat answers")
	main.audio._horn_left = 0.05
	await create_timer(0.2).timeout
	check(heard.has("horn") and main.audio._horn_left > 400.0, "a car horn now and then")
	for n in 80: main.audio._step_outside(0.1)
	var outside: Dictionary = main.audio._outside
	check(outside.size() == 4 and outside.values().any(func(p): return p.playing) and not outside.city.playing, "the garden is heard, and no traffic")
	var room := sim.room
	sim.room = 3
	for n in 80: main.audio._step_outside(0.1)
	check(outside.city.playing and not outside.birds.playing and not outside.crickets.playing, "in the office it is the city")
	sim.room = room
	cat._go(Vector3(1.5, 0, 3.5), Vector2i(1, 3), "sit")
	await create_timer(6.0).timeout
	check(cat.pose == "sit" and cat.position.distance_to(Vector3(1.5, 0, 3.5)) < 0.05, "the cat walks to a spot")
	var laptop: int = sim.devices.keys()[0]
	var trouble := sim.start_incident("cat", laptop)
	await create_timer(6.0).timeout
	check(cat.pose == "sit" and cat.position.y > 0.5, "the cat sits on the machine it turned off")
	sim.end_incident(trouble.uid, true)
	await _character(sim)
	# Decor: buy, place, use, move while in use, put away while in use.
	var savings: float = sim.money
	sim.money = 500.0
	await press("Shop")
	await press("Decor")
	await press("$45")
	check(w.mode == "furniture" and w.place_type == "beanbag", "buying a beanbag starts placement")
	w.cancel_placement()
	check(sim.place_furniture("beanbag", 1, 3, 0), "beanbag placed")
	await press("Shop")
	var people: Node = w.people
	var bag: Dictionary = sim.furniture[-1]
	var sit := func() -> bool:
		for use in people.uses.USES.beanbag:
			var plan: Dictionary = people.uses.use_plan(people.you, bag, use)
			if not plan.is_empty():
				people.you.start(plan)
				people.you.skip_walk()
				return true
		return false
	check(sit.call(), "the character can use the beanbag")
	await frames(10)
	check(sim.move_furniture(bag.uid, 2, 3, 0), "the beanbag can move while in use")
	await create_timer(1.5).timeout
	check(is_instance_valid(people.you) and people.you.plan.get("of", 0) != bag.uid or people.you.position.distance_to(Vector3(2.5, 0, 3.5)) < 1.6, "nobody keeps sitting in the air")
	sit.call()
	await frames(5)
	sim.store_furniture(bag.uid)
	sim.sell("beanbag")
	await create_timer(1.0).timeout
	check(people.you.plan.get("of", 0) != bag.uid, "putting it away ends the visit")
	await _art(sim)
	await _feel(sim)
	await _surfaces(sim)
	sim.money = savings
	for big in [1.15, 0.9, 1.0]:
		main.set_interface_size(big)
		await frames(6)
		var room_there: Rect2 = main.get_viewport().get_visible_rect()
		check(absf(room_there.size.x - 1600.0 / big) < 2.0, "interface size %s changes the space" % big)
		await press("Shop")
		check(room_there.encloses(main.hud._drawer.get_global_rect()), "the panel fits at size %s" % big)
		await press("Shop")
		var spot: Vector2 = on_screen(sim_spot(sim))
		check(w.pick(spot).uid != 0, "picking works at size %s" % big)
	for q in ["low", "medium", "high"]:
		main.set_quality(q)
		await frames(3)
	main.set_light("auto")
	var clock: float = sim.hours
	sim.hours = 24.0 * 6 + 1.0
	check(main.look() == "study+rain", "weather follows the day")
	main._change_weather()
	await create_timer(1.6).timeout
	check(main.world.style.id == "study+rain" and main.audio.raining, "weather change reaches the room and the sound")
	sim.hours = clock
	main.set_look("study+golden")
	for id in ["os", "notebook", "slim", "cards"]:
		main.set_design(id)
		await frames(4)
		await press("Services")
		check(main.hud._open_tab == "services" and main.hud._drawer.is_visible_in_tree(), "tabs open in design: " + id)
		await press("Services")
		check(not main.hud.tab_open(), "tabs close in design: " + id)
	for id in ["den+rain", "loft+morning", "toybox+soft", "study+golden"]:
		main.set_look(id)
		await frames(4)
	check(main.world._nodes.size() == sim.furniture.size() + sim.devices.size(), "style switch rebuilds the lab")
	for tab in ["shop", "inventory", "services", "offers", "leasing", "jobs", "upgrades", "awards", "finance", "inspect"]:
		main.hud.open_tab(tab)
		await frames(3)
	main.hud.open_tab("upgrades")
	await frames(3)
	for part in ["Internet", "Improve", "Power"]:
		await press(part)
		check(main.hud._drawer.upgrade_filter == part, "upgrades show " + part.to_lower())
	# Own power, data sheets, parts, prices and loans from their panels.
	var cash: float = sim.money
	sim.money = 5000.0
	main.hud.open_tab("upgrades")
	main.hud._drawer.upgrade_filter = "Power"
	main.hud._drawer.rebuild()
	await frames(4)
	var limit: float = sim.power_max()
	check(main.hud._drawer.marks.has("power:panel"), "solar panels are for sale")
	main.hud._drawer.marks["power:panel"].pressed.emit()
	await frames(4)
	check(sim.own_power.get("panel", 0) == 1 and sim.power_max() > limit, "buying one raises the limit")
	sim.own_power.clear()
	main.hud.open_tab("shop")
	main.hud._drawer.shop_filter = "compute"
	main.hud._drawer.rebuild()
	await frames(4)
	await press("What is inside")
	check(main.hud._drawer.sheet_of == "laptop" and main.hud._drawer.find_children("*", "Label", true, false).any(func(l): return l.text == "8 GB DDR3"), "the data sheet opens in the shop")
	main.hud._drawer.sheet_of = ""
	w.select("device", sim.devices.keys()[0])
	main.hud.open_tab("inspect")
	await frames(4)
	check(main.hud._drawer.marks.has("part:laptop:ram"), "better parts are on the page of the machine")
	main.hud._drawer.marks["part:laptop:ram"].pressed.emit()
	await frames(4)
	check(sim.fitted.has("laptop:ram"), "and can be fitted there")
	sim.fitted.clear()
	sim.bench.forget()
	sim.layout_changed.emit()
	w.select("", 0)
	var hosted: float = sim.path_xp.hosting
	sim.path_xp.hosting = 300.0
	for n in 3: sim.critics.write()
	main.hud._drawer.path_filter = "hosting"
	main.hud.open_tab("services")
	await frames(4)
	await press("High")
	check(sim.pricing.hosting == 2, "prices can be set")
	sim.pricing.hosting = 1
	sim.path_xp.hosting = hosted
	var days: Array = sim.history.duplicate()
	sim.history = [50.0, 50.0, 50.0, 50.0, 50.0]
	sim.stats.total_earned += 300.0
	main.hud.open_tab("finance")
	await frames(4)
	main.hud._drawer.scroll.scroll_vertical = 2000
	await frames(4)
	await press("Get $")
	check(not sim.loan.is_empty(), "the bank lends money")
	await frames(6)
	check(find_button("Pay it all now") != null, "and shows how to pay it back")
	sim.loan = {}
	sim.history = days
	sim.stats.total_earned -= 300.0
	sim.money = cash
	main.hud.close_tab()
	sim.story._ask("heat_wave")
	await frames(3)
	check(main.hud.card.is_open(), "story event opens a card")
	check_sound("story", "a story event is heard")
	main.set_look("den+rain")
	await frames(3)
	check(main.hud.card.is_open(), "event card survives a style change")
	sim.room = 2
	check(main.hud.card._scaled("Pay $1,200 or $60.") == "Pay $6,000 or $300.", "event prices grow with the room")
	sim.room = 0
	await create_timer(0.5).timeout     # The first moment takes no clicks.
	await press("Open a window")
	await press("Continue", main.hud.card)
	check(not main.hud.card.is_open() and sim.story.factor("cooling") < 1.0, "choice applies and the card closes")
	sim.money = 5000.0
	sim.move_room()
	await frames(5)
	check(w._room_id == "garage", "garage builds")
	check_sound("room_move", "moving is heard")
	await key(KEY_ESCAPE)
	check(main.menu.visible, "escape opens the menu")
	await settings_page()
	await press("Continue")
	check(main.playing, "continue resumes")
	await _city(sim)
	await _edge_cases(sim)
	await _guide()
	await new_world()
	await frames(3)
	hush()
	sim.message.emit("From the old game", "bad")
	await frames(3)
	check(heard.is_empty(), "the old game is silent")
	main.sim.message.emit("From the new game", "bad")
	await frames(3)
	check_sound("error", "the new game is heard")
	await _late_rooms(main.sim)
	await _gamepad()
	main.queue_free()
	# The sound server needs a moment to let go of the files.
	await create_timer(0.3).timeout
	print("UI smoke test: %s" % ("all good" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)

## Lets the people live for a while without waiting. Returns false when someone stands inside something.
func live(seconds: float) -> bool:
	var people: Node = main.world.people
	var fine := true
	for n in int(seconds / 0.05):
		people._process(0.05)
		for p in people.everyone():
			p._process(0.05)
			var on_floor: bool = people.is_open(Vector2i(floori(p.position.x), floori(p.position.z)))
			if p.visible and p._hop.is_empty() and not p.plan.has("seat") and p._exit.is_empty() and not on_floor: fine = false
	return fine

## Walls and floors: hold one up, buy it, go back, and close the shop while something is held up.
func _surfaces(sim: Sim) -> void:
	var w: Node = main.world
	var wall: ShaderMaterial = w.kit.skin.wall
	var cat: Node = w._cat
	var before := [w.yaw_target, w.dist_target, w.people.you.get_instance_id(), w._nodes.size(), w._room_root.get_instance_id()]
	var plain: int = wall.get_shader_parameter("kind")
	sim.money = 1000.0
	await create_timer(0.4).timeout
	if not main.hud.tab_open(): await press("Shop")
	if main.hud._drawer.shop_filter != "decor": await press("Decor")
	await press("Walls")
	var drawer: Node = main.hud._drawer
	var price: Button = drawer.marks["buy:midnight"]
	drawer.scroll.ensure_control_visible(price)
	await frames(3)
	var over := InputEventMouseMotion.new()
	over.position = price.get_global_rect().get_center() - Vector2(0, 90)
	over.global_position = over.position
	# A new cursor sends a move of its own, which has no real mouse behind it here. So move twice.
	for n in 2:
		root.push_input(over, true)
		await create_timer(0.4).timeout
	await frames(2)
	check(wall.get_shader_parameter("kind") == 30 and sim.painter.used("wall") == "", "a wallpaper is held up against the wall")
	over.position = Vector2(700, 60)
	over.global_position = over.position
	root.push_input(over, true)
	await create_timer(0.7).timeout
	await frames(2)
	check(wall.get_shader_parameter("kind") == plain, "and goes away with the mouse")
	await press("$45")
	check(sim.painter.used("wall") == "midnight" and sim.money == 955.0 and wall.get_shader_parameter("kind") == 30, "one click buys it and puts it up")
	await press("Floors")
	await press("$60")
	check(sim.painter.used("floor") == "oak" and w.kit.skin.floor.get_shader_parameter("kind") == 50, "a floor, too")
	await press("Use")
	check(sim.painter.used("floor") == "", "the first floor is still there")
	w.try_on("floor", "lawn")
	main.hud.close_tab()
	await create_timer(0.8).timeout
	await frames(2)
	check(w.kit.skin.floor.get_shader_parameter("kind") < 30, "nothing stays when the shop closes")
	check(before == [w.yaw_target, w.dist_target, w.people.you.get_instance_id(), w._nodes.size(), w._room_root.get_instance_id()] and w._cat == cat, "camera, people and furniture stay as they are")
	main.hud._drawer.decor_filter = "furniture"

## Pictures: buy, hang, select, move, look at, put away. And the gallery.
func _art(sim: Sim) -> void:
	var w: Node = main.world
	sim.money = 5000.0
	w.yaw_target = PI / 4
	w.yaw = PI / 4
	w._look_at_room()
	await frames(20)
	await press("Shop")
	if main.hud._drawer.shop_filter != "decor": await press("Decor")
	await press("Art")
	# A neon sign. The keys that are shortcuts elsewhere are letters here.
	var words: LineEdit = main.hud._drawer.marks["neon words"]
	await click(words.get_global_rect().get_center())
	check(words.has_focus(), "the words can be typed")
	for c in "MIB":
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(c)
		e.unicode = c.unicode_at(0)
		e.pressed = true
		root.push_input(e, true)
		await frames(1)
	check(words.text == "MIB" and main.hud._open_tab == "shop", "letters land in the sign and open nothing")
	await click(main.hud._drawer.marks["neon"].get_global_rect().get_center())
	check(w.mode == "furniture" and load("res://src/core/content.gd").item(w.place_type).words == "MIB" and sim.money == 4880.0, "the sign is in the hand")
	check(root.gui_get_focus_owner() == null, "and the keyboard is free again")
	var made: String = w.place_type
	w.cancel_placement()
	sim.inventory.erase(made)
	sim.money = 5000.0
	await frames(3)
	await press("$60")
	check(w.mode == "furniture" and w.place_type.begins_with("art:"), "buying a painting puts it into the hand")
	main.hud.close_tab()
	await create_timer(0.7).timeout
	var wall: Transform3D = w._wall("x0").node.transform
	var info: Dictionary = load("res://src/core/content.gd").item(w.place_type)
	await click(on_screen(wall * Vector3(-1.2, 1.2, 0)))
	check(sim.art.is_empty(), "the door is no place for a painting")
	var free := Vector2.INF
	for x in range(-18, 19):
		for y in [1.4, 1.6]:
			if free == Vector2.INF and sim.can_hang(w.place_type, "x0", x * 0.1, y) and w._space("x0").room_for(x * 0.1, y, info.w, info.h) < INF: free = Vector2(x * 0.1, y)
	check(free != Vector2.INF, "there is a free place on the wall")
	await click(on_screen(wall * Vector3(free.x, free.y, 0)))
	check(sim.art.size() == 1 and w.mode == "", "the painting hangs")
	if sim.art.is_empty(): return
	check(absf(sim.art[0].along - free.x) < 0.11, "where the mouse was")
	await frames(20)
	check(w._art_nodes.size() == 1 and w._art_nodes[sim.art[0].uid].node.is_visible_in_tree(), "and can be seen")
	# A color for the desk. The mouse over a dot shows it, a click buys it.
	var desk: Dictionary = sim.furniture.filter(func(f): return f.type == "desk")[0]
	w.select("furniture", desk.uid)
	await create_timer(0.7).timeout
	var dot: Button = main.hud._drawer.marks["paint:mint"]
	main.hud._drawer.scroll.ensure_control_visible(dot)
	await frames(3)
	await move_mouse(Vector2(600, 400), dot.get_global_rect().get_center())
	await create_timer(0.4).timeout
	check(w._nodes[desk.uid].look[0] == "mint" and not desk.has("paint"), "the desk tries a color on")
	await click(dot.get_global_rect().get_center())
	await frames(4)
	check(not desk.has("paint") and sim.money > 0.0, "one click does not buy a color yet")
	var before := sim.money
	await click(main.hud._drawer.marks["paint:yes"].get_global_rect().get_center())
	check(desk.get("paint", "") == "mint" and sim.money < before, "the button with the price does")
	await move_mouse(Vector2(600, 400), Vector2(30, 500))
	await create_timer(0.8).timeout
	check(w._nodes[desk.uid].look[0] == "mint" and w._trying.is_empty(), "nothing is left of trying")
	sim.colors.put(desk.uid, "paint", "")
	w.select("art", sim.art[0].uid)
	await frames(4)
	check(find_button("Move") != null, "a painting has a page with details")
	var plan: Dictionary = w.people.uses.picture_plan(w.people.you, sim.art[0])
	if not plan.is_empty():
		w.people.you.start(plan)
		w.people.you.skip_walk()
	await frames(4)
	await press("Move")
	check(w.mode == "move" and not w._art_nodes[sim.art[0].uid].node.visible, "it comes off the wall to move")
	await key(KEY_ESCAPE)
	check(w.mode == "" and w._art_nodes[sim.art[0].uid].node.visible, "escape puts it back")
	w.select("art", sim.art[0].uid)
	await frames(4)
	await key(KEY_X)
	await frames(4)
	check(sim.art.is_empty() and w._art_nodes.is_empty(), "X puts it into the boxes")
	await press("Shop")
	if main.hud._drawer.shop_filter != "decor": await press("Decor")
	await press("Unique")
	await frames(12)
	var seen := str(sim.gallery)
	await press("Show others")
	check(str(sim.gallery) != seen, "the gallery brings other things")
	var piece: String = sim.gallery.filter(func(t): return t.begins_with("piece:"))[0]
	sim.money = 100000.0
	main.hud.buy(piece)
	check(w.mode == "furniture" and w.place_type == piece and not sim.gallery.has(piece), "a unique piece can be placed")
	await frames(6)
	w.cancel_placement()
	for t in sim.inventory.keys():
		if t.begins_with("piece:") or t.begins_with("art:"): sim.inventory.erase(t)
	sim.economy_changed.emit()
	await press("Furniture")
	await press("Shop")

func _character(sim: Sim) -> void:
	var w: Node = main.world
	var people: Node = w.people
	var you: Node = people.you
	check(you.visible and people.is_open(you.here()) and people.crew.is_empty(), "someone lives in the room")
	check(live(1.0), "and stands on free floor")

	# Walks somewhere, in time.
	for corner in [Vector2i(2, 3), Vector2i(4, 3)]:
		you.start({"act": "idle", "tile": corner, "at": people.middle(corner), "seconds": 60.0})
		live(9.0)
		check(you.position.distance_to(people.middle(corner)) < 0.05, "walks to %s" % corner)

	# A click gets a wave and a few words, and selects nothing.
	w.select("", 0)
	while main.hud.tab_open(): main.hud.close_tab()
	await click(on_screen(you.position + Vector3(0, 0.95, 0)))
	check(you._greet > 0.0 and w.selection.uid == 0, "waves when clicked")
	var bubbles: Array = main.hud.find_children("*", "Label", true, false).filter(func(l): return Array(l.text.split(" ")).size() > 1 and l.get_parent() is PanelContainer and l.get_parent().get_parent().get_script() == preload("res://src/ui/bubbles.gd"))
	check(bubbles.size() >= 1, "and says something: %s" % [bubbles.map(func(l): return l.text)])
	live(3.0)

	# Repairs: goes to the broken device, but nothing waits for it.
	var device: int = sim.devices.keys()[0]
	var i := sim.start_incident("crash", device)
	sim.diy_fix(i.uid)
	check(sim.jobs[0].kind == "fix", "a repair starts at once")
	live(12.0)
	check(you.act == "fix" and you.position.distance_to(w.device_top(device) * Vector3(1, 0, 1)) < 1.3 and you._held == "wrench", "goes to the broken device and works on it")
	sim.end_incident(i.uid, true)
	live(0.4)
	check(you.want != "fix" and (you.walking() or you.act != "fix"), "stops when it is fixed")
	i = sim.start_incident("flicker")
	live(3.0)
	check(you.want == "dark" and you._held == "torch", "takes a torch in the dark")
	sim.end_incident(i.uid, true)

	# New hardware gets a visit.
	var queue := sim.jobs
	sim.jobs = []
	people._news = device
	var admired := false
	for n in 60:
		live(0.25)
		admired = admired or you.act == "admire"
	check(admired and people._news == 0, "comes to see new hardware")
	sim.jobs = queue

	# Clothes change on the spot.
	var pieces: Array = you._meshes.map(func(m): return m.mesh)
	main.set_character({"hair": "bun", "bottom": "skirt", "extra": "backpack"})
	check(sim.character.hair == "bun" and sim.character.skin == Looks.default_look().skin and not pieces.has(you._meshes[0].mesh), "a new look shows at once")

	# Furniture that lands on someone: a quick step aside. A full room: waits outside.
	var had := sim.furniture.size()
	for tile in [Vector2i(3, 3), Vector2i(1, 2)]:
		you.start({"act": "idle", "tile": tile, "at": people.middle(tile), "seconds": 60.0})
		you.skip_walk()
		sim.inventory["shelf"] = 1
		check(sim.place_furniture("shelf", tile.x, tile.y, 0), "a shelf can be put where someone stands")
		check(live(2.0) and you.here() != tile, "and they step aside")
	for x in 5: for y in 4:
		sim.inventory["shelf"] = 1
		sim.place_furniture("shelf", x, y, 0)
	live(1.0)
	check(not you.visible, "nobody stands in a full room")
	sim.inventory.erase("shelf")
	for f in sim.furniture.slice(had): sim.store_furniture(f.uid)
	sim.inventory.erase("shelf")
	check(live(1.0) and you.visible, "and they come back when there is space")
	check(live(240.0), "four minutes of everyday life, always on free floor")

	# New light keeps the place, another room does not, and employees come to the office.
	var at: Vector3 = you.position
	main.set_look("den+rain")
	check(w.people.you == you and you.position == at and not you._meshes.is_empty(), "stays put when the light changes")
	main.set_look("study+golden")
	var home := [sim.room, sim.staff.duplicate()]
	sim.staff = {"technician": true, "sales": true, "night_crew": true}
	for stage in [3, 5]:
		sim.room = stage
		sim.layout_changed.emit()
		await frames(2)
		live(1.2)
		check(people.crew.size() == 4 and people.crew.all(func(p): return p.visible and p.job != ""), "four employees at most in room %d" % stage)
		var mate: Node = people.crew[0]
		for p in people.crew:
			p.start({"act": "idle", "seconds": 5.0})
			p.skip_walk()
		var chat: Dictionary = people.plan(you, "chat")
		check(chat.get("with") in people.crew, "there is somebody to talk to in room %d" % stage)
		mate = chat.get("with", mate)
		you.start(chat)
		you.skip_walk()
		check(you.act == "chat" and mate.act == "chat" and you.position.distance_to(mate.position) < 0.9, "both of them talk")
		check(live(3.0), "and nobody stands on something while they do")
		sim.start_incident("fiber_cut")
		sim._step_staff(0.25)
		check(live(60.0), "everybody finds a way in room %d" % stage)
		check(people.crew.any(func(p): return p.want == "fix") and people.crew.filter(func(p): return p.want == "fix").size() == sim.staff_jobs.size(), "an employee does the repair")
		while not sim.incidents.is_empty(): sim.end_incident(sim.incidents[0].uid, true)
	sim.room = home[0]
	sim.staff = home[1]
	sim.layout_changed.emit()
	await frames(2)
	live(1.2)
	check(people.crew.is_empty() and live(5.0), "back in the bedroom, alone")
	for id in ["floor", "sweep", "call", "eat", "workout", "selfie"]:
		var idea: Dictionary = people.plan(you, id)
		if id == "selfie" and idea.is_empty(): continue       # No rack yet.
		if idea.is_empty(): idea = {"act": id}                # No room for it.
		you.start(idea)
		you.skip_walk()
		check(you.act == id and live(2.0), "the character can do this: " + id)
	check(people.plan(you, "chat").is_empty(), "nobody talks to themselves")
	# Visitors come in one by one, look around and leave again.
	w.controls = true
	sim.story.apply({"guests": {"kind": "class", "count": 3, "hours": 12}}, "")
	for turn in 4:
		people._call_guests()
		live(1.2)
	check(people.guests.size() == 3 and people.everyone().size() == 4, "three visitors in the bedroom")
	check(people.guests.values().any(func(g): return g.who.scale.x < 0.9), "children are small")
	check(live(30.0), "visitors stay on free floor")
	sim.story.state.guests.clear()
	for g in people.guests.values(): g.since -= 100.0
	people._call_guests()
	check(people.guests.values().all(func(g): return g.who.leaving), "they notice that it is late")
	live(14.0)
	for g in people.guests.values(): g.since -= 100.0
	people._call_guests()
	await frames(2)
	check(people.guests.is_empty() and people.everyone().size() == 1, "and go home")
	sleep_check()
	every_room()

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

	await key(KEY_H)
	check(not hud.visible, "H hides the interface")
	await key(KEY_ESCAPE)
	check(hud.visible and not main.menu.visible, "escape brings it back")

	# Changing the look from the pause menu keeps the world.
	await key(KEY_ESCAPE)
	await press("Room and look")
	await press("Clay Toybox")
	check(main.sim == sim and main.look() == "toybox+soft", "the look changes in a running world")
	await press("Warm Study")
	await key(KEY_ESCAPE)
	check(main.menu.page == "main" and main.menu.visible, "escape goes back one page")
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

	# The right button turns the camera, a click with it still lets go of the selection.
	hud.close_tab()
	await frames(30)
	var spot := Vector2(700, 480)
	w.select("furniture", sim.furniture[0].uid)
	yaw = w.yaw_target
	var tilt: float = w.pitch_target
	await hold(spot, true, MOUSE_BUTTON_RIGHT)
	for n in 6: await move_mouse(spot + Vector2(20 * n, 10 * n), spot + Vector2(20 * n + 20, 10 * n + 10), MOUSE_BUTTON_MASK_RIGHT)
	await hold(spot + Vector2(120, 60), false, MOUSE_BUTTON_RIGHT)
	check(absf(w.yaw_target - yaw) > 0.5 and w.pitch_target > tilt + 0.1 and w.selection.uid != 0, "dragging with the right button turns the camera and nothing else")
	await click(spot, MOUSE_BUTTON_RIGHT)
	check(w.selection.uid == 0, "a right click still lets go")
	yaw = w.yaw_target
	await create_timer(0.7).timeout     # The panel slides out first.
	var round_button := find_button("Hold to look around")
	await move_mouse(spot, round_button.get_global_rect().get_center())
	await hold(round_button.get_global_rect().get_center(), true)
	await create_timer(0.5).timeout
	await hold(round_button.get_global_rect().get_center(), false)
	check(absf(w.yaw_target - yaw) > 0.3 and w.spin == 0.0, "the buttons on screen turn it too (%.2f, %s)" % [w.yaw_target - yaw, round_button.get_global_rect()])
	w.yaw_target = PI / 4
	w.pitch_target = 0.62
	hud.open_tab("services")
	await frames(3)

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
	var lit := "furniture|%d" % sim.furniture[-1].uid
	check(w.glow.lights(lit), "hovering lights up the shelf")
	sim.store_furniture(sim.furniture[-1].uid)
	await frames(3)
	check(not w.glow.lights(lit), "the light goes away with the shelf")

	# The placement help survives an art style switch.
	sim.inventory["fan"] = 1
	w.start_placement("fan")
	main.set_look("den+rain")
	await frames(3)
	check(hud._place_bar.visible, "placement help stays after a style switch")
	w.cancel_placement()
	main.set_look("study+golden")

	# An expired offer leaves the list right away.
	sim.lease_offers = [{"uid": 9001, "who": "Test", "need": "x", "cores": 1, "tb": 0, "gpu": 0, "mbps": 1, "pay": 5.0, "days_total": 3, "expires": sim.hours + 1.0, "level": 1}]
	hud.open_tab("leasing")
	check(hud._open_tab == "offers", "leases are found under offers")
	sim.advance(2.0)
	await frames(3)
	check(not sim.lease_offers.any(func(o): return o.uid == 9001), "expired offers are removed on time")

	# Four problems still fit on the screen, in every style.
	sim.incidents.clear()
	for t in ["crash", "isp", "attack", "bad_update"]: sim.start_incident(t)
	for id in ["study+golden", "den+rain", "loft+morning", "toybox+soft"]:
		main.set_look(id)
		await frames(8)
		var last: Control = hud._alerts.get_child(-1)
		check(hud._alerts.get_child_count() == 4 and last.get_global_rect().end.y <= 890.0, "four problems fit on screen: %s (%d)" % [id, last.get_global_rect().end.y])
	while not sim.incidents.is_empty(): sim.end_incident(sim.incidents[0].uid, true)

	# With enough employees, problems turn into one quiet card.
	var team := sim.staff.duplicate()
	sim.staff = {"night_crew": true}
	await frames(2)
	hush()
	sim.start_incident("crash")
	sim.start_incident("bad_update")
	await frames(4)
	check(hud._alerts.get_child_count() == 1 and not sim.needs_you() and not heard.has("problem"), "the team has it: one card, no alarm")
	sim.staff.clear()
	sim.staff_jobs.clear()
	sim.start_incident("attack")
	await frames(4)
	check(hud._alerts.get_child_count() == 3 and heard.has("problem"), "without the team, every problem gets its card back")
	while not sim.incidents.is_empty(): sim.end_incident(sim.incidents[0].uid, true)
	sim.staff = team

	# Every window shape: panels stay on screen, and the 3D picture has as many pixels as the window.
	main.set_look("study+golden")
	for shape in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 768), Vector2i(1600, 900)]:
		root.size = shape
		hud.open_tab("shop")
		await frames(6)
		var all := root.get_visible_rect()
		check(all.encloses(hud._drawer.get_global_rect()) and w.view.size == shape and w.to_screen(w.to_view(Vector2(40, 50))).is_equal_approx(Vector2(40, 50)), "window %s fits, view %s" % [shape, w.view.size])

	# Retro draws at a third of the size; picking must still hit.
	main.set_look("toybox+soft")
	hud.close_tab()
	await frames(60)
	await click(on_screen(Vector3(1.0, 0.72, 0.9)))
	check(w.selection.kind != "", "picking works in the clay room")
	main.set_look("study+golden")
	hud.close_tab()

	# Nothing piles up when styles and games change.
	await frames(10)
	var before := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for n in 3:
		for id in ["den+rain", "loft+morning", "toybox+soft", "study+golden"]:
			main.set_look(id)
			await frames(2)
	await frames(10)
	var grown := Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - before
	check(grown < 40, "no nodes pile up over style switches (%d)" % grown)
	await new_world()
	await frames(10)
	before = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for n in 5:
		await new_world()
		await frames(5)
	grown = Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - before
	check(absf(grown) < 40, "no nodes pile up over new games (%d)" % grown)
	grown = Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	check(absf(grown) < 200, "no objects pile up over new games (%d)" % grown)


## Things show with light, a pointer and a sound that they can be used, in the room and on the map.
func _feel(sim: Sim) -> void:
	var w: Node = main.world
	main.hud.close_tab()
	w.select("", 0)
	w._look_at_room()
	var cat: Node3D = w._cat
	cat._path.clear()
	cat.position = Vector3(2.5, 0, 3.5)
	cat._wait = 60.0
	await frames(60)
	hush()
	var laptop: int = sim.devices.keys()[0]
	var node: Node3D = w._nodes[laptop].node
	var rest: Transform3D = node.transform
	var box: Array = w._bounds("device", laptop)
	var at := on_screen(box[0] * (box[1] as AABB).get_center())
	await move_mouse(Vector2.ZERO, at)
	await frames(20)
	check(w.hovered.uid == laptop and w.glow.lights("device|%d" % laptop) and node.transform != rest, "a machine lights up and moves under the mouse")
	check(w.cursor == Input.CURSOR_POINTING_HAND, "the mouse is a hand there")
	check_sound("ui_hover", "and there is a quiet tick")
	await click(at)
	check(w.selection.uid == laptop and w.glow.lights("device|%d" % laptop), "the selected one keeps its light")
	w.select("", 0)
	await move_mouse(at, Vector2(800, 6))
	await create_timer(1.0).timeout
	check(w.cursor == Input.CURSOR_ARROW and node.transform.is_equal_approx(rest) and w.glow._halos.is_empty(), "everything is back in place afterwards")
	# The cat and people.
	await move_mouse(Vector2.ZERO, on_screen(cat.global_position + Vector3(0, 0.12, 0)))
	check(w.hovered.kind == "cat" and w.cursor == Input.CURSOR_POINTING_HAND and cat._noticed > 0.0, "the cat notices the mouse")
	# Turning the camera is no click.
	var bare := on_screen(Vector3(3.5, 0, 3.9))
	w.select("device", laptop)
	await hold(bare, true, MOUSE_BUTTON_RIGHT)
	await move_mouse(bare, bare + Vector2(40, 0), MOUSE_BUTTON_MASK_RIGHT)
	check(w.cursor == Input.CURSOR_DRAG and w.hovered.uid == 0, "a grabbing hand turns the camera")
	await hold(bare + Vector2(40, 0), false, MOUSE_BUTTON_RIGHT)
	await frames(2)
	check(w.cursor != Input.CURSOR_DRAG and w.selection.uid == laptop, "and lets go again")
	w.select("", 0)
	main.hud.close_tab()
	await frames(60)
	# Placing.
	sim.inventory["fan"] = 1
	w.start_placement("fan")
	var free := Vector3.INF
	for x in 5: for y in 4: if sim.can_place("fan", x, y, 0): free = Vector3(x + 0.5, 0, y + 0.5)
	await move_mouse(Vector2.ZERO, on_screen(free))
	check(w.cursor == Input.CURSOR_MOVE and w.glow.lights("held"), "where it fits, the mouse moves it")
	await move_mouse(Vector2.ZERO, on_screen(Vector3(sim.furniture[0].x + 0.5, 0, sim.furniture[0].y + 0.5)))
	check(w.cursor == Input.CURSOR_FORBIDDEN, "and says no where it does not")
	w.cancel_placement()
	sim.inventory.erase("fan")
	await frames(3)
	check(not w.glow.lights("held"), "nothing is held any more")
	# The map: a place jumps up, and the button that opened it leads back.
	var button: Rect2 = main.hud._dock_buttons.map.button.get_global_rect()
	await click(button.get_center())
	var map: Node = main.moving.map
	map._look(1000.0)
	await move_mouse(Vector2.ZERO, map.stage.on_screen(map.city.spot("warehouse") + Vector3(0, 0.6, 0)))
	for n in 5: map._process(0.03)
	check(map._over == "warehouse" and map._springs.warehouse[0] > 0.1 and map.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "a place on the map jumps up under the mouse")
	await click(button.get_center())
	check(main.moving.map == null and w.visible, "a second click at the same spot closes the map")
	await key(KEY_M)
	map = main.moving.map
	map.pick("warehouse")
	await click(Vector2(map._area.end.x - 300, map._area.end.y - 40), MOUSE_BUTTON_RIGHT)
	check(main.moving.map == map and map.picked == "", "the right button puts the card away first")
	await click(Vector2(map._area.end.x - 300, map._area.end.y - 40), MOUSE_BUTTON_RIGHT)
	check(main.moving.map == map, "and never closes the map")
	# The wheel zooms toward the mouse, a held button moves the map.
	var place: Vector3 = map.city.spot("warehouse")
	var there: Vector2 = map.stage.on_screen(place)
	await wheel(there, 6, MOUSE_BUTTON_WHEEL_UP)
	for n in 60: map._process(0.05)
	check(map._zoom > 1.8 and map.stage.on_screen(place).distance_to(there) < 12.0, "zooming in keeps the place under the mouse")
	await drag(there, there + Vector2(-90, 0))
	for n in 60: map._process(0.05)
	check(map.stage.on_screen(place).x < there.x - 40.0 and map.picked == "", "dragging moves the map and picks nothing")
	await wheel(there, 12)
	for n in 60: map._process(0.05)
	check(is_equal_approx(map._zoom, 1.0), "and out again to the whole city: %.2f" % map._zoom)
	await key(KEY_1)
	check(main.moving.map == null and main.hud._open_tab == "shop", "a number key leaves the map for that panel")
	await key(KEY_1)
	check(main.hud._open_tab == "", "and closes it again")
	await key(KEY_5)
	check(main.moving.map != null and not main.hud._news.has("map"), "five is the map, and its dot is gone")
	await key(KEY_ESCAPE)
	check(main.moving.map == null, "Escape closes the map")
	await _own_things(sim)

## What came with the room can be moved and put away with the mouse.
func _own_things(sim: Sim) -> void:
	var w: Node = main.world
	var b: RefCounted = w.builtin
	for f in sim.furniture.duplicate(): if f.type != "desk": sim.store_furniture(f.uid)
	w.focus_selection()
	await create_timer(1.2).timeout
	var bed: int = b.number("bed")
	await click(on_screen(Vector3(4.3, 0.55, 2.4)))
	check(w.selection.kind == "fixture" and w.selection.uid == bed and find_button("Put away") != null, "a click on the bed selects it")
	await calm_click(main.hud._drawer.marks["own:move"])
	check(w.mode == "move" and not b.list[bed].node.visible, "the bed is in the hand")
	check(main.pad._start_spot().distance_to(Vector3(4, 0, 1.5)) < 0.2, "a gamepad starts where it stood")
	await click(on_screen(Vector3(2.0, 0, 3.0)))
	check(w.mode == "" and sim.builtin.spot("bed")[0] == 1 and b.list[bed].node.visible, "and stands somewhere else")
	check(is_equal_approx(b.bounds(bed)[0].origin.x, -2.0), "the model went along")
	w.select("fixture", bed)
	await frames(3)
	await key(KEY_X)
	check(sim.builtin.gone("bed") and not b.list[bed].node.visible and w.selection.uid == 0, "X puts it away")
	check(w.people.bed().is_empty(), "nobody sleeps in a bed that is gone")
	main.hud._drawer.shop_filter = "boxes"
	main.hud.open_tab("shop")
	await calm_click(main.hud._drawer.marks["back:%d" % bed])
	check(not sim.builtin.gone("bed") and sim.builtin.spot("bed")[0] == 1, "Place brings it back to its last spot")
	var picture := 0
	for uid in b.list: if b.on_wall(uid) and b.list[uid].how == "wall": picture = uid
	var name: String = b.list[picture].id
	w.start_move(picture)
	var wall: Transform3D = w._wall("x0").node.transform
	var free := Vector2.INF
	for x in range(-19, 20):
		for y in [1.2, 1.5, 1.8]:
			var to: Dictionary = b.along_wall(picture, "x0", w._wall("x0").len, Vector2(x * 0.1, y))
			if free == Vector2.INF and b.fits_wall(picture, to) and not b.at_first(picture, to): free = Vector2(to.along, to.up)
	check(free != Vector2.INF, "there is another place for " + name)
	while main.hud.tab_open(): main.hud.close_tab()
	await create_timer(1.2).timeout
	await click(on_screen(wall * Vector3(free.x, free.y, 0)))
	check(w.mode == "" and sim.builtin.hung(name).get("wall", "") == "x0" and b.list[picture].node.get_parent().name == "Wall_x0", "it hangs there now")
	sim.fixtures.clear()
	sim.layout_changed.emit()
	check(b.list[picture].node.get_parent().name == ("Wall_" + b.list[picture].home), "without notes everything is back")
	# After a new design a picture may hang where something of the room is.
	var shelf: int = b.number("study/shelf")
	var spot: Dictionary = b.where(shelf)
	var kept := sim.art.duplicate()
	sim.art.append({"uid": sim.uid(), "type": "art:" + str(Sim.Makers.data().collection[0].id), "wall": spot.wall, "along": spot.along, "up": spot.up})
	sim.layout_changed.emit()
	check(b.away(shelf) and not b.list[shelf].node.visible and b.stored().any(func(s): return s[0] == shelf), "the picture stays, and the shelf waits in a box")
	sim.art = kept
	sim.layout_changed.emit()
	check(not b.away(shelf) and b.list[shelf].node.visible, "it comes back when the picture is gone")


## The city map in every design, buying a place on it, the ride there and the welcome.
func _city(sim: Sim) -> void:
	var w: Node = main.world
	var design: String = sim.world.design
	var before := [sim.room, sim.money, sim.furniture.duplicate(true), sim.goal_index]
	sim.story.state.next = 1.0e9
	for id in ["cards", "os", "notebook", "slim"]:
		main.set_design(id)
		sim.money = 100.0
		await frames(2)
		await key(KEY_M)
		var map: Node = main.moving.map
		check(map != null and not w.visible and not main.hud.visible, "M opens the map in " + id)
		var hour := sim.hours
		await frames(8)
		check(sim.hours == hour, "and the lab waits meanwhile")
		await key(KEY_M)
		check(main.moving.map == null and w.visible and main.hud.visible and w.controls, "M closes it again")
		await key(KEY_M)
		await key(KEY_ESCAPE)
		check(main.moving.map == null and main.playing and not main.menu.visible, "Esc closes the map, not the game")
		main.open_map()
		await frames(4)
		map = main.moving.map
		# Every place has a pin on the map, and a click on the building opens its card.
		for size in [Vector2i(1280, 720), Vector2i(3440, 1440), Vector2i(1600, 900)]:
			root.size = size
			await frames(6)
			map.pick("")
			map._look(1000.0)
			for n in 5: map._process(0.1)
			await frames(2)
			var screen := Rect2(Vector2.ZERO, map.size)
			check(map._pins.values().all(func(b): return screen.encloses(b.get_global_rect()) and b.modulate.a > 0.5), "every pin fits at %s in %s" % [size, id])
			var over := 0
			for a in map._pins.values():
				for b in map._pins.values(): over += int(a != b and a.get_global_rect().intersects(b.get_global_rect()))
			check(over == 0, "and no pin hides another")
			for place in map.city.places:
				map.pick(place)
				await frames(5)
				if not screen.encloses(map._card.get_global_rect()): check(false, "the card of the %s fits at %s in %s: %s" % [place, size, id, map._card.get_global_rect()])
			map.pick("")
			map._look(1000.0)
			await frames(3)
		await click(map.stage.on_screen(map.city.spot("warehouse") + Vector3(0, 0.6, 0)))
		check(map.picked == "warehouse" and find_button("Buy for", map) == null, "a click on a building opens its card")
		await click(Vector2(map._area.end.x - 300, map._area.end.y - 40))
		check(map.picked == "", "a click next to it puts the card away")
		map._look(1000.0)
		await frames(2)
		for n in 5: map._process(0.1)
		await click(map._pins["bedroom"].get_global_rect().get_center())
		check(map.picked == "bedroom", "and so does a click on its pin")
		await key(KEY_ESCAPE)
	main.set_design(design)
	await frames(3)
	# Buy, and ride there.
	sim.money = 25000.0
	hush()
	open_all(sim)
	await frames(3)
	await press("Map")
	var map: Node = main.moving.map
	check(map != null, "the button opens the map")
	map.pick("basement")
	await frames(4)
	await press("Buy for $20,000", map)
	check(sim.owned_room == 2 and sim.room == 1 and map.state("basement") == "ready", "the place is bought on the map")
	check_sound("cash", "buying a place is heard")
	await press("Travel there", map)
	var ride: Node = main.moving.ride
	check(ride != null and main.moving.map == null and sim.room == 1, "the ride starts")
	check_sound("ride", "the engine is heard")
	await create_timer(0.45).timeout
	await click(Vector2(700, 300))
	await frames(6)
	check(sim.room == 2 and w._room_id == "basement" and main.moving.welcome != null, "a click skips the ride and still arrives")
	check_sound("room_move", "arriving is heard")
	await create_timer(0.5).timeout
	await press("Start unpacking")
	await frames(3)
	check(not main.moving.busy() and w.controls and w.visible and main.hud.visible and w.side_shift == 0.0, "after the welcome the game goes on")
	# The whole ride without a click.
	sim.money = 1.0e6
	sim.buy_place()
	main.moving.travel(3)
	ride = main.moving.ride
	for n in 200:
		if main.moving.welcome != null: break
		ride._process(0.05)
		await frames(1)
	check(sim.room == 3 and w._room_id == "office" and main.moving.ride == null, "the ride ends at the new door")
	await create_timer(0.4).timeout
	await key(KEY_SPACE)
	check(not main.moving.busy() and main.playing, "any key closes the welcome")
	main.moving.travel(4)
	check(not main.moving.busy(), "no ride to a place that is not yours")
	await create_timer(1.2).timeout
	# Back to how it was, for the tests that follow.
	sim.room = before[0]
	sim.owned_room = 0
	sim.money = before[1]
	sim.furniture = before[2]
	sim.goal_index = before[3]
	sim.inventory.erase("desk")
	sim.layout_changed.emit()
	await frames(5)

## Moves all the way to the data center and buys racks in bulk there.
func _late_rooms(sim: Sim) -> void:
	var w: Node = main.world
	sim.money = 1.0e9
	sim.story.state.next = 1.0e9
	while not sim.next_room().is_empty():
		sim.move_room()
		await frames(3)
		check(w._room_id == sim.room_data().id and w._walls.size() == 4, "room builds: " + w._room_id)
		check(w.Cat.PERCHES.has(w._room_id), "the cat has a place in the " + w._room_id)
		var worlds: Array = w.view.find_children("Outside*", "Node3D", true, false).filter(func(n): return not n.is_queued_for_deletion())
		check(worlds.size() == 1 and worlds[0] == w.outside and w.outside.room_id == w._room_id, "the old surroundings are gone: " + w._room_id)
	sim.money = 1.0e9
	open_all(sim)
	await frames(60)
	await press("Shop")
	await press("Racks")
	await press("x5")
	await press("5 for $700,000")
	check(w.mode == "furniture" and sim.inventory.get("kit_compute", 0) == 5, "five ready-made racks bought at once")
	for x in 3:
		await click(on_screen(Vector3(6.5 + x, 0, 5.5)))
	check(sim.stat("racks") == 3 and sim.devices.size() == 12, "ready-made racks land with everything in them")
	await key(KEY_ESCAPE)
	await click(on_screen(Vector3(7.5, 1.0, 5.9)))
	check(w.selection.kind == "device", "a server inside the rack can be selected")
	await press("Upgrades")
	await press("Staff")
	await press("Hire for $9,000")
	check(sim.staff.has("technician") and find_button("Let go") != null, "hiring works from the panel")
	main.hud.open_tab("finance")
	await frames(5)
	sim.staff_jobs.clear()
	sim.start_incident("crash")
	sim.advance(0.5)
	main.hud.open_tab("jobs")
	await frames(5)
	check(sim.staff_jobs.size() == 1, "the technician starts on a problem")

## Every part of the interface that a new player gets to see later.
func open_all(sim: Sim) -> void:
	for id in Content.table("steps"):
		sim.opened[id] = true
		sim.step_opened.emit(id)

func new_world() -> void:
	main.begin_new_world()
	await frames(2)
	main.start_new_world()
	await frames(2)

## Every room can be built in every design, with its own colors.
func every_room() -> void:
	var seen := {}
	for design in main.Styles.ROOMS:
		var kit: RefCounted = main.world.Kit.new(main.Styles.by_id(design.id + "+golden"))
		for room in preload("res://src/core/content.gd").rooms():
			var built: Dictionary = main.world.Rooms.build(kit, room)
			var parts: int = built.root.find_children("*", "MeshInstance3D", true, false).size()
			check(parts >= 5 and built.walls.size() == 4, "%s in the design %s has walls and things (%d)" % [room.name, design.name, parts])
			var styled: Dictionary = main.world.Rooms.Styled.of(kit, room.id)
			seen["%s %s" % [room.id, styled.get("wall", design.id if room.id == "bedroom" else "plain")]] = true
			built.root.free()
	check(seen.size() == 24, "no two designs share a look")

## Goes to bed, gets up for work, and comes out on free floor.
func sleep_check() -> void:
	var you: Node = main.world.people.you
	main.world._cat.position = Vector3(0.5, 0, 3.5)      # Off the bed.
	var nap: Dictionary = main.world.people.plan(you, "sleep")
	check(not nap.is_empty(), "there is a bed to sleep in")
	if nap.is_empty(): return
	you.start(nap)
	you.skip_walk()
	for i in 200: you._process(0.02)
	check(you._lie >= 1.0 and you.rotation.x < -1.5, "the character lies in the bed")
	you.start({"act": "idle"})
	for i in 300: you._process(0.02)
	check(you._lie <= 0.0 and absf(you.rotation.x) < 0.01 and you.position.y < 0.01, "it gets up again")
	check(main.world.people.is_open(you.here()), "it stands on free floor after sleeping")

func settings_page() -> void:
	await press("Settings")
	var page: Control = main.menu.find_child("music", true, false).get_parent()
	for id in ["music", "effects", "ambience"]:
		var s: HSlider = page.find_child(id, false, false)
		var at := s.get_global_rect()
		await click(at.position + Vector2(at.size.x * 0.25, at.size.y / 2.0))
		check(absf(s.value - 0.25) < 0.04 and main.settings["volume_" + id] == s.value, "%s slider sets the volume" % id)
		var bus := AudioServer.get_bus_index(main.audio.BUSES[id])
		check(absf(AudioServer.get_bus_volume_linear(bus) - s.value * s.value) < 0.001, "%s slider reaches the mixer" % id)
		await click(at.position + Vector2(1, at.size.y / 2.0))
		check(AudioServer.is_bus_mute(bus), "%s slider can switch it off" % id)
	var window := Rect2(Vector2.ZERO, main.menu.size)
	var light: RefCounted = main.world.daylight
	light.jump(23.0, 1)
	check(light.night > 0.99, "it is dark at eleven")
	var sun: float = main.world._sun.light_energy
	light.jump(13.0, 1)
	check(light.night < 0.01 and main.world._sun.light_energy > sun, "it is bright at one")
	light.jump(23.0, 3)
	check(light.night > 0.6 and light.night < 0.8, "nights are milder at the fastest speed")
	main.set_nights(false)
	light.jump(23.0, 1)
	check(light.night < 0.01 and not main.settings.nights, "nights can be turned off")
	main.set_nights(true)
	await process_frame
	for page_id in ["settings", "look", "album", "main"]:
		for id in ["den+rain", "loft+morning", "toybox+soft", "study+golden"]:
			main.menu.open(page_id)
			main.set_look(id)
			await frames(3)
			var panel: Control = main.menu.get_child(1)
			check(main.menu.page == page_id and window.encloses(panel.get_global_rect()), "%s page fits the window in %s" % [page_id, id])
	await press("Settings")
	await key(KEY_ESCAPE)
	check(main.menu.visible and main.menu.page == "main", "escape leaves the settings page first")
	await press("Settings")
	await press("Back")
	check(find_button("Save and quit") != null, "back returns to the menu")

## Follows the arrow from an empty desk to the first lease, in every interface design. Nothing but the arrow is used.
func _guide() -> void:
	for design in ["cards", "os", "notebook", "slim"]:
		await new_world()
		main.set_design(design)
		main.set_speed(0)
		await frames(20)
		var sim: Sim = main.sim
		var hud: Node = main.hud
		sim.story.state.next = 1.0e9
		var clicks := 0
		var lost := 0
		while sim.goal_index < 6 and clicks < 40 and lost < 60:
			hud.guide._look = 0.0
			hud.guide._tip_wait = 0.0
			await frames(2)
			var r: Rect2 = hud.guide.target_rect()
			if not r.has_area():
				# Nothing to click: time passes and money comes in.
				lost += 1
				sim.money = maxf(sim.money, 600.0)
				sim.advance(1.0)
				continue
			if not root.get_visible_rect().encloses(r.grow(-6.0)):
				check(false, "the arrow stays on screen: %s %s" % [sim.current_goal().text, r])
				break
			await click(r.get_center())
			clicks += 1
			sim.advance(0.5)
			await create_timer(0.25).timeout
		check(sim.goal_index >= 6, "following the arrow gets through the first goals in %s (%d clicks, goal %d)" % [design, clicks, sim.goal_index])
		check(sim.tips.has("cores"), "the character explains things along the way")
	# It can be switched off, and nothing points any more.
	await new_world()
	await frames(20)
	check(main.hud.guide.on() and main.hud._goal_quiet.visible, "the pointer starts switched on")
	await press("Stop pointing")
	main.hud.guide._look = 0.0
	await frames(3)
	check(main.hud.guide.target == null and not main.hud._goal_quiet.visible, "and can be switched off")

	# Undo, and a second press for what cannot be undone.
	var sim: Sim = main.sim
	main.set_design("cards")
	main.set_speed(0)
	sim.inventory["nas"] = 2
	main.hud.open_tab("inventory")
	await frames(20)
	await press("Sell $230")
	check(sim.inventory.nas == 1, "selling works at once")
	await press("Undo")
	check(sim.inventory.nas == 2, "and undo brings it back")
	sim.room = 1
	sim.staff = {"helper": true}
	main.hud.open_tab("upgrades")
	await press("Staff")
	await press("Let go")
	check(sim.staff.has("helper"), "letting someone go asks first")
	await press("Sure?")
	check(sim.staff.is_empty(), "and then does it")
	sim.room = 0

	# Fast time slows down until a problem has an answer, unless the player insists.
	sim.inventory["laptop"] = 1
	setup_first(sim)
	main.set_speed(3)
	var i := sim.start_incident("crash")
	i.age = 1.0
	await frames(2)
	check(main._hold == "slow" and main.hud.speed == 1, "a problem slows fast time down")
	main.set_speed(3)
	await frames(2)
	check(main._hold == "", "picking a speed again overrules it")
	sim.end_incident(i.uid, true)
	await frames(2)
	i = sim.start_incident("crash")
	i.age = 1.0
	await frames(2)
	check(main._hold == "slow", "the next problem slows down again")
	sim.diy_fix(i.uid)
	await frames(2)
	check(main._hold == "" and main.hud.speed == 3, "and an answer brings the speed back")
	main.set_speed(0)
	main.hud.close_tab()

func setup_first(sim: Sim) -> void:
	sim.mount("laptop", sim.furniture[0].uid, 0)


# --- Gamepad --------------------------------------------------------------------------------------

func pad(button: JoyButton, device := 0) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		e.device = device
		root.push_input(e, true)
		await frames(1)
	await frames(5)

func stick(axis: JoyAxis, value: float, device := 0) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = device
	root.push_input(e, true)
	await frames(1)

func framed() -> String:
	return main.pad.spot.get("name", "")

## Moves the frame until it is on a button whose text starts like this.
func pad_to(text: String, way: JoyButton) -> bool:
	for n in 40:
		if framed().begins_with(text): return true
		await pad(way)
	check(false, "the frame reaches: " + text)
	return false

## A new game from the title to the settings, without mouse and keyboard.
func _gamepad() -> void:
	var p: Control = main.pad
	main.exit_to_title()
	await frames(3)
	check(not p.on and not p.visible, "nothing of the gamepad shows before it is used")
	await stick(JOY_AXIS_LEFT_X, 0.3)
	check(not p.on, "a worn stick does not hide the mouse")
	await stick(JOY_AXIS_LEFT_X, 0.0)
	await pad(JOY_BUTTON_A)
	check(p.on and p.visible and main.menu.page == "main" and framed() != "", "the first press shows the frame: " + framed())
	check(root.get_tree().get_nodes_in_group("number_keys").all(func(n): return not n.visible), "the number keys on the buttons are hidden now")
	await pad_to("New world", JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(main.menu.page == "new", "A opens the new world")
	await pad_to("Notebook", JOY_BUTTON_DPAD_DOWN)
	await pad_to("Slim Bar", JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(main.sim.world.design == "slim" and framed() == "Slim Bar", "the frame stays when the page is built again")
	await pad(JOY_BUTTON_DPAD_LEFT)
	await pad_to("Floating Cards", JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_A)
	await pad_to("Back", JOY_BUTTON_DPAD_DOWN)
	await pad_to("Move in", JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(main.playing, "A moves in")
	var sim: Sim = main.sim
	var w: Node = main.world
	sim.rng.seed = 7
	main.set_speed(1)
	await pad(JOY_BUTTON_DPAD_UP)
	check(main.speed == 2, "the D-pad makes time go faster")
	await pad(JOY_BUTTON_LEFT_STICK)
	check(main.speed == 0, "L3 pauses")

	# The shop, the laptop on the desk, and a shelf.
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.hud._open_tab == "shop" and framed() == "Place", "RB opens the shop, the frame is on " + framed())
	await pad(JOY_BUTTON_A)
	check(w.mode == "device" and w._hover_slot >= 0, "A picks up the laptop and a free spot is lit")
	hush()
	await pad(JOY_BUTTON_A)
	check(sim.devices.size() == 1 and w.mode == "", "A puts it down")
	check(heard.has("place_device"), "and the hand feels it")
	sim.money = 900.0
	for n in 8: if main.hud._drawer.shop_filter != "racks": await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(p.where == "panel:shop:racks", "RT goes through the parts of the shop")
	await pad_to("$95", JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(w.mode == "furniture" and w._ghost.visible and w._ghost_ok, "the shelf appears where it fits")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(w.place_rot == 1, "RB turns it")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(w.place_rot == 0, "LB turns it back")
	var before: Vector2i = w._ghost_tile
	for way in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT]: await pad(way)
	check(w._ghost_tile != before, "the D-pad moves it by tiles")
	for n in 6:
		if not w._ghost_ok: await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(sim.furniture.size() == 2 and w.mode == "", "A places the shelf")
	check(framed() == "$95", "the frame is back on the button in the shop: " + framed())

	# The pointer in the room: select, move, change your mind, look around.
	await pad(JOY_BUTTON_B)
	check(not main.hud.tab_open() and not p.ui, "B closes the shop")
	await create_timer(0.8).timeout
	var shelf: int = sim.furniture[-1].uid
	p.at = on_screen(w._nodes[shelf].node.global_position + Vector3(0, 0.6, 0))
	p._anchor = null
	await frames(4)
	check(w.hovered.uid == shelf, "the pointer finds the shelf")
	await pad(JOY_BUTTON_A)
	check(w.selection.uid == shelf and main.hud._open_tab == "inspect", "A selects it")
	await pad(JOY_BUTTON_Y)
	check(w.mode == "move", "Y picks it up")
	await pad(JOY_BUTTON_B)
	check(w.mode == "" and sim.furniture.size() == 2, "B puts it back")
	var lap: int = sim.devices.keys()[0]
	w.select("device", lap)
	await frames(6)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(p.ui and p.spot.node is Button, "the D-pad goes into the page of a machine")
	await pad(JOY_BUTTON_Y)
	check(w.mode == "device" and sim.devices.is_empty(), "Y lifts the laptop")
	await pad(JOY_BUTTON_B)
	check(sim.devices.size() == 1, "B puts it back on the desk")
	await pad(JOY_BUTTON_B)
	var yaw: float = w.yaw_target
	var far: float = w.dist_target
	var here: Vector2 = p.at
	await stick(JOY_AXIS_RIGHT_X, 1.0)
	await stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(6)
	check(w.yaw_target > yaw and w.dist_target < far, "the right stick spins, the trigger zooms")
	await stick(JOY_AXIS_RIGHT_X, 0.0)
	await stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await stick(JOY_AXIS_LEFT_X, 0.12, 1)
	await stick(JOY_AXIS_LEFT_X, 1.0)
	await frames(6)
	check(p.at.x > here.x or w.focus_target.distance_to(w.focus) > 0.01, "the left stick moves the pointer, and a second gamepad does not disturb it")
	await stick(JOY_AXIS_LEFT_X, 0.0)
	here = p.at
	p._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(not main.hud.tab_open(), "no effect while another window has the focus")
	p._notification(NOTIFICATION_APPLICATION_FOCUS_IN)

	# A problem, the city map, the menu and a setting.
	sim.start_incident("crash", sim.devices.keys()[0])
	await frames(6)
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(p.ui and main.hud._alerts.is_ancestor_of(p.spot.node), "the D-pad goes to the problem first")
	await pad_to("Pay $", JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(sim.incidents.is_empty() and not p.ui, "A pays for it, and the pointer is back")
	await pad(JOY_BUTTON_BACK)
	check(main.moving.map != null and p.where == "map" and p.spot.node == main.moving.map._pins[main.moving.map.suggested()], "Back opens the map on the next place")
	await pad(JOY_BUTTON_A)
	check(main.moving.map.picked != "", "A opens the card of a place")
	await pad(JOY_BUTTON_B)
	check(main.moving.map != null and main.moving.map.picked == "", "B closes the card first")
	await pad(JOY_BUTTON_B)
	check(main.moving.map == null and main.playing, "and then the map")
	await create_timer(0.3).timeout
	await pad(JOY_BUTTON_START)
	check(main.menu.visible and framed() == "Continue", "Start opens the menu on Continue")
	await pad_to("Album", JOY_BUTTON_DPAD_DOWN)
	await pad_to("Settings", JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(main.menu.page == "settings" and framed() == "music", "the settings start with the music")
	var loud: float = main.settings.volume_music
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.volume_music > loud, "right makes it louder")
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(main.settings.volume_music, loud), "left makes it quieter")
	for n in 12:
		if not (p.spot.node is Button and main.menu.find_child("music", true, false) and p.spot.node.get_parent().get_child(0) is Label and p.spot.node.get_parent().get_child(0).text == "Vibration"): await pad(JOY_BUTTON_DPAD_DOWN)
	await pad_to("Off", JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	check(main.settings.rumble == false and framed() == "Off", "vibration can be switched off")
	main.set_rumble(true)
	await frames(6)
	await pad(JOY_BUTTON_B)
	check(main.menu.page == "main" and framed() == "Settings", "B goes back to where you came from")
	await pad(JOY_BUTTON_START)
	check(main.playing, "Start continues the game")

	# A story card, and back to the mouse.
	sim.story._ask("heat_wave")
	await frames(6)
	await pad(JOY_BUTTON_A)
	check(main.hud.card._result == "", "a card takes no press in its first moment")
	await create_timer(0.5).timeout
	await pad(JOY_BUTTON_A)
	check(main.hud.card._result != "" and framed() == "Continue", "A picks an answer")
	await pad(JOY_BUTTON_A)
	check(not main.hud.card.is_open(), "and closes the card")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(p.visible and p.ui, "the frame shows again")
	await move_mouse(Vector2(600, 400), Vector2(660, 430))
	check(not p.on and not p.visible, "it is gone as soon as the mouse moves")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(p.on, "and comes back with the gamepad")
	await key(KEY_SPACE)
	check(not p.on, "a key sends it away too")
	main.hud.close_tab()
	await frames(3)

func pull(axis: JoyAxis) -> void:
	await stick(axis, 1.0)
	await frames(2)
	await stick(axis, 0.0)
	await frames(5)

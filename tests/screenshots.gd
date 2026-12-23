extends SceneTree
## Saves pictures of the running game. Run:
## godot --path . -s tests/screenshots.gd -- out=/tmp/shots styles=cozy,neon tab=shop,services stage=0 menu=0 settings=0

const Sim := preload("res://src/core/sim.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var args := {"out": "user://", "styles": "cozy", "tab": "", "stage": "1", "menu": "0", "name": "shot", "trouble": "0", "settings": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await process_frame
	var sim := Sim.new(5)
	main.start_session(sim, false)
	if int(args.stage) > 0:
		demo_lab(sim, int(args.stage))
	if args.menu == "0":
		main.resume()
	else:
		main.show_title()
	main.set_speed(0)
	if args.trouble == "1":
		sim.start_incident("crash")
		sim.start_incident("isp")
	main.menu.in_settings = args.settings == "1"
	if args.get("event", "") != "":
		sim.story.apply({"buff": {"kind": "power", "mult": 2.2, "days": 10}}, "Power prices jump")
		sim.story._ask(args.event)
	for look in args.styles.split(","):
		# "mood" or "mood:design"
		var style: String = look.replace(":", "_")
		main.settings.design = look.get_slice(":", 1) if ":" in look else "cards"
		main.set_style(look.get_slice(":", 0))
		for tab in args.tab.split(","):
			if tab != "":
				main.hud.open_tab(tab)
			main.world.side_shift = main.hud.view_shift() if tab != "" else (0.0 if args.menu == "0" else -2.2)
			main.world.focus = main.world.focus_target
			main.world.dist = main.world.dist_target
			for i in 26:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s%s.png" % [args.out, args.name, style, "_" + tab if tab != "" else ""])
	main.queue_free()
	await create_timer(0.3).timeout
	quit()

## A furnished lab for pictures: 1 bedroom, 2 garage, 3 basement.
static func demo_lab(sim: Sim, stage: int) -> void:
	sim.money = 1.0e7
	sim.upgrades = {"circuit": true, "monitoring": true}
	sim.room = 2
	var desk: int = sim.furniture[0].uid
	var put := func(type: String, holder: int) -> void:
		sim.inventory[type] = sim.inventory.get(type, 0) + 1
		for i in sim.find_furniture(holder).slots.size():
			if sim.mount(type, holder, i): return
	var place := func(type: String, x: int, y: int, rot: int) -> int:
		sim.inventory[type] = sim.inventory.get(type, 0) + 1
		sim.place_furniture(type, x, y, rot)
		return sim.furniture[-1].uid
	for t in ["usb_drive", "laptop", "nas"]: put.call(t, desk)
	var shelf: int
	var mini: int
	if stage == 1:
		mini = place.call("mini_rack", 2, 0, 0)
		shelf = place.call("shelf", 0, 1, 1)
		place.call("fan", 0, 2, 1)
	else:
		mini = place.call("mini_rack", 4 if stage == 2 else 5, 0, 0)
		shelf = place.call("shelf", 0, 1, 1)
		place.call("portable_ac", 0, 2, 1)
		var racks := [[2, 0], [3, 0]] if stage == 2 else [[2, 0], [3, 0], [4, 0]]
		for r in racks:
			var rack: int = place.call("open_rack", r[0], r[1], 0)
			for t in ["ups_rack", "storage_2u", "server_2u", "server_1u", "server_1u"]: put.call(t, rack)
		if stage == 3:
			for x in [2, 3, 4, 5]:
				var cab: int = place.call("full_rack", x, 3, 0)
				for t in ["ups_rack", "gpu_4u", "storage_2u", "server_2u", "server_2u", "server_1u", "server_1u"]: put.call(t, cab)
			place.call("rack_ac", 6, 3, 0)
			place.call("rack_ac", 1, 3, 0)
			sim.internet = 3
	for t in ["mini_pc", "mini_pc", "nas", "firewall"]: put.call(t, mini)
	for t in ["tower", "gpu_tower", "ups_small"]: put.call(t, shelf)
	sim.room = stage - 1
	sim.inventory = {"mini_pc": 1, "usb_drive": 2}
	sim.path_xp = {"hosting": [600.0, 5000.0, 30000.0][stage - 1], "storage": [300.0, 3000.0, 20000.0][stage - 1], "ai": [80.0, 900.0, 16000.0][stage - 1], "leasing": 420.0}
	sim.reputation = 30.0 + stage * 18.0
	sim.internet = stage
	sim.money = [842.0, 6210.0, 48350.0][stage - 1]
	for id in ["personal_sites", "personal_sites", "game_servers", "photo_backup", "cloud_drive", "render", "web_apps", "offsite", "assistants", "agency", "archive"]:
		if sim.service_unlocked(id) and sim.fits(preload("res://src/core/content.gd").services()[id]): sim.add_unit(id)
	for id in sim.customers: sim.customers[id] = sim.service_target(id) * 0.8
	sim._refresh_offers(false)
	sim._refresh_offers(false)
	sim._refresh_offers(false)
	sim.goal_index = [6, 8, 11][stage - 1]
	for i in 24: sim.history.append(20.0 + i * 9.0 + (i * 37 % 50) - (120.0 if i % 9 == 7 else 0.0))
	sim.hours = 24.0 * 24.0 + 14.0
	sim.layout_changed.emit()
	sim.economy_changed.emit()

extends SceneTree
## Saves pictures of the running game. Run:
## godot --path . -s tests/screenshots.gd -- out=/tmp/shots styles=study+golden,den+rain tab=shop,services stage=0 menu=0 page=main day=50
## act=type,coffee shows the character doing one thing after the other (see IDEAS in person.gd, or fix), who=7 dresses it differently.
## near=4.5 follows it from that distance, side=0.6 looks from its front (0) or back (3.1), hud=0 hides the interface.
## goal=5 cash=300 set the goal on screen and the money, to see what the pointer does.
## decor=1 furnishes the room with decor, act=use:arcade shows someone using a piece of it, act=cat:cat_tree puts the cat there.
## pick=mini_pc selects a machine, sheet=mini_pc opens its data sheet in the shop, own=panel*3;battery*1 gives own power, loan=1 or 2, reviews=4.
## map=1 opens the city map, map=garage with that card, map=world with the offices in other cities. owned=1 buys the next place first.
## trip=0.1,0.5,0.9 shows moments of the ride to the next place, trip=end the welcome there.
## paint=full_rack:gold+rainbow:mint+pink;desk:snow colors furniture, one look after the other. choose=desk selects that one.
## fix=all:away or fix=bed:0:1:1;study/poster:x0:0.5:1.4 puts away or moves what came with the room, point=bed selects one of these things, close=1 goes there.
## neon=z1:0:1.6:pink:HELLO_HOME;x1:... hangs signs: wall, place along it, height, color, words.
## look=3 selects one of the paintings from art=1 and goes close.
## art=1 hangs paintings on every wall and brings in rugs and pieces of which there is only one. shelf=paintings opens that part of the decor shop, scroll=500 goes further down.
## wall=stars floor=lawn put a wallpaper and a floor into the room, and walls=stars,fern+cork,bricks makes one picture of each.
## pet=dog:shiba picks the pet.
## yaw=2 turns the camera in steps of 45 degrees, at=9,1,8 looks at one spot from a distance of 8.

const Sim := preload("res://src/core/sim.gd")
const Looks := preload("res://src/core/looks.gd")

func _initialize() -> void:
	_run()

func _run() -> void:
	var args := {"out": "user://", "styles": "study+golden", "tab": "", "stage": "1", "menu": "0", "name": "shot", "trouble": "0", "page": "main"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.persist = false
	root.add_child(main)
	await process_frame
	var sim := Sim.new(5)
	sim.new_game()
	if args.has("pet"): sim.world.pet = {"kind": args.pet.get_slice(":", 0), "coat": args.pet.get_slice(":", 1)}
	main.start_session(sim)
	if int(args.stage) > 0:
		demo_lab(sim, int(args.stage), args.get("decor", "0") == "1")
		sim._open_steps()
	if args.menu == "0":
		main.resume()
	else:
		main.show_title()
	main.set_speed(0)
	if args.trouble == "1":
		sim.start_incident("crash")
		sim.start_incident("isp")
	main.menu.page = args.page
	if args.get("hud", "1") == "0": main.hud.modulate.a = 0.0
	if args.get("event", "") != "":
		sim.story.apply({"buff": {"kind": "power", "mult": 2.2, "days": 10}}, "Power prices jump")
		sim.story._ask(args.event)
	if args.has("day"):
		sim.hours = 24.0 * (float(args.day) - 1.0) + 14.0
	for look in args.styles.split(","):
		# "room+light" or "room+light:design"
		var style: String = look.replace(":", "_").replace("+", "_")
		main.sim.world.design = look.get_slice(":", 1) if ":" in look else "cards"
		main.set_look(look.get_slice(":", 0))
		for tab in args.tab.split(","):
			for id in ["osaka", "reykjavik", "sao_paulo", "singapore"].slice(0, int(args.get("sites", "0"))): sim.sites[id] = true
			if args.has("paint"):
				for entry in args.paint.split(";"):
					var want: PackedStringArray = entry.split(":")
					var nth := 0
					for f in sim.furniture:
						if f.type != want[0]: continue
						var looks: PackedStringArray = want[1 + nth % (want.size() - 1)].split("+")
						if looks[0] != "": f.paint = looks[0]
						if looks.size() > 1: f.strip = looks[1]
						nth += 1
				sim.layout_changed.emit()
			if args.has("fix"):
				for entry in args.fix.split(";"):
					var to: PackedStringArray = entry.split(":")
					var fixed: Array = main.world.builtin.list.values().filter(func(t): return to[0] == "all" or t.id == to[0])
					for t in fixed:
						if to[1] == "away": sim.builtin.put_away(t.id)
						elif to[1] in ["x0", "x1", "z0", "z1"]: sim.builtin.hang(t.id, to[1], float(to[2]), float(to[3]))
						else: sim.builtin.stand(t.id, int(to[1]), int(to[2]), int(to[3]))
			if args.has("point"):
				main.world.select("fixture", main.world.builtin.number(args.point))
				if args.has("close"): main.world.focus_selection()
			if args.has("choose"):
				main.world.select("furniture", sim.furniture.filter(func(f): return f.type == args.choose)[0].uid)
			if args.has("pick"):
				for d in sim.devices.values():
					if d.type == args.pick: main.world.select("device", d.uid)
			if args.get("loan", "") != "":
				sim.history = [90.0, 100.0, 110.0, 120.0, 130.0, 60.0, 140.0]
				if args.loan == "2": sim.bank.take(1)
			for source in args.get("own", "").split(";", false): sim.own_power[source.get_slice("*", 0)] = int(source.get_slice("*", 1))
			if args.has("own"): sim.layout_changed.emit()
			if args.has("neon"):
				for sign in args.neon.split(";"):
					var at: PackedStringArray = sign.split(":")       # wall:along:up:color:words
					var type: String = load("res://src/core/makers.gd").neon(at[4].replace("_", " "), at[3])
					sim.inventory[type] = 1
					print(at[4], " hangs: ", sim.hang(type, at[0], float(at[1]), float(at[2])))
			if args.has("art") and sim.art.is_empty(): hang_art(main, sim, int(args.art))
			for part in ["wall", "floor"]:
				if args.has(part): sim.surfaces[args[part]] = true; sim.painter.use(args[part])
			if args.has("look"):
				main.world.select("art", sim.art[int(args.look)].uid)
				main.world.focus_selection()
			main.hud._drawer.sheet_of = args.get("sheet", "")
			for n in int(args.get("reviews", "0")): sim.critics.write()
			if tab != "":
				main.hud.open_tab(tab)
				if args.has("shop"):
					main.hud._drawer.shop_filter = args.shop
					main.hud._drawer.upgrade_filter = args.shop
					main.hud._drawer.decor_filter = args.get("shelf", "furniture")
					if args.shop in ["hosting", "storage", "ai"]: main.hud._drawer.path_filter = args.shop
					main.hud._drawer.rebuild()
			main.world.side_shift = main.hud.view_shift() if tab != "" else (0.0 if args.menu == "0" else -2.2)
			main.world.focus = main.world.focus_target
			main.world.dist = main.world.dist_target
			if args.has("pitch"):
				main.world.pitch = float(args.pitch)
				main.world.pitch_target = main.world.pitch
			if args.has("yaw"):
				main.world.yaw = float(args.yaw) * PI / 4.0
				main.world.yaw_target = main.world.yaw
			if args.has("at"):
				# Look closer at one tile: at=x,z,distance
				var at: Array = Array(args.at.split(",")).map(func(v): return float(v))
				main.world.focus = Vector3(at[0], 0.9, at[1])
				main.world.focus_target = main.world.focus
				main.world.dist = at[2]
				main.world.dist_target = at[2]
			if args.has("empty"): main.world._lab_root.visible = false     # empty=1 shows the bare room.
			if args.has("who"):
				main.world.apply_look(Looks.random_look(int(args.who)))
			# hour=22 shows the evening or the night.
			if args.has("hour"): main.sim.hours = floorf(main.sim.hours / 24.0) * 24.0 + float(args.hour)
			main.world.daylight.jump(fposmod(main.sim.hours, 24.0), 1)
			# guests=class:5 brings visitors.
			if args.has("guests"):
				var g: PackedStringArray = args.guests.split(":")
				sim.story.apply({"guests": {"kind": g[0], "count": int(g[1])}}, "")
				main.world.controls = true
				for i in int(g[1]):
					main.world.people._call_guests()
					for f in 8: await process_frame
			if args.has("map") or args.has("trip"):
				await show_move(main, args, style)
				continue
			for pair in args.get("walls", "").split(",", false):
				for id in pair.split("+"):
					sim.surfaces[id] = true
					sim.painter.use(id)
				for i in int(args.get("frames", "4")): await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [args.out, args.name, style, pair.replace("+", "_")])
			if args.has("walls"): continue
			for act in args.get("act", "").split(","):
				if act != "": show_act(main, act)
				if args.has("near"): follow(main, float(args.near), float(args.get("side", "0.6")))
				if args.has("goal"): sim.goal_index = int(args.goal)
				if args.has("cash"): sim.money = float(args.cash)
				for i in int(args.get("frames", "26")):
					await process_frame
					if args.has("scroll"): main.hud._drawer.scroll.scroll_vertical = int(args.scroll)
				await RenderingServer.frame_post_draw
				if act != "": root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [args.out, args.name, style, act.replace(":", "_")])
			if args.has("act"): continue
			if args.has("stats"):
				var v: SubViewport = main.world.view
				print("objects drawn %d, draw calls %d, triangles %d, nodes in the lab %d" % [v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
					v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), main.world._lab_root.find_children("*", "", true, false).size()])
			root.get_texture().get_image().save_png("%s/%s_%s%s.png" % [args.out, args.name, style, "_" + tab if tab != "" else ""])
	main.queue_free()
	await create_timer(0.3).timeout
	quit()

## The city map, moments of the ride, and the welcome.
func show_move(main: Node, args: Dictionary, style: String) -> void:
	if not args.has("cash"): main.sim.money = maxf(main.sim.money, float(main.sim.next_room().get("price", 0)) * float(args.get("rich", "1.2")))
	else: main.sim.money = float(args.cash)
	if args.get("owned", "0") == "1": main.sim.buy_place()
	for id in ["bedroom", "garage", "basement", "office", "warehouse", "datacenter"].slice(0, main.sim.room + 1):
		main.sim.homes[id] = [1, 14, 27, 58, 95, 150][["bedroom", "garage", "basement", "office", "warehouse", "datacenter"].find(id)]
	main.playing = true
	var shot := func(what: String) -> void:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [args.out, args.name, style, what])
	if args.has("map"):
		main.open_map("" if args.map in ["1", "world"] else args.map)
		var map: Node = main.moving.map
		map.modulate.a = 1.0
		if args.map == "world": map.toggle_world()
		if args.get("zoom", "1") == "0": map.picked = ""
		for i in int(args.get("wait", "4")):
			map._look(1000.0)
			await process_frame
		if map._card: map._card.modulate.a = 1.0
		await shot.call("map_" + args.map)
		if args.has("stats"):
			var v: SubViewport = map.stage.view
			print("map: triangles %d, draw calls %d" % [v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
		main.close_map() if main.has_method("close_map") else main.moving.close_map()
		await process_frame
		return
	main.sim.buy_place()
	main.moving.travel(main.sim.room + 1)
	var ride: Node = main.moving.ride
	ride.set_process(false)
	for part in args.trip.split(","):
		if part == "end": break
		for n in 6: ride.show_moment(ride.SECONDS * float(part) - (5 - n) * 0.05, 0.05)
		await process_frame
		ride.show_moment(ride.SECONDS * float(part), 0.02)
		await shot.call("trip_" + part)
	if not "end" in args.trip:
		main.moving._clear()
		main.moving._show_lab(true)
		return
	ride._finish()
	for n in 4: await process_frame
	var hello: Node = main.moving.welcome
	hello._celebrate()
	for c in hello.get_children(): if c.has_method("burst"): for n in 9: c._process(0.1)
	for n in 30: hello._process(0.1)
	main.world.yaw = main.world.yaw_target
	main.world.dist = main.world.dist_target
	hello.card.modulate.a = 1.0
	hello.card.offset_transform_position.x = 0.0
	await process_frame
	await shot.call("welcome")
	hello.finish()

func follow(main: Node, distance: float, side: float) -> void:
	var w: Node = main.world
	w.yaw = w.people.you.rotation.y + side
	w.yaw_target = w.yaw
	w.focus = w.people.you.position + Vector3(0, 0.7, 0)
	w.focus_target = w.focus
	w.dist = distance
	w.dist_target = distance

## Puts the character in the middle of something.
func show_act(main: Node, act: String) -> void:
	var people: Node = main.world.people
	var you: Node = people.you
	if act.begins_with("use:"):
		# The first way to use it that works. Whoever plays along arrives at once, too.
		for f in main.sim.furniture:
			for use in people.uses.ways(f.type):
				if f.type != act.trim_prefix("use:") and f.type.get_slice(".", 0) != act.trim_prefix("use:"): continue
				var plan: Dictionary = people.uses.use_plan(you, f, use)
				if plan.is_empty(): continue
				you.start(plan)
				for p in people.crew:
					if p.plan.get("of", 0) == f.uid: p.skip_walk()
				you.skip_walk()
				return
		return
	if act == "art":
		for a in main.sim.art:
			var plan: Dictionary = people.uses.picture_plan(you, a)
			if plan.is_empty(): continue
			you.start(plan)
			you.skip_walk()
			return
	if act.begins_with("cat:"):
		for spot in people.uses.cat_spots():
			if spot[4].type == act.trim_prefix("cat:"):
				main.world._cat._go(spot[0], spot[1], spot[2])
				main.world._cat._face = spot[3]
				main.world._cat.position = spot[0]
				return
		return
	if act == "fix":
		if main.sim.incidents.is_empty(): main.sim.start_incident("crash")
		main.sim.diy_fix(main.sim.incidents[0].uid)
		you._check_work()
	elif act == "walk":
		you.start({"act": "idle", "tile": people._any_tile(you), "at": people.middle(people._any_tile(you))})
		return
	else:
		if act == "chat":
			for p in people.crew:
				p.start({"act": "idle", "seconds": 9.0})
				p.skip_walk()
		you.start(people.plan(you, act) if act in you.IDEAS else {"act": act, "face": main.world.yaw})
	you.skip_walk()

## A furnished lab for pictures: 1 bedroom, 2 garage, 3 basement, 4 office, 5 warehouse, 6 data center.
static func demo_lab(sim: Sim, stage: int, decor := false) -> void:
	if stage > 3: demo_site(sim, stage)
	else: demo_home(sim, stage)
	if decor: decorate(sim, stage)

const DECOR := {
	1: [["floor_lamp", 0, 3, 1], ["beanbag", 1, 3, 0], ["robot_vacuum", 3, 3, 3], ["cat_tree", 4, 3, 0]],
	2: [["arcade", 0, 3, 1], ["mini_fridge", 0, 4, 1], ["fish_tank", 5, 2, 0], ["beanbag", 3, 3, 0], ["big_plant", 6, 4, 0], ["telescope", 5, 4, 0]],
	3: [["sofa", 0, 4, 1], ["arcade", 6, 0, 0], ["coffee_corner", 7, 0, 0], ["bookshelf", 8, 2, 0], ["ping_pong", 4, 5, 0], ["robot_vacuum", 8, 5, 3], ["cat_tree", 1, 5, 0]],
	4: [["whiteboard", 3, 0, 0], ["neon_sign", 4, 0, 0], ["vending", 5, 0, 0], ["arcade", 6, 0, 0], ["record_player", 7, 0, 0], ["fish_tank", 0, 2, 1], ["lounge", 1, 5, 1], ["big_plant", 10, 6, 0]],
	5: [["neon_sign", 2, 0, 0], ["vending", 3, 0, 0], ["coffee_corner", 6, 0, 0], ["arcade", 7, 0, 0], ["sofa", 0, 2, 1], ["rubber_duck", 3, 7, 0], ["ping_pong", 5, 6, 0], ["indoor_tree", 8, 6, 0], ["robot_vacuum", 5, 8, 3]],
	6: [["statue", 5, 10, 0], ["fountain", 7, 9, 0], ["indoor_tree", 12, 9, 0], ["rubber_duck", 10, 9, 0], ["lounge", 2, 9, 1], ["neon_sign", 5, 0, 0], ["vending", 6, 0, 0], ["arcade", 11, 0, 0], ["fish_tank", 16, 0, 0]]}

## Some comfort for the demo rooms.
static func decorate(sim: Sim, stage: int) -> void:
	for d in DECOR[stage]:
		# These labs are close to their power limit, and a picture does not need to pay the bill.
		if sim.can_place(d[0], d[1], d[2], d[3]): sim._add_furniture(d[0], d[1], d[2], d[3])
		else: print("no room for ", d)
	sim.layout_changed.emit()

static func demo_home(sim: Sim, stage: int) -> void:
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
	sim.goal_index = [9, 15, 22][stage - 1]
	for i in 24: sim.history.append(20.0 + i * 9.0 + (i * 37 % 50) - (120.0 if i % 9 == 7 else 0.0))
	sim.hours = 24.0 * 24.0 + 14.0
	sim.layout_changed.emit()
	sim.economy_changed.emit()

## The later rooms: rack rows, big cooling, staff and large customers.
static func demo_site(sim: Sim, stage: int) -> void:
	const Content := preload("res://src/core/content.gd")
	sim.money = 1.0e12
	sim.room = stage - 1
	sim.reputation = 96.0
	sim.upgrades = {"circuit": true, "monitoring": true, "backups": true, "second_line": true, "binder": true}
	sim.staff = {"technician": true, "sales": true}
	var put := func(type: String, x: int, y: int, rot := 0) -> void:
		sim.buy(type)
		sim.place_furniture(type, x, y, rot)
	var rows: Array = {4: [[2, 3, 8], [4, 2, 5]], 5: [[2, 2, 9], [4, 2, 9]], 6: [[3, 2, 15], [6, 2, 15], [8, 2, 15]]}[stage]
	var kits: Array = {4: ["kit_compute", "kit_storage"], 5: ["kit_compute", "kit_storage", "kit_gpu"], 6: ["kit_compute", "kit_gpu", "kit_storage", "kit_compute"]}[stage]
	for r in rows:
		for x in range(r[1], r[2] + 1):
			put.call(kits[(x + r[0]) % kits.size()], x, r[0])
	match stage:
		4:
			for x in 3:
				put.call("full_rack", 6 + x, 4)
				for t in ["switch", "ups_rack", "server_2u", "gpu_4u"]: sim.buy(t)
			for t in ["gpu_4u", "server_2u", "switch", "ups_rack"]: sim.install_all(t)
			put.call("row_ac", 9, 4)
			put.call("generator", 8, 6)
			put.call("mini_rack", 2, 0)
			put.call("shelf", 0, 1, 1)
			for t in ["laptop", "usb_drive", "nas", "mini_pc", "firewall"]:
				if not sim.inventory.has(t): sim.buy(t)
				sim.install_all(t)
		5:
			put.call("generator", 4, 0)
			put.call("row_ac", 10, 2)
			put.call("row_ac", 10, 4)
			put.call("chiller", 11, 6)
			for t in ["laptop", "usb_drive"]: sim.install_all(t)
		6:
			put.call("generator", 3, 0)
			put.call("generator", 13, 0)
			put.call("chiller", 0, 8)
			put.call("chiller", 0, 5)
			put.call("quantum", 16, 6)
			for t in ["laptop", "usb_drive"]: sim.install_all(t)
	sim.inventory = {"mini_pc": 1}
	sim.internet = [0, 0, 0, 0, 4, 5, 6][stage]
	for p in sim.path_xp: sim.path_xp[p] = [0, 0, 0, 0, 160000.0, 1500000.0, 12000000.0][stage]
	for round in 40:
		for id in ["national", "science", "giant_models", "streaming", "film_vault", "effects", "training", "agency", "archive"]:
			var need: Dictionary = Content.services()[id]
			if sim.service_unlocked(id) and sim.units.get(id, 0) * need.cap < sim.market(id) and sim.fits(need): sim.add_unit(id)
	for id in sim.customers: sim.customers[id] = sim.service_target(id) * 0.9
	for i in 6: sim._refresh_offers(false)
	sim.money = [0, 0, 0, 0, 412600.0, 4871000.0, 61250000.0][stage]
	sim.goal_index = [0, 0, 0, 0, 27, 33, 35][stage]
	var net: float = sim.income().net
	for i in 30: sim.history.append(net * (0.4 + i * 0.02 + 0.07 * sin(i * 2.1)))
	sim.hours = 24.0 * [0, 0, 0, 0, 112, 171, 243][stage] + 15.0
	sim.layout_changed.emit()
	sim.economy_changed.emit()

## Hangs pictures wherever they fit, and puts down rugs and unique pieces.
static func hang_art(main: Node, sim: Sim, seed: int) -> void:
	var Makers: GDScript = load("res://src/core/makers.gd")
	var Content: GDScript = load("res://src/core/content.gd")
	var dice := RandomNumberGenerator.new()
	dice.seed = seed
	var stock: Array = Makers.data().collection.map(func(c): return "art:" + c.id)
	for wall in ["z0", "x0", "z1", "x1"]:
		var x := -sim.wall_length(wall) / 2.0 + 0.3
		while x < sim.wall_length(wall) / 2.0 - 0.3:
			var type: String = stock[dice.randi() % stock.size()] if dice.randf() < 0.6 else Makers.new_art(dice, 0)
			var info: Dictionary = Content.item(type)
			var up: float = maxf(1.55, info.h / 2.0 + 0.3)
			var spot: float = x + info.w / 2.0
			if sim.can_hang(type, wall, spot, up) and main.world._space(wall).room_for(spot, up, info.w, info.h) < INF:
				sim.inventory[type] = 1
				sim.hang(type, wall, spot, up)
				x += info.w + 0.25
			else: x += 0.2
	var things: Array = Content.decor().keys().filter(func(t): return Content.item(t).get("flat", false)) + range(14).map(func(_i): return Makers.new_piece(dice, 0))
	for type in things:
		Content.learn(type)
		for go in 60:
			var x := dice.randi() % int(sim.room_data().size[0])
			var y := dice.randi() % int(sim.room_data().size[1])
			if not sim.can_place(type, x, y, 0): continue
			sim.inventory[type] = 1
			sim.place_furniture(type, x, y, 0)
			break

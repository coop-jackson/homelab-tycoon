extends SceneTree
## Rule tests. Run: godot --headless --path . -s tests/run_tests.gd

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
var failed := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", what)

func fresh() -> Sim:
	var s := Sim.new(42)
	s.new_game()
	return s

## The save as plain JSON values, so 1 and 1.0 compare as equal.
func plain(s: Sim) -> Variant:
	var data := s.to_save()
	data.erase("saved_at")
	return JSON.parse_string(JSON.stringify(data, "", true, true))

func setup_laptop(s: Sim) -> int:
	s.mount("laptop", s.furniture[0].uid, 0)
	return s.furniture[0].slots[0]

func _init() -> void:
	# Data is consistent.
	for id in Content.services():
		check(Content.paths().has(Content.services()[id].path), "service path exists: " + id)
	for a in Content.achievements() + Content.goals():
		check(fresh().stat(a.stat) != null, "stat readable: " + a.stat)
	for t in Content.hardware():
		var hw: Dictionary = Content.hardware()[t]
		check(Content.furniture().values().any(func(f): return f.accepts.has(hw.form) and f.slots >= hw.slots and f.tier <= hw.tier), "has a home: " + t)

	# Placement.
	var s := fresh()
	check(not s.can_place("shelf", 0, 0, 0), "cannot overlap the desk")
	check(not s.can_place("shelf", 3, 0, 0), "cannot overlap the bed")
	check(not s.can_place("desk", 4, 3, 0), "cannot leave the room")
	check(s.can_place("shelf", 0, 2, 0), "free tile accepted")
	check(not s.mount("mini_pc", s.furniture[0].uid, 0), "cannot place what you do not own")
	var lap := setup_laptop(s)
	check(s.devices.has(lap) and not s.inventory.has("laptop"), "laptop placed")
	check(not s.can_mount("usb_drive", s.furniture[0].uid, 0), "slot is taken")
	s.inventory.server_1u = 1
	check(not s.can_mount("server_1u", s.furniture[0].uid, 1), "rack server does not fit a desk")

	# Multi-slot hardware fills and frees every slot.
	s.room = 1
	s.inventory.open_rack = 1
	s.inventory.server_2u = 1
	check(s.place_furniture("open_rack", 3, 2, 0), "rack placed")
	var rack: Dictionary = s.furniture[-1]
	check(not s.can_mount("server_2u", rack.uid, 7), "2U does not hang off the top")
	check(s.mount("server_2u", rack.uid, 2), "2U mounted")
	check(rack.slots[2] == rack.slots[3] and rack.slots[2] != 0, "2U uses two slots")
	s.unmount(rack.slots[2])
	check(rack.slots[2] == 0 and rack.slots[3] == 0 and s.inventory.server_2u == 1, "2U removed cleanly")

	# Services respect capacity and earn money.
	s = fresh()
	check(not s.add_unit("personal_sites"), "no service without hardware")
	lap = setup_laptop(s)
	check(s.add_unit("personal_sites") and s.add_unit("personal_sites"), "two units on two cores")
	check(not s.add_unit("personal_sites"), "third unit refused")
	check(not s.add_unit("web_apps"), "locked service refused")
	var before := s.money
	s.advance(24.0 * 2)
	check(s.money > before and s.total_customers() > 3, "income and customers grow")

	# An outage stops income; both ways to fix work.
	var i := s.start_incident("crash", lap)
	check(s.income().gross == 0.0, "crashed laptop earns nothing")
	s.money = 500.0
	check(s.pay_fix(i.uid) and s.income().gross > 0.0, "paying fixes it")
	i = s.start_incident("crash", lap)
	s.diy_fix(i.uid)
	s.advance(i.hours + 0.5)
	check(s.find_incident(i.uid).is_empty() and s.jobs.is_empty(), "doing it yourself fixes it")
	i = s.start_incident("isp")
	check(s.capacity().mbps == 0.0, "internet outage")
	s.start_incident("flicker")
	check(s.lab_down() and s.capacity().cores == 0.0, "power flicker takes the lab down")

	# Removing a broken device cannot dodge the repair bill.
	s = fresh()
	lap = setup_laptop(s)
	i = s.start_incident("crash", lap)
	before = s.money
	s.unmount(lap)
	check(s.money < before and s.incidents.is_empty(), "removal bills the repair")

	# Heat slows the lab down.
	s = fresh()
	s.inventory.tower = 2
	s.mount("tower", s.furniture[0].uid, 0)
	s.mount("tower", s.furniture[0].uid, 1)
	check(s.throttle() < 1.0 and s.capacity().cores < 28.0, "hot room throttles")
	s.inventory.fan = 1
	s.place_furniture("fan", 0, 2, 0)
	check(s.throttle() == 1.0, "a fan solves it")

	# Power limit.
	s.inventory.gpu_tower = 1
	check(not s.mount("gpu_tower", s.furniture[0].uid, 2), "power limit enforced")

	# Leases.
	s = fresh()
	setup_laptop(s)
	s.lease_offers = [Content.leases()[0].duplicate(true).merged({"uid": 900, "expires": 999.0, "days_total": 2})]
	check(s.sign_lease(900) and s.leases.size() == 1, "lease signed")
	check(not s.add_unit("personal_sites"), "lease reserves the cores")
	s.advance(49.0)
	check(s.leases.is_empty() and s.stats.leases_done == 1, "lease completes")

	# Moving rooms keeps the lab.
	s = fresh()
	setup_laptop(s)
	s.money = 5000.0
	check(s.move_room() and s.room == 1 and s.devices.size() == 1, "move keeps devices")

	# Save and load give back the same lab.
	s = fresh()
	setup_laptop(s)
	s.add_unit("personal_sites")
	s.advance(200.0)
	s.start_incident("crash")
	s.save_file("user://test_save.json")
	var t := Sim.new(1)
	check(t.load_file("user://test_save.json"), "save loads")
	check(plain(t) == plain(s), "save round trip is exact")
	check(t.device_online(t.furniture[0].slots[0]) == false, "incident target survives loading")
	t.advance(24.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.json"))

	# Story events: every choice of every event works, in every room.
	for id in Content.events():
		var event: Dictionary = Content.events()[id]
		check(FileAccess.file_exists("res://assets/icons/%s.svg" % event.icon), "event icon exists: " + id)
		check(event.when.has("chain") or event.when.get("min_day", 0) > 0, "event has a start: " + id)
		for n in event.choices.size():
			s = fresh()
			setup_laptop(s)
			s.add_unit("personal_sites")
			s.money = 5000.0
			s.story._ask(id)
			check(s.story.state.pending == id, "event waits: " + id)
			check(s.story.choose(n) != "", "choice explains itself: %s %d" % [id, n])
			s.advance(24.0)
	s = fresh()
	setup_laptop(s)
	s.story._ask("price_hike")
	before = s.income().costs.power
	s.story.choose(1)
	check(is_equal_approx(s.income().costs.power, before * 2.2), "power price effect applies")
	s.advance(24.0 * 11)
	check(s.story.factor("power") == 1.0, "effect wears off")
	s.story._ask("heat_wave")
	s.advance(26.0)
	check(s.story.state.pending != "heat_wave", "unanswered event settles itself")
	# Time away pays out, but only for a healthy lab, and only so much.
	s = fresh()
	check(s.earn_while_away(9999.0) == 0.0, "nothing earned with nothing running")
	setup_laptop(s)
	s.add_unit("personal_sites")
	s.customers.personal_sites = 10.0
	check(is_equal_approx(s.earn_while_away(1.0e9), floorf(s.income().net * Sim.AWAY_MAX_DAYS * Sim.AWAY_SHARE)), "time away is capped")

	_save_tests()
	_edge_tests()

	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

const SAVE := "user://test_save.json"

func write_save(text: String, path := SAVE) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func test_files() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(n): return n.begins_with("test_save"))

func clean_up() -> void:
	for n in test_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + n))

## A lab with a bit of everything going on.
func busy_lab() -> Sim:
	var s := fresh()
	s.money = 30000.0
	s.reputation = 60.0
	setup_laptop(s)
	s.inventory.merge({"shelf": 1, "mini_rack": 1, "nas": 1, "mini_pc": 2, "gpu_tower": 1, "fan": 1}, true)
	s.move_room()
	s.place_furniture("shelf", 0, 2, 0)
	s.place_furniture("mini_rack", 1, 2, 0)
	s.mount("gpu_tower", s.furniture[1].uid, 0)
	s.mount("nas", s.furniture[2].uid, 0)
	s.mount("mini_pc", s.furniture[2].uid, 1)
	s.buy_upgrade("helper")
	for id in ["personal_sites", "photo_backup", "render"]: s.add_unit(id)
	s.lease_offers = [Content.leases()[0].duplicate(true).merged({"uid": 900, "expires": 9999.0, "days_total": 9})]
	s.sign_lease(900)
	s.advance(100.0)
	s.story._ask("price_hike")
	s.story.choose(1)
	return s

func _save_tests() -> void:
	clean_up()
	# Every kind of moment survives saving and loading, and the game goes on from there.
	var s := busy_lab()
	s.incidents.clear()
	s.jobs.clear()
	s.helper_job = {}
	s.gig_offers = [{"uid": s.uid(), "name": "Test", "hours": 6, "expires": 9999.0, "pay": 30.0}]
	s.take_gig(s.gig_offers[0].uid)
	s.advance(2.0)
	s.incidents.clear()
	s.start_incident("crash", s.furniture[0].slots[0])
	s.start_incident("bad_update", "personal_sites")
	s.start_incident("isp")
	s.diy_fix(s.incidents[1].uid)
	s.advance(0.5)
	check(not s.helper_job.is_empty() and s.jobs.size() == 2, "helper and player both at work")
	check(s.save_file(SAVE), "saving reports success")
	var t := Sim.new(1)
	check(t.load_file(SAVE) and t.load_note == "", "busy lab loads")
	check(plain(t) == plain(s), "busy lab round trip is exact")
	t.advance(60.0)
	check(t.jobs.is_empty() and t.stats.gigs_done == s.stats.gigs_done + 1, "work goes on after loading")
	for u in t.devices.keys(): t.unmount(u)
	check(t.devices.is_empty() and t.furniture.all(func(f): return f.slots.all(func(n): return n == 0)), "a loaded lab can be taken apart")

	# Damaged saves never crash, are never lost, and the backup is used.
	s.save_file(SAVE)
	var good := FileAccess.get_file_as_string(SAVE)
	var whole: Dictionary = JSON.parse_string(good)
	var broken := {"empty": "", "cut short": good.left(good.length() / 2), "not json": "hello", "a list": "[1, 2]", "only a version": "{\"version\": 1}"}
	for change in [["devices", 5], ["furniture", [{"uid": 1}]], ["money", "lots"], ["room", 99], ["stats", []], ["incidents", [{}]], ["inventory", {"toaster": 1}], ["version", 999],
			["story", {"state": {"pending": 4}}], ["story", {"buffs": [{}]}], ["saved_at", []]]:
		var copy := whole.duplicate(true)
		copy[change[0]] = change[1]
		broken["bad " + change[0]] = JSON.stringify(copy)
	for what in broken:
		clean_up()
		write_save(broken[what])
		t = Sim.new(1)
		check(not t.load_file(SAVE) and t.load_note != "", "damaged save is refused: " + what)
		var kept := test_files()
		check(kept.size() == 1 and "damaged" in kept[0] and FileAccess.get_file_as_string("user://" + kept[0]) == broken[what], "damaged save is kept: " + what)
		check(t.money == 60.0 and t.devices.is_empty() and t.furniture.is_empty(), "damaged save changes nothing: " + what)
	clean_up()
	s.save_file(SAVE)
	s.save_file(SAVE)
	write_save(good.left(100))
	t = Sim.new(1)
	check(t.load_file(SAVE) and t.load_note != "" and plain(t) == plain(s), "the backup replaces a damaged save")
	check(t.save_file(SAVE) and Sim.new(1).load_file(SAVE), "saving works again afterwards")
	clean_up()
	s.save_file(SAVE)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE), ProjectSettings.globalize_path(SAVE + ".bak"))
	check(Sim.save_exists(SAVE) and Sim.new(1).load_file(SAVE), "a crash between the two renames loses nothing")
	clean_up()
	# Saves from before a new statistic was added still work.
	var old := whole.duplicate(true)
	old.stats.erase("gigs_done")
	old.path_xp.erase("ai")
	t = Sim.new(1)
	check(t.from_save(old) and t.stats.gigs_done == 0 and t.path_level("ai") == 1, "missing statistics get a starting value")

func _edge_tests() -> void:
	# Buying, selling, breaking and storing never makes money.
	var s := fresh()
	setup_laptop(s)
	s.money = 10000.0
	for type in Content.hardware().keys() + Content.furniture().keys():
		var before := s.money
		if s.buy(type): s.sell(type)
		check(s.money <= before, "no profit from trading: " + type)
	var i := s.start_incident("crash", s.furniture[0].slots[0])
	var cash := s.money
	var today := s.today
	var said := []
	s.message.connect(func(text, _kind): said.append(text))
	s.store_furniture(s.furniture[0].uid)
	check(is_equal_approx(s.money, cash - i.cost) and is_equal_approx(s.today, today - i.cost), "packing broken hardware bills the repair and shows in the finances")
	check(not said.any(func(t): return "by itself" in t), "a billed repair is not called free")

	# Broken hardware keeps its share of the power.
	s = fresh()
	s.upgrades.monitoring = true
	s.inventory.merge({"gpu_tower": 1, "tower": 2}, true)
	s.mount("gpu_tower", s.furniture[0].uid, 0)
	s.mount("tower", s.furniture[0].uid, 1)
	s.start_incident("crash", s.furniture[0].slots[0])
	check(not s.mount("tower", s.furniture[0].uid, 2), "a broken device does not free up power")

	# Expired offers go away at once, and the interface hears about it.
	s = fresh()
	s.gig_offers[0].expires = s.hours + 1.0
	var heard := [0]
	s.economy_changed.connect(func(): heard[0] += 1)
	s.advance(1.5)
	check(s.gig_offers.is_empty() and heard[0] > 0, "expired gig is removed")

	# A tenant who got nothing does not leave happy.
	s = fresh()
	var lap := setup_laptop(s)
	s.lease_offers = [Content.leases()[0].duplicate(true).merged({"uid": 900, "expires": 999.0, "days_total": 2})]
	s.sign_lease(900)
	s.unmount(lap)
	s.advance(50.0)
	check(s.leases.is_empty() and s.stats.leases_done == 0, "an empty lab earns no happy tenants")

	# The reason for lost income is named.
	s = fresh()
	check(s.slowdown() == "", "nothing to explain in an empty lab")
	lap = setup_laptop(s)
	s.add_unit("personal_sites")
	s.add_unit("personal_sites")
	check(s.slowdown() == "", "healthy lab has no excuse")
	i = s.start_incident("isp")
	check("internet" in s.slowdown(), "names the internet outage")
	s.end_incident(i.uid, true)
	i = s.start_incident("bad_update", "personal_sites")
	check("Personal Websites" in s.slowdown() and "down" in s.slowdown(Content.services().personal_sites), "names the broken service")
	s.end_incident(i.uid, true)
	i = s.start_incident("flicker")
	check("power" in s.slowdown(), "names the power cut")
	s.end_incident(i.uid, true)
	s.unmount(lap)
	check("cores" in s.slowdown(), "names missing cores")
	s.inventory.tower = 2
	s.mount("tower", s.furniture[0].uid, 0)
	s.mount("tower", s.furniture[0].uid, 1)
	s.internet = 1
	s.units.personal_sites = 27
	check("hot" in s.slowdown(Content.services().personal_sites), "names the heat")

	# Shop hints match what placing would do.
	s = fresh()
	check(s.place_problem("mini_pc") == "" and s.place_problem("shelf") == "", "room for a mini PC and a shelf")
	check(s.place_problem("server_1u") != "", "a rack server needs a rack")
	s.inventory.shelf = 20
	for x in 5: for y in 4: s.place_furniture("shelf", x, y, 0)
	check(s.place_problem("shelf") == "No free floor space", "a full room says so")

	# A broke player can always earn again.
	s = fresh()
	s.sell("laptop")
	s.sell("usb_drive")
	s.money = 0.0
	for h in 24 * 12:
		s.advance(1.0)
		if s.jobs.is_empty() and not s.gig_offers.is_empty(): s.take_gig(s.gig_offers[0].uid)
	check(s.money > 90.0, "gigs alone buy a new laptop within 12 days")

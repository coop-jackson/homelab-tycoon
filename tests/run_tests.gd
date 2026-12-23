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

	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

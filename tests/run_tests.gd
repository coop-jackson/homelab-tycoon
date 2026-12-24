extends SceneTree
## Rule tests. Run: godot --headless --path . -s tests/run_tests.gd

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const Looks := preload("res://src/core/looks.gd")
const OutsideCheck := preload("res://tests/outside_check.gd")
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

## Own power, better parts, loans, prices and reviews.
func _business_tests() -> void:
	# Own power raises the limit by the same amount in any weather, and the bill follows the weather.
	for id in Content.table("power").sources:
		var src: Dictionary = Content.table("power").sources[id]
		check(src.has_all(["name", "kind", "watts", "price", "tier", "most", "icon", "blurb", "nerd"]) and src.most.size() == Content.rooms().size() and src.kind in ["sun", "wind", "steady", "battery"], "power source is complete: " + id)
		check(ResourceLoader.exists("res://assets/icons/%s.svg" % src.icon), "power source has an icon: " + id)
	var s := fresh()
	setup_laptop(s)
	s.money = 5000.0
	var limit := s.power_max()
	check(s.energy.added() == 0.0 and s.energy.bill(1000.0, 10.0) == 10.0, "no own power at first")
	for n in 4: check(s.energy.buy("panel"), "a panel fits on the roof")
	check(not s.energy.buy("panel"), "and then the roof is full")
	check(is_equal_approx(s.power_max(), limit + 240.0 * 0.35), "without a battery, sun only counts a little")
	check(s.energy.buy("battery") and is_equal_approx(s.power_max(), limit + 240.0), "with a battery it counts in full")
	check(s.protected("power") and not s.protected("grid"), "a battery covers flickers")
	check(not s.energy.buy("windmill"), "turbines need a yard")
	var sunny := s.energy.today()
	s.sky = "rain"
	check(s.energy.today() < sunny * 0.5 and is_equal_approx(s.power_max(), limit + 240.0), "rain lowers what is made, never the limit")
	s.hours = 24.0 * 3 + 2.0
	check(s.energy.now() == 0.0, "no sun at night")
	s.hours = 24.0 * 3 + 13.0
	check(s.energy.now() > s.energy.today(), "most of it around noon")
	var spent: float = s.income().costs.power
	check(spent < 0.0, "a small lab with four panels gets money back (%.3f)" % spent)
	var again := Sim.new(2)
	check(again.from_save(plain(s)) and again.power_max() == s.power_max(), "own power is saved")
	var old: Dictionary = plain(s)
	old.erase("own_power")
	old.upgrades = {"solar": true}
	check(again.from_save(old) and again.energy.count("array") == 20 and not again.upgrades.has("solar"), "the old solar roof becomes panels")
	s = big_lab(5)
	for id in Content.table("power").sources:
		for n in 40: s.energy.buy(id)
	check(s.power_max() > s.grid_max() * 2.0 and s.protected("grid"), "a data center can stand on its own feet (%d kW)" % (s.power_max() / 1000.0))

	# Every machine has a data sheet, and parts change what it says and does.
	var words: Dictionary = Content.table("parts").words
	var kinds: Dictionary = Content.table("parts").kinds
	for type in Content.hardware():
		var rows: Array = fresh().bench.sheet(type)
		check(rows.size() >= 4 and rows.all(func(r): return words.has(r[0])), "data sheet: %s (%d rows)" % [type, rows.size()])
		check(rows.size() == Content.table("parts").models[type].sheet.size(), "every row has a place: " + type)
		for part in Content.table("parts").models[type].parts:
			check(kinds.has(part) and Content.table("parts").models[type].sheet.has(kinds[part].row) or part in ["psu", "cooler"], "part changes a row: %s %s" % [type, part])
			s = fresh()
			s.room = 5
			s.money = 1.0e9
			s.inventory = {}
			check(not s.bench.buy(type, part), "parts need the machine first")
			s.buy(type)
			var was: Dictionary = s.bench.hw(type)
			var bill: float = s.money
			check(s.bench.buy(type, part) and is_equal_approx(bill - s.money, Content.table("parts").models[type].parts[part][0]), "fitted: %s %s" % [type, part])
			var now: Dictionary = s.bench.hw(type)
			for key in kinds[part].effect:
				if was.get(key, 0) and kinds[part].effect[key] > 1.0 and not (type == "laptop" and part == "ssd" and key == "cores"): check(now[key] > was[key], "%s of %s goes up with %s" % [key, type, part])
			if kinds[part].effect.get("watts", 1.0) < 1.0: check(now.watts < was.watts, "%s draws less" % type)
			check(s.bench.sheet(type).any(func(r): return r[2]), "the sheet shows it")
			# Later stages cost more and help a little less, and then there is nothing better.
			for n in range(1, s.bench.most(type, part)):
				var step: float = s.bench.price(type, part)
				var old_hw: Dictionary = s.bench.hw(type)
				check(step > Content.table("parts").models[type].parts[part][0] * 3.0 and s.bench.buy(type, part) and str(s.bench.hw(type)) != str(old_hw), "stage %d of %s %s" % [n + 1, type, part])
			check(s.bench.has(type, part) and not s.bench.buy(type, part), "nothing better than the best: %s %s" % [type, part])
			check(Content.hardware()[type] == fresh().bench.hw(type), "the list in the data stays as it was")
	s = fresh()
	var lap := setup_laptop(s)
	s.money = 100.0
	var had: float = s.capacity().cores
	check(s.bench.buy("laptop", "ram") and s.capacity().cores == had + 1.0 and s.devices.has(lap), "placed machines get the part as well")
	check(again.from_save(plain(s)) and again.capacity().cores == s.capacity().cores, "parts are saved")

	# Prices: cheap brings more people, dear brings more money per head.
	s = big_lab(2)
	s.buy("mini_pc")
	s.buy("shelf")
	s.place_furniture("shelf", 3, 3, 0)
	s.install_all("mini_pc")
	s.add_unit("personal_sites")
	s.customers.personal_sites = 5.0
	var fair := [s.market("personal_sites"), s.income().paths.hosting]
	s.set_pricing("hosting", 2)
	check(s.market("personal_sites") < fair[0] and s.income().paths.hosting > fair[1], "high prices: fewer people, more per head")
	s.set_pricing("hosting", 0)
	check(s.market("personal_sites") > fair[0] and s.income().paths.hosting < fair[1], "low prices: the other way around")

	# Loans.
	check(not s.bank.ready() and not s.bank.take(0), "no loan without a history")
	s.history = [100.0, 100.0, 100.0, 100.0, 100.0]
	s.money = 0.0
	check(s.bank.take(1) and s.money > 500.0 and s.income().costs.loan > 0.0, "the bank sends the money ($%d)" % s.money)
	check(not s.bank.take(0), "one loan at a time")
	check(again.from_save(plain(s)) and is_equal_approx(again.loan.left, s.loan.left), "the loan is saved")
	var early := s.bank.early_price()
	check(early < s.loan.left and early > s.loan.sum * 0.99, "paying early is cheaper")
	s.advance(24.0 * Sim.Bank.DAYS + 1.0)
	check(s.loan.is_empty() and s.stats.loans_paid == 1, "twenty days later it is paid back")
	s.history = [100.0, 100.0, 100.0, 100.0, 100.0]
	s.bank.take(0)
	s.money = 1.0e6
	check(s.bank.pay_back() and s.loan.is_empty(), "or earlier")

	# Reviews.
	var texts: Dictionary = Content.table("reviews")
	for mood in ["good", "hosting", "storage", "ai", "slow", "hot", "bad", "dear", "cheap"]: check(texts[mood].size() >= 3, "enough reviews: " + mood)
	s.set_pricing("hosting", 1)
	for n in 8: s.critics.write()
	check(s.reviews.size() == Sim.Reviews.KEEP and s.critics.average() == 5.0, "happy customers write happy things")
	s.start_incident("isp")
	s.critics.write()
	check(s.reviews[0].stars == 1, "and they notice an outage")

	# What is bought can be seen outside.
	var Power := preload("res://src/world/power_models.gd")
	check(Power.panels({}, 0, 8) == 0 and Power.panels({"panel": 1}, 0, 8) == 2 and Power.panels({"panel": 4}, 0, 8) == 8, "panels fill the roof as they are bought")
	check(Power.panels({"panel": 14}, 3, 8) > 0 and Power.panels({"array": 8}, 3, 8) == 8, "panels from an older roof come along")

func _init() -> void:
	_business_tests()
	# Data is consistent.
	for id in Content.services():
		check(Content.paths().has(Content.services()[id].path), "service path exists: " + id)
	for a in Content.achievements() + Content.goals():
		check(fresh().stat(a.stat) != null, "stat readable: " + a.stat)
	for t in Content.hardware():
		var hw: Dictionary = Content.hardware()[t]
		check(Content.furniture().values().any(func(f): return f.accepts.has(hw.form) and f.slots >= hw.slots and f.tier <= hw.tier), "has a home: " + t)

	# The code guide names every file.
	var pages := FileAccess.get_file_as_string("res://docs/CODE_GUIDE.md")
	for folder in ["src", "src/core", "src/world", "src/ui", "data", "shaders", "tests"]:
		for file in DirAccess.get_files_at("res://" + folder):
			if file.get_extension() in ["gd", "json", "gdshader", "gdshaderinc"] and not file.begins_with("_"):
				check(pages.contains("`%s`" % file), "docs/CODE_GUIDE.md explains %s/%s" % [folder, file])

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
	_place_tests()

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
		check(event.when.has("chain") or event.when.get("min_day", 0) > 0 or event.when.get("min_tier", 0) > 1 or event.when.has("rooms") or event.when.has("season") or event.when.has("min_own_watts"), "event has a start: " + id)
		for n in event.choices.size():
			s = fresh()
			setup_laptop(s)
			s.add_unit("personal_sites")
			s.money = 5000.0
			s.story._ask(id)
			check(s.story.state.pending == id, "event waits: " + id)
			check(s.story.choose(n) != "", "choice explains itself: %s %d" % [id, n])
			var visit: Dictionary = event.choices[n].effects.get("guests", {})
			if not visit.is_empty():
				check(Looks.data().guests.has(visit.kind) and Content.table("chatter").guests.has(visit.kind), "visitors have clothes and something to say: " + id)
				check(s.story.state.guests.size() == 1 and int(s.story.state.guests[0].count) == visit.count, "visitors come: %s %d" % [id, n])
			if event.choices[n].effects.has("buff"): check(event.choices[n].effects.buff.kind in ["demand", "income", "cash", "power", "cooling", "network"], "the effect does something: %s %d" % [id, n])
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
	_look_tests()
	_late_game_tests()
	_edge_tests()
	_art_tests()
	_color_tests()
	_fixture_tests()
	_pet_tests()
	_surface_tests()
	_comfort_tests()
	_outside_tests()

	# Ranking.
	s = fresh()
	var last := -1.0
	for rival in Content.rivals():
		check(rival.income > last, "rivals are sorted by income: " + rival.name)
		last = rival.income
	check(s.rank() == Content.rivals().size() + 1, "a new lab is last")
	s.history = [400.0, 400.0, 400.0]
	s._check_rank()
	check(s.rank() == 8 and s.stats.rivals_passed == 3, "earning more moves the lab up")
	s.history = [0.0, 0.0, 0.0]
	s._check_rank()
	check(s.stats.rivals_passed == 3, "a bad week does not take the award away")

	# Looks.
	const Styles := preload("res://src/world/styles.gd")
	for room in Styles.ROOMS:
		for light in Styles.LIGHTS:
			var look: Dictionary = Styles.by_id("%s+%s" % [room.id, light.id])
			check(look.id == "%s+%s" % [room.id, light.id] and look.colors.has_all(Styles.BASE.colors.keys()), "look is complete: " + look.id)
	s = fresh()
	for d in 130:
		var now: String = Styles.weather(d + 1, s.season(d + 1).id, "loft")
		check(Styles.LIGHTS.any(func(l): return l.id == now), "weather exists on day %d" % (d + 1))
		check(d >= Styles.SPELL_DAYS or now == "morning", "the first days keep the light of the room")
	# Decor and comfort.
	for type in Content.decor():
		var piece: Dictionary = Content.decor()[type]
		check(piece.comfort > 0 and piece.tier >= 1 and piece.tier <= Content.rooms().size() and piece.has_all(["name", "blurb", "price", "size", "height"]), "decor is complete: " + type)
	s = fresh()
	check(s.comfort_bonus() == 0.0, "bare walls give no comfort")
	s.money = 1000.0
	check(s.buy("beanbag") and s.place_furniture("beanbag", 1, 3, 0) and is_equal_approx(s.stat("comfort"), 5.0), "a beanbag brings comfort")
	s.buy("beanbag")
	s.place_furniture("beanbag", 2, 3, 0)
	check(is_equal_approx(s.stat("comfort"), 7.5), "a second one counts half")
	s.jobs = [{"kind": "errand", "label": "Test", "total": 100.0, "left": 100.0, "ref": 0, "pay": 0}]
	s._step_jobs(10.0)
	check(is_equal_approx(s.jobs[0].left, 100.0 - 10.0 * (1.0 + 7.5 / 600.0)), "comfort speeds up your own work")
	var twin := Sim.new(1)
	twin.from_save(JSON.parse_string(JSON.stringify(s.to_save())))
	check(is_equal_approx(twin.stat("comfort"), 7.5), "decor survives saving")
	s.store_furniture(s.furniture[-1].uid)
	check(is_equal_approx(s.stat("comfort"), 5.0), "putting it away takes the comfort with it")
	for type in Content.decor():
		s._add_furniture(type, 0, 0, 0)
	check(is_equal_approx(s.comfort_bonus(), Content.comfort().most), "comfort has a limit")

	# Album.
	const Album := preload("res://src/core/album.gd")
	var place := "user://worlds/zz-album-test-%d.json" % OS.get_process_id()
	check(Album.pictures(place).is_empty() and Album.pictures("").is_empty(), "no album yet")
	var shot := Image.create_empty(700, 900, false, Image.FORMAT_RGBA8)
	shot.fill(Color.CORAL)
	check(Album.add(place, shot, 3, "Moved in", true) and not Album.add(place, null, 3, "Nothing"), "a picture is kept, a missing one is not")
	for n in Album.MOST + 3:
		Album.add(place, shot, 4 + n, "Later")
	var album := Album.pictures(place)
	check(album.size() == Album.MOST and album[0].text == "Moved in" and album[1].day == 8, "old pictures make room, big moments stay")
	var print_size := Album.load_picture(place, album[-1].file)
	check(print_size != null and Vector2i(print_size.get_size()) == Album.SIZE, "pictures have one size")
	var framed: String = Album.framed(place, album[2].file)
	check(framed == "art:photo.%d.%d" % [int(album[2].file.get_basename().trim_prefix("picture-")), album[2].day] and Content.item(framed).photo == album[2].file and Album.pictures(place)[2].keep, "a picture can be framed and is kept from then on")
	check(Album.framed(place, "picture-999.jpg") == "" and Content.item("art:photo.0.1").is_empty() and Content.item("art:photo.3").is_empty(), "a missing one can not")
	for file in DirAccess.get_files_at(Album.folder(place)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Album.folder(place) + file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Album.folder(place)))
	# Seasons.
	check(s.season(1).id == "spring" and s.season(16).id == "summer" and s.season(31).id == "autumn" and s.season(46).id == "winter" and s.season(61).id == "spring", "four seasons make a year")
	var spring_cooling := s.cooling()
	s.hours = 24.0 * 20
	check(is_equal_approx(s.cooling(), spring_cooling * 0.85), "summer weakens cooling")
	check(not s.story.allowed("first_snow") and s.story.allowed("ice_cream_truck"), "events follow the season")
	# Worlds: names become file names, removed worlds are kept aside.
	const Worlds := preload("res://src/core/worlds.gd")
	var count := Worlds.list().size()
	var paths := []
	for name in ["Zz test: Über Rack!", "Zz test: Über Rack!", "???"]:
		s = fresh()
		s.world.name = name
		s.world.room = "loft"
		paths.append(Worlds.new_path(name))
		check(s.save_file(paths[-1]), "world saves as " + paths[-1])
	check(paths[0] != paths[1] and paths.all(func(p): return p.begins_with(Worlds.FOLDER) and p.ends_with(".json")), "every world gets its own file")
	check(Worlds.list().size() == count + 3 and Worlds.list().any(func(w): return w.name == "Zz test: Über Rack!" and w.room == "Bedroom" and w.day == 1), "worlds are listed with their name")
	var back := Sim.new(1)
	check(back.load_file(paths[0]) and back.world.room == "loft" and back.world.design == "cards", "the look is saved with the world")
	for path in paths:
		Worlds.remove(path)
	check(Worlds.list().size() == count, "removed worlds leave the list")
	for file in DirAccess.get_files_at(Worlds.REMOVED):
		if file.begins_with("zz-test") or file.begins_with("world-"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Worlds.REMOVED + file))

	# Specialties.
	const KNOWN := ["need_cores", "need_tb", "need_gpu", "need_mbps", "demand", "income", "growth", "power", "lease_days", "lease_rate", "lease_reputation"]
	for path in Content.specialties():
		check(Content.paths().has(path), "specialty path exists: " + path)
		for level in Content.specialties()[path]:
			check(Content.specialties()[path][level].size() == 2 and int(level) <= Sim.PATH_LEVELS.size(), "two options at %s %s" % [path, level])
			for option in Content.specialties()[path][level]:
				for key in option.effects:
					check(key in KNOWN or Content.incidents().has(key.trim_prefix("incident_")), "effect is used: " + key)
	s = fresh()
	setup_laptop(s)
	check(s.open_specialty("hosting") == 0 and not s.pick_specialty("hosting", 0), "no specialty at level 1")
	s.path_xp.hosting = Sim.PATH_LEVELS[4]
	check(s.open_specialty("hosting") == 2, "lowest open level comes first")
	s.units.game_servers = 1
	s.customers.game_servers = 5.0
	var cores: float = s.demand().cores
	check(s.pick_specialty("hosting", 0) and is_equal_approx(s.demand().cores, cores * 0.8), "lean code lowers the need for cores")
	before = s.path_bonus("hosting")
	check(s.open_specialty("hosting") == 4 and s.pick_specialty("hosting", 0) and is_equal_approx(s.path_bonus("hosting"), before * 1.15), "premium support pays more")
	check(s.open_specialty("hosting") == 0 and is_equal_approx(s.edge("income", "storage"), 1.0), "other paths are untouched")
	var copy := Sim.new(1)
	copy.from_save(JSON.parse_string(JSON.stringify(s.to_save())))
	check(is_equal_approx(copy.demand().cores, cores * 0.8) and copy.open_specialty("hosting") == 0, "specialties survive saving")

	# Trouble comes rarely, and never twice in a row.
	var often := {}
	for how in ["rare", "some", "often"]:
		s = fresh()
		setup_laptop(s)
		s.room = 2
		s.buy("shelf", 4)
		s.money = 1.0e6
		s.buy("shelf", 4)
		for n in 4: s.place_furniture("shelf", n, 3, 0)
		s.buy("mini_pc", 12)
		s.install_all("mini_pc")
		s.world.trouble = how
		s.story.state.next = INF      # Stories may break things whenever they like.
		often[how] = 0
		var last_one := -99.0
		var gap := 99.0
		s.incident_started.connect(func(_x): often[how] += 1)
		for turn in 24 * 150:
			s.advance(1.0)
			if not s.incidents.is_empty():
				gap = minf(gap, s.hours - last_one)
				last_one = s.hours
				s.end_incident(s.incidents[0].uid, true)
		check(gap > float(Sim.TROUBLE[how][1]) * 24.0 - 1.5, "quiet days after every problem (%s, %.0f hours)" % [how, gap])
	check(often.rare < often.some and often.some < often.often and often.some < 22, "how often things break is up to you: %s in 150 days" % [often])

	# A team that copes.
	s = fresh()
	setup_laptop(s)
	check(not s.team_copes(), "alone, every problem is yours")
	s.staff.technician = true
	var broken: Dictionary = s.start_incident("isp")
	check(s.team_copes() and s.in_good_hands(broken.uid), "a technician takes it")
	var said := []
	s.message.connect(func(words, _k): said.append(words))
	for turn in 200:
		if not s.incidents.is_empty(): s._step_staff(0.25)
	check(s.incidents.is_empty() and said.is_empty() and s.stats.incidents_fixed == 1, "the repair counts, and nobody makes a fuss")
	for problem in ["isp", "attack", "breaker"]: s.start_incident(problem)
	check(not s.team_copes(), "three problems are too much for one technician")

	# The world map.
	const Geo := preload("res://src/core/geo.gd")
	var land := 0
	for x in Geo.GRID.x: for y in Geo.GRID.y: land += int(Geo.image().get_pixel(x, y).r > 0.5)
	check(land > Geo.GRID.x * Geo.GRID.y * 0.2 and land < Geo.GRID.x * Geo.GRID.y * 0.45, "about a third of the map is land (%d dots)" % land)
	for id in Content.sites():
		var at: Vector2 = Geo.site_spot(Content.sites()[id]) * Vector2(Geo.GRID)
		var near := false
		for dx in [-1, 0, 1]: for dy in [-1, 0, 1]: near = near or Geo.image().get_pixel(clampi(int(at.x) + dx, 0, Geo.GRID.x - 1), clampi(int(at.y) + dy, 0, Geo.GRID.y - 1)).r > 0.5
		check(near, "this city stands on land: " + id)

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

## Buying a place and moving there are two steps.
func _place_tests() -> void:
	var s := fresh()
	setup_laptop(s)
	s.money = 2999.0
	check(not s.buy_place() and s.owned_room == 0 and not s.can_travel(1), "a place costs its full price")
	s.money = 60000.0
	check(not s.travel(1) and s.room == 0, "nobody moves into a place they do not own")
	check(s.buy_place() and s.owned_room == 1 and s.room == 0 and is_equal_approx(s.money, 57000.0), "buying pays and leaves the lab where it is")
	check(is_zero_approx(s.income().costs.rent), "rent starts with the move, not with the keys")
	check(not s.buy_place() and is_equal_approx(s.money, 57000.0), "one new place at a time")
	check(s.goal_progress()[1] > 0.0, "a goal about a room still counts")
	check(not s.travel(2) and not s.travel(0) and not s.travel(5), "only the next place can be reached")
	s.advance(24.0 * 13.0)
	var copy := Sim.new(3)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.owned_room == 1 and copy.room == 0 and copy.can_travel(1), "the keys survive saving")
	check(s.travel(1) and s.room == 1 and s.owned_room == 1 and s.income().costs.rent == 8.0, "travelling moves the lab and starts the rent")
	check(s.days_in(0) == [1, 14] and s.days_in(1).is_empty(), "the map knows how long you lived somewhere")
	check(s.move_room() and s.room == 2 and s.owned_room == 2, "buying and moving in one go still works")
	s.money = 1.0e6
	check(s.buy_place() and s.move_room() and s.room == 3 and s.owned_room == 3, "a place that was bought before is not paid twice")

	# A save from before the map.
	var old: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	old.erase("owned_room")
	old.erase("homes")
	copy = Sim.new(3)
	check(copy.from_save(old) and copy.room == 3 and copy.owned_room == 3 and not copy.can_travel(4), "older saves own the room they are in")
	check(copy.days_in(1).is_empty() and copy.homes.size() == 1, "and do not make up any dates")
	old.owned_room = 9
	check(not Sim.new(3).from_save(old), "a save with a place that does not exist is refused")
	old.owned_room = 3
	old.homes = {"garage": "soon"}
	check(not Sim.new(3).from_save(old), "and so is one with broken dates")
	var city: Dictionary = Content.table("city")
	for r in Content.rooms():
		check(city.places.has(r.id) and city.places[r.id].has_all(["at", "size", "area"]), "the map knows the " + r.id)
		if r.id != "bedroom": check(city.places[r.id].has("ride"), "there is a ride to the " + r.id)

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
	s.hire("helper")
	for id in ["personal_sites", "photo_backup", "render"]: s.add_unit(id)
	s.lease_offers = [Content.leases()[0].duplicate(true).merged({"uid": 900, "expires": 9999.0, "days_total": 9})]
	s.sign_lease(900)
	s.advance(100.0)
	s.story._ask("price_hike")
	s.story.choose(1)
	return s

## A lab in one of the later rooms with plenty of cash and nothing in it.
func big_lab(room: int) -> Sim:
	var s := fresh()
	s.room = room
	s.money = 1.0e9
	s.reputation = 100.0
	return s

func _late_game_tests() -> void:
	# Every room can be reached, is a step up, and leaves the old corner free.
	for n in range(1, Content.rooms().size()):
		var r: Dictionary = Content.rooms()[n]
		var last: Dictionary = Content.rooms()[n - 1]
		check(r.price > last.price and r.power > last.power and r.size[0] > last.size[0] and r.money_scale > last.money_scale, "room is a step up: " + r.id)
		for t in r.things:
			for c in Sim.Fixtures.cells(t.size, int(t.at[0]), int(t.at[1]), 0):
				check(c.x < r.size[0] and c.y < r.size[1] and c != Vector2i(0, 0) and c != Vector2i(1, 0), "%s stands inside and leaves the desk corner free: %s" % [t.id, r.id])
	var s := fresh()
	setup_laptop(s)
	s.money = 1.0e9
	while not s.next_room().is_empty():
		check(s.move_room(), "moves into the next room")
	check(s.room == 5 and s.devices.size() == 1 and s.furniture.size() == 1, "the old desk makes it to the data center")
	check(not s.move_room(), "no room after the last one")

	# Every problem can start and be fixed, and precautions named by problems exist.
	var covers := {}
	for table in [Content.hardware(), Content.furniture(), Content.upgrades(), Content.staff()]:
		for id in table:
			for kind in Sim._protects(table[id]): covers[kind] = true
	for id in Content.incidents():
		var def: Dictionary = Content.incidents()[id]
		check(not def.has("protect") or (covers.has(def.protect) and def.has("covered")), "precaution exists: " + id)
		s = big_lab(4)
		s.buy("kit_storage")
		s.place_furniture("kit_storage", 4, 4, 0)
		s.add_unit("photo_backup")
		check(not s.start_incident(id).is_empty() and s.incidents.size() == 1, "problem can start: " + id)
		s.pay_fix(s.incidents[0].uid)
		check(s.incidents.is_empty(), "problem can be fixed: " + id)

	# A ready-made rack becomes a normal rack with everything in it.
	s = big_lab(4)
	for kit in ["kit_compute", "kit_storage", "kit_gpu"]:
		var parts: float = Content.furniture()[Content.furniture()[kit].becomes].price
		var slots := 0
		for part in Content.furniture()[kit].contains:
			parts += Content.hardware()[part].price
			slots += int(Content.hardware()[part].slots)
		check(Content.furniture()[kit].price > parts, "ready-made costs a little extra: " + kit)
		check(slots <= Content.furniture()[Content.furniture()[kit].becomes].slots, "contents fit: " + kit)
	s.buy("kit_gpu")
	check(s.place_furniture("kit_gpu", 5, 5, 0) and s.furniture[-1].type == "full_rack", "ready-made rack placed")
	check(s.stat("gpus") == 24.0 and s.devices.size() == 4 and s.furniture[-1].slots.count(0) == 0, "ready-made rack is full")
	check(is_equal_approx(s.power_used(), Sim.item_watts("kit_gpu")), "its power was known up front")
	check(s.heat() < s.power_used(), "liquid cooling keeps heat out of the room")
	s.room = 1
	check(not s.buy("kit_compute"), "ready-made racks wait for the office")

	# Totals are kept between steps, so every change has to reach them.
	s = big_lab(4)
	s.buy("full_rack")
	s.place_furniture("full_rack", 4, 4, 0)
	s.buy("server_2u", 9)
	check(s.install_all("server_2u") == 7 and s.inventory.server_2u == 2, "place all fills the rack and keeps the rest")
	check(s.capacity().cores == 7 * 72.0, "capacity follows placement")
	var victim: int = s.furniture[-1].slots[0]
	s.start_incident("crash", victim)
	check(s.capacity().cores == 6 * 72.0 and s.stat("cores") == 7 * 72.0, "capacity follows a crash")
	s.pay_fix(s.incidents[0].uid)
	check(s.capacity().cores == 7 * 72.0, "capacity follows the repair")
	s.unmount(victim)
	check(s.capacity().cores == 6 * 72.0, "capacity follows removal")
	s.store_furniture(s.furniture[-1].uid)
	check(s.capacity().cores == 0.0 and s.devices.is_empty(), "capacity follows an empty floor")
	var cash := s.money
	s.sell("server_2u", 99)
	check(not s.inventory.has("server_2u") and is_equal_approx(s.money - cash, 9 * 3900 * 0.5), "selling in bulk stops at what is there")

	# Switches stretch the internet plan, up to a point.
	s = big_lab(4)
	s.buy("full_rack")
	s.place_furniture("full_rack", 4, 4, 0)
	var plan: float = s.capacity().mbps
	s.buy("switch", 7)
	s.install_all("switch")
	check(is_equal_approx(s.capacity().mbps, plan * 2.0), "only five switches count")

	# Staff.
	s = big_lab(3)
	setup_laptop(s)
	check(not s.hire("night_crew"), "night crew waits for the warehouse")
	check(s.hire("technician") and not s.hire("technician"), "hired once")
	check(s.income().costs.staff == Content.staff().technician.daily, "wages are paid")
	var a := s.start_incident("isp")
	var b := s.start_incident("attack")
	var c := s.start_incident("audit")
	s.advance(0.5)
	check(s.staff_jobs.size() == 2 and s.staff_on(a.uid) and s.staff_on(b.uid) and not s.staff_on(c.uid), "technician handles two repairs at once")
	s.advance(a.hours / 1.5 + 1.0)
	check(s.find_incident(a.uid).is_empty() and s.find_incident(b.uid).is_empty(), "technician finishes both, faster than you")
	s.dismiss("technician")
	check(s.staff_jobs.is_empty() and s.income().costs.staff == 0.0, "letting someone go stops wages and work")
	var demand := s.market("streaming")
	s.hire("sales")
	check(is_equal_approx(s.market("streaming"), demand * 1.15), "sales lead raises demand")
	var bill: float = s.income().costs.power
	s.hire("facilities")
	check(is_equal_approx(s.income().costs.power, bill * 0.8), "facilities manager lowers the power bill")

	# The generator covers both kinds of power cut, and precautions absorb problems.
	s = big_lab(3)
	setup_laptop(s)
	check(not s.protected("grid") and not s.protected("power"), "no cover without a generator")
	s.buy("generator")
	s.place_furniture("generator", 5, 5, 0)
	check(s.protected("grid") and s.protected("power"), "generator covers the building")
	for id in ["second_line", "binder", "pumps"]: s.buy_upgrade(id)
	s.buy("shelf", 9)
	for n in 9: s.place_furniture("shelf", n, 3, 0)
	s.buy("mini_pc", 27)
	s.install_all("mini_pc")
	s.hire("technician")
	s.world.trouble = "often"
	s.advance(24.0 * 60)
	check(s.stats.covered > 3, "precautions absorb problems")

	# A cooling failure halves the cooling.
	s = big_lab(3)
	var cold := s.cooling()
	s.start_incident("cooling_fail")
	check(is_equal_approx(s.cooling(), cold * 0.5), "cooling failure halves cooling")

	# One quantum computer, and a research lab that never runs out of levels.
	s = big_lab(5)
	check(s.buy("quantum") and not s.buy("quantum"), "one quantum computer is plenty")
	var bonus := s.path_bonus("ai")
	s.place_furniture("quantum", 5, 5, 0)
	check(is_equal_approx(s.path_bonus("ai"), bonus * 1.1), "quantum computer raises income")
	var first := s.upgrade_price("research")
	check(s.buy_upgrade("research") and s.buy_upgrade("research"), "research can be bought again")
	check(s.upgrade_price("research") > first * 1.5 and is_equal_approx(s.perk("income_bonus"), 0.1), "research adds up and gets pricier")
	check(s.buy_upgrade("binder") and not s.buy_upgrade("binder"), "normal improvements are bought once")

	# The last goal repeats with a higher target.
	s.goal_index = Content.goals().size() - 1
	var g := s.current_goal()
	s.goal_index += 3
	check(s.current_goal().goal > g.goal * 2.0 and not "{" in s.current_goal().text, "goals never run out")
	check(Sim.commas(999999.0) == "999,999" and Sim.commas(1250000.0) == "1.25M" and Sim.commas(-2.5e9) == "-2.50B" and Sim.commas(2.4e7) == "24M", "long numbers get short")

	# A big lab survives saving, and an old save with the one helper still loads.
	s = big_lab(4)
	for n in 12:
		s.buy("kit_compute")
		s.place_furniture("kit_compute", n, 3, 0)
	s.hire("night_crew")
	s.hire("sales")
	s.buy_upgrade("circuit")
	s.path_xp.hosting = 900000.0
	s.add_units("national", 3)
	s.start_incident("forklift")
	s.advance(30.0)
	var t := Sim.new(1)
	check(t.from_save(plain(s)) and plain(t) == plain(s), "big lab round trip is exact")
	check(t.staff.has("night_crew") and is_equal_approx(t.power_max(), s.power_max()) and t.capacity() == s.capacity(), "staff and totals survive loading")
	t.advance(24.0)
	var old: Dictionary = plain(fresh())
	old.erase("staff")
	old.erase("staff_jobs")
	old.stats.erase("covered")
	old.upgrades = {"helper": true, "circuit": true}
	old.helper_job = {"kind": "fix", "label": "Fiber", "total": 4.0, "left": 2.0, "ref": 77}
	t = Sim.new(1)
	check(t.from_save(old) and t.staff.has("helper") and not t.upgrades.has("helper") and t.staff_jobs.size() == 1, "old helper becomes an employee")
	t.advance(24.0 * 5)
	check(t.stats.covered >= 0, "old statistics get their new entries")

## People: every look is complete, bad ones are repaired, and the look is saved with the world.
func _look_tests() -> void:
	var usual := Looks.default_look()
	check(Looks.clean(usual) == usual, "the default look is valid")
	for part in usual:
		check(Looks.options(part).size() >= 3, "there is a choice of " + part)
	for row in Looks.data().rows:
		check(usual.has(row.get("shape", "skin")) and usual.has(row.get("color", "skin")), "editor row works: " + row.name)
	for outfit in Looks.data().outfits:
		check(Looks.clean(usual.merged(outfit, true)) == usual.merged(outfit, true), "outfit uses known colors")
	for junk in [null, 7, "x", [], {"hair": "mullet", "skin": 4, "hat": null, "wings": "big"}]:
		check(Looks.clean(junk) == usual, "a broken look becomes the default: %s" % [junk])
	check(Looks.clean({"hair": "bun"}) == usual.merged({"hair": "bun"}, true), "good parts of a broken look stay")
	var seen := {}
	for n in range(1, 200):
		var look := Looks.random_look(n)
		check(Looks.clean(look) == look, "random look is valid: %d" % n)
		seen[look.hair] = true
	check(seen.size() == Looks.options("hair").size(), "random looks use every hair style")
	# Clothes that come with awards.
	var awards := Content.achievements().map(func(a): return a.id)
	var gifts := 0
	for part in Looks.data().shapes:
		for o in Looks.options(part):
			if not o.has("earn"): continue
			gifts += 1
			check(o.earn in awards, "%s comes with an award that exists" % o.name)
			check(not Looks.is_open(part, o.id, []) and Looks.is_open(part, o.id, [o.earn]), "%s is locked until it is earned" % o.name)
			check(Looks.rewards(o.earn).any(func(r): return r.name == o.name), "the award knows about " + o.name)
	check(gifts >= 10, "there are clothes to earn")
	for n in range(1, 60):
		var plain := Looks.random_look(n)
		check(Looks.only_earned(plain, []) == plain, "random look %d wears nothing locked" % n)
	var king := usual.merged({"hat": "crown", "extra": "cape"}, true)
	check(Looks.clean(king) == king and Looks.only_earned(king, ["number_one"]).hat == "crown" and Looks.only_earned(king, ["number_one"]).extra == "none", "locked clothes can be taken off again")
	check(Looks.random_look(5) == Looks.random_look(5) and Looks.random_look(5) != Looks.random_look(6), "a seed always gives the same look")
	var lines: Dictionary = Content.table("chatter")
	for job in Content.staff():
		check(Looks.crew_look(job) == Looks.crew_look(job) and lines.crew.has(job), "employee has a look and something to say: " + job)
	check(Looks.crew_look("night_crew", 0) != Looks.crew_look("night_crew", 1), "the night crew are different people")

	var s := fresh()
	s.character = Looks.random_look(9)
	var t := Sim.new(1)
	check(t.from_save(plain(s)) and t.character == s.character, "the look is saved")
	var old: Dictionary = plain(s)
	old.erase("character")
	check(Sim.new(1).from_save(old), "a save from before characters loads")
	for junk in ["nobody", 3, {"hair": "mullet"}]:
		old.character = junk
		t = Sim.new(1)
		check(t.from_save(old.duplicate(true)) and t.character == usual, "a strange look never blocks a save: %s" % [junk])

func _save_tests() -> void:
	clean_up()
	# Every kind of moment survives saving and loading, and the game goes on from there.
	var s := busy_lab()
	s.incidents.clear()
	s.jobs.clear()
	s.staff_jobs.clear()
	s.gig_offers = [{"uid": s.uid(), "name": "Test", "hours": 6, "expires": 9999.0, "pay": 30.0}]
	s.take_gig(s.gig_offers[0].uid)
	s.advance(2.0)
	s.incidents.clear()
	s.start_incident("crash", s.furniture[0].slots[0])
	s.start_incident("bad_update", "personal_sites")
	s.start_incident("isp")
	s.diy_fix(s.incidents[1].uid)
	s.advance(0.5)
	check(s.staff_jobs.size() == 1 and s.jobs.size() == 2, "helper and player both at work")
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
	check(Content.incidents().values().all(func(d): return d.short.length() <= mini(60, d.text.length())), "a problem card needs one short line")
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

## Things that keep the game fair and light on clicks, found with tests/human_bot.gd.
func _comfort_tests() -> void:
	# A problem nobody answers is picked up by the character after half a day.
	var s := fresh()
	var lap := setup_laptop(s)
	var i := s.start_incident("crash", lap)
	check(not s.needs_you(), "a brand new problem gives employees a moment")
	s.advance(1.0)
	check(s.needs_you(), "an unanswered problem waits for the player")
	s.advance(Sim.SELF_START_HOURS)
	check(s.on_it(i.uid) and not s.needs_you(), "the character starts on it alone")
	s.advance(8.0)
	check(s.find_incident(i.uid).is_empty(), "and finishes it")

	# Selling can be taken back, but only while the money is still there.
	s = fresh()
	s.inventory.nas = 3
	var cash := s.money
	check(is_equal_approx(s.sell("nas", 5), 690.0) and s.undo_sale(), "a sale can be undone")
	check(s.inventory.nas == 3 and is_equal_approx(s.money, cash) and not s.undo_sale(), "undo gives everything back, once")
	s.sell("nas", 3)
	s.money = 10.0
	check(not s.undo_sale() and s.money == 10.0, "spent money cannot be given back")

	# Shutting a service down ends its problem. Customers come back only when nothing was broken.
	s = fresh()
	setup_laptop(s)
	s.add_unit("personal_sites")
	s.customers.personal_sites = 9.0
	s.remove_unit("personal_sites")
	s.add_unit("personal_sites")
	check(s.customers.personal_sites > 8.0, "a slip of the mouse does not lose the customers")
	s.start_incident("bad_update", "personal_sites")
	s.remove_unit("personal_sites")
	check(s.incidents.is_empty(), "a closed service has no bad update")
	s.add_unit("personal_sites")
	check(s.customers.personal_sites == 1.0, "closing is not a free repair")

	# An internet line is paid for once.
	s = fresh()
	s.money = 180.0
	check(s.set_internet(1) and s.set_internet(0) and s.set_internet(1) and is_zero_approx(s.money), "switching back and forth costs nothing extra")

	# The forecast for the next room matches what happens.
	s = busy_lab()
	s.money = 1.0e6
	for problem in s.incidents.duplicate(): s.end_incident(problem.uid, true)
	var forecast := s.net_after_move()
	s.move_room()
	check(absf(s.income().net - forecast) < 1.0, "the income after a move is known before (%.1f, %.1f)" % [forecast, s.income().net])

	# People at a desk.
	s = big_lab(3)
	s.buy("kit_compute")
	s.place_furniture("kit_compute", 5, 3, 0)
	s.lease_offers = [Content.leases()[0].duplicate(true).merged({"uid": 900, "expires": 9999.0, "days_total": 9})]
	s.hire("front_desk")
	s.set_paused("front_desk", true)
	s.advance(7.0)
	check(s.leases.is_empty(), "the front desk can be told to wait")
	s.set_paused("front_desk", false)
	s.advance(7.0)
	check(s.leases.size() >= 1, "the front desk signs tenants")
	s.set_internet(3)
	s.hire("sales")
	s.add_unit("personal_sites")
	var expect := s.wanted_units("personal_sites")
	s.advance(7.0)
	check(expect > 0 and s.units.get("personal_sites", 0) > 1 and s.wanted_units("personal_sites") <= 1, "sales launches more of what sells")
	check(s.units.keys() == ["personal_sites"], "but never starts something the player did not pick")
	check(s.fits({"cores": 0, "tb": 0, "gpu": 0, "mbps": 0}), "and never promises more than there is")

	# Goals: nothing done is asked again, nothing sold blocks the list.
	for g in Content.goals():
		check(g.has_all(["text", "hint", "stat", "goal", "reward"]), "goal is complete: " + g.text)
	s = fresh()
	setup_laptop(s)
	s.mount("usb_drive", s.furniture[0].uid, 1)
	s.add_unit("personal_sites")
	s.advance(0.5)
	check(s.goal_index == 3, "goals that are already done pass at once")
	s.stats.gigs_done = 1
	s.advance(0.5)
	s.stats.gigs_done = 0
	check(s.goals_met.has("Finish a side gig"), "a goal done early is remembered")
	s = fresh()
	s.goal_index = 5
	s.inventory.nas = 1
	s.mount("nas", s.furniture[0].uid, 0)
	s.advance(0.5)
	check(s.goal_index == 6, "a goal accepts other ways to reach it")
	check(s.goal_progress() == [0.0, 25.0], "progress counts toward the goal")
	s = fresh()
	s.room = 1
	s.goal_index = 8
	s.path_xp.hosting = Sim.PATH_LEVELS[2]
	s.stats.leases_signed = 1
	s.advance(0.5)
	check(s.current_goal().text == "Run a full-size rack server", "goals of the old room do not follow the player (%s)" % s.current_goal().text)

	# Sites are the late reason to go on.
	s = big_lab(5)
	var bonus := s.path_bonus("ai")
	var price := s.site_price()
	check(s.open_site("osaka") and not s.open_site("osaka") and s.site_price() > price, "a city opens once, the next costs more")
	check(s.path_bonus("ai") > bonus, "a site adds its bonus")
	s._open_steps()
	var t := Sim.new(1)
	check(t.from_save(plain(s)) and t.sites.has("osaka") and plain(t) == plain(s), "sites are saved")
	check(not big_lab(4).open_site("osaka"), "sites wait for the data center")
	for id in Content.sites():
		check(["power_cost", "demand", "income_bonus", "lease_pay", "network"].any(func(k): return Content.sites()[id].has(k)), "site has an effect: " + id)

## Every room has its surroundings, and they never stand between the camera and the room.
## Pictures, rugs and the gallery.
func _art_tests() -> void:
	var Makers := Content.Makers
	var all: Dictionary = Makers.data()
	var names := {}
	for c in all.collection + all.gifts:
		var info := Content.item("art:" + c.id)
		check(info.get("name", "") == c.name and info.price == c.price and not names.has(c.name), "painting %s is complete" % c.name)
		names[c.name] = true
	for n in Makers.STYLES: check(not (all.nouns.get(str(n), []) as Array).is_empty(), "style %d has words for its names" % n)
	for p in all.palettes: check(p.size() == 6, "a palette has six colors")
	check(Content.item("art:99.1.1.m.1").is_empty() and Content.item("art:1.1.1.huge.1").is_empty() and Content.item("piece:boat.1.0.0").is_empty(), "nonsense is not art")
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	for n in 60:
		var a: String = Makers.new_art(dice, n % 6)
		var p: String = Makers.new_piece(dice, n % 6)
		check(Content.item(a).price > 0 and Content.item(a).name != "" and Content.item(p).price > 0 and Content.item(p).has("size"), "%s and %s make sense" % [Content.item(a).name, Content.item(p).name])
		check(str(Content.item(a)) == str(Makers._art(a)), "a painting is always the same")
	var s := fresh()
	s.money = 5000.0
	check(s.gallery.size() == 9 and s.gallery.filter(func(t): return Makers.is_art(t)).size() == 4, "the gallery opens with nine things")
	var type := "art:0.10.1.w.1"
	var power := s.power_used()
	check(s.place_problem(type) == "" and s.buy(type) and s.inventory[type] == 1, "a painting can be bought")
	check(not s.hang(type, "z1", 9.0, 1.5) and not s.hang(type, "z1", 0.0, 2.5) and not s.hang(type, "z1", 0.0, 0.2), "it has to fit on the wall")
	var cozy: float = s.sums().comfort
	check(s.hang(type, "z1", 0.0, 1.5) and s.art.size() == 1 and not s.inventory.has(type), "it hangs")
	check(s.sums().comfort > cozy and s.power_used() == power, "it makes the room nicer and needs no power")
	s.buy(type)
	check(not s.can_hang(type, "z1", 0.5, 1.5) and s.can_hang(type, "z1", 1.4, 1.5) and s.can_hang(type, "x1", 0.0, 1.5), "two pictures do not overlap")
	check(s.move_art(s.art[0].uid, "z1", 0.1, 1.5) and s.art[0].along == 0.1, "it moves a little, over its own old place")
	var copy := Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.art.size() == 1 and str(copy.gallery) == str(s.gallery), "pictures and the gallery are saved")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	bad.art[0].wall = "roof"
	check(not Sim.new(8).from_save(bad), "a picture on no wall is refused")
	s.take_down(s.art[0].uid)
	check(s.art.is_empty() and s.inventory[type] == 2, "it goes back into the boxes")
	# Neon signs.
	var sign: String = Makers.neon("  Hello, Wörld 🐈!  ", "teal")
	check(Content.item(sign).words == "Hello, Wörld 🐈!" and Content.item(sign).neon == "teal" and Content.item(Makers.neon("", "teal")).is_empty(), "a neon sign says what the player wrote")
	check(Content.item(Makers.neon("a very long sentence about cables", "pink")).words.length() == 16 and Content.item("art:neon.pink.zz").is_empty(), "it has an end")
	s.money = 500.0
	check(s.buy(sign) and s.hang(sign, "x1", 0.0, 1.5) and s.money == 380.0, "it can be bought and hung up")
	copy = Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.art[-1].type == sign, "a sign is saved")
	s.take_down(s.art[-1].uid)
	s.inventory.erase(sign)
	# The gallery.
	var one: String = s.gallery[-1]
	s.money = 1.0
	check(not s.buy_unique(one) and not s.ask_gallery(), "nothing is free in the gallery")
	s.money = 1.0e6
	check(s.buy_unique(one) and not s.gallery.has(one) and s.inventory[one] == 1 and not s.buy_unique(one), "there is only one of each")
	copy = Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.inventory[one] == 1, "a unique piece is saved")
	var before := str(s.gallery)
	check(s.ask_gallery() and str(s.gallery) != before and s.gallery.size() == 9, "asking brings new things")
	before = str(s.gallery)
	s.advance(24.0 * (Sim.GALLERY_DAYS + 1))
	check(str(s.gallery) != before, "and time does it, too")
	# Rugs lie under everything.
	var rug: String = Content.decor().keys().filter(func(t): return Sim.is_flat(t) and Content.item(t).size[0] == 2 and Content.item(t).size[1] == 1)[0]
	s = fresh()
	s.money = 5000.0
	s.inventory.merge({rug: 2, "beanbag": 1}, true)
	check(s.place_furniture(rug, 1, 3, 0) and s.place_furniture("beanbag", 1, 3, 0), "furniture stands on a rug")
	check(not s.can_place(rug, 1, 3, 0), "but a rug does not lie on a rug")
	check(s.room == 0 and s.inventory.get(rug, 0) == 1, "one rug is left")
	# Moving takes the pictures down.
	s.inventory[type] = 1
	s.hang(type, "z1", 0.0, 1.5)
	s.money = 1.0e6
	s.move_room()
	check(s.art.is_empty() and s.inventory.get(type, 0) == 1, "pictures come along in their boxes")

## Walls and floors: bought once, chosen per room, saved, and never a reason to lose a save.
func _surface_tests() -> void:
	var Surfaces := preload("res://src/core/surfaces.gd")
	var names := {}
	for part in Surfaces.PARTS:
		check(Surfaces.all(part).size() >= 10, "there is a choice for the %s" % part)
		for id in Surfaces.all(part):
			var info := Surfaces.info(id)
			check(info.has_all(["name", "price", "tier", "comfort", "kind", "colors", "blurb"]) and info.kind >= 30 and info.price >= 40 and info.comfort <= 6, "%s is complete" % id)
			check(info.colors.all(func(c): return Color.html_is_valid(c)) and not names.has(id) and not names.has(info.name), "%s has real colors and its own name" % id)
			names[id] = true
			names[info.name] = true
			check(Surfaces.all(part).values().all(func(o): return o.tier >= info.tier or o.price < info.price), "%s costs more than everything from smaller rooms" % id)
	var s := fresh()
	s.money = 100.0
	check(s.painter.used("wall") == "" and s.painter.comfort() == 0.0, "a room starts with its own look")
	check(not s.painter.buy("stars") and not s.painter.buy("marble") and not s.painter.buy("nonsense") and not s.painter.use("sage"), "no money, no room, no such thing, not yours")
	var cozy: float = s.sums().comfort
	check(s.painter.buy("sage") and s.money == 60.0 and s.painter.used("wall") == "sage" and s.painter.used("floor") == "", "buying puts it on the walls")
	check(s.sums().comfort == cozy + 2.0, "and makes the room nicer")
	check(not s.painter.buy("sage") and s.money == 60.0, "nobody pays twice")
	s.painter.restore("wall")
	check(s.painter.used("wall") == "" and s.sums().comfort == cozy and s.painter.use("sage") and s.money == 60.0, "going back and forth is free")
	s.money = 1.0e6
	s.painter.buy("cork")
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	var copy := Sim.new(8)
	check(copy.from_save(data.duplicate(true)) and copy.painter.used("wall") == "sage" and copy.painter.used("floor") == "cork" and copy.painter.owns("sage"), "walls and floor are saved")
	# Saves from before, and saves from a version with other looks.
	var old: Dictionary = data.duplicate(true)
	old.erase("surfaces")
	old.erase("painted")
	copy = Sim.new(8)
	check(copy.from_save(old) and copy.painter.used("wall") == "" and copy.surfaces.is_empty(), "older saves keep their rooms")
	var odd: Dictionary = data.duplicate(true)
	odd.surfaces["lava"] = true
	odd.painted = {"bedroom": {"wall": "lava", "floor": "sage", "roof": "sage"}, "garage": {"wall": "stars"}, "moon": {"wall": "sage"}, "office": 3}
	copy = Sim.new(8)
	check(copy.from_save(odd) and not copy.surfaces.has("lava") and str(copy.painted) == str({"bedroom": {}, "garage": {}}), "unknown looks are left out")
	var broken: Dictionary = data.duplicate(true)
	broken.painted = []
	check(not Sim.new(8).from_save(broken), "a list in the wrong place is refused")
	# Every room is a new start, and what was bought comes along.
	s.move_room()
	check(s.painter.used("wall") == "" and s.painter.owns("sage") and s.painter.use("sage") and s.painted.bedroom.floor == "cork", "a new room has its own walls")

## Colors and light strips on racks and desks.
func _color_tests() -> void:
	for part in Sim.Colors.PARTS:
		for id in Sim.Colors.all(part):
			var c: Dictionary = Sim.Colors.all(part)[id]
			check(c.has_all(["name", "factor", "tier", "color"]) and Color.html_is_valid(c.color), "color is complete: " + id)
	var s := fresh()
	s.money = 100.0
	var desk: Dictionary = s.furniture.filter(func(f): return f.type == "desk")[0]
	check(s.colors.put(desk.uid, "paint", "mint") and desk.paint == "mint" and is_equal_approx(s.money, 90.0), "a desk gets a color for a tenth of its price")
	check(not s.colors.put(desk.uid, "paint", "mint") and not s.colors.put(desk.uid, "paint", "gold") and not s.colors.put(desk.uid, "paint", "plaid") and is_equal_approx(s.money, 90.0), "no paying twice, and nothing that is not for sale here")
	check(s.colors.put(desk.uid, "strip", "blue") and not Sim.Colors.fits("fan", "strip") and Sim.Colors.fits("fan", "paint") and not Sim.Colors.fits("beanbag", "paint"), "racks and desks shine, fans do not, decor keeps its own colors")
	var copy := Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.find_furniture(desk.uid).get("paint", "") == "mint" and copy.find_furniture(desk.uid).get("strip", "") == "blue", "colors are saved")
	var odd: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	for f in odd.furniture: f.paint = "plaid"
	copy = Sim.new(8)
	check(copy.from_save(odd) and not copy.furniture[0].has("paint"), "an unknown color is no reason to refuse a save")
	s.store_furniture(desk.uid)
	copy = Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.packed_looks.has("desk"), "a colored desk stays colored in its box")
	var placed := false
	for x in 5:
		for y in 4: placed = placed or s.place_furniture("desk", x, y, 0)
	check(placed and s.furniture[-1].get("paint", "") == "mint" and s.packed_looks.is_empty(), "and when it comes out again")
	s.money = 1000.0
	s.inventory.shelf = 2
	for x in 5:
		for y in 4:
			if s.inventory.get("shelf", 0) > 0: s.place_furniture("shelf", x, y, 0)
	var shelves := s.furniture.filter(func(f): return f.type == "shelf")
	check(shelves.size() == 2 and s.colors.others(shelves[0]).is_empty(), "two shelves look the same at first")
	s.colors.put(shelves[0].uid, "paint", "clay")
	var before := s.money
	check(s.colors.others(shelves[0]).size() == 1 and s.colors.match_others(shelves[0].uid) and shelves[1].paint == "clay" and s.money == before - Sim.Colors.price("shelf", "paint", "clay"), "all of a kind get the same look with one click")
	before = s.money
	check(s.colors.put(shelves[1].uid, "paint", "") and s.money == before and not shelves[1].has("paint"), "the original look is free")

## Every animal is complete, and the texts talk about the right one.
func _pet_tests() -> void:
	var seen := {}
	for kind in Sim.Pets.kinds():
		check(kind.has_all(["id", "name", "many", "sleeps", "sound"]) and kind.coats.size() >= 4, "the %s is complete" % kind.name)
		for coat in kind.coats:
			check(coat.has_all(["id", "name", "main", "belly", "mark", "marks"]) and Color.html_is_valid(coat.main) and not seen.has(kind.id + coat.id), "coat %s, %s" % [kind.name, coat.name])
			seen[kind.id + coat.id] = true
	check(Sim.Pets.clean(null) == {"kind": "cat", "coat": "ginger"} and Sim.Pets.clean({"kind": "yeti"}) == {"kind": "cat", "coat": "ginger"} and Sim.Pets.clean({"kind": "fox", "coat": "plaid"}).coat == "red", "an unknown pet becomes one we know")
	var before := JSON.stringify(Content.events()) + JSON.stringify(Content.incidents()) + JSON.stringify(Content.decor())
	var events := Content.events()
	Sim.Pets.speak({"kind": "penguin", "coat": "king"})
	check(Content.incidents().cat.name == "Penguin on the keyboard" and is_same(events, Content.events()), "the penguin is on the keyboard")
	check(Content.events().cat_returns.text.contains("It is humming.") and Content.decor().cat_tree.name == "Cat Tree", "it hums, and names of furniture stay")
	var word := RegEx.create_from_string("\\b[Cc]ats?\\b")
	for file in ["events", "achievements", "incidents", "chatter", "reviews"]: _no_cat(Content.table(file), word, file)
	Sim.Pets.speak({"kind": "cat", "coat": "black"})
	check(JSON.stringify(Content.events()) + JSON.stringify(Content.incidents()) + JSON.stringify(Content.decor()) == before, "and everything is about a cat again")
	var s := fresh()
	s.world.pet = {"kind": "dog", "coat": "shiba"}
	var copy := Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.world.pet == s.world.pet, "the pet is saved")
	var old: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	old.world.erase("pet")
	copy = Sim.new(8)
	check(copy.from_save(old) and copy.world.pet.kind == "cat", "older worlds have the orange cat")

func _no_cat(from: Variant, word: RegEx, where: String) -> void:
	for key in (from if from is Dictionary else range(from.size())):
		if from[key] is String:
			if from[key].contains(" ") and word.search(from[key]): check(false, "no cat in %s: %s" % [where, from[key]])
		elif from[key] is Dictionary or from[key] is Array: _no_cat(from[key], word, where)

## Things that come with a place can be moved and put away.
func _fixture_tests() -> void:
	var s := fresh()
	check(s.builtin.blocked().size() == 6 and not s.can_place("shelf", 3, 0, 0), "the bed takes its tiles")
	check(not s.builtin.can_stand("bed", 4, 0, 0) and not s.builtin.can_stand("bed", 0, 0, 0), "the bed stays in the room and off the desk")
	check(s.builtin.stand("bed", 3, 1, 0) and s.can_place("shelf", 3, 0, 0) and not s.can_place("shelf", 3, 3, 0), "the bed can stand somewhere else")
	check(s.builtin.stand("bed", 2, 2, 1) and s.builtin.blocked().has(Vector2i(4, 3)) and not s.builtin.blocked().has(Vector2i(2, 1)), "and be turned")
	var by: Transform3D = s.builtin.carried("bed")
	check((by * Vector3(3.0, 0, 3.0)).is_equal_approx(Vector3(5, 0, 4)) or (by * Vector3(3.0, 0, 3.0)).is_equal_approx(Vector3(5, 0, 2)), "what belongs to it turns with it")
	s.builtin.hang("study/poster", "x0", 0.5, 1.4)
	var copy := Sim.new(8)
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.builtin.spot("bed") == [2, 2, 1] and copy.builtin.hung("study/poster").wall == "x0", "moved things are saved")
	s.builtin.put_away("bed")
	check(s.builtin.gone("bed") and s.builtin.carried("bed") == null and s.builtin.blocked().is_empty() and s.can_place("shelf", 3, 3, 0), "without the bed there is more room")
	s.inventory.shelf = 1
	check(s.place_furniture("shelf", 3, 3, 0) and not s.builtin.bring_back("bed") and s.builtin.gone("bed"), "it does not come back on top of a shelf")
	s.store_furniture(s.furniture[-1].uid)
	check(s.builtin.bring_back("bed") and s.builtin.spot("bed") == [2, 2, 1], "it comes back to its last place")
	s.builtin.put_away("study/shelf")
	check(s.builtin.bring_back("study/shelf") and s.builtin.untouched("study/shelf"), "and leaves no trace when it never moved")
	var odd: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	odd.fixtures = {"bedroom": {"bed": 3, "study/poster": {"wall": "roof", "along": 1, "up": 1}}, "moon": {}}
	check(copy.from_save(odd) and copy.fixtures == {"bedroom": {}}, "nonsense is forgotten")
	odd.erase("fixtures")
	check(copy.from_save(odd) and copy.builtin.spot("bed") == [3, 0, 0], "a save from before has everything in its place")
	s = big_lab(1)
	var pic := "art:" + str(Content.Makers.data().collection[0].id)
	s.art = [{"uid": s.uid(), "type": pic, "wall": "z0", "along": 1.0, "up": 1.4}, {"uid": s.uid(), "type": pic, "wall": "z0", "along": -1.0, "up": 1.4}]
	check(copy.from_save(JSON.parse_string(JSON.stringify(s.to_save()))) and copy.art.size() == 1 and copy.inventory.get(pic, 0) == 1, "no picture hangs on the new door to the house")
	s.builtin.put_away("bench")
	check(s.can_place("shelf", 5, 0, 0), "without the workbench a shelf fits there")

func _outside_tests() -> void:
	for room in Content.rooms():
		var eye := OutsideCheck.Eye.new()
		var o := OutsideCheck.make(eye, room)
		check(o.traffic.fleet.size() >= 8 and o._things.size() > 10, "there is life outside: " + room.id)
		check(o.roof_spots().size() >= 6, "the roof has room for panels: " + room.id)
		var size := Rect2(0, 0, room.size[0], room.size[1])
		var free := true
		for spot: Transform3D in o.roof_spots() + [o.yard_spot()]:
			if size.grow(0.3).has_point(Vector2(spot.origin.x, spot.origin.z)): free = false
		check(free, "panels and turbines stay out of the room: " + room.id)
		var worst := OutsideCheck.covered(o, eye, room)
		check(worst[0] == 0, "nothing outside covers the room: %s %s" % [room.id, worst])
		# Cars keep their distance, also after a while.
		var closest := INF
		for i in 1500:
			o.traffic.step(0.05)
			if i % 50: continue
			for m in o.traffic.fleet:
				if m.ahead < 0 or m.kind == "" or m.only != "": continue
				var next: RefCounted = o.traffic.fleet[m.ahead]
				if next.kind == "": continue
				closest = minf(closest, fposmod(next.s - m.s, m.way.total) - (o.traffic.HALF[m.kind] + o.traffic.HALF[next.kind]) * o.traffic.scale_all)
		check(closest > 0.0, "cars do not drive into each other: %s (%.2f)" % [room.id, closest])
		o.free()
		eye.camera.free()
		eye.free()
	for quality in ["medium", "low"]:
		for look in ["den+rain", "toybox+snow"]:
			var eye := OutsideCheck.Eye.new()
			var o := OutsideCheck.make(eye, Content.rooms()[0], look, "winter", quality)
			check(o.find_children("*", "MeshInstance3D", false, false).size() > 2, "a simpler world builds as well: %s %s" % [quality, look])
			check((quality == "low") == o.traffic.walkers.is_empty(), "people only stay at home on low quality: " + quality)
			o.free()
			eye.camera.free()
			eye.free()

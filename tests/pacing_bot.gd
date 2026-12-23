extends SceneTree
## A simple bot plays the game to check pacing. Run: godot --headless --path . -s tests/pacing_bot.gd
## Optional: -- focus=hosting|storage|ai|leasing|mix days=150 seeds=3

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
var verbose := false
const REPORT := [5, 10, 20, 40, 60, 80, 100, 120, 140, 170, 200, 230, 260, 300]
## Hardware per resource, best first. The first one the bot can afford and place is bought.
const GEAR := {"cores": ["kit_compute", "blade_chassis", "server_2u", "server_1u", "mini_pc"], "tb": ["kit_storage", "storage_4u", "storage_2u", "nas"],
	"gpu": ["kit_gpu", "gpu_liquid", "gpu_4u", "gpu_tower"]}
var focus := "mix"
var days := 150
var seeds := 3

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"focus": focus = kv[1]
			"days": days = int(kv[1])
			"seeds": seeds = int(kv[1])
			"verbose": verbose = kv[1] == "1"
	for n in seeds:
		play(n + 1)
	quit()

func play(seed_value: int) -> void:
	var s := Sim.new(seed_value)
	s.new_game()
	var marks := {}
	var broken := 0
	for d in days:
		for h in 24:
			s.advance(1.0)
			if h % 3 == 0:
				act(s)
			if not s.incidents.is_empty():
				broken += 1
		var net: float = s.income().net
		for m in [["mini_pc", s.stat("owned_mini_pc") >= 1], ["rack", s.stat("racks") >= 1], ["garage", s.room >= 1], ["1U+", s.stat("rack_servers") >= 1],
				["basement", s.room >= 2], ["office", s.room >= 3], ["warehouse", s.room >= 4], ["datacenter", s.room >= 5], ["quantum", s.owned("quantum") > 0],
				["$1k/day", net >= 1000.0], ["$10k/day", net >= 10000.0], ["$100k/day", net >= 100000.0], ["$1M/day", net >= 1.0e6]]:
			if m[1] and not marks.has(m[0]):
				marks[m[0]] = d + 1
		if REPORT.has(d + 1):
			var i := s.income()
			var u := {}
			var cap := s.capacity()
			var dem := s.demand()
			for k in cap: u[k] = roundi(100.0 * dem[k] / maxf(cap[k], 0.01))
			print("  day %3d  $%8s  net %8s/d  costs %2.0f%%  rep %3d  dev %3d  racks %2d  room %d  power %3.0f%%  used%% %s  lvls %s  leases %d" % [d + 1, Sim.commas(s.money), Sim.commas(i.net),
				100.0 * i.cost_total / maxf(i.gross, 1.0), s.reputation, s.devices.size(), s.stat("racks"), s.room, 100.0 * s.power_used() / s.power_max(), str(u.values()),
				str(["hosting", "storage", "ai", "leasing"].map(s.path_level)), s.leases.size()])
			if verbose:
				print("      placed %s\n      stored %s\n      units %s\n      paths %s" % [str(s.sums().types), str(s.inventory), str(s.units), str(i.paths.values().map(func(v): return Sim.commas(v)))])
	if s.upgrade_level("research") > 0: marks["research levels"] = s.upgrade_level("research")
	print("focus=%s seed=%d milestones(day): %s  trouble %.0f%% of hours, %d fixed, %d avoided, %d achievements" % [focus, seed_value, str(marks), 100.0 * broken / (days * 24),
		s.stats.incidents_fixed, s.stats.covered, s.achieved.size()])

func act(s: Sim) -> void:
	for path in Content.specialties():
		if s.open_specialty(path) > 0: s.pick_specialty(path, s.rng.randi() % 2)
	if s.story.state.pending != "":
		var choices: Array = s.story.definition(s.story.state.pending).choices
		var pick := s.rng.randi() % choices.size()
		s.story.choose(pick if s.story.affordable(choices[pick]) else choices.size() - 1)
	for i in s.incidents.duplicate():
		if s.money > i.cost * 6.0: s.pay_fix(i.uid)
		elif not s.staff_on(i.uid): s.diy_fix(i.uid)
	if s.jobs.is_empty() and not s.gig_offers.is_empty():
		s.take_gig(s.gig_offers[0].uid)
	for type in s.inventory.keys():
		place(s, type)
	var short := {}         ## resource -> how badly it is wanted
	if focus in ["leasing", "mix"]:
		for o in s.lease_offers.duplicate():
			if s.fits(o): s.sign_lease(o.uid)
			else: want(short, s.missing(o))
	var order := Content.services().keys()
	order.reverse()
	for id in order:
		var sv: Dictionary = s.need(id)
		if not s.service_unlocked(id): continue
		if focus != "mix" and focus != sv.path and not (sv.path == "hosting" and s.path_level(focus) == 1): continue
		while s.units.get(id, 0) * sv.cap < s.market(id) * 1.02:
			if not s.fits(sv) and not make_room(s, id):
				want(short, s.missing(sv))
				break
			s.add_unit(id)
	shop(s, short)

func want(short: Dictionary, resource: String) -> void:
	var key: String = {"cores": "cores", "storage": "tb", "GPUs": "gpu", "network": "mbps"}[resource]
	short[key] = short.get(key, 0) + 1

## Shuts down simpler work of the same path when the lab cannot grow any more.
func make_room(s: Sim, id: String) -> bool:
	if s.power_used() < s.power_max() * 0.8:
		return false
	var sv: Dictionary = s.need(id)
	for other in Content.services():
		var o: Dictionary = s.need(other)
		if o.path == sv.path and o.level < sv.level:
			while s.units.get(other, 0) > 0:
				s.remove_unit(other)
				if s.fits(sv): return true
	return false

func shop(s: Sim, short: Dictionary) -> void:
	var n := s.next_room()
	if not n.is_empty() and s.money > n.price * 1.05:
		s.move_room()
	var gross: float = s.income().gross
	for id in Content.upgrades():
		if s.money > s.upgrade_price(id) * (3.0 if gross < 5000.0 else 1.5) and id != "soundproof": s.buy_upgrade(id)
	for id in Content.staff():
		if gross > Content.staff()[id].daily * 15.0 and s.money > Content.staff()[id].price * 1.5: s.hire(id)
	if s.spare().mbps < s.capacity().mbps * 0.25:
		var next := s.internet + 1
		if next < Content.internet().size() and s.money > Content.internet()[next].setup * 1.2 and gross > Content.internet()[next].daily * 5.0:
			s.set_internet(next)
		elif s.item_unlocked("switch") and s.owned("switch") < 5 and has_home(s, "switch"):
			if s.buy("switch"): place(s, "switch")
	while (s.power_used() > s.power_max() * 0.8 or not has_floor(s, "row_ac")) and retire(s): pass
	if s.power_used() > s.power_max() * 0.8:
		modernize(s)
	if s.room >= 3 and s.owned("generator") == 0 and s.money > 60000.0 and has_floor(s, "generator"):
		if s.buy("generator"): place(s, "generator")
	if s.room == 5 and s.owned("quantum") == 0 and s.money > 5.0e7:
		if s.buy("quantum"): place(s, "quantum")
	for round in 4:
		if s.throttle() < 0.99 or s.heat() > s.cooling() * 0.97:
			for ac in ["chiller", "row_ac", "rack_ac", "portable_ac", "fan"]:
				if s.item_unlocked(ac) and s.money > Content.item(ac).price and not s.inventory.has(ac) and has_floor(s, ac) and not (ac == "chiller" and s.heat() < 90000.0):
					if s.buy(ac): place(s, ac)
					break
		if s.throttle() < 0.99:
			return
		var keys := short.keys()
		if keys.is_empty() or not buy_gear(s, keys[s.rng.randi() % keys.size()]):
			return

func buy_gear(s: Sim, key: String) -> bool:
	for w in GEAR.get(key, []):
		if not s.item_unlocked(w) or s.money < Content.item(w).price * 1.05 or s.inventory.has(w): continue
		if s.power_used() + Sim.item_watts(w) > s.power_max() * 0.84: continue
		if s.room >= 3 and Content.item(w).tier < s.room_data().tier - 1 and Content.item(w).tier < 3: continue
		if Content.is_furniture(w) and not has_floor(s, w): continue
		if not Content.is_furniture(w) and not has_home(s, w):
			var form: String = Content.item(w).form
			var rack := "mini_rack" if form == "small" else ("shelf" if form == "large" else ("full_rack" if s.item_unlocked("full_rack") else "open_rack"))
			if has_floor(s, rack) and s.money > Content.item(w).price + Content.item(rack).price and s.buy(rack): place(s, rack)
			if not has_home(s, w): continue
		if s.buy(w): place(s, w)
		return true
	return false

## Sells the piece of furniture with the cheapest contents, to make room for something better.
func retire(s: Sim) -> bool:
	if s.room < 3 or s.money < 60000.0:
		return false
	var worst := {}
	var least := 20000.0
	for f in s.furniture:
		if f.type in ["switch", "row_ac", "chiller", "generator", "quantum"]: continue
		var held := {}
		var value := 0.0
		for d in f.slots:
			if d != 0 and not held.has(d):
				held[d] = true
				value += Content.hardware()[s.devices[d].type].price if s.devices[d].type != "switch" else 99999.0
				if not s.device_incident(d).is_empty(): value += 99999.0
		if value < least:
			least = value
			worst = f
	if worst.is_empty():
		return false
	s.store_furniture(worst.uid)
	for type in s.inventory.keys():
		s.sell(type, 99)
	return true

## Sells old rack hardware that draws too much power for what it does, when there is cash for the successor.
func modernize(s: Sim) -> void:
	for pair in [["server_1u", "blade_chassis"], ["server_2u", "blade_chassis"], ["storage_2u", "storage_4u"], ["gpu_4u", "gpu_liquid"]]:
		if not s.item_unlocked(pair[1]) or s.money < Content.item(pair[1]).price * 3.0: continue
		var gone := 0
		for d in s.devices.values():
			if d.type == pair[0] and gone < 3 and s.device_incident(d.uid).is_empty():
				s.unmount(d.uid)
				gone += 1
		if gone > 0:
			s.sell(pair[0], 99)
			return

func has_floor(s: Sim, type: String) -> bool:
	for rot in 2:
		for y in range(int(s.room_data().size[1])):
			for x in range(int(s.room_data().size[0])):
				if s.can_place(type, x, y, rot): return true
	return false

func has_home(s: Sim, type: String) -> bool:
	for f in s.furniture:
		for slot in f.slots.size():
			if s.can_mount(type, f.uid, slot): return true
	return false

func place(s: Sim, type: String) -> void:
	if not Content.is_furniture(type):
		s.install_all(type)
		return
	for n in s.inventory.get(type, 0):
		if not place_one(s, type): return

func place_one(s: Sim, type: String) -> bool:
	for rot in 2:
		for y in range(int(s.room_data().size[1])):
			for x in range(int(s.room_data().size[0])):
				if s.can_place(type, x, y, rot): return s.place_furniture(type, x, y, rot)
	return false

extends SceneTree
## A simple bot plays the game to check pacing. Run: godot --headless --path . -s tests/pacing_bot.gd
## Optional: -- focus=hosting|storage|ai|leasing|mix days=150 seeds=3

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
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
		for m in [["mini_pc", s.stat("owned_mini_pc") >= 1], ["rack", s.stat("racks") >= 1], ["garage", s.room >= 1], ["1U+", s.stat("rack_servers") >= 1],
				["basement", s.room >= 2], ["$1k/day", s.income().net >= 1000.0], ["$5k/day", s.income().net >= 5000.0]]:
			if m[1] and not marks.has(m[0]):
				marks[m[0]] = d + 1
		if d + 1 in [5, 10, 20, 40, 80, 150]:
			var i := s.income()
			print("  day %3d  $%7d  net %6d/d  rep %3d  cust %4d  dev %2d  room %d  lvls %s" % [d + 1, s.money, i.net, s.reputation, s.total_customers(), s.devices.size(), s.room,
				str(["hosting", "storage", "ai", "leasing"].map(s.path_level))])
	print("focus=%s seed=%d milestones(day): %s  trouble %.0f%% of hours, %d fixed, %d achievements" % [focus, seed_value, str(marks), 100.0 * broken / (days * 24), s.stats.incidents_fixed, s.achieved.size()])

func act(s: Sim) -> void:
	for i in s.incidents.duplicate():
		if s.money > i.cost * 6.0: s.pay_fix(i.uid)
		else: s.diy_fix(i.uid)
	if s.jobs.is_empty() and not s.gig_offers.is_empty():
		s.take_gig(s.gig_offers[0].uid)
	for type in s.inventory.keys():
		for n in s.inventory.get(type, 0):
			place(s, type)
	if focus in ["leasing", "mix"]:
		for o in s.lease_offers.duplicate():
			if s.fits(o): s.sign_lease(o.uid)
	var order := Content.services().keys()
	order.reverse()
	for id in order:
		var path: String = Content.services()[id].path
		if focus != "mix" and focus != path and not (path == "hosting" and s.path_level(focus) == 1): continue
		while s.service_unlocked(id) and s.fits(Content.services()[id]) and s.units.get(id, 0) * Content.services()[id].cap < s.market(id) * 1.05:
			s.add_unit(id)
	# Swap low-tier work for better work when nothing is spare.
	shop(s)

func shop(s: Sim) -> void:
	var n := s.next_room()
	if not n.is_empty() and s.money > n.price * 1.05:
		s.move_room()
	for id in ["monitoring", "circuit", "patching", "backups"]:
		if s.money > Content.upgrades()[id].price * 3.0: s.buy_upgrade(id)
	if s.spare().mbps < 15.0 and s.internet + 1 < Content.internet().size() and s.money > Content.internet()[s.internet + 1].setup * 1.2:
		s.set_internet(s.internet + 1)
	if s.throttle() < 0.99:
		for ac in ["rack_ac", "portable_ac", "fan"]:
			if s.item_unlocked(ac) and s.money > Content.item(ac).price and not s.inventory.has(ac):
				if s.buy(ac): place(s, ac)
				return
	var wants: Array = {"hosting": ["server_2u", "server_1u", "mini_pc"], "storage": ["storage_2u", "nas"], "ai": ["gpu_4u", "gpu_tower"],
		"leasing": ["server_2u", "server_1u", "mini_pc"], "mix": ["server_2u", "storage_2u", "server_1u", "gpu_tower", "nas", "mini_pc"]}[focus]
	if focus == "mix": wants = [wants[s.rng.randi() % wants.size()]]
	for w in wants:
		if s.item_unlocked(w) and s.money > Content.item(w).price * 1.05 and not s.inventory.has(w):
			if s.power_used() + Content.item(w).watts > s.power_max() * 0.84: continue
			if not has_home(s, w):
				var rack := "mini_rack" if Content.item(w).form == "small" else ("shelf" if Content.item(w).form == "large" else ("full_rack" if s.item_unlocked("full_rack") else "open_rack"))
				if s.money > Content.item(w).price + Content.item(rack).price and s.buy(rack): place(s, rack)
				if not has_home(s, w): continue
			s.buy(w)
			place(s, w)
			return

func has_home(s: Sim, type: String) -> bool:
	for f in s.furniture:
		for slot in f.slots.size():
			if s.can_mount(type, f.uid, slot): return true
	return false

func place(s: Sim, type: String) -> void:
	if Content.is_furniture(type):
		for y in range(int(s.room_data().size[1])):
			for x in range(int(s.room_data().size[0])):
				if s.place_furniture(type, x, y, 0): return
	else:
		for f in s.furniture:
			for slot in f.slots.size():
				if s.mount(type, f.uid, slot): return

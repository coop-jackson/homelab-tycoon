extends SceneTree
## Plays like a person: slowly, noticing things late, sometimes choosing badly. Reports in REAL minutes.
## Run: godot --headless --path . -s tests/human_bot.gd
## Optional: -- who=careful,greedy,storage,ai,leasing,chaotic,idle  minutes=90 seeds=3 apm=8 slow=1 log=1
## extras=0 leaves out own power, better parts, prices and loans, to see what they change.
## apm: actions per real minute (0 keeps what suits the personality). slow=0 plays without the automatic slowdown.
##
## The rules themselves are in sim.gd. pacing_bot.gd shows how fast the game can be played, this one how it feels.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")

const TICK := 0.5                          ## real seconds per step
const HOURS_PER_SECOND := [0.0, 0.5, 1.0, 2.5]     ## as in main.gd
const CARD_SECONDS := 9.0                  ## reading a story event
const PHASES := [[0.0, 5.0], [5.0, 15.0], [15.0, 30.0], [30.0, 60.0], [60.0, 999.0]]

## apm: actions per real minute. notice: seconds until a problem is seen. calm and wait: speed while busy and
## while saving up. spare: share of the cash kept back. slips: how often a choice is poor. away: [minutes gone, minutes back].
const PEOPLE := {
	"careful":  {"apm": 8.0,  "notice": 5.0,  "calm": 1, "wait": 2, "spare": 0.25, "slips": 0.05, "path": ""},
	"greedy":   {"apm": 11.0, "notice": 9.0,  "calm": 2, "wait": 3, "spare": 0.0,  "slips": 0.2,  "path": "", "cooling": false, "rush": true},
	"storage":  {"apm": 8.0,  "notice": 6.0,  "calm": 1, "wait": 3, "spare": 0.1,  "slips": 0.1,  "path": "storage"},
	"hosting":  {"apm": 8.0,  "notice": 6.0,  "calm": 1, "wait": 3, "spare": 0.1,  "slips": 0.1,  "path": "hosting"},
	"ai":       {"apm": 8.0,  "notice": 6.0,  "calm": 1, "wait": 3, "spare": 0.1,  "slips": 0.1,  "path": "ai"},
	"leasing":  {"apm": 8.0,  "notice": 6.0,  "calm": 1, "wait": 3, "spare": 0.1,  "slips": 0.1,  "path": "leasing"},
	"chaotic":  {"apm": 10.0, "notice": 14.0, "calm": 2, "wait": 3, "spare": 0.0,  "slips": 0.5,  "path": "", "cooling": false, "lazy": 0.4},
	"idle":     {"apm": 8.0,  "notice": 4.0,  "calm": 1, "wait": 1, "spare": 0.1,  "slips": 0.1,  "path": "", "away": [4.0, 1.0]},
}
const GEAR := {"cores": ["kit_compute", "blade_chassis", "server_2u", "server_1u", "tower", "mini_pc"], "tb": ["kit_storage", "storage_4u", "storage_2u", "nas", "usb_drive"],
	"gpu": ["kit_gpu", "gpu_liquid", "gpu_4u", "gpu_tower", "gpu_laptop"]}
const COOLING := ["chiller", "row_ac", "rack_ac", "portable_ac", "fan"]

var minutes := 90.0
var seeds := 2
var apm := 0.0
var slow := true
var logging := false
var extras := true

# One game.
var s: Sim
var me: Dictionary
var clock := 0.0              ## real seconds
var speed := 1
var busy := 0.0               ## seconds until the next action
var seen := {}                ## problem uid -> clock when it is noticed
var put_off := {}             ## problem uid -> clock when it is looked at again
var looked := {}              ## tab -> last time something new was there
var marks := {}
var news := []                ## [clock, what]
var goals := []               ## minutes at which goals were reached
var choices := []             ## [clock, what, real]
var owned_types := {}
var dead := 0.0               ## how long there has been nothing to do
var flood := 0.0              ## how long there has been too much to do
var tally := {}
var phase_stats := []
var was_open := false
var slowed := 0.0


func _init() -> void:
	var who := PEOPLE.keys()
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"who": who = Array(kv[1].split(","))
			"minutes": minutes = float(kv[1])
			"seeds": seeds = int(kv[1])
			"apm": apm = float(kv[1])
			"slow": slow = kv[1] == "1"
			"log": logging = kv[1] == "1"
			"extras": extras = kv[1] == "1"
	for id in who:
		print("\n=== %s ===" % id)
		for n in seeds: play(id, n + 1)
	quit()


# --- One game -------------------------------------------------------------------------------------

func play(id: String, seed_value: int) -> void:
	s = Sim.new(seed_value)
	s.new_game()
	me = PEOPLE[id].duplicate()
	if apm > 0.0: me.apm = apm
	if "patient" in s.story: s.story.patient = true
	clock = 0.0
	speed = 1
	busy = 4.0
	seen = {}
	put_off = {}
	looked = {}
	marks = {}
	news = [[0.0, "start"]]
	choices = []
	owned_types = {"laptop": true, "usb_drive": true}
	dead = 0.0
	flood = 0.0
	tally = {"actions": 0, "trouble": 0.0, "dark": 0.0, "broke": 0.0, "debt": 0.0, "time": 0.0, "slow": 0.0, "blocked": 0.0, "problems": 0, "summer": 0.0, "hot": 0.0}
	phase_stats = PHASES.map(func(_p): return {"time": 0.0, "dead": 0.0, "dead_max": 0.0, "flood": 0.0, "flood_max": 0.0, "actions": 0, "trouble": 0.0, "broke": 0.0, "rich": 0.0, "problems": 0, "kinds": {}})
	slowed = 0.0
	goals = []
	s.goal_completed.connect(func(g): note("goal: " + g.text); goals.append("%.0f" % (clock / 60.0)))
	s.achievement_unlocked.connect(func(a): note("award: " + a.name))
	s.story_event.connect(func(e): note("story: " + e))
	s.message.connect(func(text, _kind): if "reached level" in text or "You passed" in text: note(text))
	s.incident_started.connect(func(i):
		tally.problems += 1
		phase().problems += 1
		seen[i.uid] = clock + me.notice * s.rng.randf_range(0.5, 1.8))
	while clock < minutes * 60.0:
		tick()
	report(id, seed_value)

func phase() -> Dictionary:
	for n in PHASES.size():
		if clock / 60.0 < PHASES[n][1]: return phase_stats[n]
	return phase_stats[-1]

func note(text: String) -> void:
	news.append([clock, text])
	if logging: print("  %5.1f min  day %3d  $%s  %s" % [clock / 60.0, s.day(), Sim.commas(s.money), text])

func mark(id: String) -> void:
	if not marks.has(id): marks[id] = clock / 60.0

func present() -> bool:
	if not me.has("away"): return true
	var round_trip: float = (me.away[0] + me.away[1]) * 60.0
	return clock < 360.0 or fmod(clock, round_trip) > me.away[0] * 60.0

func tick() -> void:
	clock += TICK
	var p := phase()
	p.time += TICK
	tally.time += TICK
	var card: bool = s.story.state.pending != ""
	# The game waits while a card is open. Later versions go on when nobody has touched anything for a while.
	if not card or (not present() and "patient" in s.story):
		var rate: float = HOURS_PER_SECOND[speed]
		if "tempo" in s: s.set("tempo", [1.0, 1.0, 1.4, 2.4][speed])
		if slow and speed > 1 and s.has_method("needs_you") and s.call("needs_you"):
			rate = HOURS_PER_SECOND[1]
			tally.slow += TICK
		s.advance(rate * TICK)
	else:
		tally.blocked += TICK
	if not s.incidents.is_empty():
		tally.trouble += TICK
		p.trouble += TICK
	if s.lab_down(): tally.dark += TICK
	if s.money < 20.0 * s.room_data().money_scale and s.day() > 1:
		tally.broke += TICK
		p.broke += TICK
	if s.money < -1.0: tally.debt += TICK
	if s.day() >= 16 and s.day() <= 30:
		tally.summer += TICK
		if s.throttle() < 1.0: tally.hot += TICK
	# Cash that nobody finds the time to spend: more than twelve days of income, and enough for the next room or not.
	var room := s.next_room()
	if s.day() > 5 and s.money > maxf(200.0, s.average_day() * 12.0) and (room.is_empty() or s.money < room.price * 0.6): p.rich += TICK
	_milestones()
	if not present():
		return
	busy -= TICK
	if busy > 0.0:
		return
	var todo := wants()
	# Too much: problems pile up, or more chores than fit into the next half minute.
	var hot: int = s.incidents.filter(func(i): return seen.get(i.uid, 0.0) < clock and not on_it(i)).size()
	if hot >= 2 or todo.size() >= 5:
		flood += 60.0 / me.apm
		p.flood += 60.0 / me.apm
		p.flood_max = maxf(p.flood_max, flood)
	else:
		flood = 0.0
	if todo.is_empty():
		# Nothing to do but wait: speed up and look again in a moment.
		speed = me.wait
		busy = 2.0
		dead += 2.0
		p.dead += 2.0
		if dead > p.dead_max: p.dead_max = dead
		return
	dead = 0.0
	if hot > 0 or todo.size() > 1: speed = me.calm
	# The first few are what a sensible person would do next. A slip picks any of them.
	var pick: Dictionary = todo[s.rng.randi() % todo.size()] if s.rng.randf() < me.slips else todo[0]
	var cost: float = pick.get("cost", 1.0)
	tally.actions += cost
	p.actions += cost
	var kind: String = pick.what.get_slice(" ", 0)
	p.kinds[kind] = p.kinds.get(kind, 0.0) + cost
	busy = cost * 60.0 / me.apm * s.rng.randf_range(0.6, 1.4)
	if logging: print("  %5.1f min  day %3d  $%s  +%s rep %d  > %s%s" % [clock / 60.0, s.day(), Sim.commas(s.money), Sim.commas(s.income().net), s.reputation, pick.what, "   (%s)" % s.slowdown() if s.slowdown() != "" else ""])
	(pick.do as Callable).call()
	for type in s.sums().types:
		if not owned_types.has(type):
			owned_types[type] = true
			note("new: " + type)

func _milestones() -> void:
	var net: float = s.average_day()
	for m in [["mini rack", s.stat("racks") >= 1], ["3 devices", s.devices.size() >= 3], ["garage", s.room >= 1], ["basement", s.room >= 2], ["office", s.room >= 3], ["warehouse", s.room >= 4], ["data center", s.room >= 5],
			["$100/day", net >= 100.0], ["$1k/day", net >= 1000.0], ["$10k/day", net >= 1.0e4], ["$100k/day", net >= 1.0e5], ["$1M/day", net >= 1.0e6]]:
		if m[1]: mark(m[0])


# --- What there is to do --------------------------------------------------------------------------

func on_it(i: Dictionary) -> bool:
	return s.staff_on(i.uid) or s.jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid)

func choice(what: String, real: bool) -> void:
	choices.append([clock, what, real])

func wants() -> Array:
	var out := []
	if s.story.state.pending != "":
		return [{"what": "answer " + s.story.state.pending, "cost": CARD_SECONDS * me.apm / 60.0, "do": answer}]
	for i in s.incidents:
		if seen.get(i.uid, 0.0) > clock or on_it(i) or put_off.get(i.uid, 0.0) > clock: continue
		out.append({"what": "deal with " + i.type, "do": deal.bind(i)})
	# Things in the inventory go into the room.
	for type in s.inventory:
		if s.place_problem_owned(type) == "" if s.has_method("place_problem_owned") else can_put(type):
			out.append({"what": "place " + type, "do": put.bind(type)})
			break
	for path in Content.specialties():
		if s.open_specialty(path) > 0:
			out.append({"what": "specialty " + path, "do": func(): choice("specialty", true); s.pick_specialty(path, s.rng.randi() % 2)})
			break
	if s.jobs.is_empty() and not s.gig_offers.is_empty() and worth_a_gig():
		out.append({"what": "gig", "do": gig})
	# Promised more than there is, for good: close something.
	if s.incidents.is_empty() and "Not enough" in s.slowdown() and not s.units.is_empty():
		out.append({"what": "shut down something", "do": func(): s.remove_unit(s.units.keys()[0], 2)})
	var launch := best_launch()
	if launch != "":
		out.append({"what": "launch " + launch, "cost": 1.0, "do": open_service.bind(launch)})
	if me.path in ["", "leasing"] or s.room == 0:
		var good := s.lease_offers.filter(func(o): return s.fits(o) and not looked.has(o.uid))
		if not good.is_empty():
			out.append({"what": "sign lease", "cost": 0.6 if looked.get("leasing", -99.0) > clock - 6.0 else 1.0, "do": sign.bind(good)})
	var plan := next_purchase()
	if not plan.is_empty(): out.append(plan)
	return out

func worth_a_gig() -> bool:
	return s.gig_offers.any(func(g): return g.pay > s.income().net * 0.15)

func answer() -> void:
	var list: Array = s.story.definition(s.story.state.pending).choices
	var open := range(list.size()).filter(func(n): return s.story.affordable(list[n]))
	choice("story", open.size() > 1)
	s.story.choose(open[s.rng.randi() % open.size()] if not open.is_empty() else list.size() - 1)

func deal(i: Dictionary) -> void:
	if s.rng.randf() < me.get("lazy", 0.0):
		put_off[i.uid] = clock + 40.0       # "Later."
		return
	var can_pay: bool = s.money >= i.cost
	# Paying is a real question when it costs something and doing it yourself takes time you could use.
	choice("fix or pay", can_pay and i.cost > s.money * 0.04 and i.cost < s.money * 0.7)
	if can_pay and i.cost < s.money * (0.12 if me.spare > 0.0 else 0.3): s.pay_fix(i.uid)
	else: s.diy_fix(i.uid)

func gig() -> void:
	choice("gig", s.gig_offers.size() > 1 or not s.incidents.is_empty())
	var best: Dictionary = s.gig_offers[0]
	for g in s.gig_offers:
		if g.pay / g.hours > best.pay / best.hours: best = g
	s.take_gig(best.uid)

func sign(good: Array) -> void:
	good.sort_custom(func(a, b): return a.pay > b.pay)
	looked["leasing"] = clock
	var o: Dictionary = good[0]
	var left := s.spare()
	# It is a real question when the tenant takes room that a service could use, or the last room of another tenant.
	choice("lease", good.size() > 1 or ["cores", "tb", "gpu", "mbps"].any(func(k): return o[k] > left[k] * 0.4))
	s.sign_lease(o.uid)

## The best paid service with waiting customers that fits right now.
func best_launch() -> String:
	var order := Content.services().keys()
	order.reverse()
	for id in order:
		if s.service_unlocked(id) and mine(id) and s.units.get(id, 0) * s.need(id).cap < s.market(id) * 0.98 and s.fits(s.need(id)): return id
	return ""

## Does this service belong to the path this person plays? Everybody starts with whatever works.
func mine(id: String) -> bool:
	return me.path == "" or Content.services()[id].path == me.path or (s.room == 0 and s.path_level(me.path) == 1)

func open_service(id: String) -> void:
	# The plus button is quick: up to six clicks in one go, or x5 and x10 in larger rooms.
	var clicks := 6 * (10 if s.room >= 3 else 5 if s.room == 2 else 1)
	var before: int = s.units.get(id, 0)
	while clicks > 0 and s.units.get(id, 0) * s.need(id).cap < s.market(id) and s.fits(s.need(id)):
		s.add_unit(id)
		clicks -= 1
	var others := Content.services().keys().filter(func(o): return o != id and s.service_unlocked(o) and s.fits(s.need(o)))
	choice("launch", not others.is_empty())
	if before == 0: note("first " + id)


# --- Buying ---------------------------------------------------------------------------------------

## Resources that keep more work from being sold: {key: {"value": what one of it would earn per day, "amount": how much is missing}}.
func short() -> Dictionary:
	var out := {}
	var left := s.spare()
	var add := func(need: Dictionary, pays: float, times: float) -> void:
		if s.fits(need): return
		var lacking := ["cores", "tb", "gpu", "mbps"].filter(func(k): return need[k] > left[k] + 0.001)
		for k in lacking:
			if not out.has(k): out[k] = {"value": 0.0, "amount": 0.0}
			out[k].value = maxf(out[k].value, pays / need[k] / lacking.size())
			out[k].amount += need[k] * times
	for id in Content.services():
		if not s.service_unlocked(id) or not mine(id): continue
		var sv := s.need(id)
		var missing: float = (s.market(id) - s.units.get(id, 0) * sv.cap) / sv.cap
		if missing > 0.1: add.call(sv, sv.cap * sv.price * s.path_bonus(sv.path), ceilf(missing))
	if me.path in ["", "leasing"]:
		for o in s.lease_offers: add.call(o, o.pay * 0.6, 1.0)
	return out

## Everything sensible that could be bought: [{what, price, pays, do}], fastest to pay for itself first.
func plans(cash: float) -> Array:
	var out := []
	var lack := short()
	for key in lack:
		var value: float = lack[key].value
		if key == "mbps":
			var n := s.internet + 1
			if n < Content.internet().size() and Content.internet()[n].tier <= s.room_data().tier:
				var p: Dictionary = Content.internet()[n]
				out.append({"what": "plan " + p.id, "price": p.setup, "pays": minf(p.mbps - s.net_plan().mbps, lack[key].amount) * value - p.daily, "do": func(): s.set_internet(n)})
			elif s.item_unlocked("switch") and s.owned("switch") < 5:
				out.append(gear_plan("switch", 1, s.net_plan().mbps * 0.2 * value))
			continue
		for type in GEAR[key]:
			if not Content.hardware().has(type) and not Content.furniture().has(type): continue
			if not s.item_unlocked(type) or Content.item(type).tier < s.room_data().tier - 2: continue
			var each := amount(type, key)
			var many := 1
			for n in ([10, 5] if s.room >= 2 else []):
				if many == 1 and each * n <= lack[key].amount * 1.2 and Content.item(type).price * n <= cash * 0.7: many = n
			out.append(gear_plan(type, many, minf(each * many, lack[key].amount) * value))
	if extras:
		for key in ["cores", "tb", "gpu"]:
			if lack.has(key): out.append_array(part_plans(key, lack[key]))
	out = out.filter(func(p): return not p.is_empty())
	out.sort_custom(func(a, b): return a.price / maxf(a.pays, 0.01) < b.price / maxf(b.pays, 0.01))
	return out

func amount(type: String, key: String) -> float:
	var total: float = Content.item(type).get(key, 0.0) if Content.is_furniture(type) else s.bench.hw(type).get(key, 0.0)
	for part in Content.item(type).get("contains", []): total += s.bench.hw(part)[key]
	return total

## Hardware with everything it needs to run: a place to put it, and cooling for those who think of it.
func gear_plan(type: String, many: int, pays: float) -> Dictionary:
	var item := Content.item(type)
	var watts := s.watts_of(type)
	while many > 1 and s.power_used(true) + watts * many > s.power_max() * 0.86: many -= 1
	var price: float = item.price * many
	var extra := []
	if s.power_used(true) + watts * many > s.power_max() * (0.98 if me.get("cooling", true) == false else 0.86):
		return {}
	if Content.is_furniture(type):
		if not has_floor(type): return {}
	elif not has_home(type):
		var rack: String = {"small": "mini_rack", "large": "shelf", "rack": "full_rack" if s.item_unlocked("full_rack") else "open_rack"}[item.form]
		if not has_floor(rack): return {}
		price += Content.item(rack).price
		extra.append(rack)
	if me.get("cooling", true) and s.heat() + watts * many * (0.5 if type in ["gpu_liquid", "kit_gpu"] else 1.0) > s.cooling():
		for ac in COOLING:
			if s.item_unlocked(ac) and has_floor(ac) and Content.item(ac).cooling < maxf(400.0, s.cooling() * 1.6):
				price += Content.item(ac).price
				extra.append(ac)
				break
	# A row of racks is one click each, small things fill the free spots with one more click.
	var clicks: float = 2.0 + extra.size() + (many * 0.3 if Content.is_furniture(type) else 0.0)
	return {"what": "buy " + ("%d " % many if many > 1 else "") + type, "price": price, "pays": pays, "cost": clicks, "do": func():
		for t in extra:
			if s.buy(t): put(t)
		if s.buy(type, many): put(type)}

## Better parts for what is already there, when more of something would sell.
func part_plans(key: String, want: Dictionary) -> Array:
	var out := []
	for type in s.sums().types:
		for part in s.bench.model(type).get("parts", {}):
			if s.bench.has(type, part) or not s.bench.kind(part).effect.has(key): continue
			var more: float = (s.bench._with(s.bench.hw(type), part, s.bench.stage(type, part))[key] - s.bench.hw(type)[key]) * s.sums().types[type]
			if more <= 0.0: continue
			out.append({"what": "part %s %s" % [type, part], "price": s.bench.price(type, part), "pays": minf(more, want.amount) * want.value, "cost": 2.0, "do": func(): s.bench.buy(type, part)})
	return out

## The cheapest way to more power, once the limit is close.
func power_plan(cash: float) -> Dictionary:
	if s.power_used(true) < s.power_max() * 0.7: return {}
	var best := {}
	var least := INF
	for id in s.energy.sources():
		var src: Dictionary = s.energy.sources()[id]
		if not s.energy.unlocked(id) or s.energy.count(id) >= s.energy.most(id) or src.price > cash: continue
		var before: float = s.energy.added()
		s.own_power[id] = s.energy.count(id) + 1
		var gain: float = s.energy.added() - before
		if s.own_power[id] == 1: s.own_power.erase(id)
		else: s.own_power[id] -= 1
		if gain > 1.0 and src.price / gain < least:
			least = src.price / gain
			best = {"what": "power " + id, "price": src.price, "cost": 1.0, "do": func(): choice("power", true); s.energy.buy(id)}
	return best

## Full lab: ask for more. Idle machines: ask for less.
func price_change() -> Dictionary:
	for path in ["hosting", "storage", "ai"]:
		if s.path_level(path) < 2 or looked.get("price" + path, -999.0) > clock - 150.0: continue
		var wants_it := 0.0
		var have := 0.0
		for id in Content.services():
			if Content.services()[id].path != path or not s.service_unlocked(id): continue
			wants_it += s.market(id) * Content.services()[id].price
			have += s.units.get(id, 0) * s.need(id).cap * Content.services()[id].price
		wants_it /= Sim.PRICES[s.pricing[path]].demand
		if have <= 0.0: continue
		var best := 1
		if wants_it * 0.65 > have * 1.05: best = 2
		elif wants_it < have * 0.8: best = 0
		if best != int(s.pricing[path]):
			return {"what": "price " + path, "cost": 1.5, "do": func(): looked["price" + path] = clock; choice("price", true); s.set_pricing(path, best)}
	return {}

func next_purchase() -> Dictionary:
	var cash: float = s.money * (1.0 - me.spare)
	if extras:
		var change := price_change()
		if not change.is_empty(): return change
		var next := s.next_room()
		# People in a hurry borrow the last part of the price of a new room.
		if me.get("rush", false) and not next.is_empty() and s.bank.ready() and not s.bank.open() and s.money < next.price:
			for size in 3:
				if s.money + s.bank.amount(size) >= next.price:
					return {"what": "loan", "cost": 2.0, "do": func(): choice("loan", true); s.bank.take(size)}
		var more := power_plan(cash)
		if not more.is_empty() and s.rng.randf() < 0.6: return more
	# Hot already? Everybody notices the red number sooner or later.
	if s.throttle() < (1.0 if me.get("cooling", true) else 0.8):
		for ac in COOLING:
			if s.item_unlocked(ac) and s.money >= Content.item(ac).price and has_floor(ac) and s.power_used(true) + s.watts_of(ac) < s.power_max():
				return {"what": "cool with " + ac, "cost": 2.0, "do": func(): if s.buy(ac): put(ac)}
	var n := s.next_room()
	var list := plans(cash)
	if not n.is_empty() and s.money >= n.price * (1.0 if me.get("rush", false) else 1.1) and (me.get("rush", false) or s.income().net > n.rent):
		return {"what": "move to " + n.id, "cost": 2.0, "do": func():
			choice("move", not list.is_empty() and list[0].price < s.money)
			s.move_room()}
	# Close to the next room, most people stop spending.
	if not n.is_empty() and s.money > n.price * 0.6 and s.income().net * 6.0 > n.price - s.money: return {}
	var open := list.filter(func(p): return p.price <= cash and p.pays > 0.0)
	if s.rng.randf() < me.slips * 0.3:
		# Buys something because it looks nice.
		var toys := (Content.hardware().keys() + Content.furniture().keys()).filter(func(t): return s.item_unlocked(t) and Content.item(t).price <= s.money and Content.item(t).price > s.money * 0.2 and s.place_problem(t) == "")
		if not toys.is_empty():
			var t: String = toys[s.rng.randi() % toys.size()]
			return {"what": "buy a nice " + t, "cost": 2.0, "do": func(): if s.buy(t): put(t)}
	var extra := little_extras(cash * (0.6 if s.current_goal().stat in ["precautions", "staff"] else 0.12))
	if not extra.is_empty() and s.rng.randf() < 0.5: return extra
	if not open.is_empty():
		# Sensible people take the best deal, but not one that is too small to bother with.
		var rate: float = open[0].price / maxf(open[0].pays, 0.01)
		var pick: Dictionary = open[0]
		for p in open:
			if (p.price > pick.price if me.get("rush", false) else p.pays > pick.pays and p.price / p.pays < rate * 3.0): pick = p
		var real := open.any(func(p): return p.what != open[0].what and p.price / maxf(p.pays, 0.01) < rate * 1.7)
		return {"what": pick.what, "cost": pick.get("cost", 1.0), "do": func():
			choice("buy", real)
			(pick.do as Callable).call()}
	extra = little_extras(cash * 0.4)
	if not extra.is_empty(): return extra
	if s.room_data().tier >= 6 and s.site_price() < cash * 0.6 and s.sites.size() < Content.sites().size():
		var city: String = Content.sites().keys().filter(func(id): return not s.sites.has(id))[0]
		return {"what": "site " + city, "cost": 2.0, "do": func(): choice("site", true); s.open_site(city); note("site " + city)}
	return replace_old(cash)

## Improvements, people and precautions that cost less than this.
func little_extras(cash: float) -> Dictionary:
	for id in Content.upgrades():
		if (not s.upgrades.has(id) or Content.upgrades()[id].has("repeat")) and Content.upgrades()[id].tier <= s.room_data().tier and s.upgrade_price(id) < cash:
			if id == "circuit" and s.power_used() < s.power_max() * 0.6: continue
			return {"what": "upgrade " + id, "do": func(): choice("upgrade", true); s.buy_upgrade(id)}
	for id in Content.staff():
		if not s.staff.has(id) and Content.staff()[id].tier <= s.room_data().tier and Content.staff()[id].price < cash and Content.staff()[id].daily < s.income().net * 0.15:
			return {"what": "hire " + id, "do": func(): choice("hire", true); s.hire(id)}
	for type in ["ups_small", "firewall", "ups_rack", "generator", "quantum"]:
		if s.item_unlocked(type) and s.owned(type) == 0 and Content.item(type).price < cash and s.place_problem(type) == "" and not s.protected(str(Content.item(type).get("protects", "x"))):
			return {"what": "buy " + type, "cost": 2.0, "do": func(): choice("buy", true); if s.buy(type): put(type)}
	return {}

## In a full lab the old hardware has to make way.
func replace_old(cash: float) -> Dictionary:
	if s.room < 2 or s.power_used(true) < s.power_max() * 0.75 and has_floor("full_rack") or short().is_empty():
		return {}
	var worst := {}
	var least := INF
	for f in s.furniture:
		if f.slots.is_empty() or f.slots.count(0) == f.slots.size(): continue
		var value := 0.0
		var watts := 0.0
		var had := {}
		for d in f.slots:
			if d == 0 or had.has(d): continue
			had[d] = true
			value += Content.hardware()[s.devices[d].type].price * (100.0 if Content.hardware()[s.devices[d].type].gpu > 0 and s.room < 4 else 1.0)
			watts += s.bench.hw(s.devices[d].type).watts
		if value / maxf(watts, 1.0) < least:
			least = value / maxf(watts, 1.0)
			worst = f
	if worst.is_empty() or cash < 1500.0 * s.room_data().money_scale or least > 90.0:
		return {}
	return {"what": "clear out " + worst.type, "cost": 4.0, "do": func():
		s.store_furniture(worst.uid)
		for type in s.inventory.keys(): s.sell(type, 99)}


# --- Placing --------------------------------------------------------------------------------------

func can_put(type: String) -> bool:
	if s.power_used(true) + s.watts_of(type) > s.power_max(): return false
	return has_floor(type) if Content.is_furniture(type) else has_home(type)

func has_home(type: String) -> bool:
	return s.furniture.any(func(f): return range(f.slots.size()).any(func(slot): return s.can_mount(type, f.uid, slot)))

func has_floor(type: String) -> bool:
	return s._has_free_tile(type)

func put(type: String) -> void:
	if not Content.is_furniture(type):
		s.install_all(type)
		return
	for rot in 2:
		for y in int(s.room_data().size[1]):
			for x in int(s.room_data().size[0]):
				if s.inventory.get(type, 0) > 0 and s.can_place(type, x, y, rot): s.place_furniture(type, x, y, rot)


# --- Report ---------------------------------------------------------------------------------------

func report(id: String, seed_value: int) -> void:
	var times := []
	for m in marks: times.append("%s %.0f" % [m, marks[m]])
	print("%s #%d  after %d min: day %d, room %s, $%s, +$%s/day, rep %d, %d devices, levels %s" % [id, seed_value, minutes, s.day(), s.room_data().id, Sim.commas(s.money), Sim.commas(s.average_day()), s.reputation, s.devices.size(),
		str(["hosting", "storage", "ai", "leasing"].map(s.path_level))])
	print("  reached at minute: " + ", ".join(times))
	print("  goals done at minute: " + ", ".join(goals))
	print("  problems %.1f per 10 min, trouble %.0f%% of the time, dark %.0f%%, short of cash %.0f%%, in debt %.0f%%, slowed down %.0f%%, waiting for an answer %.0f%%, too hot for %.0f%% of the first summer" % [tally.problems / minutes * 10.0,
		share(tally.trouble), share(tally.dark), share(tally.broke), share(tally.debt), share(tally.slow), share(tally.blocked), 100.0 * tally.hot / maxf(1.0, tally.summer)])
	for n in PHASES.size():
		var p: Dictionary = phase_stats[n]
		if p.time < 60.0: continue
		var gap := longest_gap(PHASES[n][0] * 60.0, minf(PHASES[n][1], minutes) * 60.0)
		var made := choices.filter(func(c): return c[0] >= PHASES[n][0] * 60.0 and c[0] < PHASES[n][1] * 60.0)
		print("  %3d-%3d min: something new every %.1f min, longest gap %.1f (after %s) | nothing to do %2.0f%%, longest %3.0f s | too much %2.0f%%, longest %3.0f s | %4.1f actions/min | short of cash %2.0f%% | trouble %2.0f%%, %.1f problems/10 min | %d choices, %.0f%% real | cash left lying %2.0f%%" % [
			PHASES[n][0], minf(PHASES[n][1], minutes), gap[2], gap[0], gap[1], 100.0 * p.dead / p.time, p.dead_max, minf(100.0, 100.0 * p.flood / p.time), p.flood_max, p.actions / p.time * 60.0, 100.0 * p.broke / p.time, 100.0 * p.trouble / p.time, p.problems / p.time * 600.0,
			made.size(), 100.0 * made.filter(func(c): return c[2]).size() / maxf(1.0, made.size()), 100.0 * p.rich / p.time])
		var kinds: Array = p.kinds.keys()
		kinds.sort_custom(func(a, b): return p.kinds[a] > p.kinds[b])
		print("             busy with: " + ", ".join(kinds.map(func(k): return "%s %.0f%%" % [k, 100.0 * p.kinds[k] / maxf(p.actions, 1.0)])))

func share(seconds: float) -> float:
	return 100.0 * seconds / tally.time

## [longest gap in minutes, what came before it, average gap] between new things in a stretch of time.
func longest_gap(from: float, to: float) -> Array:
	var last := from
	var before := "the start of it"
	var best := [0.0, "", 0.0]
	var count := 0
	for n in news + [[to, "end"]]:
		if n[0] < from or n[0] > to: continue
		if (n[0] - last) / 60.0 > best[0]:
			best[0] = (n[0] - last) / 60.0
			best[1] = before
		last = n[0]
		before = n[1]
		count += 1
	best[2] = (to - from) / 60.0 / maxf(1.0, count)
	return best

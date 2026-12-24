extends RefCounted
## The whole game without graphics. The 3D view and the interface read this state and call its
## action functions. Tests and the pacing bot run it directly.

const Content := preload("res://src/core/content.gd")
const Story := preload("res://src/core/story.gd")
const Energy := preload("res://src/core/energy.gd")
const Bench := preload("res://src/core/bench.gd")
const Bank := preload("res://src/core/bank.gd")
const Reviews := preload("res://src/core/reviews.gd")
const Makers := preload("res://src/core/makers.gd")
const Looks := preload("res://src/core/looks.gd")
const Surfaces := preload("res://src/core/surfaces.gd")
const Colors := preload("res://src/core/colors.gd")
const Fixtures := preload("res://src/core/fixtures.gd")
const Pets := preload("res://src/core/pets.gd")

signal layout_changed          ## furniture, devices, room or online state changed
signal economy_changed         ## services, leases, upgrades or offers changed
signal message(text: String, kind: String)  ## kind: info, good, bad
signal incident_started(incident: Dictionary)
signal incident_ended(incident: Dictionary)
signal achievement_unlocked(achievement: Dictionary)
signal goal_completed(goal: Dictionary)
signal step_opened(id: String)              ## a part of the interface that was hidden so far, see data/steps.json
signal story_event(id: String)             ## waits in story.state.pending until story.choose()
signal place_bought(place: Dictionary)     ## paid for, but everything still stands in the old one
signal moved_in(place: Dictionary)         ## the lab stands in another room now

const SAVE_VERSION := 1
const STEP_HOURS := 0.25
const PATH_LEVELS := [0.0, 200.0, 2000.0, 14000.0, 80000.0, 800000.0, 8000000.0, 60000000.0]
const PATH_BONUS := 0.06
const MAX_JOBS := 4
const WALL_TOP := [2.6, 2.6, 2.6, 2.8, 3.7, 3.2]      ## how high the walls are, per room
const GALLERY_DAYS := 3                   ## how often the gallery shows something new
## What prices do: the money per customer, and how many want it at all.
const PRICES := [{"name": "Low", "pay": 0.8, "demand": 1.4}, {"name": "Fair", "pay": 1.0, "demand": 1.0}, {"name": "High", "pay": 1.25, "demand": 0.65}]
const STILL_HAPPENS := 0.12               ## share of problems that slip past a precaution
const GRACE_DAYS := 5.0
const SELF_START_HOURS := 12.0            ## a problem nobody answers: after this long your character starts on it alone
const DESK_HOURS := 6.0                   ## how often employees look through offers and customers
const RETURN_HOURS := 24.0                ## customers of a service that was shut down come back within this time
const GIG_CHANCE := 0.16                  ## every six hours. Few gigs that pay well beat many small ones to click
const SEARCH := [0.0, 0.06, 0.28]         ## chance for a new tenant every six hours: not looking, now and then, often
## How often things break: a factor for the rates in rooms.json, and the quiet days after each problem.
const TROUBLE := {"rare": [0.4, 4.0], "some": [1.0, 2.0], "often": [2.6, 0.5]}

var rng := RandomNumberGenerator.new()

var money := 60.0
## What this world is called and how it looks. The ids are explained in styles.gd and designs.gd.
var world := {"name": "My homelab", "room": "study", "light": "auto", "design": "cards", "guide": true, "trouble": "some", "pet": {"kind": "cat", "coat": "ginger"}}
var character := Looks.default_look()     ## what the player's character looks like, see looks.gd
var hours := 8.0                          ## in-game hours since day 0, 00:00
var reputation := 10.0
var room := 0
var owned_room := 0:                      ## one above `room` while you have the keys and have not moved yet
	get: return maxi(owned_room, room)
var homes := {"bedroom": 1}               ## room id -> day you moved in. Older saves do not know every day
var internet := 0
var upgrades := {}                        ## id -> true, or how many times for the ones that repeat
var inventory := {}                       ## type -> count
var furniture := []                       ## {uid, type, x, y, rot, slots:[device uid or 0]}
var art := []                             ## pictures on the walls: {uid, type, wall, along, up}, in meters from the middle of the wall and from the floor
var surfaces := {}                        ## id -> true, wallpapers and floors that were bought, see surfaces.gd
var painted := {}                         ## room id -> {"wall": id, "floor": id}. A part that is missing looks like the room came
var gallery := []                         ## what the gallery shows right now, all of it unique, see makers.gd
var gallery_day := 0
var devices := {}                         ## uid -> {uid, type, holder, slot}
var units := {}                           ## service id -> deployed units
var customers := {}                       ## service id -> float
var path_xp := {"hosting": 0.0, "storage": 0.0, "ai": 0.0, "leasing": 0.0}
var leases := []                          ## signed: template fields + {uid, days_left}
var lease_offers := []                    ## template fields + {uid, expires}
var gig_offers := []                      ## {uid, name, hours, pay, expires}
var jobs := []                            ## your queue: {kind, label, total, left, ref, pay}
var specialties := {}                     ## "hosting:2" -> 0 or 1, the option picked at that level
var staff := {}                           ## id -> true
var staff_paused := {}                    ## id -> true for people who should not sign or launch anything by themselves
var sites := {}                           ## id -> true, offices in other cities
var staff_jobs := []                      ## repairs by employees: job fields + {who}
var incidents := []                       ## {uid, type, target, text, name, hours, cost, age}
var achieved := {}
var goal_index := 0
var goals_met := {}                       ## text of goals that were done before they came up -> true
var opened := {}                          ## parts of the interface that are in use, see data/steps.json
var tenant_search := 1                    ## 0 no new tenants, 1 now and then, 2 often
var tips := {}                            ## explanations the character already gave in this world, see guide.gd
var stats := {"total_earned": 0.0, "gigs_done": 0, "leases_done": 0, "leases_signed": 0, "incidents_fixed": 0, "covered": 0, "quiet_days": 0.0, "pets": 0, "rivals_passed": 0, "best_plan": 0}
var history := []                         ## net income per finished day
var today := 0.0
var next_uid := 1
var away_seconds := 0.0                   ## real time since the loaded save was written
var story := Story.new(self)
var own_power := {}                       ## id from data/power.json -> how many
var fitted := {}                          ## "mini_pc:ram" -> stage, better parts per model
var loan := {}                            ## {left, daily, sum}, empty without one
var pricing := {"hosting": 1, "storage": 1, "ai": 1}     ## 0 low, 1 fair, 2 high, see PRICES
var reviews := []                         ## newest first: {who, text, stars, path, day}
var review_clock := 0.0
var sky := "golden"                       ## the weather on screen, set by main.gd. Solar panels care
var energy := Energy.new(self)
var bench := Bench.new(self)
var bank := Bank.new(self)
var critics := Reviews.new(self)
var builtin := Fixtures.new(self)
var fixtures := {}                       ## what was moved or put away of the things a place comes with, see fixtures.gd
var auto_launch := true                  ## auto-scaling can be switched off
var colors := Colors.new(self)
var packed_looks := {}                    ## colors of furniture that waits in a box: type -> [[paint, strip], ...], see colors.gd
var painter := Surfaces.new(self)
var tempo := 1.0                          ## above 1 while time runs fast: story events and problems then leave more days in between
var last_sale := {}                       ## {type, count, paid}, for undo_sale()

var _taste := RandomNumberGenerator.new()     ## what the gallery picks. On its own, so it never changes the luck of the game
var _step_left := 0.0
var _calm_until := 0.0                    ## no random problem before this hour
var _offer_clock := 0.0
var _desk_clock := 0.0
var _gone := {}                           ## service id -> [customers, hour], when its last unit was shut down
var _sums := {}                           ## see sums()
var _needs := {}                          ## see need()


func _init(seed_value := 0) -> void:
	layout_changed.connect(_forget)
	layout_changed.connect(_open_steps)
	if seed_value != 0:
		rng.seed = seed_value
		_taste.seed = seed_value
	else:
		rng.randomize()

func new_game() -> void:
	_add_furniture("desk", 0, 0, 0)
	inventory = {"laptop": 1, "usb_drive": 1}
	refresh_gallery()
	_refresh_offers(true)
	_open_steps()
	layout_changed.emit()
	economy_changed.emit()

func uid() -> int:
	next_uid += 1
	return next_uid - 1


# --- Time -----------------------------------------------------------------------------------------

func day() -> int:
	return int(hours / 24.0) + 1

## The season of a day. A year has four, and starts with spring on day 1.
func season(on_day := day()) -> Dictionary:
	var list: Array = Content.seasons().list
	@warning_ignore("integer_division")
	return list[((on_day - 1) / int(Content.seasons().days)) % list.size()]

func advance(delta_hours: float) -> void:
	_step_left += delta_hours
	while _step_left >= STEP_HOURS:
		_step_left -= STEP_HOURS
		_step(STEP_HOURS)

func _step(h: float) -> void:
	var was_day := day()
	hours += h
	var flow := income()
	var net: float = flow.net / 24.0 * h
	money += net
	today += net
	for path in flow.paths:
		_earn_path(path, flow.paths[path] / 24.0 * h)
	stats.total_earned += flow.gross / 24.0 * h
	_step_customers(h)
	_step_leases(h)
	_drop_expired()
	_step_jobs(h)
	_step_incidents(h)
	story.step(h)
	bank.step(h)
	critics.step(h)
	_offer_clock += h
	if _offer_clock >= 6.0:
		_offer_clock = 0.0
		_refresh_offers(false)
	_desk_clock += h
	if _desk_clock >= DESK_HOURS:
		_desk_clock = 0.0
		_desk_work()
	if day() != was_day:
		if day() - gallery_day >= GALLERY_DAYS: refresh_gallery()
		history.append(today)
		if history.size() > 60:
			history.pop_front()
		today = 0.0
		_check_rank()
		if season().id != season(was_day).id:
			message.emit("%s is here. %s" % [season().name, season().text], "info")
		elif season(day() + 3).id != season(day() + 2).id and season(day() + 3).cooling < season().cooling:
			message.emit("%s starts in 3 days, and cooling will get weaker." % season(day() + 3).name, "info")
		if money < -150.0:
			reputation = maxf(0.0, reputation - 3.0)
			message.emit("You are in debt. Unpaid bills are hurting your reputation.", "bad")
	_check_progress(flow.net)


# --- Capacity -------------------------------------------------------------------------------------

func room_data() -> Dictionary:
	return Content.rooms()[room]

func net_plan() -> Dictionary:
	return Content.internet()[internet]

func lab_down() -> bool:
	return incidents.any(func(i): return Content.incidents()[i.type].effect == "power")

func device_incident(device_uid: int) -> Dictionary:
	for i in incidents:
		if Content.incidents()[i.type].effect == "device" and i.target == device_uid:
			return i
	return {}

func device_online(device_uid: int) -> bool:
	return not lab_down() and device_incident(device_uid).is_empty()

## Devices that are switched off by a problem, as a set. Cheaper than asking one by one.
func _broken() -> Dictionary:
	var out := {}
	for i in incidents:
		if Content.incidents()[i.type].effect == "device":
			out[i.target] = true
	return out

func _forget() -> void:
	_sums = {}

## Totals over all hardware and furniture. Large labs have hundreds of devices, so this is only
## counted again after something changed. "own_" and "all_" include broken devices.
func sums() -> Dictionary:
	if not _sums.is_empty():
		return _sums
	var c := {"cores": 0.0, "tb": 0.0, "gpu": 0.0, "watts": 0.0, "heat": 0.0, "own_cores": 0.0, "own_tb": 0.0, "own_gpu": 0.0, "all_watts": 0.0,
		"cooling": 0.0, "net_boost": 0.0, "income_bonus": 0.0, "racks": 0, "rack_servers": 0, "comfort": 0.0, "types": {}, "protects": {}}
	var broken := _broken()
	for d in devices.values():
		var hw: Dictionary = bench.hw(d.type)
		c.types[d.type] = c.types.get(d.type, 0) + 1
		c.all_watts += hw.watts
		c.rack_servers += int(hw.form == "rack")
		for k in ["cores", "tb", "gpu"]:
			c["own_" + k] += hw[k]
		if broken.has(d.uid):
			continue
		for k in ["cores", "tb", "gpu", "watts"]:
			c[k] += hw[k]
		c.heat += hw.get("heat", hw.watts)
		if hw.has("net_boost") and c.types[d.type] <= hw.net_max:
			c.net_boost += hw.net_boost
		for kind in _protects(hw):
			c.protects[kind] = true
	for f in furniture:
		var info: Dictionary = Content.furniture()[f.type]
		c.types[f.type] = c.types.get(f.type, 0) + 1
		c.racks += int(f.type.ends_with("_rack"))
		c.watts += info.get("watts", 0.0)
		c.all_watts += info.get("watts", 0.0)
		c.cooling += info.get("cooling", 0.0)
		c.comfort += info.get("comfort", 0.0) * pow(Content.comfort().again, c.types[f.type] - 1)
		c.income_bonus = maxf(c.income_bonus, info.get("income_bonus", 0.0))
		for kind in _protects(info):
			c.protects[kind] = true
	for a in art:
		c.types[a.type] = c.types.get(a.type, 0) + 1
		c.comfort += Content.item(a.type).comfort * pow(Content.comfort().again, c.types[a.type] - 1)
	c.comfort += painter.comfort()
	_sums = c
	return c

## What an item, improvement or employee protects against.
static func _protects(info: Dictionary) -> Array:
	var p: Variant = info.get("protects", [])
	return p if p is Array else [p]

## Adds up one bonus over all improvements and employees, like "demand" or "power_cost".
func perk(key: String) -> float:
	var total := 0.0
	for id in upgrades:
		total += Content.upgrades()[id].get(key, 0.0) * upgrade_level(id)
	for id in staff:
		total += Content.staff()[id].get(key, 0.0)
	for id in sites:
		total += Content.sites()[id].get(key, 0.0)
	return total

## A nice room makes your own work faster, and people hear about it. 0.04 means 4% more of both.
func comfort_bonus() -> float:
	return minf(sums().comfort / Content.comfort().per_percent / 100.0, Content.comfort().most)

## Broken devices draw nothing, but their share still counts when something new is placed.
func power_used(with_broken := false) -> float:
	return sums().all_watts if with_broken else sums().watts

func power_max() -> float:
	return grid_max() + energy.added()

## What the wall outlets and the power company give.
func grid_max() -> float:
	return room_data().power * (1.0 + perk("power_boost"))

func heat() -> float:
	return 0.0 if lab_down() else sums().heat

func cooling() -> float:
	var total: float = room_data().cooling + sums().cooling
	if incidents.any(func(i): return Content.incidents()[i.type].effect == "cooling"):
		total *= 0.5
	return total * season().cooling * story.factor("cooling")

## Hot labs slow down. 1.0 means no slowdown.
func throttle() -> float:
	var h := heat()
	return 1.0 if h <= cooling() else clampf(cooling() / h, 0.4, 1.0)

func protected(kind: String) -> bool:
	return sums().protects.has(kind) or energy.covers(kind) or upgrades.keys().any(func(id): return _protects(Content.upgrades()[id]).has(kind)) \
		or staff.keys().any(func(id): return _protects(Content.staff()[id]).has(kind))

## What the lab can offer right now.
func capacity() -> Dictionary:
	var c := {"cores": 0.0, "tb": 0.0, "gpu": 0.0, "mbps": float(net_plan().mbps) * (1.0 + perk("network")) * story.factor("network")}
	if not lab_down():
		var all := sums()
		for k in ["cores", "tb", "gpu"]:
			c[k] = all[k]
		c.mbps *= 1.0 + all.net_boost
	var slow := throttle()
	c.cores *= slow
	c.gpu *= slow
	for i in incidents:
		match Content.incidents()[i.type].effect:
			"network": c.mbps = 0.0
			"slow": c.mbps *= 0.5
	return c

## What has been promised to customers and tenants.
func demand() -> Dictionary:
	var u := {"cores": 0.0, "tb": 0.0, "gpu": 0.0, "mbps": 0.0}
	for id in units:
		var s := need(id)
		for k in u:
			u[k] += s[k] * units[id]
	for l in leases:
		for k in u:
			u[k] += l[k]
	return u

func spare() -> Dictionary:
	var c := capacity()
	var u := demand()
	for k in c:
		c[k] = c[k] - u[k]
	return c

func fits(need: Dictionary) -> bool:
	var f := spare()
	for k in f:
		if need[k] > f[k] + 0.001:
			return false
	return true

## The first resource that stops something from fitting, for button hints.
func missing(need: Dictionary) -> String:
	var f := spare()
	for k in ["cores", "tb", "gpu", "mbps"]:
		if need[k] > f[k] + 0.001:
			return {"cores": "cores", "tb": "storage", "gpu": "GPUs", "mbps": "network"}[k]
	return ""

## 0..1: how well the lab keeps its promises for something with these needs.
func health(need: Dictionary, cap := {}, dem := {}) -> float:
	if cap.is_empty():
		cap = capacity()
		dem = demand()
	if lab_down() or devices.is_empty():
		return 0.0
	var worst := 1.0
	for k in cap:
		if need[k] > 0.0 and dem[k] > 0.0:
			worst = minf(worst, cap[k] / dem[k])
	return clampf(worst, 0.0, 1.0)

func service_health(id: String, cap := {}, dem := {}) -> float:
	for i in incidents:
		if Content.incidents()[i.type].effect == "service" and str(i.target) == id:
			return 0.0
	return health(need(id), cap, dem)

## In a few words, what makes the lab earn less than it could right now. "" when all is well.
## Pass a service or lease to ask about that one only.
func slowdown(need := {}) -> String:
	if units.is_empty() and leases.is_empty():
		return ""
	if lab_down():
		return "The power is out"
	var cap := capacity()
	var dem := demand()
	var worst := 0.98
	var key := ""
	for k in cap:
		if dem[k] > 0.0 and (need.is_empty() or need[k] > 0.0) and cap[k] / dem[k] < worst:
			worst = cap[k] / dem[k]
			key = k
	if key == "":
		for i in incidents:
			if Content.incidents()[i.type].effect == "service" and units.has(i.target) and (need.is_empty() or Content.services()[i.target].name == need.get("name", "")):
				return "%s is down" % Content.services()[i.target].name
		return ""
	if key == "mbps":
		for i in incidents:
			match Content.incidents()[i.type].effect:
				"network": return "The internet is down"
				"slow": return "Traffic attack, half speed"
		return "Not enough network"
	if key in ["cores", "gpu"] and cap[key] >= dem[key] * throttle() * 0.98:
		return "Too hot, running at %d%%" % roundi(throttle() * 100.0)
	return "Not enough " + {"cores": "cores", "tb": "storage", "gpu": "GPUs"}[key]


# --- Money ----------------------------------------------------------------------------------------

func path_level(path: String) -> int:
	var level := 1
	for i in range(1, PATH_LEVELS.size()):
		if path_xp[path] >= PATH_LEVELS[i]:
			level = i + 1
	return level

func path_bonus(path: String) -> float:
	return (1.0 + PATH_BONUS * (path_level(path) - 1)) * (1.0 + sums().income_bonus + perk("income_bonus")) * edge("income", path) * story.factor("income", path)

## Daily rates at this moment.
func income() -> Dictionary:
	var cap := capacity()
	var dem := demand()
	var by_path := {"hosting": 0.0, "storage": 0.0, "ai": 0.0, "leasing": 0.0}
	for id in units:
		var s: Dictionary = Content.services()[id]
		by_path[s.path] += customers.get(id, 0.0) * price_of(id) * service_health(id, cap, dem)
	# Most of the time everything fits, and then nobody has to be asked one by one.
	var enough := not devices.is_empty() and not lab_down() and cap.keys().all(func(k): return cap[k] >= dem[k])
	for l in leases:
		by_path.leasing += l.pay * (1.0 if enough else health(l, cap, dem))
	var gross := 0.0
	for p in by_path:
		by_path[p] *= path_bonus(p)
		gross += by_path[p]
	var power := (0.0 if lab_down() else energy.bill(power_used(), power_price(room_data()))) + energy.fuel()
	var costs := {"power": power, "internet": float(net_plan().daily), "rent": float(room_data().rent), "staff": perk("daily"), "loan": bank.daily()}
	var total: float = power + costs.internet + costs.rent + costs.staff + costs.loan
	return {"gross": gross, "paths": by_path, "costs": costs, "cost_total": total, "net": gross - total}

## Dollars a day for one kilowatt in a room.
func power_price(r: Dictionary) -> float:
	return r.power_price * (1.0 + perk("power_cost")) * edge("power") * story.factor("power")

## What one customer of a service pays per day, before bonuses.
func price_of(id: String) -> float:
	var s: Dictionary = Content.services()[id]
	return s.price * PRICES[int(pricing.get(s.path, 1))].pay

func set_pricing(path: String, level: int) -> void:
	pricing[path] = level
	economy_changed.emit()

func _earn_path(path: String, amount: float) -> void:
	var before := path_level(path)
	path_xp[path] += amount
	if path_level(path) > before:
		var level := path_level(path)
		var work := Content.leases() if path == "leasing" else Content.services().values().filter(func(s): return s.path == path)
		message.emit("%s reached level %d. %s" % [Content.paths()[path].name, level,
			"Pick a specialty under %s." % ("Offers" if path == "leasing" else "Services") if Content.specialties()[path].has(str(level)) else "New work is available." if work.any(func(w): return w.level == level) else "Everything pays a little more."], "good")
		economy_changed.emit()

## The lowest level of a path that still waits for a specialty, or 0.
func open_specialty(path: String) -> int:
	for level in Content.specialties()[path]:
		if path_level(path) >= int(level) and not specialties.has("%s:%s" % [path, level]):
			return int(level)
	return 0

func pick_specialty(path: String, option: int) -> bool:
	var level := open_specialty(path)
	if level == 0:
		return false
	specialties["%s:%d" % [path, level]] = option
	_needs = {}
	economy_changed.emit()
	return true

## Specialties already picked for a path.
func picked_specialties(path: String) -> Array:
	var out := []
	for level in Content.specialties()[path]:
		var option: Variant = specialties.get("%s:%s" % [path, level])
		if option != null:
			out.append(Content.specialties()[path][level][int(option)])
	return out

## Combined multiplier of all picked specialties. Effects without a path count for the whole lab.
func edge(key: String, path := "") -> float:
	if specialties.is_empty():
		return 1.0
	var m := 1.0
	for p in ([path] if path != "" else Content.specialties().keys()):
		for option in picked_specialties(p):
			m *= option.effects.get(key, 1.0)
	return m

## A service with its needs after specialties. Use this instead of the raw data for anything about capacity.
func need(id: String) -> Dictionary:
	if not _needs.has(id):
		var s: Dictionary = Content.services()[id].duplicate()
		for k in ["cores", "tb", "gpu", "mbps"]:
			s[k] *= edge("need_" + k, s.path)
		_needs[id] = s
	return _needs[id]

func _spend(amount: float) -> bool:
	if money + 0.001 < amount:
		message.emit("Not enough cash. You need $%s." % commas(amount), "bad")
		return false
	money -= amount
	return true

## 12345 becomes "12,345" and 1250000 becomes "1.25M".
static func commas(value: float) -> String:
	for unit in [[1.0e12, "T"], [1.0e9, "B"], [1.0e6, "M"]]:
		if absf(value) >= unit[0]:
			var n := value / float(unit[0])
			return ("%.0f" if absf(n - roundf(n)) < 0.005 else ("%.1f" if absf(n) >= 100.0 else "%.2f")) % n + unit[1]
	var s := str(absi(roundi(value)))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if roundi(value) < 0 else "") + s + out


# --- Customers and services -----------------------------------------------------------------------

func market(id: String) -> float:
	var s: Dictionary = Content.services()[id]
	return s.market * PRICES[int(pricing.get(s.path, 1))].demand * (0.45 + reputation / 90.0) * (1.0 + 0.2 * (path_level(s.path) - s.level)) * (1.0 + perk("demand")) * edge("demand", s.path) * season().demand.get(s.path, 1.0) * story.factor("demand", s.path)

func service_target(id: String) -> float:
	return minf(units.get(id, 0) * Content.services()[id].cap, market(id))

func total_customers() -> int:
	var n := 0.0
	for id in customers:
		n += customers[id]
	return int(n + 0.01)

func service_unlocked(id: String) -> bool:
	var s: Dictionary = Content.services()[id]
	return path_level(s.path) >= s.level

func add_unit(id: String) -> bool:
	if not service_unlocked(id):
		return false
	var lacking := missing(need(id))
	if lacking != "":
		message.emit("Not enough free %s for %s." % [lacking, Content.services()[id].name], "bad")
		return false
	units[id] = units.get(id, 0) + 1
	if not customers.has(id):
		var back: Array = _gone.get(id, [1.0, -INF])
		customers[id] = maxf(1.0, back[0] * (1.0 - (hours - back[1]) / RETURN_HOURS))
	economy_changed.emit()
	return true

## How many more units would find customers right now and still fit.
func wanted_units(id: String) -> int:
	var s := need(id)
	var most := ceili((market(id) * 0.98 - units.get(id, 0) * s.cap) / s.cap)
	var free := spare()
	for k in free:
		if s[k] > 0.0: most = mini(most, floori((free[k] + 0.001) / s[k]))
	return maxi(0, most)

## Launches up to count units, as many as fit.
func add_units(id: String, count: int) -> void:
	for n in count:
		if (n > 0 and missing(need(id)) != "") or not add_unit(id):
			return

func remove_unit(id: String, count := 1) -> void:
	if units.get(id, 0) <= 0:
		return
	units[id] = maxi(0, units[id] - count)
	if units[id] == 0:
		_gone[id] = [customers.get(id, 1.0), hours]
		units.erase(id)
		customers.erase(id)
		# What broke in it is gone too, but so are the customers: no free repairs.
		for i in incidents.duplicate():
			if Content.incidents()[i.type].effect == "service" and str(i.target) == id:
				_gone.erase(id)
				end_incident(i.uid, false, "gone, the service was shut down")
	economy_changed.emit()

func _step_customers(h: float) -> void:
	var cap := capacity()
	var dem := demand()
	var worst := 1.0
	for id in units:
		var ok := service_health(id, cap, dem)
		worst = minf(worst, ok)
		var goal := service_target(id) * (0.4 + 0.6 * ok)
		var speed := 0.016 * edge("growth", Content.services()[id].path) if goal > customers[id] else 0.03
		customers[id] = move_toward(lerpf(customers[id], goal, speed * h), goal, 0.01 * h)
	for l in leases:
		worst = minf(worst, health(l, cap, dem))
	if units.is_empty() and leases.is_empty():
		return
	if worst > 0.98:
		reputation += 0.045 * h * (1.0 - reputation / 100.0) * (1.0 + minf(total_customers(), 600.0) / 300.0) * (1.0 + comfort_bonus())
		stats.quiet_days += h / 24.0
	else:
		reputation -= (1.0 - worst) * 0.22 * h
		stats.quiet_days = 0.0
	reputation = clampf(reputation, 0.0, 100.0)


# --- Leases and gigs ------------------------------------------------------------------------------

func _refresh_offers(first: bool) -> void:
	var changed := false
	var level := path_level("leasing")
	# With a front desk, offers do not cost the player any time, so more of them come in.
	var search: int = 2 if _desk_open("signs") else tenant_search
	var room_for := 0 if search == 0 or not opened.has("tenants") else (2 if search == 1 else 3)
	if not first and lease_offers.size() < room_for and rng.randf() < SEARCH[search] * (1.0 + reputation / 200.0) * edge("lease_rate", "leasing"):
		# Small tenants stop asking a big lab, and nobody asks for a hall of GPUs when there is one.
		var gpus := capacity().gpu as float
		var pool := Content.leases().filter(func(t): return t.level <= level and t.level >= level - 2 and (t.gpu == 0 or gpus >= t.gpu * 0.25))
		# Prefer bigger tenants as the path grows.
		var pick: Dictionary = pool[rng.randi() % pool.size()]
		if pick.level < level and rng.randf() < 0.5:
			pick = pool[rng.randi() % pool.size()]
		var o := pick.duplicate(true)
		o.uid = uid()
		o.days_total = roundi(rng.randi_range(int(pick.days[0]), int(pick.days[1])) * edge("lease_days", "leasing"))
		o.pay = roundf(pick.pay * rng.randf_range(0.85, 1.2) * (0.9 + reputation / 250.0) * (1.0 + perk("lease_pay")))
		o.expires = hours + rng.randf_range(72.0, 140.0)
		lease_offers.append(o)
		changed = true
	if first or (opened.has("offers") and gig_offers.size() < 2 and rng.randf() < GIG_CHANCE):
		var fitting := Content.gigs().filter(func(t): return t.tiers[0] <= room_data().tier and t.tiers[1] >= room_data().tier)
		var known := gig_offers.map(func(o): return o.name) + jobs.map(func(j): return j.label)
		var other := fitting.filter(func(t): return not known.has(t.name))
		if not other.is_empty(): fitting = other     # Not the same request twice.
		var g: Dictionary = fitting[0 if first else rng.randi() % fitting.size()]
		var grow := 1.0 + reputation / 70.0 + room * 0.8
		gig_offers.append({"uid": uid(), "name": g.name, "hours": g.hours, "expires": hours + 120.0,
			"pay": roundf(rng.randf_range(g.pay[0], g.pay[1]) * grow)})
		changed = true
	if changed:
		economy_changed.emit()

func _drop_expired() -> void:
	var late := func(o): return o.expires <= hours
	if lease_offers.any(late) or gig_offers.any(late):
		lease_offers = lease_offers.filter(func(o): return o.expires > hours)
		gig_offers = gig_offers.filter(func(o): return o.expires > hours)
		economy_changed.emit()

func sign_lease(offer_uid: int) -> bool:
	for o in lease_offers:
		if o.uid == offer_uid:
			var lacking := missing(o)
			if lacking != "":
				message.emit("Not enough free %s for this lease." % lacking, "bad")
				return false
			lease_offers.erase(o)
			o.days_left = float(o.days_total)
			leases.append(o)
			stats.leases_signed += 1
			economy_changed.emit()
			return true
	return false

func decline_lease(offer_uid: int) -> void:
	lease_offers = lease_offers.filter(func(o): return o.uid != offer_uid)
	economy_changed.emit()

func cancel_lease(lease_uid: int) -> void:
	leases = leases.filter(func(l): return l.uid != lease_uid)
	reputation = maxf(0.0, reputation - 4.0)
	message.emit("Lease cancelled early. Your reputation took a hit.", "bad")
	economy_changed.emit()

func _step_leases(h: float) -> void:
	if leases.is_empty():
		return
	var cap := capacity()
	var dem := demand()
	for l in leases.duplicate():
		l.days_left -= h / 24.0
		l.days_bad = l.get("days_bad", 0.0) + h / 24.0 * (1.0 - health(l, cap, dem))
		if l.days_left <= 0.0:
			leases.erase(l)
			if l.days_bad > l.days_total * 0.3:
				message.emit("%s left. They got too little of what they paid for." % l.who, "bad")
			else:
				stats.leases_done += 1
				reputation = minf(100.0, reputation + 1.5 * edge("lease_reputation", "leasing"))
				message.emit("%s finished their lease happy." % l.who, "good")
			economy_changed.emit()

func take_gig(gig_uid: int) -> bool:
	if jobs.size() >= MAX_JOBS:
		message.emit("Your to-do list is full.", "bad")
		return false
	for g in gig_offers:
		if g.uid == gig_uid:
			gig_offers.erase(g)
			jobs.append({"kind": "gig", "label": g.name, "total": float(g.hours), "left": float(g.hours), "ref": g.uid, "pay": g.pay})
			economy_changed.emit()
			return true
	return false

func _step_jobs(h: float) -> void:
	for i in incidents:
		if i.age >= SELF_START_HOURS and not on_it(i.uid):
			diy_fix(i.uid)
			break
	if not jobs.is_empty():
		var j: Dictionary = jobs[0]
		j.left -= h * (1.0 + comfort_bonus())
		if j.left <= 0.0:
			jobs.pop_front()
			_finish_job(j)
	_step_staff(h)

## Every employee who repairs things picks up problems that nobody is working on.
func _step_staff(h: float) -> void:
	for j in staff_jobs.duplicate():
		j.left -= h * Content.staff()[j.who].speed
		if j.left <= 0.0:
			staff_jobs.erase(j)
			_finish_job(j)
	if incidents.is_empty():
		return
	var order := Content.staff().keys()
	order.reverse()     # The fastest people come last in the file and go first here.
	for id in order:
		var free: int = int(Content.staff()[id].get("repairs", 0)) if staff.has(id) else 0
		free -= staff_jobs.filter(func(j): return j.who == id).size()
		for i in incidents:
			if free <= 0:
				break
			if not staff_on(i.uid) and not jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid):
				staff_jobs.append({"kind": "fix", "label": i.name, "total": i.hours, "left": i.hours, "ref": i.uid, "who": id})
				free -= 1
				economy_changed.emit()

## Your team has enough hands for every open problem, so nobody has to call you.
func team_copes() -> bool:
	var hands := 0
	for id in staff: hands += int(Content.staff()[id].get("repairs", 0))
	return hands > 0 and hands >= incidents.filter(func(i): return not jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid)).size()

## The team has this one, or takes it in a moment.
func in_good_hands(incident_uid: int) -> bool:
	if jobs.any(func(j): return j.kind == "fix" and j.ref == incident_uid): return false
	return staff_on(incident_uid) or team_copes()

func staff_on(incident_uid: int) -> bool:
	return staff_jobs.any(func(j): return j.ref == incident_uid)

## Is someone working on this problem, or has it on the list?
func on_it(incident_uid: int) -> bool:
	return staff_on(incident_uid) or jobs.any(func(j): return j.kind == "fix" and j.ref == incident_uid)

## True while a problem waits for an answer. The first moment does not count, because employees start by themselves.
func needs_you() -> bool:
	return incidents.any(func(i): return i.age >= STEP_HOURS * 2.0 and not on_it(i.uid))

## People at a desk: the front desk signs tenants that fit, sales launches more of what sells.
func _desk_work() -> void:
	if _desk_open("signs"):
		var list := lease_offers.duplicate()
		list.sort_custom(func(a, b): return a.pay > b.pay)
		for o in list:
			if fits(o): sign_lease(o.uid)
	if can_auto_launch() and auto_launch:
		# Only more of what the player runs already: which paths to follow stays a choice.
		var order := units.keys()
		order.sort_custom(func(a, b): return Content.services()[a].cap * Content.services()[a].price > Content.services()[b].cap * Content.services()[b].price)
		for id in order: add_units(id, wanted_units(id))

## Somebody or something is there that could launch new units.
func can_auto_launch() -> bool:
	return _desk_open("launches") or upgrades.has("autoscale")

func _desk_open(what: String) -> bool:
	return staff.keys().any(func(id): return Content.staff()[id].has(what) and not staff_paused.has(id))

func set_paused(id: String, on: bool) -> void:
	if on: staff_paused[id] = true
	else: staff_paused.erase(id)
	economy_changed.emit()

func _finish_job(j: Dictionary) -> void:
	if j.kind == "gig":
		money += j.pay
		today += j.pay
		stats.total_earned += j.pay
		stats.gigs_done += 1
		reputation = minf(100.0, reputation + 0.4)
		message.emit("Gig done: %s. +$%s" % [j.label, commas(j.pay)], "good")
	elif j.kind == "errand":
		message.emit("Done: %s." % j.label, "good")
	else:
		end_incident(j.ref, true, "", j.has("who"))
	economy_changed.emit()


# --- Problems -------------------------------------------------------------------------------------

func incident_rate() -> float:
	return minf(0.04 + 0.008 * devices.size(), room_data().problem_rate) * TROUBLE.get(world.trouble, TROUBLE.some)[0]

## Some quiet days after every problem, and more of them while time runs fast: it is real minutes that people feel.
func _calm_down() -> void:
	_calm_until = hours + float(TROUBLE.get(world.trouble, TROUBLE.some)[1]) * 24.0 * tempo

func _step_incidents(h: float) -> void:
	for i in incidents.duplicate():
		i.age += h
		var def: Dictionary = Content.incidents()[i.type]
		if def.has("auto") and i.age >= def.auto:
			end_incident(i.uid, false)
		elif def.effect == "reputation":
			reputation = maxf(0.0, reputation - def.get("drain", 0.1) * h)
	if devices.is_empty() or incidents.size() >= room_data().max_problems or hours < _calm_until:
		return
	var per_day := h / 24.0 / tempo
	if power_used() > power_max() * 0.85 and rng.randf() < 0.1 * per_day:
		start_incident("breaker")
	elif throttle() < 1.0 and rng.randf() < 0.35 * (1.5 - throttle()) * per_day:
		start_incident("overheat")
	elif hours / 24.0 > GRACE_DAYS and rng.randf() < incident_rate() * per_day:
		_random_incident()

func _random_incident() -> void:
	var pool := []
	var total := 0.0
	for type in Content.incidents():
		var w := _incident_weight(type)
		if w > 0.0:
			total += w
			pool.append([type, w])
	var roll := rng.randf() * total
	for p in pool:
		roll -= p[1]
		if roll <= 0.0:
			var def: Dictionary = Content.incidents()[p[0]]
			if def.has("protect") and protected(def.protect) and rng.randf() > STILL_HAPPENS:
				stats.covered += 1
				_calm_down()
				message.emit(def.covered, "good")
			else:
				start_incident(p[0])
			return

func _incident_weight(type: String) -> float:
	var def: Dictionary = Content.incidents()[type]
	var w: float = def.weight
	if incidents.any(func(i): return i.type == type):
		return 0.0
	if def.has("rooms") and not def.rooms.has(room_data().id):
		return 0.0
	if def.has("min_watts") and heat() < def.min_watts:
		return 0.0
	w *= edge("incident_" + type)
	match type:
		"drive_fail": w *= 0.5 if upgrades.has("backups") else 1.0
		"bad_update": w *= 0.2 if upgrades.has("patching") else 1.0
		"noise": w *= 0.0 if upgrades.has("soundproof") or room > 1 else 1.0
	if _pick_target(def.target) == null:
		return 0.0
	return w

func _pick_target(kind: String) -> Variant:
	if kind == "lab":
		return 0
	if kind == "service":
		return null if units.is_empty() else units.keys()[rng.randi() % units.size()]
	var list := devices.values().filter(func(d):
		var hw: Dictionary = Content.hardware()[d.type]
		if not device_incident(d.uid).is_empty(): return false
		if kind == "storage_device": return hw.tb >= 1.0
		if kind == "hot_device": return hw.watts >= 25.0
		return not hw.has("protects"))
	return null if list.is_empty() else list[rng.randi() % list.size()].uid

func start_incident(type: String, target: Variant = null) -> Dictionary:
	var def: Dictionary = Content.incidents()[type]
	if target == null:
		target = _pick_target(def.target)
	if target == null or incidents.any(func(i): return i.type == type and i.target == target):
		return {}
	var names := {"device": "", "service": ""}
	var price := 0.0
	if def.target.ends_with("device"):
		var hw: Dictionary = Content.hardware()[devices[target].type]
		names.device = hw.name
		price = hw.price
	elif def.target == "service":
		names.service = Content.services()[target].name
	var cost: float = maxf(def.min_cost * room_data().money_scale, def.cost * price)
	if type == "drive_fail" and upgrades.has("backups"):
		cost *= 0.6
	var i := {"uid": uid(), "type": type, "target": target, "name": def.name, "text": def.text.format(names), "short": def.short.format(names),
		"hours": def.hours * (0.65 if upgrades.has("monitoring") else 1.0), "cost": roundf(cost), "age": 0.0}
	incidents.append(i)
	_calm_down()
	_forget()
	incident_started.emit(i)
	layout_changed.emit()
	economy_changed.emit()
	return i

func find_incident(incident_uid: int) -> Dictionary:
	for i in incidents:
		if i.uid == incident_uid:
			return i
	return {}

func pay_fix(incident_uid: int) -> bool:
	var i := find_incident(incident_uid)
	if i.is_empty() or not _spend(i.cost):
		return false
	today -= i.cost
	end_incident(incident_uid, true)
	return true

func diy_fix(incident_uid: int) -> bool:
	var i := find_incident(incident_uid)
	if i.is_empty() or jobs.any(func(j): return j.kind == "fix" and j.ref == incident_uid):
		return false
	# Repairs go ahead of gigs, but behind other repairs.
	var at := 0
	while at < jobs.size() and jobs[at].kind == "fix":
		at += 1
	jobs.insert(at, {"kind": "fix", "label": "Fix: " + i.name, "total": i.hours, "left": i.hours, "ref": i.uid, "pay": 0})
	economy_changed.emit()
	return true

func end_incident(incident_uid: int, fixed: bool, note := "cleared up by itself", quiet := false) -> void:
	var i := find_incident(incident_uid)
	jobs = jobs.filter(func(j): return not (j.kind == "fix" and j.ref == incident_uid))
	staff_jobs = staff_jobs.filter(func(j): return j.ref != incident_uid)
	if i.is_empty():
		return
	incidents.erase(i)
	_forget()
	if fixed:
		stats.incidents_fixed += 1
	# A repair is seen and heard. Words are for what nobody did.
	if not quiet and not fixed: message.emit("%s: %s" % [i.name, note], "good")
	incident_ended.emit(i)
	layout_changed.emit()
	economy_changed.emit()


# --- Shop and placement ---------------------------------------------------------------------------

func owns_model(type: String) -> bool:
	return owned(type) > 0

func item_unlocked(type: String) -> bool:
	return Content.item(type).tier <= room_data().tier

## How many the player has, placed or in storage.
func owned(type: String) -> int:
	return sums().types.get(type, 0) + inventory.get(type, 0)

func buy(type: String, count := 1) -> bool:
	if Content.item(type).get("unique", false) and owned(type) > 0:
		message.emit("One %s is plenty." % Content.item(type).name, "bad")
		return false
	if not item_unlocked(type) or not _spend(Content.item(type).price * count):
		return false
	inventory[type] = inventory.get(type, 0) + count
	economy_changed.emit()
	return true

## Sells from the inventory and returns the money. undo_sale() takes the last one back.
func sell(type: String, count := 1) -> float:
	count = mini(count, inventory.get(type, 0))
	if count <= 0:
		return 0.0
	var paid: float = Content.item(type).price * 0.5 * count
	for n in count: _take(type)
	money += paid
	last_sale = {"type": type, "count": count, "paid": paid}
	economy_changed.emit()
	return paid

func undo_sale() -> bool:
	if last_sale.is_empty() or not _spend(last_sale.paid):
		return false
	give_item(last_sale.type, last_sale.count)
	last_sale = {}
	return true

func _take(type: String) -> void:
	inventory[type] -= 1
	if inventory[type] <= 0:
		inventory.erase(type)

## For rewards. Buying goes through buy().
func give_item(type: String, count: int) -> void:
	inventory[type] = inventory.get(type, 0) + count
	economy_changed.emit()

func _give(type: String) -> void:
	inventory[type] = inventory.get(type, 0) + 1

func footprint(type: String, x: int, y: int, rot: int) -> Array:
	var size: Array = Content.furniture()[type].size
	var w := int(size[0] if rot % 2 == 0 else size[1])
	var h := int(size[1] if rot % 2 == 0 else size[0])
	var cells := []
	for dx in w:
		for dy in h:
			cells.append(Vector2i(x + dx, y + dy))
	return cells

func can_place(type: String, x: int, y: int, rot: int, ignore_uid := 0) -> bool:
	var r := room_data()
	var own := builtin.blocked() if not is_flat(type) else {}
	for c in footprint(type, x, y, rot):
		if c.x < 0 or c.y < 0 or c.x >= r.size[0] or c.y >= r.size[1]:
			return false
		if own.has(c): return false
		for f in furniture:
			if f.uid != ignore_uid and is_flat(f.type) == is_flat(type) and footprint(f.type, f.x, f.y, f.rot).has(c):
				return false
	return true

## Rugs lie under everything else, and only other rugs are in their way.
static func is_flat(type: String) -> bool:
	return Content.item(type).get("flat", false)

## Ready-made racks draw power for everything inside them.
static func item_watts(type: String) -> float:
	var item := Content.item(type)
	var total: float = item.get("watts", 0.0)
	for part in item.get("contains", []):
		total += Content.hardware()[part].watts
	return total

## The same with the better parts that sit in it by now.
func watts_of(type: String) -> float:
	if Content.is_art(type): return 0.0
	var item := Content.item(type)
	var total: float = item.get("watts", 0.0) if Content.is_furniture(type) else bench.hw(type).watts
	for part in item.get("contains", []): total += bench.hw(part).watts
	return total

## Why an item could not be set up right now, or "" when there is room and power for it.
func place_problem(type: String) -> String:
	var item: Dictionary = Content.item(type)
	if item.get("unique", false) and owned(type) > 0:
		return "One is plenty"
	var free := power_max() - power_used(true)
	if watts_of(type) > maxf(free, 0.0):
		return "Needs %s W, only %s W free" % [commas(watts_of(type)), commas(maxf(0.0, free))]
	if Content.is_art(type): return ""
	if Content.is_furniture(type):
		return "" if _has_free_tile(type) else "No free floor space"
	for f in furniture:
		for slot in f.slots.size():
			if f.slots[slot] == 0 and can_mount(type, f.uid, slot):
				return ""
	return {"rack": "Needs a rack with free space", "large": "Needs a free desk or shelf spot"}.get(item.form, "Needs a free spot")

func _has_free_tile(type: String) -> bool:
	var r := room_data()
	var taken := builtin.blocked() if not is_flat(type) else {}
	for f in furniture:
		if is_flat(f.type) != is_flat(type): continue
		for c in footprint(f.type, f.x, f.y, f.rot):
			taken[c] = true
	for x in int(r.size[0]):
		for y in int(r.size[1]):
			for rot in 2:
				if footprint(type, x, y, rot).all(func(c): return c.x < r.size[0] and c.y < r.size[1] and not taken.has(c)):
					return true
	return false

func power_ok(extra: float) -> bool:
	if extra <= 0.0: return true      # A plant is welcome even in the dark.
	if power_used(true) + extra > power_max():
		message.emit("Not enough power for that. Remove something, or see Upgrades, Power.", "bad")
		return false
	return true

func place_furniture(type: String, x: int, y: int, rot: int) -> bool:
	if inventory.get(type, 0) <= 0 or not can_place(type, x, y, rot) or not power_ok(watts_of(type)):
		return false
	_take(type)
	# A ready-made rack turns into a normal rack with devices in it.
	var item: Dictionary = Content.furniture()[type]
	var f := _add_furniture(item.get("becomes", type), x, y, rot)
	if not item.has("becomes"): colors.unpack(f)
	var slot := 0
	for part in item.get("contains", []):
		_install(part, f, slot)
		slot += int(Content.hardware()[part].slots)
	layout_changed.emit()
	economy_changed.emit()
	return true

func _add_furniture(type: String, x: int, y: int, rot: int) -> Dictionary:
	var slots := []
	slots.resize(int(Content.furniture()[type].slots))
	slots.fill(0)
	var f := {"uid": uid(), "type": type, "x": x, "y": y, "rot": rot, "slots": slots}
	furniture.append(f)
	_forget()
	return f

## How many of a kind stand in the room.
func owned_placed(type: String) -> int:
	return furniture.filter(func(f): return f.type == type).size()

func find_furniture(furniture_uid: int) -> Dictionary:
	for f in furniture:
		if f.uid == furniture_uid:
			return f
	return {}

## Move furniture with everything on it.
func move_furniture(furniture_uid: int, x: int, y: int, rot: int) -> bool:
	var f := find_furniture(furniture_uid)
	if f.is_empty() or not can_place(f.type, x, y, rot, furniture_uid):
		return false
	f.x = x
	f.y = y
	f.rot = rot
	layout_changed.emit()
	return true

func store_furniture(furniture_uid: int) -> void:
	var f := find_furniture(furniture_uid)
	if f.is_empty():
		return
	for d in f.slots.duplicate():
		if d != 0 and devices.has(d):
			_remove_device(d)
	colors.pack(f)
	furniture.erase(f)
	_forget()
	_give(f.type)
	layout_changed.emit()
	economy_changed.emit()

# --- Pictures -------------------------------------------------------------------------------------

func wall_length(wall: String) -> float:
	return float(room_data().size[0 if wall.begins_with("z") else 1])

## Inside the wall, and not over another picture. What else is on the wall is checked by the 3D view, which knows it.
func can_hang(type: String, wall: String, along: float, up: float, ignore_uid := 0) -> bool:
	var info := Content.item(type)
	return fits_wall(info.w, info.h, wall, along, up, ignore_uid)

## ceiling: it hangs from the top of the wall, so only the sides matter.
func fits_wall(w: float, h: float, wall: String, along: float, up: float, ignore_uid := 0, ceiling := false) -> bool:
	if absf(along) + w / 2.0 > wall_length(wall) / 2.0 - 0.04 or (not ceiling and (up - h / 2.0 < 0.18 or up + h / 2.0 > WALL_TOP[room] - 0.08)): return false
	return no_picture_at(wall, along, up, w, h, ignore_uid)

func no_picture_at(wall: String, along: float, up: float, w: float, h: float, ignore_uid := 0) -> bool:
	for a in art:
		if a.uid == ignore_uid or a.wall != wall: continue
		var other := Content.item(a.type)
		if absf(a.along - along) < (w + other.w) / 2.0 + 0.06 and absf(a.up - up) < (h + other.h) / 2.0 + 0.06: return false
	return true

func hang(type: String, wall: String, along: float, up: float) -> bool:
	if inventory.get(type, 0) <= 0 or not can_hang(type, wall, along, up): return false
	_take(type)
	art.append({"uid": uid(), "type": type, "wall": wall, "along": along, "up": up})
	stats.pictures_hung = maxi(int(stats.get("pictures_hung", 0)), art.size())
	layout_changed.emit()
	economy_changed.emit()
	return true

func find_art(art_uid: int) -> Dictionary:
	for a in art:
		if a.uid == art_uid: return a
	return {}

func move_art(art_uid: int, wall: String, along: float, up: float) -> bool:
	var a := find_art(art_uid)
	if a.is_empty() or not can_hang(a.type, wall, along, up, art_uid): return false
	a.wall = wall
	a.along = along
	a.up = up
	layout_changed.emit()
	return true

func take_down(art_uid: int) -> void:
	var a := find_art(art_uid)
	if a.is_empty(): return
	art.erase(a)
	_give(a.type)
	layout_changed.emit()
	economy_changed.emit()

## New things in the gallery. What nobody bought is gone for good.
func refresh_gallery() -> void:
	gallery = []
	gallery_day = day()
	for n in 4: gallery.append(Makers.new_art(_taste, room))
	while gallery.size() < 9:
		var piece := Makers.new_piece(_taste, room)
		# A different kind every time, so there is something for everyone.
		if gallery.any(func(t): return t.get_slice(".", 0) == piece.get_slice(".", 0)): continue
		Content.learn(piece)
		gallery.append(piece)

func buy_unique(type: String) -> bool:
	if not gallery.has(type) or not _spend(Content.item(type).price): return false
	gallery.erase(type)
	_give(type)
	stats.uniques = int(stats.get("uniques", 0)) + 1
	if Content.item(type).get("rank", 0) == 2: stats.masterpieces = int(stats.get("masterpieces", 0)) + 1
	economy_changed.emit()
	return true

func gallery_days_left() -> int:
	return maxi(GALLERY_DAYS - (day() - gallery_day), 1)

## Asking for other things costs a little, because somebody has to carry them in.
func gallery_fee() -> float:
	return 10.0 * room_data().money_scale

func ask_gallery() -> bool:
	if not _spend(gallery_fee()): return false
	refresh_gallery()
	economy_changed.emit()
	return true


# --- Hardware in its place ------------------------------------------------------------------------

func can_mount(type: String, furniture_uid: int, slot: int) -> bool:
	var f := find_furniture(furniture_uid)
	if f.is_empty():
		return false
	var hw: Dictionary = Content.hardware()[type]
	if not Content.furniture()[f.type].accepts.has(hw.form):
		return false
	for s in range(slot, slot + int(hw.slots)):
		if s < 0 or s >= f.slots.size() or f.slots[s] != 0:
			return false
	return true

func mount(type: String, furniture_uid: int, slot: int) -> bool:
	if inventory.get(type, 0) <= 0 or not can_mount(type, furniture_uid, slot):
		return false
	var hw: Dictionary = Content.hardware()[type]
	if not power_ok(watts_of(type)):
		return false
	_take(type)
	_install(type, find_furniture(furniture_uid), slot)
	layout_changed.emit()
	economy_changed.emit()
	return true

func _install(type: String, f: Dictionary, slot: int) -> void:
	var d := {"uid": uid(), "type": type, "holder": f.uid, "slot": slot}
	devices[d.uid] = d
	for s in range(slot, slot + int(Content.hardware()[type].slots)):
		f.slots[s] = d.uid
	_forget()

## Puts everything of one type from storage into the first free spots. Returns how many were placed.
func install_all(type: String) -> int:
	var spots := []
	for f in furniture:
		for slot in f.slots.size():
			spots.append([f, slot])
	var done := 0
	for spot in spots:
		if inventory.get(type, 0) > 0 and can_mount(type, spot[0].uid, spot[1]):
			if not power_ok(watts_of(type)):
				break
			_take(type)
			_install(type, spot[0], spot[1])
			done += 1
	if done > 0:
		layout_changed.emit()
		economy_changed.emit()
	return done

func _remove_device(device_uid: int) -> void:
	var i := device_incident(device_uid)
	if not i.is_empty():
		# A broken device cannot be swapped out for free: the repair is billed on removal.
		money -= i.cost
		today -= i.cost
		end_incident(i.uid, false, "repaired for $%s and packed away" % commas(i.cost))
	var d: Dictionary = devices[device_uid]
	var f := find_furniture(d.holder)
	for s in f.slots.size():
		if f.slots[s] == device_uid:
			f.slots[s] = 0
	devices.erase(device_uid)
	_forget()
	_give(d.type)

func unmount(device_uid: int) -> void:
	if devices.has(device_uid):
		_remove_device(device_uid)
		layout_changed.emit()
		economy_changed.emit()


# --- Upgrades and rooms ---------------------------------------------------------------------------

func upgrade_level(id: String) -> int:
	var v: Variant = upgrades.get(id, 0)
	return int(v)

func upgrade_price(id: String) -> float:
	var u: Dictionary = Content.upgrades()[id]
	return u.price * pow(u.get("repeat", 1.0), upgrade_level(id))

func buy_upgrade(id: String) -> bool:
	var u: Dictionary = Content.upgrades()[id]
	if (upgrades.has(id) and not u.has("repeat")) or u.tier > room_data().tier or not _spend(upgrade_price(id)):
		return false
	upgrades[id] = upgrade_level(id) + 1 if u.has("repeat") else true
	economy_changed.emit()
	return true

func hire(id: String) -> bool:
	var who: Dictionary = Content.staff()[id]
	if staff.has(id) or who.tier > room_data().tier or not _spend(who.price):
		return false
	staff[id] = true
	economy_changed.emit()
	return true

func dismiss(id: String) -> void:
	staff.erase(id)
	staff_paused.erase(id)
	staff_jobs = staff_jobs.filter(func(j): return j.who != id)
	economy_changed.emit()

## A line that was set up once stays in the wall, so going back to it is free.
func plan_price(index: int) -> float:
	return 0.0 if index <= maxi(internet, int(stats.best_plan)) else float(Content.internet()[index].setup)

func set_internet(index: int) -> bool:
	var plan: Dictionary = Content.internet()[index]
	if index == internet or plan.tier > room_data().tier or not _spend(plan_price(index)):
		return false
	internet = index
	stats.best_plan = maxi(int(stats.best_plan), index)
	economy_changed.emit()
	return true

func next_room() -> Dictionary:
	return Content.rooms()[room + 1] if room + 1 < Content.rooms().size() else {}

## What the lab as it is now would earn per day in the next room, where rent and power cost more.
func net_after_move() -> float:
	var n := next_room()
	var now := income()
	var power := energy.bill(power_used(), power_price(n)) + energy.fuel()
	return now.gross - power - now.costs.internet - now.costs.staff - now.costs.loan - n.rent

## Offices in other cities. Every one costs more than the last.
func site_price() -> float:
	return Content.SITE_PRICE * pow(Content.SITE_GROWTH, sites.size())

func open_site(id: String) -> bool:
	if sites.has(id) or room_data().tier < 6 or not _spend(site_price()):
		return false
	sites[id] = true
	economy_changed.emit()
	return true

## Pays for the next room. You move with travel(), and rent starts then.
func buy_place() -> bool:
	var n := next_room()
	if n.is_empty() or owned_room > room or not _spend(n.price):
		return false
	owned_room = room + 1
	place_bought.emit(n)
	economy_changed.emit()
	return true

func can_travel(index: int) -> bool:
	return index == room + 1 and index <= owned_room

## Moves the whole lab to a place you own.
func travel(index: int) -> bool:
	if not can_travel(index):
		return false
	var n := next_room()
	room = index
	homes[n.id] = day()
	# Problems tied to the old room stay behind.
	for i in incidents.duplicate():
		if Content.incidents()[i.type].has("rooms") and not Content.incidents()[i.type].rooms.has(n.id):
			end_incident(i.uid, false)
	# Anything that no longer fits goes back to the inventory.
	for f in furniture.duplicate():
		if not can_place(f.type, f.x, f.y, f.rot, f.uid):
			store_furniture(f.uid)
	for a in art.duplicate(): take_down(a.uid)     # New walls, new plans.
	moved_in.emit(n)
	layout_changed.emit()
	economy_changed.emit()
	return true

## Buys the next room and moves in at once, for tests and bots.
func move_room() -> bool:
	return (owned_room > room or buy_place()) and travel(room + 1)

## [first day, last day] in a place you moved out of, or [] when a save from before the map does not know.
func days_in(index: int) -> Array:
	var from: Variant = homes.get(Content.rooms()[index].id)
	var to: Variant = homes.get(Content.rooms()[index + 1].id) if index + 1 < Content.rooms().size() else null
	return [int(from), maxi(int(from), int(to))] if from != null and to != null and index < room else []


# --- Goals and achievements -----------------------------------------------------------------------

func stat(key: String) -> float:
	if key.begins_with("own:"):
		return sums().types.get(key.trim_prefix("own:"), 0)
	match key:
		"devices_placed": return devices.size()
		"customers": return total_customers()
		"room": return room
		"money": return money
		"network_share": return demand().mbps / maxf(1.0, capacity().mbps) if not units.is_empty() else 0.0
		"heat_share": return heat() / maxf(1.0, cooling())
		"reputation": return reputation
		"net_day": return income().net
		"units":
			var n := 0
			for id in units: n += units[id]
			return n
		"staff": return staff.size()
		"sites": return sites.size()
		"internet": return internet
		"kinds": return units.size()
		"paths_2": return ["hosting", "storage", "ai", "leasing"].filter(func(p): return path_level(p) >= 2).size()
		"precautions":
			return ["monitoring", "backups", "patching", "soundproof"].filter(func(id): return upgrades.has(id)).size() \
				+ ["ups_small", "firewall", "ups_rack"].filter(func(t): return sums().types.has(t)).size()
		"cores": return sums().own_cores
		"gpus": return sums().own_gpu
		"storage_tb": return sums().own_tb
		"racks": return sums().racks
		"own_watts": return energy.weather_power() + energy.steady_power()
		"own_share": return energy.share() if energy.weather_power() + energy.steady_power() > 0.0 else 0.0
		"power_share": return power_used() / maxf(1.0, power_max())
		"pictures": return art.size()
		"parts": return fitted.values().reduce(func(sum, v): return sum + int(v), 0)
		"stars": return critics.average() if reviews.size() >= Reviews.KEEP else 0.0
		"rack_servers": return sums().rack_servers
		"owned_mini_pc": return sums().types.get("mini_pc", 0)
		"comfort": return sums().comfort
		"decor_kinds": return sums().types.keys().filter(func(t): return Content.decor().has(t)).size()
		"best_path":
			return ["hosting", "storage", "ai", "leasing"].map(path_level).max()
		"worst_path":
			return ["hosting", "storage", "ai", "leasing"].map(path_level).min()
	return stats.get(key, 0.0)

## The last goal in the file repeats forever, and asks for more every time.
func current_goal() -> Dictionary:
	var goals := Content.goals()
	if goal_index < goals.size() - 1:
		return goals[goal_index]
	var g: Dictionary = goals[-1].duplicate()
	var grow := pow(g.repeat, goal_index - goals.size() + 1)
	g.goal = snappedf(g.goal * grow, 250000.0)
	g.reward = snappedf(g.reward * grow, 250000.0)
	g.text = g.text.replace("{goal}", commas(g.goal))
	return g

## Done now, done before it came up, or done in one of the other ways the goal accepts ("also").
func goal_done(g: Dictionary, net: float) -> bool:
	if goals_met.has(g.text) or (net if g.stat == "net_day" else stat(g.stat)) >= g.goal:
		return true
	return g.has("also") and g.also.keys().any(func(k): return stat(k) >= g.also[k])

## [how far, how much is needed] for the goal on screen. Goals about buying something count the money for it.
func goal_progress() -> Array:
	var g := current_goal()
	if g.stat == "room" and not next_room().is_empty():
		return [clampf(money, 0.0, next_room().price) if owned_room == room else float(next_room().price), float(next_room().price)]
	var buy: String = g.get("guide", "").trim_prefix("buy:")
	if g.get("guide", "").begins_with("buy:") and owned(buy) == 0 and money < Content.item(buy).price:
		return [maxf(0.0, money), float(Content.item(buy).price)]
	return [clampf(income().net if g.stat == "net_day" else stat(g.stat), 0.0, g.goal), float(g.goal)]

## What a rival lab earns per day by now. They grow slowly, so standing still means falling behind.
func rival_income(rival: Dictionary) -> float:
	return rival.income + rival.growth * day()

## Your income for the ranking: the average of the last three days, so one repair bill does not matter.
func average_day() -> float:
	var last := history.slice(-3)
	return 0.0 if last.is_empty() else last.reduce(func(a, b): return a + b, 0.0) / last.size()

## 1 is the best place.
func rank() -> int:
	var mine := average_day()
	return 1 + Content.rivals().filter(func(r): return rival_income(r) > mine).size()

func _check_rank() -> void:
	var passed := Content.rivals().size() + 1 - rank()
	if passed <= stats.rivals_passed:
		return
	stats.rivals_passed = passed
	reputation = minf(100.0, reputation + 1.5)
	var behind := Content.rivals().filter(func(r): return rival_income(r) <= average_day())
	behind.sort_custom(func(a, b): return rival_income(a) > rival_income(b))
	message.emit("You passed %s. You are now number %d in the ranking." % [behind[0].name, rank()], "good")

## Opens the next parts of the interface when their time has come. They never close again.
func _open_steps() -> void:
	for id in Content.table("steps"):
		if opened.has(id): continue
		var step: Dictionary = Content.table("steps")[id]
		if stat(step.stat) >= step.goal or day() >= step.get("or_day", INF):
			opened[id] = true
			step_opened.emit(id)

func _check_progress(net: float) -> void:
	_open_steps()
	for a in Content.achievements():
		if not achieved.has(a.id) and (net if a.stat == "net_day" else stat(a.stat)) >= a.goal:
			achieved[a.id] = day()
			money += a.reward
			achievement_unlocked.emit(a)
	# Goals that are done early count when they come up, so the list never asks for something twice.
	for g in Content.goals().slice(goal_index + 1, goal_index + 9):
		if not g.has("repeat") and not goals_met.has(g.text) and goal_done(g, net): goals_met[g.text] = true
	for n in 9:
		var g := current_goal()
		if not goal_done(g, net):
			break
		goals_met.erase(g.text)
		goal_index += 1
		money += g.reward
		goal_completed.emit(g)


# --- Saving ---------------------------------------------------------------------------------------

const SAVED := ["world", "money", "hours", "reputation", "room", "owned_room", "homes", "internet", "upgrades", "inventory", "furniture", "art", "surfaces", "painted", "packed_looks", "fixtures", "auto_launch", "gallery", "gallery_day", "units",
	"customers", "path_xp", "leases", "lease_offers", "gig_offers", "jobs", "staff", "staff_jobs", "staff_paused", "sites", "goals_met", "tips", "opened", "own_power", "fitted", "loan", "pricing", "reviews", "review_clock", "tenant_search", "specialties", "incidents", "achieved",
	"goal_index", "stats", "history", "today", "next_uid"]
const INT_KEYS := ["uid", "x", "y", "rot", "holder", "slot", "ref"]

## What every entry of a list must contain. A save that misses any of it is treated as damaged.
const SHAPES := {
	"furniture": ["uid", "type", "x", "y", "rot", "slots"], "art": ["uid", "type", "wall", "along", "up"], "devices": ["uid", "type", "holder", "slot"],
	"incidents": ["uid", "type", "target", "name", "text", "hours", "cost", "age"], "jobs": ["kind", "label", "total", "left", "ref"], "staff_jobs": ["label", "total", "left", "ref", "who"],
	"leases": ["uid", "who", "pay", "cores", "tb", "gpu", "mbps", "days_left", "days_total"],
	"lease_offers": ["uid", "who", "need", "pay", "cores", "tb", "gpu", "mbps", "days_total", "expires"], "gig_offers": ["uid", "name", "hours", "pay", "expires"]}

var load_note := ""        ## what the player should know about the last load, "" when it went fine

func to_save() -> Dictionary:
	var out := {"version": SAVE_VERSION, "devices": devices.values(), "character": character, "story": story.to_save(), "saved_at": Time.get_unix_time_from_system()}
	for k in SAVED:
		out[k] = get(k)
	return out

## Saves from before 0.3 keep the one helper among the improvements.
static func _migrate(data: Dictionary) -> void:
	if data.get("upgrades") is Dictionary and data.upgrades.has("helper"):
		data.upgrades.erase("helper")
		data.staff = {"helper": true}
		if data.get("helper_job") is Dictionary and not data.helper_job.is_empty():
			data.staff_jobs = [data.helper_job.merged({"who": "helper"})]
	data.erase("helper_job")
	# The solar roof became real panels in 0.7.
	if data.get("upgrades") is Dictionary and data.upgrades.has("solar"):
		data.upgrades.erase("solar")
		data.own_power = {"array": 20, "cabinet": 3}

## Checks everything before from_save() touches the running state.
func save_ok(data: Dictionary) -> bool:
	var version: Variant = data.get("version")
	if not (version is int or version is float) or int(version) != SAVE_VERSION or not data.get("devices") is Array:
		return false
	for k in SAVED:
		if data.has(k) and _kind(data[k]) != _kind(get(k)):
			return false
	if not _story_ok(data.get("story", {})) or _kind(data.get("saved_at", 0.0)) != TYPE_FLOAT:
		return false
	for k in SHAPES:
		for entry in data.get(k, []):
			if not entry is Dictionary or not entry.has_all(SHAPES[k]):
				return false
	if not range(Content.rooms().size()).has(int(data.get("owned_room", 0))) or not data.get("homes", {}).values().all(func(d): return d is int or d is float):
		return false
	if not data.has("furniture") or not range(Content.rooms().size()).has(int(data.get("room", 0))) or not range(Content.internet().size()).has(int(data.get("internet", 0))):
		return false
	var known := {}
	for f in data.furniture:
		if not Content.known(f.type) or not Content.is_furniture(f.type) or not f.slots is Array:
			return false
		known[int(f.uid)] = true
	for d in data.devices:
		if not Content.hardware().has(d.type) or not known.has(int(d.holder)):
			return false
		known[int(d.uid)] = true
	for i in data.get("incidents", []):
		if not Content.incidents().has(i.type):
			return false
		if Content.incidents()[i.type].effect == "device" and not known.has(int(i.target)):
			return false
	for table in [["units", Content.services()], ["customers", Content.services()], ["upgrades", Content.upgrades()], ["staff", Content.staff()], ["sites", Content.sites()], ["own_power", Energy.sources()]]:
		for id in data.get(table[0], {}):
			if not table[1].has(id):
				return false
	for key in data.get("specialties", {}):
		var at: PackedStringArray = key.split(":")
		if at.size() != 2 or not Content.specialties().has(at[0]) or not Content.specialties()[at[0]].has(at[1]) or not int(data.specialties[key]) in [0, 1]:
			return false
	if not data.get("art", []).all(func(a): return Makers.is_art(a.type) and Content.known(a.type) and a.wall in ["x0", "x1", "z0", "z1"]): return false
	return data.get("inventory", {}).keys().all(func(t): return Content.known(t))

func _story_ok(data: Variant) -> bool:
	if not data is Dictionary or not data.get("state", {}) is Dictionary or not data.get("buffs", []) is Array:
		return false
	for k in story.state:
		if _kind(data.get("state", {}).get(k, story.state[k])) != _kind(story.state[k]):
			return false
	for c in data.get("state", {}).get("chain", []):
		if not c is Dictionary or not c.has_all(["event", "at"]) or not Content.events().has(c.event):
			return false
	return data.get("buffs", []).all(func(b): return b is Dictionary and b.has_all(["kind", "path", "mult", "amount", "hours", "name"]))

static func _kind(v: Variant) -> int:
	return TYPE_FLOAT if v is int else typeof(v)

func from_save(data: Dictionary) -> bool:
	_migrate(data)
	if not save_ok(data):
		return false
	for k in SAVED:
		if data.has(k):
			var value: Variant = _fix_types(data[k])
			if k in ["stats", "path_xp", "world", "pricing"]:
				# Keep the starting value of anything that was added after this save was made.
				value.merge(get(k))
			set(k, value)
	character = Looks.clean(data.get("character"))     # Never a reason to refuse a save.
	world.pet = Pets.clean(world.pet)
	devices = {}
	for d in data.devices:
		var dev: Dictionary = _fix_types(d)
		devices[dev.uid] = dev
	away_seconds = maxf(0.0, Time.get_unix_time_from_system() - float(data.get("saved_at", Time.get_unix_time_from_system())))
	if data.has("story"):
		story.from_save(data.story)
	for f in furniture:
		f.slots = f.slots.map(func(s): return int(s))
	for i in incidents:
		if i.target is float:
			i.target = int(i.target)
	for table in [inventory, units]:
		for k in table:
			table[k] = int(table[k])
	painter.clean()
	colors.clean()
	builtin.clean()
	stats.best_plan = maxi(int(stats.best_plan), internet)
	tenant_search = int(tenant_search)
	_needs = {}
	bench.forget()
	if gallery.is_empty(): refresh_gallery()
	_forget()
	_open_steps()
	layout_changed.emit()
	economy_changed.emit()
	return true

## JSON turns every number into a float. Ids and grid positions must be whole numbers again.
func _fix_types(v: Variant) -> Variant:
	if v is Dictionary:
		for k in v:
			v[k] = int(v[k]) if INT_KEYS.has(k) and v[k] is float else _fix_types(v[k])
	elif v is Array:
		for n in v.size():
			v[n] = _fix_types(v[n])
	return v

static func save_exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

func save_file(path: String) -> bool:
	# Write to a second file first so a crash cannot destroy the only save. The previous save stays as a backup.
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	var written := f.store_string(JSON.stringify(to_save(), "\t", true, true))
	f.close()
	if not written:
		return false
	if FileAccess.file_exists(path):
		_rename(path, path + ".bak")
	return _rename(path + ".tmp", path) == OK

## A save that cannot be read is never overwritten: it is moved aside and the backup is tried instead.
func load_file(path: String) -> bool:
	load_note = ""
	if _read_save(path):
		return true
	if FileAccess.file_exists(path):
		var aside := "%s-damaged-%d.json" % [path.get_basename(), int(Time.get_unix_time_from_system())]
		_rename(path, aside)
		load_note = "Your save could not be read. It was kept as %s." % aside.get_file()
	if _read_save(path + ".bak"):
		load_note = "Your last save could not be read, so the backup from day %d was loaded." % day()
		return true
	return false

func _read_save(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var json := JSON.new()
	return json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary and from_save(json.data)

func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


# --- Time away ------------------------------------------------------------------------------------

const AWAY_SECONDS_PER_DAY := 600.0      ## real seconds away that count as one game day
const AWAY_MAX_DAYS := 12.0
const AWAY_SHARE := 0.5

## Pays part of the usual income for the time the game was closed. Returns the amount.
func earn_while_away(seconds: float) -> float:
	var days := clampf(seconds / AWAY_SECONDS_PER_DAY, 0.0, AWAY_MAX_DAYS)
	var sum := floorf(maxf(0.0, income().net) * days * AWAY_SHARE)
	if days < 0.1 or sum < 1.0:
		return 0.0
	money += sum
	stats.total_earned += sum
	return sum

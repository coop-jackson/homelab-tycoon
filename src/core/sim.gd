extends RefCounted
## The whole game without graphics. The 3D view and the interface read this state and call its
## action functions. Tests and the pacing bot run it directly.

const Content := preload("res://src/core/content.gd")
const Story := preload("res://src/core/story.gd")

signal layout_changed          ## furniture, devices, room or online state changed
signal economy_changed         ## services, leases, upgrades or offers changed
signal message(text: String, kind: String)  ## kind: info, good, bad
signal incident_started(incident: Dictionary)
signal incident_ended(incident: Dictionary)
signal achievement_unlocked(achievement: Dictionary)
signal goal_completed(goal: Dictionary)
signal story_event(id: String)             ## waits in story.state.pending until story.choose()

const SAVE_VERSION := 1
const STEP_HOURS := 0.25
const POWER_PRICE := 0.18                 ## dollars per kWh
const PATH_LEVELS := [0.0, 200.0, 2000.0, 14000.0, 80000.0]
const PATH_BONUS := 0.06
const MAX_JOBS := 4
const MAX_INCIDENTS := 4
const GRACE_DAYS := 3.0

var rng := RandomNumberGenerator.new()

var money := 60.0
var hours := 8.0                          ## in-game hours since day 0, 00:00
var reputation := 10.0
var room := 0
var internet := 0
var upgrades := {}                        ## id -> true
var inventory := {}                       ## type -> count
var furniture := []                       ## {uid, type, x, y, rot, slots:[device uid or 0]}
var devices := {}                         ## uid -> {uid, type, holder, slot}
var units := {}                           ## service id -> deployed units
var customers := {}                       ## service id -> float
var path_xp := {"hosting": 0.0, "storage": 0.0, "ai": 0.0, "leasing": 0.0}
var leases := []                          ## signed: template fields + {uid, days_left}
var lease_offers := []                    ## template fields + {uid, expires}
var gig_offers := []                      ## {uid, name, hours, pay, expires}
var jobs := []                            ## your queue: {kind, label, total, left, ref, pay}
var helper_job := {}
var incidents := []                       ## {uid, type, target, text, name, hours, cost, age}
var achieved := {}
var goal_index := 0
var stats := {"total_earned": 0.0, "gigs_done": 0, "leases_done": 0, "leases_signed": 0, "incidents_fixed": 0, "quiet_days": 0.0, "pets": 0}
var history := []                         ## net income per finished day
var today := 0.0
var next_uid := 1
var away_seconds := 0.0                   ## real time since the loaded save was written
var story := Story.new(self)

var _step_left := 0.0
var _offer_clock := 0.0


func _init(seed_value := 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()

func new_game() -> void:
	_add_furniture("desk", 0, 0, 0)
	inventory = {"laptop": 1, "usb_drive": 1}
	_refresh_offers(true)
	layout_changed.emit()
	economy_changed.emit()

func uid() -> int:
	next_uid += 1
	return next_uid - 1


# --- Time -----------------------------------------------------------------------------------------

func day() -> int:
	return int(hours / 24.0) + 1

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
	_offer_clock += h
	if _offer_clock >= 6.0:
		_offer_clock = 0.0
		_refresh_offers(false)
	if day() != was_day:
		history.append(today)
		if history.size() > 60:
			history.pop_front()
		today = 0.0
		if money < -150.0:
			reputation = maxf(0.0, reputation - 3.0)
			message.emit("You are in debt. Unpaid bills are hurting your reputation.", "bad")
	_check_progress()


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

## Broken devices draw nothing, but their share still counts when something new is placed.
func power_used(with_broken := false) -> float:
	var total := 0.0
	var broken := {} if with_broken else _broken()
	for d in devices.values():
		if not broken.has(d.uid):
			total += Content.hardware()[d.type].watts
	for f in furniture:
		total += Content.furniture()[f.type].get("watts", 0.0)
	return total

func power_max() -> float:
	return room_data().power * (1.5 if upgrades.has("circuit") else 1.0)

func heat() -> float:
	var total := 0.0
	if lab_down():
		return total
	var broken := _broken()
	for d in devices.values():
		if not broken.has(d.uid):
			total += Content.hardware()[d.type].watts
	return total

func cooling() -> float:
	var total: float = room_data().cooling
	for f in furniture:
		total += Content.furniture()[f.type].get("cooling", 0.0)
	return total * story.factor("cooling")

## Hot labs slow down. 1.0 means no slowdown.
func throttle() -> float:
	var h := heat()
	return 1.0 if h <= cooling() else clampf(cooling() / h, 0.4, 1.0)

func protected(kind: String) -> bool:
	for d in devices.values():
		if Content.hardware()[d.type].get("protects", "") == kind and device_incident(d.uid).is_empty():
			return true
	return false

## What the lab can offer right now.
func capacity() -> Dictionary:
	var c := {"cores": 0.0, "tb": 0.0, "gpu": 0.0, "mbps": float(net_plan().mbps) * story.factor("network")}
	var broken := _broken()
	for d in ([] if lab_down() else devices.values()):
		if not broken.has(d.uid):
			var hw: Dictionary = Content.hardware()[d.type]
			for k in ["cores", "tb", "gpu"]:
				c[k] += hw[k]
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
		var s: Dictionary = Content.services()[id]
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
	return health(Content.services()[id], cap, dem)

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
			if Content.incidents()[i.type].effect == "service" and units.has(i.target) and (need.is_empty() or Content.services()[i.target] == need):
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
	return (1.0 + PATH_BONUS * (path_level(path) - 1)) * story.factor("income", path)

## Daily rates at this moment.
func income() -> Dictionary:
	var cap := capacity()
	var dem := demand()
	var by_path := {"hosting": 0.0, "storage": 0.0, "ai": 0.0, "leasing": 0.0}
	for id in units:
		var s: Dictionary = Content.services()[id]
		by_path[s.path] += customers.get(id, 0.0) * s.price * path_bonus(s.path) * service_health(id, cap, dem)
	for l in leases:
		by_path.leasing += l.pay * path_bonus("leasing") * health(l, cap, dem)
	var gross := 0.0
	for p in by_path:
		gross += by_path[p]
	var power := 0.0 if lab_down() else power_used() / 1000.0 * 24.0 * POWER_PRICE * story.factor("power")
	var staff: float = Content.upgrades().helper.daily if upgrades.has("helper") else 0.0
	var costs := {"power": power, "internet": float(net_plan().daily), "rent": float(room_data().rent), "helper": staff}
	var total: float = power + costs.internet + costs.rent + costs.helper
	return {"gross": gross, "paths": by_path, "costs": costs, "cost_total": total, "net": gross - total}

func _earn_path(path: String, amount: float) -> void:
	var before := path_level(path)
	path_xp[path] += amount
	if path_level(path) > before:
		message.emit("%s reached level %d. New work is available." % [Content.paths()[path].name, path_level(path)], "good")
		economy_changed.emit()

func _spend(amount: float) -> bool:
	if money + 0.001 < amount:
		message.emit("Not enough cash. You need $%s." % commas(amount), "bad")
		return false
	money -= amount
	return true

static func commas(value: float) -> String:
	var s := str(absi(roundi(value)))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if roundi(value) < 0 else "") + s + out


# --- Customers and services -----------------------------------------------------------------------

func market(id: String) -> float:
	var s: Dictionary = Content.services()[id]
	return s.market * (0.45 + reputation / 90.0) * (1.0 + 0.2 * (path_level(s.path) - s.level)) * story.factor("demand", s.path)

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
	var lacking := missing(Content.services()[id])
	if lacking != "":
		message.emit("Not enough free %s for %s." % [lacking, Content.services()[id].name], "bad")
		return false
	units[id] = units.get(id, 0) + 1
	if not customers.has(id):
		customers[id] = 1.0
	economy_changed.emit()
	return true

func remove_unit(id: String) -> void:
	if units.get(id, 0) <= 0:
		return
	units[id] -= 1
	if units[id] == 0:
		units.erase(id)
		customers.erase(id)
	economy_changed.emit()

func _step_customers(h: float) -> void:
	var cap := capacity()
	var dem := demand()
	var worst := 1.0
	for id in units:
		var ok := service_health(id, cap, dem)
		worst = minf(worst, ok)
		var goal := service_target(id) * (0.4 + 0.6 * ok)
		var speed := 0.016 if goal > customers[id] else 0.03
		customers[id] = move_toward(lerpf(customers[id], goal, speed * h), goal, 0.01 * h)
	for l in leases:
		worst = minf(worst, health(l, cap, dem))
	if units.is_empty() and leases.is_empty():
		return
	if worst > 0.98:
		reputation += 0.045 * h * (1.0 - reputation / 100.0) * (1.0 + minf(total_customers(), 600.0) / 300.0)
		stats.quiet_days += h / 24.0
	else:
		reputation -= (1.0 - worst) * 0.22 * h
		stats.quiet_days = 0.0
	reputation = clampf(reputation, 0.0, 100.0)


# --- Leases and gigs ------------------------------------------------------------------------------

func _refresh_offers(first: bool) -> void:
	var changed := false
	var level := path_level("leasing")
	if not first and lease_offers.size() < 2 + level and rng.randf() < 0.45 + reputation / 250.0:
		var pool := Content.leases().filter(func(t): return t.level <= level and (t.gpu == 0 or capacity().gpu > 0))
		# Prefer bigger tenants as the path grows.
		var pick: Dictionary = pool[rng.randi() % pool.size()]
		if pick.level < level and rng.randf() < 0.5:
			pick = pool[rng.randi() % pool.size()]
		var o := pick.duplicate(true)
		o.uid = uid()
		o.days_total = rng.randi_range(int(pick.days[0]), int(pick.days[1]))
		o.pay = roundf(pick.pay * rng.randf_range(0.85, 1.2) * (0.9 + reputation / 250.0))
		o.expires = hours + rng.randf_range(30.0, 72.0)
		lease_offers.append(o)
		changed = true
	if first or (gig_offers.size() < 2 and rng.randf() < 0.3):
		var g: Dictionary = Content.gigs()[0 if first else rng.randi() % Content.gigs().size()]
		var grow := 1.0 + reputation / 70.0 + room * 0.8
		gig_offers.append({"uid": uid(), "name": g.name, "hours": g.hours, "expires": hours + 60.0,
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
				reputation = minf(100.0, reputation + 1.5)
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
	if not jobs.is_empty():
		var j: Dictionary = jobs[0]
		j.left -= h
		if j.left <= 0.0:
			jobs.pop_front()
			_finish_job(j)
	if upgrades.has("helper"):
		if helper_job.is_empty():
			for i in incidents:
				if not jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid):
					helper_job = {"kind": "fix", "label": i.name, "total": i.hours, "left": i.hours, "ref": i.uid}
					economy_changed.emit()
					break
		else:
			helper_job.left -= h
			if helper_job.left <= 0.0:
				var done := helper_job
				helper_job = {}
				_finish_job(done)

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
		end_incident(j.ref, true)
	economy_changed.emit()


# --- Problems -------------------------------------------------------------------------------------

func incident_rate() -> float:
	return minf(0.10 + 0.028 * devices.size(), 0.55)

func _step_incidents(h: float) -> void:
	for i in incidents.duplicate():
		i.age += h
		var def: Dictionary = Content.incidents()[i.type]
		if def.has("auto") and i.age >= def.auto:
			end_incident(i.uid, false)
		elif def.effect == "reputation":
			reputation = maxf(0.0, reputation - 0.1 * h)
	if devices.is_empty() or incidents.size() >= MAX_INCIDENTS:
		return
	var per_day := h / 24.0
	if power_used() > power_max() * 0.85 and rng.randf() < 0.35 * per_day:
		start_incident("breaker")
	if throttle() < 1.0 and rng.randf() < (1.5 - throttle()) * per_day:
		start_incident("overheat")
	if hours / 24.0 > GRACE_DAYS and rng.randf() < incident_rate() * per_day:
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
			start_incident(p[0])
			return

func _incident_weight(type: String) -> float:
	var def: Dictionary = Content.incidents()[type]
	var w: float = def.weight
	if incidents.any(func(i): return i.type == type):
		return 0.0
	if def.has("rooms") and not def.rooms.has(room_data().id):
		return 0.0
	if def.has("protect") and protected(def.protect):
		w *= 0.12
	if def.has("min_watts") and heat() < def.min_watts:
		return 0.0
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
	var cost: float = maxf(def.min_cost * (1.0 + room * 1.5), def.cost * price)
	if type == "drive_fail" and upgrades.has("backups"):
		cost *= 0.6
	var i := {"uid": uid(), "type": type, "target": target, "name": def.name, "text": def.text.format(names),
		"hours": def.hours * (0.65 if upgrades.has("monitoring") else 1.0), "cost": roundf(cost), "age": 0.0}
	incidents.append(i)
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

func end_incident(incident_uid: int, fixed: bool, note := "cleared up by itself") -> void:
	var i := find_incident(incident_uid)
	jobs = jobs.filter(func(j): return not (j.kind == "fix" and j.ref == incident_uid))
	if helper_job.get("ref", -1) == incident_uid:
		helper_job = {}
	if i.is_empty():
		return
	incidents.erase(i)
	if fixed:
		stats.incidents_fixed += 1
	message.emit("%s: %s" % [i.name, "fixed" if fixed else note], "good")
	incident_ended.emit(i)
	layout_changed.emit()
	economy_changed.emit()


# --- Shop and placement ---------------------------------------------------------------------------

func item_unlocked(type: String) -> bool:
	return Content.item(type).tier <= room_data().tier

func buy(type: String) -> bool:
	if not item_unlocked(type) or not _spend(Content.item(type).price):
		return false
	inventory[type] = inventory.get(type, 0) + 1
	economy_changed.emit()
	return true

func sell(type: String) -> void:
	if inventory.get(type, 0) <= 0:
		return
	_take(type)
	money += Content.item(type).price * 0.5
	economy_changed.emit()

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
	for c in footprint(type, x, y, rot):
		if c.x < 0 or c.y < 0 or c.x >= r.size[0] or c.y >= r.size[1]:
			return false
		for b in r.blocked:
			if int(b[0]) == c.x and int(b[1]) == c.y:
				return false
		for f in furniture:
			if f.uid != ignore_uid and footprint(f.type, f.x, f.y, f.rot).has(c):
				return false
	return true

## Why an item could not be set up right now, or "" when there is room and power for it.
func place_problem(type: String) -> String:
	var item: Dictionary = Content.item(type)
	var free := power_max() - power_used(true)
	if item.get("watts", 0.0) > free:
		return "Needs %d W, only %d W free" % [item.watts, maxf(0.0, free)]
	if Content.is_furniture(type):
		return "" if _has_free_tile(type) else "No free floor space"
	for f in furniture:
		for slot in f.slots.size():
			if f.slots[slot] == 0 and can_mount(type, f.uid, slot):
				return ""
	return {"rack": "Needs a rack with free space", "large": "Needs a free desk or shelf spot"}.get(item.form, "Needs a free spot")

func _has_free_tile(type: String) -> bool:
	var r := room_data()
	var taken := {}
	for b in r.blocked:
		taken[Vector2i(int(b[0]), int(b[1]))] = true
	for f in furniture:
		for c in footprint(f.type, f.x, f.y, f.rot):
			taken[c] = true
	for x in int(r.size[0]):
		for y in int(r.size[1]):
			for rot in 2:
				if footprint(type, x, y, rot).all(func(c): return c.x < r.size[0] and c.y < r.size[1] and not taken.has(c)):
					return true
	return false

func power_ok(extra: float) -> bool:
	if power_used(true) + extra > power_max():
		message.emit("Not enough power for that. Remove something or upgrade the circuit.", "bad")
		return false
	return true

func place_furniture(type: String, x: int, y: int, rot: int) -> bool:
	if inventory.get(type, 0) <= 0 or not can_place(type, x, y, rot) or not power_ok(Content.furniture()[type].get("watts", 0.0)):
		return false
	_take(type)
	_add_furniture(type, x, y, rot)
	layout_changed.emit()
	economy_changed.emit()
	return true

func _add_furniture(type: String, x: int, y: int, rot: int) -> Dictionary:
	var slots := []
	slots.resize(int(Content.furniture()[type].slots))
	slots.fill(0)
	var f := {"uid": uid(), "type": type, "x": x, "y": y, "rot": rot, "slots": slots}
	furniture.append(f)
	return f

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
	furniture.erase(f)
	_give(f.type)
	layout_changed.emit()
	economy_changed.emit()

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
	if not power_ok(hw.watts):
		return false
	_take(type)
	var d := {"uid": uid(), "type": type, "holder": furniture_uid, "slot": slot}
	devices[d.uid] = d
	for s in range(slot, slot + int(hw.slots)):
		find_furniture(furniture_uid).slots[s] = d.uid
	layout_changed.emit()
	economy_changed.emit()
	return true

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
	_give(d.type)

func unmount(device_uid: int) -> void:
	if devices.has(device_uid):
		_remove_device(device_uid)
		layout_changed.emit()
		economy_changed.emit()


# --- Upgrades and rooms ---------------------------------------------------------------------------

func buy_upgrade(id: String) -> bool:
	var u: Dictionary = Content.upgrades()[id]
	if upgrades.has(id) or u.tier > room_data().tier or not _spend(u.price):
		return false
	upgrades[id] = true
	message.emit("%s is ready." % u.name, "good")
	economy_changed.emit()
	return true

func dismiss_helper() -> void:
	upgrades.erase("helper")
	helper_job = {}
	economy_changed.emit()

func set_internet(index: int) -> bool:
	var plan: Dictionary = Content.internet()[index]
	if index == internet or plan.tier > room_data().tier:
		return false
	if index > internet and not _spend(plan.setup):
		return false
	internet = index
	message.emit("Switched to %s." % plan.name, "good")
	economy_changed.emit()
	return true

func next_room() -> Dictionary:
	return Content.rooms()[room + 1] if room + 1 < Content.rooms().size() else {}

func move_room() -> bool:
	var n := next_room()
	if n.is_empty() or not _spend(n.price):
		return false
	room += 1
	# Problems tied to the old room stay behind.
	for i in incidents.duplicate():
		if Content.incidents()[i.type].has("rooms") and not Content.incidents()[i.type].rooms.has(n.id):
			end_incident(i.uid, false)
	# Anything that no longer fits goes back to the inventory.
	for f in furniture.duplicate():
		if not can_place(f.type, f.x, f.y, f.rot, f.uid):
			store_furniture(f.uid)
	message.emit("Welcome to the %s." % n.name.to_lower(), "good")
	layout_changed.emit()
	economy_changed.emit()
	return true


# --- Goals and achievements -----------------------------------------------------------------------

func stat(key: String) -> float:
	match key:
		"devices_placed": return devices.size()
		"customers": return total_customers()
		"room": return room
		"money": return money
		"reputation": return reputation
		"net_day": return income().net
		"units":
			var n := 0
			for id in units: n += units[id]
			return n
		"gpus": return _sum_hardware("gpu")
		"storage_tb": return _sum_hardware("tb")
		"racks": return furniture.filter(func(f): return f.type.ends_with("_rack")).size()
		"rack_servers": return devices.values().filter(func(d): return Content.hardware()[d.type].form == "rack").size()
		"owned_mini_pc": return devices.values().filter(func(d): return d.type == "mini_pc").size()
		"best_path":
			return ["hosting", "storage", "ai", "leasing"].map(path_level).max()
		"worst_path":
			return ["hosting", "storage", "ai", "leasing"].map(path_level).min()
	return stats.get(key, 0.0)

func _sum_hardware(key: String) -> float:
	var n := 0.0
	for d in devices.values():
		n += Content.hardware()[d.type][key]
	return n

func current_goal() -> Dictionary:
	return Content.goals()[goal_index] if goal_index < Content.goals().size() else {}

func _check_progress() -> void:
	for a in Content.achievements():
		if not achieved.has(a.id) and stat(a.stat) >= a.goal:
			achieved[a.id] = day()
			money += a.reward
			achievement_unlocked.emit(a)
	var g := current_goal()
	if not g.is_empty() and stat(g.stat) >= g.goal:
		goal_index += 1
		money += g.reward
		goal_completed.emit(g)


# --- Saving ---------------------------------------------------------------------------------------

const SAVED := ["money", "hours", "reputation", "room", "internet", "upgrades", "inventory", "furniture", "units",
	"customers", "path_xp", "leases", "lease_offers", "gig_offers", "jobs", "helper_job", "incidents", "achieved",
	"goal_index", "stats", "history", "today", "next_uid"]
const INT_KEYS := ["uid", "x", "y", "rot", "holder", "slot", "ref"]

## What every entry of a list must contain. A save that misses any of it is treated as damaged.
const SHAPES := {
	"furniture": ["uid", "type", "x", "y", "rot", "slots"], "devices": ["uid", "type", "holder", "slot"],
	"incidents": ["uid", "type", "target", "name", "text", "hours", "cost", "age"], "jobs": ["kind", "label", "total", "left", "ref"],
	"leases": ["uid", "who", "pay", "cores", "tb", "gpu", "mbps", "days_left", "days_total"],
	"lease_offers": ["uid", "who", "need", "pay", "cores", "tb", "gpu", "mbps", "days_total", "expires"], "gig_offers": ["uid", "name", "hours", "pay", "expires"]}

var load_note := ""        ## what the player should know about the last load, "" when it went fine

func to_save() -> Dictionary:
	var out := {"version": SAVE_VERSION, "devices": devices.values(), "story": story.to_save(), "saved_at": Time.get_unix_time_from_system()}
	for k in SAVED:
		out[k] = get(k)
	return out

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
	if not data.has("furniture") or not range(Content.rooms().size()).has(int(data.get("room", 0))) or not range(Content.internet().size()).has(int(data.get("internet", 0))):
		return false
	var known := {}
	for f in data.furniture:
		if not Content.furniture().has(f.type) or not f.slots is Array:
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
	for table in [["units", Content.services()], ["customers", Content.services()], ["upgrades", Content.upgrades()]]:
		for id in data.get(table[0], {}):
			if not table[1].has(id):
				return false
	return data.get("inventory", {}).keys().all(func(t): return Content.hardware().has(t) or Content.furniture().has(t))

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
	if not save_ok(data):
		return false
	for k in SAVED:
		if data.has(k):
			var value: Variant = _fix_types(data[k])
			if k == "stats" or k == "path_xp":
				# Keep the starting value of anything that was added after this save was made.
				value.merge(get(k))
			set(k, value)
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

static func save_exists(path := "user://save.json") -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

func save_file(path := "user://save.json") -> bool:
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
func load_file(path := "user://save.json") -> bool:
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
const AWAY_MAX_DAYS := 6.0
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

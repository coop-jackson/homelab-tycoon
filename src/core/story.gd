extends RefCounted
## Random story events with choices, and the temporary effects they leave behind.
## Definitions live in data/events.json. The sim owns one of these and saves its state.

const Content := preload("res://src/core/content.gd")

const FIRST_DAY := 7.0
const GAP_DAYS := [6.0, 11.0]         ## time between events
const WAIT_HOURS := 24.0              ## unanswered events pick their last choice

var sim: WeakRef                      ## weak, so the sim and its story can be freed
var state := {"next": FIRST_DAY * 24.0, "seen": {}, "pending": "", "asked": 0.0, "chain": [], "guests": []}      ## guests: {kind, count, left, seed}, see people.gd
var patient := false                  ## the game sets this: the card on screen waits as long as the player needs
var buffs := []                       ## {kind, path, mult, amount, hours, name}

func _init(owner: RefCounted) -> void:
	sim = weakref(owner)

func step(h: float) -> void:
	var s: Variant = sim.get_ref()
	for b in buffs.duplicate():
		b.hours -= h
		if b.kind == "cash":
			s.money += b.amount / 24.0 * h
			s.today += b.amount / 24.0 * h
		if b.hours <= 0.0:
			buffs.erase(b)
			s.message.emit("%s has worn off." % b.name, "info")
			s.economy_changed.emit()
	for g in state.guests.duplicate():
		g.left -= h
		if g.left <= 0.0: state.guests.erase(g)
	if state.pending != "":
		if not patient and s.hours - state.asked >= WAIT_HOURS:
			choose(definition(state.pending).choices.size() - 1)
		return
	for c in state.chain:
		if s.hours >= c.at:
			state.chain.erase(c)
			_ask(c.event)
			return
	if s.hours >= state.next:
		var id := _pick()
		_schedule()
		if id != "":
			_ask(id)

func definition(id: String) -> Dictionary:
	return Content.events()[id]

func _schedule() -> void:
	var s: Variant = sim.get_ref()
	state.next = s.hours + s.rng.randf_range(GAP_DAYS[0], GAP_DAYS[1]) * 24.0 * s.tempo

func _ask(id: String) -> void:
	var s: Variant = sim.get_ref()
	state.pending = id
	state.asked = s.hours
	state.seen[id] = state.seen.get(id, 0) + 1
	s.story_event.emit(id)

## Events seen less often come first, so the player rarely gets repeats.
func _pick() -> String:
	var s: Variant = sim.get_ref()
	var best := []
	var fewest := 1 << 30
	for id in Content.events():
		if not allowed(id):
			continue
		var seen := int(state.seen.get(id, 0))
		if seen < fewest:
			fewest = seen
			best.clear()
		if seen == fewest:
			best.append(id)
	return "" if best.is_empty() else str(best[s.rng.randi() % best.size()])

func allowed(id: String) -> bool:
	var s: Variant = sim.get_ref()
	var w: Dictionary = definition(id).when
	if w.has("chain") or (w.has("once") and state.seen.has(id)):
		return false
	if s.day() < w.get("min_day", 0) or s.money < w.get("min_money", -INF) or s.reputation < w.get("min_reputation", 0):
		return false
	if w.has("rooms") and not w.rooms.has(s.room_data().id):
		return false
	if s.room_data().tier > w.get("max_tier", 99) or s.room_data().tier < w.get("min_tier", 0):
		return false
	if w.has("season") and s.season().id != w.season:
		return false
	if s.stat("gpus") < w.get("min_gpus", 0) or s.power_used() < w.get("min_watts", 0) or s.capacity().cores < w.get("min_cores", 0):
		return false
	if s.stat("own_watts") < w.get("min_own_watts", 0) or (w.has("loan") and s.loan.is_empty()) or s.critics.average() < w.get("min_stars", 0):
		return false
	if s.art.size() < w.get("min_pictures", 0) or s.sums().comfort < w.get("min_comfort", 0):
		return false
	for path in w.get("min_path", {}):
		if s.path_level(path) < w.min_path[path]:
			return false
	return true

## What a choice costs right now, or 0. Lets the interface disable choices the player cannot pay for.
func cost_of(choice: Dictionary) -> float:
	return maxf(0.0, -choice.effects.get("money", 0.0) * money_scale())

func affordable(choice: Dictionary) -> bool:
	var s: Variant = sim.get_ref()
	return cost_of(choice) <= maxf(s.money, 0.0)

## Small sums stop mattering in bigger rooms, so event money grows with the business.
func money_scale() -> float:
	var s: Variant = sim.get_ref()
	return s.room_data().money_scale

func choose(index: int) -> String:
	var s: Variant = sim.get_ref()
	if state.pending == "":
		return ""
	var event := definition(state.pending)
	var choice: Dictionary = event.choices[index]
	state.pending = ""
	var text: String = choice.result
	var outcome := apply(choice.effects, event.title)
	if outcome != "":
		text = outcome
	s.economy_changed.emit()
	return text

func apply(e: Dictionary, title: String) -> String:
	var s: Variant = sim.get_ref()
	var text := ""
	if e.has("money"):
		s.money += e.money * money_scale()
		s.today += e.money * money_scale()
	if e.has("money_scaled"):
		# Worth this many days of current income, with a sensible floor.
		var sum: float = maxf(150.0, s.income().gross * e.money_scaled)
		s.money += sum
		s.today += sum
		s.message.emit("+$%s" % s.commas(sum), "good")
	if e.has("reputation"):
		s.reputation = clampf(s.reputation + e.reputation, 0.0, 100.0)
	if e.has("item"):
		s.give_item(e.item, 1)
	for type in e.get("items", {}):
		s.give_item(type, int(e.items[type]))
	if e.has("job"):
		s.jobs.append({"kind": "errand", "label": e.job.label, "total": float(e.job.hours), "left": float(e.job.hours), "ref": 0, "pay": 0})
	if e.has("buff"):
		var b: Dictionary = e.buff
		buffs.append({"kind": b.kind, "path": b.get("path", "all"), "mult": b.get("mult", 1.0), "amount": b.get("amount", 0.0) * money_scale(), "hours": b.days * 24.0, "name": title})
	if e.has("guests"):
		state.guests.append({"kind": e.guests.kind, "count": int(e.guests.count), "left": float(e.guests.get("hours", 30)), "seed": int(s.hours) % 9973})
	if e.has("incident"):
		s.start_incident(e.incident)
	if e.has("then"):
		state.chain.append({"event": e.then.event, "at": s.hours + e.then.days * 24.0})
	if e.has("gamble"):
		var g: Dictionary = e.gamble
		var won: bool = s.rng.randf() < g.chance
		text = g.win_text if won else g.lose_text
		apply(g.get("win" if won else "lose", {}), title)
	return text

## Combined multiplier for one kind of effect.
func factor(kind: String, path := "all") -> float:
	var m := 1.0
	for b in buffs:
		if b.kind == kind and (b.path == "all" or b.path == path):
			m *= b.mult
	return m

func to_save() -> Dictionary:
	return {"state": state, "buffs": buffs}

func from_save(data: Dictionary) -> void:
	state.merge(data.get("state", {}), true)
	buffs = data.get("buffs", [])
	if state.pending != "" and not Content.events().has(state.pending):
		state.pending = ""

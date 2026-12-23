extends RefCounted
## The page "Power" of the upgrades: where the power comes from, how much more there could be, and what to buy for it.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")

static func build(drawer: Control) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var energy: RefCounted = sim.energy

	# How full the limit is, and what it is made of.
	var v: Control = drawer._card()
	var head: Control = k.row(8)
	v.add_child(head)
	head.add_child(k.icon("zap", 20, "accent"))
	head.add_child(k.label("In use", 0, "text", true))
	head.add_child(k.gap())
	var used: Label = k.label("", 0, "text", true)
	head.add_child(used)
	var b: Control = k.bar("meter", 7)
	v.add_child(b)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	v.add_child(flow)
	var grid: Control = k.chip("house", "", "muted", "From the wall outlets")
	var own: Control = k.chip("sun", "", "good", "From your own sources, around the clock")
	var now: Control = k.chip("clock", "", "muted", "What your sources make at this hour. It changes with the sun, the wind and the season, and lowers the bill.")
	for part in [grid, own, now]: flow.add_child(part)
	var hint: Label = k.label("", -3, "muted", false, true)
	v.add_child(hint)
	drawer._live.append(func():
		used.text = drawer.share_text(sim.power_used(), sim.power_max(), "W")
		b.put(sim.power_used(), sim.power_max())
		(grid.get_child(1) as Label).text = "Grid " + drawer.with_unit(sim.grid_max(), "W")
		var makes: bool = energy.weather_power() + energy.steady_power() > 0.0
		own.visible = makes
		now.visible = makes
		(own.get_child(1) as Label).text = "Own " + drawer.with_unit(energy.added(), "W")
		(now.get_child(1) as Label).text = "Making %s now" % drawer.with_unit(roundf(energy.now()), "W")
		hint.visible = not makes or energy.wasted() > 1.0
		hint.text = "More sources raise the limit, so more hardware fits." if not makes else "%s of it is lost at night. A battery would keep it." % drawer.with_unit(energy.wasted(), "W"))

	# The grid first: one purchase each, for every room.
	for id in Content.upgrades():
		var u: Dictionary = Content.upgrades()[id]
		if u.has("power_boost") and (u.tier <= sim.room_data().tier + 1 or sim.upgrades.has(id)):
			drawer._offer(u, sim.upgrades.has(id), sim.upgrade_price(id), "$", func(): sim.buy_upgrade(id))

	drawer._heading("Make your own")
	var locked := ""
	for id in energy.sources():
		if not energy.on_offer(id): continue
		if not energy.unlocked(id):
			if locked == "": locked = id
			continue
		_source(drawer, id)
	if locked != "":
		var s: Dictionary = energy.sources()[locked]
		var r: Control = k.chip("lock", "%s: needs the %s" % [s.name, Content.rooms()[int(s.tier) - 1].name.to_lower()])
		drawer.body.add_child(r)

static func _source(drawer: Control, id: String) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var s: Dictionary = sim.energy.sources()[id]
	var have: int = sim.energy.count(id)
	var most: int = maxi(sim.energy.most(id), have)
	var v: Control = drawer._card()
	(v.get_parent() as Control).tooltip_text = "Nerd note: " + s.nerd
	var head: Control = k.row(8)
	v.add_child(head)
	head.add_child(k.icon(s.icon, 18, "accent"))
	head.add_child(k.label(s.name, 0, "text", true))
	head.add_child(k.gap())
	if most > 1 or have > 0: head.add_child(k.label("%d of %d" % [have, most], -1, "accent" if have > 0 else "muted", true))
	v.add_child(k.label(s.blurb, -3, "muted", false, true))
	var foot: Control = k.row(12)
	v.add_child(foot)
	foot.add_child(k.chip("battery-charging" if s.kind == "battery" else "zap", ("Keeps %s" if s.kind == "battery" else "+%s") % drawer.with_unit(s.watts, "W"), "muted", "Averaged over a year"))
	if s.get("daily", 0) > 0: foot.add_child(k.chip("fuel", "$%s/day" % Sim.commas(s.daily), "muted", "Fuel"))
	foot.add_child(k.gap())
	if have >= sim.energy.most(id):
		foot.add_child(k.chip("check", "No room for more" if most > 1 else "Owned", "good"))
	else:
		var b: Button = k.button("$" + Sim.commas(s.price), func(): sim.energy.buy(id), "accent")
		drawer._afford(b, s.price)
		drawer.marks["power:" + id] = b
		foot.add_child(b)

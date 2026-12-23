extends PanelContainer
## The side panel. Each tab fills `body` with cards built from the sim state.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const MapView := preload("res://src/ui/map_view.gd")
const Looks := preload("res://src/core/looks.gd")
const SpecSheet := preload("res://src/ui/spec_sheet.gd")
const PowerPage := preload("res://src/ui/power_page.gd")

const PATH_ICONS := {"hosting": "globe", "storage": "database", "ai": "sparkles", "leasing": "key-round"}
const PATH_NEED := {"cores": "cpu", "tb": "hard-drive", "gpu": "gpu", "mbps": "wifi"}
const TITLES := {"shop": "Shop", "services": "Services", "offers": "Offers",
	"upgrades": "Upgrades", "awards": "Awards", "inspect": "Details", "finance": "Finances"}

signal close_pressed

var hud: Control           ## owner: gives access to sim, world and thumbs
var k: UiKit
var tab := ""
var body: VBoxContainer
var title: Label
var _title_icon: TextureRect
var scroll: ScrollContainer
var marks := {}            ## buttons the guide can point at, like "buy:mini_pc" or "filter:Rooms"
var _sure := {"id": "", "at": 0}     ## the button that waits for a second press
var _live := []            ## callables that refresh numbers between rebuilds
var _dirty := false
var _clock := 0.0
var shop_filter := "compute"
var sheet_of := ""                 ## the machine in the shop whose data sheet is open
var path_filter := "hosting"       ## which services are on screen
var look_for := ""         ## a part of the next panel to scroll to
var upgrade_filter := "Rooms"
var bulk := 1              ## how many to buy, sell or launch per click

func setup(p_hud: Control, kit: UiKit) -> void:
	hud = p_hud
	k = kit
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	offset_transform_enabled = true
	var v := k.col(10)
	if k.design == "os":
		add_theme_stylebox_override("panel", k.box("panel", -1, 0))
		var outer := k.col(0)
		add_child(outer)
		var bar := k.title_bar("", "package", func(): close_pressed.emit())
		outer.add_child(bar)
		title = bar.find_child("Title", true, false)
		_title_icon = bar.find_child("Icon", true, false)
		var inset_os := MarginContainer.new()
		inset_os.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inset_os.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			inset_os.add_theme_constant_override("margin_" + side, 14)
		outer.add_child(inset_os)
		inset_os.add_child(v)
	else:
		var st := k.box("panel", -1, 16)
		if k.design == "notebook":
			st.content_margin_left = 46
			k.page_lines(self)
		add_theme_stylebox_override("panel", st)
		add_child(v)
		var head := k.row()
		v.add_child(head)
		title = k.label("", 8, "text", true)
		head.add_child(title)
		head.add_child(k.gap())
		head.add_child(k.button("", func(): close_pressed.emit(), "ghost", "x", "Close"))
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_right", 12)
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(inset)
	body = k.col(10)
	inset.add_child(body)

func open(name: String) -> void:
	tab = name
	scroll.scroll_vertical = 0
	rebuild()
	if look_for != "" and marks.has(look_for): scroll.ensure_control_visible.call_deferred(marks[look_for])
	look_for = ""

func mark_dirty() -> void:
	_dirty = true

func _process(delta: float) -> void:
	if not visible or tab == "":
		return
	# Never rebuild in the middle of a click, or the click would be lost.
	if _dirty and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		rebuild()
	_clock += delta
	if _clock > 0.2:
		_clock = 0.0
		for update in _live:
			update.call()

func rebuild() -> void:
	_dirty = false
	_live.clear()
	marks.clear()
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	title.text = TITLES[tab]
	if _title_icon:
		var entry: Array = hud.DOCK.filter(func(d): return d[0] == tab)
		_title_icon.texture = load("res://assets/icons/%s.svg" % (entry[0][1] if not entry.is_empty() else "dollar-sign" if tab == "finance" else "cpu"))
	call("_tab_" + tab)
	for update in _live:
		update.call()

func _sim() -> Sim:
	return hud.sim

func _card(parent: Node = null) -> VBoxContainer:
	var p := k.panel("panel2", 11, 10)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	(parent if parent else body).add_child(p)
	var v := k.col(6)
	p.add_child(v)
	return v

func _heading(text: String, note := "") -> void:
	var v := k.col(0)
	v.add_child(k.label(text, 2, "text", true))
	if note != "":
		v.add_child(k.label(note, -2, "muted", false, true))
	body.add_child(v)

func _thumb(type: String, size := 66) -> TextureRect:
	var t := TextureRect.new()
	t.texture = hud.thumbs.texture(type)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if k.s.radius == 0:
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return t

static func amount(v: float) -> String:
	if absf(v) >= 1000.0:
		return Sim.commas(v)
	return str(int(v)) if absf(v - roundf(v)) < 0.01 else str(snappedf(v, 0.01))

## Large amounts move on to the next unit: 20000 TB reads "20 PB".
static func scaled(v: float, unit: String) -> Array:
	var next: Array = {"TB": [10000.0, "PB"], "Mbps": [10000.0, "Gbps"], "W": [10000.0, "kW"]}.get(unit, [INF, ""])
	return [v, unit] if absf(v) < next[0] else [snappedf(v / 1000.0, 0.1), next[1]]

static func with_unit(v: float, unit: String) -> String:
	var u := scaled(v, unit)
	return ("%s %s" % [amount(u[0]), u[1]]).strip_edges()

## "840 / 2,400 W". Both sides share the unit of the larger one.
static func share_text(used: float, most: float, unit: String, compact := false) -> String:
	var big := scaled(maxf(used, most), unit)
	var factor: float = 1.0 if big[1] == unit else 0.001
	var a := amount(snappedf(used * factor, 0.1))
	var b := amount(snappedf(most * factor, 0.1))
	return "%s/%s%s" % [a, b, big[1].left(1)] if compact else ("%s / %s %s" % [a, b, big[1]]).strip_edges()

static func needs_text(key: String, v: float) -> String:
	return with_unit(v, {"cores": "core" if v == 1.0 else "cores", "tb": "TB", "gpu": "GPU" if v == 1.0 else "GPUs", "mbps": "Mbps"}[key])

func _stat_chips(type: String) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 2)
	var i: Dictionary = _sim().bench.hw(type) if not Content.is_furniture(type) else Content.item(type)
	var totals := {"cores": 0.0, "tb": 0.0, "gpu": 0.0}     # what a ready-made rack holds
	if i.get("cores", 0) > 0: flow.add_child(k.chip("cpu", needs_text("cores", i.cores)))
	if i.get("tb", 0) > 0: flow.add_child(k.chip("hard-drive", amount(i.tb) + " TB"))
	if i.has("net_boost"): flow.add_child(k.chip("wifi", "+%d%%" % roundi(i.net_boost * 100.0)))
	if i.has("income_bonus"): flow.add_child(k.chip("trending-up", "+%d%% income" % roundi(i.income_bonus * 100.0)))
	for part in i.get("contains", []):
		for key in totals: totals[key] += _sim().bench.hw(part)[key]
	for key in totals:
		if totals[key] > 0: flow.add_child(k.chip(PATH_NEED[key], needs_text(key, totals[key])))
	if i.get("gpu", 0) > 0: flow.add_child(k.chip("gpu", needs_text("gpu", i.gpu)))
	if i.get("comfort", 0) > 0: flow.add_child(k.chip("heart", "+%d comfort" % i.comfort))
	if i.get("cooling", 0) > 0: flow.add_child(k.chip("thermometer", "+%s cooling" % with_unit(i.cooling, "W")))
	if i.get("slots", 0) > 0 and Content.is_furniture(type): flow.add_child(k.chip("package", "%d slots" % i.slots))
	if _sim().watts_of(type) > 0: flow.add_child(k.chip("zap", with_unit(_sim().watts_of(type), "W")))
	if i.has("slots") and not Content.is_furniture(type) and i.slots > 1: flow.add_child(k.chip("package", "%d slots tall" % i.slots))
	return flow

## Greys out a button while the price is out of reach, and says how much is missing.
func _afford(b: Button, price: float) -> void:
	_live.append(func():
		b.disabled = _sim().money < price
		b.tooltip_text = hud.too_expensive(price) if b.disabled else "")

func _warning(text: String) -> HBoxContainer:
	return k.chip("triangle-alert", text, "bad")

## A button that asks once more, for things that cannot be taken back. Survives a rebuild of the panel.
func _twice(text: String, id: String, action: Callable, tip: String, icon_name := "") -> Button:
	var asked: bool = _sure.id == id and Time.get_ticks_msec() - _sure.at < 5000
	var b := k.button("Sure?" if asked else text, Callable(), "danger" if asked else "ghost", "" if asked else icon_name, tip)
	b.pressed.connect(func():
		if _sure.id == id and Time.get_ticks_msec() - _sure.at < 5000:
			_sure.id = ""
			action.call()
		else:
			_sure = {"id": id, "at": Time.get_ticks_msec()}
			mark_dirty())
	return b

func _need_chips(need: Dictionary) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	for key in ["cores", "gpu", "tb", "mbps"]:
		if need[key] > 0:
			var text: String = needs_text(key, need[key])
			var ch := k.chip(PATH_NEED[key], text)
			flow.add_child(ch)
			_live.append(func(): k.mark(ch.get_child(1), ch.get_child(0), PATH_NEED[key], need[key] > _sim().spare()[key] + 0.001))
	return flow


# --- Shop and inventory ---------------------------------------------------------------------------

func _tab_shop() -> void:
	var sim := _sim()
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	body.add_child(tabs)
	var groups := {"compute": ["Computers", ["laptop", "mini_pc", "tower", "gpu_tower", "server_1u", "server_2u", "gpu_4u", "blade_chassis", "gpu_liquid"]],
		"storage": ["Storage", ["usb_drive", "nas", "storage_2u", "storage_4u"]],
		"racks": ["Racks", ["shelf", "mini_rack", "open_rack", "full_rack", "desk", "kit_compute", "kit_storage", "kit_gpu"]],
		"support": ["Support", ["firewall", "ups_small", "ups_rack", "switch", "generator", "fan", "portable_ac", "rack_ac", "row_ac", "chiller", "quantum"]],
		"decor": ["Decor", Content.decor().keys()]}
	# What you own but did not place yet comes first.
	var boxes := 0
	for type in sim.inventory: boxes += sim.inventory[type]
	if boxes > 0: groups = {"boxes": ["Boxes (%d)" % boxes, []]}.merged(groups)
	elif shop_filter == "boxes": shop_filter = "compute"
	for id in groups:
		var b := k.button(groups[id][0], func(): shop_filter = id; scroll.scroll_vertical = 0; rebuild(), "accent" if id == shop_filter else "normal")
		_slim(b)
		marks["filter:" + id] = b
		tabs.add_child(b)
	if shop_filter == "boxes":
		_boxes()
		return
	if shop_filter == "decor": _comfort()
	else: _bulk_switch()
	# Gear for the current room comes first, so nobody scrolls past laptops in a data center.
	var types: Array = groups[shop_filter][1].duplicate()
	if sim.room >= 3:
		var open := types.filter(func(t): return sim.item_unlocked(t))
		open.sort_custom(func(a, b): return Content.item(a).tier > Content.item(b).tier)
		types = open + types.filter(func(t): return not sim.item_unlocked(t))
	for type in types:
		var item: Dictionary = Content.item(type)
		var v := _card()
		var top := k.row(10)
		v.add_child(top)
		top.add_child(_thumb(type))
		var info := k.col(2)
		top.add_child(info)
		var named := k.row(4)
		info.add_child(named)
		var called := k.label(item.name, 1, "text", true, true)
		called.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		named.add_child(called)
		if not Sim.Bench.model(type).is_empty():
			var more := k.button("", func(): sheet_of = "" if sheet_of == type else type; rebuild(), "accent" if sheet_of == type else "ghost", "info", "What is inside")
			more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			named.add_child(more)
		info.add_child(k.label(item.blurb, -3, "muted", false, true))
		var bottom := k.row()
		v.add_child(bottom)
		var chips := _stat_chips(type)
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bottom.add_child(chips)
		if item.has("nerd"):
			(v.get_parent() as Control).tooltip_text = "Nerd note: " + item.nerd
		if sheet_of == type:
			v.move_child(bottom, -1)
			var inside := k.col(6)
			v.add_child(inside)
			v.move_child(inside, 1)
			SpecSheet.add_rows(self, inside, type)
			inside.add_child(k.label(item.nerd, -3, "muted", false, true))
		if sim.item_unlocked(type):
			var many := 1 if item.get("unique", false) or shop_filter == "decor" else bulk
			var b := k.button(("" if many == 1 else "%d for " % many) + "$" + Sim.commas(item.price * many), func(): hud.buy(type, many), "accent")
			_afford(b, item.price * many)
			marks["buy:" + type] = b
			bottom.add_child(b)
			var problem := sim.place_problem(type)
			if problem != "":
				v.add_child(_warning(problem))
		else:
			var room: String = Content.rooms()[int(item.tier) - 1].name
			var lock := k.chip("lock", "Needs the " + room.to_lower())
			bottom.add_child(lock)

## Late in the game everything comes in larger numbers.
func _bulk_switch() -> void:
	if _sim().room < 2:
		bulk = 1
		return
	var r := k.row(6)
	body.add_child(r)
	r.add_child(k.label("Amount", -2, "muted"))
	for n in [1, 5, 10]:
		r.add_child(k.button("x%d" % n, func(): bulk = n; rebuild(), "accent" if n == bulk else "ghost"))

## How cozy the lab is and what that does, on top of the decor section.
func _comfort() -> void:
	var sim := _sim()
	var rules := Content.comfort()
	var points: float = sim.sums().comfort
	var name: String = rules.ranks[0][1]
	var next := 0.0
	for rank in rules.ranks:
		if points >= rank[0]: name = rank[1]
		elif next == 0.0: next = rank[0]
	var v := _card()
	var head := k.row(8)
	v.add_child(head)
	head.add_child(k.icon("heart", 20, "accent"))
	head.add_child(k.label(name, 1, "text", true))
	head.add_child(k.gap())
	head.add_child(k.label("%d comfort" % points, -1, "accent", true))
	var full: float = rules.per_percent * rules.most * 100.0
	var b := k.bar("meter", 7)
	b.warn_at = 9.0
	b.put(minf(points, full), full)
	v.add_child(b)
	v.add_child(k.label("Your own work goes %s%% faster and your reputation grows quicker. At %d comfort this reaches its best, %d%%. More of the same item counts less." % [amount(snappedf(sim.comfort_bonus() * 100.0, 0.1)), full, rules.most * 100.0], -3, "muted", false, true))

## Everything you own that stands nowhere yet.
func _boxes() -> void:
	var sim := _sim()
	_bulk_switch()
	for type in sim.inventory:
		var item: Dictionary = Content.item(type)
		var v := _card()
		var top := k.row(10)
		v.add_child(top)
		top.add_child(_thumb(type, 58))
		var info := k.col(2)
		top.add_child(info)
		info.add_child(k.label("%s  x%d" % [item.name, sim.inventory[type]] if sim.inventory[type] > 1 else item.name, 1, "text", true))
		info.add_child(_stat_chips(type))
		var acts := k.row()
		v.add_child(acts)
		marks["place:" + type] = k.button("Place", func(): hud.world.start_placement(type), "accent", "move")
		acts.add_child(marks["place:" + type])
		if sim.inventory[type] > 1 and not Content.is_furniture(type):
			acts.add_child(k.button("Place all", func(): _place_all(type), "normal", "", "Fills the first free spots"))
		acts.add_child(k.gap())
		var many := mini(bulk, sim.inventory[type])
		acts.add_child(k.button("Sell %s$%s" % ["" if many == 1 else "%d for " % many, Sim.commas(item.price * 0.5 * many)], func(): hud.sell(type, many)))

func _place_all(type: String) -> void:
	var sim := _sim()
	var placed := sim.install_all(type)
	if sim.inventory.get(type, 0) > 0:
		sim.message.emit("Placed %d. %s." % [placed, sim.place_problem(type)], "bad")

func _empty(icon_name: String, text: String) -> void:
	var v := k.col(8)
	v.add_child(Control.new())
	var i := k.icon(icon_name, 40, "muted")
	i.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(i)
	var l := k.label(text, -1, "muted", false, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	v.add_child(Control.new())
	body.add_child(v)


# --- Services and leasing -------------------------------------------------------------------------

func _path_header(path: String) -> void:
	var sim := _sim()
	var p: Dictionary = Content.paths()[path]
	var v := k.col(4)
	body.add_child(v)
	var top := k.row(8)
	v.add_child(top)
	top.add_child(k.icon(PATH_ICONS[path], 24, "accent"))
	top.add_child(k.label(p.name, 3, "text", true))
	top.add_child(k.gap())
	var level := k.label("", -1, "accent", true)
	top.add_child(level)
	var b := k.bar("accent", 6)
	b.warn_at = 9.0
	v.add_child(b)
	_live.append(func():
		var l := sim.path_level(path)
		level.text = "Level %d" % l
		if l < Sim.PATH_LEVELS.size():
			b.put(sim.path_xp[path] - Sim.PATH_LEVELS[l - 1], Sim.PATH_LEVELS[l] - Sim.PATH_LEVELS[l - 1])
			b.get_parent().tooltip_text = "$%s of $%s earned toward level %d" % [Sim.commas(sim.path_xp[path]), Sim.commas(Sim.PATH_LEVELS[l]), l + 1]
		else:
			b.put(1, 1))
	v.add_child(k.label(p.blurb, -3, "muted", false, true))
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	if path != "leasing": _prices(path, v)
	var picked := sim.picked_specialties(path)
	if not picked.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 12)
		v.add_child(flow)
		for option in picked:
			flow.add_child(k.chip("star", option.name, "accent", option.text))
	if sim.open_specialty(path) > 0:
		_specialty_card(path)

## Low, fair or high prices, once there is enough going on to think about it. And what people say.
func _prices(path: String, v: Control) -> void:
	var sim := _sim()
	if sim.path_level(path) >= 2:
		var r := k.row(4)
		v.add_child(r)
		r.add_child(k.label("Prices", -2, "muted"))
		r.add_child(k.gap())
		for n in Sim.PRICES.size():
			var p: Dictionary = Sim.PRICES[n]
			var b := k.button(p.name, func(): sim.set_pricing(path, n), "accent" if int(sim.pricing[path]) == n else "normal", "",
				["40% more people want it, and each pays 20% less. Good while you have machines to spare.", "What everyone else asks.", "Each pays 25% more, but a third fewer want it. Good when you cannot keep up."][n])
			_slim(b)
			r.add_child(b)
	var said := sim.reviews.filter(func(e): return e.path == path)
	if said.is_empty(): return
	var line := k.row(6)
	line.tooltip_text = "Day %d" % said[0].day
	v.add_child(line)
	var stars := k.row(0)
	stars.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(stars)
	for n in 5: stars.add_child(k.icon("star", 13, "accent" if n < said[0].stars else "muted"))
	var words := k.label("\"%s\" %s" % [said[0].text, said[0].who], -3, "muted", false, true)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)

## Two options, pick one. The other is gone for this game, so both say plainly what they do.
func _specialty_card(path: String) -> void:
	var v := _card()
	v.add_child(k.label("Pick a specialty", 0, "accent", true))
	var options: Array = Content.specialties()[path][str(_sim().open_specialty(path))]
	for i in options.size():
		var b := k.button(options[i].name, func(): _sim().pick_specialty(path, i), "accent")
		v.add_child(b)
		var l := k.label(options[i].text, -2, "text", false, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)

func _tab_services() -> void:
	var sim := _sim()
	# One kind of business at a time.
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	body.add_child(tabs)
	for path in ["hosting", "storage", "ai"]:
		if path == "ai" and sim.capacity().gpu < 1.0 and sim.room == 0 and sim.path_xp.ai <= 0.0:
			if path_filter == "ai": path_filter = "hosting"
			continue
		var b := k.button(Content.paths()[path].name, func(): path_filter = path; scroll.scroll_vertical = 0; rebuild(), "accent" if path == path_filter else "normal", PATH_ICONS[path])
		_slim(b)
		marks["filter:" + path] = b
		tabs.add_child(b)
	_bulk_switch()
	_path_header(path_filter)
	var ids := Content.services().keys().filter(func(id): return Content.services()[id].path == path_filter)
	var open := ids.filter(func(id): return sim.service_unlocked(id))
	if sim.room >= 3: open.reverse()         # The best paid work comes first.
	for id in open: _service_card(id)
	var locked := ids.filter(func(id): return not sim.service_unlocked(id))
	if not locked.is_empty():
		var s: Dictionary = Content.services()[locked[0]]
		var r := k.row()
		r.modulate.a = 0.75
		r.add_child(k.icon("lock", 15, "muted"))
		r.add_child(k.label("Next at level %d: %s" % [s.level, s.name], -2, "muted"))
		body.add_child(r)

func _service_card(id: String) -> void:
	var sim := _sim()
	var s: Dictionary = sim.need(id)
	var v := _card()
	(v.get_parent() as Control).tooltip_text = s.blurb
	var head := k.row()
	v.add_child(head)
	head.add_child(k.label(s.name, 0, "text", true))
	head.add_child(k.gap())
	var pay := k.label("", 0, "good", true)
	head.add_child(pay)
	var blurb := k.label(s.blurb, -3, "muted", false, true)
	v.add_child(blurb)
	var fill := k.bar("good", 5)
	fill.warn_at = 9.0
	v.add_child(fill)
	var foot := k.row(6)
	v.add_child(foot)
	var info := k.col(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(info)
	var people := k.label("", -3, "muted")
	info.add_child(people)
	info.add_child(_need_chips(s))
	var why := _warning("")
	info.add_child(why)
	var minus := k.button("", func(): sim.remove_unit(id, bulk), "ghost", "minus", "Shut down one unit" if bulk == 1 else "Shut down %d units" % bulk)
	var count := k.label("", 2, "text", true)
	count.custom_minimum_size.x = 28
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := k.button("", func(): sim.add_units(id, bulk), "accent", "plus", "Launch one more unit")
	for part in [minus, count, plus]:
		part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(part)
	marks["launch:" + id] = plus
	# One click for what the next few clicks would do anyway.
	var more := k.button("", func(): sim.add_units(id, sim.wanted_units(id)), "normal", "", "As many as find customers right now and still fit")
	v.add_child(more)
	_live.append(func():
		var n: int = sim.units.get(id, 0)
		var wanted: int = sim.wanted_units(id)
		more.visible = wanted > maxi(bulk, 2) and n > 0
		more.text = "Launch %d, all of them would sell" % wanted
		blurb.visible = n == 0
		fill.visible = n > 0
		minus.visible = n > 0
		count.visible = n > 0
		count.text = str(n)
		var lacking := sim.missing(s)
		plus.disabled = lacking != ""
		plus.tooltip_text = ("Launch one more unit" if bulk == 1 else "Launch up to %d more units" % bulk) if lacking == "" else "Not enough free " + lacking
		var per_unit: float = s.cap * s.price * sim.path_bonus(s.path)
		if n == 0:
			pay.text = "up to $%s/day" % Sim.commas(per_unit)
			people.text = "Room for %d customers" % s.cap
		else:
			var ok := sim.service_health(id)
			var have: float = sim.customers.get(id, 0.0)
			pay.text = "$%s/day" % Sim.commas(have * s.price * sim.path_bonus(s.path) * ok)
			var met: bool = sim.market(id) < n * s.cap - 0.5
			people.text = ("%d of %d customers" % [have + 0.01, n * s.cap]) + (", everyone who wants it has it" if met else "")
			fill.put(have, n * s.cap)
			pay.add_theme_color_override("font_color", k.c("good" if ok > 0.98 else "bad"))
		var reason := sim.slowdown(s) if n > 0 else ""
		why.visible = reason != ""
		(why.get_child(1) as Label).text = reason)


# --- Offers ---------------------------------------------------------------------------------------

## Everything other people want from you: small jobs for your time, and tenants for your space.
func _tab_offers() -> void:
	var sim := _sim()
	if not sim.jobs.is_empty() or not sim.staff_jobs.is_empty():
		_heading("In progress")
		var v := _card()
		for n in sim.jobs.size():
			var j: Dictionary = sim.jobs[n]
			_work_line(v, j, j.label, "accent" if n == 0 else "muted")
		for j in sim.staff_jobs: _work_line(v, j, "%s, %s" % [j.label, Content.staff()[j.who].name], "good")
	_heading("Quick jobs", "Cash for a few hours of your time.")
	if sim.gig_offers.is_empty():
		body.add_child(k.label("Nobody needs help right now.", -1, "muted"))
	for g in sim.gig_offers:
		var v := _card()
		v.add_child(k.label(g.name, 0, "text", true, true))
		var foot := k.row()
		v.add_child(foot)
		foot.add_child(k.chip("clock", "%d hours" % g.hours))
		foot.add_child(k.gap())
		var b := k.button("Take it for $%s" % Sim.commas(g.pay), func(): sim.take_gig(g.uid), "accent")
		b.disabled = sim.jobs.size() >= Sim.MAX_JOBS
		if b.disabled: b.tooltip_text = "Your to-do list is full"
		if not marks.has("gig"): marks["gig"] = b
		foot.add_child(b)
	if sim.opened.has("tenants") or not sim.leases.is_empty(): _tenants()

func _work_line(parent: Control, j: Dictionary, text: String, tone: String) -> void:
	var v := k.col(3)
	parent.add_child(v)
	var head := k.row()
	v.add_child(head)
	var name := k.label(text, -1, "text")
	name.clip_text = true
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var left := k.label("", -2, "muted")
	head.add_child(left)
	var b := k.bar(tone, 5)
	b.warn_at = 9.0
	v.add_child(b)
	_live.append(func():
		left.text = "%dh left" % ceili(j.left)
		b.put(j.total - j.left, j.total))

func _tenants() -> void:
	var sim := _sim()
	var top := k.row(6)
	body.add_child(top)
	top.add_child(k.label("Tenants", 2, "text", true))
	top.add_child(k.gap())
	marks["tenants"] = top
	if sim.staff.has("front_desk") and not sim.staff_paused.has("front_desk"):
		top.add_child(k.label("The front desk signs them", -2, "muted"))
	else:
		# How many of them want to talk to you is up to you.
		for n in 3:
			var b := k.button(["No new ones", "Some", "Many"][n], func(): sim.tenant_search = n; rebuild(), "accent" if n == sim.tenant_search else "normal", "",
				["Nobody asks for space", "An offer every few days", "Offers all the time"][n])
			_slim(b)
			top.add_child(b)
	for o in sim.lease_offers:
		var v := _card()
		var head := k.row()
		v.add_child(head)
		head.add_child(k.label(o.who, 0, "text", true))
		head.add_child(k.gap())
		head.add_child(k.label("$%s/day" % Sim.commas(o.pay * sim.path_bonus("leasing")), 0, "good", true))
		v.add_child(k.label("Wants %s for %d days." % [o.need, o.days_total], -2, "muted", false, true))
		var foot := k.row()
		v.add_child(foot)
		var chips := _need_chips(o)
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(chips)
		foot.add_child(k.button("No", func(): sim.decline_lease(o.uid), "ghost", "", "Not this one"))
		var sign := k.button("Sign", func(): sim.sign_lease(o.uid), "accent", "handshake")
		foot.add_child(sign)
		if not marks.has("lease") and sim.fits(o): marks["lease"] = sign
		_live.append(func():
			var lacking := sim.missing(o)
			sign.disabled = lacking != ""
			sign.tooltip_text = "" if lacking == "" else "Not enough free " + lacking)
	if sim.leases.is_empty() and sim.lease_offers.is_empty():
		body.add_child(k.label("Nobody rents from you yet. Offers come by themselves.", -1, "muted", false, true))
	# Signed ones are one line each. They pay without any help from you.
	if not sim.leases.is_empty():
		var list := _card()
		for l in sim.leases:
			var row := k.row(6)
			list.add_child(row)
			var who := k.label(l.who, -1, "text", true)
			who.clip_text = true
			who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			who.tooltip_text = "Uses " + ", ".join(["cores", "gpu", "tb", "mbps"].filter(func(key): return l[key] > 0).map(func(key): return needs_text(key, l[key])))
			who.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(who)
			var left := k.label("", -2, "muted")
			row.add_child(left)
			row.add_child(k.label("$%s" % Sim.commas(l.pay * sim.path_bonus("leasing")), -1, "good", true))
			var stop := _twice("", "lease%d" % l.uid, func(): sim.cancel_lease(l.uid), "End early. Costs 4 reputation", "x")
			row.add_child(stop)
			_live.append(func():
				var bad := sim.slowdown(l)
				left.text = "%d days" % ceili(l.days_left) if bad == "" else bad
				left.add_theme_color_override("font_color", k.c("muted" if bad == "" else "bad")))
	_path_header("leasing")

func _plain_needs(need: Dictionary) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	for key in ["cores", "gpu", "tb", "mbps"]:
		if need[key] > 0:
			flow.add_child(k.chip(PATH_NEED[key], needs_text(key, need[key])))
	return flow


## Narrower, so that five sections share one line.
func _slim(b: Button) -> void:
	b.add_theme_font_size_override("font_size", int(k.s.size) - 2)
	for state in ["normal", "hover", "pressed"]:
		var st: StyleBoxFlat = b.get_theme_stylebox(state)
		st.content_margin_left = 8
		st.content_margin_right = 8


# --- Upgrades -------------------------------------------------------------------------------------

func _tab_upgrades() -> void:
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	body.add_child(tabs)
	var parts := ["Rooms", "Power", "Internet", "Improve"]
	if _sim().room > 0: parts.append("Staff")
	if _sim().room_data().tier >= 6: parts.append("Sites")
	for id in parts:
		marks["filter:" + id] = k.button(id, func(): upgrade_filter = id; scroll.scroll_vertical = 0; rebuild(), "accent" if id == upgrade_filter else "normal")
		if parts.size() > 4: _slim(marks["filter:" + id])
		tabs.add_child(marks["filter:" + id])
	match upgrade_filter:
		"Rooms": _upgrade_rooms()
		"Power": PowerPage.build(self)
		"Internet": _upgrade_internet()
		"Staff": _upgrade_staff()
		"Improve": _upgrade_lab()
		"Sites": _upgrade_sites()

func _upgrade_sites() -> void:
	var sim := _sim()
	body.add_child(k.label("Small offices in other cities. Each one is good at something, and the next one costs more.", -2, "muted", false, true))
	var card := _card()
	var map := MapView.new()
	map.setup(k, sim.sites)
	card.add_child(map)
	var rows := {}
	map.picked.connect(func(id): if rows.has(id): scroll.ensure_control_visible(rows[id]))
	for id in Content.sites():
		var site: Dictionary = Content.sites()[id]
		_offer(site.merged({"tier": 6, "blurb": site.text + " " + site.blurb}, true), sim.sites.has(id), sim.site_price(), "$", func(): sim.open_site(id))
		rows[id] = body.get_child(-1)

func _upgrade_rooms() -> void:
	var sim := _sim()
	var n := sim.next_room()
	var here := _card()
	var r := k.row()
	here.add_child(r)
	r.add_child(k.icon("house", 20, "accent"))
	r.add_child(k.label(sim.room_data().name, 1, "text", true))
	r.add_child(k.gap())
	r.add_child(k.label("You are here", -2, "muted"))
	if n.is_empty():
		body.add_child(k.label("There is no bigger building in town. Other cities have offices, though. See Sites.", -2, "muted", false, true))
	else:
		var v := _card()
		v.add_child(k.label(n.name, 3, "text", true))
		v.add_child(k.label(n.blurb, -2, "muted", false, true))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 12)
		v.add_child(flow)
		flow.add_child(k.chip("move", "%d x %d tiles" % [n.size[0], n.size[1]]))
		flow.add_child(k.chip("zap", with_unit(n.power * (1.0 + sim.perk("power_boost")), "W")))
		flow.add_child(k.chip("thermometer", with_unit(n.cooling, "W") + " cooling"))
		flow.add_child(k.chip("dollar-sign", "%s/day rent" % Sim.commas(n.rent)))
		if n.power_price != sim.room_data().power_price:
			flow.add_child(k.chip("zap", "Power costs $%s a day per kW" % Sim.commas(n.power_price)))
		if not sim.units.is_empty() or not sim.leases.is_empty():
			var after := k.label("", -2, "text", true, true)
			v.add_child(after)
			_live.append(func():
				var net := sim.net_after_move()
				after.visible = sim.incidents.is_empty()     # An outage would make it look far worse than it is.
				after.text = "Your lab would earn about $%s a day there." % Sim.commas(net) if net >= 0.0 else "Your lab would lose about $%s a day there. Earn a little more first." % Sim.commas(-net)
				after.add_theme_color_override("font_color", k.c("good" if net >= 0.0 else "bad")))
		var b := k.button("Move in for $%s" % Sim.commas(n.price), func(): sim.move_room(), "accent")
		_afford(b, n.price)
		marks["room"] = b
		v.add_child(b)

func _upgrade_internet() -> void:
	var sim := _sim()
	for i in range(maxi(0, sim.internet - 1), Content.internet().size()):
		var p: Dictionary = Content.internet()[i]
		var v := _card()
		var head := k.row()
		v.add_child(head)
		head.add_child(k.label(p.name, 0, "text", true))
		head.add_child(k.gap())
		head.add_child(k.label(with_unit(p.mbps, "Mbps"), -1, "muted"))
		v.add_child(k.label(p.blurb, -3, "muted", false, true))
		var foot := k.row()
		v.add_child(foot)
		foot.add_child(k.chip("dollar-sign", "%s/day" % Sim.commas(p.daily)))
		foot.add_child(k.gap())
		if i == sim.internet:
			foot.add_child(k.chip("check", "Current plan", "good"))
		elif p.tier > sim.room_data().tier:
			foot.add_child(k.chip("lock", "Needs the " + Content.rooms()[int(p.tier) - 1].name.to_lower()))
		else:
			var up := i > sim.internet
			var b := k.button("Switch back" if not up else "Upgrade for $%s" % Sim.commas(sim.plan_price(i)) if sim.plan_price(i) > 0.0 else "Switch for free", func(): sim.set_internet(i), "accent" if up else "normal")
			if up: _afford(b, sim.plan_price(i))
			marks["plan:%d" % i] = b
			foot.add_child(b)

func _upgrade_staff() -> void:
	var sim := _sim()
	body.add_child(k.label("They work around the clock and get paid every day.", -2, "muted", false, true))
	for id in Content.staff():
		var who: Dictionary = Content.staff()[id]
		var foot := _offer(who, sim.staff.has(id), who.price, "Hire for $", func(): sim.hire(id), func(): sim.dismiss(id))
		if sim.staff.has(id) and (who.has("signs") or who.has("launches")):
			var paused: bool = sim.staff_paused.has(id)
			foot.add_child(k.button("Back to work" if paused else "Take a break", func(): sim.set_paused(id, not paused), "accent" if paused else "normal", "", "Decide yourself for a while" if not paused else "Lets them decide again"))

func _upgrade_lab() -> void:
	var sim := _sim()
	for id in Content.upgrades():
		var u: Dictionary = Content.upgrades()[id]
		if u.has("power_boost"): continue     # Those are on the page for power.
		_offer(u, sim.upgrades.has(id) and not u.has("repeat"), sim.upgrade_price(id), "$", func(): sim.buy_upgrade(id), Callable(), sim.upgrade_level(id) if u.has("repeat") else 0)

## A card for something that is bought once: an employee or an improvement.
func _offer(info: Dictionary, have: bool, price: float, verb: String, buy: Callable, let_go := Callable(), level := 0) -> HBoxContainer:
	var v := _card()
	var head := k.row()
	v.add_child(head)
	head.add_child(k.label(info.name, 0, "text", true))
	if level > 0:
		head.add_child(k.gap())
		head.add_child(k.label("Level %d" % level, -1, "accent", true))
	v.add_child(k.label(info.blurb, -3, "muted", false, true))
	var foot := k.row()
	v.add_child(foot)
	if info.get("daily", 0) > 0:
		foot.add_child(k.chip("dollar-sign", "%s/day" % Sim.commas(info.daily)))
	foot.add_child(k.gap())
	if have:
		foot.add_child(k.chip("check", "Owned" if let_go.is_null() else "On the team", "good"))
		if not let_go.is_null():
			foot.add_child(_twice("Let go", info.name, let_go, "Hiring again costs the full price"))
	elif info.tier > _sim().room_data().tier:
		foot.add_child(k.chip("lock", "Needs the " + Content.rooms()[int(info.tier) - 1].name.to_lower()))
	else:
		var b := k.button(verb + Sim.commas(price), buy, "accent")
		_afford(b, price)
		foot.add_child(b)
	return foot


# --- Awards and finances --------------------------------------------------------------------------

## Every lab in town by daily income, with yours in between.
func _ranking() -> void:
	var sim := _sim()
	_heading("Ranking", "Labs by income per day, averaged over three days.")
	var v := _card()
	v.add_theme_constant_override("separation", 3)
	var all := Content.rivals().map(func(r): return {"name": r.name, "income": sim.rival_income(r), "text": r.text, "you": false})
	all.append({"name": sim.world.name, "income": sim.average_day(), "text": "That's you.", "you": true})
	all.sort_custom(func(a, b): return a.income > b.income or (a.income == b.income and b.you))
	for n in all.size():
		var row := k.row(8)
		row.tooltip_text = all[n].text
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(row)
		var place := k.label(str(n + 1), -2, "accent" if all[n].you else "muted", all[n].you)
		place.custom_minimum_size.x = 22
		row.add_child(place)
		var name := k.label(all[n].name, -1, "accent" if all[n].you else "text", all[n].you)
		name.clip_text = true
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		row.add_child(k.label("$" + Sim.commas(maxf(0.0, all[n].income)), -2, "accent" if all[n].you else "muted", all[n].you))

func _tab_awards() -> void:
	var sim := _sim()
	_ranking()
	_heading("Awards")
	body.add_child(k.label("%d of %d earned" % [sim.achieved.size(), Content.achievements().size()], 0, "muted"))
	for a in Content.achievements():
		var done: bool = sim.achieved.has(a.id)
		var v := _card()
		var r := k.row(10)
		v.add_child(r)
		r.add_child(k.icon("trophy", 26, "accent" if done else "muted"))
		var info := k.col(2)
		r.add_child(info)
		info.add_child(k.label(a.name, 0, "text" if done else "muted", true))
		info.add_child(k.label(a.text, -3, "muted", false, true))
		for o in Looks.rewards(a.id): info.add_child(k.label("Opens: %s" % o.name, -3, "accent" if done else "muted"))
		if done:
			r.add_child(k.label("Day %d" % sim.achieved[a.id], -2, "good"))
		else:
			if a.reward > 0:
				r.add_child(k.label("$%s" % Sim.commas(a.reward), -2, "muted"))
			var b := k.bar("accent", 5)
			b.warn_at = 9.0
			info.add_child(b)
			_live.append(func(): b.put(minf(sim.stat(a.stat), a.goal), a.goal))

func _tab_finance() -> void:
	var sim := _sim()
	var v := _card()
	var lines := {}
	for path in ["hosting", "storage", "ai", "leasing"]:
		lines[path] = _money_line(v, PATH_ICONS[path], Content.paths()[path].name)
	v.add_child(HSeparator.new())
	for cost in [["power", "zap", "Power"], ["internet", "wifi", "Internet"], ["rent", "house", "Rent"], ["staff", "users", "Staff"], ["loan", "handshake", "Loan"]]:
		lines[cost[0]] = _money_line(v, cost[1], cost[2])
	v.add_child(HSeparator.new())
	lines["net"] = _money_line(v, "dollar-sign", "Per day")
	_live.append(func():
		var i := sim.income()
		for path in i.paths: _set_money(lines[path], i.paths[path])
		for cost in i.costs:
			_set_money(lines[cost], -i.costs[cost])
			(lines[cost].get_parent() as Control).visible = i.costs[cost] != 0.0
		_set_money(lines.net, i.net))
	_heading("Last 30 days", "Cash gained or lost each day, gigs and repairs included.")
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(0, 150)
	chart.draw.connect(func(): _draw_history(chart))
	_live.append(chart.queue_redraw)
	_card().add_child(chart)
	_loans()

## The bank: three sizes to pick from, or the one that is running.
func _loans() -> void:
	var sim := _sim()
	if not sim.bank.open() and sim.stats.total_earned < 300.0 and sim.room == 0: return
	_heading("Bank", "Money now, paid back over %d days." % Sim.Bank.DAYS)
	var v := _card()
	if sim.bank.open():
		var head := k.row(8)
		v.add_child(head)
		head.add_child(k.label("Your loan", 0, "text", true))
		head.add_child(k.gap())
		var left := k.label("", -1, "accent", true)
		head.add_child(left)
		var b := k.bar("accent", 6)
		b.warn_at = 9.0
		v.add_child(b)
		var foot := k.row(8)
		v.add_child(foot)
		foot.add_child(k.chip("dollar-sign", "%s/day" % Sim.commas(sim.loan.daily)))
		foot.add_child(k.gap())
		var pay := k.button("", func(): sim.bank.pay_back(), "normal", "", "Paying early saves half of the interest that is left")
		foot.add_child(pay)
		_live.append(func():
			if not sim.bank.open(): return
			left.text = "$%s to go" % Sim.commas(sim.loan.left)
			b.put(sim.loan.daily * Sim.Bank.DAYS - sim.loan.left, sim.loan.daily * Sim.Bank.DAYS)
			pay.text = "Pay it all now for $%s" % Sim.commas(sim.bank.early_price())
			pay.disabled = sim.money < sim.bank.early_price())
		return
	if not sim.bank.ready():
		v.add_child(k.label("Come back after a few days with a profit.", -2, "muted", false, true))
		return
	for n in Sim.Bank.SIZES.size():
		var r := k.row(8)
		v.add_child(r)
		var info := k.col(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(info)
		info.add_child(k.label(Sim.Bank.SIZES[n].name, -1, "text", true))
		info.add_child(k.label("$%s a day" % Sim.commas(sim.bank.total(n) / Sim.Bank.DAYS), -3, "muted"))
		r.add_child(k.button("Get $%s" % Sim.commas(sim.bank.amount(n)), func(): sim.bank.take(n), "normal"))

func _money_line(parent: Control, icon_name: String, text: String) -> Label:
	var r := k.row()
	parent.add_child(r)
	r.add_child(k.icon(icon_name, 18, "muted"))
	r.add_child(k.label(text))
	r.add_child(k.gap())
	var l := k.label("", 0, "text", true)
	r.add_child(l)
	return l

func _set_money(l: Label, v: float) -> void:
	l.text = ("+$" if v > 0.5 else ("-$" if v < -0.5 else "$")) + Sim.commas(absf(v))
	l.add_theme_color_override("font_color", k.c("good" if v > 0.5 else ("bad" if v < -0.5 else "muted")))

func _draw_history(chart: Control) -> void:
	var data: Array = _sim().history.slice(-30)
	if data.is_empty():
		chart.draw_string(k.font, Vector2(0, 80), "The first day is not over yet.", HORIZONTAL_ALIGNMENT_CENTER, chart.size.x, int(k.s.size) - 2, k.c("muted"))
		return
	var top: float = maxf(10.0, data.max())
	var low: float = minf(0.0, data.min())
	var h := chart.size.y - 18.0
	var zero := 16.0 + h * top / (top - low)
	var step := chart.size.x / 30.0
	for i in data.size():
		var y: float = h * absf(data[i]) / (top - low)
		var up: bool = data[i] >= 0.0
		chart.draw_rect(Rect2(i * step + 1.5, zero - y if up else zero, step - 3.0, maxf(y, 1.0)), k.c("good" if up else "bad"))
	chart.draw_line(Vector2(0, zero), Vector2(chart.size.x, zero), k.c("muted"), 1.0)
	chart.draw_string(k.font, Vector2(0, 12), "$" + Sim.commas(top), HORIZONTAL_ALIGNMENT_LEFT, -1, int(k.s.size) - 4, k.c("muted"))


# --- Details of the selected object ---------------------------------------------------------------

func _tab_inspect() -> void:
	var sim := _sim()
	var sel: Dictionary = hud.world.selection
	if sel.kind == "device" and sim.devices.has(sel.uid):
		var d: Dictionary = sim.devices[sel.uid]
		var hw: Dictionary = sim.bench.hw(d.type)
		title.text = hw.name
		var big := _thumb(d.type, 120)
		body.add_child(big)
		var trouble := sim.device_incident(d.uid)
		if trouble.is_empty():
			body.add_child(k.chip("check", "Running", "good") if not sim.lab_down() else k.chip("zap", "No power", "bad"))
		else:
			body.add_child(hud.incident_card(trouble, k))
		body.add_child(k.label(hw.blurb, -1, "text", false, true))
		body.add_child(_stat_chips(d.type))
		var note := _card()
		note.add_child(k.label("What is inside", -2, "accent", true))
		SpecSheet.add_rows(self, note, d.type)
		note.add_child(k.label(hw.nerd, -3, "muted", false, true))
		SpecSheet.add_parts(self, d.type)
		body.add_child(k.button("Put it in a box (X)", func(): sim.unmount(d.uid), "normal", "package",
			"" if trouble.is_empty() else "Broken hardware is repaired first. You will be billed $%s." % Sim.commas(trouble.cost)))
	elif sel.kind == "furniture" and not sim.find_furniture(sel.uid).is_empty():
		var f := sim.find_furniture(sel.uid)
		var info: Dictionary = Content.furniture()[f.type]
		title.text = info.name
		body.add_child(_thumb(f.type, 150))
		body.add_child(k.label(info.blurb, -1, "text", false, true))
		body.add_child(_stat_chips(f.type))
		var seen := {}
		for slot in f.slots:
			if slot != 0 and not seen.has(slot):
				seen[slot] = true
				var r := k.button(Content.hardware()[sim.devices[slot].type].name, func(): hud.world.select("device", slot), "normal", "chevron-right")
				r.alignment = HORIZONTAL_ALIGNMENT_LEFT
				body.add_child(r)
		if f.slots.size() > 0:
			body.add_child(k.label("%d of %d slots free" % [f.slots.count(0), f.slots.size()], -2, "muted"))
		var acts := k.row()
		body.add_child(acts)
		acts.add_child(k.button("Move", func(): hud.world.start_move(f.uid), "accent", "move", "Everything on it comes along"))
		acts.add_child(k.button("Put away (X)", func(): sim.store_furniture(f.uid), "normal", "package", "It and everything on it goes to your boxes"))
	else:
		_empty("circle-help", "Click something in the room to see its details.")

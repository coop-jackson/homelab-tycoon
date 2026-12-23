extends Control
## The in-game interface: money, meters, goals, problems, dock, side panel and pop-ups.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Drawer := preload("res://src/ui/drawer.gd")
const EventCard := preload("res://src/ui/event_card.gd")

signal speed_requested(speed: int)
signal menu_requested
signal card_closed

const DOCK := [["shop", "shopping-cart", "Shop"], ["inventory", "package", "Inventory"], ["services", "globe", "Services"], ["leasing", "handshake", "Leasing"],
	["jobs", "wrench", "Jobs"], ["upgrades", "trending-up", "Upgrades"], ["awards", "trophy", "Awards"]]

var sim: Sim
var world: Node            ## src/world/world.gd
var thumbs: Node
var k: UiKit
var speed := 1

var card: EventCard          ## story events and notes; the game waits while it is open
var _drawer: Drawer
var _money: Label
var _net: Label
var _clock: Label
var _speed_buttons := []
var _meters := {}
var _goal_box: Control
var _goal_text: Label
var _goal_hint: Label
var _alerts: VBoxContainer
var _buffs: HFlowContainer
var _buff_key := ""
var _job_box: Control
var _job_text: Label
var _job_bar: Control
var _toasts: VBoxContainer
var _place_bar: Control
var _place_text: Label
var _dock_buttons := {}
var _badges := {}
var _badge_layer: Control
var _popup: Control
var _money_shown := 0.0
var _tick := 0.0
var _open_tab := ""
var _recent := {}

func setup(p_sim: Sim, p_world: Node, p_thumbs: Node) -> void:
	sim = p_sim
	world = p_world
	thumbs = p_thumbs
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_money_shown = sim.money
	sim.layout_changed.connect(_changed)
	sim.economy_changed.connect(_changed)
	sim.message.connect(toast)
	sim.incident_started.connect(func(i): _rebuild_alerts(); toast(i.name + "!", "bad"))
	sim.incident_ended.connect(func(_i): _rebuild_alerts())
	sim.achievement_unlocked.connect(_achievement)
	sim.story_event.connect(func(id): card.ask(id))
	sim.goal_completed.connect(func(g): toast("Goal reached: %s. +$%s" % [g.text, Sim.commas(g.reward)], "good"); _update_goal())
	world.selected.connect(_on_selected)
	world.placement_changed.connect(_on_placement)

func apply_style(style: Dictionary) -> void:
	k = UiKit.new(style)
	theme = k.theme
	var old_card := card
	for child in get_children():
		child.queue_free()
	_badges.clear()
	_meters.clear()
	_speed_buttons.clear()
	_dock_buttons.clear()
	_build()
	if old_card:
		card.restore(old_card)
	var tab := _open_tab
	_open_tab = ""
	if tab != "":
		open_tab(tab)

func _changed() -> void:
	if _drawer:
		_drawer.mark_dirty()


# --- Layout ---------------------------------------------------------------------------------------

func _build() -> void:
	_badge_layer = Control.new()
	_badge_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_badge_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_badge_layer)

	# Left column.
	var left := k.col(12)
	left.position = Vector2(18, 18)
	left.custom_minimum_size.x = 268
	left.size = Vector2(268, 0)
	add_child(left)

	var cash := k.panel("panel", 14)
	cash.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	cash.tooltip_text = "Open finances"
	cash.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: open_tab("finance"))
	left.add_child(cash)
	var cv := k.col(0)
	cash.add_child(cv)
	_money = k.label("$0", 17, "text", true)
	cv.add_child(_money)
	_net = k.label("", 0, "good", true)
	cv.add_child(_net)

	var stats := k.panel("panel", 14)
	left.add_child(stats)
	var sv := k.col(8)
	stats.add_child(sv)
	_meter(sv, "cores", "cpu", "Cores", "Processor power. Services and tenants use it up.")
	_meter(sv, "tb", "hard-drive", "Storage", "Space for files, in terabytes.")
	_meter(sv, "gpu", "gpu", "GPUs", "Needed for AI and rendering work.")
	_meter(sv, "mbps", "wifi", "Network", "Your internet plan, shared by everything you sell.")
	_meter(sv, "power", "zap", "Power", "Going over 85% risks tripping the breaker.")
	_meter(sv, "heat", "thermometer", "Heat", "More heat than cooling slows the lab and causes overheating.")
	_meter(sv, "rep", "star", "Reputation", "Rises while everything works. Brings customers and tenants.")

	_buffs = HFlowContainer.new()
	_buffs.add_theme_constant_override("h_separation", 6)
	_buffs.add_theme_constant_override("v_separation", 6)
	_buffs.mouse_filter = MOUSE_FILTER_IGNORE
	_buff_key = ""
	left.add_child(_buffs)

	_goal_box = k.panel("panel", 13)
	left.add_child(_goal_box)
	var gr := k.row(10)
	_goal_box.add_child(gr)
	var flag := k.icon("flag", 20, "accent")
	flag.size_flags_vertical = SIZE_SHRINK_BEGIN
	gr.add_child(flag)
	var gv := k.col(2)
	gr.add_child(gv)
	_goal_text = k.label("", -1, "text", true, true)
	gv.add_child(_goal_text)
	_goal_hint = k.label("", -3, "muted", false, true)
	gv.add_child(_goal_hint)

	_alerts = k.col(8)
	left.add_child(_alerts)

	# Clock and speed, top right.
	var time := k.panel("panel", 8)
	time.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	time.grow_horizontal = GROW_DIRECTION_BEGIN
	time.position = Vector2(-18, 18)
	time.offset_right = -18
	time.offset_top = 18
	add_child(time)
	var tr := k.row(4)
	time.add_child(tr)
	_clock = k.label("", 0, "text", true)
	_clock.custom_minimum_size.x = 128
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr.add_child(_clock)
	for i in 4:
		var b := k.button(["", "1x", "2x", "4x"][i], func(): speed_requested.emit(i), "ghost", "pause" if i == 0 else "", ["Pause (Space)", "Normal speed (1)", "Fast (2)", "Fastest (3)"][i])
		_speed_buttons.append(b)
		tr.add_child(b)
	tr.add_child(k.button("", func(): menu_requested.emit(), "ghost", "menu", "Menu (Esc)"))

	# Current job, top center.
	_job_box = k.panel("panel", 10)
	_job_box.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_job_box.grow_horizontal = GROW_DIRECTION_BOTH
	_job_box.offset_top = 18
	_job_box.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: open_tab("jobs"))
	add_child(_job_box)
	var jv := k.col(5)
	jv.custom_minimum_size.x = 290
	_job_box.add_child(jv)
	var jr := k.row(8)
	jv.add_child(jr)
	jr.add_child(k.icon("wrench", 17, "accent"))
	_job_text = k.label("", -2)
	jr.add_child(_job_text)
	_job_bar = k.bar("accent", 5)
	_job_bar.warn_at = 9.0
	jv.add_child(_job_bar)

	# Dock, bottom center.
	var dock := k.panel("panel", 8)
	dock.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	dock.grow_horizontal = GROW_DIRECTION_BOTH
	dock.grow_vertical = GROW_DIRECTION_BEGIN
	dock.offset_bottom = -18
	add_child(dock)
	var dr := k.row(4)
	dock.add_child(dr)
	for d in DOCK:
		dr.add_child(_dock_button(d[0], d[1], d[2]))

	# Placement help and short messages sit above the dock.
	var stack := k.col(8)
	stack.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	stack.grow_horizontal = GROW_DIRECTION_BOTH
	stack.grow_vertical = GROW_DIRECTION_BEGIN
	stack.offset_bottom = -112
	stack.alignment = BoxContainer.ALIGNMENT_END
	add_child(stack)
	_toasts = k.col(6)
	stack.add_child(_toasts)
	_place_bar = k.panel("accent", 10)
	_place_bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	stack.add_child(_place_bar)
	_place_text = k.label("", -1, "on_accent", true)
	_place_bar.add_child(_place_text)
	_place_bar.visible = false

	# Side panel.
	_drawer = Drawer.new()
	_drawer.setup(self, k)
	_drawer.anchor_left = 1.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_bottom = 1.0
	_drawer.offset_left = -448
	_drawer.offset_right = -18
	_drawer.offset_top = 88
	_drawer.offset_bottom = -18
	_drawer.visible = false
	_drawer.close_pressed.connect(close_tab)
	add_child(_drawer)

	card = EventCard.new()
	add_child(card)
	card.setup(sim, k)
	card.closed.connect(func(): card_closed.emit())

	_update_goal()
	_rebuild_alerts()
	_refresh_numbers()
	set_speed(speed)

func _meter(parent: Control, id: String, icon_name: String, text: String, tip: String) -> void:
	var v := k.col(3)
	v.tooltip_text = tip
	v.mouse_filter = MOUSE_FILTER_PASS
	parent.add_child(v)
	var r := k.row(7)
	v.add_child(r)
	r.add_child(k.icon(icon_name, 17, "muted"))
	r.add_child(k.label(text, -2))
	r.add_child(k.gap())
	var value := k.label("", -2, "muted")
	r.add_child(value)
	var b := k.bar("accent" if id != "rep" else "good", 6)
	b.warn_at = {"power": 0.85, "heat": 1.0, "rep": 9.0}.get(id, 1.0)
	v.add_child(b)
	_meters[id] = {"box": v, "value": value, "bar": b}

func _dock_button(tab: String, icon_name: String, text: String) -> Button:
	var b := k.button("", func(): toggle_tab(tab), "ghost")
	b.custom_minimum_size = Vector2(88, 64)
	b.toggle_mode = true
	var on := k.box("panel2", 9, 6)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	var v := k.col(2)
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(v)
	var i := k.icon(icon_name, 25, "text")
	i.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(i)
	var l := k.label(text, -4, "text")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var dot := k.label("", -5, "on_accent", true)
	var bubble := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = k.c("accent")
	st.set_corner_radius_all(9 if k.s.radius > 0 else 0)
	st.content_margin_left = 6
	st.content_margin_right = 6
	bubble.add_theme_stylebox_override("panel", st)
	bubble.add_child(dot)
	bubble.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	bubble.position = Vector2(-32, 4)
	bubble.mouse_filter = MOUSE_FILTER_IGNORE
	bubble.visible = false
	b.add_child(bubble)
	_dock_buttons[tab] = {"button": b, "bubble": bubble, "count": dot}
	return b


# --- Tabs -----------------------------------------------------------------------------------------

func toggle_tab(tab: String) -> void:
	if _open_tab == tab: close_tab()
	else: open_tab(tab)

func open_tab(tab: String) -> void:
	_open_tab = tab
	_drawer.visible = true
	_drawer.open(tab)
	world.side_shift = 1.0
	_sync_dock()

func close_tab() -> void:
	# Clear the tab first: deselecting calls back into this function.
	var was_open := _open_tab
	_open_tab = ""
	if was_open == "inspect":
		world.select("", 0)
	_drawer.visible = false
	_drawer.tab = ""
	world.side_shift = 0.0
	_sync_dock()

func tab_open() -> bool:
	return _open_tab != ""

func _sync_dock() -> void:
	for tab in _dock_buttons:
		_dock_buttons[tab].button.set_pressed_no_signal(tab == _open_tab)

func _on_selected(kind: String, _uid: int) -> void:
	if kind != "":
		open_tab("inspect")
	elif _open_tab == "inspect":
		close_tab()

func _on_placement(type: String) -> void:
	_place_bar.visible = type != ""
	if type != "":
		var name: String = Content.item(type).name
		if Content.is_furniture(type):
			_place_text.text = "Placing %s. Click a tile. R rotates, right-click cancels." % name
		else:
			_place_text.text = "Placing %s. Click a glowing spot. Right-click cancels." % name

func buy(type: String) -> void:
	if sim.buy(type):
		world.start_placement(type)


# --- Live numbers ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null or k == null or not visible:
		return
	_money_shown = lerpf(_money_shown, sim.money, 1.0 - exp(-delta * 8.0))
	if absf(_money_shown - sim.money) < 0.6:
		_money_shown = sim.money
	_money.text = ("-$" if _money_shown < -0.5 else "$") + Sim.commas(absf(floorf(_money_shown)))
	_tick += delta
	if _tick > 0.2:
		_tick = 0.0
		_refresh_numbers()
	_update_badges()

func _refresh_numbers() -> void:
	var i := sim.income()
	_net.text = "%s$%s per day" % ["+" if i.net >= 0.0 else "-", Sim.commas(absf(i.net))]
	_net.add_theme_color_override("font_color", k.c("good" if i.net >= 0.0 else "bad"))
	_clock.text = "Day %d   %02d:%02d" % [sim.day(), int(sim.hours) % 24, int(fmod(sim.hours, 1.0) * 4.0) * 15]
	var cap := sim.capacity()
	var dem := sim.demand()
	for key in ["cores", "tb", "gpu", "mbps"]:
		var unit: String = {"cores": "", "tb": " TB", "gpu": "", "mbps": " Mbps"}[key]
		_meters[key].value.text = "%s / %s%s" % [Drawer.amount(snappedf(dem[key], 0.1)), Drawer.amount(snappedf(cap[key], 0.1)), unit]
		_meters[key].bar.put(dem[key], cap[key])
	_meters.gpu.box.visible = cap.gpu > 0.0 or dem.gpu > 0.0
	_meters.power.value.text = "%s / %s W" % [Sim.commas(sim.power_used()), Sim.commas(sim.power_max())]
	_meters.power.bar.put(sim.power_used(), sim.power_max())
	_meters.heat.value.text = "%s / %s W" % [Sim.commas(sim.heat()), Sim.commas(sim.cooling())]
	_meters.heat.bar.put(sim.heat(), sim.cooling())
	_meters.rep.value.text = str(int(sim.reputation))
	_meters.rep.bar.put(sim.reputation, 100.0)
	_job_box.visible = not sim.jobs.is_empty()
	if not sim.jobs.is_empty():
		var j: Dictionary = sim.jobs[0]
		_job_text.text = "%s, %dh left%s" % [j.label, ceili(j.left), "" if sim.jobs.size() == 1 else "  (+%d)" % (sim.jobs.size() - 1)]
		_job_bar.put(j.total - j.left, j.total)
	var owned := 0
	for t in sim.inventory:
		owned += sim.inventory[t]
	_bubble("inventory", owned)
	_bubble("leasing", sim.lease_offers.size())
	_bubble("jobs", sim.gig_offers.size() if sim.jobs.is_empty() else 0)
	_refresh_buffs()
	if _goal_text.text != sim.current_goal().get("text", ""):
		_update_goal()

## Temporary effects from story events, as small tags with the days left.
func _refresh_buffs() -> void:
	var key := ""
	for b in sim.story.buffs:
		key += "%s%d|" % [b.name, ceili(b.hours / 24.0)]
	if key == _buff_key:
		return
	_buff_key = key
	for child in _buffs.get_children():
		_buffs.remove_child(child)
		child.queue_free()
	_buffs.visible = key != ""
	for b in sim.story.buffs:
		var p := k.panel("panel", 6)
		p.tooltip_text = buff_text(b)
		var good: bool = b.kind == "cash" or (b.mult < 1.0) == (b.kind == "power")
		p.add_child(k.chip("trending-up" if good else "triangle-alert", "%s, %dd" % [b.name, ceili(b.hours / 24.0)], "good" if good else "bad"))
		_buffs.add_child(p)

static func buff_text(b: Dictionary) -> String:
	if b.kind == "cash":
		return "+$%s per day" % Sim.commas(b.amount)
	var what: String = {"income": "income", "demand": "demand", "power": "power cost", "cooling": "cooling", "network": "network speed"}[b.kind]
	if b.path != "all":
		what = "%s %s" % [Content.paths()[b.path].name, what]
	return "%s%d%% %s" % ["+" if b.mult > 1.0 else "-", absi(roundi((b.mult - 1.0) * 100.0)), what]

func _bubble(tab: String, n: int) -> void:
	_dock_buttons[tab].bubble.visible = n > 0
	_dock_buttons[tab].count.text = str(n)

func _update_goal() -> void:
	var g := sim.current_goal()
	_goal_box.visible = not g.is_empty()
	if not g.is_empty():
		_goal_text.text = g.text
		_goal_hint.text = g.hint

func set_speed(value: int) -> void:
	speed = value
	for i in _speed_buttons.size():
		var b: Button = _speed_buttons[i]
		var on := i == value
		b.add_theme_color_override("font_color", k.c("accent" if on else "muted"))
		b.add_theme_color_override("icon_normal_color", k.c("accent" if on else "muted"))


# --- Problems -------------------------------------------------------------------------------------

func _rebuild_alerts() -> void:
	if _alerts == null:
		return
	for child in _alerts.get_children():
		_alerts.remove_child(child)
		child.queue_free()
	for i in sim.incidents:
		_alerts.add_child(incident_card(i, k))
	_update_badge_set()

func incident_card(i: Dictionary, kit: UiKit) -> PanelContainer:
	var p := kit.panel("panel", 11)
	var v := kit.col(5)
	p.add_child(v)
	var head := kit.row(7)
	v.add_child(head)
	head.add_child(kit.icon("triangle-alert", 18, "bad"))
	head.add_child(kit.label(i.name, 0, "bad", true))
	v.add_child(kit.label(i.text, -4, "text", false, true))
	var acts := kit.row(6)
	v.add_child(acts)
	var diy := kit.button("Fix it (%dh)" % ceili(i.hours), func(): sim.diy_fix(i.uid), "normal", "", "Costs your time")
	var pay := kit.button("Pay $%s" % Sim.commas(i.cost), func(): sim.pay_fix(i.uid), "accent", "", "Fixed right away")
	for b in [diy, pay]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		acts.add_child(b)
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.autostart = true
	p.add_child(timer)
	timer.timeout.connect(func():
		var queued := sim.jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid)
		diy.disabled = queued
		if queued: diy.text = "Working on it"
		pay.disabled = sim.money < i.cost)
	return p

func _update_badge_set() -> void:
	for uid in _badges:
		_badges[uid].queue_free()
	_badges.clear()
	for i in sim.incidents:
		if Content.incidents()[i.type].effect != "device":
			continue
		var b := k.button("", func(): world.select("device", i.target), "danger", "triangle-alert", i.name)
		b.custom_minimum_size = Vector2(34, 34)
		b.size = Vector2(34, 34)
		_badge_layer.add_child(b)
		_badges[i.target] = b

func _update_badges() -> void:
	var bob := sin(Time.get_ticks_msec() * 0.005) * 4.0
	for uid in _badges:
		var at: Vector2 = world.screen_pos(uid)
		_badges[uid].visible = at.x >= 0.0
		_badges[uid].position = at - Vector2(17, 46 + bob)


# --- Messages -------------------------------------------------------------------------------------

func toast(text: String, kind := "info") -> void:
	if k == null or _toasts == null:
		return
	# The same message twice in a row is noise.
	var now := Time.get_ticks_msec()
	if now - _recent.get(text, -9999) < 1200:
		return
	_recent[text] = now
	var p := k.panel("panel", 9)
	p.size_flags_horizontal = SIZE_SHRINK_CENTER
	p.mouse_filter = MOUSE_FILTER_IGNORE
	var r := k.row(8)
	p.add_child(r)
	r.add_child(k.icon({"info": "chevron-right", "good": "check", "bad": "triangle-alert"}[kind], 17, {"info": "accent", "good": "good", "bad": "bad"}[kind]))
	r.add_child(k.label(text, -1))
	_toasts.add_child(p)
	while _toasts.get_child_count() > 3:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.15)
	t.tween_interval(3.2)
	t.tween_property(p, "modulate:a", 0.0, 0.4)
	t.tween_callback(p.queue_free)

func _achievement(a: Dictionary) -> void:
	if k == null:
		return
	if is_instance_valid(_popup):
		_popup.queue_free()
	var p := k.panel("panel", 14)
	_popup = p
	p.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	p.grow_horizontal = GROW_DIRECTION_BOTH
	p.offset_top = 86
	add_child(p)
	var r := k.row(14)
	p.add_child(r)
	r.add_child(k.icon("trophy", 38, "accent"))
	var v := k.col(0)
	r.add_child(v)
	v.add_child(k.label(a.name, 3, "text", true))
	v.add_child(k.label(a.text + ("  +$%s" % Sim.commas(a.reward) if a.reward > 0 else ""), -2, "muted"))
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.25)
	t.tween_interval(4.0)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)

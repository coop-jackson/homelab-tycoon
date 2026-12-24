extends Control
## The in-game interface: money, meters, goals, problems, dock, side panel and pop-ups.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Looks := preload("res://src/core/looks.gd")
const Drawer := preload("res://src/ui/drawer.gd")
const Effects := preload("res://src/ui/effects.gd")
const Bubbles := preload("res://src/ui/bubbles.gd")
const Guide := preload("res://src/ui/guide.gd")
const EventCard := preload("res://src/ui/event_card.gd")
const Layouts := preload("res://src/ui/layouts.gd")

signal speed_requested(speed: int)
signal menu_requested
signal map_requested(place: String)      ## the city map; "next" opens it at the next place
signal card_closed

## The main buttons. All but the shop appear when they start to matter, see data/steps.json.
const DOCK := [["shop", "shopping-cart", "Shop"], ["services", "globe", "Services"], ["offers", "handshake", "Offers"], ["upgrades", "trending-up", "Upgrades"], ["map", "map", "Map"]]
const KEYS := {"shop": KEY_B, "inventory": KEY_I, "services": KEY_V, "offers": KEY_J, "leasing": KEY_L, "upgrades": KEY_U, "awards": KEY_T, "finance": KEY_C, "map": KEY_M}
## Names that lead to a part of another panel.
const INSIDE := {"inventory": "shop", "leasing": "offers", "jobs": "offers"}

var sim: Sim
var world: Node            ## src/world/world.gd
var thumbs: Node
var k: UiKit
var speed := 1

var card: EventCard          ## story events and notes; the game waits while it is open
var drawer_side := 1.0       ## 1 when the side panel opens on the right, -1 on the left
var bubbles: Bubbles
var guide: Guide
var _drawer: Drawer
var _money: Label
var _net: Label
var _why: Control
var _why_text: Label
var _change: Label         ## "-$230" next to the balance after something was bought or paid
var _clock: Label
var _season: TextureRect   ## small picture next to the clock
var _season_id := ""
var _speed_buttons := []
var _meters := {}
var _goal_box: Control
var _goal_text: Label
var _goal_hint: Label
var _goal_bar: Control
var _goal_count: Label
var _goal_quiet: Button    ## switches the pointer off
var _alerts: VBoxContainer
var _alert_scroll: ScrollContainer
var _alerts_dirty := false
var _hands_shown := ""        ## problems the team has, when the cards were last built
var _alert_floor := 14.0   ## free space the problem list leaves at the bottom of the screen
var _buffs: HFlowContainer
var _buff_key := ""
var _job_box: Control
var _job_text: Label
var _job_bar: Control
var _toasts: VBoxContainer
var _camera_box: Control
var _place_bar: Control
var _place_text: Label
var _dock_buttons := {}
var _badges := {}
var _badge_layer: Control
var _popup: Control
var _money_shown := 0.0
var _money_last := 0.0
var _drawer_tween: Tween
var _confirm_away := {"uid": 0, "at": -9999}
var _tick := 0.0
var _open_tab := ""
var _news := {}               ## panels with something the player has not seen yet
var _offers_seen := 0         ## the newest offer when the panel was last open
var _recent := {}

func setup(p_sim: Sim, p_world: Node, p_thumbs: Node) -> void:
	sim = p_sim
	world = p_world
	thumbs = p_thumbs
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_money_shown = sim.money
	_money_last = sim.money
	sim.layout_changed.connect(_changed)
	sim.economy_changed.connect(_changed)
	sim.message.connect(toast)
	sim.incident_started.connect(_on_incident)
	sim.incident_ended.connect(func(_i): _alerts_dirty = true)
	sim.achievement_unlocked.connect(_achievement)
	sim.story_event.connect(func(id): card.ask(id))
	sim.step_opened.connect(_on_step)
	sim.goal_completed.connect(func(g): toast("Goal reached: %s. +$%s" % [g.text, Sim.commas(g.reward)], "good"); _update_goal())
	world.selected.connect(_on_selected)
	world.placement_changed.connect(_on_placement)
	world.cat_petted.connect(_on_cat)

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
	_on_placement(world.place_type)

func _changed() -> void:
	if _drawer:
		_drawer.mark_dirty()


# --- Layout ---------------------------------------------------------------------------------------

func _build() -> void:
	_badge_layer = Control.new()
	_badge_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_badge_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_badge_layer)
	var effects := Effects.new()
	add_child(effects)
	effects.setup(sim, world, k)
	bubbles = Bubbles.new()
	add_child(bubbles)
	bubbles.setup(world, k)

	Layouts.build(self, k.design)

	guide = Guide.new()
	add_child(guide)
	card = EventCard.new()
	add_child(card)
	card.setup(sim, k)
	card.closed.connect(func(): card_closed.emit())
	guide.setup(self, k)

	_update_goal()
	_rebuild_alerts()
	_refresh_numbers()
	set_speed(speed)

## compact: one line without a panel, for bars.
func part_cash(compact := false) -> Control:
	var f := k.frame("Wallet", "dollar-sign", "panel", 14) if not compact else {"panel": k.row(12), "body": null}
	var p: Control = f.panel
	p.mouse_filter = MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	p.tooltip_text = "Open finances (C)"
	p.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: open_tab("finance"))
	_money = k.label("$0", 9 if compact else 17, "text", true)
	_net = k.label("", -1 if compact else 0, "good", true)
	_change = k.label("", 0, "good", true)
	_change.modulate.a = 0.0
	_why = k.row(6)
	_why.add_child(k.icon("triangle-alert", 15, "bad"))
	_why_text = k.label("", -3, "bad")
	_why.add_child(_why_text)
	if compact:
		_money.custom_minimum_size.x = 92
		p.add_child(_money)
		var v := k.col(0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.custom_minimum_size.x = 118
		p.add_child(v)
		v.add_child(_net)
		v.add_child(_why)
		_change.visible = false
		p.add_child(_change)
		return p
	var body: VBoxContainer = f.body
	body.add_theme_constant_override("separation", 0)
	var r := k.row()
	body.add_child(r)
	r.add_child(_money)
	r.add_child(k.gap())
	r.add_child(_change)
	body.add_child(_net)
	body.add_child(_why)
	return p

const METERS := [["cores", "cpu", "Cores", "Processor power. Services and tenants use it up."],
	["tb", "hard-drive", "Storage", "Space for files, in terabytes."],
	["gpu", "gpu", "GPUs", "Needed for AI and rendering work."],
	["mbps", "wifi", "Network", "Your internet plan, shared by everything you sell."],
	["power", "zap", "Power", "Going over 85% risks tripping the breaker."],
	["heat", "thermometer", "Heat", "More heat than cooling slows the lab and causes overheating."],
	["rep", "star", "Reputation", "Rises while everything works. Brings customers and tenants."]]

func part_meters(compact := false) -> Control:
	if compact:
		var r := k.row(14)
		for m in METERS: _meter(r, m, true)
		return r
	var f := k.frame("Lab monitor", "cpu", "panel", 14)
	f.body.add_theme_constant_override("separation", 8)
	for m in METERS: _meter(f.body, m, false)
	return f.panel

func part_buffs() -> Control:
	_buffs = HFlowContainer.new()
	_buffs.add_theme_constant_override("h_separation", 6)
	_buffs.add_theme_constant_override("v_separation", 6)
	_buffs.mouse_filter = MOUSE_FILTER_IGNORE
	_buff_key = ""
	_buffs.visible = false
	return _buffs

func part_goal() -> Control:
	_goal_box = k.panel("note", 13)
	k.tilt(_goal_box, -0.9)
	var r := k.row(10)
	_goal_box.add_child(r)
	var flag := k.icon("flag", 20, "accent")
	flag.size_flags_vertical = SIZE_SHRINK_BEGIN
	r.add_child(flag)
	var v := k.col(2)
	r.add_child(v)
	_goal_text = k.label("", -1, "text", true, true)
	v.add_child(_goal_text)
	_goal_hint = k.label("", -3, "muted", false, true)
	v.add_child(_goal_hint)
	var far := k.row(8)
	v.add_child(far)
	_goal_bar = k.bar("accent", 5)
	_goal_bar.warn_at = 9.0
	_goal_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_goal_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	far.add_child(_goal_bar)
	_goal_count = k.label("", -3, "muted")
	far.add_child(_goal_count)
	_goal_quiet = k.button("", func(): sim.world.guide = false; _update_goal(), "ghost", "x", "Stop pointing at things. The settings bring it back.")
	_goal_quiet.custom_minimum_size = Vector2(26, 26)
	_goal_quiet.size_flags_vertical = SIZE_SHRINK_BEGIN
	r.add_child(_goal_quiet)
	return _goal_box

func part_alerts(space_below: float) -> Control:
	_alert_floor = space_below
	_alert_scroll = ScrollContainer.new()
	_alert_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_alerts = k.col(8)
	_alert_scroll.add_child(_alerts)
	return _alert_scroll

func part_time(framed := true, menu_button := true) -> Control:
	var r := k.row(4)
	_season = k.icon("sun", 18, "accent")
	_season.mouse_filter = MOUSE_FILTER_PASS
	_season_id = ""
	r.add_child(_season)
	_clock = k.label("", 0, "text", true)
	_clock.custom_minimum_size.x = 124
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(_clock)
	for i in 4:
		var b := k.button(["", "1x", "2x", "5x"][i], func(): speed_requested.emit(i), "ghost", "pause" if i == 0 else "", ["Pause (Space)", "Normal speed (- slower)", "Fast (+ faster)", "Fastest (+ faster)"][i])
		_speed_buttons.append(b)
		r.add_child(b)
	r.add_child(k.button("", func(): toggle_tab("awards"), "ghost", "trophy", "Awards and ranking (T)"))
	if menu_button:
		r.add_child(k.button("", func(): menu_requested.emit(), "ghost", "menu", "Menu (Esc)"))
	if not framed:
		return r
	var p := k.panel("panel", 8)
	p.add_child(r)
	return p

## Two small buttons that spin the room while they are held.
func part_camera() -> Control:
	_camera_box = k.panel("panel", 4)
	var r := k.row(2)
	_camera_box.add_child(r)
	for way in [-1.0, 1.0]:
		var b := k.button("", Callable(), "ghost", "rotate-cw" if way < 0.0 else "rotate-ccw", "Hold to look around. Or drag with the right mouse button, or press %s" % ("Q" if way < 0.0 else "E"))
		b.button_down.connect(func(): world.spin = way)
		b.button_up.connect(func(): world.spin = 0.0)
		r.add_child(b)
	return _camera_box

func part_job() -> Control:
	var f := k.frame("Working on it", "wrench", "panel", 10)
	_job_box = f.panel
	_job_box.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: open_tab("offers"))
	var v: VBoxContainer = f.body
	v.add_theme_constant_override("separation", 5)
	v.custom_minimum_size.x = 290
	var r := k.row(8)
	v.add_child(r)
	if not f.titled:
		r.add_child(k.icon("wrench", 17, "accent"))
	_job_text = k.label("", -2)
	r.add_child(_job_text)
	_job_bar = k.bar("accent", 5)
	_job_bar.warn_at = 9.0
	v.add_child(_job_bar)
	return _job_box

## Placement help and short messages.
func part_messages() -> Control:
	var stack := k.col(8)
	stack.alignment = BoxContainer.ALIGNMENT_END
	_toasts = k.col(6)
	stack.add_child(_toasts)
	_place_bar = k.panel("accent", 10)
	_place_bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	_place_bar.mouse_filter = MOUSE_FILTER_IGNORE     # The room behind it stays clickable.
	stack.add_child(_place_bar)
	_place_text = k.label("", -1, "on_accent", true)
	_place_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place_bar.add_child(_place_text)
	_place_bar.visible = false
	return stack

func make_drawer() -> Control:
	_drawer = Drawer.new()
	_drawer.setup(self, k)
	_drawer.visible = false
	_drawer.close_pressed.connect(close_tab)
	return _drawer

func _meter(parent: Control, info: Array, compact: bool) -> void:
	var id: String = info[0]
	var v := k.col(3)
	v.tooltip_text = info[3] if not compact else "%s. %s" % [info[2], info[3]]
	v.mouse_filter = MOUSE_FILTER_PASS
	parent.add_child(v)
	var r := k.row(5 if compact else 7)
	v.add_child(r)
	var ic := k.icon(info[1], 17, "muted")
	r.add_child(ic)
	if compact:
		v.custom_minimum_size.x = 84
		v.size_flags_horizontal = SIZE_SHRINK_BEGIN
		v.alignment = BoxContainer.ALIGNMENT_CENTER
	else:
		r.add_child(k.label(info[2], -2))
	r.add_child(k.gap())
	var value := k.label("", -2, "muted")
	r.add_child(value)
	var b := k.bar("meter" if id != "rep" else "good", 6)
	b.warn_at = {"power": 0.85, "heat": 1.0, "rep": 9.0}.get(id, 1.0)
	v.add_child(b)
	_meters[id] = {"box": v, "value": value, "bar": b, "icon": ic, "icon_name": info[1], "bad": false, "compact": compact}

## entry is one line of DOCK. shape: tile (icon over text), task (side by side), rail (icon only),
## index (a colored tab at the screen edge).
func dock_button(entry: Array, shape: String, color := Color.WHITE) -> Button:
	var tab: String = entry[0]
	var text: String = entry[2]
	var b := k.button("", _press.bind(tab), "ghost", "", "%s (%d or %s)" % [text, DOCK.find(entry) + 1, OS.get_keycode_string(KEYS[tab])])
	b.custom_minimum_size = {"tile": Vector2(88, 64), "task": Vector2(118, 46), "rail": Vector2(50, 50), "index": Vector2(84, 74)}[shape]
	b.toggle_mode = tab != "map"
	b.visible = tab == "shop" or sim.opened.has(tab)
	var on := k.box("panel2", 9, 6)
	if shape == "task":
		on.border_width_bottom = 3
		on.border_color = k.c("accent")
	for state in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, on)
	var ink := "text"
	if shape == "index":
		ink = "#38322c"
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var st := StyleBoxFlat.new()
			st.bg_color = color.lightened(0.18) if state == "hover" else color
			st.corner_radius_top_right = 12
			st.corner_radius_bottom_right = 12
			st.shadow_size = 5
			st.shadow_color = Color(0, 0, 0, 0.16)
			# The open tab reaches further under the page.
			st.expand_margin_left = 12 if "pressed" in state else 0
			b.add_theme_stylebox_override(state, st)
	var v: BoxContainer = k.col(2) if shape != "task" else k.row(8)
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(v)
	var i := k.icon(entry[1], 25 if shape != "task" else 21, ink)
	i.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(i)
	if shape != "rail":
		var l := k.label(text, -3 if shape != "task" else -2, ink)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	# Its number key, small enough to be overlooked.
	var number := k.label(str(DOCK.find(entry) + 1), -5, ink)
	number.modulate.a = 0.5
	number.add_to_group("number_keys")
	number.position = Vector2({"tile": 8, "task": 5, "rail": 5, "index": 8}[shape], {"tile": 3, "task": 0, "rail": 0, "index": 4}[shape])
	b.add_child(number)
	var bubble := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = k.c("accent")
	st.set_corner_radius_all(7)
	st.set_border_width_all(2)
	st.border_color = k.c("panel")
	bubble.add_theme_stylebox_override("panel", st)
	bubble.custom_minimum_size = Vector2(14, 14)
	bubble.size = Vector2(14, 14)
	bubble.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	bubble.position = Vector2({"tile": -30, "task": -18, "rail": -16, "index": -24}[shape], {"tile": 6, "task": 3, "rail": 2, "index": 6}[shape])
	bubble.mouse_filter = MOUSE_FILTER_IGNORE
	bubble.visible = false
	b.add_child(bubble)
	_dock_buttons[tab] = {"button": b, "bubble": bubble}
	return b


# --- Tabs -----------------------------------------------------------------------------------------

func toggle_tab(tab: String) -> void:
	if _open_tab == INSIDE.get(tab, tab) and (tab != "inventory" or _drawer.shop_filter == "boxes"): close_tab()
	else: open_tab(tab)

func open_tab(tab: String) -> void:
	var was_open := _open_tab != ""
	# The very first time, what you already have is all that matters.
	if tab == "inventory" or (tab == "shop" and sim.devices.is_empty() and not sim.inventory.is_empty()): _drawer.shop_filter = "boxes"
	elif tab == "leasing": _drawer.look_for = "tenants"
	tab = INSIDE.get(tab, tab)
	_news.erase(tab)
	_open_tab = tab
	_drawer.open(tab)
	if not was_open:
		_slide_drawer(true)
	world.side_shift = view_shift()
	_sync_dock()

func close_tab() -> void:
	# Clear the tab first: deselecting calls back into this function.
	var was_open := _open_tab
	_open_tab = ""
	if was_open == "inspect":
		world.select("", 0)
	_drawer.tab = ""
	_slide_drawer(false)
	world.side_shift = 0.0
	_sync_dock()

## How far the room moves aside for the open panel.
func view_shift() -> float:
	return drawer_side if _open_tab != "" else 0.0

func _slide_drawer(show_it: bool) -> void:
	if _drawer_tween:
		_drawer_tween.kill()
	if show_it and not _drawer.visible:
		_drawer.modulate.a = 0.0
		_drawer.offset_transform_position.x = 36.0 * drawer_side
	_drawer.visible = true
	_drawer_tween = _drawer.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(_drawer, "modulate:a", 1.0 if show_it else 0.0, 0.16)
	_drawer_tween.tween_property(_drawer, "offset_transform_position:x", 0.0 if show_it else 36.0 * drawer_side, 0.2)
	if not show_it:
		_drawer_tween.chain().tween_callback(_drawer.hide)

## Keys that belong to the interface. Speed, menu and style keys are handled in main.gd.
func shortcut(code: Key) -> void:
	if card.is_open():
		return
	var tab: Variant = KEYS.find_key(code)
	if code >= KEY_1 and code < KEY_1 + DOCK.size():
		tab = DOCK[code - KEY_1][0]
		if tab != "shop" and not sim.opened.has(tab): return
	if tab == "map":
		map_requested.emit("")
		return
	if tab != null:
		toggle_tab(tab)
		return
	match code:
		KEY_F: world.focus_selection()
		KEY_X, KEY_DELETE: _put_away_selection()

func _put_away_selection() -> void:
	var sel: Dictionary = world.selection
	if sel.kind == "device":
		sim.unmount(sel.uid)
	elif sel.kind == "art":
		sim.take_down(sel.uid)
	elif sel.kind == "fixture":
		sim.builtin.put_away(world.builtin.list[sel.uid].id)
	elif sel.kind == "furniture":
		# One key press must not take a full rack offline.
		var f := sim.find_furniture(sel.uid)
		var now := Time.get_ticks_msec()
		if f.slots.count(0) < f.slots.size() and (_confirm_away.uid != sel.uid or now - _confirm_away.at > 4000):
			_confirm_away = {"uid": sel.uid, "at": now}
			toast("Press again to put away the %s and everything on it." % Content.item(f.type).name)
		else:
			sim.store_furniture(sel.uid)

func _press(tab: String) -> void:
	if tab == "map": map_requested.emit("")
	else: toggle_tab(tab)

func tab_open() -> bool:
	return _open_tab != ""

func _sync_dock() -> void:
	_camera_box.visible = _open_tab == "" or drawer_side < 0.0
	for tab in _dock_buttons:
		_dock_buttons[tab].button.set_pressed_no_signal(tab == _open_tab)

func _on_selected(kind: String, _uid: int) -> void:
	if kind != "":
		UiKit._pressed()       # A click on a thing sounds like one on a button.
		open_tab("inspect")
	elif _open_tab == "inspect":
		close_tab()

func _on_cat(at: Vector2) -> void:
	sim.stats.pets = sim.stats.get("pets", 0) + 1
	var heart := k.icon("heart", 26, "bad")
	heart.position = at - Vector2(13, 20)
	_badge_layer.add_child(heart)
	var t := heart.create_tween().set_parallel()
	t.tween_property(heart, "position:y", heart.position.y - 46.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(heart, "modulate:a", 0.0, 0.5).set_delay(0.6)
	t.chain().tween_callback(heart.queue_free)

func _on_placement(type: String) -> void:
	_place_bar.visible = type != ""
	if type != "":
		if world.mode == "move":
			_place_text.text = world.held_name() + ("" if world.holds_wall_thing() else "     R rotate")
		else:
			var item: Dictionary = Content.item(type)
			_place_text.text = item.name + ("     R rotate" if Content.is_furniture(type) else "")
			# One thing at a time: the first goals teach placing, buying several comes later.
			if sim.goal_index > 5 and not item.get("one", false) and not item.get("unique", false):
				_place_text.text += "     Shift another, $%s" % Sim.commas(item.price)
			if sim.inventory.get(type, 0) > 1 and Content.hardware().has(type):
				_place_text.text += "     Enter all %d" % sim.inventory[type]

## Buys something and puts it into the hand. Things of which there is only one come from the gallery.
func buy(type: String, count := 1) -> void:
	if sim.buy_unique(type) if sim.gallery.has(type) else sim.buy(type, count):
		world.start_placement(type)


## Sells at once, and offers to take it back.
func sell(type: String, count: int) -> void:
	var paid := sim.sell(type, count)
	if paid > 0.0:
		toast("Sold %s%s for $%s" % ["" if count == 1 else "%d x " % count, Content.item(type).name, Sim.commas(paid)], "good", "Undo", func(): sim.undo_sale())


# --- Live numbers ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null or k == null or not visible:
		return
	_money_shown = lerpf(_money_shown, sim.money, 1.0 - exp(-delta * 8.0))
	if absf(_money_shown - sim.money) < 0.6:
		_money_shown = sim.money
	_money.text = ("-$" if _money_shown <= -1.0 else "$") + Sim.commas(floorf(absf(_money_shown)))
	_watch_money()
	# Never rebuild in the middle of a click, or the click would be lost.
	if not sim.staff.is_empty() and not sim.incidents.is_empty() and _hands() != _hands_shown: _alerts_dirty = true
	if _alerts_dirty and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_rebuild_alerts()
	_tick += delta
	if _tick > 0.2:
		_tick = 0.0
		_refresh_numbers()
	_update_badges()

## Shows sudden changes, like a purchase or a finished gig. Steady income only moves the number.
func _watch_money() -> void:
	var change := sim.money - _money_last
	_money_last = sim.money
	if absf(change) < 1.0 or absf(change) < absf(sim.income().net) * 0.04 + 0.5:
		return
	var color := k.c("good" if change > 0.0 else "bad")
	_change.text = ("+$" if change > 0.0 else "-$") + Sim.commas(absf(change))
	_change.add_theme_color_override("font_color", color)
	_change.modulate.a = 1.0
	_money.add_theme_color_override("font_color", color)
	var t := _change.create_tween()
	t.tween_interval(0.9)
	t.tween_callback(_money.add_theme_color_override.bind("font_color", k.c("text")))
	t.tween_property(_change, "modulate:a", 0.0, 0.5)

static func _watts(used: float, most: float, compact: bool) -> String:
	if not compact:
		return Drawer.share_text(used, most, "W")
	return "%.1f/%.1fkW" % [used / 1000.0, most / 1000.0]

func _refresh_numbers() -> void:
	_fit_alerts()
	var i := sim.income()
	_net.text = "%s$%s per day" % ["+" if i.net >= 0.0 else "-", Sim.commas(absf(i.net))]
	_net.add_theme_color_override("font_color", k.c("good" if i.net >= 0.0 else "bad"))
	_why_text.text = sim.slowdown()
	_why.visible = _why_text.text != ""
	var season := sim.season()
	if season.id != _season_id:
		_season_id = season.id
		_season.texture = load("res://assets/icons/%s.svg" % season.icon)
		_season.tooltip_text = "%s. %s" % [season.name, season.text]
	_clock.text = "Day %d   %02d:00" % [sim.day(), int(sim.hours) % 24]
	var cap := sim.capacity()
	var dem := sim.demand()
	for key in ["cores", "tb", "gpu", "mbps"]:
		var whole: bool = key in ["cores", "gpu"]     # Nobody owns half a core, even when it runs hot.
		_meters[key].value.text = Drawer.share_text(roundf(dem[key]) if whole else dem[key], roundf(cap[key]) if whole else cap[key], {"cores": "", "tb": "TB", "gpu": "", "mbps": "Mbps"}[key], _meters[key].compact)
		_meters[key].bar.put(dem[key], cap[key])
	_meters.gpu.box.visible = cap.gpu > 0.0 or dem.gpu > 0.0
	_meters.power.value.text = _watts(sim.power_used(), sim.power_max(), _meters.power.compact)
	_meters.power.bar.put(sim.power_used(), sim.power_max())
	_meters.heat.value.text = _watts(sim.heat(), sim.cooling(), _meters.heat.compact)
	_meters.heat.bar.put(sim.heat(), sim.cooling())
	_meters.rep.value.text = str(int(sim.reputation))
	_meters.rep.bar.put(sim.reputation, 100.0)
	for m in _meters.values():
		if m.bar.is_over() != m.bad:
			m.bad = not m.bad
			k.mark(m.value, m.icon, m.icon_name, m.bad)
	_job_box.visible = not sim.jobs.is_empty()
	if not sim.jobs.is_empty():
		var j: Dictionary = sim.jobs[0]
		_job_text.text = "%s, %dh left%s" % [j.label, ceili(j.left), "" if sim.jobs.size() == 1 else "  (+%d)" % (sim.jobs.size() - 1)]
		_job_bar.put(j.total - j.left, j.total)
	_look_for_news()
	_refresh_buffs()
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

## Draws every panel once where nobody sees it. After that they open without a hitch.
func warm() -> void:
	for tab in ["shop", "services", "offers", "upgrades", "finance", "awards"]:
		if _open_tab != "" or world.selection.uid != 0: return
		_drawer.visible = true
		_drawer.modulate.a = 0.01
		_drawer.open(tab)
		await get_tree().process_frame
	if _open_tab != "": return
	_drawer.tab = ""
	_drawer.hide()

## The map was opened, so there is nothing new on it anymore.
func map_seen() -> void:
	_news.erase("map")
	_look_for_news()

## A dot on a button means: something new since you last looked. No numbers, they only nag.
func _look_for_news() -> void:
	var newest := 0
	for o in sim.gig_offers + sim.lease_offers: newest = maxi(newest, o.uid)
	if _open_tab == "offers" or _offers_seen == 0: _offers_seen = maxi(newest, 1)
	elif newest > _offers_seen:
		_offers_seen = newest
		_news["offers"] = true
	for tab in _dock_buttons:
		var choice := false      # A level that waits for a decision.
		if tab == "services": choice = ["hosting", "storage", "ai"].any(func(p): return sim.open_specialty(p) > 0)
		elif tab == "offers": choice = sim.open_specialty("leasing") > 0
		_dock_buttons[tab].bubble.visible = tab != _open_tab and (choice or _news.has(tab))
	for id in ["tb", "mbps", "heat", "rep"]: _meters[id].box.visible = sim.opened.has("m:" + id)

## A new button drops in, and the character says what it is for.
func _on_step(id: String) -> void:
	if k == null: return
	var tab := "offers" if id == "tenants" else id
	if _dock_buttons.has(tab):
		_news[tab] = true
		var b: Button = _dock_buttons[tab].button
		if not b.visible:
			b.visible = true
			b.pivot_offset = b.custom_minimum_size / 2.0
			b.scale = Vector2.ONE * 0.2
			b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var text: String = Content.table("steps")[id].get("text", "")
	if text != "" and sim.world.get("guide", true): guide.say(text)

func _update_goal() -> void:
	var g := sim.current_goal()
	_goal_box.visible = sim.incidents.size() < 3
	_goal_text.text = g.text
	_goal_hint.text = g.without if g.has("needs") and sim.owned(g.needs) == 0 else g.hint
	_goal_hint.visible = _goal_hint.text != ""
	_goal_quiet.visible = guide != null and guide.on()
	# A goal that is one single thing needs no bar.
	var far := sim.goal_progress()
	_goal_bar.get_parent().visible = far[1] > 1.0
	_goal_bar.put(far[0], far[1])
	var dollars: bool = g.stat in ["net_day", "room"] or (far[1] != g.goal and g.get("guide", "").begins_with("buy:"))
	_goal_count.text = ("$%s of $%s" if dollars else "%s of %s") % [Sim.commas(floorf(far[0])), Sim.commas(far[1])]

func set_speed(value: int) -> void:
	speed = value
	for i in _speed_buttons.size():
		var b: Button = _speed_buttons[i]
		var on := i == value
		b.add_theme_color_override("font_color", k.c("accent" if on else "muted"))
		b.add_theme_color_override("icon_normal_color", k.c("accent" if on else "muted"))


# --- Problems -------------------------------------------------------------------------------------

## When it needs you, there is a card and a sound. A word when it is big and the team has it. Nothing when it is one of many.
func _on_incident(i: Dictionary) -> void:
	_alerts_dirty = true
	if sim.team_copes() and Content.incidents()[i.type].effect in ["power", "network", "slow", "cooling"]: toast("%s. Your team is on it." % i.name)

func _hands() -> String:
	return ",".join(sim.incidents.filter(func(i): return sim.in_good_hands(i.uid)).map(func(i): return str(i.uid)))

func _rebuild_alerts() -> void:
	_alerts_dirty = false
	_hands_shown = _hands()
	for child in _alerts.get_children():
		_alerts.remove_child(child)
		child.queue_free()
	var mine := sim.incidents.filter(func(i): return not sim.in_good_hands(i.uid))
	var theirs := sim.incidents.filter(func(i): return sim.in_good_hands(i.uid))
	for i in mine:
		_alerts.add_child(incident_card(i, k, sim.incidents.size() > 1))
	if not theirs.is_empty(): _alerts.add_child(_team_card(theirs))
	_goal_box.visible = mine.size() < 3
	_update_badge_set()
	_fit_alerts()

## The column of problems never runs off the screen. It scrolls if it has to.
func _fit_alerts() -> void:
	var want := _alerts.get_combined_minimum_size().y
	var room := size.y - _alert_scroll.global_position.y - _alert_floor
	_alert_scroll.custom_minimum_size.y = maxf(0.0, minf(want, room))
	_alert_scroll.clip_contents = want > room     # Clipping would also cut off the shadows.
	_alert_scroll.visible = want > 0.0

## Everything the employees are working on, one line each.
func _team_card(list: Array) -> PanelContainer:
	var p := k.panel("panel", 11)
	var v := k.col(5)
	p.add_child(v)
	var head := k.row(7)
	v.add_child(head)
	head.add_child(k.icon("wrench", 16, "muted"))
	head.add_child(k.label("Your team is on it", -1, "muted", true))
	for i in list:
		var row := k.row(7)
		row.tooltip_text = i.text
		row.mouse_filter = MOUSE_FILTER_PASS
		v.add_child(row)
		var what := k.col(2)
		what.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(what)
		var name := k.label(i.name, -2, "text")
		name.clip_text = true
		what.add_child(name)
		var bar := k.bar("good", 4)
		bar.warn_at = 9.0
		what.add_child(bar)
		var pay := k.button("$" + Sim.commas(i.cost), func(): sim.pay_fix(i.uid), "ghost", "", "Pay, and it is fixed right away")
		pay.custom_minimum_size = Vector2(58, 24)
		pay.add_theme_font_size_override("font_size", int(k.s.size) - 3)
		row.add_child(pay)
		var timer := Timer.new()
		timer.wait_time = 0.2
		timer.autostart = true
		p.add_child(timer)
		var update := func():
			var work := sim.staff_jobs.filter(func(j): return j.ref == i.uid)
			bar.put(0.0 if work.is_empty() else 1.0 - work[0].left / work[0].total, 1.0)
			pay.disabled = sim.money < i.cost
		timer.timeout.connect(update)
		update.call()
	return p

## short leaves out what it does to the lab. The whole story is always in the tooltip.
func incident_card(i: Dictionary, kit: UiKit, short := false) -> PanelContainer:
	var p := kit.panel("alert", 11)
	p.tooltip_text = i.text
	p.mouse_filter = MOUSE_FILTER_PASS
	var v := kit.col(5)
	p.add_child(v)
	var head := kit.row(7)
	v.add_child(head)
	head.add_child(kit.icon("triangle-alert", 18, "bad"))
	head.add_child(kit.label(i.name, 0, "bad", true))
	if not short:
		v.add_child(kit.label(i.get("short", i.text), -3, "text", false, true))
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
	var update := func():
		var queued := sim.jobs.any(func(j): return j.kind == "fix" and j.ref == i.uid)
		diy.disabled = queued
		if queued: diy.text = "Working on it"
		elif sim.staff_on(i.uid): diy.text = "Help is on it"
		pay.disabled = sim.money < i.cost
		pay.tooltip_text = "Fixed right away" if not pay.disabled else too_expensive(i.cost)
	timer.timeout.connect(update)
	update.call()
	return p

func too_expensive(price: float) -> String:
	return "You need $%s more" % Sim.commas(ceilf(price - sim.money))

func _update_badge_set() -> void:
	for uid in _badges:
		_badges[uid].queue_free()
	_badges.clear()
	for i in sim.incidents:
		if Content.incidents()[i.type].effect != "device":
			continue
		var b := k.button("", func(): world.select("device", i.target), "normal" if sim.in_good_hands(i.uid) else "danger", "wrench" if sim.in_good_hands(i.uid) else "triangle-alert", i.name)
		b.custom_minimum_size = Vector2(34, 34)
		b.size = Vector2(34, 34)
		_badge_layer.add_child(b)
		_badges[i.target] = b

func _update_badges() -> void:
	var bob := sin(Time.get_ticks_msec() * 0.005) * 4.0
	for uid in _badges:
		var at: Vector2 = world.screen_pos(uid)
		_badges[uid].visible = at.x >= 0.0
		# The cat sits where the badge would be.
		_badges[uid].position = at - Vector2(17, (46 if sim.device_incident(uid).get("type", "") != "cat" else 92) + bob)


# --- Messages -------------------------------------------------------------------------------------

## action and what add a button, like Undo. Those messages stay longer.
func toast(text: String, kind := "info", action := "", what := Callable()) -> void:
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
	if action != "":
		p.mouse_filter = MOUSE_FILTER_STOP
		r.add_child(k.button(action, func(): what.call(); p.queue_free(), "accent"))
	_toasts.add_child(p)
	while _toasts.get_child_count() > 2:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.15)
	t.tween_interval(3.2 if action == "" else 7.0)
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
	for o in Looks.rewards(a.id): v.add_child(k.label("New in your wardrobe: %s" % o.name, -2, "accent", true))
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.25)
	t.tween_interval(4.0 if Looks.rewards(a.id).is_empty() else 5.5)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)

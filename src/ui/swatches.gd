extends RefCounted
## Dots for the color and the light of the selected rack or desk. While the mouse is over a dot, the thing wears it.

const Sim := preload("res://src/core/sim.gd")
const Colors := preload("res://src/core/colors.gd")
const Dress := preload("res://src/world/dress.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const DOT := 27

static func build(drawer: Control, f: Dictionary) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	if drawer.pending.get("uid", f.uid) != f.uid or drawer.pending.get("id", "?") == f.get(drawer.pending.get("part", ""), ""): drawer.pending = {}
	var dots := {}
	for part in Colors.PARTS:
		if not Colors.fits(f.type, part): continue
		var card: Control = drawer._card()
		var head: Control = k.row(6)
		card.add_child(head)
		head.add_child(k.label("Color" if part == "paint" else "Light", -1, "text", true))
		head.add_child(k.gap())
		var usual := "$" + Sim.commas(Colors.price(f.type, part, Colors.all(part).keys()[0]))
		var cost: Label = k.label(usual, -1, "muted")
		cost.set_meta("usual", usual)
		head.custom_minimum_size.y = 36
		head.add_child(cost)
		if drawer.pending.get("part", "") == part:
			cost.visible = false
			var price: float = Colors.price(f.type, part, drawer.pending.id)
			var no: Button = k.button("", func(): drawer.pending = {}; drawer.rebuild(), "ghost", "x", "Leave it")
			var yes: Button = k.button("Buy  $" + Sim.commas(price), func(): _pay(drawer, f), "accent")
			drawer._afford(yes, price)
			drawer.marks["paint:no"] = no
			drawer.marks["paint:yes"] = yes
			head.add_child(no)
			head.add_child(yes)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 6)
		card.add_child(flow)
		for id in [""] + Colors.all(part).keys():
			if not sim.colors.unlocked(part, id): continue
			var b := _dot(drawer, f, part, id)
			flow.add_child(b)
			dots[b] = [part, id, cost]
			drawer.marks["%s:%s" % [part, id]] = b
	if dots.is_empty(): return
	if not sim.colors.others(f).is_empty():
		var sum: float = sim.colors.price_for_others(f)
		var words := "Same for all %d" % sim.owned_placed(f.type)
		var apply := func(): sim.colors.match_others(f.uid)
		var same: Button = k.button(words, apply, "ghost", "paintbrush") if sum <= 0.0 else drawer._twice("%s  $%s" % [words, Sim.commas(sum)], "same:%d" % f.uid, apply, "", "paintbrush")
		drawer._afford(same, sum)
		drawer.marks["paint:all"] = same
		drawer.body.add_child(same)
	var world: Control = drawer.hud.world
	drawer._live.append(func():
		var at: Control = drawer.get_viewport().gui_get_hovered_control()
		for b in dots:
			var here: bool = at == b
			var its: Label = dots[b][2]
			if here:
				var price: float = Colors.price(f.type, dots[b][0], dots[b][1])
				its.text = "" if f.get(dots[b][0], "") == dots[b][1] else ("Free" if price == 0.0 else "$" + Sim.commas(price))
				its.add_theme_color_override("font_color", k.c("bad" if price > sim.money else "text"))
				for other in dots.values():
					if other[2] != its: _usual(k, other[2])
				world.try_on(dots[b][0], dots[b][1], f.uid)
				return
		for other in dots.values(): _usual(k, other[2])
		# What is picked stays on until it is paid for or left.
		if not drawer.pending.is_empty(): world.try_on(drawer.pending.part, drawer.pending.id, f.uid)
		else: world.stop_trying())

## What most of them cost.
static func _usual(k: RefCounted, cost: Label) -> void:
	cost.text = cost.get_meta("usual")
	cost.add_theme_color_override("font_color", k.c("muted"))

static func _dot(drawer: Control, f: Dictionary, part: String, id: String) -> Button:
	var info: Dictionary = Colors.all(part).get(id, {"name": "Original" if part == "paint" else "Off"})
	if id == "" and part == "paint": info.color = Dress.color_of(drawer.hud.world.kit, f.type).to_html(false)
	var worn: String = drawer.pending.id if drawer.pending.get("part", "") == part else f.get(part, "")
	return dot(drawer.k, info, worn == id, func():
		if id != f.get(part, "") and Colors.price(f.type, part, id) > 0.0: drawer.pending = {"uid": f.uid, "part": part, "id": id}
		else:
			drawer.pending = {}
			drawer.hud.sim.colors.put(f.uid, part, id)
		drawer.rebuild())

static func _pay(drawer: Control, f: Dictionary) -> void:
	var want: Dictionary = drawer.pending
	drawer.pending = {}
	drawer.hud.sim.colors.put(f.uid, want.part, want.id)
	drawer.rebuild()

## A round button in one color. Without a color it shows a cross.
static func dot(k: RefCounted, info: Dictionary, on: bool, action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(DOT, DOT)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = info.name
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(UiKit._pressed)
	b.pressed.connect(action)
	var color: Color = Color(info.color) if info.has("color") else k.c("panel")
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color if state != "hover" else color.lightened(0.12)
		s.set_corner_radius_all(DOT)
		s.set_border_width_all(3 if on else 1)
		s.border_color = k.c("text") if on else Color(k.c("text"), 0.25)
		s.set_expand_margin_all(1.0 if on else (0.0 if state == "hover" else -2.0))
		s.anti_aliasing_size = 0.8
		b.add_theme_stylebox_override(state, s)
	if not info.has("color"):
		var none: TextureRect = k.icon("x", 14, "muted")
		none.position = Vector2.ONE * (DOT - 14) / 2.0
		b.add_child(none)
	if info.get("rainbow", false):
		# All colors at once do not fit into one box of color.
		b.draw.connect(func():
			var r := DOT / 2.0 - (1.0 if not on else 2.0)
			for i in 24: b.draw_arc(Vector2.ONE * DOT / 2.0, r / 2.0, i * TAU / 24.0, (i + 1.4) * TAU / 24.0, 4, Color.from_hsv(i / 24.0, 0.62, 1.0), r, true))
	return b

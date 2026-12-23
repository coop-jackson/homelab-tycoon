extends RefCounted
## Two shelves of the decor shop: walls and floors. A look is held up against the room while the mouse is over its card.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const Surfaces := preload("res://src/core/surfaces.gd")
const Rooms := preload("res://src/world/rooms.gd")
const FLAT := preload("res://shaders/room_flat.gdshader")
const HEIGHT := 108.0
const VIEW := {"wall": Vector3(0.0, 0.42, 1.6), "floor": Vector3(0.0, 0.0, 1.7)}      ## the part of the room on a card: left, low, width in meters

static func build(drawer: Control, part: String) -> void:
	var sim: Sim = drawer.hud.sim
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	drawer.body.add_child(grid)
	var ids: Array = Surfaces.all(part).keys()
	ids.sort_custom(func(a, b): return Surfaces.info(a).price < Surfaces.info(b).price)
	var cards := {}
	for id in [""] + ids: cards[id] = _card(drawer, grid, part, id)
	var world: Control = drawer.hud.world
	drawer._live.append(func():
		var at: Control = drawer.get_viewport().gui_get_hovered_control()
		var mouse: Vector2 = drawer.get_viewport().get_mouse_position()
		# After the page was built again nothing is hovered until the mouse moves. Then its place counts.
		var still: bool = at == null and drawer.scroll.get_global_rect().has_point(mouse)
		for id in cards:
			if (at and (at == cards[id] or cards[id].is_ancestor_of(at))) or (still and cards[id].get_global_rect().has_point(mouse)):
				world.try_on(part, id)
				return
		world.stop_trying())

## One look. "" is the one the room came with.
static func _card(drawer: Control, grid: Control, part: String, id: String) -> Control:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var info := Surfaces.info(id)
	var p: Control = k.panel("panel2", 10, 10)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = 150
	p.tooltip_text = info.get("blurb", "")
	grid.add_child(p)
	var v: Control = k.col(4)
	p.add_child(v)
	v.add_child(swatch(drawer, part, id))
	var name: Label = k.label(info.get("name", "Original"), -1, "text", true, true)
	name.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(name)
	var bottom: Control = k.row(6)
	bottom.custom_minimum_size.y = 36
	v.add_child(bottom)
	if info.has("comfort"): bottom.add_child(k.chip("heart", "+%d" % info.comfort, "muted", "Comfort"))
	bottom.add_child(k.gap())
	if sim.painter.used(part) == id: bottom.add_child(k.chip("check", "In use", "good"))
	elif id == "" or sim.painter.owns(id):
		var use: Button = k.button("Use", func(): if id == "": sim.painter.restore(part) else: sim.painter.use(id))
		for state in ["normal", "hover", "pressed"]: (use.get_theme_stylebox(state) as StyleBoxFlat).bg_color = k.c("panel").lightened(0.06 if state == "hover" else 0.0)
		drawer.marks["use:" + (part if id == "" else id)] = use
		bottom.add_child(use)
	elif not sim.painter.unlocked(id): bottom.add_child(k.chip("lock", Content.rooms()[int(info.tier) - 1].name.trim_prefix("The ").capitalize()))
	else:
		var b: Button = k.button("$" + Sim.commas(info.price), func(): sim.painter.buy(id), "accent")
		drawer._afford(b, info.price)
		drawer.marks["buy:" + id] = b
		bottom.add_child(b)
	return p

## A piece of the wall or the floor, as wide as the card.
static func swatch(drawer: Control, part: String, id: String) -> Control:
	var m := ShaderMaterial.new()
	m.shader = FLAT
	Rooms.dress(m, drawer.hud.world.kit, drawer.hud.sim.room_data().id, part, id)
	m.set_shader_parameter("is_floor", part == "floor")
	m.set_shader_parameter("view", VIEW[part])
	m.set_shader_parameter("corner", 7.0 if drawer.k.s.radius > 0 else 0.0)
	var r := ColorRect.new()
	r.custom_minimum_size.y = HEIGHT
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = m
	r.resized.connect(func(): m.set_shader_parameter("card", r.size))
	return r

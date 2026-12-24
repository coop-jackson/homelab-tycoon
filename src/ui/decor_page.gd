extends RefCounted
## The decor section of the shop: furniture, paintings, rugs, walls, floors, and a gallery with things of which there is only one.
## Everything is shown as large pictures, because looks are all that counts here. Stories wait in the tooltips.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const Makers := preload("res://src/core/makers.gd")
const Album := preload("res://src/core/album.gd")
const Pieces := preload("res://src/world/pieces.gd")
const Swatches := preload("res://src/ui/swatches.gd")
const SurfacePage := preload("res://src/ui/surface_page.gd")
const FULL := "No free floor space"
const FLAT := preload("res://shaders/art_flat.gdshader")
const PARTS := {"furniture": "Furniture", "paintings": "Art", "rugs": "Rugs", "walls": "Walls", "floors": "Floors", "unique": "Unique"}

static func build(drawer: Control) -> void:
	var k: RefCounted = drawer.k
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 1)
	drawer.body.add_child(tabs)
	for id in PARTS:
		var b: Button = k.button(PARTS[id], func(): drawer.decor_filter = id; drawer.scroll.scroll_vertical = 0; drawer.rebuild(), "accent" if id == drawer.decor_filter else "ghost")
		drawer._slim(b)
		drawer.marks["decor:" + id] = b
		tabs.add_child(b)
	if drawer.decor_filter in ["walls", "floors"]:
		SurfacePage.build(drawer, drawer.decor_filter.trim_suffix("s"))
		return
	var sim: Sim = drawer.hud.sim
	var types := []
	match drawer.decor_filter:
		"paintings":
			_neon(drawer)
			types = Makers.data().collection.map(func(c): return "art:" + c.id)
		"unique":
			_gallery_head(drawer)
			types = sim.gallery
		_: types = Content.decor().keys().filter(func(t): return Sim.is_flat(t) == (drawer.decor_filter == "rugs"))
	# What the room allows comes first, then by price.
	var open: Array = types.filter(func(t): return sim.item_unlocked(t))
	if drawer.decor_filter != "unique": open.sort_custom(func(a, b): return Content.item(a).price < Content.item(b).price)
	# One word about a full room is enough.
	var full: bool = not open.is_empty() and drawer.decor_filter in ["furniture", "rugs"] and open.all(func(t): return sim.place_problem(t) in [FULL, "One is plenty"])
	if full: drawer.body.add_child(drawer._warning(FULL))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	drawer.body.add_child(grid)
	for type in open + types.filter(func(t): return not open.has(t)): _cell(drawer, grid, type, full)

## A neon sign with your own words. What is typed already has its color.
static func _neon(drawer: Control) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var plan: Dictionary = drawer.neon
	var tones: Dictionary = Swatches.Colors.all("strip")
	var card: Control = drawer._card()
	var edit: LineEdit = k.line_edit(plan.words)
	edit.placeholder_text = str(sim.world.name).left(int(Makers.data().neon.most))
	edit.max_length = int(Makers.data().neon.most)
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "focus"]: (edit.get_theme_stylebox(state) as StyleBoxFlat).bg_color = Color("#1d2030")
	var tint := func():
		var tone := Color(tones[plan.color].color)
		edit.add_theme_color_override("font_color", tone.lightened(0.2))
		edit.add_theme_color_override("caret_color", tone)
		edit.add_theme_color_override("font_placeholder_color", Color(tone, 0.55))
	tint.call()
	card.add_child(edit)
	var bottom: Control = k.row(4)
	card.add_child(bottom)
	for id in tones:
		if sim.colors.unlocked("strip", id): bottom.add_child(Swatches.dot(k, tones[id], plan.color == id, func(): plan.color = id; drawer.rebuild()))
	bottom.add_child(k.gap())
	var order := func():
		var words: String = edit.text if edit.text.strip_edges() != "" else edit.placeholder_text
		if sim.money < Makers.data().neon.price: return
		drawer.get_viewport().gui_release_focus()
		plan.words = ""
		drawer.hud.buy(Makers.neon(words, plan.color))
	var b: Button = k.button("$" + Sim.commas(Makers.data().neon.price), order, "accent")
	drawer._afford(b, Makers.data().neon.price)
	drawer.marks["neon"] = b
	drawer.marks["neon words"] = edit
	bottom.add_child(b)
	edit.text_changed.connect(func(t: String): plan.words = t)
	edit.text_submitted.connect(func(_t): order.call())
	# The page may be built again while somebody is typing.
	edit.focus_entered.connect(func(): plan.typing = true)
	edit.focus_exited.connect(func(): if edit.is_inside_tree(): plan.typing = false)
	if plan.typing:
		edit.grab_focus.call_deferred()
		edit.caret_column = plan.words.length()

## When the next things arrive, and a way to see others right now.
static func _gallery_head(drawer: Control) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var r: Control = k.row(8)
	drawer.body.add_child(r)
	var left: Control = k.chip("clock", "", "muted", "What nobody buys is gone for good.")
	var shown := str(sim.gallery)
	drawer._live.append(func():
		var days := sim.gallery_days_left()
		(left.get_child(1) as Label).text = "New in %d day%s" % [days, "" if days == 1 else "s"]
		if str(sim.gallery) != shown: drawer.mark_dirty())
	r.add_child(left)
	r.add_child(k.gap())
	var b: Button = k.button("Show others  $" + Sim.commas(sim.gallery_fee()), func(): if sim.ask_gallery(): drawer.mark_dirty(), "normal", "rotate-cw")
	drawer._afford(b, sim.gallery_fee())
	drawer.marks["gallery"] = b
	r.add_child(b)

static func _cell(drawer: Control, grid: Control, type: String, full: bool) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var item := Content.item(type)
	var p: Control = k.panel("panel2", 10, 10)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = 150
	p.tooltip_text = item.blurb if item.get("one", false) or not item.has("by") else "%s. %s" % [item.by, item.blurb]
	grid.add_child(p)
	var v: Control = k.col(4)
	p.add_child(v)
	var wall := CenterContainer.new()
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall.custom_minimum_size.y = 118
	wall.add_child(picture(drawer, type, Vector2(142, 112)) if Content.is_art(type) else drawer._thumb(type, 116))
	v.add_child(wall)
	var name: Label = k.label(item.name, -1, "text", true, true)
	name.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(name)
	if item.get("rank", 0) > 0: v.add_child(k.chip("star", Makers.data().ranks[item.rank].name, "accent"))
	var bottom: Control = k.row(6)
	v.add_child(bottom)
	bottom.add_child(k.chip("heart", "+%d" % item.get("comfort", 0), "muted", "Comfort"))
	bottom.add_child(k.gap())
	if not sim.item_unlocked(type):
		bottom.add_child(k.chip("lock", Content.rooms()[int(item.tier) - 1].name.trim_prefix("The ").capitalize()))
		return
	var problem := sim.place_problem(type)
	if problem == "One is plenty":
		bottom.add_child(k.chip("check", "Yours", "good"))
		return
	var b: Button = k.button("$" + Sim.commas(item.price), func(): drawer.hud.buy(type), "accent")
	drawer._afford(b, item.price)
	drawer.marks["buy:" + type] = b
	bottom.add_child(b)
	if problem != "" and not (full and problem == FULL): v.add_child(k.label(problem, -3, "bad", false, true))

## A painting in its frame, as large as fits. Small ones look a little smaller than large ones.
static func picture(drawer: Control, type: String, most: Vector2) -> Control:
	var a := Content.item(type)
	var kit: RefCounted = drawer.hud.world.kit
	var real := Vector2(a.w, a.h)
	if a.has("neon"):
		var sign: PanelContainer = drawer.k.panel("panel2", 10, 8)
		(sign.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color("#1d2030")
		sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var words: Label = drawer.k.label(a.words, 0 if most.x > 160 else -2, "text", true)
		words.add_theme_font_size_override("font_size", int(clampf(most.x * 1.3 / maxf(a.words.length(), 3.0), 7.0, 30.0)))
		words.add_theme_color_override("font_color", Color(Swatches.Colors.all("strip").get(a.neon, {"color": "#ffffff"}).color).lightened(0.2))
		sign.add_child(words)
		return sign
	var px := minf(most.x / real.x, most.y / real.y) * clampf(sqrt(maxf(real.x, real.y) / 1.25), 0.72, 1.0)
	var rim: float = roundf(maxf([0.03, 0.05, 0.075, 0.035, 0.0][a.frame] * px, 0.0 if a.frame == 4 else 3.0))
	var frame := ColorRect.new()
	frame.custom_minimum_size = (real * px).round()
	frame.color = [kit.color("dark"), kit.color("wood"), Color("#c9973a"), kit.color("trim"), Color.TRANSPARENT][a.frame]
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if a.has("photo"):
		var paper := ColorRect.new()
		paper.color = Color("#f7f3ea")
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(rim))
		frame.add_child(paper)
		var shot := TextureRect.new()
		shot.texture = Album.load_picture(Album.open_world, a.photo)
		shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(rim + maxf(2.0, px * 0.05)))
		frame.add_child(shot)
		for part in [paper, shot]: part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return frame
	var art := ColorRect.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(rim))
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(art)
	var m := ShaderMaterial.new()
	m.shader = FLAT
	var inside := frame.custom_minimum_size - Vector2.ONE * rim * 2.0
	for p in [["style", int(a.style)], ["seed", float(a.seed)], ["aspect", inside.x / inside.y], ["pal", Pieces.colors(int(a.pal))], ["mat", 0.09 if a.frame == 3 else 0.0]]: m.set_shader_parameter(p[0], p[1])
	art.material = m
	return frame

extends RefCounted
## Arranges the parts of the HUD for each interface design. The parts themselves are built in hud.gd.

const DOCK_COLORS := ["#f0a867", "#e98c74", "#86ba9f", "#7fb0cd", "#e6c869", "#bb9bca", "#a5ab88"]

static func build(h: Control, design: String) -> void:
	match design:
		"os": _os(h)
		"notebook": _notebook(h)
		"slim": _slim(h)
		_: _cards(h)

static func _column(h: Control, x: float, y: float, width: float, right := false) -> VBoxContainer:
	var v: VBoxContainer = h.k.col(12)
	v.custom_minimum_size.x = width
	if right:
		v.anchor_left = 1.0
		v.anchor_right = 1.0
		v.offset_left = -x - width
		v.offset_right = -x
		v.offset_top = y
	else:
		v.position = Vector2(x, y)
		v.size = Vector2(width, 0)
	h.add_child(v)
	return v

static func _corner(h: Control, part: Control, preset: Control.LayoutPreset, right: float, top: float) -> void:
	part.set_anchors_and_offsets_preset(preset)
	part.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	part.offset_right = -right
	part.offset_left = -right
	part.offset_top = top
	h.add_child(part)

static func _top_center(h: Control, part: Control, top: float) -> void:
	part.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	part.grow_horizontal = Control.GROW_DIRECTION_BOTH
	part.offset_top = top
	h.add_child(part)

static func _bottom_center(h: Control, part: Control, bottom: float) -> void:
	part.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	part.grow_horizontal = Control.GROW_DIRECTION_BOTH
	part.grow_vertical = Control.GROW_DIRECTION_BEGIN
	part.offset_bottom = -bottom
	h.add_child(part)

static func _bottom_right(h: Control, part: Control, right: float, bottom: float) -> void:
	part.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	part.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	part.grow_vertical = Control.GROW_DIRECTION_BEGIN
	part.offset_right = -right
	part.offset_left = -right
	part.offset_bottom = -bottom
	part.offset_top = -bottom
	h.add_child(part)

static func _full_width(h: Control, part: Control, top: bool, height: float) -> void:
	part.anchor_right = 1.0
	part.anchor_top = 0.0 if top else 1.0
	part.anchor_bottom = part.anchor_top
	part.offset_top = 0.0 if top else -height
	part.offset_bottom = height if top else 0.0
	h.add_child(part)

## left, top, right, bottom are distances from the screen edges. One of left and right is the width.
static func _drawer(h: Control, side: float, edge: float, top: float, bottom: float, width := 430.0) -> void:
	var d: Control = h.make_drawer()
	d.anchor_bottom = 1.0
	d.offset_top = top
	d.offset_bottom = -bottom
	if side > 0.0:
		d.anchor_left = 1.0
		d.anchor_right = 1.0
		d.offset_left = -edge - width
		d.offset_right = -edge
	else:
		d.offset_left = edge
		d.offset_right = edge + width
	h.drawer_side = side
	h.add_child(d)


# --- Designs --------------------------------------------------------------------------------------

static func _cards(h: Control) -> void:
	var left := _column(h, 18, 18, 268)
	left.add_child(h.part_cash())
	left.add_child(h.part_meters())
	left.add_child(h.part_buffs())
	left.add_child(h.part_goal())
	left.add_child(h.part_alerts(14))
	_corner(h, h.part_time(), Control.PRESET_TOP_RIGHT, 18, 18)
	_top_center(h, h.part_job(), 18)
	var dock: PanelContainer = h.k.panel("panel", 8)
	_bottom_center(h, dock, 18)
	var r: HBoxContainer = h.k.row(4)
	dock.add_child(r)
	for d in h.DOCK:
		r.add_child(h.dock_button(d, "tile"))
	_bottom_center(h, h.part_messages(), 112)
	_bottom_right(h, h.part_camera(), 18, 18)
	_drawer(h, 1.0, 18, 88, 18)

static func _os(h: Control) -> void:
	var left := _column(h, 18, 18, 274)
	left.add_child(h.part_cash())
	left.add_child(h.part_meters())
	left.add_child(h.part_buffs())
	left.add_child(h.part_goal())
	left.add_child(h.part_alerts(80))
	_top_center(h, h.part_job(), 18)
	var bar: PanelContainer = h.k.panel("panel", 8, 0)
	_full_width(h, bar, false, 62)
	var r: HBoxContainer = h.k.row(5)
	bar.add_child(r)
	var start: Button = h.k.button("Lab", func(): h.menu_requested.emit(), "accent", "house", "Menu (Esc)")
	start.custom_minimum_size = Vector2(92, 46)
	r.add_child(start)
	r.add_child(VSeparator.new())
	for d in h.DOCK:
		r.add_child(h.dock_button(d, "task"))
	r.add_child(h.k.gap())
	r.add_child(h.part_time(false, false))
	_bottom_center(h, h.part_messages(), 82)
	_bottom_right(h, h.part_camera(), 18, 80)
	_drawer(h, 1.0, 18, 18, 80)

static func _notebook(h: Control) -> void:
	var left := _column(h, 22, 24, 272)
	left.add_theme_constant_override("separation", 16)
	left.add_child(h.part_cash())
	left.add_child(h.part_meters())
	left.add_child(h.part_buffs())
	left.add_child(h.part_goal())
	left.add_child(h.part_alerts(14))
	_corner(h, h.part_time(), Control.PRESET_TOP_RIGHT, 22, 20)
	_top_center(h, h.part_job(), 20)
	_drawer(h, 1.0, 82, 92, 20, 440.0)
	# Index tabs stick out of the notebook, and stay at the screen edge when it is closed.
	var tabs: VBoxContainer = h.k.col(5)
	tabs.anchor_left = 1.0
	tabs.anchor_right = 1.0
	tabs.offset_left = -84
	tabs.offset_top = 116
	h.add_child(tabs)
	for i in h.DOCK.size():
		tabs.add_child(h.dock_button(h.DOCK[i], "index", Color(DOCK_COLORS[i])))
	_bottom_center(h, h.part_messages(), 26)
	_bottom_right(h, h.part_camera(), 22, 22)

static func _slim(h: Control) -> void:
	var bar: PanelContainer = h.k.panel("panel", 8, 0)
	_full_width(h, bar, true, 60)
	var r: HBoxContainer = h.k.row(16)
	bar.add_child(r)
	r.add_child(h.part_cash(true))
	r.add_child(VSeparator.new())
	r.add_child(h.part_meters(true))
	r.add_child(h.k.gap())
	r.add_child(h.part_time(false))
	var rail: PanelContainer = h.k.panel("panel", 6)
	rail.position = Vector2(14, 76)
	h.add_child(rail)
	var v: VBoxContainer = h.k.col(4)
	rail.add_child(v)
	for d in h.DOCK:
		v.add_child(h.dock_button(d, "rail"))
	var right := _column(h, 14, 76, 268, true)
	right.add_child(h.part_goal())
	right.add_child(h.part_buffs())
	right.add_child(h.part_alerts(14))
	_top_center(h, h.part_job(), 76)
	_bottom_center(h, h.part_messages(), 22)
	_bottom_right(h, h.part_camera(), 14, 14)
	_drawer(h, -1.0, 86, 76, 14)

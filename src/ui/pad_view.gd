extends Control
## What can be seen of the gamepad: the frame around a button, the pointer in the room, small pictures of the gamepad's
## buttons where they help, and the explanations that the mouse gets as tooltips. gamepad.gd decides, this only draws.

const PadArt := preload("res://src/ui/pad_art.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")

const TIP_AFTER := 700             ## ms on a button until its explanation shows

var pad: Control                   ## gamepad.gd
var k: UiKit
var ring := Rect2()                ## the frame, on its way to the button it belongs to
var _no := 0.0                     ## the frame shakes its head
var _hints := []                   ## small button pictures on the screen: {node, id, part, shift}
var _tick := 0.0
var _tip: PanelContainer
var _tip_label: Label
var _tip_for: Variant = null
var _tip_since := 0
var _bar: Control                  ## what the bar shows while placing, with buttons instead of keys
var _bar_key := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

## A new screen: looks for its buttons right away.
func refresh() -> void:
	_tick = 1.0

## The button does nothing right now.
func refuse() -> void:
	_no = 1.0

func update(delta: float) -> void:
	k = pad.host.menu.k
	_tick += delta
	if _tick > 0.15:
		_tick = 0.0
		_find_hints()
		dress_bar()
	_place_tip()
	_no = move_toward(_no, 0.0, delta * 4.0)
	if pad.ui and pad._alive(pad.spot):
		var glide := 1.0 - exp(-delta * 30.0)
		var goal: Rect2 = pad._rect(pad.spot)
		ring = Rect2(ring.position.lerp(goal.position, glide), ring.size.lerp(goal.size, glide))
	queue_redraw()


# --- Drawing --------------------------------------------------------------------------------------

func _draw() -> void:
	if not pad.on or k == null: return
	if pad.ui:
		if pad._alive(pad.spot): _draw_frame(Rect2(ring.position + Vector2(sin(_no * 24.0) * 6.0 * _no, 0), ring.size), pad.spot.node is BaseButton and pad.spot.node.disabled)
	elif pad._hit != null and is_instance_valid(pad._hit): _draw_frame(pad._hit.get_global_rect(), false)
	elif pad.in_lab() and not (pad.where == "place" and pad.host.world._ghost and pad.host.world._ghost.visible): _draw_pointer()
	for h in _hints:
		if not is_instance_valid(h.node) or not h.node.is_visible_in_tree(): continue
		var r: Rect2 = h.node.get_global_rect()
		PadArt.glyph(self, h.id, r.position + r.size * h.part + h.shift, h.get("high", 19.0), k.bold)

## The frame in the look of the interface design: a soft ring, a window corner, or a line drawn by hand.
func _draw_frame(r: Rect2, off: bool) -> void:
	# Not the accent color: that marks what is picked, and what the guide points at.
	var tone := k.c("text") if not off else k.c("muted")
	if pad.spot.get("site", "") != "" and pad.ui:
		draw_arc(r.get_center(), 13.0, 0.0, TAU, 32, k.c("panel"), 6.0, true)
		draw_arc(r.get_center(), 13.0, 0.0, TAU, 32, tone, 3.0, true)
		return
	r = r.grow(4.0)
	if k.design == "notebook":
		_scribble(r.grow(1.0), k.c("panel"), 7.0, 0.0)
		_scribble(r.grow(1.0), tone, 2.6, 0.0)
		_scribble(r.grow(2.0), Color(tone, 0.6), 1.8, 2.1)
		return
	var corner := 5 if k.design == "os" else 12
	var breath := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0045)
	_box(r.grow(2.0), Color(k.c("panel"), 0.9), corner + 2, 6, 0.0)
	_box(r, tone, corner, 3, 5.0 + 4.0 * breath)

func _box(r: Rect2, tone: Color, corner: int, wide: int, glow: float) -> void:
	var st := StyleBoxFlat.new()
	st.draw_center = false
	st.border_color = tone
	st.set_border_width_all(wide)
	st.set_corner_radius_all(corner)
	if glow > 0.0:
		st.shadow_size = int(glow)
		st.shadow_color = Color(k.c("accent"), 0.3)
	st.draw(get_canvas_item(), r)

## A rounded box as somebody would draw it around a word.
func _scribble(r: Rect2, tone: Color, wide: float, seed_of: float) -> void:
	var line := PackedVector2Array()
	var middle := r.get_center()
	for i in 73:
		var a := TAU * i / 72.0 - 2.2
		var c := Vector2(cos(a), sin(a))
		# A circle pressed into the shape of a box.
		var p := Vector2(signf(c.x) * pow(absf(c.x), 0.28), signf(c.y) * pow(absf(c.y), 0.28)) * r.size * 0.5
		var stray := sin(a * 3.0 + seed_of * 2.0) * 1.3 + sin(a * 7.0 + seed_of) * 0.7
		line.append(middle + p + c * (stray + i * 0.03))
	draw_polyline(line, tone, wide, true)

## A ring with a dot. It opens up over something that can be clicked.
func _draw_pointer() -> void:
	var over: bool = pad.host.world.hovered.uid != 0
	var r := 13.0 if over else 9.0
	draw_arc(pad.at, r, 0.0, TAU, 40, Color(0.08, 0.09, 0.11, 0.55), 5.0, true)
	draw_arc(pad.at, r, 0.0, TAU, 40, Color.WHITE, 2.6, true)
	draw_circle(pad.at, 3.6, Color(0.08, 0.09, 0.11, 0.55), true, -1.0, true)
	draw_circle(pad.at, 2.4, k.c("accent") if over else Color.WHITE, true, -1.0, true)


# --- Small pictures of buttons --------------------------------------------------------------------

## Only where a button of the gamepad does something that nobody would guess.
func _find_hints() -> void:
	_hints = []
	if pad.where == "" or pad.where == "place" or pad.where == "show": return
	var list := []
	for root in pad._roots(): pad._collect(root, list)
	if pad.in_lab(): _hint_panels()
	for t in list:
		if not t.node is Button: continue
		if t.tip == pad.CLOSE: _hints.append({"node": t.node, "id": "B", "part": Vector2(0.5, 0.5), "shift": Vector2.ZERO, "high": 22.0})
		elif t.name in ["Back", "Back to the lab"]: _hint(t.node, "B")
		elif pad.where.begins_with("panel:inspect") and t.name == "Move": _hint(t.node, "Y")
	if pad.where == "card" and pad._alive(pad.spot): _hint(pad.spot.node, "A")
	if pad._sheet_button(): _hint(pad._sheet_button(), "Y")

func _hint(c: Control, id: String) -> void:
	_hints.append({"node": c, "id": id, "part": Vector2(1.0, 0.0), "shift": Vector2(-5.0, 1.0)})

## LB and RB at both ends of the main buttons, LT and RT at the open part of the panel.
func _hint_panels() -> void:
	var tabs := []
	for id in pad.host.hud._dock_buttons:
		if id != "map" and pad.host.hud._dock_buttons[id].button.is_visible_in_tree(): tabs.append(pad.host.hud._dock_buttons[id].button)
	if tabs.is_empty(): return
	var upright: bool = tabs.size() > 1 and tabs[1].global_position.y > tabs[0].global_position.y + 10.0
	if tabs.size() > 1: _hints.append({"node": tabs[0], "id": "LB", "part": Vector2(0.5, 0.0) if upright else Vector2(0.0, 0.0), "shift": Vector2(0, -2) if upright else Vector2(8, 0)})
	_hints.append({"node": tabs[-1], "id": "RB", "part": Vector2(0.5, 1.0) if upright else Vector2(1.0, 0.0), "shift": Vector2(0, 2) if upright else Vector2(-8, 0)})
	var part: Variant = pad.host.hud._drawer.marks.get("filter:" + pad._filter())
	if pad.where.begins_with("panel") and part is Control and is_instance_valid(part):
		_hints.append({"node": part, "id": "LT", "part": Vector2.ZERO, "shift": Vector2(5, -1), "high": 16.0})
		_hints.append({"node": part, "id": "RT", "part": Vector2(1, 0), "shift": Vector2(-5, -1), "high": 16.0})

## The bar while placing names keys. With a gamepad it shows its buttons instead.
func dress_bar() -> void:
	if is_inside_tree(): for n in get_tree().get_nodes_in_group("number_keys"): n.visible = not pad.on
	var box: Control = pad.host.hud._place_bar if is_instance_valid(pad.host.hud) else null
	if not is_instance_valid(box) or k == null: return
	var words: Label = pad.host.hud._place_text
	var key: String = words.text + str(box.get_instance_id()) if pad.on and box.visible else ""
	if key == _bar_key and (key == "" or is_instance_valid(_bar)): return
	_bar_key = key
	if is_instance_valid(_bar): _bar.queue_free()
	_bar = null
	words.visible = key == ""
	if key == "": return
	_bar = k.row(7)
	box.add_child(_bar)
	for part in words.text.split("     "):
		var says: String = part
		for swap in [["R ", ["LB", "RB"]], ["Shift ", ["Y"]], ["Enter ", ["X"]]]:
			if not part.begins_with(swap[0]): continue
			says = part.trim_prefix(swap[0])
			_bar.add_child(_gap())
			for id in swap[1]: _bar.add_child(_button_picture(id))
		_bar.add_child(k.label(says, -1, "on_accent", true))

func _gap() -> Control:
	var g := Control.new()
	g.custom_minimum_size.x = 10
	return g

func _button_picture(id: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(PadArt.width(id, 22.0), 22)
	c.size_flags_vertical = SIZE_SHRINK_CENTER
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(func(): PadArt.glyph(c, id, c.size * 0.5, 21.0, k.bold))
	return c

## The picture of the gamepad for the settings page.
func picture(kit: UiKit) -> Control:
	var p := kit.panel("panel", 26)
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	p.grow_horizontal = GROW_DIRECTION_BEGIN
	p.grow_vertical = GROW_DIRECTION_BOTH
	p.offset_right = -56
	p.offset_left = -56
	var c := Control.new()
	# The settings take the left third. With a large interface there is less room for the rest.
	var big := minf(1.0, (size.x - 660.0) / PadArt.PICTURE.x)
	c.custom_minimum_size = PadArt.PICTURE * big
	c.draw.connect(func(): PadArt.gamepad(c, kit, big))
	p.add_child(c)
	return p


# --- Explanations ---------------------------------------------------------------------------------

## What the mouse would show as a tooltip. It stands next to the panel and covers no buttons.
func _place_tip() -> void:
	var c: Variant = null
	if pad.ui and pad._alive(pad.spot) and pad._rest == 0: c = pad.spot.node
	elif not pad.ui and pad._hit != null and is_instance_valid(pad._hit): c = pad._hit
	if c != _tip_for:
		_tip_for = c
		_tip_since = Time.get_ticks_msec()
	var text := _tip_text(c) if c != null and Time.get_ticks_msec() - _tip_since > TIP_AFTER else ""
	if text == "":
		if _tip: _tip.visible = false
		return
	if _tip == null or _tip.theme != k.theme: _build_tip()
	if not _tip.visible or _tip_label.text != text:
		_tip_label.text = text
		_tip_label.custom_minimum_size.x = minf(290.0, k.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(k.s.size) - 1).x + 4.0)
		_tip.visible = true
	_tip.reset_size()
	_tip.position = _beside(c, _tip.size)

func _build_tip() -> void:
	if _tip: _tip.queue_free()
	_tip = PanelContainer.new()
	_tip.theme = k.theme
	_tip.add_theme_stylebox_override("panel", k.box("panel2", 8, 10))
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)
	_tip_label = k.label("", -1, "text", false, true)
	_tip.add_child(_tip_label)

## The words of a button or of the card it is on, without the names of keys.
func _tip_text(c: Control) -> String:
	var p := c
	while p is Control and p != pad.host.hud and p != pad.host.menu:
		if p.tooltip_text != "": return RegEx.create_from_string(" \\((.|Esc|Space)\\)$").sub(p.tooltip_text, "")
		p = p.get_parent() as Control
	return ""

func _beside(c: Control, wide: Vector2) -> Vector2:
	var outer := c.get_global_rect()
	var p := c.get_parent() as Control
	while p and p != pad.host.hud and p != pad.host.menu:
		if p is PanelContainer: outer = p.get_global_rect()
		p = p.get_parent() as Control
	var middle := c.get_global_rect().get_center()
	var to := Vector2(outer.end.x + 14.0 if outer.get_center().x < size.x * 0.5 else outer.position.x - 14.0 - wide.x, middle.y - wide.y * 0.5)
	# Bars at the top or the bottom of the screen have more room on their other side.
	if outer.size.y < 120.0 and (outer.position.y < 90.0 or outer.end.y > size.y - 90.0): to = Vector2(middle.x - wide.x * 0.5, outer.end.y + 12.0 if outer.get_center().y < size.y * 0.5 else outer.position.y - 12.0 - wide.y)
	return to.clamp(Vector2(10, 10), size - wide - Vector2(10, 10)).round()

extends RefCounted
## Style-aware interface parts. Every panel, button and label in the game comes from here.

const Bar := preload("res://src/ui/bar.gd")
const Designs := preload("res://src/ui/designs.gd")
const SMALLEST := -3       ## smallest text, relative to the normal size of the style

static var design := "cards"         ## id from designs.gd, set by main.gd
static var on_press := Callable()   ## called for every button in the game, whatever the button does
static var on_hover := Callable()   ## the same when the mouse comes to one
static var _hover_at := Vector2.INF ## where the mouse was then

var style: Dictionary      ## the whole look, for previews in 3D
var s: Dictionary          ## the "ui" block of the current art style
var font: Font
var bold: Font
var theme: Theme

func _init(p_style: Dictionary) -> void:
	style = p_style
	s = (style.ui as Dictionary).duplicate()
	s.merge(Designs.by_id(design).ui, true)
	font = load("res://assets/fonts/%s.ttf" % s.font)
	bold = load("res://assets/fonts/%s.ttf" % s.bold)
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = int(s.size)
	theme.set_color("font_color", "Label", c("text"))
	theme.set_stylebox("panel", "TooltipPanel", box("panel2", 8, 10))
	theme.set_color("font_color", "TooltipLabel", c("text"))
	theme.set_font_size("font_size", "TooltipLabel", int(s.size) - 1)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(c("muted"), 0.5)
	grab.set_corner_radius_all(3 if s.radius > 0 else 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color.TRANSPARENT
	track.content_margin_left = 3
	track.content_margin_right = 3
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		theme.set_stylebox(state, "VScrollBar", grab)
	theme.set_stylebox("scroll", "VScrollBar", track)

func c(key: String) -> Color:
	if not s.has(key):     # Optional colors fall back to a color every style has.
		key = {"accent_text": "accent", "meter": "accent", "note": "panel", "alert": "panel"}.get(key, key)
	return Color(s[key]) if s.has(key) else Color(key)

func box(bg := "panel", radius := -1, pad := 14, border := true) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c(bg)
	b.set_corner_radius_all(int(s.radius) if radius < 0 else (radius if s.radius > 0 else 0))
	b.set_content_margin_all(pad)
	if border and s.border_w > 0:
		b.set_border_width_all(int(s.border_w))
		b.border_color = c("border")
	if s.shadow > 0 and bg in ["panel", "note", "alert"]:
		b.shadow_size = int(s.shadow)
		b.shadow_color = Color(0.1, 0.12, 0.14, 0.18)
		b.shadow_offset = Vector2(0, 4)
	return b

func panel(bg := "panel", pad := 14, radius := -1, border := true) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, pad, border))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	# Otherwise the mouse wheel would zoom the room behind the panel.
	p.mouse_force_pass_scroll_events = false
	if design == "notebook" and bg == "panel" and pad >= 13:
		p.draw.connect(_draw_paper.bind(p, false))
	return p

## A panel with a title, where the design has titles. Returns {panel, body, titled}.
func frame(title: String, icon_name: String, bg := "panel", pad := 14) -> Dictionary:
	if design != "os":
		var plain := panel(bg, pad)
		var inner := col()
		plain.add_child(inner)
		return {"panel": plain, "body": inner, "titled": false}
	var p := panel(bg, 0)
	var v := col(0)
	p.add_child(v)
	v.add_child(title_bar(title, icon_name))
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, pad - (3 if side == "top" else 0))
	v.add_child(inset)
	var body := col()
	inset.add_child(body)
	return {"panel": p, "body": body, "titled": true}

## The strip on top of a Lab OS window.
func title_bar(title: String, icon_name: String, close := Callable()) -> PanelContainer:
	var bar_panel := PanelContainer.new()
	bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := StyleBoxFlat.new()
	b.bg_color = c("meter").lerp(c("panel"), 0.12)
	b.corner_radius_top_left = int(s.radius)
	b.corner_radius_top_right = int(s.radius)
	b.content_margin_left = 11
	b.content_margin_right = 9
	b.content_margin_top = 5
	b.content_margin_bottom = 5
	bar_panel.add_theme_stylebox_override("panel", b)
	var r := row(7)
	bar_panel.add_child(r)
	var ink := Color.WHITE if b.bg_color.get_luminance() < 0.42 else Color("#1f2a30")
	var i := icon(icon_name, 16)
	i.modulate = ink
	i.name = "Icon"
	r.add_child(i)
	var l := label(title, -2, "text", true)
	l.name = "Title"
	l.add_theme_color_override("font_color", ink)
	r.add_child(l)
	r.add_child(gap())
	if close.is_valid():
		var x := button("", close, "ghost", "x", "Close")
		x.custom_minimum_size = Vector2(30, 26)
		for state in ["normal", "hover", "pressed"]:
			x.add_theme_color_override("icon_%s_color" % state, ink)
		r.add_child(x)
	else:
		for n in 2:
			var dot := Panel.new()
			var st := StyleBoxFlat.new()
			st.bg_color = Color(ink, 0.55)
			st.set_corner_radius_all(5)
			dot.add_theme_stylebox_override("panel", st)
			dot.custom_minimum_size = Vector2(9, 9)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.add_child(dot)
	return bar_panel

## Paper notes lie a little crooked.
func tilt(p: Control, degrees: float) -> void:
	if design == "notebook":
		p.offset_transform_enabled = true
		p.offset_transform_pivot_ratio = Vector2(0.5, 0.0)
		p.offset_transform_rotation = deg_to_rad(degrees)

## Tape on small papers. Ruled lines, a margin and binding holes on the notebook page.
func _draw_paper(p: Control, page: bool) -> void:
	if page:
		var y := 74.0
		while y < p.size.y - 10.0:
			p.draw_line(Vector2(34, y), Vector2(p.size.x - 6, y), Color("#7aa5c4", 0.2), 1.0)
			y += 29.0
		p.draw_line(Vector2(34, 4), Vector2(34, p.size.y - 4), Color("#d9705c", 0.35), 1.5)
		y = 30.0
		while y < p.size.y - 20.0:
			p.draw_circle(Vector2(16, y), 6.0, Color(0.1, 0.09, 0.08, 0.32), true, -1.0, true)
			p.draw_arc(Vector2(5, y), 11.0, -1.9, 0.6, 14, Color("#8b8f96"), 3.0, true)
			y += 46.0
	else:
		var x := p.size.x * 0.5
		p.draw_set_transform(Vector2(x, 0), -0.03)
		p.draw_rect(Rect2(-36, -9, 72, 19), Color("#e9b872", 0.62))
		p.draw_set_transform(Vector2.ZERO)

func page_lines(p: Control) -> void:
	p.draw.connect(_draw_paper.bind(p, true))

func label(text: String, size := 0, color := "text", strong := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(s.size) + maxi(size, SMALLEST))
	l.add_theme_color_override("font_color", c("accent_text" if color == "accent" else color))
	if strong:
		l.add_theme_font_override("font", bold)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func icon(name: String, size := 20, color := "text") -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/icons/%s.svg" % name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = c(color)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## kind: normal, accent, ghost, danger
func button(text: String, action: Callable, kind := "normal", icon_name := "", tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg := {"normal": c("panel2"), "accent": c("accent"), "ghost": Color(c("panel2"), 0.0), "danger": c("bad")}[kind] as Color
	var fg := c("on_accent") if kind in ["accent", "danger"] else c("text")
	if kind == "danger":
		fg = Color.WHITE if c("bad").get_luminance() < 0.45 else c("on_accent")
	for state in ["normal", "hover", "pressed", "disabled"]:
		var st := box("panel2", 8, 7, kind != "ghost")
		st.content_margin_left = 12 if text != "" else 8
		st.content_margin_right = st.content_margin_left
		var tone := bg
		if state == "hover": tone = Color(c("panel2"), 0.9) if kind == "ghost" else bg.lightened(0.12) if bg.get_luminance() < 0.75 else bg.darkened(0.06)
		if state == "pressed": tone = bg.darkened(0.12) if kind != "ghost" else c("panel2")
		if state == "disabled": tone = Color(c("panel2"), 0.55)
		st.bg_color = tone
		if state == "disabled": st.border_color = Color(c("border"), 0.35)
		b.add_theme_stylebox_override(state, st)
		var text_color := Color(c("muted"), 0.75) if state == "disabled" else fg
		b.add_theme_color_override({"normal": "font_color", "hover": "font_hover_color", "pressed": "font_pressed_color", "disabled": "font_disabled_color"}[state], text_color)
		b.add_theme_color_override("icon_%s_color" % state, text_color)
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", int(s.size) - 1)
	if icon_name != "":
		b.icon = load("res://assets/icons/%s.svg" % icon_name)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 20)
		b.custom_minimum_size = Vector2(38, 36)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text == "" else HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(_pressed)
	if action.is_valid():
		b.pressed.connect(action)
	b.offset_transform_enabled = true
	b.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	b.button_down.connect(func(): _squeeze(b, 0.94, 0.05))
	b.button_up.connect(func(): _squeeze(b, _hover_size(b) if b.is_hovered() else 1.0, 0.16))
	b.mouse_entered.connect(_hovered.bind(b))
	b.mouse_exited.connect(func(): _squeeze(b, 1.0, 0.12))
	return b

## A few pixels, however long the button is.
static func _hover_size(b: Button) -> float:
	return 1.0 + 4.0 / maxf(b.size.x, 44.0)

func _hovered(b: Button) -> void:
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	if b.disabled: return
	# Panels are rebuilt while the mouse lies still. That is not a new button.
	if touch(b): _squeeze(b, _hover_size(b), 0.12)
	else: b.offset_transform_scale = Vector2.ONE * _hover_size(b)

## Call when the mouse comes to something in the interface. Returns false when the mouse has not moved.
static func touch(what: Control) -> bool:
	var at := what.get_global_mouse_position()
	if at.distance_to(_hover_at) < 1.5: return false
	_hover_at = at
	if on_hover.is_valid(): on_hover.call()
	return true

func _squeeze(b: Button, to: float, time: float) -> void:
	if b.is_inside_tree():
		b.create_tween().tween_property(b, "offset_transform_scale", Vector2(to, to), time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A bad state shows a warning sign as well as the color, so nobody has to tell colors apart.
func mark(label_node: Label, icon_node: TextureRect, icon_name: String, bad: bool) -> void:
	label_node.add_theme_color_override("font_color", c("bad" if bad else "muted"))
	icon_node.texture = load("res://assets/icons/%s.svg" % ("triangle-alert" if bad else icon_name))
	icon_node.modulate = c("bad" if bad else "muted")

static func _pressed() -> void:
	if on_press.is_valid():
		on_press.call()

func line_edit(text: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.custom_minimum_size.y = 42
	e.add_theme_font_override("font", bold)
	e.add_theme_color_override("font_color", c("text"))
	e.add_theme_color_override("caret_color", c("text"))
	e.add_theme_color_override("selection_color", Color(c("accent"), 0.35))
	for state in ["normal", "focus"]:
		var st := box("panel2", 8, 8)
		st.set_border_width_all(2)
		st.border_color = c("accent") if state == "focus" else c("border")
		e.add_theme_stylebox_override(state, st)
	return e

## value: 0 to 1
func slider(value: float) -> HSlider:
	var h := HSlider.new()
	h.max_value = 1.0
	h.step = 0.01
	h.value = value
	h.focus_mode = Control.FOCUS_NONE
	h.scrollable = false
	h.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	h.custom_minimum_size.y = 30
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for part in ["slider", "grabber_area", "grabber_area_highlight"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(c("muted"), 0.25) if part == "slider" else c("accent")
		st.set_corner_radius_all(5 if s.radius > 0 else 0)
		st.content_margin_top = 5
		st.content_margin_bottom = 5
		h.add_theme_stylebox_override(part, st)
	for state in ["grabber", "grabber_highlight"]:
		h.add_theme_icon_override(state, _knob(c("accent") if state == "grabber" else c("accent").lightened(0.15)))
	return h

## Slider handle: round, rounded or square, to match the corners of the style.
func _knob(fill: Color) -> Texture2D:
	var line := c("border") if s.border_w > 0 else c("panel")
	var w := maxf(s.border_w, 2.0)
	var corner := minf(s.radius, 12.0)
	return DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26"><rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="#%s" stroke="#%s" stroke-width="%s"/></svg>'
		% [w / 2.0, w / 2.0, 26.0 - w, 26.0 - w, corner, fill.to_html(false), line.to_html(false), w])

func bar(fill := "accent", height := 8.0) -> Bar:
	var b := Bar.new(height)
	b.fill = c(fill)
	b.warn = c("bad")
	b.back = Color(c("muted"), 0.25)
	b.radius = 4.0 if s.radius > 0 else 0.0
	return b

func row(gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h

func col(gap := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v

func gap() -> Control:
	var g := Control.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

## Icon and number, for hardware stats and service needs.
func chip(icon_name: String, text: String, color := "muted", tip := "") -> HBoxContainer:
	var h := row(4)
	h.add_child(icon(icon_name, 15, color))
	h.add_child(label(text, -3, color))
	if tip != "":
		h.tooltip_text = tip
		h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h

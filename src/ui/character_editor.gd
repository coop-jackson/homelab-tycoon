extends HBoxContainer
## Dress the character: a turning preview on the left, one row per part on the right.
## Call setup(kit, look), listen to changed(look). About 850 x 440 in size, and it fits in any panel.

signal changed(look: Dictionary)

const UiKit := preload("res://src/ui/ui_kit.gd")
const Kit := preload("res://src/world/kit.gd")
const Looks := preload("res://src/core/looks.gd")
const Content := preload("res://src/core/content.gd")
const Model := preload("res://src/world/person_model.gd")

const STAGE := Vector2(250, 372)
const DOT := 24
const WAIT_AFTER_DRAG := 2.5

var k: UiKit
var look := {}
var earned := []             ## ids of awards, which open more clothes
var _shown := {}             ## what the preview wears: the look, or something locked on top of it
var _hint: Label
var _rows := {}              ## row name -> {shape: Label, dots: HBoxContainer}
var _kit: Kit
var _view: SubViewport
var _picture: TextureRect
var _stand: Node3D
var _person: Model
var _dragging := false
var _wait := 0.0
var _joy := 0.0              ## a small jump after every change
var _life := 0.0

func setup(kit: UiKit, p_look: Dictionary, p_earned := []) -> void:
	k = kit
	look = Looks.clean(p_look)
	earned = p_earned
	_shown = look.duplicate()
	add_theme_constant_override("separation", 18)
	var left := k.col(10)
	left.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(left)
	_build_stage(left)
	var surprise := k.button("Surprise me", _surprise, "accent", "sparkles", "A new random look")
	surprise.custom_minimum_size.y = 42
	left.add_child(surprise)
	var right := k.col(0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(right)
	for row in Looks.data().rows:
		_build_row(right, row)
	_hint = k.label("", -1, "accent", false, true)
	_hint.custom_minimum_size = Vector2(0, 40)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right.add_child(_hint)
	_refresh()


# --- Preview --------------------------------------------------------------------------------------

func _build_stage(parent: Control) -> void:
	var style := k.style
	_kit = Kit.new(style)
	var frame := PanelContainer.new()
	var back := k.box("panel2", -1, 0)
	back.bg_color = Color(style.bg_top)
	frame.add_theme_stylebox_override("panel", back)
	frame.mouse_filter = MOUSE_FILTER_STOP
	frame.mouse_default_cursor_shape = CURSOR_DRAG
	frame.tooltip_text = "Drag to turn"
	frame.gui_input.connect(_drag)
	parent.add_child(frame)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = STAGE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(_picture)

	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(style.ambient)
	e.ambient_light_energy = maxf(style.ambient_energy, 0.5)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = style.exposure
	var env := WorldEnvironment.new()
	env.environment = e
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 0.65, 0)
	sun.light_color = Color(style.sun)
	sun.light_energy = maxf(style.sun_energy, 0.55)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 12.0
	_view.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-1.1, 1.7, 1.2)
	lamp.light_color = Color(style.lamp)
	lamp.light_energy = style.lamp_energy * 0.7
	lamp.omni_range = 4.0
	_view.add_child(lamp)
	var camera := Camera3D.new()
	camera.fov = 22.0
	_view.add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.35, 4.6), Vector3(0, 0.64, 0))
	_stand = Node3D.new()
	_stand.rotation.y = 0.35
	_view.add_child(_stand)
	_kit.cyl(_stand, 0.46, 0.05, Vector3(0, -0.075, 0), _kit.surface("trim"), 0.45)
	_kit.cyl(_stand, 0.42, 0.03, Vector3(0, -0.03, 0), _kit.surface("wood"), 0.41)
	_person = Model.new()
	_stand.add_child(_person)
	_picture.texture = _view.get_texture()
	_picture.resized.connect(_fit)
	_fit()

## As many pixels as the picture has on the real screen, so it stays sharp in large windows.
func _fit() -> void:
	var zoom := get_window().get_stretch_transform().get_scale().x if is_inside_tree() else 1.0
	_view.size = Vector2i((_picture.size.max(STAGE) * maxf(zoom, 0.5)).round())

func _enter_tree() -> void:
	if _view: _fit()

func _drag(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
	elif e is InputEventMouseMotion:
		_dragging = _dragging and e.button_mask & MOUSE_BUTTON_MASK_LEFT != 0
		if _dragging:
			_stand.rotation.y += e.relative.x * 0.012
			_wait = WAIT_AFTER_DRAG

func _process(delta: float) -> void:
	if _person == null or not is_visible_in_tree():
		return
	_life += delta
	_wait -= delta
	_joy = maxf(0.0, _joy - delta)
	if _wait <= 0.0 and not _dragging:
		# Turns slowly, and does not waste time with its back.
		_stand.rotation.y = wrapf(_stand.rotation.y + delta * lerpf(1.1, 0.3, 0.5 + 0.5 * cos(_stand.rotation.y)), -PI, PI)
	_person.rest()
	_person.hips.y += 0.003 * sin(_life * 2.1)
	_person.turn.x = 0.02 + 0.012 * sin(_life * 2.1)
	_person.gaze = Vector3(0.05 * sin(_life * 0.8), 0.2 * sin(_life * 0.5), 0.0)
	if _joy > 0.0:
		var hop := absf(sin(_joy * 5.5))
		_person.hips.y += 0.05 * hop
		_person.elbows = Vector3(1.0, 0.0, -0.1)
		for i in 2:
			_person.feet[i].y = 0.055 * hop
			_person.toes[i] = 0.5 * hop
			_person.hands[i] = Vector3(0.32 - 0.64 * i, 0.44, 0.08)
	_person.settle(delta, 16.0 if _joy > 0.0 else 9.0)


# --- Rows -----------------------------------------------------------------------------------------

func _build_row(parent: Control, row: Dictionary) -> void:
	var r := k.row(6)
	r.custom_minimum_size.y = 44
	parent.add_child(r)
	var title := k.label(row.name, -1, "muted")
	title.custom_minimum_size.x = 72
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_vertical = SIZE_FILL
	r.add_child(title)
	var picker := k.row(2)
	picker.custom_minimum_size.x = 188
	r.add_child(picker)
	var word := k.label("", 0, "text", true)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word.size_flags_horizontal = SIZE_EXPAND_FILL
	word.size_flags_vertical = SIZE_SHRINK_CENTER
	word.clip_text = true
	if row.has("shape"):
		picker.add_child(_arrow(row, -1))
		picker.add_child(word)
		picker.add_child(_arrow(row, 1))
	else:
		picker.add_child(word)
	var dots := k.row(3)
	dots.size_flags_vertical = SIZE_SHRINK_CENTER
	r.add_child(dots)
	_rows[row.name] = {"data": row, "word": word, "dots": dots, "part": ""}

func _arrow(row: Dictionary, step: int) -> Button:
	var b := k.button("", _turn_page.bind(row.shape, step), "normal", "chevron-right" if step > 0 else "chevron-left", ("Next %s" if step > 0 else "Previous %s") % row.name.to_lower())
	b.custom_minimum_size = Vector2(34, 32)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	return b

func _turn_page(part: String, step: int) -> void:
	var list := Looks.options(part)
	_pick(part, list[posmod(Looks.index_of(_shown, part) + step, list.size())].id)

## Everything can be tried on. Clothes that are not earned yet stay in the shop window: they are not saved.
func _pick(part: String, id: String) -> void:
	if _shown[part] == id and _shown == look:
		return
	var open := Looks.is_open(part, id, earned) if not Looks.PALETTES.has(part) else true
	_shown = look.duplicate()
	_shown[part] = id
	if open: look[part] = id
	_refresh()
	if open:
		_joy = 0.55
		changed.emit(look.duplicate())

func _surprise() -> void:
	look = Looks.clean(Looks.random_look())
	_shown = look.duplicate()
	_refresh()
	_joy = 1.1
	changed.emit(look.duplicate())

## Shows the current look everywhere.
func _refresh() -> void:
	_person.dress(_kit, _shown)
	var locked := {}
	for id in _rows:
		var row: Dictionary = _rows[id]
		var data: Dictionary = row.data
		var part: String = data.get("color", "")
		if data.has("shape"):
			var shape := Looks.option(_shown, data.shape)
			row.word.text = shape.name
			var open := Looks.is_open(data.shape, shape.id, earned)
			row.word.add_theme_color_override("font_color", k.c("text" if open else "muted"))
			if not open: locked = shape
			part = shape.get("color", part)
			row.dots.visible = shape.id != "none" and part != ""     # Colors of things nobody wears would only confuse.
		else:
			row.word.text = Looks.option(_shown, part).name
		if part != "":
			_show_dots(row, part)
	if locked.is_empty():
		var closed := 0
		for part in Looks.data().shapes: closed += Looks.options(part).filter(func(o): return not Looks.is_open(part, o.id, earned)).size()
		_hint.text = "%d more pieces come with awards." % closed if closed > 1 else ("One more piece comes with an award." if closed == 1 else "Your wardrobe is complete.")
		_hint.add_theme_color_override("font_color", k.c("muted"))
	else:
		var award: Dictionary = Content.achievements().filter(func(a): return a.id == locked.earn)[0]
		_hint.text = "%s: locked. %s" % [locked.name, award.text]
		_hint.add_theme_color_override("font_color", k.c("accent"))

func _show_dots(row: Dictionary, part: String) -> void:
	var dots: Control = row.dots
	if row.part != part:
		row.part = part
		for c in dots.get_children(): c.queue_free()
		for o in Looks.options(part):
			var b := Button.new()
			b.focus_mode = FOCUS_NONE
			b.custom_minimum_size = Vector2(DOT, DOT)
			b.tooltip_text = o.name
			b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
			b.set_meta("id", o.id)
			b.pressed.connect(UiKit._pressed)
			b.pressed.connect(_pick.bind(part, o.id))
			dots.add_child(b)
	for b in dots.get_children():
		if not b.is_queued_for_deletion(): _paint_dot(b, Color(Looks.options(part).filter(func(o): return o.id == b.get_meta("id"))[0].color), _shown[part] == b.get_meta("id"))

func _paint_dot(b: Button, color: Color, on: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color if state != "hover" else color.lightened(0.12)
		s.set_corner_radius_all(DOT)
		s.set_border_width_all(3 if on else 1)
		s.border_color = k.c("text") if on else Color(k.c("text"), 0.25)
		s.set_expand_margin_all(1.0 if on else (0.0 if state == "hover" else -2.0))
		s.anti_aliasing_size = 0.8
		b.add_theme_stylebox_override(state, s)

extends PanelContainer
## A small stage with something on it that turns slowly. The mouse can turn it, too.
## Used by the character page and the pet page: put models into `stand`.

const UiKit := preload("res://src/ui/ui_kit.gd")
const Kit := preload("res://src/world/kit.gd")

const WAIT_AFTER_DRAG := 2.5

var kit: Kit
var stand: Node3D
var camera: Camera3D
var _view: SubViewport
var _picture: TextureRect
var _shape := Vector2.ONE
var _dragging := false
var _wait := 0.0

func setup(k: UiKit, shape: Vector2) -> void:
	var style := k.style
	_shape = shape
	kit = Kit.new(style)
	var back := k.box("panel2", -1, 0)
	back.bg_color = Color(style.bg_top)
	add_theme_stylebox_override("panel", back)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_DRAG
	tooltip_text = "Drag to turn"
	gui_input.connect(_drag)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = shape
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_picture)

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
	camera = Camera3D.new()
	camera.fov = 22.0
	_view.add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.35, 4.6), Vector3(0, 0.64, 0))
	stand = Node3D.new()
	stand.rotation.y = 0.35
	_view.add_child(stand)
	_picture.texture = _view.get_texture()
	_picture.resized.connect(_fit)
	_fit()

## A round wooden foot below what is shown.
func foot(r: float) -> void:
	kit.cyl(stand, r * 1.1, 0.05, Vector3(0, -0.075, 0), kit.surface("trim"), r * 1.07)
	kit.cyl(stand, r, 0.03, Vector3(0, -0.03, 0), kit.surface("wood"), r * 0.976)

## As many pixels as the picture has on the real screen, so it stays sharp in large windows.
func _fit() -> void:
	var zoom := get_window().get_stretch_transform().get_scale().x if is_inside_tree() else 1.0
	_view.size = Vector2i((_picture.size.max(_shape) * maxf(zoom, 0.5)).round())

func _enter_tree() -> void:
	if _view: _fit()

func _drag(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
	elif e is InputEventMouseMotion:
		_dragging = _dragging and e.button_mask & MOUSE_BUTTON_MASK_LEFT != 0
		if _dragging:
			stand.rotation.y += e.relative.x * 0.012
			_wait = WAIT_AFTER_DRAG

func _process(delta: float) -> void:
	if stand == null or not is_visible_in_tree(): return
	_wait -= delta
	# Turns slowly, and does not waste time with its back.
	if _wait <= 0.0 and not _dragging:
		stand.rotation.y = wrapf(stand.rotation.y + delta * lerpf(1.1, 0.3, 0.5 + 0.5 * cos(stand.rotation.y)), -PI, PI)

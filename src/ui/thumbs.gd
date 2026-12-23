extends Node
## Renders a small picture of every shop item in the current art style.

const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const Content := preload("res://src/core/content.gd")

var _view: SubViewport
var _camera: Camera3D
var _env: WorldEnvironment
var _light: DirectionalLight3D
var _kit: Kit
var _textures := {}
var _queue := []
var _busy := false
var _run := 0
var _asked_at := -1
var _next := 0             ## where the next picture that somebody asks for goes in the queue

func _ready() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(168, 168)
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera = Camera3D.new()
	_camera.fov = 25.0
	_view.add_child(_camera)
	_light = DirectionalLight3D.new()
	_light.rotation = Vector3(-0.8, 0.9, 0)
	_view.add_child(_light)
	_env = WorldEnvironment.new()
	_view.add_child(_env)

func apply_style(style: Dictionary) -> void:
	_kit = Kit.new(style)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.5
	_env.environment = e
	_light.light_energy = 1.1
	_run += 1
	_queue.clear()
	for type in Content.hardware().keys() + Content.furniture().keys():
		if not _textures.has(type):
			var blank := Image.create_empty(168, 168, false, Image.FORMAT_RGBA8)
			_textures[type] = ImageTexture.create_from_image(blank)
		_queue.append(type)
	if not _busy:
		_work()

## Pictures that are looked at are painted first, in the order in which somebody asked for them.
func texture(type: String) -> Texture2D:
	var fresh := not _textures.has(type)      # Something from the gallery, seen for the first time.
	if fresh: _textures[type] = ImageTexture.create_from_image(Image.create_empty(168, 168, false, Image.FORMAT_RGBA8))
	if fresh or _queue.has(type):
		if _asked_at != Engine.get_process_frames():
			_asked_at = Engine.get_process_frames()
			_next = 0
		_queue.erase(type)
		_queue.insert(mini(_next, _queue.size()), type)
		_next += 1
		if not _busy and _kit: _work()
	return _textures[type]

func _work() -> void:
	_busy = true
	while not _queue.is_empty():
		var type: String = _queue.pop_front()
		var run := _run
		var model: Node3D
		if Content.is_furniture(type):
			model = Models.build_furniture(_kit, type)
		else:
			var rack: bool = Content.hardware()[type].form == "rack"
			var info := {"w": 0.66, "h": 0.17, "d": 0.7} if rack else {"w": 0.46, "h": 0.5, "d": 0.5}
			model = Models.build_device(_kit, type, info, rack, int(Content.hardware()[type].slots))
		_view.add_child(model)
		var bounds := _measure(model, Transform3D.IDENTITY)
		var center := bounds.get_center()
		# Rugs are looked at from above.
		var flat: bool = Content.item(type).get("flat", false)
		var dir := (Vector3(0.2, 1.0, 0.45) if flat else Vector3(0.62, 0.5, 1.0)).normalized()
		_camera.position = center + dir * bounds.size.length() * (2.0 if flat else 2.35)
		_camera.look_at(center)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if run == _run:
			var img := _view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			_textures[type].set_image(img)
		model.free()
	_busy = false

func _measure(n: Node3D, t: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	if n is MeshInstance3D and n.mesh:
		out = t * n.get_aabb()
		first = false
	for child in n.get_children():
		if child is Node3D:
			var b := _measure(child, t * child.transform)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b)
				first = false
	return out

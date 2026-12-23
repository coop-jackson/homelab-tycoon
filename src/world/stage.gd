extends SubViewportContainer
## A small 3D scene of its own with sun, air and weather in the look of the world. The city map and the
## moving-day ride play on one. The room keeps its own view in world.gd.

const Atmosphere := preload("res://src/world/atmosphere.gd")
const Daylight := preload("res://src/world/daylight.gd")

var view: SubViewport
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var style: Dictionary
var quality := "high"
var _daylight: Daylight
var _scale := 1.0

## reach: how far away shadows still matter.
func setup(p_style: Dictionary, p_quality: String, reach: float) -> void:
	style = p_style
	quality = p_quality
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view = SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.handle_input_locally = false
	add_child(view)
	camera = Camera3D.new()
	view.add_child(camera)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(style.bg_bottom)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(style.ambient)
	env.ambient_light_energy = style.ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = style.exposure * clampf(1.72 / (float(style.sun_energy) + float(style.ambient_energy)), 0.94, 1.2)
	env.ssao_enabled = true
	env.ssao_intensity = style.ssao
	env.ssao_radius = 0.6
	env.glow_enabled = true
	env.glow_intensity = style.glow
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	Atmosphere.limit(env, view, quality)
	var air := WorldEnvironment.new()
	air.environment = env
	view.add_child(air)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, -0.35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = reach
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.light_angular_distance = 1.0
	sun.light_color = Color(style.sun)
	sun.light_energy = style.sun_energy
	view.add_child(sun)
	material = Atmosphere.finish(style)
	if material:
		(material as ShaderMaterial).set_shader_parameter("vignette", float(style.vignette) * 0.6)
		(material as ShaderMaterial).set_shader_parameter("saturation", float(style.saturation) * 1.1)

## Sets the light for an hour of the day. glowing: materials that want to know how dark it is.
func light(root: Node3D, glowing: Array, hour: float, nights := true) -> void:
	_daylight = Daylight.new(sun)
	_daylight.on = nights
	_daylight.begin(style, env, ShaderMaterial.new(), root, glowing)
	_daylight.jump(hour, 1)
	# Lamps color a room. Outside, the air is a little cooler, or everything turns brown.
	if not style.has("window"): env.ambient_light_color = env.ambient_light_color.lerp(Color("#c3d3e6") * lerpf(1.0, 0.5, _daylight.night), 0.45)

## Fits it into a part of the screen, with one pixel of the picture for one of the screen.
func fit(area: Rect2) -> void:
	_scale = maxf(0.1, get_tree().root.get_stretch_transform().get_scale().x)
	scale = Vector2.ONE / _scale
	position = area.position
	size = area.size * _scale

## Where a point of the scene is on screen.
func on_screen(at: Vector3) -> Vector2:
	return camera.unproject_position(at) / _scale + position

## Rain or snow in a box around a point.
func weather(root: Node3D, middle: Vector3, wide: Vector3, big := 1.0) -> void:
	var rain: bool = style.get("rain", false)
	if not rain and not style.get("snow", false) and not style.get("leaves", false): return
	var leaves: bool = style.get("leaves", false)
	var p := CPUParticles3D.new()
	p.amount = 1300 if rain else 480 if not leaves else 60
	p.lifetime = wide.y * 2.0 / (11.0 * big) if rain else wide.y * 2.0 / (1.3 * big)
	p.preprocess = p.lifetime
	p.position = middle + Vector3(0, wide.y, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(wide.x, 0.3, wide.z)
	p.direction = Vector3(0.05 if rain else 0.35, -1, 0)
	p.spread = 1.0 if rain else 14.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = (10.0 if rain else 1.1) * big
	p.initial_velocity_max = (12.0 if rain else 1.5) * big
	var q := QuadMesh.new()
	q.size = (Vector2(0.014, 0.42) if rain else Vector2(0.09, 0.09) if not leaves else Vector2(0.2, 0.12)) * big
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.78, 0.88, 1.0, 0.34) if rain else Color(1, 1, 1, 0.85) if not leaves else Color("#e08a3c")
	look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if rain else BaseMaterial3D.BILLBOARD_PARTICLES
	if not rain: look.albedo_texture = Atmosphere._shape("dot" if not leaves else "leaf")
	q.material = look
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)

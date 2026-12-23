extends RefCounted
## Weather and light effects around the room: sunbeam, dust, rain, lens blur and final color.

## Vignette and color balance on the finished 3D picture.
static func finish(style: Dictionary) -> Material:
	if not style.has("vignette"):
		return null
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/finish.gdshader")
	m.set_shader_parameter("vignette", style.vignette)
	m.set_shader_parameter("gain", Color(style.gain))
	m.set_shader_parameter("saturation", style.saturation)
	return m

## Extra environment settings. Fog here only exists to make the sunbeam visible.
static func tune(e: Environment, style: Dictionary) -> void:
	if style.has("beam"):
		e.volumetric_fog_enabled = true
		e.volumetric_fog_density = style.fog
		e.volumetric_fog_albedo = Color.WHITE
		e.volumetric_fog_emission = Color.BLACK
		e.volumetric_fog_ambient_inject = 0.0
		e.volumetric_fog_length = 34.0
		e.volumetric_fog_anisotropy = 0.35

## Cheaper pictures for slower computers. Colors and shapes stay the same.
static func limit(e: Environment, view: SubViewport, quality: String) -> void:
	if quality == "high":
		return
	e.volumetric_fog_enabled = false
	view.msaa_3d = Viewport.MSAA_2X
	if quality == "low":
		e.ssao_enabled = false
		e.glow_enabled = false
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

## A slight miniature-photo blur in front of and behind the room.
static func lens(style: Dictionary) -> CameraAttributes:
	if not style.has("dof"):
		return null
	var a := CameraAttributesPractical.new()
	a.dof_blur_amount = style.dof
	a.dof_blur_near_enabled = true
	a.dof_blur_far_enabled = true
	return a

static func focus(camera: Camera3D, distance: float) -> void:
	var a := camera.attributes as CameraAttributesPractical
	if a == null:
		return
	# The sharp zone grows with distance, so zooming out keeps the whole room readable.
	a.dof_blur_near_distance = distance * 0.74
	a.dof_blur_near_transition = distance * 0.3
	a.dof_blur_far_distance = distance * 1.24
	a.dof_blur_far_transition = distance * 0.5

static func decorate(root: Node3D, style: Dictionary, season: String, beam: Array, size: Vector2, height := 2.6) -> void:
	if style.has("beam") and beam.size() == 2:
		_sunbeam(root, style, beam)
	if style.get("rain", false):
		_rain(root, size, height)
	elif style.get("snow", false):
		_flutter(root, size, {"density": 4.6, "size": Vector2(0.085, 0.085), "speed": 1.05, "colors": ["#ffffff", "#e6eeff"], "shape": "dot"})
	else:
		var colors := litter(style, season)
		if not colors.is_empty():
			var petals := season == "spring"
			_flutter(root, size, {"density": 0.3 if petals else 0.26, "size": Vector2(0.09, 0.09) if petals else Vector2(0.2, 0.2), "speed": 0.8, "colors": colors, "shape": "leaf"})

## Two colors for what lies on the ground and floats in the air, or nothing.
static func litter(style: Dictionary, season: String) -> Array:
	if style.get("rain", false) or style.get("snow", false):
		return []
	if style.get("leaves", false) or season == "autumn":
		return ["#d9652b", "#e8b23c"]
	return ["#f7c3d0", "#fdeef0"] if season == "spring" else []

static func _sunbeam(root: Node3D, style: Dictionary, beam: Array) -> void:
	var light := SpotLight3D.new()
	preload("res://src/world/kit.gd").inside_only(light)
	light.position = beam[0]
	light.light_color = Color(style.beam_color)
	light.light_energy = style.beam
	light.light_volumetric_fog_energy = 5.0
	light.spot_range = 14.0
	light.spot_angle = 17.0
	light.spot_attenuation = 0.4
	light.shadow_enabled = true
	light.light_projector = _window_shape()
	light.set_meta("sunlight", true)
	root.add_child(light)
	light.look_at_from_position(beam[0], beam[1])
	if style.get("motes", false):
		var motes := _motes(beam, Color(style.beam_color))
		light.add_child(motes)
		motes.top_level = true

## Two by two panes with soft edges, thrown onto the floor.
static func _window_shape() -> Texture2D:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var u := (x + 0.5) / 128.0
			var v := (y + 0.5) / 128.0
			var edge := minf(minf(u - 0.2, 0.8 - u), minf(v - 0.22, 0.78 - v))
			var bar := minf(absf(u - 0.5), absf(v - 0.5)) - 0.014
			var k := smoothstep(0.0, 0.035, edge) * smoothstep(0.0, 0.02, bar)
			img.set_pixel(x, y, Color(k, k, k))
	return ImageTexture.create_from_image(img)

static func _motes(beam: Array, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.8, 0.8, 0.9)
	p.position = (beam[0] as Vector3).lerp(beam[1], 0.75) + Vector3(0, 0.2, 0)
	p.gravity = Vector3.ZERO
	p.direction = Vector3(0.3, 1, 0.2)
	p.spread = 180.0
	p.initial_velocity_min = 0.015
	p.initial_velocity_max = 0.06
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.02)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	# Round and soft instead of square.
	var soft := GradientTexture2D.new()
	soft.width = 32
	soft.height = 32
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = soft
	q.material = m
	p.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(color, 0.0))
	fade.set_color(1, Color(color, 0.0))
	fade.add_point(0.5, Color(color, 0.75))
	p.color_ramp = fade
	return p

## Rain falls around the room. An invisible roof keeps the inside dry.
static func _rain(root: Node3D, size: Vector2, height: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = int(4.4 * (size.x + 14.0) * (size.y + 14.0))
	p.lifetime = 0.95
	p.preprocess = 1.0
	p.position = Vector3(size.x / 2, 8.5, size.y / 2)
	p.visibility_aabb = AABB(Vector3(-size.x, -10, -size.x) - Vector3(8, 0, 8), Vector3(size.x * 2 + 16, 12, size.x * 2 + 16))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(size.x / 2 + 7.0, 0.5, size.y / 2 + 7.0)
	m.direction = Vector3(0.05, -1, 0)
	m.spread = 1.0
	m.initial_velocity_min = 9.0
	m.initial_velocity_max = 11.0
	m.gravity = Vector3.ZERO
	m.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.34)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.75, 0.86, 1.0, 0.3)
	look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	# Drops right in front of the lens would look like sticks.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 5.0
	look.distance_fade_max_distance = 10.0
	q.material = look
	p.draw_pass_1 = q
	root.add_child(p)
	_keep_dry(root, size, height)

static func _keep_dry(root: Node3D, size: Vector2, height: float) -> void:
	var roof := GPUParticlesCollisionBox3D.new()
	roof.size = Vector3(size.x + 0.3, height + 0.6, size.y + 0.3)
	roof.position = Vector3(size.x / 2, height / 2, size.y / 2)
	root.add_child(roof)

## Slow things in the air around the room: snow, leaves or petals. They start only outside the walls,
## so nothing has to be kept from falling into the room.
static func _flutter(root: Node3D, size: Vector2, look: Dictionary) -> void:
	var p := CPUParticles3D.new()
	p.lifetime = 9.6 / look.speed
	p.preprocess = p.lifetime
	p.amount = maxi(8, int(look.density * ((size.x + 14.0) * (size.y + 14.0) - size.x * size.y)))
	var points := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	while points.size() < 400:
		var at := Vector3(rng.randf_range(-7.0, size.x + 7.0), 9.2, rng.randf_range(-7.0, size.y + 7.0))
		if at.x < -0.5 or at.x > size.x + 0.5 or at.z < -0.5 or at.z > size.y + 0.5:
			points.append(at)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = points
	p.direction = Vector3(0.05, -1, 0.03)
	p.spread = 3.0
	p.initial_velocity_min = look.speed * 0.85
	p.initial_velocity_max = look.speed * 1.15
	p.gravity = Vector3.ZERO
	p.angle_max = 360.0
	p.angular_velocity_min = -80.0
	p.angular_velocity_max = 80.0
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.15
	var ramp := Gradient.new()
	ramp.set_color(0, Color(look.colors[0]))
	ramp.set_color(1, Color(look.colors[1]))
	p.color_initial_ramp = ramp
	var q := QuadMesh.new()
	q.size = look.size
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.billboard_keep_scale = true
	paint.albedo_texture = _shape(look.shape)
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 3.5
	paint.distance_fade_max_distance = 7.0
	q.material = paint
	p.mesh = q
	p.set_meta("outdoors", paint)
	root.add_child(p)

static func _shape(kind: String) -> Texture2D:
	var img := Image.create_empty(48, 48, true, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var u := (x - 23.5) / 24.0
			var v := (y - 23.5) / 24.0
			var a := 0.0
			var tone := 1.0
			if kind == "dot":
				a = smoothstep(1.0, 0.35, sqrt(u * u + v * v))
			else:
				# Two arcs that meet in points, one half a little darker.
				a = smoothstep(0.0, 0.1, 0.46 * (1.0 - u * u) - absf(v))
				tone = 1.0 if v < 0.0 else 0.86
			img.set_pixel(x, y, Color(tone, tone, tone, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

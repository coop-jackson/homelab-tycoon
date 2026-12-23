extends Control
## Moving day: the ride from the old place to the new one, seen from the side. Any click or key skips it.
## At the end the screen is covered, `arrived` is sent, and fade_out() opens it again on the new room.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Stage := preload("res://src/world/stage.gd")
const Road := preload("res://src/world/road_model.gd")
const Daylight := preload("res://src/world/daylight.gd")

signal arrived

const SECONDS := 7.4
const OPEN := 0.55                        ## the picture opens like an eye, and closes the same way

var k: UiKit
var stage: Stage
var road: Road
var time := 0.0
var _cover: ColorRect
var _hole: ShaderMaterial
var _caption: Control
var _remark: Label
var _remarks: Array = []
var _shown := -1
var _names := []
var _line: Control
var _over := false
var _born := 0

func setup(sim: Sim, style: Dictionary, quality: String, nights: bool, index: int) -> void:
	k = UiKit.new(style)
	theme = k.theme
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_born = Time.get_ticks_msec()
	var rooms := Content.rooms()
	var texts: Dictionary = Content.table("city").ride
	var to: Dictionary = rooms[index]
	var from: Dictionary = rooms[index - 1]
	_names = [from.name, to.name]
	stage = Stage.new()
	stage.setup(style, quality, 58.0)
	add_child(stage)
	stage.sun.rotation = Vector3(-0.66, -0.85, 0)
	stage.camera.fov = 27.0
	stage.camera.near = 2.0
	stage.camera.far = 220.0
	road = Road.new()
	stage.view.add_child(road)
	road.setup(style, sim.season().id, from.id, to.id, sim.character)
	var hour := fposmod(sim.hours, 24.0)
	stage.light(road, road.glowing, hour, nights)
	var dark: float = Daylight.darkness(hour) if nights else 0.0
	road.sky_mat.set_shader_parameter("dusk", maxf(0.0, Daylight.glow(hour)) if nights and not style.has("window") else 0.0)
	# Far things fade into the air.
	stage.env.fog_enabled = true
	stage.env.fog_density = 0.0028 if not style.get("rain", false) else 0.007
	stage.env.fog_light_color = Road.horizon(style).lerp(Color("#1a2140"), dark * 0.93)
	stage.env.fog_sky_affect = 0.0
	stage.env.adjustment_enabled = true
	stage.env.adjustment_contrast = 1.12
	stage.env.adjustment_brightness = 0.97
	stage.weather(stage.camera, Vector3(0, -2, -20), Vector3(17, 9, 12), 1.0)
	var kind: String = Content.table("city").places[to.id].ride
	_remarks = (texts.remarks[kind] as Array).duplicate()
	# Another pair of remarks for every move.
	for n in index: _remarks.push_back(_remarks.pop_front())
	_words(texts, to.name.to_lower())
	_cover = ColorRect.new()
	_cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	_hole = ShaderMaterial.new()
	_hole.shader = preload("res://shaders/iris.gdshader")
	_hole.set_shader_parameter("color", Color(style.bg_bottom).darkened(0.35))
	_cover.material = _hole
	add_child(_cover)
	gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: skip())
	resized.connect(func(): stage.fit(Rect2(Vector2.ZERO, size)))
	stage.fit(Rect2(Vector2.ZERO, get_viewport_rect().size))
	show_moment(0.0)

func _words(texts: Dictionary, place: String) -> void:
	var top := k.col(0)
	top.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	top.grow_horizontal = GROW_DIRECTION_BOTH
	top.offset_top = 40
	add_child(top)
	for part in [[texts.title, 22], [texts.to.format({"place": place}), 6]]:
		var l := k.label(part[0], part[1], "#ffffff", true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 12)
		l.add_theme_color_override("font_outline_color", Color(0.1, 0.09, 0.12, 0.55))
		top.add_child(l)
	_caption = k.panel("panel", 14)
	k.tilt(_caption, -0.5)
	_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_caption.size_flags_horizontal = SIZE_SHRINK_CENTER
	var below := k.col(0)
	below.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	below.grow_vertical = GROW_DIRECTION_BEGIN
	below.offset_bottom = -40
	below.offset_top = -40
	add_child(below)
	below.add_child(_caption)
	var v := k.col(8)
	_caption.add_child(v)
	_remark = k.label("", 1, "text", true)
	_remark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_remark)
	_line = Control.new()
	_line.custom_minimum_size = Vector2(470, 24)
	_line.size_flags_horizontal = SIZE_SHRINK_CENTER
	_line.mouse_filter = MOUSE_FILTER_IGNORE
	_line.draw.connect(_draw_line)
	v.add_child(_line)
	var hint := k.label(texts.skip, -3, "#ffffff")
	hint.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = GROW_DIRECTION_BEGIN
	hint.grow_vertical = GROW_DIRECTION_BEGIN
	hint.offset_right = -20
	hint.offset_bottom = -14
	hint.offset_left = -20
	hint.offset_top = -14
	hint.add_theme_constant_override("outline_size", 7)
	hint.add_theme_color_override("font_outline_color", Color(0.1, 0.09, 0.12, 0.5))
	add_child(hint)

## The way so far, from the old name to the new one.
func _draw_line() -> void:
	var font: Font = k.bold
	var px := int(k.s.size) - 2
	var a := font.get_string_size(_names[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 12.0
	var b := _line.size.x - font.get_string_size(_names[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - 12.0
	_line.draw_string(font, Vector2(0, 17), _names[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px, k.c("muted"))
	_line.draw_string(font, Vector2(b + 12.0, 17), _names[1], HORIZONTAL_ALIGNMENT_LEFT, -1, px, k.c("accent_text"))
	var far := lerpf(a, b, along(time) / along(SECONDS))
	var x := a + 5.0
	while x < b:
		_line.draw_circle(Vector2(x, 12), 2.6, k.c("accent") if x < far else Color(k.c("muted"), 0.45), true, -1.0, true)
		x += 11.0
	_line.draw_circle(Vector2(far, 12), 8.0, k.c("accent"), true, -1.0, true)
	_line.draw_circle(Vector2(far, 12), 3.4, k.c("on_accent"), true, -1.0, true)

## How far the ride got after some seconds: it starts slowly, and stops in front of the new door.
static func along(t: float) -> float:
	const UP := 1.5
	const DOWN := 1.9
	var top := (Road.LONG - 1.6 * Road.BIG) / (SECONDS - 0.5 - UP * 0.5 - DOWN * 0.5)
	t = clampf(t, 0.0, SECONDS - 0.5)
	var out := minf(t, UP) * minf(t, UP) / (2.0 * UP) + maxf(0.0, t - UP)
	var late := maxf(0.0, t - (SECONDS - 0.5 - DOWN))
	return (out - late * late / (2.0 * DOWN)) * top

## Shows one moment of the ride.
func show_moment(t: float, delta := 0.0) -> void:
	time = t
	var speed := (along(t + 0.05) - along(t - 0.05)) / 0.1
	var push := ((along(t + 0.2) - along(t)) - (along(t) - along(t - 0.2))) / 0.04 / 8.0
	road.drive(along(t), speed, push, delta)
	# The camera looks ahead first, and lets the car catch up when it stops.
	var part := t / SECONDS
	var x: float = road.lead.position.x + lerpf(2.6, -0.4, smoothstep(0.0, 1.0, part)) - 3.2 * float(not road.others.is_empty()) * smoothstep(0.1, 0.4, part) * (1.0 - smoothstep(0.7, 1.0, part))
	var back := lerpf(14.0, 18.0, sin(minf(part * 1.25, 1.0) * PI)) + 3.5 * float(not road.others.is_empty())
	var pan := 0.05 * sin(part * PI * 2.0)
	stage.camera.position = Vector3(x - pan * 10.0, 3.6 + 0.9 * sin(part * PI), back)
	stage.camera.look_at_from_position(stage.camera.position, Vector3(x, 1.55 + 1.0 * sin(part * PI), 0))
	var n := mini(int(t / (SECONDS * 0.5)), 1)
	if n != _shown:
		_shown = n
		_remark.text = _remarks[n]
		if n > 0:
			_remark.modulate.a = 0.0
			_remark.create_tween().tween_property(_remark, "modulate:a", 1.0, 0.25)
	_line.queue_redraw()
	var open := minf(smoothstep(0.0, OPEN, t), smoothstep(SECONDS, SECONDS - OPEN, t))
	_hole.set_shader_parameter("open", open)
	var at := stage.on_screen(road.lead.position + Vector3(0, 1.2, 0)) / maxf(1.0, size.x) if size.x > 0.0 else Vector2(0.5, 0.3)
	_hole.set_shader_parameter("middle", at)
	_hole.set_shader_parameter("ratio", size.y / maxf(1.0, size.x))

func _process(delta: float) -> void:
	if _over: return
	# A slow frame makes the ride longer instead of jumpy.
	time += minf(delta, 0.05)
	if time >= SECONDS: _finish()
	else: show_moment(time, minf(delta, 0.05))

func skip() -> void:
	# A click that was meant for the button before should not skip the whole ride.
	if _over or Time.get_ticks_msec() - _born < 350: return
	_finish()

func _finish() -> void:
	_over = true
	time = SECONDS
	_hole.set_shader_parameter("open", 0.0)
	# One frame for the cover to show, then the new room may take its time.
	await get_tree().process_frame
	await get_tree().process_frame
	arrived.emit()

func fade_out() -> void:
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	stage.visible = false
	for c in get_children(): if c != _cover: c.visible = false
	var t := create_tween()
	t.tween_interval(0.15)
	t.tween_method(func(v: float): _hole.set_shader_parameter("open", v), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
	t.tween_callback(queue_free)

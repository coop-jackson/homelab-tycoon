extends Control
## The city map: every place the lab can live in, where you are, where you were and what comes next.
## You buy a place here and travel there. Opened by moving.gd, texts are in data/city.json.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Drawer := preload("res://src/ui/drawer.gd")
const MapView := preload("res://src/ui/map_view.gd")
const Confetti := preload("res://src/ui/confetti.gd")
const City := preload("res://src/world/city_model.gd")
const Stage := preload("res://src/world/stage.gd")

signal close_pressed
signal travel_pressed(index: int)
signal bought                             ## for the sound

const PITCH := 0.86
const DISTANCE := 72.0
const MOST := 3.6                         ## how far one can zoom in
const MIDDLE := Vector2(0.4, -0.5)
const CARD := 372.0

var sim: Sim
var k: UiKit
var stage: Stage
var city: City
var picked := ""                          ## the place on the card, "" when there is none
var _area := Rect2()                      ## the part of the screen the map fills
var _ink: Control                         ## the dotted road and the ring around a place, drawn over the city
var _pins := {}
var _card: Control
var _worlds: Control                      ## offices in other cities
var _site := ""
var _settling_world := 0
var _head: Control
var _bar: Control
var _money: Label
var _over := ""                           ## the place under the mouse
var _springs := {}                        ## place id -> [how far it is lifted, speed, how pale it is]
var _door: Control                        ## the button of the lab that opened the map
var _exit: Button                         ## leads back, at the same spot
var _focus := MIDDLE
var _near := 1.0
var _zoom := 1.0                          ## 1 shows the whole city
var _view := MIDDLE                       ## what is in the middle once somebody has zoomed in or dragged
var _own_view := false                    ## the player has moved the map
var _drag := Vector2.INF                  ## where the left button went down, INF while it is up
var _dragging := false
var _calm := 0.0                          ## the map does not sway while it is dragged
var _roads := []                          ## one line of points for every move, and one for the next
var _clock := 0.0
var _live := []
var _frames := []
var _settling := 0                        ## frames until the card has found its height

## The stage with the finished city on it. This takes a moment, so moving.gd builds it ahead of time and keeps it.
static func build(style: Dictionary, season: String, quality: String) -> Stage:
	var on := Stage.new()
	on.setup(style, quality, DISTANCE * 1.9)
	on.camera.fov = 20.0
	on.camera.near = 6.0
	on.camera.far = 220.0
	var model := City.new()
	model.name = "City"
	on.view.add_child(model)
	model.setup(style, season)
	on.weather(model, Vector3.ZERO, Vector3(46, 7, 34), 1.5)
	return on

## Gives the stage back before the map goes away.
func give_back() -> Stage:
	for f in _frames: f.queue_free()
	_frames.clear()
	for id in city.places: city.lift(id, 0.0)
	remove_child(stage)
	return stage

func setup(p_sim: Sim, style: Dictionary, quality: String, nights: bool, ready: Stage = null) -> void:
	sim = p_sim
	k = UiKit.new(style)
	theme = k.theme
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	stage = ready if ready else build(style, sim.season().id, quality)
	add_child(stage)
	city = stage.view.get_node("City")
	stage.light(city, city.glowing, fposmod(sim.hours, 24.0), nights)
	_ink = Control.new()
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.draw.connect(_draw_ink)
	add_child(_ink)
	_build_frame()
	for i in city.places.size():
		var b := Button.new()
		b.focus_mode = FOCUS_NONE
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.pressed.connect(UiKit._pressed)
		b.pressed.connect(pick.bind(city.places[i]))
		b.offset_transform_enabled = true
		b.offset_transform_pivot_ratio = Vector2(0.5, 1.0)
		b.mouse_entered.connect(func(): _point_at(city.places[i]))
		b.mouse_exited.connect(func(): if _over == city.places[i]: _point_at(""))
		add_child(b)
		_pins[city.places[i]] = b
		_springs[city.places[i]] = [0.0, 0.0, 1.0 if state(city.places[i]) == "later" else 0.0]
	sim.economy_changed.connect(_refresh)
	resized.connect(_arrange)
	_refresh()
	_arrange()
	gui_input.connect(_on_input)
	mouse_exited.connect(_point_at.bind(""))
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)

## here, ready (yours, not moved in), sale, later or past
func state(id: String) -> String:
	var i: int = city.places.find(id)
	if i < sim.room: return "past"
	if i == sim.room: return "here"
	if i <= sim.owned_room: return "ready"
	return "sale" if i == sim.room + 1 else "later"

## The place to look at first: where you can go next, or home.
func suggested() -> String:
	return city.places[mini(sim.room + 1, city.places.size() - 1)]


# --- Frame ----------------------------------------------------------------------------------------

func _build_frame() -> void:
	var info: Dictionary = Content.table("city")
	var back := func(): close_pressed.emit()
	var backdrop := Panel.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = k.c("panel") if k.design != "os" else Color(k.style.bg_bottom).darkened(0.25)
	backdrop.add_theme_stylebox_override("panel", fill)
	add_child(backdrop)
	move_child(backdrop, 0)
	_money = k.label("", 1, "text", true)
	var tools := k.row(10)
	tools.add_child(k.icon("dollar-sign", 18, "good"))
	tools.add_child(_money)
	tools.add_child(VSeparator.new())
	tools.add_child(k.label("Day %d, %02d:00" % [sim.day(), int(sim.hours) % 24], -1, "muted", true))
	if sim.room_data().tier >= 6:
		tools.add_child(k.button("Other cities", toggle_world, "normal", "globe", "Your offices around the world"))
	match k.design:
		"os":
			var window := PanelContainer.new()
			window.add_theme_stylebox_override("panel", k.box("panel", -1, 0))
			window.mouse_filter = MOUSE_FILTER_IGNORE
			var v := k.col(0)
			window.add_child(v)
			v.add_child(k.title_bar("City map: %s" % info.name, "flag", back))
			v.add_child(k.gap())
			var foot := MarginContainer.new()
			for side in ["left", "right"]: foot.add_theme_constant_override("margin_" + side, 14)
			for side in ["top", "bottom"]: foot.add_theme_constant_override("margin_" + side, 6)
			var r := k.row(12)
			foot.add_child(r)
			r.add_child(k.gap())
			r.add_child(tools)
			v.add_child(foot)
			v.get_child(1).size_flags_vertical = SIZE_EXPAND_FILL
			window.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 14)
			_head = window
			move_child(stage, -1)
			add_child(window)
			move_child(window, 1)
		"slim":
			var bar := k.panel("panel", 8, 0)
			bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
			bar.offset_bottom = 60
			var r := k.row(14)
			bar.add_child(r)
			r.add_child(k.icon("flag", 22, "accent"))
			r.add_child(k.label(info.name, 6, "text", true))
			r.add_child(k.gap())
			r.add_child(tools)
			_head = bar
			add_child(bar)
		"notebook":
			var page := Control.new()
			page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			page.mouse_filter = MOUSE_FILTER_IGNORE
			k.page_lines(page)
			add_child(page)
			move_child(page, 1)
			var r := k.row(14)
			r.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
			r.offset_left = 60
			r.offset_right = -30
			r.offset_top = 14
			r.offset_bottom = 66
			r.add_child(k.label(info.name, 16, "text", true))
			r.add_child(k.gap())
			r.add_child(tools)
			_head = r
			add_child(r)
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://shaders/sketch.gdshader")
			paint.set_shader_parameter("paper", k.c("panel"))
			paint.set_shader_parameter("dark", 0.6 if k.style.has("window") else 0.0)
			stage.material = paint
		_:
			var title := k.panel("panel", 14)
			title.position = Vector2(20, 20)
			var v := k.col(0)
			title.add_child(v)
			v.add_child(k.label(info.name, 11, "text", true))
			_head = title
			add_child(title)
			_bar = k.panel("panel", 8)
			var r := k.row(12)
			_bar.add_child(r)
			r.add_child(tools)
			_bar.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
			_bar.grow_horizontal = GROW_DIRECTION_BEGIN
			_bar.offset_left = -20
			_bar.offset_right = -20
			_bar.offset_top = 20
			add_child(_bar)

func _arrange() -> void:
	var s := size
	match k.design:
		"os": _area = Rect2(22, 54, s.x - 44, s.y - 54 - 60)
		"slim": _area = Rect2(0, 60, s.x, s.y - 60)
		"notebook": _area = Rect2(62, 84, s.x - 62 - 30, s.y - 84 - 30)
		_: _area = Rect2(Vector2.ZERO, s)
	stage.fit(_area)
	_ink.position = _area.position
	_ink.size = _area.size
	_ink.clip_contents = true
	_place_card()
	if is_instance_valid(_worlds): _worlds.position = (s - _worlds.size) * 0.5
	_look(1000.0)


## The button that opened the map turns into the one that leads back, so a second click there closes it again.
func put_exit(door: Control) -> void:
	_door = door
	var spot := _exit_spot()
	_exit = k.button("", func(): close_pressed.emit(), "accent", "", "Back to the lab (M)")
	_exit.custom_minimum_size = spot.size
	var v: BoxContainer = k.col(2) if spot.size.y > 55.0 else k.row(8)
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_exit.add_child(v)
	var i := k.icon("house", 25 if spot.size.y > 55.0 else 21, "on_accent")
	i.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(i)
	if spot.size.x > 60.0:
		var l := k.label("Lab", -3 if spot.size.y > 55.0 else -2, "on_accent", true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	add_child(_exit)

## A new game has no such button yet. The key still opens the map.
func _exit_spot() -> Rect2:
	if is_instance_valid(_door) and _door.visible and _door.size.x > 0.0: return Rect2(_door.global_position, _door.size)
	return Rect2(size.x * 0.5 - 44.0, size.y - 90.0, 88.0, 64.0)


# --- Camera, pins and the road --------------------------------------------------------------------

func _look(delta: float) -> void:
	var at := MIDDLE
	var near := 1.0
	if _own_view:
		at = _view
		near = 1.0 / _zoom
	elif picked != "":
		var spot := City.seen(city.spot(picked))
		var side := signf(_card_side())
		at = MIDDLE.lerp(spot, 0.3) + Vector2(side * 2.6, 0)
		near = 0.88
	var step := 1.0 - exp(-delta * (22.0 if _dragging else 9.0 if _own_view else 4.0))
	_calm = move_toward(_calm, 1.0 if _dragging else 0.0, delta * 4.0)
	_focus = _focus.lerp(at, step)
	_near = lerpf(_near, near, step)
	var mouse := (get_local_mouse_position() / size - Vector2(0.5, 0.5)).clampf(-0.5, 0.5) if size.x > 0.0 and get_window().has_focus() else Vector2.ZERO
	mouse *= (1.0 - _calm) * _near
	_aim(_focus, _near, mouse)

func _aim(at: Vector2, near: float, sway := Vector2.ZERO) -> void:
	# On a tall screen the camera steps back, so that both ends of the city stay in view.
	var wide := maxf(1.0, 1.72 / maxf(0.2, _area.size.x / maxf(1.0, _area.size.y)))
	var yaw := City.YAW - sway.x * 0.03
	var pitch := PITCH + sway.y * 0.02
	var f := City.flat(at)
	stage.camera.look_at_from_position(f + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * DISTANCE * near * wide, f)

## The point of the ground, as seen on the map, below a point of the screen.
func _ground(at: Vector2) -> Vector2:
	var spot := (at - stage.position) * stage._scale
	var from := stage.camera.project_ray_origin(spot)
	var dir := stage.camera.project_ray_normal(spot)
	return City.seen(from - dir * (from.y / minf(dir.y, -0.01)))

## Zooms in (more than 1) or out, and keeps the place under the mouse where it is.
func zoom(by: float, toward := Vector2.INF) -> void:
	if not _own_view:
		if by <= 1.0 and picked == "": return      # Farther out there is nothing.
		_own_view = true
		_view = _focus
		_zoom = 1.0 / _near
	var here := stage.camera.global_transform
	_aim(_view, 1.0 / _zoom)
	var spot := _ground(toward) if toward != Vector2.INF else Vector2.ZERO
	_zoom = clampf(_zoom * by, 1.0, MOST)
	if toward != Vector2.INF:
		for n in 3:
			_aim(_view, 1.0 / _zoom)
			_view += spot - _ground(toward)
	stage.camera.global_transform = here
	_keep_in()
	if _zoom <= 1.001 and by < 1.0 and picked == "":
		_zoom = 1.0      # All the way out is where it began.
		_own_view = false

func pan(by: Vector2) -> void:
	if not _own_view:
		_own_view = true
		_view = _focus
		_zoom = 1.0 / _near
	_view += by
	_keep_in()

func _keep_in() -> void:
	var room := Vector2(4.5, 3.0) + Vector2(19.0, 12.0) * (1.0 - 1.0 / _zoom)
	_view = _view.clamp(MIDDLE - room, MIDDLE + room)

func _process(delta: float) -> void:
	_clock += delta
	_look(delta)
	if _exit: _exit.position = _exit_spot().position
	if _settling > 0 and is_instance_valid(_card):
		# Text that wraps needs a moment to know how tall it is.
		_settling -= 1
		_put_card()
	if _settling_world > 0 and is_instance_valid(_worlds):
		_settling_world -= 1
		_worlds.reset_size()
		_worlds.position = (size - _worlds.size) * 0.5
	_money.text = Sim.commas(floorf(maxf(0.0, sim.money)))
	for id in _pins:
		var b: Button = _pins[id]
		var now := state(id)
		var spring := _step_spring(id, now, delta)
		# The label stays where it is, or it would run away from the mouse. The house comes up to it.
		var at := stage.on_screen(city.spot(id) + Vector3(0, city.tops[id] + 0.25, 0))
		var hop := 0.0
		if now == "ready" or (now == "sale" and sim.money >= sim.next_room().price): hop = absf(sin(_clock * 3.2)) * 8.0
		b.position = Vector2(at.x - b.size.x * 0.5, at.y - b.size.y - 12.0 - hop).clamp(_area.position + Vector2(6, 6), _area.end - b.size - Vector2(6, 6))
		var lit: bool = id == _over or id == picked
		var mat: ShaderMaterial = city.materials[id]
		var glee: float = mat.get_shader_parameter("glee") if mat.get_shader_parameter("glee") != null else 0.0
		mat.set_shader_parameter("glee", lerpf(glee, 0.8 if id == _over else 0.3 if lit else 0.0, 1.0 - exp(-delta * 10.0)))
		b.offset_transform_scale = Vector2.ONE * (1.0 + 0.1 * spring)
		b.z_index = 1 if lit else 0
		# A pin behind the card would only peek out at its edge.
		var hidden := [_card, _worlds].any(func(c): return is_instance_valid(c) and c.get_rect().intersects(b.get_rect()))
		# From close up, places outside the picture have no pin.
		if _near < 0.85 and not _area.grow(10.0).has_point(at): hidden = true
		b.modulate.a = move_toward(b.modulate.a, 0.0 if hidden else 1.0, delta * 6.0)
		b.mouse_filter = MOUSE_FILTER_IGNORE if hidden else MOUSE_FILTER_STOP
	for update in _live: update.call()
	_ink.queue_redraw()

## A place under the mouse jumps up and gets some of its color, also one that comes later.
func _step_spring(id: String, now: String, delta: float) -> float:
	var s: Array = _springs[id]
	var goal := 1.0 if id == _over else 0.4 if id == picked else 0.0
	var dt := minf(delta, 0.03)
	s[1] += ((goal - s[0]) * 330.0 - s[1] * 19.0) * dt
	s[0] += s[1] * dt
	city.lift(id, s[0])
	s[2] = lerpf(s[2], (0.35 if goal > 0.0 else 1.0) if now == "later" else 0.0, 1.0 - exp(-delta * 9.0))
	city.materials[id].set_shader_parameter("asleep", s[2])
	return s[0]

func _point_at(id: String) -> void:
	if id == _over: return
	_over = id
	_mark()
	if id != "": UiKit.touch(self)

## Left opens a place, or puts the card away on empty ground. Dragging moves the map, the wheel zooms. Right puts the card away.
func _on_input(e: InputEvent) -> void:
	if is_instance_valid(_worlds):
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: toggle_world()
		return
	if not e is InputEventMouse: return
	if e is InputEventMouseMotion and _drag != Vector2.INF:
		if not e.button_mask & MOUSE_BUTTON_MASK_LEFT: _drag = Vector2.INF
		elif _dragging or e.position.distance_to(_drag) > 7.0:
			if _dragging: pan(_ground(e.position - e.relative) - _ground(e.position))
			_dragging = true
			_point_at("")
			mouse_default_cursor_shape = CURSOR_DRAG
			return
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(1.16 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.16, e.position)
		return
	var id := _under(e.position)
	_point_at(id)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if id != "" else CURSOR_ARROW
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag = e.position
			_dragging = false
		else:
			var moved := _dragging or _drag == Vector2.INF
			_drag = Vector2.INF
			_dragging = false
			if moved: return
			if id != "": UiKit._pressed()
			pick(id)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT and picked != "": pick("")

## The place at a point of the screen, "" for none.
func _under(at: Vector2) -> String:
	if not _area.has_point(at): return ""
	for i in range(city.places.size() - 1, -1, -1):
		var id: String = city.places[i]
		var b: AABB = city.bounds[id]
		var shape := PackedVector2Array()
		for n in 8: shape.append(stage.on_screen(b.get_endpoint(n)))
		if Geometry2D.is_point_in_polygon(at, Geometry2D.convex_hull(shape)): return id
	return ""

func _draw_ink() -> void:
	var tone := k.c("accent")
	for i in _roads.size():
		var past := i < sim.room
		var line := PackedVector2Array()
		for p in _roads[i]: line.append(stage.on_screen(p) - _ink.position)
		_dots(line, tone, past)
	# The little tail that ties a pin to its roof.
	for id in _pins:
		var b: Button = _pins[id]
		if b.modulate.a < 0.5: continue
		var tip := stage.on_screen(city.spot(id) + Vector3(0, city.tops[id] + 0.1, 0)) - _ink.position
		var foot := Vector2(clampf(tip.x, b.position.x - _ink.position.x + 14, b.position.x - _ink.position.x + b.size.x - 14), b.position.y - _ink.position.y + b.size.y - 1.0)
		if tip.y > foot.y: _ink.draw_colored_polygon(PackedVector2Array([foot + Vector2(-8, 0), foot + Vector2(8, 0), tip]), (b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color)

## Footprints of the journey: solid for what is done, marching ahead for what comes next.
func _dots(line: PackedVector2Array, tone: Color, done: bool) -> void:
	var gap := 13.0
	var along := gap * 0.5 if done else fmod(_clock * 16.0, gap)
	for i in range(1, line.size()):
		var a := line[i - 1]
		var long := a.distance_to(line[i])
		while along < long:
			var at := a.lerp(line[i], along / long)
			_ink.draw_circle(at, 5.0 if done else 4.2, Color(1, 1, 1, 0.92 if done else 0.65), true, -1.0, true)
			_ink.draw_circle(at, 3.2 if done else 2.4, tone if done else Color(tone, 0.75), true, -1.0, true)
			along += gap
		along -= long


# --- Pins -----------------------------------------------------------------------------------------

func _refresh() -> void:
	_roads.clear()
	for i in mini(sim.room + 1, city.places.size() - 1): _roads.append(city.route(city.places[i], city.places[i + 1]))
	for id in _pins: _dress_pin(id)
	_mark()
	if picked != "": _show_card()
	if is_instance_valid(_worlds): _show_world()

## Lines of light around home, around the place on the card and around the one under the mouse.
func _mark() -> void:
	for f in _frames: f.queue_free()
	_frames.clear()
	for id in city.places:
		if id in [picked, _over] or state(id) == "here":
			_frames.append(city.frame(id, k.c("good" if state(id) == "ready" else "accent" if state(id) != "later" else "muted")))

func _dress_pin(id: String) -> void:
	var b: Button = _pins[id]
	for c in b.get_children():
		b.remove_child(c)
		c.queue_free()
	var room: Dictionary = Content.rooms()[city.places.find(id)]
	var now := state(id)
	var can: bool = now == "sale" and sim.money >= room.price
	var look: Array = {"here": ["accent", "on_accent", "house", "You live here"], "ready": ["good", "", "key-round", "Yours. Ready to move in"],
		"sale": ["panel", "text", "dollar-sign", "$%s" % Sim.commas(room.price)], "later": ["panel2", "muted", "lock", ""], "past": ["panel", "muted", "heart", _lived(id)]}[now]
	var ink := look[1] as String
	if ink == "": ink = "#ffffff" if k.c("good").get_luminance() < 0.45 else "#1f2a30"
	var st := StyleBoxFlat.new()
	st.bg_color = k.c(look[0])
	if now == "later": st.bg_color = Color(st.bg_color.lerp(Color("#8d9196"), 0.12), 0.94)
	st.set_corner_radius_all(int(minf(k.s.radius, 12.0)))
	st.shadow_size = 6
	st.shadow_color = Color(0, 0, 0, 0.22)
	st.shadow_offset = Vector2(0, 2)
	if can:
		st.set_border_width_all(3)
		st.border_color = k.c("accent")
	for s in ["normal", "hover", "pressed"]:
		var part := st.duplicate() as StyleBoxFlat
		if s == "hover": part.bg_color = part.bg_color.lightened(0.1) if part.bg_color.get_luminance() < 0.7 else part.bg_color.darkened(0.05)
		b.add_theme_stylebox_override(s, part)
	var r := k.row(7)
	r.position = Vector2(11, 6)
	b.add_child(r)
	r.add_child(k.icon(look[2], 20 if now != "later" else 15, ink if now != "sale" else "accent"))
	var v := k.col(-3)
	r.add_child(v)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(k.label(room.name, -1 if now != "later" else -2, ink, true))
	if look[3] != "":
		var line := k.label(look[3], -3, ink if now != "sale" else ("accent" if can else "muted"), now == "sale")
		v.add_child(line)
	b.custom_minimum_size = r.get_combined_minimum_size() + Vector2(23, 12)
	b.reset_size()
	r.size = r.get_combined_minimum_size()

func _lived(id: String) -> String:
	var days := sim.days_in(city.places.find(id))
	if days.is_empty(): return "You lived here"
	return "Home on day %d" % days[0] if days[0] == days[1] else "Home from day %d to %d" % days


# --- Card -----------------------------------------------------------------------------------------

func pick(id: String) -> void:
	if picked == id and id != "": return
	picked = id
	_mark()
	if id != "" and _own_view:
		_view = City.seen(city.spot(id)) + Vector2(signf(_card_side()) * 5.0 / _zoom, 0)
		_keep_in()
	if id == "":
		if is_instance_valid(_card): _card.queue_free()
		_card = null
		_live.clear()
		return
	_show_card()
	_card.modulate.a = 0.0
	_card.create_tween().tween_property(_card, "modulate:a", 1.0, 0.16)

## The card stands on the side of the map where the place is not. 1 is right.
func _card_side() -> float:
	return -1.0 if city.places.find(picked) >= 3 else 1.0

func _place_card() -> void:
	if not is_instance_valid(_card): return
	_settling = 3
	_put_card()

func _put_card() -> void:
	_card.reset_size()
	var x := _area.end.x - CARD - 22.0 if _card_side() > 0.0 else _area.position.x + 22.0
	var top := _area.position.y + 18.0
	if k.design == "cards": top += 84.0
	_card.position = Vector2(x, clampf(_area.get_center().y - _card.size.y * 0.5, top, maxf(top, _area.end.y - _card.size.y - 18.0)))

func _show_card() -> void:
	if is_instance_valid(_card):
		remove_child(_card)
		_card.queue_free()
	_live.clear()
	var i: int = city.places.find(picked)
	var room: Dictionary = Content.rooms()[i]
	var info: Dictionary = Content.table("city").places[picked]
	var now := state(picked)
	var here := sim.room_data()
	var f := k.frame(room.name, "house", "panel", 18)
	_card = f.panel
	_card.custom_minimum_size.x = CARD
	add_child(_card)
	var v: VBoxContainer = f.body
	v.add_theme_constant_override("separation", 9)
	var head := k.row(8)
	v.add_child(head)
	head.add_child(k.label(room.name, 9, "text", true))
	head.add_child(k.gap())
	head.add_child(_badge(now))
	if now == "past":
		var days := sim.days_in(i)
		v.add_child(k.label("Day %d to %d" % [days[0], days[1]] if not days.is_empty() else "Your old place", -1, "muted"))
		_place_card()
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var boost: float = 1.0 + sim.perk("power_boost")
	var ahead := i > sim.room
	_fact(grid, "move", "%d x %d" % [room.size[0], room.size[1]], "tiles of floor" if not ahead else "tiles, now %d x %d" % [here.size[0], here.size[1]])
	_fact(grid, "zap", Drawer.with_unit(room.power * boost, "W"), "power" if not ahead else "power, now %s" % Drawer.with_unit(here.power * boost, "W"))
	_fact(grid, "thermometer", Drawer.with_unit(room.cooling, "W"), "cooling" if not ahead else "cooling, now %s" % Drawer.with_unit(here.cooling, "W"))
	_fact(grid, "dollar-sign", "$%s" % Sim.commas(room.rent), "rent a day" if not ahead else "rent, now $%s" % Sim.commas(here.rent))
	if i == sim.room + 1:
		if room.power_price != here.power_price:
			v.add_child(k.chip("zap", "Power costs $%s a day per kW there, now $%s" % [Sim.commas(room.power_price), Sim.commas(here.power_price)]))
		var after := after_move(sim)
		if after[0] != "": v.add_child(k.label(after[0], -1, after[1], true, true))
	if ahead:
		var list := news(room.tier)
		var line := k.row(6)
		v.add_child(line)
		line.add_child(k.label("Unlocks", -2, "muted", true))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 12)
		flow.add_theme_constant_override("v_separation", 3)
		v.add_child(flow)
		for n in mini(5, list.size()): flow.add_child(k.chip(list[n][0], list[n][1], "text"))
		if list.size() > 5: flow.add_child(k.chip("plus", "%d more" % (list.size() - 5)))
	match now:
		"here":
			_action(v, "You are here", Callable(), "normal", "house").disabled = true
		"ready":
			_action(v, "Travel there", func(): travel_pressed.emit(i), "accent", "key-round")
		"sale":
			var b := _action(v, "Buy for $%s" % Sim.commas(room.price), _buy, "accent", "key-round")
			var far := k.bar("accent", 6)
			far.warn_at = 9.0
			v.add_child(far)
			var note := _small("")
			v.add_child(note)
			_live.append(func():
				b.disabled = sim.money < room.price
				far.visible = b.disabled
				far.put(clampf(sim.money, 0.0, room.price), room.price)
				note.text = "You need $%s more." % Sim.commas(ceilf(room.price - sim.money)) if b.disabled else ""
				note.visible = b.disabled)
			_live[-1].call()
		"later":
			_action(v, "Not yet", Callable(), "normal", "lock").disabled = true
			v.add_child(_small("The %s comes first" % Content.rooms()[i - 1].name.to_lower()))
	_place_card()

func _badge(now: String) -> Control:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	var tone := k.c({"here": "accent", "ready": "good", "sale": "meter", "later": "muted", "past": "muted"}[now])
	st.bg_color = Color(tone, 0.16)
	st.set_corner_radius_all(9 if k.s.radius > 0 else 0)
	st.content_margin_left = 9
	st.content_margin_right = 9
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", st)
	p.size_flags_vertical = SIZE_SHRINK_CENTER
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_child(k.label({"here": "Home", "ready": "Yours", "sale": "For sale", "later": "Later", "past": "Old home"}[now], -3, "text", true))
	return p

func _fact(grid: Control, icon_name: String, value: String, what: String) -> void:
	var p := k.panel("panel2", 8, 8, false)
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	p.mouse_filter = MOUSE_FILTER_IGNORE
	var r := k.row(8)
	p.add_child(r)
	r.add_child(k.icon(icon_name, 18, "accent"))
	var v := k.col(-3)
	r.add_child(v)
	v.add_child(k.label(value, 0, "text", true))
	v.add_child(k.label(what, -3, "muted"))
	grid.add_child(p)

func _action(parent: Control, text: String, what: Callable, kind: String, icon_name: String) -> Button:
	var b := k.button(text, what, kind, icon_name)
	b.custom_minimum_size.y = 48
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", int(k.s.size) + 2)
	parent.add_child(b)
	return b

func _small(text: String) -> Label:
	var l := k.label(text, -3, "muted", false, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## What the lab would earn in the next place: [text, color], or ["", ""] when there is nothing to say.
static func after_move(sim: Sim) -> Array:
	# An outage would make it look far worse than it is.
	if (sim.units.is_empty() and sim.leases.is_empty()) or not sim.incidents.is_empty(): return ["", ""]
	var net := sim.net_after_move()
	return ["Your lab would earn about $%s a day there." % Sim.commas(net), "good"] if net >= 0.0 else ["Your lab would lose about $%s a day there. Earn a little more first." % Sim.commas(-net), "bad"]

## What a room of this size opens: [icon, name], one of each kind first.
static func news(tier: int) -> Array:
	var kinds := []
	for table in [["package", Content.table("furniture")], ["cpu", Content.hardware()], ["users", Content.staff()], ["wrench", Content.upgrades()], ["heart", Content.decor()]]:
		kinds.append((table[1] as Dictionary).values().filter(func(e): return e.tier == tier).map(func(e): return [table[0], e.name]))
	kinds.insert(3, Content.internet().filter(func(p): return p.tier == tier).map(func(p): return ["wifi", p.name]))
	if tier == 6: kinds.push_front([["globe", "Offices in other cities"]])
	var out := []
	for n in 12:
		for list in kinds:
			if n < list.size(): out.append(list[n])
	return out


# --- Buying ---------------------------------------------------------------------------------------

func _buy() -> void:
	var id := picked
	if not sim.buy_place(): return
	bought.emit()
	var paper := Confetti.new()
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(paper)
	paper.burst(_pins[id].get_rect().get_center(), 110)
	# A stamp lands on the card.
	if not is_instance_valid(_card): return
	var stamp := k.panel("panel", 10)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(k.c("panel"), 0.86)
	st.set_border_width_all(4)
	st.border_color = k.c("bad")
	st.set_corner_radius_all(6)
	st.set_content_margin_all(8)
	st.content_margin_left = 18
	st.content_margin_right = 18
	stamp.add_theme_stylebox_override("panel", st)
	stamp.mouse_filter = MOUSE_FILTER_IGNORE
	stamp.add_child(k.label("SOLD", 14, "bad", true))
	add_child(stamp)
	stamp.reset_size()
	stamp.pivot_offset = stamp.size * 0.5
	stamp.position = _card.position + Vector2(_card.size.x - stamp.size.x - 12, 44)
	stamp.rotation = -0.18
	stamp.scale = Vector2.ONE * 2.6
	stamp.modulate.a = 0.0
	var t := stamp.create_tween()
	t.tween_property(stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(stamp, "modulate:a", 1.0, 0.12)
	t.tween_interval(1.5)
	t.tween_property(stamp, "modulate:a", 0.0, 0.5)
	t.tween_callback(stamp.queue_free)

## Keys while the map is open. Returns true when it used the key.
func key(code: Key) -> bool:
	match code:
		KEY_M: close_pressed.emit()
		KEY_ESCAPE:
			if is_instance_valid(_worlds): toggle_world()
			else: close_pressed.emit()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: zoom(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT: zoom(0.8)
		KEY_LEFT, KEY_RIGHT:
			var n: int = city.places.find(picked) + (1 if code == KEY_RIGHT else -1)
			pick(city.places[clampi(n, 0, city.places.size() - 1)])
		KEY_ENTER, KEY_KP_ENTER:
			if picked == "": return false
			if state(picked) == "sale": _buy()
			elif state(picked) == "ready": travel_pressed.emit(city.places.find(picked))
		_: return false
	return true


# --- Offices in other cities ----------------------------------------------------------------------

func toggle_world() -> void:
	if is_instance_valid(_worlds):
		_worlds.queue_free()
		_worlds = null
		return
	pick("")
	_show_world()

func _show_world() -> void:
	if is_instance_valid(_worlds):
		remove_child(_worlds)
		_worlds.queue_free()
	_settling_world = 3
	var f := k.frame("Other cities", "globe", "panel", 18)
	_worlds = f.panel
	_worlds.custom_minimum_size.x = minf(860.0, size.x - 80.0)
	add_child(_worlds)
	var v: VBoxContainer = f.body
	var head := k.row(10)
	v.add_child(head)
	head.add_child(k.label("The world", 9, "text", true))
	head.add_child(k.gap())
	head.add_child(k.button("Back to the city", toggle_world, "normal", "x"))
	var map := MapView.new()
	map.setup(k, sim.sites)
	map.custom_minimum_size.y = 380
	v.add_child(map)
	map.picked.connect(func(id): _site = id; _show_world.call_deferred())
	if _site == "":
		for id in Content.sites():
			if not sim.sites.has(id) and _site == "": _site = id
	if _site != "":
		var info: Dictionary = Content.sites()[_site]
		var r := k.row(14)
		v.add_child(r)
		var words := k.col(0)
		r.add_child(words)
		words.add_child(k.label(info.name, 3, "text", true))
		words.add_child(k.label(info.text, -1, "good", true, true))
		if sim.sites.has(_site): r.add_child(k.label("Open for business", 0, "good", true))
		else:
			var b := k.button("Open for $%s" % Sim.commas(sim.site_price()), func(): sim.open_site(_site), "accent", "key-round")
			b.custom_minimum_size.y = 46
			b.size_flags_vertical = SIZE_SHRINK_CENTER
			b.disabled = sim.money < sim.site_price()
			r.add_child(b)
	_worlds.reset_size()
	_worlds.position = (size - _worlds.size) * 0.5

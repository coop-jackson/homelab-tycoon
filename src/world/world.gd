extends SubViewportContainer
## The 3D view: builds the lab from the sim state, moves the camera, and turns clicks into placement.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const Styles := preload("res://src/world/styles.gd")
const Kit := preload("res://src/world/kit.gd")
const Models := preload("res://src/world/models.gd")
const Rooms := preload("res://src/world/rooms.gd")
const Atmosphere := preload("res://src/world/atmosphere.gd")
const Daylight := preload("res://src/world/daylight.gd")
const Cat := preload("res://src/world/cat.gd")
const People := preload("res://src/world/people.gd")
const Looks := preload("res://src/core/looks.gd")
const Outside := preload("res://src/world/outside.gd")
const PowerModels := preload("res://src/world/power_models.gd")
const Pieces := preload("res://src/world/pieces.gd")
const Dress := preload("res://src/world/dress.gd")
const Builtin := preload("res://src/world/builtin.gd")
const WallSpace := preload("res://src/world/wall_space.gd")
const Glow := preload("res://src/world/glow.gd")

signal selected(kind: String, uid: int)   ## kind: device, furniture, art or "" for nothing
signal touched                            ## the mouse came to something that can be clicked
signal cat_petted(at: Vector2)               ## screen position
signal person_said(text: String, who: Node3D) ## a line for a speech bubble above someone
signal placement_changed(type: String)    ## "" when placement ends
signal room_entered(room: Dictionary)      ## after moving to another room

const HEIGHTS := {"desk": 0.76, "shelf": 1.74, "mini_rack": 1.3, "open_rack": 2.0, "full_rack": 2.36, "fan": 1.25, "portable_ac": 0.9, "rack_ac": 2.15,
	"row_ac": 1.85, "generator": 1.25, "chiller": 1.35, "quantum": 2.3}

var sim: Sim
var kit: Kit
var season := ""           ## the one the room is decorated for
var quality := "high"      ## high, medium or low, from the settings
var style: Dictionary

var view: SubViewport
var camera: Camera3D
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _ground: MeshInstance3D
var daylight: Daylight
var outside: Outside      ## houses, streets, people and weather around the room
var tempo := 1             ## game speed, from 0 to 3
var _own_shown := ""       ## which panels and turbines stand outside, see power_models.gd
var _sites_shown := -1     ## how many offices the world map on the wall knows
var _room_root: Node3D
var _lab_root: Node3D
var _overlay: Node3D
var _walls := []
var _room_id := ""
var _nodes := {}          ## uid -> {node, sig, place, spin}
var _art_nodes := {}      ## uid -> {node, place}, for the pictures on the walls
var _backs := 0           ## counts how often something that came with the room moved
var _skin_shown := {}     ## what is on the walls and on the floor right now
var _trying := {}         ## {part, id, until}: a look from the shop that is only held up against the wall, see try_on()
var builtin: Builtin      ## what came with the room
var _wall_full := {}      ## the same grids with everything that came with the room, thrown away when one of them moves
var _wall_space := {}     ## what else is on each wall, see wall_space.gd. Read when somebody wants to hang something
var _wall_high := 2.6
var _cat: Cat
var people: People        ## the player's character and the employees

var controls := true      ## false while a menu is open
## The interface is laid out for 1600 x 900 and scaled to the window. The 3D picture uses the real
## window pixels, so it stays sharp. This is window pixels per interface pixel.
var pixel_scale := 1.0
var _mouse := Vector2.ZERO
var _mouse_moved := false

# Camera state. The real values glide toward the targets.
var yaw_target := PI / 4
var yaw := PI / 4
var pitch_target := 0.62
var pitch := 0.62
var dist_target := 11.5
var dist := 11.5
var focus_target := Vector3.ZERO
var focus := Vector3.ZERO
var side_shift := 0.0     ## set by the interface when a side panel covers part of the view
var _dragging := false
var _turning := false     ## the mouse has moved since the button went down, so this is no click
var _seen_from := Transform3D()   ## the camera when we last looked what is under the mouse
var _look_again := 0.0
var cursor := Input.CURSOR_ARROW
var _right_at := Vector2.INF      ## where the right button went down. A click there cancels, a drag turns the camera
var opening := 0.0        ## 1 is far away, 0 the usual view. See open_shot()
var spin := 0.0           ## set by the buttons on screen: -1 or 1 while they are held

# Placement state.
var mode := ""            ## "", furniture, device, move
var place_type := ""
var place_rot := 0
var move_uid := 0
var _ghost: Node3D
var _ghost_ok := false
var _ghost_tile := Vector2i.ZERO
var _ghost_spot := {}      ## where the held picture would hang: {wall, along, up}
var _slots := []          ## {uid, slot, node, pos}
var _hover_slot := -1
var selection := {"kind": "", "uid": 0}
var hovered := {"kind": "", "uid": 0}      ## also "cat" and "person", with a number below zero
var glow: Glow             ## the light around both

var _ghost_bad: StandardMaterial3D
var _marker: ShaderMaterial        ## free spots for hardware
var _marker_hot: ShaderMaterial    ## the one at the mouse


func setup(p_sim: Sim) -> void:
	sim = p_sim
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view = SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.positional_shadow_atlas_size = 2048
	view.handle_input_locally = false
	add_child(view)
	camera = Camera3D.new()
	camera.fov = 30.0
	view.add_child(camera)
	_env = WorldEnvironment.new()
	view.add_child(_env)
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(-0.92, 0.6, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 40.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.light_angular_distance = 1.2
	_sun.shadow_blur = 1.6
	view.add_child(_sun)
	daylight = Daylight.new(_sun)
	_lab_root = Node3D.new()
	view.add_child(_lab_root)
	_overlay = Node3D.new()
	view.add_child(_overlay)
	people = People.new()
	view.add_child(people)
	people.setup(sim, self)
	people.said.connect(func(text, who): person_said.emit(text, who))
	_ghost_bad = _flat(Color(1.0, 0.25, 0.2, 0.45))
	_marker = ShaderMaterial.new()
	_marker.shader = preload("res://shaders/marker.gdshader")
	_marker_hot = _marker.duplicate()
	_marker_hot.set_shader_parameter("color", Color(0.75, 1.0, 0.85))
	_marker_hot.set_shader_parameter("strength", 1.5)
	glow = Glow.new()
	view.add_child(glow)
	sim.layout_changed.connect(refresh)
	get_tree().root.size_changed.connect(_fit_window)
	_fit_window()

func _fit_window() -> void:
	var logical := get_viewport_rect().size
	pixel_scale = maxf(0.1, get_tree().root.get_stretch_transform().get_scale().x)
	scale = Vector2.ONE / pixel_scale
	size = logical * pixel_scale
	if glow: glow.pixels = pixel_scale

## Between interface positions and positions inside the 3D picture.
func to_view(screen: Vector2) -> Vector2:
	return screen * pixel_scale

func to_screen(at: Vector2) -> Vector2:
	return at / pixel_scale

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m

func apply_style(id: String) -> void:
	style = Styles.by_id(id)
	kit = Kit.new(style)
	season = sim.season().id
	kit.season = season
	kit.pet = sim.world.pet
	_fit_window()
	view.msaa_3d = Viewport.MSAA_4X
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(style.bg_bottom)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(style.ambient)
	e.ambient_light_energy = style.ambient_energy
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = style.exposure
	if style.ssao > 0.0:
		e.ssao_enabled = true
		e.ssao_intensity = style.ssao
		e.ssao_radius = 0.6
	if style.glow > 0.0:
		e.glow_enabled = true
		e.glow_intensity = style.glow
		e.glow_hdr_threshold = 1.05
		e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	Atmosphere.tune(e, style)
	Atmosphere.limit(e, view, quality)
	_env.environment = e
	camera.attributes = Atmosphere.lens(style) if quality == "high" else null
	_sun.light_color = Color(style.sun)
	_sun.light_energy = style.sun_energy
	material = Atmosphere.finish(style)
	for uid in _nodes:
		_nodes[uid].node.free()
	_nodes.clear()
	_room_id = ""
	refresh()

func refresh() -> void:
	if kit == null:
		return
	var room := sim.room_data()
	if _room_id != room.id:
		var moved := _room_id != ""
		_build_room(room)
		if moved: room_entered.emit(room)
	_paint()
	if _own_shown != str(sim.own_power):
		_own_shown = str(sim.own_power)
		PowerModels.show(kit, outside, sim.own_power, sim.room)
	var quiet := _nodes.is_empty()     # Nothing drops in when the whole lab is built at once.
	var alive := {}
	for f in sim.furniture:
		alive[f.uid] = true
		var place := "%s|%d|%d|%d" % [f.type, f.x, f.y, f.rot]
		var dark := sim.lab_down() and Models.Decor.needs_power(f.type)
		var sig := place + ("|off" if dark else "")
		if not _nodes.has(f.uid) or _nodes[f.uid].sig != sig:
			var n := Models.build_furniture(kit, f.type, not dark)
			n.transform = _furniture_transform(f.type, f.x, f.y, f.rot)
			if n is Models.Decor: n.live(self)
			_put(f.uid, n, sig, place, quiet)
			_nodes[f.uid].spin = n.find_children("Spin*", "Node3D", true, false)
		_fill_gaps(f)
		_dress(f)
	var holders := {}
	for f in sim.furniture:
		holders[f.uid] = f
	for d in sim.devices.values():
		alive[d.uid] = true
		var f: Dictionary = holders[d.holder]
		var state := "ok" if sim.device_online(d.uid) else ("off" if sim.lab_down() else "bad")
		var place := "%d|%d|%d|%d|%d" % [d.holder, d.slot, f.x, f.y, f.rot]
		var sig := place + "|" + state
		if not _nodes.has(d.uid) or _nodes[d.uid].sig != sig:
			_put(d.uid, _device_node(d.type, f, d.slot, state), sig, place, quiet)
	for uid in _nodes.keys():
		if not alive.has(uid):
			_drop(uid)
	if builtin.refresh():
		_wall_full = {}
		_backs += 1
	for uid in builtin.list:
		if not sim.builtin.gone(builtin.list[uid].id): alive[uid] = true
	_hang_pictures(alive, quiet)
	if selection.uid != 0 and not alive.has(selection.uid):
		select("", 0)
	if hovered.uid > 0 and not alive.has(hovered.uid):
		_set_hovered({"kind": "", "uid": 0})
		_mouse_moved = true
	_light_up(true)
	if mode == "device":
		_build_slots()

## Blank panels where a rack has a small gap.
func _fill_gaps(f: Dictionary) -> void:
	var gaps := Models.gaps(f.type, f.slots)
	if _nodes[f.uid].get("gaps", []) == gaps: return
	_nodes[f.uid].gaps = gaps
	var n: Node3D = _nodes[f.uid].node
	var old := n.get_node_or_null("Blanks")
	if old:
		n.remove_child(old)
		old.queue_free()
	if not gaps.is_empty(): n.add_child(Models.blanks(kit, f.type, gaps))
	_nodes[f.uid].erase("look")      # The new panels need the color, too.

## Adds or replaces the model of one object. It lands with a small bounce when it is new in this place.
func _put(uid: int, n: Node3D, sig: String, place: String, quiet: bool) -> void:
	var stays: bool = quiet or (_nodes.has(uid) and _nodes[uid].place == place)
	_drop(uid)
	_lab_root.add_child(n)
	_nodes[uid] = {"node": n, "sig": sig, "place": place, "spin": [], "rest": n.transform}
	if not stays:
		var rest := n.position
		n.position.y += 0.2
		n.create_tween().tween_property(n, "position", rest, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

## Pictures belong to their wall, so they hide together with it.
func _hang_pictures(alive: Dictionary, quiet: bool) -> void:
	for a in sim.art:
		alive[a.uid] = true
		var place := "%s|%.2f|%.2f" % [a.wall, a.along, a.up]
		if _art_nodes.has(a.uid) and _art_nodes[a.uid].place == place:
			var it: Dictionary = _art_nodes[a.uid]
			if it.backs != _backs:
				# A poster behind it came or went.
				it.backs = _backs
				it.rest.origin = _on_wall(a.type, a)
				it.node.position = it.rest.origin
			continue
		var fresh := not quiet and not _art_nodes.has(a.uid)
		if _art_nodes.has(a.uid): _art_nodes[a.uid].node.queue_free()
		var n := Pieces.painting(kit, a.type)
		_wall(a.wall).node.add_child(n)
		n.position = _on_wall(a.type, a)
		_art_nodes[a.uid] = {"node": n, "place": place, "rest": n.transform, "backs": _backs}
		if fresh:
			n.scale = Vector3.ONE * 1.12
			n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for uid in _art_nodes.keys():
		if not alive.has(uid):
			_art_nodes[uid].node.queue_free()
			_art_nodes.erase(uid)

## The color and the light of a rack or a desk.
func _dress(f: Dictionary) -> void:
	if not _nodes.has(f.uid): return
	var look := [f.get("paint", ""), f.get("strip", "")]
	if _trying.get("uid", 0) == f.uid: look[0 if _trying.part == "paint" else 1] = _trying.id
	if sim.lab_down(): look[1] = ""
	if _nodes[f.uid].get("look", ["", ""]) == look: return
	_nodes[f.uid].look = look
	Dress.apply(kit, _nodes[f.uid].node, f.type, look[0], look[1])

## Wallpaper and floor. Only their materials change, so everything else stays as it is.
func _paint() -> void:
	for part in kit.skin:
		var id: String = _trying.id if _trying.get("part", "") == part else sim.painter.used(part)
		if _skin_shown.get(part, "?") == id: continue
		_skin_shown[part] = id
		Rooms.dress(kit.skin[part], kit, _room_id, part, id)

## Shows a wallpaper, a floor, or the color of something (uid) for a moment. It goes away by itself when nobody asks for it again, so nothing can get stuck.
func try_on(part: String, id: String, uid := 0) -> void:
	if _trying.get("uid", uid) != uid: stop_trying()
	_trying = {"part": part, "id": id, "uid": uid, "until": Time.get_ticks_msec() + 500}
	if uid == 0: _paint()
	elif not sim.find_furniture(uid).is_empty(): _dress(sim.find_furniture(uid))

func stop_trying() -> void:
	if _trying.is_empty(): return
	var f := sim.find_furniture(_trying.uid)
	_trying = {}
	_paint()
	if not f.is_empty(): _dress(f)

func _wall(id: String) -> Dictionary:
	for w in _walls:
		if w.id == id: return w
	return _walls[0]

## What is on a wall. but: the id of a built-in thing that does not count, because it is being moved.
func _space(id: String, but := "") -> WallSpace:
	if not _wall_space.has(id):
		var w := _wall(id)
		_wall_space[id] = WallSpace.new(w.node, w.len, _wall_high, kit.windows)
	if builtin == null: return _wall_space[id]
	var key := id + "|" + but
	if not _wall_full.has(key): _wall_full[key] = _wall_space[id].with(builtin.on(id, but))
	return _wall_full[key]

## The middle of a picture in the space of its wall. It stands off a little where a poster or a panel is behind it.
func _on_wall(type: String, at: Dictionary) -> Vector3:
	var info := Content.item(type)
	var off := _space(at.wall).room_for(at.along, at.up, info.w, info.h)
	return Vector3(at.along, at.up, 0.002 + (0.04 if off == INF else off))

func _drop(uid: int) -> void:
	if _nodes.has(uid):
		_nodes[uid].node.queue_free()
		_nodes.erase(uid)

func _device_node(type: String, f: Dictionary, slot: int, state: String) -> Node3D:
	var info := Models.slot_info(f.type, slot)
	var n := Models.build_device(kit, type, info, Models.is_rack(f.type), int(Content.hardware()[type].slots), state)
	n.transform = _furniture_transform(f.type, f.x, f.y, f.rot) * Transform3D(Basis(), info.pos)
	return n

func _furniture_transform(type: String, x: int, y: int, rot: int) -> Transform3D:
	var size: Array = Content.furniture()[type].size
	var w := float(size[0] if rot % 2 == 0 else size[1])
	var d := float(size[1] if rot % 2 == 0 else size[0])
	return Transform3D(Basis(Vector3.UP, rot * PI / 2), Vector3(x + w / 2, 0, y + d / 2))

func _build_room(room: Dictionary) -> void:
	_room_id = room.id
	if _room_root:
		_room_root.queue_free()
	var built := Rooms.build(kit, room)
	_room_root = built.root
	_walls = built.walls
	_wall_high = built.height
	_wall_space = {}
	_wall_full = {}
	_skin_shown = {}
	_art_nodes = {}        # They went with the old walls.
	view.add_child(_room_root)
	builtin = Builtin.new(self, sim)
	builtin.begin(built.things)
	_cat = Cat.new()
	_room_root.add_child(_cat)
	_cat.setup(sim, self, kit)
	people.enter(kit)
	var w := float(room.size[0])
	var d := float(room.size[1])
	var lights := []
	for i in built.lamps.size():
		var lamp := OmniLight3D.new()
		Kit.inside_only(lamp)
		lamp.position = built.lamps[i]
		lamp.light_color = Color(style.lamp)
		lamp.light_energy = style.lamp_energy
		lamp.omni_range = 5.5
		lamp.omni_attenuation = 1.4
		# Every lamp with shadows draws the whole room again, so only the first two have them.
		lamp.shadow_enabled = i < 2
		_room_root.add_child(lamp)
		lights.append(lamp)
	builtin.light(lights)
	_ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	_ground.mesh = plane
	_ground.position = Vector3(w / 2, -0.33, d / 2)
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/ground.gdshader")
	gm.set_shader_parameter("inner", Color(style.bg_top))
	gm.set_shader_parameter("outer", Color(style.bg_bottom))
	gm.set_shader_parameter("room_size", Vector2(w, d))
	_ground.material_override = gm
	gm.set_shader_parameter("rain", 1.0 if style.get("rain", false) else 0.0)
	gm.set_shader_parameter("snow", 1.0 if style.get("snow", false) else 0.0)
	var litter: Array = Atmosphere.litter(style, season)
	gm.set_shader_parameter("litter", 0.0 if litter.is_empty() else (0.5 if season == "spring" else 1.0))
	if not litter.is_empty():
		gm.set_shader_parameter("litter_a", Color(litter[0]))
		gm.set_shader_parameter("litter_b", Color(litter[1]))
	_room_root.add_child(_ground)
	Atmosphere.decorate(_room_root, style, season, built.beam, Vector2(w, d), built.height)
	_ground.visible = false      # The surroundings bring their own.
	outside = Outside.build(self, kit, style, season, room, quality)
	_room_root.add_child(outside)
	daylight.begin(style, _env.environment, gm, _room_root, kit.windows)
	_sites_shown = -1
	_own_shown = ""
	_look_at_room()
	if focus == Vector3.ZERO:
		focus = focus_target
		dist = dist_target


# --- Camera ---------------------------------------------------------------------------------------

func _look_at_room() -> void:
	var room := sim.room_data()
	focus_target = Vector3(room.size[0] / 2.0, 0.75, room.size[1] / 2.0)
	dist_target = 10.0 + maxf(room.size[0], room.size[1]) * 1.4

## Moves the camera close to the selected object, or back to the whole room when nothing is selected.
func focus_selection() -> void:
	if selection.kind == "art" and _art_nodes.has(selection.uid):
		# A picture is looked at from the front.
		var facing: Vector3 = _wall(sim.find_art(selection.uid).wall).normal
		yaw_target += wrapf(atan2(facing.x, facing.z) - yaw_target, -PI, PI)
		pitch_target = 0.24
	elif selection.kind == "fixture" and builtin.has(selection.uid):
		if builtin.on_wall(selection.uid):
			var facing: Vector3 = _wall(builtin.where(selection.uid).wall).normal
			yaw_target += wrapf(atan2(facing.x, facing.z) - yaw_target, -PI, PI)
			pitch_target = 0.24
	elif not _nodes.has(selection.uid):
		_look_at_room()
		return
	var b := _bounds(selection.kind, selection.uid)
	focus_target = b[0] * (b[1] as AABB).get_center()
	dist_target = 5.5

func _process(delta: float) -> void:
	if sim == null or kit == null:
		return
	_check_held()
	if not _trying.is_empty() and Time.get_ticks_msec() > _trying.until: stop_trying()
	daylight.step(fposmod(sim.hours, 24.0), tempo, delta)
	if _sites_shown != sim.sites.size():
		_sites_shown = sim.sites.size()
		kit.show_sites(sim.sites)
	var move := Vector2.ZERO
	if controls and get_viewport().gui_get_focus_owner() == null:
		move.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		move.y = float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	var room := sim.room_data()
	if move != Vector2.ZERO:
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var back := Vector3(sin(yaw), 0, cos(yaw))
		focus_target += (right * move.x + back * move.y).normalized() * delta * dist * 0.45
		focus_target.x = clampf(focus_target.x, 0, room.size[0])
		focus_target.z = clampf(focus_target.z, 0, room.size[1])
	var ease_k := 1.0 - exp(-delta * 9.0)
	# Holding Q or E keeps turning, and so do the buttons on screen.
	var turn := spin
	if controls and get_viewport().gui_get_focus_owner() == null: turn += float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
	yaw_target += clampf(turn, -1.0, 1.0) * delta * 1.9
	yaw = lerp(yaw, yaw_target, ease_k)
	pitch = lerpf(pitch, pitch_target, ease_k)
	dist = lerpf(dist, dist_target, ease_k)
	focus = focus.lerp(focus_target, ease_k)
	snap_camera()
	_look_under_mouse(delta)
	for uid in _nodes:
		for part in _nodes[uid].spin:
			part.rotation.z -= delta * 14.0

## Once per frame at most: the mouse can report many moves in a frame. Things can also come to a mouse that lies still.
func _look_under_mouse(delta: float) -> void:
	_look_again -= delta
	var on_room := controls and visible and get_viewport().gui_get_hovered_control() == null
	if not on_room or _turning:
		_set_hovered({"kind": "", "uid": 0})
	elif _mouse_moved or (_look_again <= 0.0 and (hovered.uid < 0 or not _seen_from.is_equal_approx(camera.transform))):
		_look_again = 0.06
		_seen_from = camera.transform
		_hover(_mouse)
	_mouse_moved = false
	_show_cursor(on_room)

func _show_cursor(on_room: bool) -> void:
	var fits := _hover_slot >= 0 if mode == "device" else _ghost_ok
	# Panels bring their own.
	if not on_room: cursor = Input.CURSOR_ARROW
	elif _turning: cursor = Input.CURSOR_DRAG
	elif mode != "": cursor = Input.CURSOR_MOVE if fits else Input.CURSOR_FORBIDDEN
	else: cursor = Input.CURSOR_POINTING_HAND if hovered.uid != 0 else Input.CURSOR_ARROW
	Input.set_default_cursor_shape(cursor)     # Does nothing when it is the same.

## Ends placing when the item was sold or put away in the meantime.
func _check_held() -> void:
	if mode == "move":
		if not builtin.has(move_uid) and sim.find_furniture(move_uid).is_empty() and sim.find_art(move_uid).is_empty(): cancel_placement()
	elif mode != "" and sim.inventory.get(place_type, 0) <= 0:
		cancel_placement()

func snap_camera() -> void:
	var from := yaw - opening * 0.75
	var tilt := pitch - opening * 0.12
	var far := dist * (1.0 + opening * 1.1)
	var dir := Vector3(sin(from) * cos(tilt), sin(tilt), cos(from) * cos(tilt))
	camera.position = focus + dir * far
	camera.look_at(focus)
	Atmosphere.focus(camera, far)
	camera.h_offset = side_shift * dist * 0.05
	for w in _walls:
		w.node.visible = w.normal.dot(Vector3(dir.x, 0, dir.z)) > -0.05

## Starts high above the neighborhood and glides to the room. For the first moment in a world.
func open_shot() -> void:
	opening = 1.0
	create_tween().tween_property(self, "opening", 0.0, 3.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func screen_pos(uid: int) -> Vector2:
	## Where a device or piece of furniture appears on screen, for badges. (-1, -1) when hidden.
	if not _nodes.has(uid):
		return Vector2(-1, -1)
	var p: Vector3 = _nodes[uid].node.global_position + Vector3(0, 0.28, 0)
	if camera.is_position_behind(p):
		return Vector2(-1, -1)
	return to_screen(camera.unproject_position(p))


# --- Input ----------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and get_viewport().gui_get_focus_owner(): get_viewport().gui_release_focus()
	if sim == null or not visible or not controls:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			dist_target = maxf(4.0, dist_target * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			dist_target = minf(maxf(32.0, sim.room_data().size[0] * 2.3), dist_target * 1.1)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
			_turning = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_right_at = event.position
				_dragging = true
			else:
				# Hardly moved: that was a click.
				if _right_at != Vector2.INF and event.position.distance_to(_right_at) < 6.0:
					if mode != "": cancel_placement()
					else: select("", 0)
				_right_at = Vector2.INF
				_dragging = false
				_turning = false
				_mouse_moved = true
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_mouse = event.position
			_hover(event.position)
			_click(event.position, event.shift_pressed)
	elif event is InputEventMouseMotion:
		# The release can happen over a panel, where this function does not hear about it.
		_dragging = _dragging and event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT) != 0
		_mouse = event.position
		_turning = _dragging and (_turning or event.position.distance_to(_right_at) > 5.0)
		if _dragging:
			yaw_target -= event.relative.x * 0.007
			pitch_target = clampf(pitch_target + event.relative.y * 0.005, 0.24, 1.4)
		else:
			_mouse_moved = true
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if mode == "device": _fill_spots()
			KEY_R:
				if (mode == "furniture" or mode == "move") and not holds_wall_thing():
					place_rot = (place_rot + 1) % 4
					_hover(_mouse)

func _ray(screen: Vector2) -> Array:
	var p := to_view(screen)
	return [camera.project_ray_origin(p), camera.project_ray_normal(p)]

func _floor_point(screen: Vector2) -> Vector3:
	var r := _ray(screen)
	if absf(r[1].y) < 0.001:
		return Vector3.INF
	return r[0] + r[1] * (-r[0].y / r[1].y)

func _hover(screen: Vector2) -> void:
	match mode:
		"furniture", "move":
			if holds_wall_thing(): _hover_wall(screen)
			else: _hover_floor(screen)
		"device":
			_hover_slots(screen)
		_:
			_set_hovered(_alive_at(screen))

## Like pick(), but with the cat and the people, in the order in which a click asks them.
func _alive_at(screen: Vector2) -> Dictionary:
	if _on_cat(screen):
		_cat.notice()
		return {"kind": "cat", "uid": -1}
	var hit := pick(screen)
	var someone := _on_person(screen)
	if someone == null: return hit
	someone.notice()
	return hit if hit.uid != 0 and hit.kind != "fixture" else {"kind": "person", "uid": -2 - people.everyone().find(someone)}

func _set_hovered(hit: Dictionary) -> void:
	if hit.uid == hovered.uid:
		return
	hovered = hit
	_light_up()
	if hit.uid != 0 and hit.uid != selection.uid: touched.emit()

## Tells glow.gd what shines. afresh: some models are new.
func _light_up(afresh := false) -> void:
	glow.accent = Color(style.ui.accent)
	glow.light_up(_shining(hovered), _shining(selection) if _ghost == null else _held(), afresh)

func _held() -> Dictionary:
	return {"key": "held", "node": _ghost, "least": 0.13, "color": Color(style.ui.good if _ghost_ok else style.ui.bad)}

func _shining(on: Dictionary) -> Dictionary:
	var thing := {"key": "%s|%d" % [on.kind, on.uid]}
	match on.kind:
		"device":
			if not _nodes.has(on.uid) or not sim.devices.has(on.uid): return {}
			# Machines come a little out of the rack, others are lifted.
			var in_rack := Models.is_rack(sim.find_furniture(sim.devices[on.uid].holder).type)
			thing.merge({"node": _nodes[on.uid].node, "rest": _nodes[on.uid].rest, "step": Vector3(0, 0, 0.05) if in_rack else Vector3(0, 0.02, 0)})
		"furniture":
			if not _nodes.has(on.uid): return {}
			var there: Array = sim.find_furniture(on.uid).slots.filter(func(d): return d != 0 and _nodes.has(d)).map(func(d): return _nodes[d].node)
			thing.merge({"node": _nodes[on.uid].node, "rest": _nodes[on.uid].rest, "grow": 0.0 if not there.is_empty() else 0.02, "with": there, "least": 0.13})
		"art":
			if not _art_nodes.has(on.uid): return {}
			thing.merge({"node": _art_nodes[on.uid].node, "rest": _art_nodes[on.uid].rest, "step": Vector3(0, 0, 0.03), "grow": 0.03})
		"fixture":
			if not builtin.has(on.uid): return {}
			var it: Dictionary = builtin.list[on.uid]
			thing.merge({"node": it.node, "rest": builtin.shape(on.uid, builtin.where(on.uid)), "step": Vector3(0, 0, 0.03) if it.home != "" else Vector3(0, 0.02 if it.how == "floor" else 0.0, 0)})
		"cat": thing.node = _cat
		"person":
			if -2 - on.uid >= people.everyone().size(): return {}
			thing.node = people.everyone()[-2 - on.uid]
		_: return {}
	return thing

## A picture is in the hand, or something from a wall.
func holds_wall_thing() -> bool:
	return Content.is_art(place_type) or (builtin.has(move_uid) and builtin.on_wall(move_uid))

func held_name() -> String:
	return builtin.list[move_uid].name if builtin.has(move_uid) else Content.item(place_type).name

func _hover_floor(screen: Vector2) -> void:
	var p := _floor_point(screen)
	if p == Vector3.INF:
		return
	if builtin.has(move_uid):
		_hover_own(p)
		return
	var size: Array = Content.furniture()[place_type].size
	var w := float(size[0] if place_rot % 2 == 0 else size[1])
	var d := float(size[1] if place_rot % 2 == 0 else size[0])
	_ghost_tile = Vector2i(roundi(p.x - w / 2), roundi(p.z - d / 2))
	var room := sim.room_data()
	_ghost_tile = _ghost_tile.clamp(Vector2i.ZERO, Vector2i(int(room.size[0] - w), int(room.size[1] - d)))
	_ghost_ok = sim.can_place(place_type, _ghost_tile.x, _ghost_tile.y, place_rot, move_uid)
	_ghost.visible = true
	_ghost.transform = _furniture_transform(place_type, _ghost_tile.x, _ghost_tile.y, place_rot)
	_show_fit()

## Something that came with the room, on the floor. Rugs lie anywhere, in whole steps from their first place.
func _hover_own(p: Vector3) -> void:
	var it: Dictionary = builtin.list[move_uid]
	var room: Array = sim.room_data().size
	if it.how == "rug":
		var c: Vector3 = it.box.get_center()
		var half: Vector2 = Vector2(it.box.size.x, it.box.size.z) / 2.0 if place_rot % 2 == 0 else Vector2(it.box.size.z, it.box.size.x) / 2.0
		_ghost_tile = Vector2i(roundi(p.x - c.x), roundi(p.z - c.z))
		_ghost_ok = c.x + _ghost_tile.x >= half.x - 0.1 and c.z + _ghost_tile.y >= half.y - 0.1 and c.x + _ghost_tile.x <= room[0] - half.x + 0.1 and c.z + _ghost_tile.y <= room[1] - half.y + 0.1
	else:
		var w := int(it.size[place_rot % 2])
		var d := int(it.size[1 - place_rot % 2])
		_ghost_tile = Vector2i(roundi(p.x - w / 2.0), roundi(p.z - d / 2.0)).clamp(Vector2i.ZERO, Vector2i(int(room[0]) - w, int(room[1]) - d))
		_ghost_ok = sim.builtin.can_stand(it.id, _ghost_tile.x, _ghost_tile.y, place_rot)
	_ghost.visible = true
	_ghost.transform = builtin.shape(move_uid, {"x": _ghost_tile.x, "y": _ghost_tile.y, "rot": place_rot})
	_show_fit()

## Finds the wall under the mouse. Next to other pictures the held one lines up with them.
func _hover_wall(screen: Vector2) -> void:
	var r := _ray(screen)
	var best := {}
	for w in _walls:
		if not w.node.visible: continue
		var inv: Transform3D = w.node.transform.affine_inverse()
		var from: Vector3 = inv * r[0]
		var dir: Vector3 = inv.basis * r[1]
		if dir.z > -0.001: continue
		var at := from + dir * (-from.z / dir.z)
		var out := maxf(absf(at.x) - w.len / 2.0, 0.0) + maxf(at.y - _wall_high, 0.0) + maxf(-at.y, 0.0)
		if best.is_empty() or out < best.out: best = {"out": out, "wall": w, "at": at}
	_ghost.visible = not best.is_empty()
	if best.is_empty():
		_ghost_ok = false
		return
	if builtin.has(move_uid):
		_ghost_spot = builtin.along_wall(move_uid, best.wall.id, best.wall.len, Vector2(best.at.x, best.at.y))
		_ghost_ok = builtin.fits_wall(move_uid, _ghost_spot)
		_ghost.transform = best.wall.node.transform * builtin.shape(move_uid, _ghost_spot).translated(Vector3(0, 0, 0.012))
		_show_fit()
		return
	var info := Content.item(place_type)
	var side: float = maxf(best.wall.len / 2.0 - info.w / 2.0 - 0.05, 0.0)
	var spot := {"wall": best.wall.id, "along": clampf(snappedf(best.at.x, 0.05), -side, side), "up": clampf(snappedf(best.at.y, 0.05), info.h / 2.0 + 0.2, _wall_high - info.h / 2.0 - 0.1)}
	for a in sim.art:
		if a.wall == spot.wall and a.uid != move_uid and absf(a.up - best.at.y) < 0.1: spot.up = a.up
	_ghost_spot = spot
	_ghost_ok = sim.can_hang(place_type, spot.wall, spot.along, spot.up, move_uid) and _space(spot.wall).room_for(spot.along, spot.up, info.w, info.h) < INF
	_ghost.transform = best.wall.node.transform * Transform3D(Basis(), _on_wall(place_type, spot) + Vector3(0, 0, 0.012))
	_show_fit()

## What is held shows its own colors with a green light while it fits, and is red where it does not.
func _show_fit() -> void:
	_tint(_ghost, null if _ghost_ok else _ghost_bad)
	_light_up()

func _hover_slots(screen: Vector2) -> void:
	var best := 60.0
	var found := -1
	for i in _slots.size():
		var at := to_screen(camera.unproject_position(_slots[i].pos))
		var dist_px := at.distance_to(screen)
		if dist_px < best:
			best = dist_px
			found = i
	if found == _hover_slot:
		return
	_hover_slot = found
	for i in _slots.size():
		_slots[i].node.material_override = _marker_hot if i == found else _marker
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if found >= 0:
		_ghost = _device_node(place_type, sim.find_furniture(_slots[found].uid), _slots[found].slot, "ok")
		_overlay.add_child(_ghost)
		_slots[found].node.visible = true
		_ghost_ok = true
	_light_up()

func _click(screen: Vector2, again := false) -> void:
	if mode == "move" and builtin.has(move_uid):
		var id: String = builtin.list[move_uid].id
		if not _ghost_ok:
			sim.message.emit("Something is in the way.", "bad")
			return
		var wall_thing := holds_wall_thing()
		cancel_placement()
		if wall_thing: sim.builtin.hang(id, _ghost_spot.wall, _ghost_spot.along, _ghost_spot.up)
		else: sim.builtin.stand(id, _ghost_tile.x, _ghost_tile.y, place_rot)
		return
	if mode in ["furniture", "move"] and Content.is_art(place_type):
		if not _ghost_ok: sim.message.emit("Something is in the way.", "bad")
		elif mode == "move":
			sim.move_art(move_uid, _ghost_spot.wall, _ghost_spot.along, _ghost_spot.up)
			cancel_placement()
		elif sim.hang(place_type, _ghost_spot.wall, _ghost_spot.along, _ghost_spot.up): _after_place(again)
		return
	match mode:
		"furniture":
			if _ghost_ok and sim.place_furniture(place_type, _ghost_tile.x, _ghost_tile.y, place_rot):
				_after_place(again)
			elif not _ghost_ok:
				sim.message.emit("Something is in the way.", "bad")
		"move":
			if _ghost_ok:
				sim.move_furniture(move_uid, _ghost_tile.x, _ghost_tile.y, place_rot)
				cancel_placement()
		"device":
			if _hover_slot >= 0 and _hover_slot < _slots.size():
				var s: Dictionary = _slots[_hover_slot]
				if sim.mount(place_type, s.uid, s.slot):
					_after_place(again)
		_:
			if _on_cat(screen):
				_cat.pet()
				cat_petted.emit(to_screen(camera.unproject_position(_cat.global_position + Vector3(0, 0.35, 0))))
				return
			var hit := pick(screen)
			var someone := _on_person(screen)
			if someone:
				# Says hello, but never blocks a click on the hardware behind it.
				people.greet(someone)
				if hit.uid == 0 or hit.kind == "fixture": return
			select(hit.kind, hit.uid)

## Keeps going while there are more of the same. With Shift held the next one is bought on the spot.
func _after_place(again: bool) -> void:
	var t := place_type
	if again and sim.inventory.get(t, 0) <= 0 and not Content.item(t).get("one", false):
		var problem := sim.place_problem(t)
		if problem == "": sim.buy(t)
		else: sim.message.emit("%s. Nothing was bought." % problem, "bad")
	if sim.inventory.get(t, 0) > 0:
		start_placement(t)
	else:
		cancel_placement()


## Puts everything of the held type into the first free spots.
func _fill_spots() -> void:
	var type := place_type
	sim.install_all(type)
	if sim.inventory.get(type, 0) > 0: sim.message.emit("%d still in the boxes. %s." % [sim.inventory[type], sim.place_problem(type)], "bad")
	cancel_placement()


# --- Placement ------------------------------------------------------------------------------------

func start_placement(type: String) -> bool:
	cancel_placement(false)
	if sim.inventory.get(type, 0) <= 0:
		return false
	place_type = type
	select("", 0)
	if Content.is_furniture(type) or Content.is_art(type):
		mode = "furniture"
		_ghost = Pieces.painting(kit, type) if Content.is_art(type) else Models.build_furniture(kit, type)
		_ghost.visible = false
		_overlay.add_child(_ghost)
	else:
		mode = "device"
		_build_slots()
		if _slots.is_empty():
			var form: String = Content.hardware()[type].form
			sim.message.emit("No free spot, so it waits in your boxes. " + {"small": "Buy a shelf or a mini rack.", "large": "Buy a shelf.",
				"rack": "It needs a rack with free space."}[form], "bad")
			cancel_placement()
			return false
	placement_changed.emit(type)
	return true

func start_move(uid: int) -> void:
	if builtin.has(uid):
		cancel_placement(false)
		_set_hovered({"kind": "", "uid": 0})
		mode = "move"
		move_uid = uid
		place_rot = builtin.where(uid).get("rot", 0)
		_ghost = builtin.hold(uid)
		_ghost.visible = false
		_overlay.add_child(_ghost)
		placement_changed.emit("own")
		return
	var f := sim.find_furniture(uid)
	if f.is_empty(): f = sim.find_art(uid)
	if f.is_empty():
		return
	cancel_placement(false)
	_set_hovered({"kind": "", "uid": 0})
	mode = "move"
	move_uid = uid
	place_type = f.type
	place_rot = f.get("rot", 0)
	_ghost = Pieces.painting(kit, f.type) if Content.is_art(f.type) else Models.build_furniture(kit, f.type)
	if f.has("paint") or f.has("strip"): Dress.apply(kit, _ghost, f.type, f.get("paint", ""), f.get("strip", ""))
	if _art_nodes.has(uid): _art_nodes[uid].node.visible = false
	_ghost.visible = false
	_overlay.add_child(_ghost)
	placement_changed.emit(f.type)

func cancel_placement(notify := true) -> void:
	if _art_nodes.has(move_uid): _art_nodes[move_uid].node.visible = true
	if builtin: builtin.let_go()
	mode = ""
	place_type = ""
	move_uid = 0
	_mouse_moved = true
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	for s in _slots:
		s.node.queue_free()
	_slots.clear()
	_hover_slot = -1
	_light_up()
	if notify:
		placement_changed.emit("")

func _build_slots() -> void:
	for s in _slots:
		s.node.queue_free()
	_slots.clear()
	_hover_slot = -1
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	for f in sim.furniture:
		for slot in f.slots.size():
			if not sim.can_mount(place_type, f.uid, slot):
				continue
			var info := Models.slot_info(f.type, slot)
			var box := MeshInstance3D.new()
			var m := BoxMesh.new()
			var low: bool = f.type == "desk" or f.type == "shelf"
			m.size = Vector3(info.w * 0.92, 0.05 if low else info.h * 0.8, info.d * 0.9)
			box.mesh = m
			box.material_override = _marker
			box.transform = _furniture_transform(f.type, f.x, f.y, f.rot) * Transform3D(Basis(), info.pos + Vector3(0, m.size.y / 2 + 0.01, 0))
			_overlay.add_child(box)
			_slots.append({"uid": f.uid, "slot": slot, "node": box, "pos": box.position})
			# With many racks, one marker per rack is enough. It fills from the bottom.
			if sim.furniture.size() > 24:
				break

## Colors everything below a node. Without a material it gets its own look back.
func _tint(n: Node, m: Material) -> void:
	if n.has_meta("glow"): return      # Light from glow.gd.
	if n is GeometryInstance3D:
		if not n.has_meta("look"): n.set_meta("look", n.material_override)
		n.material_override = m if m else n.get_meta("look")
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_tint(c, m)


# --- Selection ------------------------------------------------------------------------------------

func select(kind: String, uid: int) -> void:
	selection = {"kind": kind, "uid": uid}
	hovered = {"kind": "", "uid": 0}
	_light_up()
	_mouse_moved = true
	selected.emit(kind, uid)

func _bounds(kind: String, uid: int) -> Array:
	## [transform, AABB] in furniture space.
	if kind == "device":
		var d: Dictionary = sim.devices[uid]
		var f := sim.find_furniture(d.holder)
		var info := Models.slot_info(f.type, d.slot)
		var h: float = info.h * int(Content.hardware()[d.type].slots)
		var w: float = info.w
		if f.type == "desk" or f.type == "shelf":
			h = {"tower": 0.48, "gpu_tower": 0.48, "laptop": 0.32, "nas": 0.27, "ups_small": 0.24}.get(d.type, 0.12)
			w = {"tower": 0.26, "gpu_tower": 0.28, "usb_drive": 0.18, "ups_small": 0.2}.get(d.type, 0.42)
		return [_furniture_transform(f.type, f.x, f.y, f.rot), AABB(info.pos + Vector3(-w / 2, 0, -info.d / 2), Vector3(w, h, info.d))]
	if kind == "fixture": return builtin.bounds(uid)
	if kind == "art":
		var a := sim.find_art(uid)
		var info := Content.item(a.type)
		return [_wall(a.wall).node.transform * Transform3D(Basis(), _on_wall(a.type, a)), AABB(Vector3(-info.w / 2.0, -info.h / 2.0, -0.02), Vector3(info.w, info.h, 0.07))]
	var f := sim.find_furniture(uid)
	var s: Array = Content.furniture()[f.type].size
	var high: float = Content.furniture()[f.type].get("height", HEIGHTS.get(f.type, 1.0))
	return [_furniture_transform(f.type, f.x, f.y, f.rot), AABB(Vector3(-s[0] * 0.48, 0, -s[1] * 0.45), Vector3(s[0] * 0.96, high, s[1] * 0.9))]

## True when the mouse is on the cat and nothing stands in front of it.
func _on_cat(screen: Vector2) -> bool:
	var r := _ray(screen)
	var near := _ray_box(r, [Transform3D.IDENTITY, _cat.bounds()])
	if near == INF:
		return false
	return not _devices_near(r).any(func(uid): return _ray_box(r, _bounds("device", uid)) < near - 0.3)

## The person under the mouse, when nothing stands in front of them.
func _on_person(screen: Vector2) -> Node3D:
	var r := _ray(screen)
	var who := people.hit(r)
	if who == null:
		return null
	var near := camera.position.distance_to(who.position + Vector3(0, 0.6, 0))
	for f in sim.furniture:
		var b := _bounds("furniture", f.uid)
		if (b[0] * (b[1] as AABB).get_center()).distance_to(camera.position) < near and _ray_box(r, b) < near - 0.2: return null
	return who

## Another animal, right away and in the save.
func apply_pet() -> void:
	kit.pet = sim.world.pet
	if sim.room >= 3: _room_id = ""      # There its picture hangs on the wall.
	else: _cat.dress(kit)
	refresh()

## Dresses the player's character, right away and in the save.
func apply_look(look: Dictionary) -> void:
	sim.character = Looks.clean(look)
	people.dress(sim.character)

## Devices on furniture that the ray passes. Asking every device would be slow in a large lab.
func _devices_near(ray: Array) -> Array:
	var out := []
	for f in sim.furniture:
		if f.slots.is_empty():
			continue
		var s: Array = Content.furniture()[f.type].size
		var box := AABB(Vector3(-s[0] * 0.5, 0, -s[1] * 0.5), Vector3(s[0], 2.5, s[1]))
		if _ray_box(ray, [_furniture_transform(f.type, f.x, f.y, f.rot), box]) == INF:
			continue
		for uid in f.slots:
			if uid != 0 and not out.has(uid): out.append(uid)
	return out

## Where something could sit on top of a device. INF when the device is gone.
func device_top(uid: int) -> Vector3:
	if not sim.devices.has(uid):
		return Vector3.INF
	var b := _bounds("device", uid)
	var box: AABB = b[1]
	return b[0] * Vector3(box.get_center().x, box.end.y if box.size.y < 0.3 else box.position.y + 0.1, box.get_center().z + 0.05)

func pick(screen: Vector2) -> Dictionary:
	var r := _ray(screen)
	var best_device := {"d": INF, "uid": 0, "holder": 0}
	var best_furniture := {"d": INF, "uid": 0}
	for uid in _devices_near(r):
		var hit := _ray_box(r, _bounds("device", uid))
		if hit < best_device.d:
			best_device = {"d": hit, "uid": uid, "holder": sim.devices[uid].holder}
	for f in sim.furniture:
		var hit := _ray_box(r, _bounds("furniture", f.uid))
		if hit < best_furniture.d:
			best_furniture = {"d": hit, "uid": f.uid}
	for a in sim.art:
		if not _wall(a.wall).node.visible: continue
		var hit := _ray_box(r, _bounds("art", a.uid))
		if hit < best_furniture.d and hit < best_device.d: return {"kind": "art", "uid": a.uid}
	var own := builtin.pick(r)
	if own.d < best_furniture.d and own.d < best_device.d: return {"kind": "fixture", "uid": own.uid}
	if best_device.d < INF and (best_furniture.uid == best_device.holder or best_device.d < best_furniture.d):
		return {"kind": "device", "uid": best_device.uid}
	if best_furniture.d < INF:
		return {"kind": "furniture", "uid": best_furniture.uid}
	return {"kind": "", "uid": 0}

func _ray_box(ray: Array, bounds: Array) -> float:
	var inv: Transform3D = bounds[0].affine_inverse()
	var hit: Variant = bounds[1].intersects_ray(inv * ray[0], inv.basis * ray[1])
	return INF if hit == null else (bounds[0] * (hit as Vector3)).distance_to(ray[0])

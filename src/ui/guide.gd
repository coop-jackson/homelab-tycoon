extends Control
## Points at the next thing to click for the first goals, and lets the character explain the basics once,
## at the moment they first matter. It never blocks anything, and the goal card has a button to switch it off.
## Which goals it helps with is in data/goals.json ("guide"), the explanations are in data/tips.json.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")

const TIP_PAUSE := 9.0             ## real seconds between two explanations
const TIP_SECONDS := 3.5           ## how much longer they stay than ordinary chatter

var hud: Control                   ## hud.gd
var sim: Sim
var world: Node
var k: UiKit
var target: Variant = null         ## what it points at: a Control, a Vector3 in the room, or null
var _look := 0.0
var _age := 0.0                    ## seconds of play since the interface was built
var _tip_wait := 2.0
var _shown: Variant = null         ## the button the panel was scrolled to

func setup(p_hud: Control, kit: UiKit) -> void:
	hud = p_hud
	sim = hud.sim
	world = hud.world
	k = kit
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	if sim.tips.is_empty() and sim.day() > 3:
		# A world from before there were explanations. Its owner knows the basics.
		for id in Content.table("tips"):
			if _matters(id): sim.tips[id] = true

func _process(delta: float) -> void:
	if not hud.visible or hud.card.is_open() or not world.controls:
		visible = false
		return
	visible = true
	_age += delta
	_look -= delta
	if _look <= 0.0:
		_look = 0.1
		target = next() if on() else null
		if target is Control and hud._drawer.is_ancestor_of(target) and target != _shown and target.get_global_rect().has_area():
			_shown = target
			hud._drawer.scroll.ensure_control_visible(target)
	_tip_wait -= delta
	if _tip_wait <= 0.0:
		_tip_wait = 0.5
		_explain()
	queue_redraw()


# --- Pointing -------------------------------------------------------------------------------------

func on() -> bool:
	return sim.world.get("guide", true) and sim.current_goal().has("guide")

## What to click next. null means there is nothing to do but wait, for example for money.
func next() -> Variant:
	var step: String = sim.current_goal().get("guide", "")
	var id := step.get_slice(":", 1)
	match step.get_slice(":", 0):
		"place": return _place(id)
		"launch":
			if not sim.service_unlocked(id) or sim.missing(sim.need(id)) != "": return null
			return _in_tab("services", step, Content.services()[id].path)
		"gig":
			return _in_tab("offers", step) if sim.jobs.is_empty() and not sim.gig_offers.is_empty() else null
		"buy": return _buy(id)
		"lease":
			return _in_tab("offers", step) if sim.lease_offers.any(func(o): return sim.fits(o)) else null
		"power":
			return _in_tab("upgrades", step, "Power") if sim.money >= sim.energy.sources()[id].price else null
		"plan":
			return _in_tab("upgrades", step, "Internet") if sim.money >= sim.plan_price(int(id)) else null
		"room":
			if sim.next_room().is_empty() or (sim.owned_room == sim.room and sim.money < sim.next_room().price): return null
			# The map itself shows the way from there.
			return hud._dock_buttons.map.button if hud._dock_buttons.map.button.visible else null
	return null

## The tab button first, then the filter inside the panel, then the button itself.
func _in_tab(tab: String, mark: String, filter := "") -> Variant:
	if hud._open_tab != tab:
		return hud._dock_buttons[tab].button if hud._dock_buttons[tab].button.visible else null
	var marks: Dictionary = hud._drawer.marks
	var found: Variant = marks.get(mark)
	if found == null and filter != "": found = marks.get("filter:" + filter)
	return found if is_instance_valid(found) and not found.disabled else null

func _buy(type: String) -> Variant:
	if world.mode != "" or sim.inventory.has(type):
		return _place(type)
	if sim.money < Content.item(type).price or sim.place_problem(type) != "":
		return null
	return _in_tab("shop", "buy:" + type, "racks" if Content.is_furniture(type) else "compute")

func _place(type: String) -> Variant:
	match world.mode:
		"device": return world._slots[0].pos if not world._slots.is_empty() else null
		"furniture": return null if Content.is_art(world.place_type) else _free_tile(world.place_type)
		"move": return null
	if not sim.inventory.has(type):
		# It was sold. Anything else that can be placed helps as well.
		var other := sim.inventory.keys().filter(func(t): return Content.hardware().has(t))
		if other.is_empty():
			return _in_tab("shop", "buy:laptop", "compute") if sim.money >= Content.item("laptop").price else null
		type = other[0]
	return _in_tab("shop", "place:" + type, "boxes")

func _free_tile(type: String) -> Variant:
	var size: Array = Content.furniture()[type].size
	for y in range(int(sim.room_data().size[1]) - 1, -1, -1):
		for x in int(sim.room_data().size[0]):
			if sim.can_place(type, x, y, 0): return Vector3(x + float(size[0]) / 2.0, 0.0, y + float(size[1]) / 2.0)
	return null

## Where the target is on screen, empty when it cannot be seen.
func target_rect() -> Rect2:
	if target is Vector3:
		if world.camera.is_position_behind(target): return Rect2()
		return Rect2(world.to_screen(world.camera.unproject_position(target)), Vector2.ZERO).grow(24.0)
	if not is_instance_valid(target) or not (target as Control).is_visible_in_tree():
		return Rect2()
	var c: Control = target
	var r := c.get_global_rect()
	if hud._drawer.is_ancestor_of(c) and not hud._drawer.scroll.get_global_rect().intersects(r):
		return Rect2()
	return r.grow(5.0)

func _draw() -> void:
	var r := target_rect()
	if not r.has_area():
		return
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
	var tone := k.c("accent")
	if target is Vector3:
		draw_arc(r.get_center(), 19.0 + beat * 7.0, 0.0, TAU, 40, Color(Color.WHITE, 0.9), 7.0, true)
		draw_arc(r.get_center(), 19.0 + beat * 7.0, 0.0, TAU, 40, tone, 3.5, true)
	else:
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.set_corner_radius_all(int(minf(12.0, float(k.s.radius) + 2.0)))
		ring.set_border_width_all(5)
		ring.border_color = Color(Color.WHITE, 0.85)
		draw_style_box(ring, r.grow(1.0 + beat * 3.0))
		ring.set_border_width_all(3)
		ring.border_color = tone
		draw_style_box(ring, r.grow(beat * 3.0))
	# The arrow comes from above, from below at the top edge of the screen, and from the middle for buttons at the sides.
	var gap := 9.0 + beat * 9.0
	var tip := Vector2(r.get_center().x, r.position.y - gap)
	var turn := 0.0
	if not target is Vector3 and r.end.x < 130.0:
		tip = Vector2(r.end.x + gap, r.get_center().y)
		turn = PI / 2
	elif not target is Vector3 and r.position.x > size.x - 130.0:
		tip = Vector2(r.position.x - gap, r.get_center().y)
		turn = -PI / 2
	elif r.position.y <= 74.0:
		tip = Vector2(r.get_center().x, r.end.y + gap)
		turn = PI
	draw_set_transform(tip, turn)
	tip = Vector2.ZERO
	var up := -1.0
	for layer in [[4.0, Color.WHITE], [0.0, tone]]:
		var g: float = layer[0]
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -up * g * 1.6), tip + Vector2(15 + g * 1.4, up * (16 + g * 0.4)), tip + Vector2(6 + g, up * (16 + g * 0.4)), tip + Vector2(6 + g, up * (32 + g)),
			tip + Vector2(-6 - g, up * (32 + g)), tip + Vector2(-6 - g, up * (16 + g * 0.4)), tip + Vector2(-15 - g * 1.4, up * (16 + g * 0.4))]), layer[1])
	draw_set_transform(Vector2.ZERO)


# --- Explaining -----------------------------------------------------------------------------------

var _waiting: Array[String] = []

## Something the character says as soon as there is a quiet moment.
func say(text: String) -> void:
	_waiting.append(text)
	_tip_wait = minf(_tip_wait, 1.2)

func _explain() -> void:
	if not _waiting.is_empty():
		_speak(_waiting.pop_front())
		return
	for id in Content.table("tips"):
		if sim.tips.has(id) or not _matters(id):
			continue
		sim.tips[id] = true
		_speak(Content.table("tips")[id])
		return

func _speak(text: String) -> void:
	_tip_wait = TIP_PAUSE
	var you: Node3D = world.people.you
	if you.visible:
		world.people._quiet = TIP_PAUSE     # No small talk over it.
		hud.bubbles.open(text, you, TIP_SECONDS)
	else:
		hud.toast(text)

## Is this the moment to explain it?
func _matters(id: String) -> bool:
	var cap := sim.capacity()
	match id:
		"camera": return _age > 30.0 and not world.turned
		"cores": return sim.sums().own_cores > 0.0
		"storage": return sim.sums().own_tb >= 2.0
		"customers": return sim.total_customers() >= 8 and sim.incidents.is_empty()
		"problem": return not sim.incidents.is_empty()
		"network": return cap.mbps > 0.0 and sim.demand().mbps > cap.mbps * 0.6
		"power": return sim.power_used() > sim.power_max() * 0.5
		"heat": return sim.heat() > sim.cooling() * 0.75
		"full": return sim.devices.size() >= 3 and sim.place_problem("mini_pc").begins_with("Needs a free")
		"demand": return sim.units.keys().any(func(s): return sim.units[s] * Content.services()[s].cap > sim.market(s) + 0.5)
		"level": return Content.paths().keys().any(func(p): return sim.open_specialty(p) > 0)
		"gpu": return sim.sums().own_gpu > 0.0
		"prices": return ["hosting", "storage", "ai"].any(func(p): return sim.path_level(p) >= 2) and sim.open_specialty("hosting") == 0
		"parts": return sim.fitted.is_empty() and sim.sums().types.get("mini_pc", 0) >= 3 and sim.money > 400.0
		"clouds": return sim.own_power.has("panel") and sim.sky == "rain"
		"front_desk": return sim.room >= 2 and not sim.staff.has("front_desk") and sim.lease_offers.size() >= 2
	return false

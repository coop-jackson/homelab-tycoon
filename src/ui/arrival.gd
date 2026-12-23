extends Control
## The welcome in a new place: a slow look around the room, paper in the air, and a card with what is new here.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Confetti := preload("res://src/ui/confetti.gd")
const CityMap := preload("res://src/ui/city_map.gd")

signal done

const SWEEP := 6.5                        ## seconds for the look around
const TURN := 1.9                         ## radians
const STAY := 26.0                        ## after this long the card goes away by itself

var sim: Sim
var world: Node
var k: UiKit
var card: Control
var _yaw := 0.0
var _dist := 0.0
var _age := 0.0
var _over := false

func setup(p_sim: Sim, p_world: Node, room: Dictionary) -> void:
	sim = p_sim
	world = p_world
	k = UiKit.new(world.style)
	theme = k.theme
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_yaw = PI / 4
	_dist = world.dist_target
	world.side_shift = -1.7
	_card(room)
	_sweep(0.0)
	world.yaw = world.yaw_target
	world.dist = world.dist_target
	world.focus = world.focus_target
	gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and _age > 0.8: finish())
	get_tree().create_timer(0.55).timeout.connect(_celebrate)

func _celebrate() -> void:
	if _over: return
	var you: Node3D = world.people.you
	if you.visible: you.start({"act": "cheer", "face": world.yaw - 0.4})
	for x in [0.12, 0.88]:
		var paper := Confetti.new()
		paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(paper)
		paper.burst(Vector2(size.x * x, size.y * 0.9), 80, 60.0, 980.0)

func _card(room: Dictionary) -> void:
	var texts: Dictionary = Content.table("city").arrive
	var place: Dictionary = Content.table("city").places[room.id]
	var f := k.frame("Welcome", "house", "panel", 26)
	card = f.panel
	card.custom_minimum_size.x = 430
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	card.grow_vertical = GROW_DIRECTION_BOTH
	card.offset_left = 70
	add_child(card)
	var v: VBoxContainer = f.body
	v.add_theme_constant_override("separation", 12)
	v.add_child(k.label(texts.title.format({"place": room.name.to_lower()}), 14, "text", true, true))
	var i := sim.room
	var days := sim.days_in(i - 1) if i > 0 else []
	var words: String = texts.days if not days.is_empty() and days[1] > days[0] else texts.first
	v.add_child(k.label(words.format({"day": sim.day(), "before": Content.rooms()[maxi(0, i - 1)].name.to_lower(), "days": days[1] - days[0] if not days.is_empty() else 0}).replace(" 1 days", " one day"), -1, "accent", true, true))
	v.add_child(k.label(place.get("arrive", room.blurb), 1, "text", false, true))
	v.add_child(HSeparator.new())
	v.add_child(k.label(texts.new, -1, "muted", true))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 4)
	v.add_child(flow)
	var list := CityMap.news(room.tier)
	flow.add_child(k.chip("move", "%d x %d tiles" % [room.size[0], room.size[1]], "text"))
	for n in mini(6, list.size()): flow.add_child(k.chip(list[n][0], list[n][1], "text"))
	if list.size() > 6: flow.add_child(k.chip("plus", "%d more" % (list.size() - 6)))
	var b := k.button(texts.go, finish, "accent", "package")
	b.custom_minimum_size.y = 48
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	card.modulate.a = 0.0
	card.offset_transform_enabled = true
	card.offset_transform_position = Vector2(-50, 0)
	var t := card.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "modulate:a", 1.0, 0.45).set_delay(0.55)
	t.tween_property(card, "offset_transform_position:x", 0.0, 0.6).set_delay(0.55)

func _sweep(t: float) -> void:
	var part := 1.0 - pow(1.0 - clampf(t / SWEEP, 0.0, 1.0), 2.4)
	world.yaw_target = _yaw + TURN * (1.0 - part)
	world.dist_target = _dist * lerpf(0.95, 1.12, part)

func _process(delta: float) -> void:
	if _over: return
	_age += minf(delta, 0.1)
	_sweep(_age)
	if _age > STAY: finish()

## Back to the game. The camera glides to its usual place.
func finish() -> void:
	if _over or _age < 0.3: return
	_over = true
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	world.yaw_target = _yaw
	world.dist_target = _dist
	world.side_shift = 0.0
	done.emit()
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.25)
	t.tween_callback(queue_free)

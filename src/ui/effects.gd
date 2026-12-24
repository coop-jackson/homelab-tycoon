extends Control
## Short-lived extras over the room, under all panels: money pops, the name tag at the mouse and the
## fade when the lab moves to another room.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Drawer := preload("res://src/ui/drawer.gd")

const POP_SECONDS := 2.6

var sim: Sim
var world: Node
var k: UiKit
var _tag: PanelContainer
var _tag_name: Label
var _tag_state: Label
var _tag_icon: TextureRect
var _pop_clock := 0.0
var _paid_until := 0.0     ## game hour up to which income was shown

func setup(p_sim: Sim, p_world: Node, kit: UiKit) -> void:
	sim = p_sim
	world = p_world
	k = kit
	_paid_until = sim.hours
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_tag = k.panel("panel", 8, 8)
	_tag.mouse_filter = MOUSE_FILTER_IGNORE
	_tag.visible = false
	add_child(_tag)
	var v := k.col(0)
	_tag.add_child(v)
	_tag_name = k.label("", -1, "text", true)
	v.add_child(_tag_name)
	var r := k.row(5)
	v.add_child(r)
	_tag_icon = k.icon("check", 15)
	r.add_child(_tag_icon)
	_tag_state = k.label("", -3)
	r.add_child(_tag_state)
	world.room_entered.connect(_enter_room)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_update_tag()
	_pop_clock += delta
	if _pop_clock > POP_SECONDS:
		_pop_clock = 0.0
		_show_income()


# --- Name tag -------------------------------------------------------------------------------------

func _update_tag() -> void:
	var on: Dictionary = world.hovered
	_tag.visible = on.uid != 0 and on.uid != world.selection.uid
	if not _tag.visible:
		return
	var text := ["", "", "good"]   # name, state, color
	if on.kind == "device" and sim.devices.has(on.uid):
		var trouble := sim.device_incident(on.uid)
		text = [Content.item(sim.devices[on.uid].type).name, "Running", "good"]
		if not trouble.is_empty(): text = [text[0], trouble.name, "bad"]
		elif sim.lab_down(): text = [text[0], "No power", "bad"]
	elif on.kind == "furniture":
		var f := sim.find_furniture(on.uid)
		if f.is_empty(): return
		var info: Dictionary = Content.furniture()[f.type]
		text = [info.name, "%d of %d slots free" % [f.slots.count(0), f.slots.size()] if not f.slots.is_empty() else "+%s cooling" % Drawer.with_unit(info.cooling, "W") if info.has("cooling") else "+%d comfort" % info.comfort if info.has("comfort") else "", "muted"]
	elif on.kind == "art":
		var a := sim.find_art(on.uid)
		if a.is_empty(): return
		text = [Content.item(a.type).name, Content.item(a.type).by, "muted"]
	elif on.kind == "fixture":
		if not world.builtin.has(on.uid): return
		text = [world.builtin.list[on.uid].name, "", "muted"]
	elif on.kind in ["person", "cat"]:
		text = [_who(on), "", "muted"]
		if text[0] == "":
			_tag.visible = false
			return
	_tag_name.text = text[0]
	_tag_state.text = text[1]
	_tag_state.get_parent().visible = text[1] != ""
	_tag_state.add_theme_color_override("font_color", k.c(text[2]))
	_tag_icon.modulate = k.c(text[2])
	_tag_icon.visible = text[2] != "muted"
	_tag_icon.texture = load("res://assets/icons/%s.svg" % ("triangle-alert" if text[2] == "bad" else "check"))
	_tag.reset_size()
	_tag.position = (world._mouse + Vector2(18, 20)).clamp(Vector2.ZERO, size - _tag.size)

## Employees have a job on their tag. Everybody knows who the others are.
func _who(on: Dictionary) -> String:
	var all: Array = world.people.everyone()
	var number: int = -2 - int(on.uid)
	if on.kind == "cat" or number >= all.size(): return ""
	return Content.staff()[all[number].job].name if Content.staff().has(all[number].job) else ""


# --- Money pops -----------------------------------------------------------------------------------

func _show_income() -> void:
	var earned: float = sim.income().gross / 24.0 * (sim.hours - _paid_until)
	if earned < 1.0:
		return
	_paid_until = sim.hours
	var busy := sim.devices.keys().filter(func(uid): return sim.device_online(uid))
	if not busy.is_empty():
		pop("+$" + Sim.commas(floorf(earned)), world.screen_pos(busy.pick_random()), "good")

func pop(text: String, at: Vector2, color: String) -> void:
	if at.x < 0.0:
		return
	var l := k.label(text, 3, color, true)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", k.c("panel"))
	add_child(l)
	l.position = at - l.get_minimum_size() / 2.0
	l.modulate.a = 0.0
	var t := l.create_tween()
	t.tween_property(l, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(l, "position:y", l.position.y - 46.0, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(1.0)
	t.tween_callback(l.queue_free)


# --- Moving to another room -----------------------------------------------------------------------

func _enter_room(room: Dictionary) -> void:
	if not is_visible_in_tree(): return      # The ride and its welcome already do this, see moving.gd.
	var cover := ColorRect.new()
	cover.color = Color(world.style.bg_bottom)
	cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cover.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cover)
	var card := k.panel("panel", 22)
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(PRESET_CENTER)
	card.grow_horizontal = GROW_DIRECTION_BOTH
	card.grow_vertical = GROW_DIRECTION_BOTH
	cover.add_child(card)
	var v := k.col(2)
	card.add_child(v)
	for line in [k.label(room.name, 16, "text", true)]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(line)
	var t := cover.create_tween()
	t.tween_interval(1.1)
	t.tween_property(cover, "modulate:a", 0.0, 0.7)
	t.tween_callback(cover.queue_free)

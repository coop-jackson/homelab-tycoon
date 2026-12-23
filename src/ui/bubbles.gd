extends Control
## Speech bubbles above people in the room. They follow whoever speaks and fade by themselves.

const UiKit := preload("res://src/ui/ui_kit.gd")

const SECONDS := 2.6
const PER_LETTER := 0.035

var world: Node
var k: UiKit
var _open := []          ## {who, box, left}

func setup(p_world: Node, kit: UiKit) -> void:
	world = p_world
	k = kit
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	world.person_said.connect(open)

## more: extra seconds, for lines worth reading.
func open(text: String, who: Node3D, more := 0.0) -> void:
	for b in _open:
		if b.who == who: b.left = 0.0
	var box := PanelContainer.new()
	var style := k.box("note", 12, 7)
	style.content_margin_left = 13
	style.content_margin_right = 13
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var line := k.label(text, -1, "text", true, text.length() > 46)
	if text.length() > 46: line.custom_minimum_size.x = 330
	box.add_child(line)
	box.draw.connect(_draw_tail.bind(box, style.bg_color))
	add_child(box)
	box.reset_size()
	box.pivot_offset = Vector2(box.size.x / 2.0, box.size.y + 10.0)
	box.scale = Vector2.ONE * 0.6
	box.modulate.a = 0.0
	var t := box.create_tween().set_parallel()
	t.tween_property(box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(box, "modulate:a", 1.0, 0.12)
	_open.append({"who": who, "box": box, "left": SECONDS + text.length() * PER_LETTER + more})
	_process(0.0)

static func _draw_tail(box: Control, color: Color) -> void:
	var x := box.size.x / 2.0
	var y := box.size.y - 1.0
	box.draw_colored_polygon(PackedVector2Array([Vector2(x - 8, y), Vector2(x + 8, y), Vector2(x + 1, y + 10)]), color)

func _process(delta: float) -> void:
	for b in _open.duplicate():
		b.left -= delta
		if not is_instance_valid(b.who) or not b.who.visible or b.left < -0.3:
			b.box.queue_free()
			_open.erase(b)
			continue
		if b.left < 0.0: b.box.modulate.a = 1.0 + b.left / 0.3
		var head: Vector3 = b.who.global_position + Vector3(0, b.who.hips.y + 1.02, 0)
		b.box.visible = not world.camera.is_position_behind(head)
		var at: Vector2 = world.to_screen(world.camera.unproject_position(head)) - Vector2(b.box.size.x / 2.0, b.box.size.y + 10.0)
		b.box.position = at.clamp(Vector2(8, 8), (size - b.box.size - Vector2(8, 8)).max(Vector2(8, 8)))

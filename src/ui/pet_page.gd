extends HBoxContainer
## Choose the pet: a turning preview on the left, the kinds and their coats on the right.
## Call setup(kit, pet), listen to changed(pet).

signal changed(pet: Dictionary)

const UiKit := preload("res://src/ui/ui_kit.gd")
const Pets := preload("res://src/core/pets.gd")
const PetModel := preload("res://src/world/pet_model.gd")
const Turntable := preload("res://src/ui/turntable.gd")

const STAGE := Vector2(250, 270)

var k: UiKit
var pet := {}
var table: Turntable
var _model := {}
var _holder: Node3D
var _right: VBoxContainer
var _joy := 0.0
var _life := 0.0

func setup(kit: UiKit, p_pet: Dictionary) -> void:
	k = kit
	pet = Pets.clean(p_pet)
	add_theme_constant_override("separation", 18)
	var left := k.col(10)
	left.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(left)
	table = Turntable.new()
	left.add_child(table)
	table.setup(k, STAGE)
	table.foot(0.3)
	table.camera.look_at_from_position(Vector3(0, 0.95, 2.45), Vector3(0, 0.2, 0))
	var surprise := k.button("Surprise me", _surprise, "accent", "sparkles")
	surprise.custom_minimum_size.y = 42
	left.add_child(surprise)
	_right = k.col(8)
	_right.custom_minimum_size.x = 400
	add_child(_right)
	_show()

func _show() -> void:
	if _holder: _holder.free()
	_holder = Node3D.new()
	table.stand.add_child(_holder)
	_model = PetModel.build(table.kit, _holder, pet)
	_model.curled.visible = false
	for c in _right.get_children(): c.queue_free()
	var kinds := HFlowContainer.new()
	kinds.add_theme_constant_override("h_separation", 6)
	kinds.add_theme_constant_override("v_separation", 6)
	_right.add_child(kinds)
	for kind in Pets.kinds():
		var b := k.button(kind.name, _pick.bind(kind.id, ""), "accent" if kind.id == pet.kind else "normal")
		b.set_meta("id", kind.id)
		kinds.add_child(b)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	_right.add_child(gap)
	for coat in Pets.kind(pet).coats:
		var b := k.button(coat.name, _pick.bind(pet.kind, coat.id), "accent" if coat.id == pet.coat else "normal")
		b.set_meta("id", coat.id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 38
		b.add_child(_dots(coat))
		_right.add_child(b)

## The colors of a coat, at the right end of its button.
func _dots(coat: Dictionary) -> Control:
	var row := k.row(4)
	row.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	row.grow_horizontal = GROW_DIRECTION_BEGIN
	row.grow_vertical = GROW_DIRECTION_BOTH
	row.offset_right = -12
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var seen := []
	for part in ["main", "belly", "mark", "mark2"]:
		var color: String = coat.get(part, "")
		if color == "" or seen.has(color): continue
		seen.append(color)
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(16, 16)
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		var s := StyleBoxFlat.new()
		s.bg_color = Color(color)
		s.set_corner_radius_all(8)
		s.set_border_width_all(1)
		s.border_color = Color(k.c("text"), 0.3)
		dot.add_theme_stylebox_override("panel", s)
		row.add_child(dot)
	return row

func _pick(kind: String, coat: String) -> void:
	var next := Pets.clean({"kind": kind, "coat": coat})
	if next == pet: return
	pet = next
	_joy = 1.1
	_show()
	changed.emit(pet.duplicate())

func _surprise() -> void:
	var before := pet
	while pet == before:
		var kind: Dictionary = Pets.kinds().pick_random()
		pet = {"kind": kind.id, "coat": kind.coats.pick_random().id}
	_joy = 1.1
	_show()
	changed.emit(pet.duplicate())

func _process(delta: float) -> void:
	if _holder == null or not is_visible_in_tree(): return
	_life += delta
	_joy = maxf(0.0, _joy - delta)
	_holder.position.y = 0.07 * absf(sin(_joy * 5.7))
	_model.tail.rotation = Vector3(-0.45, 0, sin(_life * (9.0 if _joy > 0.0 else 2.2)) * 0.45)

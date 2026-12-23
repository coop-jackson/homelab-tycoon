extends Control
## A story event in the middle of the screen: first the choices, then what happened.
## Also used for the "while you were away" note.

const Sim := preload("res://src/core/sim.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")

signal closed

var sim: Sim
var k: UiKit
var _event := ""
var _result := ""
var _opened := 0         ## a card can pop up under a moving mouse, so the first moment takes no clicks
var _note := []          ## [icon, title, text] for simple notes

func setup(p_sim: Sim, kit: UiKit) -> void:
	sim = p_sim
	k = kit
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false

func is_open() -> bool:
	return _event != "" or not _note.is_empty()

func ask(id: String) -> void:
	_event = id
	_result = ""
	_opened = Time.get_ticks_msec()
	_draw_card()

func note(icon_name: String, title: String, text: String) -> void:
	_note = [icon_name, title, text]
	_draw_card()

## Rebuilds after a style change without losing the open event.
func restore(other: Control) -> void:
	_event = other._event
	_result = other._result
	_note = other._note
	if is_open():
		_draw_card()

func _close() -> void:
	_event = ""
	_result = ""
	_note = []
	visible = false
	closed.emit()

func _draw_card() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	visible = true
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.38)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	var p := k.panel("panel", 26)
	p.custom_minimum_size.x = 520
	center.add_child(p)
	var v := k.col(14)
	p.add_child(v)

	var icon_name: String
	var title: String
	var text: String
	if _event != "":
		var e := sim.story.definition(_event)
		icon_name = e.icon
		title = e.title
		text = _scaled(_result if _result != "" else str(e.text))
	else:
		icon_name = _note[0]
		title = _note[1]
		text = _note[2]
	var head := k.row(14)
	v.add_child(head)
	head.add_child(k.icon(icon_name, 34, "accent"))
	head.add_child(k.label(title, 9, "text", true, true))
	v.add_child(k.label(text, 1, "text", false, true))

	if _event != "" and _result == "":
		var choices: Array = sim.story.definition(_event).choices
		for i in choices.size():
			var c: Dictionary = choices[i]
			var b := k.button(_scaled(c.text), func(): _choose(i), "accent" if i == 0 else "normal")
			b.custom_minimum_size.y = 44
			b.disabled = not sim.story.affordable(c)
			if b.disabled:
				b.tooltip_text = "You need $%s." % Sim.commas(sim.story.cost_of(c))
			var pair := k.col(3)
			v.add_child(pair)
			pair.add_child(b)
			var hint := _hint(c)
			if hint != "":
				var l := k.label(hint, -3, "muted", false, true)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				pair.add_child(l)
	else:
		var b := k.button("Continue", _close, "accent")
		b.custom_minimum_size.y = 44
		v.add_child(b)
	p.modulate.a = 0.0
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.18)

const TOO_SOON := 450

func _choose(i: int) -> void:
	if Time.get_ticks_msec() - _opened < TOO_SOON:
		return
	# The event may have settled itself while the card was open.
	if sim.story.state.pending != _event:
		_close()
		return
	_result = sim.story.choose(i)
	_draw_card()

## Prices in the texts are written for the bedroom. Later rooms scale them up.
func _scaled(text: String) -> String:
	var scale := sim.story.money_scale()
	if scale == 1.0:
		return text
	var out := ""
	var at := 0
	for found in RegEx.create_from_string("\\$([0-9,]*[0-9])").search_all(text):
		out += text.substr(at, found.get_start() - at) + "$" + Sim.commas(float(found.get_string(1).replace(",", "")) * scale)
		at = found.get_end()
	return out + text.substr(at)

func _hint(c: Dictionary) -> String:
	var parts := []
	if c.effects.has("job"):
		parts.append("Takes %d hours of your time" % c.effects.job.hours)
	if c.effects.has("guests"):
		parts.append("Visitors stay for a while")
	if c.effects.has("gamble"):
		parts.append("Could go either way")
	return ". ".join(parts)

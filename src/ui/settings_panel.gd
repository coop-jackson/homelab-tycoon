extends VBoxContainer
## Sound and picture settings. The menu shows this in place of its buttons.

const UiKit := preload("res://src/ui/ui_kit.gd")

signal volume_changed(channel: String, value: float, done: bool)   ## done: the slider was let go
signal quality_picked(id: String)
signal problem_picked(id: String)
signal guide_picked(on: bool)
signal size_picked(value: float)
signal nights_picked(on: bool)
signal back_pressed

const CHANNELS := [["music", "Music"], ["effects", "Effects"], ["ambience", "Server hum and rain"]]
const SIZES := [[0.9, "Small"], [1.0, "Normal"], [1.15, "Large"]]
const QUALITY := [["low", "Fast"], ["medium", "Balanced"], ["high", "Beautiful"]]
const PROBLEM := [["go", "Go on"], ["slow", "Slow down"], ["pause", "Pause"]]

func setup(k: UiKit, settings: Dictionary, guide: bool) -> void:
	add_theme_constant_override("separation", 10)
	add_child(k.label("Sound", 1, "text", true))
	for ch in CHANNELS:
		var id: String = ch[0]
		var head := k.row(8)
		add_child(head)
		head.add_child(k.label(ch[1], -1))
		head.add_child(k.gap())
		var number := k.label("", -1, "muted")
		head.add_child(number)
		var s := k.slider(float(settings["volume_" + id]))
		s.name = id
		add_child(s)
		var show_number := func(v: float) -> void: number.text = "%d%%" % roundi(v * 100.0) if v > 0.0 else "Off"
		show_number.call(s.value)
		s.value_changed.connect(func(v: float):
			show_number.call(v)
			volume_changed.emit(id, v, false))
		s.drag_ended.connect(func(_moved: bool): volume_changed.emit(id, s.value, true))
	add_child(k.label("Interface size", 1, "text", true))
	var sizes := k.row(8)
	add_child(sizes)
	for s in SIZES:
		var b := k.button(s[1], func(): size_picked.emit(s[0]), "accent" if is_equal_approx(settings.size, s[0]) else "normal")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sizes.add_child(b)
	add_child(k.label("Picture", 1, "text", true))
	var picks := k.row(8)
	add_child(picks)
	for q in QUALITY:
		var b := k.button(q[1], func(): quality_picked.emit(q[0]), "accent" if settings.quality == q[0] else "normal")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picks.add_child(b)
	add_child(k.label("Pick Fast if the game stutters. F11 switches full screen.", -3, "muted", false, true))
	add_child(k.label("Evenings and nights", 1, "text", true))
	var nights := k.row(8)
	add_child(nights)
	for on in [true, false]:
		var b := k.button("On" if on else "Always day", func(): nights_picked.emit(on), "accent" if settings.nights == on else "normal")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nights.add_child(b)
	add_child(k.label("When something breaks", 1, "text", true))
	var react := k.row(8)
	add_child(react)
	for q in PROBLEM:
		var b := k.button(q[1], func(): problem_picked.emit(q[0]), "accent" if settings.on_problem == q[0] else "normal")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		react.add_child(b)
	var hint := k.row(8)
	add_child(hint)
	hint.add_child(k.label("Point at the next step", 1, "text", true))
	hint.add_child(k.gap())
	for on in [true, false]:
		hint.add_child(k.button("On" if on else "Off", func(): guide_picked.emit(on), "accent" if guide == on else "normal"))
	var space := Control.new()
	space.custom_minimum_size.y = 4
	add_child(space)
	var back := k.button("Back", func(): back_pressed.emit(), "accent")
	back.custom_minimum_size.y = 46
	add_child(back)

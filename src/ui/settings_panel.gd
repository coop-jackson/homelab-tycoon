extends VBoxContainer
## Sound and picture settings. The menu shows this in place of its buttons.

const UiKit := preload("res://src/ui/ui_kit.gd")

signal volume_changed(channel: String, value: float, done: bool)   ## done: the slider was let go
signal quality_picked(id: String)
signal problem_picked(id: String)
signal guide_picked(on: bool)
signal trouble_picked(id: String)
signal size_picked(value: float)
signal nights_picked(on: bool)
signal rumble_picked(on: bool)
signal back_pressed

const CHANNELS := [["music", "Music"], ["effects", "Effects"], ["ambience", "Server hum and outside"]]
const SIZES := [[0.9, "Small"], [1.0, "Normal"], [1.15, "Large"]]
const QUALITY := [["low", "Fast"], ["medium", "Balanced"], ["high", "Beautiful"]]
const TROUBLE := [["rare", "Rarely"], ["some", "Sometimes"], ["often", "Often"]]
const PROBLEM := [["go", "Go on"], ["slow", "Slow down"], ["pause", "Pause"]]

## A name and a row of buttons, one of which is on.
func _choice(k: UiKit, text: String, options: Array, now: Variant, picked: Signal, tip: String) -> void:
	var r := k.row(6)
	r.tooltip_text = tip
	r.mouse_filter = MOUSE_FILTER_PASS
	add_child(r)
	var name := k.label(text, -1)
	name.custom_minimum_size.x = 132
	r.add_child(name)
	for o in options:
		var on: bool = is_equal_approx(float(now), o[0]) if o[0] is float else now == o[0]
		var b := k.button(o[1], func(): picked.emit(o[0]), "accent" if on else "normal", "", tip)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed"]:
			var st: StyleBoxFlat = b.get_theme_stylebox(state)
			st.content_margin_left = 6
			st.content_margin_right = 6
		r.add_child(b)

## gamepad: one is connected, so its setting shows.
func setup(k: UiKit, settings: Dictionary, guide: bool, trouble: String, gamepad := false) -> void:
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
	add_child(k.label("Game", 1, "text", true))
	_choice(k, "Things break", TROUBLE, trouble, trouble_picked, "How often something goes wrong in this world")
	_choice(k, "When they do", PROBLEM, settings.on_problem, problem_picked, "What fast time does while a problem waits for you")
	_choice(k, "Show the next step", [[true, "On"], [false, "Off"]], guide, guide_picked, "An arrow for the first goals")
	if gamepad: _choice(k, "Vibration", [[true, "On"], [false, "Off"]], settings.rumble, rumble_picked, "A soft tap in the gamepad when something is put down")
	add_child(k.label("Picture", 1, "text", true))
	_choice(k, "Quality", QUALITY, settings.quality, quality_picked, "Pick Fast if the game stutters. F11 switches full screen.")
	_choice(k, "Nights", [[true, "On"], [false, "Always day"]], settings.nights, nights_picked, "The light follows the clock")
	_choice(k, "Interface size", SIZES, settings.size, size_picked, "")
	var space := Control.new()
	space.custom_minimum_size.y = 4
	add_child(space)
	var back := k.button("Back", func(): back_pressed.emit(), "accent")
	back.custom_minimum_size.y = 46
	add_child(back)

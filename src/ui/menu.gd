extends Control
## Title screen and pause menu, including the art style picker.

const UiKit := preload("res://src/ui/ui_kit.gd")
const Styles := preload("res://src/world/styles.gd")
const SettingsPanel := preload("res://src/ui/settings_panel.gd")

signal continue_pressed
signal new_pressed
signal quit_pressed
signal style_picked(id: String)
signal volume_changed(channel: String, value: float, done: bool)

var k: UiKit
var is_title := true
var has_save := false
var style_id := "cozy"
var note := ""             ## something the player should know, like a damaged save
var settings: Dictionary       ## shared with main.gd
var in_settings := false       ## the settings page is open
var _confirm := false

func _init() -> void:
	visibility_changed.connect(func(): if not visible: in_settings = false)

func show_settings(on: bool) -> void:
	in_settings = on
	build(k)

func build(kit: UiKit) -> void:
	k = kit
	_confirm = false
	theme = k.theme
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	for child in get_children():
		child.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.0 if is_title else 0.4)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	var p := k.panel("panel", 28)
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_vertical = GROW_DIRECTION_BOTH
	p.offset_left = 70
	p.custom_minimum_size.x = 430
	add_child(p)
	var v := k.col(12)
	p.add_child(v)
	v.add_child(k.label("Homelab Tycoon", 23, "text", true))
	v.add_child(k.label("From a spare laptop to a data center." if is_title else "Paused", 0, "muted"))
	v.add_child(_space(4))
	if note != "":
		var warn := k.row(8)
		warn.add_child(k.icon("triangle-alert", 20, "bad"))
		warn.add_child(k.label(note, -2, "bad", false, true))
		v.add_child(warn)
	if in_settings:
		var page := SettingsPanel.new()
		page.setup(k, settings)
		page.volume_changed.connect(volume_changed.emit)
		page.back_pressed.connect(show_settings.bind(false))
		v.add_child(page)
		return
	if not is_title or has_save:
		v.add_child(_big("Continue", func(): continue_pressed.emit(), "accent"))
	var fresh := _big("New game", Callable(), "normal" if has_save or not is_title else "accent")
	fresh.pressed.connect(func():
		if has_save and not _confirm:
			_confirm = true
			fresh.text = "This replaces your save. Click again to start."
		else:
			new_pressed.emit())
	v.add_child(fresh)
	var pair := k.row(12)
	v.add_child(pair)
	for b in [_big("Settings", show_settings.bind(true), "normal"), _big("Save and quit" if not is_title else "Quit", func(): quit_pressed.emit(), "normal")]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		pair.add_child(b)
	v.add_child(_space(6))
	v.add_child(k.label("Art style drafts", 1, "text", true))
	for i in Styles.LIST.size():
		var s: Dictionary = Styles.LIST[i]
		var b := k.button("", func(): style_picked.emit(s.id), "normal")
		b.custom_minimum_size = Vector2(0, 70)
		if s.id == style_id:
			for state in ["normal", "hover", "pressed"]:
				var on := k.box("panel2", 8, 8)
				on.set_border_width_all(3)
				on.border_color = k.c("accent")
				b.add_theme_stylebox_override(state, on)
		v.add_child(b)
		var r := k.row(10)
		r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		r.offset_left = 12
		r.offset_right = -12
		b.add_child(r)
		var sw := HBoxContainer.new()
		sw.add_theme_constant_override("separation", 0)
		sw.mouse_filter = MOUSE_FILTER_IGNORE
		sw.size_flags_vertical = SIZE_SHRINK_CENTER
		r.add_child(sw)
		for key in ["wall", "floor", "accent", "accent2"]:
			var dot := ColorRect.new()
			dot.color = Color(s.colors[key])
			dot.custom_minimum_size = Vector2(13, 34)
			dot.mouse_filter = MOUSE_FILTER_IGNORE
			sw.add_child(dot)
		var info := k.col(0)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		r.add_child(info)
		info.add_child(k.label("%s  (F%d)" % [s.name, i + 1], -1, "text", true))
		info.add_child(k.label(s.text, -5, "muted", false, true))
	if not is_title:
		v.add_child(_space(2))
		v.add_child(k.label("WASD pan, Q and E rotate, wheel zooms, middle mouse looks around. Space pauses, 1 to 3 set speed.", -4, "muted", false, true))

func _space(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = h
	return s

func _big(text: String, action: Callable, kind: String) -> Button:
	var b := k.button(text, action, kind)
	b.custom_minimum_size.y = 46
	return b

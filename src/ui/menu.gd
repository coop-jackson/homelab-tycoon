extends Control
## Title screen, pause menu, list of worlds, new world and look pages. host is main.gd.

const Sim := preload("res://src/core/sim.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const Styles := preload("res://src/world/styles.gd")
const Designs := preload("res://src/ui/designs.gd")
const SettingsPanel := preload("res://src/ui/settings_panel.gd")
const Content := preload("res://src/core/content.gd")
const Album := preload("res://src/core/album.gd")
const CharacterEditor := preload("res://src/ui/character_editor.gd")
const PetPage := preload("res://src/ui/pet_page.gd")

const NAMES := ["My homelab", "Closet Cloud", "Basement Bytes", "Rack and Roll", "The Server Den", "Blinking Lights", "Uptime Manor", "Packet Palace"]

var host: Node
var k: UiKit
var is_title := true
var page := "main"         ## main, worlds, new, look, character, pet or settings
var _came_from := "look"   ## the page that opened the character or the pet page
var note := ""             ## something the player should know, like a damaged save
var _remove_path := ""     ## world whose trash button was pressed once

func open(p_page: String) -> void:
	page = p_page
	_remove_path = ""
	build(k)

## Escape and Back buttons. Returns false when there is nothing to go back to.
func back() -> bool:
	if page == "main":
		return false
	if page == "new":
		host.cancel_new_world()
	elif page in ["character", "pet"]:
		open(_came_from)
	else:
		open("main")
	return true

func build(kit: UiKit) -> void:
	k = kit
	theme = k.theme
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	for child in get_children():
		child.queue_free()
	var shade := ColorRect.new()
	# The room stays clear while its look is being chosen.
	shade.color = Color(0, 0, 0, 0.0 if is_title or page in ["look", "character", "pet"] else 0.4)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	var p := k.panel("panel", 28)
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_vertical = GROW_DIRECTION_BOTH
	p.offset_left = 70
	p.custom_minimum_size.x = 440
	add_child(p)
	# Pages that are taller than the window scroll.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll)
	var v := k.col(12)
	scroll.add_child(v)
	call("_page_" + page, v)
	_fit(scroll, v)
	v.minimum_size_changed.connect(_fit.bind(scroll, v))     # Wrapped text settles a frame later.

func _fit(scroll: ScrollContainer, v: Control) -> void:
	var want := v.get_combined_minimum_size().y
	var room := get_viewport_rect().size.y - 76.0
	scroll.custom_minimum_size.y = minf(want, room)
	scroll.clip_contents = want > room     # Clipping would cut off borders and shadows.

func _title(v: Control, text: String, below := "") -> void:
	v.add_child(k.label(text, 23 if page == "main" else 14, "text", true))
	if below != "":
		v.add_child(k.label(below, 0, "muted", false, true))

func _page_main(v: Control) -> void:
	_title(v, "Homelab Tycoon", "" if is_title else str(host.sim.world.name))
	v.add_child(_space(4))
	if note != "":
		var warn := k.row(8)
		warn.add_child(k.icon("triangle-alert", 20, "bad"))
		warn.add_child(k.label(note, -2, "bad", false, true))
		v.add_child(warn)
	if not is_title:
		v.add_child(_big("Continue", host.resume, "accent"))
		v.add_child(_big("Room and look", open.bind("look")))
		var middle := k.row(12)
		v.add_child(middle)
		for b in [_big("Album", open.bind("album")), _big("Settings", open.bind("settings"))]:
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			middle.add_child(b)
		var pair := k.row(12)
		v.add_child(pair)
		for b in [_big("Save and exit", host.exit_to_title), _big("Save and quit", host.quit)]:
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			pair.add_child(b)
		if host.pad.on: return
		v.add_child(_space(2))
		v.add_child(k.label("WASD move    Q E or right mouse spin    Wheel zoom    Space pause    + - speed    1 to 5 buttons", -4, "muted", false, true))
		return
	if host.has_world():
		v.add_child(_big("Continue %s" % host.sim.world.name, host.resume, "accent"))
	v.add_child(_big("New world", host.begin_new_world, "normal" if host.has_world() else "accent"))
	if host.has_world():
		v.add_child(_big("Load world", open.bind("worlds")))
	var pair := k.row(12)
	v.add_child(pair)
	for b in [_big("Settings", open.bind("settings")), _big("Quit", host.quit)]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		pair.add_child(b)

func _page_settings(v: Control) -> void:
	_title(v, "Settings")
	var panel := SettingsPanel.new()
	panel.setup(k, host.settings, host.sim.world.get("guide", true), host.sim.world.get("trouble", "some"), host.pad.known())
	panel.problem_picked.connect(host.set_on_problem)
	panel.guide_picked.connect(host.set_guide)
	panel.volume_changed.connect(host.set_volume)
	panel.quality_picked.connect(host.set_quality)
	panel.size_picked.connect(host.set_interface_size)
	panel.nights_picked.connect(host.set_nights)
	panel.trouble_picked.connect(host.set_trouble)
	panel.rumble_picked.connect(host.set_rumble)
	panel.back_pressed.connect(back)
	if host.pad.known(): add_child(host.pad.view.picture(k))
	v.add_child(panel)


# --- Worlds ---------------------------------------------------------------------------------------

func _page_worlds(v: Control) -> void:
	_title(v, "Your worlds")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := k.col(8)
	scroll.add_child(list)
	var worlds: Array = host.worlds()
	for w in worlds:
		var p := k.panel("panel2", 11, 10)
		list.add_child(p)
		var r := k.row(8)
		p.add_child(r)
		var info := k.col(0)
		r.add_child(info)
		info.add_child(k.label(w.name, 1, "text", true))
		info.add_child(k.label("%s, day %d, $%s" % [w.room, w.day, Sim.commas(w.money)] if w.readable else "This save is damaged", -2, "muted" if w.readable else "bad"))
		var sure: bool = _remove_path == w.path
		var trash := k.button("Remove?" if sure else "", func(): _remove(w.path), "danger" if sure else "ghost", "trash-2", "Click again to remove this world" if sure else "Remove this world")
		trash.size_flags_vertical = SIZE_SHRINK_CENTER
		r.add_child(trash)
		var play := k.button("Play", func(): host.open_world(w.path), "accent")
		play.size_flags_vertical = SIZE_SHRINK_CENTER
		r.add_child(play)
	scroll.custom_minimum_size.y = minf(520.0, worlds.size() * 76.0)
	v.add_child(_big("Back", back))

func _remove(path: String) -> void:
	if _remove_path != path:
		_remove_path = path
		build(k)
	else:
		_remove_path = ""
		host.remove_world(path)


func _page_album(v: Control) -> void:
	var list := Album.pictures(host.world_path)
	_title(v, "Album", "" if not list.is_empty() else "Empty so far. F12 takes a picture.")
	if not list.is_empty():
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size.y = minf(590.0, ceilf(list.size() / 2.0) * 296.0)
		v.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 16)
		scroll.add_child(grid)
		list.reverse()
		for p in list:
			grid.add_child(_print(p))
	v.add_child(_big("Back", back, "accent"))

## One picture as a paper print with a caption.
func _print(p: Dictionary) -> Control:
	var paper := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#fffdf8")
	st.set_corner_radius_all(3)
	st.set_content_margin_all(12)
	st.shadow_size = 6
	st.shadow_color = Color(0, 0, 0, 0.18)
	st.shadow_offset = Vector2(0, 3)
	paper.add_theme_stylebox_override("panel", st)
	paper.mouse_filter = MOUSE_FILTER_PASS
	var v := k.col(8)
	paper.add_child(v)
	var picture := TextureRect.new()
	picture.texture = Album.load_picture(host.world_path, str(p.file))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size = Vector2(384, 216)
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(picture)
	var r := k.row()
	v.add_child(r)
	for text in [str(p.text), "Day %d" % int(p.day) if not str(p.text).begins_with("Day ") else ""]:
		var l := k.label(text, -1, "text", true)
		l.add_theme_color_override("font_color", Color("#3b3330"))
		if r.get_child_count() == 0:
			l.clip_text = true
			l.size_flags_horizontal = SIZE_EXPAND_FILL
		r.add_child(l)
	var price: float = Content.Makers.data().photo.price
	var b := k.button("Frame it  $%d" % price, func(): _frame(str(p.file)), "normal", "", "Hang it on a wall")
	b.disabled = host.sim.money < price
	r.add_child(b)
	return paper

## Buys a frame for a picture and hangs it up right away.
func _frame(file: String) -> void:
	var type := Album.framed(host.world_path, file)
	if type == "": return
	host.resume()
	host.hud.buy(type)


# --- New world and look ---------------------------------------------------------------------------

func _page_new(v: Control) -> void:
	_title(v, "New world")
	v.add_child(k.label("Name your lab", -2, "muted"))
	var r := k.row(8)
	v.add_child(r)
	var edit := k.line_edit(host.sim.world.name)
	edit.max_length = 28
	edit.text_changed.connect(func(text: String): host.sim.world.name = text.strip_edges())
	edit.text_submitted.connect(func(_t): host.start_new_world())
	r.add_child(edit)
	r.add_child(k.button("", func(): _random_name(edit), "normal", "rotate-cw", "Another name"))
	_look_choices(v)
	v.add_child(_space(2))
	var pair := k.row(12)
	v.add_child(pair)
	var cancel := _big("Back", back)
	pair.add_child(cancel)
	var go := _big("Move in", host.start_new_world, "accent")
	go.size_flags_horizontal = SIZE_EXPAND_FILL
	pair.add_child(go)

func _random_name(edit: LineEdit) -> void:
	var others := NAMES.filter(func(n): return n != edit.text)
	edit.text = others.pick_random()
	host.sim.world.name = edit.text

func _page_look(v: Control) -> void:
	_title(v, "Room and look")
	_look_choices(v)
	v.add_child(_big("Back", back, "accent"))

func _page_character(v: Control) -> void:
	_title(v, "Your character")
	var editor := CharacterEditor.new()
	editor.name = "Character"
	editor.setup(k, host.sim.character, host.settings.awards)
	editor.changed.connect(host.set_character)
	v.add_child(editor)
	v.add_child(_big("Back", back, "accent"))

func _page_pet(v: Control) -> void:
	_title(v, "Your pet")
	var choice := PetPage.new()
	choice.name = "Pet"
	choice.setup(k, host.sim.world.pet)
	choice.changed.connect(host.set_pet)
	v.add_child(choice)
	v.add_child(_big("Back", back, "accent"))

func _open_side(which: String) -> void:
	_came_from = page
	open(which)

func _look_choices(v: Control) -> void:
	var w: Dictionary = host.sim.world
	var both := k.row(10)
	v.add_child(both)
	for side in [["Your character", "character", "users"], ["Your pet", "pet", "paw-print"]]:
		var b := _big(side[0], _open_side.bind(side[1]))
		b.icon = load("res://assets/icons/%s.svg" % side[2])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 20)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		both.add_child(b)
	v.add_child(_choices("Room", Styles.ROOMS, w.room, "", host.set_room))
	var lights: Array = Styles.LIGHTS + [{"id": "auto", "name": "Changing weather", "text": "A new light every few days, to fit the season"}]
	v.add_child(_choices("Light", lights, w.light, "F1 to F6", host.set_light))
	v.add_child(_choices("Interface", Designs.LIST, w.design, "", host.set_design))

## Two buttons per row for one kind of look. The descriptions are tooltips.
func _choices(title: String, list: Array, current: String, keys: String, picked: Callable) -> Control:
	var v := k.col(7)
	var head := k.row()
	v.add_child(head)
	head.add_child(k.label(title, 1, "text", true))
	head.add_child(k.gap())
	head.add_child(k.label(keys, -3, "muted"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 7)
	v.add_child(grid)
	for item in list:
		var b := k.button(item.name, func(): picked.call(item.id), "normal", "", item.text)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 40
		if item.has("decor"):
			b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.add_child(_swatches(item))
		if item.id == current:
			_mark_current(b)
		grid.add_child(b)
	return v

func _swatches(room: Dictionary) -> Control:
	var colors: Dictionary = Styles.by_id(room.id + "+golden").colors
	var r := k.row(0)
	r.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	r.offset_left = 11
	r.offset_top = -11
	for key in ["wall", "floor", "fabric", "accent"]:
		var c := ColorRect.new()
		c.color = Color(colors[key])
		c.custom_minimum_size = Vector2(11, 22)
		c.mouse_filter = MOUSE_FILTER_IGNORE
		r.add_child(c)
	return r

func _mark_current(b: Button) -> void:
	for state in ["normal", "hover", "pressed"]:
		var on := k.box("panel2", 8, 7)
		on.set_border_width_all(3)
		on.border_color = k.c("accent")
		b.add_theme_stylebox_override(state, on)

func _space(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = h
	return s

func _big(text: String, action: Callable, kind := "normal") -> Button:
	var b := k.button(text, action, kind)
	b.custom_minimum_size.y = 46
	return b

extends Control
## The world map in the upgrades panel: the lab, the cities with an office, and the ones without.

signal picked(id: String)

const UiKit := preload("res://src/ui/ui_kit.gd")
const Content := preload("res://src/core/content.gd")
const Geo := preload("res://src/core/geo.gd")

var k: UiKit
var owned := {}
var _over := ""

func setup(kit: UiKit, p_owned: Dictionary) -> void:
	k = kit
	owned = p_owned
	custom_minimum_size.y = 168
	mouse_filter = MOUSE_FILTER_STOP
	mouse_exited.connect(func(): _over = "")

func _process(_delta: float) -> void:
	if is_visible_in_tree(): queue_redraw()

func _at(p: Vector2) -> Vector2:
	return p * size

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_over = ""
		for id in Content.sites():
			if _at(Geo.site_spot(Content.sites()[id])).distance_to(e.position) < 13.0: _over = id
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if _over != "" else CURSOR_ARROW
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _over != "":
		picked.emit(_over)

func _draw() -> void:
	var land := Geo.image()
	var step := size / Vector2(Geo.GRID)
	var tone := Color(k.c("muted"), 0.42)
	for x in Geo.GRID.x:
		for y in Geo.GRID.y:
			if land.get_pixel(x, y).r > 0.5: draw_rect(Rect2(Vector2(x + 0.18, y + 0.18) * step, step * 0.64), tone)
	var home := Geo.spot(Geo.HOME.x, Geo.HOME.y)
	var time := Time.get_ticks_msec() * 0.001
	for id in owned:
		var to := Geo.site_spot(Content.sites()[id])
		var line := PackedVector2Array()
		for i in 25: line.append(_at(Geo.along(home, to, i / 24.0)))
		draw_polyline(line, Color(k.c("accent"), 0.75), 1.6, true)
		var t := fmod(time * 0.35 + absf(to.x * 7.0), 2.0)
		draw_circle(_at(Geo.along(home, to, t if t < 1.0 else 2.0 - t)), 2.6, k.c("accent"), true, -1.0, true)
	for id in Content.sites():
		var at := _at(Geo.site_spot(Content.sites()[id]))
		var mine: bool = owned.has(id)
		draw_circle(at, 6.5 if id == _over else 5.0, k.c("panel"), true, -1.0, true)
		draw_circle(at, 4.6 if id == _over else 3.4, k.c("accent" if mine else "muted"), mine, -1.0 if mine else 1.6, true)
	var house := _at(home)
	draw_circle(house, 7.0, k.c("panel"), true, -1.0, true)
	draw_circle(house, 5.0 + 0.7 * sin(time * 2.6), k.c("good"), true, -1.0, true)
	# Names: the one under the mouse, or all that are open.
	for id in ([_over] if _over != "" else owned.keys()):
		_name(Content.sites()[id].name, _at(Geo.site_spot(Content.sites()[id])))

func _name(text: String, at: Vector2) -> void:
	var font: Font = get_theme_font("font", "Label")
	var px := int(k.s.size) - 3
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := clampf(at.x - wide / 2.0, 2.0, size.x - wide - 2.0)
	var y := at.y + 18.0 if at.y < size.y - 24.0 else at.y - 10.0
	draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, k.c("panel"))
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, k.c("text"))

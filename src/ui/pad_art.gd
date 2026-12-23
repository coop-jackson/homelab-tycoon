extends RefCounted
## Draws the buttons of a gamepad, and the picture of the whole gamepad in the settings. Lines and circles only.

const DARK := Color("#2b2e35")
const LIGHT := Color("#f4f2ee")
const INK := {"A": Color("#8bd450"), "B": Color("#ff6b57"), "X": Color("#5fb4ff"), "Y": Color("#ffc93c")}

## The left half of the outline, from the top middle around to the bottom middle: point, handle in, handle out.
const OUTLINE := [[260, 60, 0, 0, -30, 0], [186, 54, 24, 0, -34, 0], [112, 86, 14, -26, -22, 40], [56, 238, 8, -52, -7, 46],
	[92, 300, -30, 4, 26, -4], [168, 226, -28, 34, 16, -10], [260, 218, -40, 0, 0, 0]]
const BUTTONS := {"LS": Vector2(152, 118), "RS": Vector2(314, 178), "DPAD": Vector2(206, 178), "VIEW": Vector2(230, 112), "MENU": Vector2(290, 112),
	"Y": Vector2(368, 90), "B": Vector2(396, 118), "A": Vector2(368, 146), "X": Vector2(340, 118)}
const SIZES := {"LS": 50.0, "RS": 50.0, "DPAD": 48.0, "VIEW": 18.0, "MENU": 18.0}
## What the buttons do, left and right of the picture.
const WORDS := [[[["LS"], "Pointer"], [["DPAD"], "Buttons, game speed"], [["LB", "RB"], "Panels, rotate"], [["LT", "RT"], "Zoom, next list"], [["VIEW"], "City map"], [["MENU"], "Menu"]],
	[[["RS"], "Look around"], [["A"], "Click, place"], [["B"], "Back"], [["X"], "Put away"], [["Y"], "Move, buy another"], [["L3"], "Pause"], [["R3"], "Look closer"]]]
const PICTURE := Vector2(900, 330)

## One button. h is its height, id is A, B, X, Y, LB, RB, LT, RT, L3, R3 (a pressed stick), LS, RS, DPAD, VIEW or MENU.
static func glyph(on: CanvasItem, id: String, at: Vector2, h: float, font: Font) -> void:
	var r := h * 0.5
	if width(id, h) > h:
		var wide := width(id, h)
		_pill(on, Rect2(at - Vector2(wide, h) * 0.5, Vector2(wide, h)), r if id[1] == "B" else r * 0.6)
		if id == "MENU" or id == "VIEW": _sign(on, id, at, h)
		else: _word(on, id, at, h * 0.62, font, LIGHT)
		return
	on.draw_circle(at, r + 1.0, Color(LIGHT, 0.85), true, -1.0, true)
	on.draw_circle(at, r, DARK, true, -1.0, true)
	if id == "DPAD": _cross(on, at, r * 0.68, r * 0.22, LIGHT)
	elif id == "LS" or id == "RS":
		on.draw_circle(at, r * 0.66, Color(LIGHT, 0.9), false, r * 0.13, true)
		_word(on, id[0], at, h * 0.46, font, LIGHT)
	else: _word(on, id, at, h * (0.72 if INK.has(id) else 0.52), font, INK.get(id, LIGHT))

static func width(id: String, h: float) -> float:
	return h * 1.45 if id in ["LB", "RB", "LT", "RT", "VIEW", "MENU"] else h

static func _pill(on: CanvasItem, r: Rect2, corner: float) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = DARK
	st.set_corner_radius_all(int(corner))
	st.set_border_width_all(1)
	st.border_color = Color(LIGHT, 0.85)
	st.set_expand_margin_all(1.0)
	st.draw(on.get_canvas_item(), r)

static func _word(on: CanvasItem, text: String, at: Vector2, px: float, font: Font, color: Color) -> void:
	var fine := maxi(6, roundi(px))
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fine).x
	on.draw_string(font, at + Vector2(-wide * 0.5, (font.get_ascent(fine) - font.get_descent(fine)) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fine, color)

static func _cross(on: CanvasItem, at: Vector2, long: float, half: float, color: Color) -> void:
	on.draw_rect(Rect2(at - Vector2(long, half), Vector2(long, half) * 2.0), color)
	on.draw_rect(Rect2(at - Vector2(half, long), Vector2(half, long) * 2.0), color)

## Three lines for the menu, two windows for the map.
static func _sign(on: CanvasItem, id: String, at: Vector2, h: float) -> void:
	var u := h * 0.13
	if id == "MENU":
		for y in [-1.4, 0.0, 1.4]: on.draw_line(at + Vector2(-2.0 * u, y * u), at + Vector2(2.0 * u, y * u), LIGHT, u * 0.8)
	else:
		for off in [Vector2(-1.8, -1.6), Vector2(-0.6, -0.5)]: on.draw_rect(Rect2(at + off * u, Vector2(2.4, 2.1) * u), LIGHT, false, u * 0.6)


# --- The whole gamepad ----------------------------------------------------------------------------

static func _outline() -> PackedVector2Array:
	var line := Curve2D.new()
	for p in OUTLINE: line.add_point(Vector2(p[0], p[1]), Vector2(p[2], p[3]), Vector2(p[4], p[5]))
	var half := line.get_baked_points()
	var all := half.duplicate()
	for i in range(half.size() - 2, 0, -1): all.append(Vector2(520.0 - half[i].x, half[i].y))
	return all

## The picture with its words. big: 1.0 fills PICTURE.
static func gamepad(on: Control, k: RefCounted, big: float) -> void:
	on.draw_set_transform(Vector2(190, 8) * big, 0.0, Vector2.ONE * big)
	for x in [150.0, 370.0]:
		_pill(on, Rect2(x - 32.0, 10, 64, 40), 14)
		_pill(on, Rect2(x - 54.0, 37, 108, 40), 14)
	var shape := _outline()
	on.draw_colored_polygon(shape, k.c("panel2").lerp(k.c("muted"), 0.12))
	shape.append(shape[0])
	on.draw_polyline(shape, Color(k.c("muted"), 0.8), 2.5, true)
	for id in BUTTONS: glyph(on, id, BUTTONS[id], SIZES.get(id, 27.0), k.bold)
	for b in [["LT", 150, 24], ["RT", 370, 24], ["LB", 150, 48], ["RB", 370, 48]]: _word(on, b[0], Vector2(b[1], b[2]), 12.0, k.bold, LIGHT)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * big)
	_list(on, k, WORDS[0], 2.0)
	_list(on, k, WORDS[1], PICTURE.x - 160.0)
	on.draw_set_transform(Vector2.ZERO)

## One line per button: its picture and what it does.
static func _list(on: Control, k: RefCounted, lines: Array, left: float) -> void:
	var px := int(k.s.size) - 2
	var step := PICTURE.y / lines.size()
	for i in lines.size():
		var at := Vector2(left, step * (i + 0.5))
		for id in lines[i][0]:
			var wide := width(id, 23.0)
			glyph(on, id, at + Vector2(wide * 0.5, 0), 23.0, k.bold)
			at.x += wide + 5.0
		on.draw_string(k.font, Vector2(at.x + 4.0, at.y + px * 0.36), lines[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, px, k.c("text"))

extends Control
## A small meter. Fills smoothly and changes color when it gets close to the limit.

var value := 0.0
var limit := 1.0
var fill := Color.WHITE
var warn := Color.RED
var back := Color.BLACK
var radius := 4.0
var warn_at := 0.9
var _shown := 0.0

func _init(height := 8.0) -> void:
	custom_minimum_size = Vector2(0, height)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func put(v: float, m: float) -> void:
	value = v
	limit = m

func is_over() -> bool:
	return value > limit * warn_at + 0.001

func _process(delta: float) -> void:
	var goal := clampf(value / limit, 0.0, 1.0) if limit > 0.0 else (1.0 if value > 0.0 else 0.0)
	if absf(goal - _shown) > 0.001:
		_shown = lerpf(_shown, goal, 1.0 - exp(-delta * 10.0))
		queue_redraw()

func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(int(minf(radius, size.y / 2.0)))
	box.bg_color = back
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	if _shown > 0.005:
		var top := StyleBoxFlat.new()
		top.set_corner_radius_all(int(minf(radius, size.y / 2.0)))
		top.bg_color = warn if is_over() else fill
		draw_style_box(top, Rect2(Vector2.ZERO, Vector2(maxf(size.x * _shown, size.y * 0.6), size.y)))

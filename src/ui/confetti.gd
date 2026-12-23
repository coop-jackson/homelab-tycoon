extends Control
## A burst of paper for big moments. It removes itself when everything has landed.

const COLORS := ["#f2b84b", "#e2714d", "#3f9a94", "#f3a7bd", "#8bb85e", "#fff3d6", "#7fb0cd"]

var _bits := []
var _age := 0.0

## from: where it starts on the control. wide 0 is a fountain, more spreads the start.
func burst(from: Vector2, count := 90, wide := 0.0, power := 560.0) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in count:
		var way := Vector2.from_angle(-PI / 2 + randf_range(-0.95, 0.95)) * power * randf_range(0.35, 1.15)
		_bits.append({"at": from + Vector2(randf_range(-0.5, 0.5) * wide, 0), "way": way, "turn": randf() * TAU, "spin": randf_range(-7.0, 7.0), "size": randf_range(5.0, 10.0),
			"color": Color(COLORS[i % COLORS.size()]), "flip": randf() * TAU, "round": i % 5 == 0})

func _process(delta: float) -> void:
	_age += delta
	for b in _bits:
		b.way.y += 620.0 * delta
		b.way *= exp(-delta * 1.5)
		b.at += b.way * delta + Vector2(sin(_age * 2.6 + b.flip) * 26.0, 0) * delta
		b.turn += b.spin * delta
	queue_redraw()
	if _age > 4.2: queue_free()

func _draw() -> void:
	var fade := clampf((4.2 - _age) / 0.8, 0.0, 1.0)
	for b in _bits:
		var c := Color(b.color, fade)
		draw_set_transform(b.at, b.turn, Vector2(1.0, cos(_age * 7.0 + b.flip)))
		if b.round: draw_circle(Vector2.ZERO, b.size * 0.5, c)
		else: draw_rect(Rect2(-b.size * 0.5, -b.size * 0.3, b.size, b.size * 0.6), c)
	draw_set_transform(Vector2.ZERO)

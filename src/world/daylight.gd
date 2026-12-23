extends RefCounted
## Evenings and nights: turns the sun down and the lamps up with the clock. The look of the world
## stays the one the player picked. Rainy and snowy worlds are dark already and change only a little.

const MOON := Color("#8fa6e2")
const DUSK := Color("#ff9a5a")
const NIGHT_AIR := Color("#6076b4")
const NIGHT_GROUND := Color("#1c2744")
const SPEED_LOOK := [1.0, 1.0, 0.75, 0.0]     ## how dark nights get at each game speed. At 4x they would only flicker.

var on := true                ## the setting
var night := 0.0              ## 0 by day, 1 at night
var dusk := 0.0               ## 1 while the sun is low
var _style: Dictionary
var _env: Environment
var _sun: DirectionalLight3D
var _ground: ShaderMaterial
var _windows := []            ## their materials, which show the sky
var _flying: Array[StandardMaterial3D] = []   ## leaves, petals and snow in the air
var _lights := []             ## [light, energy by day, energy at night]
var _shown := Vector2(-1, -1)

func _init(sun: DirectionalLight3D) -> void:
	_sun = sun

## Call when the look or the room changed.
func begin(style: Dictionary, env: Environment, ground: ShaderMaterial, root: Node3D, windows: Array) -> void:
	_style = style
	_env = env
	_ground = ground
	_windows = windows
	_lights.clear()
	for l: Light3D in root.find_children("*", "Light3D", true, false):
		if l.is_queued_for_deletion(): continue
		if l.has_meta("sunlight"): _lights.append([l, l.light_energy, 0.0])
		else: _lights.append([l, l.light_energy, maxf(l.light_energy * 1.25, minf(l.light_energy * 2.4, 2.5))])
	_flying.clear()
	for p in root.find_children("*", "CPUParticles3D", true, false):
		if p.has_meta("outdoors"): _flying.append(p.get_meta("outdoors"))
	_shown = Vector2(-1, -1)

## How dark it is at an hour of the day, from 0 to 1.
static func darkness(hour: float) -> float:
	return smoothstep(18.2, 21.5, hour) if hour > 12.0 else 1.0 - smoothstep(4.8, 7.6, hour)

## How orange the light is. Mornings are shorter than evenings.
static func glow(hour: float) -> float:
	return maxf(1.0 - absf(hour - 18.8) / 1.9, 0.6 - absf(hour - 6.6) / 1.9)

func step(hour: float, speed: int, delta: float) -> void:
	var full: float = SPEED_LOOK[speed] if on else 0.0
	var ease_k := 1.0 - exp(-delta * 2.2)
	night = lerpf(night, darkness(hour) * full, ease_k)
	dusk = lerpf(dusk, maxf(0.0, glow(hour)) * full, ease_k)
	_show()

## Jumps to an hour without the slow change.
func jump(hour: float, speed: int) -> void:
	step(hour, speed, 100.0)

func _show() -> void:
	if _env == null or _shown.distance_to(Vector2(night, dusk)) < 0.002:
		return
	_shown = Vector2(night, dusk)
	var dark := _style.has("window")               # Rain and snow: an evening that is dark by itself.
	var n := night * (0.45 if dark else 1.0)
	var d := dusk * (0.0 if dark else 0.55)
	_sun.light_color = Color(_style.sun).lerp(DUSK, d).lerp(MOON, n * 0.85)
	_sun.light_energy = _style.sun_energy * lerpf(1.0, 0.34, n)
	_env.ambient_light_color = Color(_style.ambient).lerp(DUSK, d * 0.35).lerp(NIGHT_AIR, n * 0.85)
	_env.ambient_light_energy = _style.ambient_energy * lerpf(1.0, 0.72, n)
	_env.background_color = _tone(_style.bg_bottom, n, d)
	_ground.set_shader_parameter("inner", _tone(_style.bg_top, n * 0.9, d))
	_ground.set_shader_parameter("outer", _tone(_style.bg_bottom, n, d))
	for l in _lights:
		if is_instance_valid(l[0]): l[0].light_energy = lerpf(l[1], l[2], n)
	_ground.set_shader_parameter("night", n)
	for m in _flying: m.albedo_color = Color.WHITE.lerp(Color(0.5, 0.56, 0.76), n)
	for w in _windows: w.set_shader_parameter("night", night)

func _tone(color: String, n: float, d: float) -> Color:
	return Color(color).lerp(DUSK, d * 0.22).lerp(NIGHT_GROUND, n * 0.74)

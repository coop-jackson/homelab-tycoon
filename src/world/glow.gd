extends Node
## Light around the thing under the mouse and around the selected one. Owned by world.gd, which says what they are.
##
## It hangs copies of the meshes below the real ones and never touches their looks. One copy leaves a mark where the
## object is, one adds a soft shine, and three rings of light show only outside the mark, so the line around it has the
## same width for every shape. The thing itself moves a little: machines come out of the rack, small things are lifted.

const MARK := preload("res://shaders/mark.gdshader")
const GLEAM := preload("res://shaders/gleam.gdshader")
const HALO := preload("res://shaders/halo.gdshader")

const RINGS := [[2.2, 1.0], [4.2, 0.5], [7.0, 0.22]]    ## how far out, in interface pixels, and how strong
const SLOTS := 3                 ## things that can shine at once: the selected one, the one at the mouse, and one that fades away
const FIRST := 20                ## drawn after glass and dust
const IN := 14.0                 ## how fast it comes
const OUT := 9.0                 ## and goes

class Halo:
	var key := ""                ## "device|12"
	var slot := 0
	var target: Node3D
	var parts := []              ## the copies. Some may be gone together with the real mesh
	var hot := false             ## the mouse is on it
	var chosen := false
	var light := 0.0             ## 0 to 1
	var tone := 0.0              ## 0 the color for the mouse, 1 the one for the selection
	var away := 0.0              ## how far it has moved, 1 is all the way. A spring, so it overshoots a little
	var speed := 0.0
	var moves := false
	var color := Color.TRANSPARENT   ## instead of the accent, for things that are being placed
	var rest: Transform3D
	var step := Vector3.ZERO
	var grow := 0.0

var accent := Color.ORANGE
var pixels := 1.0                ## picture pixels for one of the interface
var _halos: Array[Halo] = []
var _looks := []                 ## for each slot: {mark, bare, gleam, rings}
var _clock := 0.0
static var _ways: PackedFloat32Array

func _init() -> void:
	for slot in SLOTS:
		var looks := {"mark": _look(MARK, slot, 0), "bare": _look(MARK, slot, 0), "gleam": _look(GLEAM, 0, 1), "rings": []}
		looks.mark.next_pass = looks.gleam
		for i in RINGS.size(): looks.rings.append(_look(HALO, slot, 2 + i))
		for m in [looks.mark, looks.bare, looks.gleam] + looks.rings: m.render_priority += slot * 6
		_looks.append(looks)
	if _ways.is_empty():
		for i in 8:
			var way := Vector2.from_angle(i * TAU / 8.0)
			_ways.append_array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, way.x, way.y, 0, 0])

static var _shaders := {}

## Every slot has its own number in the stencil buffer. That number is part of the shader.
static func _look(shader: Shader, slot: int, order: int) -> ShaderMaterial:
	var key := [shader, slot]
	if slot > 0 and not _shaders.has(key):
		var other := Shader.new()
		other.code = shader.code.replace(", 1;", ", %d;" % (slot + 1))
		_shaders[key] = other
	var m := ShaderMaterial.new()
	m.shader = shader if slot == 0 else _shaders[key]
	m.render_priority = FIRST + order
	return m

## hot and chosen are {} or {key, node} with optional parts:
## rest and step or grow (where it stands and how it moves), with (nodes on it, which the line must not cross),
## least (parts smaller than this get no light), color. afresh: the lab was rebuilt, so the copies are, too.
func light_up(hot: Dictionary, chosen: Dictionary, afresh := false) -> void:
	for h in _halos:
		h.hot = not hot.is_empty() and h.key == hot.key
		h.chosen = not chosen.is_empty() and h.key == chosen.key
	for thing in [chosen, hot]:
		if thing.is_empty(): continue
		var h := _halo(thing.key)
		h.hot = not hot.is_empty() and h.key == hot.key
		h.chosen = not chosen.is_empty() and h.key == chosen.key
		h.color = thing.get("color", Color.TRANSPARENT)
		if afresh or not is_instance_valid(h.target) or h.target != thing.node: _dress(h, thing)

func lights(key: String) -> bool:
	return _halos.any(func(h): return h.key == key and (h.hot or h.chosen) and is_instance_valid(h.target))

## Something was put to another place, so it must not swing back to the old one.
func moved(node: Node3D, rest: Transform3D) -> void:
	for h in _halos: if h.target == node: h.rest = rest

func _halo(key: String) -> Halo:
	for h in _halos:
		if h.key == key: return h
	if _halos.size() >= SLOTS:
		# The one that has faded the most makes way.
		var old: Halo = null
		for h in _halos:
			if not h.hot and not h.chosen and (old == null or h.light < old.light): old = h
		_drop(old if old else _halos[0])
	var fresh := Halo.new()
	fresh.key = key
	var taken := _halos.map(func(h): return h.slot)
	while taken.has(fresh.slot): fresh.slot += 1
	_halos.append(fresh)
	return fresh


# --- Copies ---------------------------------------------------------------------------------------

func _dress(h: Halo, thing: Dictionary) -> void:
	_strip(h)
	h.target = thing.node
	h.moves = thing.has("rest")
	h.rest = thing.get("rest", Transform3D.IDENTITY)
	h.step = thing.get("step", Vector3.ZERO)
	h.grow = thing.get("grow", 0.0)
	var looks: Dictionary = _looks[h.slot]
	for mi in _meshes(h.target):
		if mi.mesh.get_aabb().get_longest_axis_size() < thing.get("least", 0.0): continue
		_copy(h, mi, looks.mark)
		var ways := MultiMesh.new()
		ways.transform_format = MultiMesh.TRANSFORM_3D
		ways.use_custom_data = true
		ways.mesh = mi.mesh
		ways.instance_count = 8
		ways.buffer = _ways
		for look in looks.rings:
			var ring := MultiMeshInstance3D.new()
			ring.multimesh = ways
			_hang(h, mi, ring, look)
	for other in thing.get("with", []):
		for mi in _meshes(other): _copy(h, mi, looks.bare)
	_paint(h)

func _meshes(n: Node) -> Array:
	var out := n.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh != null and not m.has_meta("glow"))
	if n is MeshInstance3D: out.append(n)
	return out

func _copy(h: Halo, mi: MeshInstance3D, look: Material) -> void:
	var body := MeshInstance3D.new()
	body.mesh = mi.mesh
	_hang(h, mi, body, look)

## Below the real mesh, so it follows every move and hides together with it.
func _hang(h: Halo, mi: MeshInstance3D, copy: GeometryInstance3D, look: Material) -> void:
	copy.set_meta("glow", true)
	copy.material_override = look
	copy.layers = mi.layers
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(copy)
	h.parts.append(copy)

func _strip(h: Halo) -> void:
	for n in h.parts:
		if is_instance_valid(n): n.queue_free()
	h.parts.clear()

func _drop(h: Halo) -> void:
	_strip(h)
	if h.moves and is_instance_valid(h.target): h.target.transform = h.rest
	_halos.erase(h)


# --- Moving ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	for h in _halos.duplicate():
		if not is_instance_valid(h.target):
			_drop(h)
			continue
		var on: bool = h.hot or h.chosen
		h.light = lerpf(h.light, 1.0 if on else 0.0, 1.0 - exp(-delta * (IN if on else OUT)))
		h.tone = lerpf(h.tone, 1.0 if h.chosen else 0.0, 1.0 - exp(-delta * IN))
		if h.moves: _move(h, 1.0 if on else 0.0, minf(delta, 0.03))
		if not on and h.light < 0.02 and absf(h.away) < 0.02: _drop(h)
		else: _paint(h)

func _move(h: Halo, goal: float, delta: float) -> void:
	h.speed += ((goal - h.away) * 420.0 - h.speed * 26.0) * delta
	h.away += h.speed * delta
	h.target.transform = h.rest * Transform3D(Basis.from_scale(Vector3.ONE * (1.0 + h.grow * h.away)), h.step * h.away)

func _paint(h: Halo) -> void:
	var looks: Dictionary = _looks[h.slot]
	# The accent is made for buttons. Light is brighter, and a little warmer than white before something is picked.
	var base := h.color if h.color.a > 0.0 else accent
	var color := Color.from_hsv(base.h + 0.02, base.s * lerpf(0.88, 1.0, h.tone), 1.0)
	var bright := color.srgb_to_linear() * lerpf(1.2, 1.4, h.tone)
	var light := Vector3(bright.r, bright.g, bright.b)
	var breath := 1.0 - 0.12 * h.tone * (0.5 + 0.5 * sin(_clock * 3.0))
	looks.gleam.set_shader_parameter("color", light)
	looks.gleam.set_shader_parameter("strength", h.light * lerpf(1.0, 0.45, h.tone))
	for i in RINGS.size():
		looks.rings[i].set_shader_parameter("color", light)
		looks.rings[i].set_shader_parameter("strength", h.light * breath * RINGS[i][1])
		looks.rings[i].set_shader_parameter("reach", RINGS[i][0] * lerpf(0.9, 1.25, h.tone) * lerpf(0.6, 1.0, h.light) * pixels)

extends Node3D
## A small person made of soft shapes, built from a look (see src/core/looks.gd). Faces +z and stands
## on y = 0, about 1.25 tall. Someone else decides what to do (person.gd): it sets the pose values below
## and calls settle(), which glides there and bends knees and elbows so hands and feet arrive.

const Kit := preload("res://src/world/kit.gd")
const Looks := preload("res://src/core/looks.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const PERSON := preload("res://shaders/person.gdshader")

const STAND := 0.40                          ## height of the hips when standing
const THIGH := 0.18
const SHIN := 0.15
const ANKLE := 0.05
const HIP := Vector3(0.068, -0.02, 0.0)      ## from the hips to the left leg (x is mirrored for the other)
const SHOULDER := Vector3(0.132, 0.325, 0.0) ## from the hips to the left arm
const UPPER := 0.14
const LOWER := 0.155                         ## elbow to the middle of the hand
const HEAD := Vector3(0.205, 0.195, 0.188)   ## half the size of the head
const SQUARE := 2.35
const INK := Color("#33292b")

# The pose. Left is 0 and +x, right is 1 and -x. Angles in radians.
var hips := Vector3(0, STAND, 0)
var sway := Vector3.ZERO                      ## turn of the hips
var turn := Vector3.ZERO                      ## turn of the upper body: x leans forward, y twists, z tilts
var gaze := Vector3.ZERO                      ## turn of the head
var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]    ## measured from the hips, turns with the upper body
var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]     ## soles, measured from where the person stands
var toes: Array[float] = [0.0, 0.0]           ## foot pitch, positive points the toes down
var elbows := Vector3(0.5, -0.5, -0.7)        ## where the elbows point
var sad := false
var grip_level := true                        ## things in the hand stay upright instead of following the arm
var grip_turn := Vector3.ZERO

var grip: Node3D                              ## in the right hand, for tools
var _hips := Node3D.new()
var _chest := Node3D.new()
var _head := Node3D.new()
var _eyes := Node3D.new()
var _mouth := Node3D.new()
var _skirt := Node3D.new()
var _arms := []                               ## [upper, lower] per side
var _legs := []                               ## [thigh, shin, foot] per side
var _meshes := []
var _blink := 2.0
var _has_skirt := false

func _init() -> void:
	add_child(_hips)
	_hips.add_child(_chest)
	_hips.add_child(_skirt)
	_chest.add_child(_head)
	_head.position = Vector3(0, 0.415, 0.0)    # the neck; the head turns around this point
	for part in [_eyes, _mouth]:
		_head.add_child(part)
	for side in [1.0, -1.0]:
		var upper := Node3D.new()
		var lower := Node3D.new()
		upper.position = SHOULDER * Vector3(side, 1, 1)
		lower.position = Vector3(0, -UPPER, 0)
		_chest.add_child(upper)
		upper.add_child(lower)
		_arms.append([upper, lower])
		var thigh := Node3D.new()
		var shin := Node3D.new()
		var foot := Node3D.new()
		thigh.position = HIP * Vector3(side, 1, 1)
		shin.position = Vector3(0, -THIGH, 0)
		foot.position = Vector3(0, -SHIN, 0)
		_hips.add_child(thigh)
		thigh.add_child(shin)
		shin.add_child(foot)
		_legs.append([thigh, shin, foot])
	grip = Node3D.new()
	grip.position = Vector3(0, -LOWER, 0)
	_arms[1][1].add_child(grip)
	rest()
	settle(100.0)

## Standing, arms down.
func rest() -> void:
	hips = Vector3(0, STAND, 0)
	sway = Vector3.ZERO
	turn = Vector3.ZERO
	gaze = Vector3.ZERO
	elbows = Vector3(0.5, -0.5, -0.7)
	sad = false
	grip_level = true
	grip_turn = Vector3.ZERO
	for i in 2:
		var side := 1.0 - 2.0 * i
		hands[i] = Vector3(side * 0.2, 0.05, 0.035)
		feet[i] = Vector3(side * 0.072, 0, 0)
		toes[i] = 0.0

## Puts a hand on a point, measured from where the person stands.
func reach(side: int, at: Vector3) -> void:
	hands[side] = (_hips.transform * _chest.transform).affine_inverse() * at

## Moves the body toward the pose. Higher speed follows more closely.
func settle(delta: float, speed := 10.0) -> void:
	var k := 1.0 - exp(-delta * speed)
	_hips.position = _hips.position.lerp(hips, k)
	_hips.rotation = _hips.rotation.lerp(sway, k)
	_chest.rotation = _chest.rotation.lerp(turn, k)
	_head.rotation = _head.rotation.lerp(gaze, k)
	_mouth.rotation.z = PI if sad else 0.0
	var spread := 0.0
	var lift := 0.0
	var into_hips := _hips.transform.affine_inverse()
	for i in 2:
		_feet[i] = _feet[i].lerp(feet[i], k)
		_toes[i] = lerpf(_toes[i], toes[i], k)
		_hands[i] = _hands[i].lerp(hands[i], k)
		var swing := _bend_leg(i, into_hips * (_feet[i] + Vector3(0, ANKLE, 0).rotated(Vector3.RIGHT, _toes[i])))
		lift += swing * 0.5
		spread = absf(swing - spread) if i == 1 else swing
		_bend_arm(i)
	if _has_skirt:
		# Lies on the lap when both legs are up, hangs down otherwise.
		_skirt.rotation.x = lift * 0.86 * smoothstep(-0.35, -1.0, lift)
		_skirt.scale.z = 1.0 + minf(spread, 1.2) * 0.26
	if grip.get_child_count() > 0:
		if grip_level: grip.global_basis = global_basis * Basis.from_euler(grip_turn)
		else: grip.basis = Basis.from_euler(grip_turn)
	_blink -= delta
	_eyes.scale.y = 0.12 if _blink < 0.0 else 1.0
	if _blink < -0.11:
		_blink = randf_range(1.4, 5.0)

var _feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _toes: Array[float] = [0.0, 0.0]
var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

## Knees bend forward, in the plane of hip, foot and front. Returns how far the thigh swings (forward is negative).
func _bend_leg(i: int, ankle: Vector3) -> float:
	var parts: Array = _legs[i]
	var to: Vector3 = ankle - (parts[0] as Node3D).position
	var tilt := atan2(to.x, Vector2(to.y, to.z).length())
	var d := clampf(to.length(), 0.09, THIGH + SHIN - 0.0005)
	var at := atan2(to.z, -to.y)
	var open := acos(clampf((THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * THIGH * d), -1.0, 1.0))
	var knee := PI - acos(clampf((THIGH * THIGH + SHIN * SHIN - d * d) / (2.0 * THIGH * SHIN), -1.0, 1.0))
	var swing := -(at + open)
	(parts[0] as Node3D).basis = Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, swing)
	(parts[1] as Node3D).rotation.x = knee
	(parts[2] as Node3D).rotation.x = -swing - knee - _hips.rotation.x + _toes[i]
	return swing

func _bend_arm(i: int) -> void:
	var parts: Array = _arms[i]
	var to: Vector3 = _hands[i] - (parts[0] as Node3D).position
	var d := clampf(to.length(), 0.07, UPPER + LOWER - 0.002)
	var dir := to.normalized()
	var pole := elbows * Vector3(1.0 - 2.0 * i, 1, 1)
	pole = pole - dir * pole.dot(dir)
	pole = pole.normalized() if pole.length_squared() > 0.0001 else dir.cross(Vector3.RIGHT).normalized()
	var a := acos(clampf((UPPER * UPPER + d * d - LOWER * LOWER) / (2.0 * UPPER * d), -1.0, 1.0))
	var up := -(dir * cos(a) + pole * sin(a))                       # against the upper arm
	var fore := (dir * d + up * UPPER).normalized()
	var front := fore - up * fore.dot(up)
	front = front.normalized() if front.length_squared() > 0.00001 else up.cross(Vector3.RIGHT).normalized()
	(parts[0] as Node3D).basis = Basis(up.cross(front), up, front)
	(parts[1] as Node3D).rotation.x = -(PI - acos(clampf((UPPER * UPPER + LOWER * LOWER - d * d) / (2.0 * UPPER * LOWER), -1.0, 1.0)))


# --- Dressing -------------------------------------------------------------------------------------

## Builds the body for a look. Can be called again at any time; the pose stays.
func dress(kit: Kit, look: Dictionary) -> void:
	for m in _meshes:
		m.free()
	_meshes.clear()
	var mat := paint(kit)
	var c := {}
	for part in Looks.PALETTES:
		c[part] = Looks.color(look, part)
	c.sock = Color("#f3ece0") if (c.shoes as Color).get_luminance() < 0.6 else (c.top_color as Color)
	c.cuff = _shade(c.bottom_color, 0.1)
	_has_skirt = look.bottom == "skirt"

	var body := Sculpt.new()
	_torso(body, look, c)
	_extra_top(body, look, c)
	_wear(_chest, body, mat)
	var seat := Sculpt.new()
	_seat(seat, look, c)
	_wear(_hips, seat, mat)
	var skirt := Sculpt.new()
	if _has_skirt:
		skirt.lathe([Vector2(0.12, -0.06), Vector2(0.17, -0.172), Vector2(0.198, -0.178), Vector2(0.203, -0.165), Vector2(0.182, -0.09), Vector2(0.158, -0.01), Vector2(0.142, 0.03), Vector2(0.0, 0.036)], c.bottom_color, Transform3D.IDENTITY, 0.86)
	_wear(_skirt, skirt, mat)
	for i in 2:
		_arm(i, look, c, mat)
		_leg(i, look, c, mat)
	var head := Sculpt.new()
	_face(head, look, c)
	_hair(head, look, c)
	_hat(head, look, c)
	_glasses(head, look)
	_wear(_head, head, mat)

## The one material for people and the things they carry.
static func paint(kit: Kit) -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = PERSON
	mat.set_shader_parameter("roughness", kit.style.roughness)
	mat.set_shader_parameter("clay", kit.style.get("clay", 0.0))
	return mat

func _wear(joint: Node3D, s: Sculpt, mat: Material) -> void:
	var m := s.mesh()
	if m.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	joint.add_child(mi)
	_meshes.append(mi)

## A lighter or darker neighbor of a color, for cuffs, collars and seams.
static func _shade(c: Color, by: float) -> Color:
	return c.darkened(by) if c.get_luminance() > 0.45 else c.lightened(by * 1.4)

func _torso(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var top: Color = c.top_color
	var edge := _shade(top, 0.13)
	var outline := [Vector2(0.0, -0.05), Vector2(0.09, -0.045), Vector2(0.133, 0.0), Vector2(0.147, 0.08), Vector2(0.146, 0.17), Vector2(0.136, 0.26), Vector2(0.112, 0.33), Vector2(0.066, 0.372), Vector2(0.0, 0.385)]
	var form := Transform3D.IDENTITY
	if look.top == "jumper":
		s.lathe(outline, top, form, 0.84, _stripe(top), 0.052)
	else:
		s.lathe(outline, top, form, 0.84)
	s.limb(Vector3(0, 0.34, 0.0), Vector3(0, 0.43, 0.004), 0.06, 0.056, _shade(c.skin, 0.06))
	match look.top:
		"tshirt", "dungarees":
			s.wire(_ring(0.072, 0.068, 0.37, 0.013, 16), 0.011, edge, true)
			if look.top == "tshirt": _hem(s, edge, 0.008)
		"jumper":
			s.wire(_ring(0.068, 0.064, 0.378, 0.012, 16), 0.017, _stripe(top), true, 1.2)
			_hem(s, _stripe(top), 0.032)
		"hoodie":
			# The hood lies on the back, the pocket in front.
			s.ball(Vector3(0, 0.345, -0.098), Vector3(0.118, 0.066, 0.068), top, Vector3(-0.35, 0, 0))
			s.wire(_ring(0.081, 0.076, 0.368, 0.03, 16), 0.026, edge, true, 0.9)
			for side in [-1, 1]:
				s.limb(Vector3(side * 0.03, 0.345, 0.095), Vector3(side * 0.035, 0.262, 0.123), 0.006, 0.006, Color("#f6efe2"))
			s.ball(Vector3(0, 0.082, 0.098), Vector3(0.086, 0.048, 0.034), edge, Vector3(0.05, 0, 0), 3.0)
			_hem(s, edge, 0.026)
		"shirt":
			_hem(s, top, 0.012)
			for side in [-1, 1]:
				s.box(Vector3(side * 0.036, 0.358, 0.071), Vector3(0.062, 0.016, 0.042), edge.lightened(0.12), Vector3(0.95, side * 0.35, side * 0.5), 0.007)
				s.limb(Vector3(side * 0.07, 0.372, 0.02), Vector3(side * 0.02, 0.378, -0.062), 0.017, 0.017, edge.lightened(0.12))
			for i in 4:
				s.ball(Vector3(0, 0.05 + i * 0.075, [0.1225, 0.1255, 0.1205, 0.1045][i]), Vector3(0.0085, 0.0085, 0.006), edge if top.get_luminance() < 0.6 else INK.lightened(0.25))
			s.box(Vector3(0.068, 0.226, 0.1035), Vector3(0.05, 0.05, 0.012), edge, Vector3(-0.16, 0.42, 0), 0.006)
	if look.top == "dungarees":
		var bib: Color = c.bottom_color
		s.lathe([Vector2(0.139, -0.03), Vector2(0.153, 0.0), Vector2(0.154, 0.05), Vector2(0.151, 0.075), Vector2(0.14, 0.077)], bib, form, 0.85)
		s.ball(Vector3(0, 0.155, 0.085), Vector3(0.088, 0.1, 0.047), bib, Vector3(-0.08, 0, 0), 3.4)
		s.ball(Vector3(0, 0.15, 0.118), Vector3(0.045, 0.032, 0.018), _shade(bib, 0.12), Vector3(-0.05, 0, 0), 3.4)
		for side in [-1, 1]:
			s.wire([Vector3(side * 0.07, 0.225, 0.121), Vector3(side * 0.082, 0.29, 0.108), Vector3(side * 0.08, 0.35, 0.062), Vector3(side * 0.07, 0.368, 0.0),
				Vector3(side * 0.05, 0.335, -0.083), Vector3(side * 0.03, 0.24, -0.119), Vector3(0.0, 0.14, -0.13), Vector3(side * -0.01, 0.06, -0.128)], 0.016, bib, false, 0.45)
			s.ball(Vector3(side * 0.069, 0.222, 0.128), Vector3(0.013, 0.013, 0.008), Color("#e8c15a", 0.4))

## The lower edge of a top. It hides the seam to the trousers.
static func _hem(s: Sculpt, color: Color, high: float) -> void:
	s.lathe([Vector2(0.12, -0.036), Vector2(0.142, -0.034), Vector2(0.1485, -0.024), Vector2(0.151, high - 0.018), Vector2(0.144, high)], color, Transform3D.IDENTITY, 0.86)

static func _stripe(top: Color) -> Color:
	return Color("#fbf3e4") if top.get_luminance() < 0.62 else Color("#c9694a")

static func _ring(rx: float, rz: float, y: float, dip: float, count: int) -> Array:
	var out := []
	for i in count:
		var a := TAU * i / count
		out.append(Vector3(sin(a) * rx, y - dip * cos(a), cos(a) * rz))
	return out

func _seat(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	s.ball(Vector3(0, -0.02, 0), Vector3(0.13, 0.064, 0.11), c.bottom_color, Vector3.ZERO, 2.4, true)
	if look.bottom == "skirt":
		s.lathe([Vector2(0.14, 0.012), Vector2(0.157, 0.016), Vector2(0.158, 0.05), Vector2(0.143, 0.058)], c.cuff, Transform3D.IDENTITY, 0.87)
	if look.extra == "tool_belt":
		var belt: Color = c.extra_color
		var dark := belt.darkened(0.3)
		s.lathe([Vector2(0.146, 0.0), Vector2(0.159, 0.004), Vector2(0.16, 0.034), Vector2(0.148, 0.04)], belt, Transform3D.IDENTITY, 0.87)
		s.box(Vector3(0, 0.02, 0.139), Vector3(0.042, 0.036, 0.012), Color("#d9dde2", 0.4))
		for side in [-1, 1]:
			s.box(Vector3(side * 0.148, -0.028, 0.03), Vector3(0.046, 0.092, 0.085), belt, Vector3(0, 0, side * 0.12), 0.014)
			s.box(Vector3(side * 0.154, 0.008, 0.03), Vector3(0.05, 0.032, 0.089), dark, Vector3(0, 0, side * 0.12), 0.012)
		# A screwdriver and a wrench look out.
		s.limb(Vector3(0.152, 0.02, 0.012), Vector3(0.157, 0.064, 0.012), 0.012, 0.013, Color("#e2483d"))
		s.limb(Vector3(-0.152, 0.02, 0.045), Vector3(-0.157, 0.056, 0.045), 0.009, 0.009, Color("#c3cad2", 0.4))
		s.ball(Vector3(-0.158, 0.066, 0.045), Vector3(0.012, 0.018, 0.018), Color("#c3cad2", 0.4))

func _arm(i: int, look: Dictionary, c: Dictionary, mat: Material) -> void:
	var side := 1.0 - 2.0 * i
	var upper := Sculpt.new()
	var lower := Sculpt.new()
	var top: Color = c.top_color
	var skin: Color = c.skin
	var elbow := Vector3(0, -UPPER, 0)
	var wrist := Vector3(0, -LOWER + 0.038, 0)
	if look.top in ["tshirt", "dungarees"]:
		upper.limb(Vector3.ZERO, elbow, 0.037, 0.034, skin)
		upper.limb(Vector3(-side * 0.008, 0.002, 0), Vector3(side * 0.002, -0.068, 0), 0.053, 0.05, top)
		upper.lathe([Vector2(0.044, -0.098), Vector2(0.055, -0.096), Vector2(0.056, -0.078), Vector2(0.05, -0.07)], _shade(top, 0.13))
		lower.limb(Vector3.ZERO, wrist, 0.034, 0.029, skin)
	else:
		var wide := 1.12 if look.top in ["hoodie", "jumper"] else 1.0
		upper.limb(Vector3(-side * 0.008, 0.002, 0), elbow, 0.05 * wide, 0.042 * wide, top)
		lower.limb(Vector3.ZERO, wrist, 0.042 * wide, 0.036 * wide, top)
		if look.top == "jumper":
			for y in [-0.05, -0.104]:
				upper.lathe([Vector2(0.044, y - 0.014), Vector2(0.053, y - 0.012), Vector2(0.055, y + 0.012), Vector2(0.046, y + 0.014)], _stripe(top))
			lower.lathe([Vector2(0.036, -0.058), Vector2(0.0455, -0.056), Vector2(0.047, -0.032), Vector2(0.038, -0.03)], _stripe(top))
		var cuff := _stripe(top) if look.top == "jumper" else _shade(top, 0.13)
		lower.lathe([Vector2(0.03, -0.132), Vector2(0.041, -0.13), Vector2(0.043, -0.104), Vector2(0.036, -0.1)], cuff)
	# A mitten with a thumb is enough at this size.
	lower.ball(Vector3(0, -LOWER, 0.002), Vector3(0.033, 0.04, 0.037), skin)
	lower.ball(Vector3(-side * 0.026, -LOWER + 0.014, 0.022), Vector3(0.014, 0.022, 0.015), skin, Vector3(0.5, 0, side * 0.5))
	_wear(_arms[i][0], upper, mat)
	_wear(_arms[i][1], lower, mat)

func _leg(i: int, look: Dictionary, c: Dictionary, mat: Material) -> void:
	var thigh := Sculpt.new()
	var shin := Sculpt.new()
	var foot := Sculpt.new()
	var knee := Vector3(0, -THIGH, 0)
	var ankle := Vector3(0, -SHIN, 0)
	var cloth: Color = c.bottom_color
	match look.bottom:
		"trousers":
			thigh.limb(Vector3.ZERO, knee, 0.066, 0.055, cloth)
			shin.limb(Vector3.ZERO, ankle + Vector3(0, 0.018, 0), 0.055, 0.052, cloth)
			shin.lathe([Vector2(0.044, -0.158), Vector2(0.059, -0.156), Vector2(0.061, -0.126), Vector2(0.052, -0.12)], c.cuff)
		"shorts":
			thigh.limb(Vector3.ZERO, knee, 0.05, 0.043, c.skin)
			thigh.limb(Vector3.ZERO, Vector3(0, -0.105, 0), 0.067, 0.064, cloth)
			thigh.lathe([Vector2(0.05, -0.15), Vector2(0.068, -0.148), Vector2(0.07, -0.122), Vector2(0.06, -0.112)], c.cuff)
		_:
			thigh.limb(Vector3.ZERO, knee, 0.05, 0.043, c.skin)
	if look.bottom != "trousers":
		shin.limb(Vector3.ZERO, ankle, 0.043, 0.036, c.skin)
		shin.lathe([Vector2(0.032, -0.16), Vector2(0.043, -0.155), Vector2(0.045, -0.095), Vector2(0.048, -0.088), Vector2(0.048, -0.072), Vector2(0.038, -0.068)], c.sock)
	# Sneakers with a light sole.
	var shoe: Color = c.shoes
	foot.ball(Vector3(0, -0.013, 0.02), Vector3(0.054, 0.045, 0.08), shoe, Vector3.ZERO, 2.4)
	foot.ball(Vector3(0, -0.037, 0.021), Vector3(0.058, 0.0135, 0.085), Color("#f7f1e6") if shoe.get_luminance() < 0.75 else Color("#b9a68e"), Vector3.ZERO, 3.0)
	for n in 2:
		foot.limb(Vector3(-0.02, 0.022 - n * 0.013, 0.058 + n * 0.018), Vector3(0.02, 0.022 - n * 0.013, 0.058 + n * 0.018), 0.005, 0.005, Color("#fbf6ec") if shoe.get_luminance() < 0.75 else INK.lightened(0.3))
	_wear(_legs[i][0], thigh, mat)
	_wear(_legs[i][1], shin, mat)
	_wear(_legs[i][2], foot, mat)

func _extra_top(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var tone: Color = c.extra_color
	match look.extra:
		"headphones":
			# Resting around the neck, cups in front.
			var band := []
			for i in 11:
				var a := lerpf(0.55, TAU - 0.55, i / 10.0)
				band.append(Vector3(sin(a) * 0.108, 0.378 - 0.016 * cos(a), cos(a) * 0.1 + 0.002))
			s.wire(band, 0.013, INK.lightened(0.12), false, 1.3)
			for side in [-1, 1]:
				var at := Vector3(side * 0.066, 0.352, 0.1)
				s.ball(at, Vector3(0.026, 0.044, 0.044), tone, Vector3(-0.35, side * 0.95, 0), 2.6)
				s.ball(at + Vector3(-side * 0.012, 0.0, -0.016), Vector3(0.022, 0.038, 0.038), INK.lightened(0.12), Vector3(-0.35, side * 0.95, 0), 2.6)
		"scarf":
			for i in 2:
				s.wire(_ring(0.09 - i * 0.012, 0.086 - i * 0.01, 0.366 + i * 0.034, 0.016, 18), 0.03, tone if i == 0 else _shade(tone, 0.07), true, 0.95)
			s.ball(Vector3(0.05, 0.345, 0.102), Vector3(0.032, 0.03, 0.025), _shade(tone, 0.07))
			s.box(Vector3(0.06, 0.262, 0.128), Vector3(0.056, 0.15, 0.022), tone, Vector3(-0.12, 0.25, 0.06), 0.01)
			s.box(Vector3(0.063, 0.202, 0.1365), Vector3(0.058, 0.022, 0.024), _stripe(tone), Vector3(-0.12, 0.25, 0.06), 0.008)
		"backpack":
			s.ball(Vector3(0, 0.2, -0.178), Vector3(0.112, 0.138, 0.07), tone, Vector3(0.04, 0, 0), 3.2)
			s.ball(Vector3(0, 0.148, -0.228), Vector3(0.078, 0.064, 0.035), _shade(tone, 0.14), Vector3(0.04, 0, 0), 3.2)
			s.ball(Vector3(0, 0.29, -0.19), Vector3(0.104, 0.05, 0.068), _shade(tone, 0.14), Vector3(0.1, 0, 0), 3.0)
			s.wire([Vector3(-0.03, 0.33, -0.15), Vector3(-0.02, 0.36, -0.16), Vector3(0.02, 0.36, -0.16), Vector3(0.03, 0.33, -0.15)], 0.008, INK.lightened(0.2))
			for side in [-1, 1]:
				s.wire([Vector3(side * 0.08, 0.31, -0.115), Vector3(side * 0.087, 0.363, -0.045), Vector3(side * 0.089, 0.352, 0.045), Vector3(side * 0.09, 0.29, 0.103),
					Vector3(side * 0.098, 0.2, 0.113), Vector3(side * 0.125, 0.12, 0.075), Vector3(side * 0.144, 0.09, 0.0), Vector3(side * 0.118, 0.1, -0.09), Vector3(side * 0.07, 0.12, -0.15)], 0.016, _shade(tone, 0.2), false, 0.5)


# --- Head -----------------------------------------------------------------------------------------
# The origin is the neck, the middle of the head is at MID.

const MID := Vector3(0, 0.185, 0.008)

## A point on the skin of the face.
static func _on_face(x: float, y: float, out := 0.0) -> Vector3:
	var z := pow(maxf(0.0, 1.0 - pow(absf(x) / HEAD.x, SQUARE) - pow(absf(y) / HEAD.y, SQUARE)), 1.0 / SQUARE) * HEAD.z
	return MID + Vector3(x, y, z + out)

func _face(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var skin: Color = c.skin
	s.ball(MID, HEAD, skin, Vector3.ZERO, SQUARE, true)
	var warm := skin.lerp(Color("#e2553f"), 0.28 if skin.get_luminance() > 0.4 else 0.2)
	for side in [-1, 1]:
		s.ball(MID + Vector3(side * 0.2, -0.022, -0.008), Vector3(0.028, 0.04, 0.032), skin)
		s.ball(MID + Vector3(side * 0.214, -0.022, 0.006), Vector3(0.014, 0.022, 0.018), warm)
		s.ball(_on_face(side * 0.108, -0.062, -0.002), Vector3(0.03, 0.02, 0.007), warm, Vector3(0.12, side * 0.5, 0))
	s.ball(_on_face(0, -0.036, 0.004), Vector3(0.019, 0.016, 0.018), skin.lerp(warm, 0.55))
	# Eyes blink and the mouth can turn, so both are parts of their own.
	var eyes := Sculpt.new()
	_eyes.position = MID + Vector3(0, -0.008, 0)
	for side in [-1, 1]:
		var at := _on_face(side * 0.071, -0.008) - _eyes.position
		eyes.ball(at, Vector3(0.0165, 0.0245, 0.009), Color(INK, 0.15), Vector3(0, side * 0.3, 0))
		eyes.ball(at + Vector3(0.005, 0.0085, 0.0075), Vector3(0.005, 0.006, 0.004), Color("#ffffff"))
	var mouth := Sculpt.new()
	_mouth.position = _on_face(0, -0.0735)
	var smile := []
	for i in 7:
		var x := (i - 3) / 3.0
		smile.append(_on_face(x * 0.027, -0.081 + 0.013 * x * x, 0.001) - _mouth.position)
	mouth.wire(smile, 0.0052, skin.lerp(Color("#6e2430"), 0.72))
	var mat: Material = _meshes[0].material_override
	_wear(_eyes, eyes, mat)
	_wear(_mouth, mouth, mat)
	var brow: Color = (c.hair_color as Color).lerp(INK, 0.12)
	for side in [-1, 1]:
		var from := _on_face(side * 0.05, 0.046, 0.001)
		var to := _on_face(side * 0.096, 0.043, 0.001)
		s.wire([from, (from + to) / 2.0 + Vector3(0, 0.008, 0.002), to], 0.0072, brow, false, 1.0)

enum { TOP, CHIN, BACK }

## Hair, hats and beards are a second skin over part of the head: a cap that spreads from the top, the
## chin or the back of the head and ends at a line. line gets the way around the cap and returns the
## height angle of its edge; depth gets both and returns the thickness. The edge is round, rim wide.
## The way around starts at the front (for BACK at the top); it is positive on the left of the person.
func _cap(s: Sculpt, color: Color, from: int, line: Callable, depth: Callable, rim := 0.16) -> void:
	var seg := 48
	var rows := 13
	var points := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var pole := -PI / 2 if from == CHIN else PI / 2
	for r in rows + 1:
		for i in seg:
			var az := wrapf(TAU * i / seg, -PI, PI)
			var edge: float = line.call(az)
			var el := lerpf(edge, pole, pow(float(r) / rows, 1.7))
			var d := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
			if from == BACK: d = Vector3(d.x, d.z, -d.y)
			var p := clampf(absf(el - edge) / rim, 0.0, 1.0)
			var out := lerpf(-0.008, depth.call(az, el), sqrt(1.0 - (1.0 - p) * (1.0 - p)))
			points.append(d * Sculpt.puff(d, SQUARE) * HEAD + (d / HEAD).normalized() * out)
	var flip := -1.0 if from == CHIN else 1.0
	for r in rows + 1:
		for i in seg:
			var across := points[r * seg + (i + 1) % seg] - points[r * seg + (i - 1 + seg) % seg]
			var along := points[mini(r + 1, rows) * seg + i] - points[maxi(r - 1, 0) * seg + i]
			var n := across.cross(along) * flip
			if r == rows: n = {TOP: Vector3.UP, CHIN: Vector3.DOWN, BACK: Vector3.FORWARD}[from]
			norms.append(n.normalized())
	for r in rows:
		for i in seg:
			var a := r * seg + i
			var b := r * seg + (i + 1) % seg
			if flip > 0.0: idx.append_array([a, a + seg, b, b, a + seg, b + seg])
			else: idx.append_array([a, b, a + seg, b, b + seg, a + seg])
	s.add([points, norms, idx], Transform3D(Basis.IDENTITY, MID), color)

## Where hair starts: front is the forehead, temple is above the ear, back is the neck.
static func _hairline(az: float, front: float, temple: float, back: float) -> float:
	var a := absf(az)
	return lerpf(lerpf(front, temple, smoothstep(0.6, 1.25, a)), back, smoothstep(1.5, 2.15, a))

func _hair(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var tone: Color = c.hair_color
	var hat: bool = look.hat != "none"
	# Hair is pressed flat where a hat sits.
	var press := func(out: float, el: float) -> float: return minf(out, lerpf(0.3, 0.014, smoothstep(-0.05, 0.25, el))) if hat else out
	match look.hair:
		"short":
			_cap(s, tone, TOP, _hairline.bind(0.62, 0.14, -0.55), func(az, el):
				return press.call(0.028 + 0.014 * smoothstep(0.2, 1.0, el) + 0.03 * maxf(0.0, cos(az) * cos(el)) * smoothstep(0.35, 0.8, el), el))
			if not hat:
				s.ball(MID + Vector3(0.02, 0.162, 0.098), Vector3(0.118, 0.044, 0.064), tone, Vector3(-0.42, 0.1, -0.1))
		"side_part":
			# The part is on the left; the long side sweeps over the forehead.
			_cap(s, tone, TOP, func(az): return _hairline(az, 0.78 - 0.46 * smoothstep(0.5, -0.75, az), 0.06, -0.6), func(az, el):
				var groove := 0.022 * exp(-pow((az - 0.62) * 4.5, 2.0)) * smoothstep(0.5, 0.8, el) * smoothstep(1.5, 1.2, el)
				return press.call(0.03 + 0.03 * smoothstep(0.8, -0.3, az) * smoothstep(-2.2, -1.2, az) * smoothstep(0.1, 0.7, el) - groove, el))
			if not hat:
				s.ball(MID + Vector3(-0.045, 0.148, 0.108), Vector3(0.122, 0.044, 0.058), tone, Vector3(-0.3, 0.15, 0.34))
		"messy":
			_cap(s, tone, TOP, func(az): return _hairline(az, 0.52 + 0.05 * sin(az * 6.0 + 1.0), 0.02, -0.6), func(az, el):
				return press.call(0.034 + 0.012 * sin(az * 5.0 + 0.6) * smoothstep(0.1, 0.6, el) * smoothstep(1.5, 1.0, el), el))
			# Locks: from, to, over the forehead first and then on top.
			var locks := [] if hat else [[-0.02, 0.17, 0.12, -0.125, 0.092, 0.17], [0.03, 0.175, 0.12, -0.035, 0.092, 0.2], [0.05, 0.175, 0.12, 0.052, 0.098, 0.198], [0.08, 0.165, 0.1, 0.135, 0.098, 0.158]]
			if not hat:
				locks += [[0.0, 0.185, 0.03, 0.055, 0.262, 0.075], [-0.05, 0.18, 0.0, -0.09, 0.252, 0.03], [0.05, 0.185, -0.05, 0.12, 0.232, -0.04], [-0.02, 0.19, -0.06, -0.03, 0.262, -0.09],
					[-0.1, 0.12, -0.08, -0.185, 0.17, -0.08], [0.1, 0.1, -0.1, 0.19, 0.142, -0.12]]
			for l in locks:
				s.limb(MID + Vector3(l[0], l[1], l[2]), MID + Vector3(l[3], l[4], l[5]), 0.052, 0.014, tone)
		"bob":
			_cap(s, tone, TOP, func(az): return lerpf(0.3, -0.72, smoothstep(0.68, 1.02, absf(az))), func(az, el):
				return press.call(0.034 + 0.036 * smoothstep(0.5, -0.5, el) * smoothstep(0.7, 1.4, absf(az)), el), 0.13)
		"long":
			_cap(s, tone, TOP, func(az): return lerpf(lerpf(0.86, 0.42, smoothstep(0.0, 0.62, absf(az))), -0.7, smoothstep(0.62, 1.05, absf(az))), func(_az, el): return press.call(0.036, el), 0.13)
			s.ball(MID + Vector3(0, -0.135, -0.088), Vector3(0.192, 0.235, 0.104), tone, Vector3(0.06, 0, 0), 2.6, true)
			for side in [-1, 1]:
				s.limb(MID + Vector3(side * 0.178, 0.03, 0.035), MID + Vector3(side * 0.15, -0.25, 0.062), 0.056, 0.032, tone)
		"ponytail", "bun", "space_buns":
			var part := 0.014 if look.hair == "space_buns" else 0.0
			_cap(s, tone, TOP, func(az): return _hairline(az, 0.66 + 0.06 * cos(az * 2.0), 0.12, -0.5), func(az, el):
				return press.call(0.026 - part * exp(-pow(sin(az) * 8.0, 2.0)) * smoothstep(0.6, 0.85, el), el))
			var band: Color = c.top_color
			if look.hair == "ponytail":
				var y := -0.02 if hat else 0.1
				s.ball(MID + Vector3(0, y, -0.212), Vector3(0.036, 0.036, 0.028), band)
				var tail := [Vector3(0, y + 0.004, -0.225), Vector3(0, y - 0.045, -0.276), Vector3(0, y - 0.12, -0.296), Vector3(0, y - 0.19, -0.286), Vector3(0, y - 0.262, -0.25)]
				for i in 4:
					s.limb(MID + tail[i], MID + tail[i + 1], [0.036, 0.051, 0.056, 0.047][i], [0.051, 0.056, 0.047, 0.016][i], tone)
			elif look.hair == "bun":
				var at := Vector3(0, -0.06, -0.225) if hat else Vector3(0, 0.238, -0.058)
				s.ball(MID + at, Vector3(0.082, 0.072, 0.082), tone)
				s.ball(MID + at * Vector3(1, 0.86 if not hat else 1.0, 0.93), Vector3(0.066, 0.036, 0.066), band)
			else:
				for side in [-1, 1]:
					var at := Vector3(side * 0.165, -0.1, -0.13) if hat else Vector3(side * 0.142, 0.196, -0.02)
					s.ball(MID + at, Vector3(0.072, 0.07, 0.072), tone)
					s.ball(MID + at * 0.86, Vector3(0.054, 0.054, 0.054), band)
		"curly":
			_cap(s, tone, TOP, _hairline.bind(0.52, -0.05, -0.6), func(_az, el): return press.call(0.034, el))
			_curls(s, tone, 110, 0.047, 0.03, 0.44, hat)
		"afro":
			if hat:
				_cap(s, tone, TOP, _hairline.bind(0.52, -0.1, -0.72), func(_az, _el): return 0.014)
				_curls(s, tone, 90, 0.078, 0.034, 0.5, true)
			else:
				_cap(s, tone, TOP, _hairline.bind(0.52, -0.1, -0.72), func(az, el):
					return 0.118 - 0.04 * smoothstep(0.1, -0.7, el) + 0.004 * sin(az * 14.0) * sin(el * 15.0), 0.55)
		"shaved":
			_cap(s, (c.skin as Color).lerp(tone, 0.55), TOP, _hairline.bind(0.58, 0.06, -0.5), func(_az, _el): return 0.005, 0.06)
		"hijab":
			var cloth: Color = c.hat_color
			# Everything but an oval for the face.
			_cap(s, cloth, BACK, func(way): return -PI / 2 + 1.0 / sqrt(pow(cos(way) / (0.6 if cos(way) > 0.0 else 0.86), 2.0) + pow(sin(way) / 0.86, 2.0)), func(way, el):
				return 0.034 + 0.005 * sin(way * 3.0 + el * 7.0) * smoothstep(-0.7, 0.2, el), 0.15)
			s.lathe([Vector2(0.09, -0.076), Vector2(0.166, -0.086), Vector2(0.18, -0.05), Vector2(0.162, 0.01), Vector2(0.15, 0.06), Vector2(0.13, 0.09)], cloth, Transform3D(Basis(), Vector3(0, 0.02, -0.012)), 0.88)
			s.wire([Vector3(-0.125, 0.07, 0.112), Vector3(-0.075, 0.022, 0.146), Vector3(0.02, -0.005, 0.158), Vector3(0.105, -0.012, 0.125)], 0.013, _shade(cloth, 0.1), false, 0.8)
	_beard(s, look, c)

## Curls spread evenly over the scalp, away from the face.
func _curls(s: Sculpt, tone: Color, count: int, size: float, out: float, front: float, hat: bool) -> void:
	for i in count:
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var az := wrapf(i * 2.39996, -PI, PI)
		var el := asin(y)
		if el < _hairline(az, front, -0.02, -0.55) or (hat and el > 0.16):
			continue
		var d := Vector3(sin(az) * cos(el), y, cos(az) * cos(el))
		var r := size * (0.85 + 0.3 * absf(sin(i * 12.9)))
		s.ball(MID + d * Sculpt.puff(d, SQUARE) * HEAD + d * out, Vector3.ONE * r, tone.lightened(0.05) if i % 3 == 0 else tone)

func _beard(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var tone: Color = c.hair_color
	if look.beard == "moustache" or look.beard == "beard":
		for side in [-1, 1]:
			var a := _on_face(side * 0.008, -0.058, 0.006)
			var b := _on_face(side * 0.05, -0.07, 0.004)
			s.limb(a, b, 0.0145, 0.008, tone)
	if look.beard in ["none", "moustache"]:
		return
	var full: bool = look.beard == "beard"
	# Sideburns down to the chin, with room for the mouth.
	var line := func(az: float) -> float:
		var a := absf(az)
		return lerpf(lerpf(lerpf(-0.56, -0.34, smoothstep(0.12, 0.34, a)), -0.02, smoothstep(0.5, 1.15, a)), -1.25, smoothstep(1.3, 1.62, a))
	_cap(s, tone if full else (c.skin as Color).lerp(tone, 0.34), CHIN, line, func(az, el): return (0.034 - 0.02 * smoothstep(0.7, 1.3, absf(az)) * smoothstep(-1.2, -0.7, el) + 0.02 * smoothstep(-0.4, -1.0, el)) if full else 0.004, 0.16 if full else 0.05)

func _hat(s: Sculpt, look: Dictionary, c: Dictionary) -> void:
	var cloth: Color = c.hat_color
	var edge := _shade(cloth, 0.13)
	var big := 0.03 if look.hair == "hijab" else (0.012 if look.hair != "bald" else 0.0)
	match look.hat:
		"beanie":
			var line := func(az: float) -> float: return 0.42 - 0.3 * smoothstep(0.5, 2.4, absf(az))
			_cap(s, cloth, TOP, line, func(az, el): return 0.034 + big + 0.022 * smoothstep(0.7, 1.4, el) + 0.003 * sin(az * 28.0) * smoothstep(1.4, 0.9, el))
			var rib := []
			for i in 40:
				var az := wrapf(TAU * i / 40.0, -PI, PI)
				rib.append(_on_head(az, line.call(az) + 0.04, 0.018 + big))
			s.wire(rib, 0.036, edge, true, 0.8)
			s.ball(MID + Vector3(0, 0.27, -0.01), Vector3.ONE * 0.052, _stripe(cloth) if cloth.get_luminance() < 0.62 else edge)
		"cap":
			_cap(s, cloth, TOP, func(az): return 0.38 - 0.24 * smoothstep(0.8, 2.4, absf(az)), func(_az, el): return 0.026 + big + 0.016 * smoothstep(0.6, 1.3, el), 0.1)
			# The visor follows the forehead.
			s.ball(MID + Vector3(0, 0.092, 0.2), Vector3(0.16, 0.013, 0.128), edge, Vector3(0.17, 0, 0), 2.3, true)
			s.ball(MID + Vector3(0, 0.24 + big, 0), Vector3(0.018, 0.01, 0.018), edge)
			s.ball(MID + Vector3(0, 0.152, 0.17 + big), Vector3(0.034, 0.027, 0.018), Color("#fbf3e4"), Vector3(-0.6, 0, 0))
		"bucket":
			_cap(s, cloth, TOP, func(_az): return 0.36, func(_az, el): return 0.032 + big + 0.026 * smoothstep(0.75, 0.95, el) * smoothstep(1.4, 1.0, el), 0.1)
			s.lathe([Vector2(0.2, 0.074), Vector2(0.236, 0.058), Vector2(0.282, 0.012), Vector2(0.292, 0.012), Vector2(0.28, 0.032), Vector2(0.232, 0.094), Vector2(0.2, 0.1)], cloth, Transform3D(Basis(), MID), 0.95)
			s.wire(_ring(0.226 + big, 0.212 + big, 0.112, 0.0, 28).map(func(p): return p + MID), 0.013, edge, true, 1.5)

static func _on_head(az: float, el: float, out: float) -> Vector3:
	var d := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
	return MID + d * Sculpt.puff(d, SQUARE) * HEAD + (d / HEAD).normalized() * out

func _glasses(s: Sculpt, look: Dictionary) -> void:
	if look.glasses == "none":
		return
	var rim := Color(INK, 0.45)
	var square := 2.0 if look.glasses == "round" else 4.5
	var size := Vector2(0.046, 0.046) if look.glasses == "round" else Vector2(0.052, 0.04)
	for side in [-1, 1]:
		var loop := []
		for i in 20:
			var a := TAU * i / 20.0
			var r := pow(pow(absf(cos(a)), square) + pow(absf(sin(a)), square), -1.0 / square)
			var x: float = side * 0.073 + cos(a) * r * size.x
			var y := -0.01 + sin(a) * r * size.y
			loop.append(MID + Vector3(x, y, 0.205 - 0.9 * x * x * 2.2))
		s.wire(loop, 0.0068, rim, true)
		s.wire([MID + Vector3(side * 0.12, 0.0, 0.176), MID + Vector3(side * 0.19, 0.004, 0.1), MID + Vector3(side * 0.212, -0.002, 0.0)], 0.0062, rim)
	s.wire([MID + Vector3(-0.029, 0.002, 0.204), MID + Vector3(0, 0.01, 0.208), MID + Vector3(0.029, 0.002, 0.204)], 0.0062, rim)

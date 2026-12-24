extends RefCounted
## Builds the pet: a sleeping and a standing model, legs and tail on their own joints. cat.gd moves them.
## Every kind stands about 0.4 high and faces +z. The colors come from data/pets.json.

const Kit := preload("res://src/world/kit.gd")
const Sculpt := preload("res://src/world/sculpt.gd")
const Pets := preload("res://src/core/pets.gd")
const Person := preload("res://src/world/person_model.gd")

const PINK := Color("#e59a94")
const DARK := Color("#2c2629")

var kind := "cat"
var c := {}                   ## the colors of the coat, and how it is marked
var _mat: Material

## Adds the parts to a node. Returns {curled, standing, legs, tail}.
static func build(k: Kit, parent: Node3D, pet: Dictionary) -> Dictionary:
	return new()._build(k, parent, pet)

func _build(k: Kit, parent: Node3D, pet: Dictionary) -> Dictionary:
	_wear(k, pet)
	var curled := Node3D.new()
	var standing := Node3D.new()
	parent.add_child(curled)
	parent.add_child(standing)
	var out := {"curled": curled, "standing": standing, "legs": [], "tail": null}
	if kind == "penguin": _penguin(curled, standing, out)
	else: _four_legs(curled, standing, out)
	return out

func _wear(k: Kit, pet: Dictionary) -> void:
	kind = Pets.kind(pet).id
	var coat := Pets.coat(pet)
	c = {"main": Color(coat.main), "belly": Color(coat.belly), "mark": Color(coat.mark), "mark2": Color(coat.get("mark2", coat.mark)),
		"eyes": Color(coat.get("eyes", "#2c2629")), "marks": coat.marks, "ears": coat.get("ears", "")}
	_mat = Person.paint(k)

func _part(parent: Node3D, s: Sculpt, at := Vector3.ZERO) -> Node3D:
	var n := MeshInstance3D.new()
	n.mesh = s.mesh()
	n.material_override = _mat
	n.position = at
	parent.add_child(n)
	return n


# --- Cat, dog, rabbit, fox ------------------------------------------------------------------------

func _four_legs(curled: Node3D, standing: Node3D, out: Dictionary) -> void:
	var small := kind == "rabbit"
	# Asleep: a warm ball with the tail around it.
	var s := Sculpt.new()
	s.ball(Vector3(0, 0.085, 0), Vector3(0.2, 0.115, 0.165) if not small else Vector3(0.155, 0.115, 0.13), c.main, Vector3.ZERO, 2.3, true)
	s.ball(Vector3(0.09, 0.06, 0.1), Vector3(0.09, 0.05, 0.06), c.belly)
	_curled_marks(s)
	_head(s, Vector3(0.15, 0.115, 0.095) if not small else Vector3(0.12, 0.13, 0.08), true)
	if not small: _tail_around(s)
	else: s.ball(Vector3(-0.15, 0.09, -0.02), Vector3(0.04, 0.04, 0.04), c.belly)
	_part(curled, s)

	s = Sculpt.new()
	if small:
		# Rabbits are round at the back.
		s.ball(Vector3(0, 0.16, -0.05), Vector3(0.105, 0.115, 0.125), c.main, Vector3.ZERO, 2.0, true)
		s.ball(Vector3(0, 0.17, 0.07), Vector3(0.08, 0.09, 0.09), c.main)
		s.ball(Vector3(0, 0.145, 0.11), Vector3(0.06, 0.07, 0.06), c.belly)
	else:
		var deep := 0.1 if kind == "cat" else 0.108
		s.ball(Vector3(0, 0.215, -0.045), Vector3(0.09, deep * 0.95, 0.14), c.main, Vector3.ZERO, 2.2, true)
		s.ball(Vector3(0, 0.222, 0.07), Vector3(0.088, deep, 0.11), c.main, Vector3.ZERO, 2.2, true)
		s.limb(Vector3(0, 0.215, -0.07), Vector3(0, 0.222, 0.08), 0.0915, 0.0915, c.main)      # No waist between them.
		s.ball(Vector3(0, 0.215, 0.105), Vector3(0.066, 0.085, 0.082), c.belly)
		s.limb(Vector3(0, 0.25, 0.12), Vector3(0, 0.31, 0.17), 0.06, 0.055, c.main)
	_standing_marks(s)
	_head(s, Vector3(0, 0.335, 0.2) if not small else Vector3(0, 0.285, 0.15), false)
	_part(standing, s)

	for x in [-0.055, 0.055]:
		for z in [-0.11, 0.11]:
			var leg := Sculpt.new()
			var foot: Color = {"socks": c.mark, "points": c.mark}.get(c.marks, c.main if c.marks != "patches" or x * z > 0 else c.mark)
			if small:
				var back: bool = z < 0
				leg.limb(Vector3(0, 0, 0), Vector3(0, -0.12, 0.01), 0.034 if back else 0.026, 0.018, c.main)
				leg.ball(Vector3(0, -0.125, 0.03 if back else 0.015), Vector3(0.022, 0.017, 0.055 if back else 0.03), foot if c.marks != "saddle" or not back else c.belly)
				out.legs.append(_part(standing, leg, Vector3(x * 0.95, 0.14, z * 0.75)))
			else:
				leg.limb(Vector3(0, 0, 0), Vector3(0, -0.085, 0), 0.036, 0.025, c.main)
				leg.limb(Vector3(0, -0.085, 0), Vector3(0, -0.15, 0), 0.025, 0.021, foot)
				leg.ball(Vector3(0, -0.155, 0.012), Vector3(0.027, 0.017, 0.035), foot if c.marks != "" else c.belly.lerp(c.main, 0.5))
				out.legs.append(_part(standing, leg, Vector3(x, 0.172, z)))
	var tail := Sculpt.new()
	match kind:
		"cat":
			var tip: Color = c.mark if c.marks != "" else c.main
			tail.limb(Vector3.ZERO, Vector3(0, 0.14, 0), 0.023, 0.02, c.main if c.marks != "points" else c.mark)
			tail.limb(Vector3(0, 0.14, 0), Vector3(0, 0.25, 0.02), 0.02, 0.016, tip)
		"dog":
			if c.ears == "up":
				# Curled over the back.
				tail.limb(Vector3.ZERO, Vector3(0, 0.08, 0.02), 0.032, 0.034, c.main)
				tail.limb(Vector3(0, 0.08, 0.02), Vector3(0, 0.1, 0.09), 0.034, 0.024, c.belly)
			else:
				tail.limb(Vector3.ZERO, Vector3(0, 0.1, 0), 0.026, 0.024, c.main)
				tail.limb(Vector3(0, 0.1, 0), Vector3(0, 0.19, 0.01), 0.024, 0.012, c.mark if c.marks in ["socks", "spots"] else c.main)
		"fox":
			tail.limb(Vector3.ZERO, Vector3(0, 0.07, 0), 0.026, 0.05, c.main)
			tail.ball(Vector3(0, 0.14, 0), Vector3(0.054, 0.1, 0.054), c.main)
			tail.ball(Vector3(0, 0.225, 0), Vector3(0.036, 0.05, 0.036), c.belly)
		"rabbit": tail.ball(Vector3(0, 0, -0.015), Vector3(0.036, 0.036, 0.036), c.belly)
	out.tail = _part(standing, tail, Vector3(0, 0.255, -0.165) if not small else Vector3(0, 0.16, -0.17))

## Around the sleeping body, the tip near the nose.
func _tail_around(s: Sculpt) -> void:
	var thick: float = {"cat": 0.026, "dog": 0.028, "fox": 0.048}[kind]
	var last := Vector3(-0.19, 0.05, 0.0)
	for i in 6:
		var a := PI + (i + 1) * 0.36
		var p := Vector3(cos(a) * 0.2, 0.045, -sin(a) * 0.185)
		var end := i >= 4
		var col: Color = (c.belly if kind == "fox" else (c.mark if c.marks != "" and c.marks != "patches" else c.main)) if end else (c.main if c.marks != "points" else c.mark)
		s.limb(last, p, thick, thick * (0.7 if i == 5 else 1.0), col)
		last = p

func _head(s: Sculpt, at: Vector3, asleep: bool) -> void:
	var face: Color = c.main
	match kind:
		"cat":
			s.ball(at, Vector3(0.094, 0.085, 0.086), face, Vector3.ZERO, 2.2, true)
			for side in [-1, 1]:
				var ear: Color = c.mark if c.marks == "points" else (c.mark2 if c.marks == "patches" and side > 0 else face)
				s.limb(at + Vector3(side * 0.052, 0.055, -0.01), at + Vector3(side * 0.066, 0.115, -0.014), 0.031, 0.006, ear)
				s.limb(at + Vector3(side * 0.053, 0.062, 0.009), at + Vector3(side * 0.063, 0.098, 0.0), 0.016, 0.004, PINK)
				s.ball(at + Vector3(side * 0.021, -0.027, 0.075), Vector3(0.026, 0.021, 0.02), c.belly)
			if c.marks == "points": s.ball(at + Vector3(0, -0.008, 0.042), Vector3(0.05, 0.045, 0.05), c.mark)
			if c.marks == "patches": s.ball(at + Vector3(-0.036, 0.03, 0.03), Vector3(0.05, 0.05, 0.055), c.mark)
			if c.marks == "stripes":
				for x in [-0.026, 0.0, 0.026]: s.ball(at + Vector3(x, 0.068 - absf(x) * 0.3, 0.036), Vector3(0.008, 0.02, 0.03), c.mark, Vector3(-0.5, 0, 0))
			s.ball(at + Vector3(0, -0.012, 0.094), Vector3(0.011, 0.008, 0.008), PINK)
		"dog":
			s.ball(at, Vector3(0.09, 0.086, 0.088), face, Vector3.ZERO, 2.3, true)
			s.limb(at + Vector3(0, -0.022, 0.06), at + Vector3(0, -0.026, 0.112), 0.046, 0.036, c.belly)
			s.ball(at + Vector3(0, -0.004, 0.146), Vector3(0.018, 0.014, 0.012), DARK)
			if c.marks == "socks": s.ball(at + Vector3(0, 0.035, 0.052), Vector3(0.02, 0.05, 0.042), c.belly)
			for side in [-1, 1]:
				var ear: Color = c.mark if c.marks in ["", "spots"] else face
				if c.ears == "floppy":
					s.ball(at + Vector3(side * 0.088, 0.0, -0.005), Vector3(0.02, 0.066, 0.042), ear, Vector3(0, 0, side * 0.2))
				else:
					var up := at + Vector3(side * (0.056 if c.ears == "up" else 0.076), 0.112 if c.ears == "up" else 0.092, -0.01)
					s.limb(at + Vector3(side * 0.05, 0.055, -0.012), up, 0.031, 0.009, ear)
					if c.ears == "half": s.limb(up, up + Vector3(side * 0.022, -0.024, 0.02), 0.013, 0.007, ear)
					else: s.limb(at + Vector3(side * 0.05, 0.06, 0.008), at + Vector3(side * 0.055, 0.094, 0.004), 0.016, 0.004, c.belly)
		"rabbit":
			s.ball(at, Vector3(0.076, 0.074, 0.08), face, Vector3.ZERO, 2.1, true)
			for side in [-1, 1]:
				s.ball(at + Vector3(side * 0.02, -0.024, 0.066), Vector3(0.025, 0.02, 0.02), c.belly)
				var ear: Color = c.mark if c.marks == "saddle" else face
				if c.ears == "down":
					s.ball(at + Vector3(side * 0.08, -0.03, -0.012), Vector3(0.018, 0.08, 0.034), c.mark, Vector3(0, 0, side * 0.12))
				elif asleep:
					s.limb(at + Vector3(side * 0.03, 0.055, -0.02), at + Vector3(side * 0.05, 0.075, -0.15), 0.02, 0.014, ear)
				else:
					s.limb(at + Vector3(side * 0.028, 0.06, -0.015), at + Vector3(side * 0.046, 0.2, -0.04), 0.021, 0.015, ear)
					s.limb(at + Vector3(side * 0.028, 0.075, -0.001), at + Vector3(side * 0.043, 0.18, -0.023), 0.012, 0.008, PINK)
				if c.marks == "saddle": s.ball(at + Vector3(side * 0.045, 0.012, 0.02), Vector3(0.036, 0.044, 0.05), c.mark)
			s.ball(at + Vector3(0, -0.012, 0.082), Vector3(0.01, 0.007, 0.007), PINK)
		"fox":
			s.ball(at, Vector3(0.09, 0.078, 0.082), face, Vector3.ZERO, 2.2, true)
			s.limb(at + Vector3(0, -0.024, 0.05), at + Vector3(0, -0.03, 0.13), 0.044, 0.017, face)
			for side in [-1, 1]:
				s.ball(at + Vector3(side * 0.04, -0.034, 0.048), Vector3(0.042, 0.03, 0.044), c.belly)
				var tall := 0.18 if c.ears == "huge" else 0.13
				var tip := at + Vector3(side * (0.068 if tall < 0.15 else 0.1), tall, -0.012)
				s.limb(at + Vector3(side * 0.05, 0.048, -0.01), tip, 0.036, 0.007, face)
				s.limb(at + Vector3(side * 0.05, 0.056, 0.012), tip.lerp(at + Vector3(side * 0.05, 0.05, 0.0), 0.25) + Vector3(0, 0, 0.008), 0.02, 0.004, c.belly)
				if c.marks == "socks": s.limb(tip.lerp(at + Vector3(side * 0.05, 0.048, -0.01), 0.3), tip + Vector3(0, 0.004, 0), 0.018, 0.008, c.mark)
			s.ball(at + Vector3(0, -0.026, 0.15), Vector3(0.013, 0.011, 0.01), DARK)
	_eyes(s, at, {"cat": Vector3(0.038, 0.014, 0.078), "dog": Vector3(0.036, 0.022, 0.078), "rabbit": Vector3(0.05, 0.012, 0.055), "fox": Vector3(0.038, 0.014, 0.07)}[kind], asleep)

func _eyes(s: Sculpt, at: Vector3, eye: Vector3, asleep: bool) -> void:
	for side in [-1, 1]:
		var e := at + eye * Vector3(side, 1, 1)
		if asleep:
			s.wire([e + Vector3(-0.012, 0.002, 0.002), e + Vector3(0, -0.005, 0.005), e + Vector3(0.012, 0.002, 0.002)], 0.0035, DARK if c.main.get_luminance() > 0.14 else c.belly)
			continue
		if c.eyes != Color("#2c2629"): s.ball(e, Vector3(0.0155, 0.0165, 0.01), c.eyes)
		var shiny := DARK
		shiny.a = 0.2
		s.ball(e + Vector3(0, 0, 0.0055), Vector3(0.0085 if c.eyes != Color("#2c2629") else 0.013, 0.0135, 0.0075), shiny)
		s.ball(e + Vector3(0.004, 0.006, 0.012), Vector3(0.0036, 0.0036, 0.003), Color.WHITE)

func _curled_marks(s: Sculpt) -> void:
	match c.marks:
		"stripes": for i in 4: s.ball(Vector3(-0.13 + i * 0.065, 0.162 - absf(i - 1.7) * 0.012, -0.015), Vector3(0.012, 0.038, 0.105), c.mark, Vector3(0.0, 0.1, 0.0))
		"patches":
			s.ball(Vector3(-0.09, 0.125, 0.03), Vector3(0.09, 0.075, 0.09), c.mark)
			s.ball(Vector3(0.03, 0.14, -0.07), Vector3(0.08, 0.06, 0.07), c.mark2)
		"spots": for p in [[-0.12, 0.14, 0.05], [-0.04, 0.186, -0.02], [0.05, 0.17, 0.05], [-0.14, 0.13, -0.06], [0.04, 0.155, -0.1]]: s.ball(Vector3(p[0], p[1], p[2]), Vector3(0.026, 0.018, 0.024), c.mark)
		"saddle": s.ball(Vector3(-0.055, 0.1, 0), Vector3(0.115, 0.108, 0.128), c.mark)

func _standing_marks(s: Sculpt) -> void:
	match c.marks:
		"stripes": for i in 4: s.ball(Vector3(0, 0.265 - 0.006 * i, 0.06 - i * 0.055), Vector3(0.084, 0.052, 0.012), c.mark)
		"patches":
			s.ball(Vector3(0.035, 0.25, -0.08), Vector3(0.068, 0.07, 0.08), c.mark)
			s.ball(Vector3(-0.045, 0.25, 0.03), Vector3(0.055, 0.075, 0.06), c.mark2)
		"spots":
			for p in [[0.075, 0.25, -0.02], [-0.08, 0.23, 0.04], [0.02, 0.313, 0.02], [-0.04, 0.3, -0.09], [0.082, 0.21, 0.08], [-0.083, 0.2, -0.08], [0.05, 0.29, -0.12]]:
				s.ball(Vector3(p[0], p[1], p[2]), Vector3(0.022, 0.022, 0.024), c.mark)
		"saddle": s.ball(Vector3(0, 0.165, -0.065), Vector3(0.109, 0.118, 0.118), c.mark)


# --- Penguin --------------------------------------------------------------------------------------

## A nod to a certain operating system. It sleeps standing up, with the beak on the chest.
func _penguin(curled: Node3D, standing: Node3D, out: Dictionary) -> void:
	for asleep in [true, false]:
		var s := Sculpt.new()
		s.ball(Vector3(0, 0.165, 0), Vector3(0.112, 0.15, 0.1), c.main, Vector3.ZERO, 2.2, true)
		s.ball(Vector3(0, 0.15, 0.034), Vector3(0.088, 0.124, 0.078), c.belly, Vector3.ZERO, 2.1, true)
		s.limb(Vector3(0, 0.05, -0.08), Vector3(0, 0.02, -0.135), 0.035, 0.012, c.main)
		if c.marks == "collar": s.ball(Vector3(0, 0.262, 0.045), Vector3(0.062, 0.03, 0.05), c.mark)
		var at := Vector3(0, 0.33 if not asleep else 0.305, 0.012 if not asleep else 0.028)
		s.ball(at, Vector3(0.082, 0.078, 0.08), c.main if c.marks != "chick" else c.mark, Vector3.ZERO, 2.1, true)
		for side in [-1, 1]:
			if c.marks in ["", "chick"]: s.ball(at + Vector3(side * 0.034, -0.006, 0.032), Vector3(0.036, 0.042, 0.047), c.belly)
			else: s.ball(at + Vector3(side * 0.07, -0.012, 0.0), Vector3(0.014, 0.034, 0.03), c.mark)
			s.limb(Vector3(side * 0.1, 0.24, 0.0), Vector3(side * (0.135 if not asleep else 0.12), 0.11, 0.015), 0.026, 0.013, c.main)
		var beak: Color = c.mark if c.marks != "chick" else Color("#3b3a40")
		s.limb(at + Vector3(0, -0.012, 0.07), at + Vector3(0, -0.024 if not asleep else -0.044, 0.118), 0.018, 0.006, beak)
		_eyes(s, at, Vector3(0.034, 0.014, 0.071), asleep)
		if asleep:
			for side in [-1, 1]: s.ball(Vector3(side * 0.046, 0.014, 0.06), Vector3(0.034, 0.014, 0.05), beak)
		_part(curled if asleep else standing, s)
	for side in [-1, 1]:
		var foot := Sculpt.new()
		foot.ball(Vector3(0, -0.026, 0.035), Vector3(0.034, 0.014, 0.052), c.mark if c.marks != "chick" else Color("#3b3a40"))
		out.legs.append(_part(standing, foot, Vector3(side * 0.046, 0.04, 0.02)))
	out.tail = _part(standing, Sculpt.new(), Vector3(0, 0.05, -0.1))

## Only the head, flat, for pictures of the pet.
static func portrait(k: Kit, pet: Dictionary) -> MeshInstance3D:
	var m := new()
	m._wear(k, pet)
	var s := Sculpt.new()
	if m.kind == "penguin":
		s.ball(Vector3.ZERO, Vector3(0.082, 0.078, 0.08), m.c.main)
		for side in [-1, 1]: s.ball(Vector3(side * 0.034, -0.006, 0.032), Vector3(0.036, 0.042, 0.047), m.c.belly)
		s.limb(Vector3(0, -0.012, 0.07), Vector3(0, -0.024, 0.118), 0.018, 0.006, m.c.mark)
		m._eyes(s, Vector3.ZERO, Vector3(0.034, 0.014, 0.071), false)
	else: m._head(s, Vector3.ZERO, false)
	var n := MeshInstance3D.new()
	n.mesh = s.mesh()
	n.mesh.surface_set_material(0, m._mat)
	return n

extends "res://src/world/person_model.gd"
## Someone who lives in the lab. Walks around, types, repairs, drinks coffee and pets the cat.
## It only decorates: the rules never wait for it. It looks at the sim to decide what to do,
## and people.gd tells it where it can go. Everything here runs in real time, also while paused.

const Sim := preload("res://src/core/sim.gd")

const SPEED := 0.85               ## tiles per second
const HURRY := 1.3                ## on the way to a repair
const STRIDE := 0.32              ## how far a foot moves back while it stands on the floor
const GREET_SECONDS := 2.4

## What to do without work: how many seconds it takes and how often it is picked.
const IDEAS := {
	"type": [14.0, 30.0, 3.0], "look": [4.0, 7.0, 3.0], "wipe": [6.0, 9.0, 1.6], "stretch": [2.8, 3.2, 0.8], "coffee": [9.0, 15.0, 1.5], "window": [7.0, 12.0, 1.2],
	"pet": [5.0, 8.0, 1.6], "sit": [14.0, 28.0, 1.4], "tablet": [8.0, 14.0, 1.1], "groove": [4.0, 7.0, 0.5], "idle": [2.0, 5.0, 0.8],
	"sleep": [10.0, 15.0, 0.12],     ## mostly at night, and only where there is a bed
	"floor": [12.0, 22.0, 0.8], "sweep": [8.0, 13.0, 1.0], "call": [8.0, 13.0, 0.8], "eat": [8.0, 11.0, 0.9], "workout": [6.5, 9.5, 0.5], "selfie": [4.6, 5.2, 0.4],
	"chat": [8.0, 13.0, 2.6],        ## needs somebody else who has time
	"enjoy": [8.0, 14.0, 1.0]}       ## something with the decor, see decor_use.gd
## Visitors look around, talk and take pictures. They do not work.
const VISIT := {"look": 3.0, "chat": 4.0, "selfie": 1.8, "window": 1.0, "idle": 1.0, "pet": 1.8, "sit": 0.7, "eat": 0.4}
const TOOLS := {"fix": "wrench", "wipe": "cloth", "coffee": "mug", "tablet": "tablet", "relax": "tablet",
	"drink": "soda", "water": "can", "feed": "food", "floor": "laptop", "sweep": "broom", "call": "phone", "selfie": "phone",
	"read": "book", "draw": "marker", "rally": "paddle", "juggle": "paddle"}

var sim: Sim
var people: Node                  ## people.gd
var job := ""                     ## "" for the player, the kind of employee, or "guest"
var kind := ""                    ## what sort of guest
var leaving := false              ## a guest on the way out
var number := 0                   ## tells employees with the same job apart

var act := "idle"                 ## what it does where it stands
var tile := Vector2i.ZERO         ## where it stands or is going to stand
var plan := {}                    ## the current errand, made by people.gd
var want := "idle"                ## what the sim asks for: idle, fix, gig or dark
var _want_ref := 0
var _path: Array[Vector3] = []    ## points still to visit
var _exit: Array[Vector3] = []    ## from a seat back to the free floor
var _exit_tile := Vector2i.ZERO
var _leaving := 0                 ## how many points of the path still belong to the exit
var _left := 1.0                  ## seconds until the next idea
var _t := 0.0                     ## seconds into the current act
var _pace := 0.0
var _step := 0.0
var _greet := 0.0
var _noticed := 0.0               ## the mouse is on this person
var _lie := 0.0                   ## 0 sits at the edge of the bed, 1 lies in it
var _edge := Vector3.ZERO         ## where it sat before lying down
var _hop := {}                    ## a quick jump out of the way
var _ask := 0.0
var _last := ""                   ## the last idea
var last_fun := 0                 ## the last piece of decor it enjoyed
var _done := false                ## the one-time part of an act has happened
var _own := randf() * 10.0        ## so that two people never move in step

func setup(p_sim: Sim, p_people: Node, p_job := "", p_number := 0) -> void:
	sim = p_sim
	people = p_people
	job = p_job
	number = p_number

## Starts fresh on a tile, like after moving to another room.
func arrive(at: Vector2i) -> void:
	visible = at.x >= 0
	if not visible:
		return
	_get_up()
	tile = at
	position = people.middle(at)
	rotation.y = randf_range(-0.3, 1.4)
	plan = {"act": "idle"}
	act = "idle"
	want = "idle"
	_path.clear()
	_exit.clear()
	_leaving = 0
	_hop = {}
	_greet = 0.0
	_drop_steps()
	_left = randf_range(0.8, 2.5)

func walking() -> bool:
	return not _path.is_empty() or not _hop.is_empty()

## The free tile under its feet, or the one next to its seat.
func here() -> Vector2i:
	return _exit_tile if not _exit.is_empty() else Vector2i(floori(position.x), floori(position.z))

func wave() -> void:
	_greet = GREET_SECONDS

## Looks up at whoever holds the mouse.
func notice() -> void:
	_noticed = 0.35


# --- Deciding -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null or not visible:
		return
	delta = minf(delta, 0.1)
	_t += delta
	_noticed -= delta
	_ask -= delta
	if _ask <= 0.0:
		_ask = 0.2
		_check_work()
	if not _hop.is_empty():
		_jump(delta)
	elif _greet > 0.0:
		_greet -= delta
		_pace = 0.0
	elif not _path.is_empty():
		if _lift <= 0.0 and _lie <= 0.0: _walk(delta)
	else:
		_left -= delta
		if _left <= 0.0: _next()
	_pose(delta)

## Listens to the sim a few times per second and drops everything when there is work.
func _check_work() -> void:
	var now := "idle"
	var ref := 0
	var mine := {}
	if job == "guest": pass
	elif job == "":
		if not sim.jobs.is_empty(): mine = sim.jobs[0]
	else:
		var skip := number
		for j in sim.staff_jobs:
			if j.who == job:
				if skip == 0: mine = j
				skip -= 1
	if not mine.is_empty():
		now = "fix" if mine.kind == "fix" else "gig"
		ref = int(mine.get("ref", 0))
	if now != "fix" and sim.lab_down():
		now = "dark"
		ref = 0
	if now == want and ref == _want_ref:
		if want == "idle" and _hop.is_empty(): _check_news()
		return
	var was := want
	want = now
	_want_ref = ref
	match want:
		"fix", "gig": start(people.plan_work(self, want, ref))
		"dark":
			start({"act": "shrug", "seconds": 3.4})
			people.say(self, "dark", 0.5)
		_: start({"act": "stretch" if was == "gig" else "cheer"})

func _check_news() -> void:
	var uid: int = people.take_news(self)
	if uid != 0:
		var look: Dictionary = people.plan_device(self, uid, "admire")
		if not look.is_empty(): start(look)

func _next() -> void:
	if leaving:
		start(people.way_out(self))
		return
	if want in ["fix", "gig"]:
		start(people.plan_work(self, want, _want_ref))
		return
	if want == "dark":
		start(people.plan(self, "look") if act == "shrug" else {"act": "shrug", "seconds": randf_range(3.0, 5.0)})
		return
	var total := 0.0
	for id in IDEAS:
		total += _wish(id)
	for tries in 6:
		var roll := randf() * total
		for id in IDEAS:
			roll -= _wish(id)
			if roll <= 0.0:
				var idea: Dictionary = people.plan(self, id)
				if not idea.is_empty():
					_last = id
					start(idea)
					return
				break
	start({"act": "idle"})

func _wish(id: String) -> float:
	if id == _last:
		return 0.0
	if job == "guest": return people.uses.appeal() if id == "enjoy" else float(VISIT.get(id, 0.0))
	var often: float = IDEAS[id][2]
	var hour := fmod(sim.hours, 24.0)
	if id in ["sit", "coffee"] and (hour > 21.0 or hour < 7.0): often *= 1.8
	if id == "groove" and not sim.incidents.is_empty(): often = 0.0
	if id == "enjoy": often = people.uses.appeal()
	if id == "eat" and (absf(hour - 12.5) < 1.5 or absf(hour - 19.0) < 1.5): often *= 3.0
	if id == "workout" and hour > 6.0 and hour < 9.5: often *= 3.0
	if id == "chat" and people.everyone().size() < 2: often = 0.0
	if id == "sleep" and people.world.daylight.night > 0.6: often = 9.0
	return often

## Begins a plan: go there, then act. Without a place it happens right here.
## A plan has act and seconds, and maybe tile, at, face, seat (its height), via (points from the tile to the seat) and point.
func start(p: Dictionary) -> void:
	if p.is_empty():
		p = {"act": "idle"}
	var stay := _path.is_empty() and _hop.is_empty()
	if stay and p.act == act and p.has("at") and position.distance_to(p.at) < 0.05:
		plan = p           # More of the same.
		_left = p.get("seconds", _seconds(p.act))
		return
	if not p.has("tile"):
		p.tile = here() if people.is_open(here()) else tile
		p.at = people.middle(p.tile) if not _exit.is_empty() or here() != p.tile else position * Vector3(1, 0, 1)
	plan = p
	tile = p.tile
	_left = p.get("seconds", _seconds(p.act))
	_path.clear()
	_path.append_array(_exit)
	_leaving = _exit.size()
	var from := position * Vector3(1, 0, 1) if _exit.is_empty() else _exit[-1]
	var seat: bool = p.has("seat")
	if not (_leaving == 0 and from.distance_to(p.at) < 0.02):
		_path.append_array(people.path(here(), tile, from, people.middle(tile) if seat else p.at))
		if seat:
			_path.append_array(p.get("via", []))
			_path.append(p.at)
	if _path.is_empty(): _begin()

func _seconds(id: String) -> float:
	return randf_range(IDEAS[id][0], IDEAS[id][1]) if IDEAS.has(id) else 2.0

func _begin() -> void:
	act = plan.act
	_t = 0.0
	_done = false
	people.uses.began(self)
	if act == "leave": people.see_off(self)
	elif act == "admire": people.say(self, "new", 0.7)
	elif act == "pet":
		people.pet_cat()
		people.say(self, "cat", 0.25)
	elif act == "sleep": people.say(self, "sleep", 0.7)
	elif act == "call": people.say(self, "call", 0.6)
	elif act == "eat": people.say(self, "eat", 0.3)
	elif act == "workout": people.say(self, "workout", 0.3)
	elif act == "chat" and plan.get("opens", false): people.small_talk(self, plan.with)

## Furniture moved. Makes sure it stands on free floor and still has a way.
func floor_changed() -> void:
	if people.is_open(_hop.tile if not _hop.is_empty() else here()):
		if not visible:
			arrive(here())
		elif not _path.is_empty():
			if not people.is_open(tile) or not people.way_free(position, _path, _leaving, plan.via.size() + 1 if plan.has("via") else 0) or ((plan.has("of") or plan.has("own")) and not people.still_there(plan)):
				_left = 0.0
				start({"act": "idle", "seconds": 0.1})
		elif (plan.has("of") or plan.has("own")) and _hop.is_empty() and not people.still_there(plan):
			_get_up()
			start({"act": "idle", "seconds": 0.1})
		return
	var to: Vector2i = people.nearest_free(position, self)
	visible = to.x >= 0       # When the room is full to the last tile, it waits outside.
	if not visible:
		return
	_get_up()
	_path.clear()
	_exit.clear()
	_leaving = 0
	_drop_steps()
	plan = {"act": "idle", "tile": to, "at": people.middle(to)}
	tile = to
	_hop = {"from": position, "to": people.middle(to), "tile": to, "t": 0.0}
	_left = 0.3


# --- Moving ---------------------------------------------------------------------------------------

func _walk(delta: float) -> void:
	var goal := _path[0]
	var flat := Vector3(goal.x - position.x, 0, goal.z - position.z)
	var last := _path.size() == 1
	var top := HURRY if want == "fix" else SPEED
	if last: top = minf(top, 0.25 + flat.length() * 4.0)
	_pace = move_toward(_pace, top, delta * 4.0)
	position = position.move_toward(goal, delta * _pace)
	if _leaving == 0 and not last: _step_aside(flat.normalized(), delta)
	_step = fmod(_step + delta * _pace / (STRIDE / 0.55) * TAU, TAU)
	if flat.length() > 0.03:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 1.0 - exp(-delta * 9.0))
	if position.distance_to(goal) > (0.01 if last or _leaving > 0 or plan.has("via") else 0.12):
		return
	_path.pop_front()
	if _leaving > 0:
		_leaving -= 1
		_exit.pop_front()
	elif plan.has("seat") and _path.size() <= plan.get("via", []).size() + 1 and not _path.is_empty():
		# On the way into a seat it remembers the way out.
		_exit_tile = tile
		_exit.push_front(goal)
	if _path.is_empty():
		_pace = 0.0
		_begin()

## A small step to the side when somebody is in the way, as long as there is floor.
func _step_aside(ahead: Vector3, delta: float) -> void:
	for p in people.everyone():
		var off: Vector3 = (p.position - position) * Vector3(1, 0, 1)
		if p == self or not p.visible or off.length() > 0.5 or off.dot(ahead) < 0.0:
			continue
		var side := Vector3(ahead.z, 0, -ahead.x)
		if off.dot(side) > 0.0: side = -side
		var to := position + side * delta * 0.7
		if people._clear(to, to): position = to

## Arrives at once, for tests and pictures.
func skip_walk() -> void:
	_get_up()
	_exit.clear()
	_leaving = 0
	_hop = {}
	if plan.has("seat"):
		for point in plan.get("via", []): _exit.push_front(point)
		_exit.append(people.middle(tile))
		_exit_tile = tile
	_path.clear()
	if plan.has("at"): position = plan.at
	if plan.has("face"): rotation.y = plan.face
	_pace = 0.0
	_begin()

func _jump(delta: float) -> void:
	_hop.t += delta / 0.38
	var t := minf(_hop.t, 1.0)
	position = (_hop.from as Vector3).lerp(_hop.to, t) + Vector3(0, 0.3 * sin(t * PI), 0)
	if t >= 1.0:
		if _hop.has("gone"):
			people.gone(self)
			return
		_hop = {}
		act = "idle"
		_t = 0.0


# --- Poses ----------------------------------------------------------------------------------------

func _pose(delta: float) -> void:
	var life := Time.get_ticks_msec() * 0.001 + _own
	var arrived := _path.is_empty() and _hop.is_empty()
	var speed := 9.0
	var steps := 0.0
	rest()
	hips.y += 0.003 * sin(life * 2.1)
	turn.x = 0.02 + 0.012 * sin(life * 2.1)
	if not _hop.is_empty():
		_pose_hop()
		speed = 20.0
	elif not arrived and _greet <= 0.0:
		_pose_walk()
		speed = 24.0
	elif not arrived:
		_glance(life)
	else:
		match act:
			"type":
				_pose_type(life)
				speed = 20.0
			"fix":
				steps = _pose_fix()
				speed = 14.0
			"look": _pose_look()
			"wipe": _pose_wipe()
			"stretch": _pose_stretch()
			"coffee": _pose_coffee(life)
			"window": _pose_window(life)
			"pet": _pose_pet()
			"sit": _pose_sit(life, false)
			"sleep": _pose_sleep(life)
			"relax": _pose_sit(life, true)
			"tablet": _pose_tablet(life)
			"groove":
				_pose_groove()
				speed = 14.0
			"cheer", "admire":
				_pose_cheer()
				speed = 18.0
			"shrug": _pose_shrug()
			"floor": _pose_floor(life)
			"sweep":
				_pose_sweep()
				speed = 14.0
			"call": _pose_call(life)
			"eat": _pose_eat(life)
			"workout":
				_pose_workout()
				speed = 22.0
			"selfie": _pose_selfie()
			"chat": _pose_chat(life)
			"play":
				_pose_play()
				speed = 18.0
			"stargaze": _pose_stargaze()
			"water": _pose_water()
			"feed": _pose_feed()
			"drink": _pose_drink(life)
			"read": _pose_read(life)
			"draw":
				_pose_draw()
				speed = 13.0
			"rally":
				_pose_rally()
				speed = 20.0
			"juggle":
				_pose_juggle()
				speed = 16.0
			"explain": _pose_explain(life)
			"toss": _pose_toss()
			_: _glance(life)
	var busy: bool = arrived and (plan.has("seat") or act in ["fix", "pet", "floor", "chat"])     # Too busy to turn around.
	if _greet > 0.0 and _hop.is_empty():
		_pose_wave()
		speed = 13.0
	if _noticed > 0.0 and act != "sleep":
		gaze = Vector3(-0.22, clampf(wrapf(people.camera_side() - rotation.y - turn.y, -PI, PI), -1.15, 1.15), 0.0)
		speed = maxf(speed, 12.0)
	if _greet > 0.0 and not busy:
		rotation.y = lerp_angle(rotation.y, people.camera_side(), 1.0 - exp(-delta * 8.0))
	elif arrived and plan.has("face"):
		rotation.y = lerp_angle(rotation.y, plan.face, 1.0 - exp(-delta * 7.0))
	_climb(steps, delta)
	var in_dark := want == "dark" and act != "fix"
	hold("torch" if in_dark else (_tool() if arrived else ""))
	_lie_down(arrived and act == "sleep", delta)
	settle(delta, speed)

func _pose_walk() -> void:
	var k := clampf(_pace / 0.6, 0.3, 1.0)
	hips = Vector3(0.012 * sin(_step), lerpf(0.392, 0.376, k) + 0.012 * cos(_step * 2.0) * k, 0)
	turn = Vector3(0.05 + 0.05 * (_pace - SPEED), 0.13 * sin(_step) * k, 0)
	gaze = Vector3(0, -0.08 * sin(_step) * k, 0.03 * sin(_step))
	for i in 2:
		var side := 1.0 - 2.0 * i
		var c := fposmod(_step / TAU + 0.5 * i, 1.0)
		if c < 0.55:
			# On the floor: moves back as fast as the body moves on, so it does not slide.
			feet[i].z = STRIDE * k * (0.5 - c / 0.55)
			toes[i] = maxf(0.0, c - 0.38) * 3.0 * k
		else:
			var u := (c - 0.55) / 0.45
			feet[i].z = STRIDE * k * (smoothstep(0.0, 1.0, u) - 0.5)
			feet[i].y = 0.055 * sin(u * PI) * k
			toes[i] = lerpf(0.5, -0.3, u) * k
		var swing := cos(c * TAU)
		hands[i] = Vector3(side * 0.185, 0.075 + 0.02 * absf(swing), 0.05 - swing * 0.12 * k)
	if want == "dark":
		hands[1] = Vector3(-0.13, 0.17, 0.2)

func _pose_hop() -> void:
	hips.y = 0.36
	for i in 2:
		feet[i] = Vector3(feet[i].x, 0.05 + 0.03 * i, 0.04 - 0.08 * i)
		hands[i] = Vector3(0.27 - 0.54 * i, 0.34, 0.06)

## Looks around now and then.
func _glance(life: float) -> void:
	gaze.y = 0.45 * sin(life * 0.55) * smoothstep(0.1, 0.6, absf(sin(life * 0.23)))
	gaze.x = 0.06 * sin(life * 0.8)
	hips.x = 0.014 * sin(life * 0.6)

func _pose_type(life: float) -> void:
	var high: float = plan.get("seat", 0.0)
	if high > 0.0:
		hips = Vector3(0, high + 0.085, 0)
		for i in 2: feet[i] = Vector3(0.075 - 0.15 * i, high - 0.17 + 0.012 * sin(life * 1.7 + i), 0.15)
	turn.x = 0.12 if high > 0.0 else 0.2
	var burst := smoothstep(-0.5, -0.2, sin(_t * 0.8 + _own))
	gaze = Vector3(0.17 + 0.05 * sin(_t * 0.9), 0.1 * sin(_t * 0.63), 0.03 * sin(_t * 0.4))
	var keys := to_local(plan.point)
	for i in 2:
		var tap := maxf(0.0, sin(_t * 19.0 + i * 2.2) * sin(_t * 7.3 + i)) * burst
		reach(i, keys + Vector3(0.055 - 0.11 * i + 0.018 * sin(_t * 5.1 + i * 2.0) * burst, 0.034 + 0.03 * tap, -0.015))
	if fmod(_t, 11.0) > 9.0:
		# Thinks about it, hand on the chin.
		hands[1] = Vector3(-0.045, 0.385, 0.175)
		gaze.x = -0.02

## Low things on one knee, high things from a few steps. Returns the height of the steps.
func _pose_fix() -> float:
	var work: Vector3 = plan.point
	var steps := clampf(ceilf((work.y - 1.02) / 0.2) * 0.2, 0.0, 0.8)
	var at := to_local(Vector3(work.x, position.y, work.z))
	at.y = work.y - _lift
	if at.y < 0.55:
		_kneel(0.25)
	else:
		turn.x = 0.1
		if at.y > 0.98: _tiptoe(0.7)
	at.z = minf(at.z, 0.38)
	gaze.x = clampf(hips.y + 0.6 - at.y, -0.5, 0.55) * 0.9 - turn.x * 0.3
	gaze.y = 0.08 * sin(_t * 1.3)
	reach(0, at + Vector3(0.075 + 0.01 * sin(_t * 2.3), 0.02, -0.035))
	reach(1, at + Vector3(-0.055 + 0.022 * sin(_t * 7.0), -0.01 + 0.03 * cos(_t * 7.0), -0.05))
	grip_level = false
	grip_turn = Vector3(-0.3, 0, 0.6 * sin(_t * 7.0))
	if fmod(_t, 8.0) > 6.8:
		hands[1] = Vector3(-0.09, 0.53, 0.18)       # wipes its forehead
		gaze.z = 0.1
	return steps

func _kneel(lean: float) -> void:
	hips = Vector3(0, 0.235, -0.03)
	turn.x = lean
	feet[1] = Vector3(-0.08, 0, 0.12)
	feet[0] = Vector3(0.08, 0.0, -0.23)
	toes[0] = 1.15

func _tiptoe(k: float) -> void:
	for i in 2:
		toes[i] = 0.55 * k
		feet[i].z = 0.02
	hips.y += 0.032 * k

func _pose_look() -> void:
	if want == "dark":
		# Points the torch at things.
		hands[1] = Vector3(-0.1, 0.2, 0.22)
		turn.y = 0.35 * sin(_t * 1.4)
		gaze = Vector3(0.05, 0.25 * sin(_t * 1.4 + 0.4), 0)
		grip_turn = Vector3(0.1 * sin(_t * 0.9), turn.y, 0)
		return
	gaze.x = lerpf(-0.12, 0.3, 0.5 - 0.5 * cos(_t * 1.1))
	gaze.y = 0.14 * sin(_t * 0.7 + _own)
	if fmod(_own, 2.0) < 1.0:
		hands[1] = Vector3(-0.04, 0.375, 0.17)      # hand on the chin, arm across
		hands[0] = Vector3(-0.05, 0.19, 0.15)
	else:
		elbows = Vector3(1.0, 0.0, -0.35)
		for i in 2: hands[i] = Vector3(0.155 - 0.31 * i, 0.06, 0.05)
	gaze.x += 0.16 * sin(_t * 10.0) * smoothstep(2.4, 2.6, _t) * smoothstep(3.7, 3.5, _t)

func _pose_wipe() -> void:
	var at := to_local(plan.point)
	at.z = minf(at.z, 0.4)
	turn = Vector3(0.12, 0.12 * sin(_t * 3.4), 0)
	hips.x = 0.02 * sin(_t * 1.7)
	gaze = Vector3(clampf((hips.y + 0.6 - at.y) * 1.3, -0.4, 0.5), 0.12 * sin(_t * 3.4), 0)
	elbows = Vector3(0.9, -0.2, -0.5)
	reach(1, at + Vector3(-0.03 + 0.11 * sin(_t * 3.4), 0.055 * cos(_t * 3.4), -0.02))
	hands[0] = Vector3(0.155, 0.06, 0.05)

func _pose_stretch() -> void:
	var k := smoothstep(0.0, 0.8, _t) * smoothstep(2.9, 2.2, _t)
	_tiptoe(k)
	turn = Vector3(-0.16 * k, 0, 0.1 * sin(_t * 2.4) * k)
	gaze.x = -0.25 * k
	elbows = Vector3(1.0, 0.1, -0.2)
	for i in 2: hands[i] = hands[i].lerp(Vector3(0.27 - 0.54 * i, 0.575, -0.02), k)

func _pose_coffee(life: float) -> void:
	_glance(life)
	var round := fmod(_t, 4.4)
	var sip := smoothstep(2.0, 2.5, round) * smoothstep(3.9, 3.5, round)
	hands[1] = Vector3(-0.1, 0.24, 0.17).lerp(Vector3(-0.075, 0.455, 0.215), sip)
	hands[0] = Vector3(0.155, 0.06, 0.06)
	elbows = Vector3(0.9, -0.5, -0.4)
	grip_turn.x = -0.65 * sip
	gaze.x = lerpf(gaze.x, -0.12, sip)
	gaze.y *= 1.0 - sip

func _pose_window(life: float) -> void:
	hands[0] = Vector3(0.05, 0.07, -0.13)           # behind its back
	hands[1] = Vector3(-0.05, 0.09, -0.135)
	elbows = Vector3(1.0, 0.0, -0.4)
	turn.x = -0.05
	gaze = Vector3(-0.16 + 0.04 * sin(life * 0.5), 0.3 * sin(life * 0.35), 0.05 * sin(life * 0.3))
	hips.x = 0.018 * sin(life * 0.5)

func _pose_pet() -> void:
	var at := to_local(people.cat_back())
	if at.y < 0.55:
		_kneel(0.62)
		hips.y = 0.215
	else:
		turn.x = 0.32
	at.z = minf(at.z, 0.4)
	reach(1, at + Vector3(-0.02, 0.0, 0.07 * sin(_t * 2.6)))
	hands[0] = Vector3(0.12, 0.06, 0.13)
	gaze = Vector3(0.18, 0, 0.12 * sin(_t * 1.3))

func _pose_sit(life: float, reading: bool) -> void:
	var high: float = plan.seat
	_glance(life)
	hips = Vector3(0, high + 0.085, 0)
	turn.x = -0.04
	for i in 2:
		var side := 1.0 - 2.0 * i
		feet[i] = Vector3(side * 0.07, maxf(high - 0.165, 0.0), 0.17 + 0.045 * sin(life * 2.2 + i * PI))
		toes[i] = 0.15
		hands[i] = Vector3(side * 0.18, 0.0, 0.05)
		if high < 0.4:
			# Low and soft: leans back, feet on the floor, one of them taps along.
			feet[i] = Vector3(side * 0.085, 0.0, 0.27)
			toes[i] = -0.18 * maxf(0.0, sin(life * 5.0)) * (1 - i)
			hands[i] = Vector3(side * 0.2, 0.03, 0.09)
			turn.x = -0.16
	if reading: _both_hands(Vector3(0, 0.2, 0.2))

## Hands on the belly, eyes shut. A click only opens them for a moment.
func _pose_sleep(life: float) -> void:
	if _lie < 0.35: _pose_sit(life, false)
	hands[0] = Vector3(0.07, 0.04, 0.12)
	hands[1] = Vector3(-0.07, 0.02, 0.13)
	if _lie >= 0.35:
		gaze = Vector3(0.1, 0, 0.12)
		turn = Vector3(0.05 + 0.02 * sin(life * 1.3), 0, 0)
	if _greet <= 0.0: _blink = 0.0

## Swings from the edge of the bed onto the pillow, or back before it can walk again.
func _lie_down(down: bool, delta: float) -> void:
	if _lie <= 0.0:
		if not down or _t < 0.7: return
		_edge = position
	_lie = move_toward(_lie, 1.0 if down else 0.0, delta / 0.9)
	var k := smoothstep(0.0, 1.0, _lie)
	var bed: Dictionary = people.bed()
	if bed.is_empty():
		# Somebody carried it away.
		_lie = 0.0
		rotation = Vector3.ZERO
		return
	position = _edge.lerp(bed.lie, k) + Vector3(0, 0.16 * sin(k * PI), 0)
	rotation = Vector3(-PI / 2 * k, lerp_angle(bed.face, bed.turn, k), 0)
	people.tuck_in(k)

func _pose_tablet(life: float) -> void:
	_glance(life)
	gaze.y *= 0.3 if fmod(_t, 6.0) < 4.6 else 1.0
	_both_hands(Vector3(0, 0.235, 0.195))

func _both_hands(at: Vector3) -> void:
	hands[1] = at + Vector3(-0.09, -0.02, 0)
	hands[0] = at + Vector3(0.03 + 0.03 * sin(_t * 1.9), 0.02 + 0.025 * sin(_t * 5.3) * signf(sin(_t * 0.9)), 0.012)
	gaze.x = 0.34
	grip_turn = Vector3(-0.75, 0, 0)

func _pose_groove() -> void:
	var beat := sin(_t * 3.6)
	hips = Vector3(0.028 * beat, STAND - 0.022 + 0.02 * absf(beat), 0)
	sway.z = 0.08 * beat
	turn = Vector3(0.04, 0.22 * beat, -0.08 * beat)
	gaze = Vector3(0.08 * absf(beat), 0, 0.12 * beat)
	for i in 2:
		hands[i] = Vector3(0.17 - 0.34 * i, 0.26 + 0.07 * beat * (1.0 - 2.0 * i), 0.15)

func _pose_cheer() -> void:
	var k := 1.0
	if act == "admire":
		# First a good look, then joy.
		k = smoothstep(1.0, 1.2, _t) * smoothstep(3.0, 2.7, _t)
		gaze.x = 0.12 * sin(_t * 3.0)
	var hop := absf(sin(_t * 5.2)) * k
	hips.y += 0.075 * hop - 0.02 * k
	turn.x = -0.05 * k
	gaze.x -= 0.12 * k
	elbows = elbows.lerp(Vector3(1.0, 0.0, -0.1), k)
	for i in 2:
		feet[i].y = 0.085 * hop
		toes[i] = 0.6 * hop
		hands[i] = hands[i].lerp(Vector3((1.0 - 2.0 * i) * (0.325 + 0.03 * sin(_t * 10.4)), 0.53, 0.04), k)

func _pose_shrug() -> void:
	var shake := smoothstep(1.7, 1.3, _t)
	var up := smoothstep(1.4, 1.8, _t) * (0.85 + 0.15 * sin(_t * 2.0))
	sad = true
	gaze = Vector3(0.1, 0.38 * sin(_t * 7.5) * shake, 0.16 * (1.0 - shake))
	elbows = Vector3(0.7, -0.8, -0.2)
	hands[0] = hands[0].lerp(Vector3(0.29, 0.2, 0.13), up)
	hands[1] = Vector3(-0.13, 0.17, 0.2).lerp(Vector3(-0.27, 0.19, 0.15), up)

# --- Poses for the rest of the day -----------------------------------------------------------------

## On the floor with the laptop, legs stretched out. Where every lab begins.
func _pose_floor(life: float) -> void:
	hips = Vector3(0, 0.075, -0.1)
	turn.x = 0.12
	for i in 2:
		feet[i] = Vector3(0.07 - 0.14 * i, 0.0, 0.17 + 0.012 * sin(life * 1.6 + i * 2.0))
		toes[i] = -0.35
	var burst := smoothstep(-0.5, -0.2, sin(_t * 0.8 + _own))
	hands[1] = Vector3(-0.08, 0.135, 0.165 + 0.006 * sin(_t * 9.0) * burst)
	hands[0] = Vector3(0.065, 0.14 + 0.02 * maxf(0.0, sin(_t * 17.0)) * burst, 0.17)
	gaze = Vector3(0.22 + 0.04 * sin(_t * 0.9), 0.08 * sin(_t * 0.6), 0.03 * sin(_t * 0.4))
	grip_turn = Vector3.ZERO
	if fmod(_t, 9.0) > 7.4:
		hands[0] = Vector3(0.045, 0.385, 0.175)
		gaze.x = -0.05

## Long strokes from the right to the left, then a look at the result.
func _pose_sweep() -> void:
	var rest_now := smoothstep(6.4, 6.8, fmod(_t, 8.0))
	var stroke := sin(_t * 2.7) * (1.0 - rest_now)
	hips = Vector3(0.03 * stroke, STAND - 0.012, 0)
	turn = Vector3(0.17 * (1.0 - rest_now), 0.3 * stroke, 0)
	gaze = Vector3(lerpf(0.26, 0.05, rest_now), 0.12 * stroke, 0)
	feet[0].z = 0.05
	feet[1].z = -0.05
	hands[1] = Vector3(-0.05 + 0.06 * stroke, 0.17, 0.2)
	hands[0] = Vector3(0.03 + 0.05 * stroke, 0.31, 0.15)
	elbows = Vector3(0.9, -0.4, -0.4)
	grip_turn = Vector3(-0.36 * (1.0 - rest_now), 0.1 * stroke, 0.3 * stroke)

## The phone at the ear, the other hand explains. Now and then a nod, and a few small steps on the spot.
func _pose_call(life: float) -> void:
	var talk := smoothstep(-0.2, 0.2, sin(_t * 0.9 + _own))
	hips.x = 0.022 * sin(life * 0.8)
	turn = Vector3(0.03, 0.12 * sin(_t * 0.55), 0)
	gaze = Vector3(-0.02 + 0.13 * maxf(0.0, sin(_t * 5.0)) * (1.0 - talk), 0.22 * sin(_t * 0.5), 0.1)
	hands[1] = Vector3(-0.205, 0.545, 0.075)
	elbows = Vector3(0.8, -0.75, 0.1)
	hands[0] = Vector3(0.155, 0.06, 0.05).lerp(Vector3(0.2 + 0.03 * sin(_t * 3.1), 0.2 + 0.05 * sin(_t * 4.7), 0.17), talk)
	grip_turn = Vector3(0.1, 0, 0.12)

func _pose_eat(life: float) -> void:
	_glance(life)
	var round := fmod(_t, 2.9)
	var bite := smoothstep(0.7, 1.1, round) * smoothstep(1.9, 1.6, round)
	hands[1] = Vector3(-0.1, 0.24, 0.18).lerp(Vector3(-0.065, 0.45, 0.225), bite)
	hands[0] = Vector3(0.155, 0.06, 0.06)
	elbows = Vector3(0.9, -0.5, -0.4)
	gaze.x = lerpf(0.05 + 0.03 * sin(_t * 11.0) * smoothstep(1.9, 2.1, round), 0.06, bite)      # chews
	gaze.y *= 1.0 - bite

## Jumping jacks, then squats, then hands on the knees.
func _pose_workout() -> void:
	if _t < 3.6:
		var open := 0.5 - 0.5 * cos(_t * 8.4)
		hips.y += 0.05 * absf(sin(_t * 8.4))
		elbows = Vector3(1.0, -0.1, -0.1)
		for i in 2:
			var side := 1.0 - 2.0 * i
			feet[i] = Vector3(side * lerpf(0.05, 0.14, open), 0.045 * absf(sin(_t * 8.4)), 0)
			hands[i] = Vector3(side * lerpf(0.2, 0.13, open), lerpf(0.05, 0.59, open), 0.02)
	elif _t < 7.4:
		var low := 0.5 - 0.5 * cos((_t - 3.6) * 3.3)
		hips = Vector3(0, STAND - 0.16 * low, -0.07 * low)
		turn.x = 0.42 * low
		gaze.x = -0.25 * low
		for i in 2:
			feet[i].x = 0.1 - 0.2 * i
			hands[i] = Vector3(0.14 - 0.28 * i, lerpf(0.05, 0.3, low), lerpf(0.04, 0.27, low))
	else:
		hips = Vector3(0, STAND - 0.05, -0.05)
		turn.x = 0.5 + 0.04 * sin(_t * 6.0)
		gaze.x = -0.2
		for i in 2: hands[i] = Vector3(0.09 - 0.18 * i, 0.03, 0.24)

## Back to the rack, arm out, fingers up. The flash comes at three.
func _pose_selfie() -> void:
	var up := smoothstep(0.2, 0.9, _t) * smoothstep(4.6, 4.1, _t)
	elbows = Vector3(0.8, -0.4, -0.2)
	hands[1] = hands[1].lerp(Vector3(-0.17, 0.47, 0.25), up)
	hands[0] = hands[0].lerp(Vector3(0.2, 0.46, 0.12), up)
	turn = Vector3(-0.08 * up, -0.12 * up, 0)
	gaze = Vector3(-0.12, -0.2, 0.14) * up
	grip_turn = Vector3(0.1, PI, 0)
	if _t > 3.0 and not _done:
		_done = true
		people.flash(grip.global_position)

## Takes turns with the other one. Whoever listens nods.
func _pose_chat(life: float) -> void:
	var mine: bool = (fmod(_t, 4.4) < 2.2) == bool(plan.get("opens", false))
	hips.x = 0.018 * sin(life * 0.7)
	elbows = Vector3(0.85, -0.5, -0.3)
	if mine:
		var beat := sin(_t * 3.4)
		turn = Vector3(0.05, 0.08 * beat, 0)
		gaze = Vector3(0.03 * beat, 0.05 * beat, 0.05 * sin(_t * 1.7))
		hands[0] = Vector3(0.18, 0.18 + 0.06 * maxf(0.0, beat), 0.16)
		hands[1] = Vector3(-0.18, 0.18 + 0.06 * maxf(0.0, -beat), 0.16)
	else:
		gaze = Vector3(0.02 + 0.12 * maxf(0.0, sin(_t * 5.6)), 0, 0.07 * sin(_t * 0.9))
		if fmod(_own, 2.0) < 1.0:
			hands[1] = Vector3(-0.04, 0.375, 0.17)
			hands[0] = Vector3(-0.05, 0.19, 0.15)
		else:
			for i in 2: hands[i] = Vector3(0.155 - 0.31 * i, 0.06, 0.05)


# --- Poses for decor -------------------------------------------------------------------------------

func _tool() -> String:
	if act == "drink" and _t < 1.6: return ""
	if act == "eat": return people.snack(_own)
	if act == "relax" and plan.has("of"): return "book" if _own > 5.0 else "tablet"
	return TOOLS.get(act, "")

## Left hand on the stick, right hand on the buttons, whole body in the game.
func _pose_play() -> void:
	if fmod(_t, 10.0) > 9.0:
		_pose_cheer()
		return
	var at := to_local(plan.point)
	var dodge := 0.65 * sin(_t * 2.3) + 0.35 * sin(_t * 4.1)
	hips = Vector3(0.02 * dodge, STAND - 0.015, 0.02)
	turn = Vector3(0.1, 0.06 * dodge, 0.08 * dodge)
	gaze = Vector3(0.05, -0.04 * dodge, -0.06 * dodge)
	reach(0, at + Vector3(0.16 + 0.018 * dodge, 0.05, -0.04))
	reach(1, at + Vector3(-0.1 + 0.035 * sin(_t * 1.9), 0.04 + 0.02 * absf(sin(_t * 13.0)), -0.05))

func _pose_stargaze() -> void:
	var look := smoothstep(0.2, 1.0, _t) * smoothstep(8.6, 8.2, fmod(_t, 9.4))      # Now and then a look with the bare eye.
	turn = Vector3(lerpf(-0.06, 0.36, look), 0, 0.03 * sin(_t * 0.7))
	hips.z = -0.03 * look
	gaze = Vector3(lerpf(-0.35, -0.18, look), 0.12 * sin(_t * 0.4) * (1.0 - look), 0.1 * look)
	var at := to_local(plan.point)
	reach(0, at + Vector3(0.075, 0.03, 0.03))
	hands[1] = Vector3(-0.14, 0.05, 0.12)
	elbows = Vector3(0.8, -0.4, -0.4)

func _pose_water() -> void:
	var at := to_local(plan.point)
	var pour := smoothstep(0.6, 1.1, _t)
	turn = Vector3(0.12, 0.1 * sin(_t * 1.3), 0)
	gaze = Vector3(0.28, 0.08 * sin(_t * 1.3), 0.05)
	reach(1, Vector3(-0.07 + 0.05 * sin(_t * 1.3), clampf(at.y + 0.12, 0.55, 0.85), minf(at.z - 0.16, 0.26)))
	grip_turn = Vector3(0.62 * pour, 0, 0)
	hands[0] = Vector3(0.155, 0.06, 0.05)
	elbows = Vector3(0.9, -0.2, -0.4)

func _pose_feed() -> void:
	var at := to_local(plan.point)
	_tiptoe(0.6)
	turn.x = 0.1
	gaze = Vector3(0.2, 0.1 * sin(_t * 0.9), 0.06)
	var shake := 0.016 * sin(_t * 17.0) if fmod(_t, 2.4) < 1.3 else 0.0
	reach(1, Vector3(-0.05, minf(at.y + 0.1, 0.99), minf(at.z - 0.05, 0.27)) + Vector3(0, shake, shake))
	grip_turn = Vector3(2.0, 0, 0)
	hands[0] = Vector3(0.12, 0.12, 0.17)

## First the door or the buttons, then the drink.
func _pose_drink(life: float) -> void:
	if _t > 1.7:
		_pose_coffee(life)
		return
	var at := to_local(plan.point)
	turn.x = 0.16
	gaze.x = 0.12
	reach(1, Vector3(at.x, at.y, minf(at.z, 0.34)) + Vector3(0, 0.012 * sin(_t * 9.0), 0))

func _pose_read(life: float) -> void:
	hips.x = 0.016 * sin(life * 0.6)
	gaze.y = 0.1 * sin(_t * 0.8)
	_both_hands(Vector3(0, 0.235, 0.2))
	hands[0] = Vector3(0.06, 0.2, 0.2)
	if fmod(_t, 5.0) > 4.4: hands[0] = Vector3(-0.02, 0.29, 0.19)       # turns the page
	hands[1] = Vector3(-0.1, 0.2, 0.2)

func _pose_draw() -> void:
	var think := smoothstep(5.0, 5.4, fmod(_t, 7.5))
	var at := to_local(plan.point) + Vector3(0.12 * sin(_t * 1.1), 0.05 * sin(_t * 2.9) + 0.05 * sin(_t * 0.7), -0.09)
	turn = Vector3(0.14 * (1.0 - think), 0.1, 0)
	gaze = Vector3(lerpf(0.05, -0.05, think), 0.06 * sin(_t * 1.1), 0.12 * think)
	if think > 0.5: hands[1] = Vector3(-0.03, 0.385, 0.18)
	else: reach(1, at)
	hands[0] = Vector3(0.155, 0.06, 0.05)
	elbows = Vector3(0.8, -0.3, -0.4)

func _pose_rally() -> void:
	var table: Node = people.uses.model(plan.of)
	var hit := Vector2.ZERO
	if table and table.rally: hit = table.swing(plan.side)
	# The ball comes to a new place every time. Shuffle there, then swing.
	hips = Vector3(clampf(hit.y * plan.side + 0.22, -0.02, 0.4) * 0.45 - 0.05, STAND - 0.035 + 0.012 * absf(sin(_t * 6.0)), 0)
	turn = Vector3(0.18, 0.3 - 0.55 * hit.x, 0)
	gaze = Vector3(0.12, 0.0, 0)
	for i in 2: feet[i] = Vector3((0.1 - 0.2 * i) + hips.x * 0.8, 0.02 * maxf(0.0, sin(_t * 6.0 + i * PI)), 0.02 - 0.05 * i)
	hands[1] = Vector3(-0.25, 0.17, 0.02).lerp(Vector3(-0.1, 0.27, 0.24), hit.x)
	hands[0] = Vector3(0.21, 0.2, 0.13)
	elbows = Vector3(0.8, -0.6, -0.4)
	grip_turn = Vector3(0.1, 0.35 - 0.6 * hit.x, 0)

func _pose_juggle() -> void:
	var tap := maxf(0.0, sin(_t * TAU / 0.55))
	hips.x = 0.02 * sin(_t * 1.7)
	turn.x = 0.05
	gaze = Vector3(0.2 - 0.12 * tap, -0.12, 0)
	hands[1] = Vector3(-0.09, 0.19 + 0.02 * tap, 0.22)
	hands[0] = Vector3(0.17, 0.13, 0.08)
	grip_turn = Vector3(1.45, 0, 0)
	var table: Node = people.uses.model(plan.get("of", 0))
	if table and _held == "paddle": table.juggle = grip.global_position + global_basis * Vector3(0, 0.03, 0.12)

## Tells the duck everything. Around the middle it usually finds the mistake by itself.
func _pose_explain(life: float) -> void:
	var beat := sin(_t * 2.6)
	hips.x = 0.018 * sin(life * 0.9)
	if fmod(_t, 9.0) > 7.6:
		_pose_cheer()
		if not _done:
			_done = true
			var duck: Node = people.uses.model(plan.of)
			if duck: duck.touch(1.0)
		return
	turn = Vector3(0.08, 0.1 * beat, 0)
	gaze = Vector3(0.05 + 0.1 * maxf(0.0, sin(_t * 5.2)), 0.05 * beat, 0.07 * sin(_t * 1.3))
	elbows = Vector3(0.8, -0.7, -0.2)
	hands[0] = Vector3(0.17, 0.17 + 0.07 * maxf(0.0, beat), 0.17)
	hands[1] = Vector3(-0.17, 0.17 + 0.07 * maxf(0.0, -beat), 0.17)
	if fmod(_t, 9.0) < 1.4: hands[1] = Vector3(-0.04, 0.38, 0.17)

func _pose_toss() -> void:
	var throw := smoothstep(1.0, 1.25, _t)
	hands[1] = Vector3(-0.15, 0.13, 0.02).lerp(Vector3(-0.1, 0.4, 0.24), throw)
	turn.x = lerpf(-0.04, 0.12, throw)
	gaze.x = 0.12
	if _t > 1.2 and not _done:
		_done = true
		var pool: Node = people.uses.model(plan.of)
		if pool: pool.toss(grip.global_position)
	if _t > 1.9:
		# Eyes on the water, hands together, thinking of uptime.
		hands[0] = Vector3(0.03, 0.26, 0.17)
		hands[1] = Vector3(-0.03, 0.26, 0.17)
		gaze.x = 0.24
		elbows = Vector3(0.6, -0.8, -0.2)

## Waves with the free hand, whatever else it is doing.
func _pose_wave() -> void:
	var i := 0 if _held != "" else 1
	var k := smoothstep(0.0, 0.3, _greet) * smoothstep(GREET_SECONDS, GREET_SECONDS - 0.2, _greet)
	elbows = Vector3(1.0, -0.4, -0.2)
	hands[i] = hands[i].lerp(Vector3((1.0 - 2.0 * i) * (0.32 + 0.06 * sin(_greet * 13.0)), 0.505, 0.06), k)
	var toward := clampf(wrapf(people.camera_side() - rotation.y, -PI, PI), -1.1, 1.1)
	gaze = gaze.lerp(Vector3(-0.22, toward, 0.08 * sin(_greet * 4.0)), k)


# --- Things it uses -------------------------------------------------------------------------------

var _held := ""
var _steps: Node3D                ## a small pair of steps for the top of a rack
var _steps_high := 0.0
var _lift := 0.0                  ## how far up it stands

func hold(id: String) -> void:
	if id == _held:
		return
	_held = id
	for n in grip.get_children():
		n.free()
	if id != "":
		var n: Node3D = people.tool(id)
		grip.add_child(n)
		n.scale = Vector3.ONE * 0.2
		n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _climb(high: float, delta: float) -> void:
	if _steps == null:
		if high <= 0.0:
			return
		_steps_high = high
		_steps = people.steps(high)
		_steps.position = position
		_steps.rotation.y = plan.face
		_steps.scale = Vector3(1, 0.05, 1)
	var up := absf(high - _steps_high) < 0.01
	_steps.scale.y = move_toward(_steps.scale.y, 1.0 if up or _lift > 0.05 else 0.05, delta * 5.0)
	if not up or _steps.scale.y >= 1.0: _lift = move_toward(_lift, _steps_high if up else 0.0, delta * 1.8)
	position.y = _lift
	if not up and _lift <= 0.0: _drop_steps()

func _get_up() -> void:
	if _lie <= 0.0: return
	_lie = 0.0
	position = _edge
	rotation.x = 0.0
	people.tuck_in(0.0)

func _drop_steps() -> void:
	if _steps: _steps.queue_free()
	_steps = null
	_lift = 0.0

## New clothes, or the same ones in new light.
func wear(kit: Kit, look: Dictionary) -> void:
	dress(kit, look)
	var id := _held
	hold("")
	hold(id)
	_drop_steps()

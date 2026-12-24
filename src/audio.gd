extends Node
## All sound: music, effects and the hum of the lab. Levels are in data/audio.json, and
## tools/make_audio.py makes the files.
##
## It never asks the rules or the interface to do anything. It compares the lab with how it looked
## a frame ago and plays what fits, so new ways to buy or place things make sound by themselves.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")

const FOLDER := "res://assets/audio/"
const BUSES := {"music": "Music", "effects": "Effects", "ambience": "Ambience"}
const VOICES := 8            ## effects that can sound at the same time

signal played(id: String)    ## for tests

var sim: Sim
var hud: Node                ## src/ui/hud.gd

var _mix: Dictionary
var _sounds := {}            ## id -> list of AudioStreams, one of them is played
var _last := {}              ## id -> the one that was played last
var _voices := []
var _next_voice := 0
var _ready_at := {}          ## id -> earliest time it may play again
var _music := []             ## streams
var _decks := []             ## two players, so one can fade out while the other fades in
var _track := -1             ## place in _order
var _order := []             ## all tracks, shuffled anew after every round
var _track_left := 0.0
var _hum: AudioStreamPlayer
var _hum_level := 0.0
var _rain: AudioStreamPlayer
var _outside := {}           ## what is heard from outside: file -> player, see _step_outside()
var _horn_left := 0.0        ## seconds until the next car horn
var raining := false         ## set by main.gd from the current mood

var _seen := {}              ## the lab as of the last look
var _events := {}            ## ids asked for by signals since the last frame
var _loud := {}              ## problems the player heard about
var _changed := false
var _click := false
var _played := false
var _tab_open := false
var _daily_ready := 0


func _ready() -> void:
	_mix = Content.table("audio")
	_horn_left = randf_range(_mix.horn_seconds[0], _mix.horn_seconds[1])
	for channel in BUSES:
		if AudioServer.get_bus_index(BUSES[channel]) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, BUSES[channel])
	if AudioServer.get_bus_effect_count(0) == 0:
		# Several effects at once must never crackle.
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for id in _mix.sounds:
		var files: Array = _mix.sounds[id].get("files", [id]).map(func(f): return _load(f + ".wav")).filter(func(s): return s != null)
		if not files.is_empty(): _sounds[id] = files
	for i in VOICES:
		_voices.append(_player("Effects"))
	for file in _mix.music:
		var m := _load(file + ".ogg")
		if m:
			m.loop = true
			_music.append(m)
	_decks = [_player("Music"), _player("Music")]
	_hum = _player("Ambience")
	_hum.stream = _load(_mix.ambience.file + ".ogg")
	if _hum.stream:
		_hum.stream.loop = true
		_hum.volume_linear = 0.0
		_hum.play()
	_rain = _player("Ambience")
	_rain.stream = _load("rain.ogg")
	if _rain.stream:
		_rain.stream.loop = true
		_rain.volume_linear = 0.0
	for place in _mix.outside.values():
		for file in place.values():
			if _outside.has(file): continue
			var stream := _load(file + ".ogg")
			if stream == null: continue
			stream.loop = true
			_outside[file] = _player("Ambience")
			_outside[file].stream = stream
			_outside[file].volume_linear = 0.0
	UiKit.on_press = _on_press
	UiKit.on_hover = hover

func _exit_tree() -> void:
	silence()

func silence() -> void:
	set_process(false)
	for p in _voices + _decks + [_hum, _rain] + _outside.values():
		p.stop()

## A sound that is missing is skipped, so the game runs without the audio folder.
func _load(file: String) -> AudioStream:
	return load(FOLDER + file) if ResourceLoader.exists(FOLDER + file) else null

func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p

## Follow a new game. The old one goes silent.
func attach(p_sim: Sim, p_hud: Node) -> void:
	if sim:
		sim.layout_changed.disconnect(_on_change)
		sim.economy_changed.disconnect(_on_change)
		sim.message.disconnect(_on_message)
		sim.incident_started.disconnect(_on_problem)
		sim.incident_ended.disconnect(_on_fixed)
		sim.achievement_unlocked.disconnect(_on_achievement)
		sim.goal_completed.disconnect(_on_goal)
		sim.story_event.disconnect(_on_story)
	sim = p_sim
	hud = p_hud
	sim.layout_changed.connect(_on_change)
	sim.economy_changed.connect(_on_change)
	sim.message.connect(_on_message)
	sim.incident_started.connect(_on_problem)
	sim.incident_ended.connect(_on_fixed)
	sim.achievement_unlocked.connect(_on_achievement)
	sim.goal_completed.connect(_on_goal)
	sim.story_event.connect(_on_story)
	_events.clear()
	_loud.clear()
	_tab_open = false
	_seen = _look()


# --- Playing --------------------------------------------------------------------------------------

func play(id: String, extra_db := 0.0) -> void:
	if not _sounds.has(id):
		return
	var m: Dictionary = _mix.sounds[id]
	var now := Time.get_ticks_msec()
	if now < _ready_at.get(id, 0):
		return
	_ready_at[id] = now + int(m.gap * 1000.0)
	_played = _played or id != "ui_hover"     # Nobody would miss a click for it.
	# Take the next free player. If all are busy, the oldest sound makes way.
	for i in VOICES:
		if not _voices[_next_voice].playing:
			break
		_next_voice = (_next_voice + 1) % VOICES
	var p: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	var choice: Array = _sounds[id].filter(func(s): return s != _last.get(id)) if _sounds[id].size() > 1 else _sounds[id]
	_last[id] = choice.pick_random()
	p.stream = _last[id]
	p.bus = m.get("bus", "Effects")
	p.volume_db = m.db + extra_db
	p.pitch_scale = 1.0 + randf_range(-m.pitch, m.pitch)
	p.play()
	played.emit(id)

## The mouse came to something that can be clicked.
func hover() -> void:
	play("ui_hover")

## Lets a long sound that is still playing fade away.
func fade(id: String, seconds := 0.35) -> void:
	for p in _voices:
		if p.playing and _sounds.get(id, []).has(p.stream):
			var t := create_tween()
			t.tween_property(p, "volume_db", -50.0, seconds)
			t.tween_callback(p.stop)

func _step_rain(delta: float) -> void:
	if _rain.stream == null:
		return
	if raining and not _rain.playing:
		_rain.play()
	_rain.volume_linear = move_toward(_rain.volume_linear, 1.0 if raining else 0.0, delta * 0.7)
	if not raining and _rain.playing and _rain.volume_linear <= 0.0:
		_rain.stop()

## Birds, crickets, traffic or wind, depending on the place, the hour and the season. Rain drowns most of it.
func _step_outside(delta: float) -> void:
	var place: Dictionary = _mix.outside.get(sim.room_data().id, {})
	var night: float = hud.world.daylight.night if hud.world.daylight else 0.0
	var want := {}
	if place.has("winter") and sim.season().id == "winter": want[place.winter] = 1.0
	elif not place.is_empty():
		want[place.day] = 1.0 - night
		want[place.night] = want.get(place.night, 0.0) + night
	for file in _outside:
		var p: AudioStreamPlayer = _outside[file]
		var level: float = want.get(file, 0.0) * (0.3 if raining else 1.0)
		if level > 0.0 and not p.playing: p.play(randf() * p.stream.get_length())
		p.volume_linear = move_toward(p.volume_linear, level, delta * 0.35)
		if p.playing and p.volume_linear <= 0.0: p.stop()

## value: 0 to 1, as shown on the slider. Squared, because ears do not hear in straight lines.
func set_volume(channel: String, value: float) -> void:
	var bus := AudioServer.get_bus_index(BUSES[channel])
	value = clampf(value, 0.0, 1.0)
	AudioServer.set_bus_mute(bus, value <= 0.0)
	AudioServer.set_bus_volume_linear(bus, value * value)

func _process(delta: float) -> void:
	_step_music(delta)
	_step_rain(delta)
	if sim == null:
		return
	_step_outside(delta)
	# About every ten minutes somebody outside is in a hurry.
	if hud.is_visible_in_tree():
		_horn_left -= delta
		if _horn_left <= 0.0:
			_horn_left = randf_range(_mix.horn_seconds[0], _mix.horn_seconds[1])
			play("horn")
	if _changed or not _events.is_empty() or sim.day() != _seen.day:
		_changed = false
		_react()
	if hud.tab_open() != _tab_open:
		_tab_open = not _tab_open
		if _tab_open and not _played:
			play("ui_open")
	# A click is only heard when the button did not cause a sound of its own.
	if _click and not _played:
		play("ui_click")
	_click = false
	_played = false
	_hum_level = lerpf(_hum_level, _seen.hum, 1.0 - exp(-delta * 1.5))
	_hum.volume_linear = _hum_level

func _step_music(delta: float) -> void:
	if _music.is_empty():
		return
	_track_left -= delta
	if _track_left > 0.0:
		return
	_track += 1
	if _track >= _order.size():
		# A new round, which does not begin with the track that just played.
		var before: Variant = _order[-1] if not _order.is_empty() else null
		_order = range(_music.size())
		_order.shuffle()
		if _order.size() > 1 and _order[0] == before: _order.push_back(_order.pop_front())
		_track = 0
	var stream: AudioStream = _music[_order[_track]]
	_track_left = stream.get_length() * _mix.passes
	_decks.reverse()
	var fresh: AudioStreamPlayer = _decks[0]
	var old: AudioStreamPlayer = _decks[1]
	fresh.stream = stream
	fresh.volume_linear = 0.0
	fresh.play()
	# These curves keep the sum equally loud during the fade.
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	t.tween_property(fresh, "volume_linear", 1.0, _mix.crossfade).set_ease(Tween.EASE_OUT)
	if old.playing:
		t.tween_property(old, "volume_linear", 0.0, _mix.crossfade).set_ease(Tween.EASE_IN)
		t.chain().tween_callback(old.stop)


# --- What happened --------------------------------------------------------------------------------

func _on_press() -> void: _click = true
func _on_change() -> void: _changed = true
## What the team handles alone makes no sound, neither at the start nor at the end.
func _on_problem(incident: Dictionary) -> void:
	if sim.team_copes(): return
	_events.problem = true
	_loud[incident.uid] = true

func _on_fixed(incident: Dictionary) -> void:
	if _loud.erase(incident.uid): _events.fixed = true

func _on_achievement(_achievement: Dictionary) -> void: _events.achievement = true
func _on_goal(_goal: Dictionary) -> void: _events.goal = true
func _on_story(_id: String) -> void: _events.story = true

func _on_message(_text: String, kind: String) -> void:
	if kind == "bad":
		_events.error = true

func _look() -> Dictionary:
	var owned := sim.devices.size() + sim.furniture.size()
	for type in sim.inventory:
		owned += int(sim.inventory[type])
	var levels := 0
	for path in sim.path_xp:
		levels += sim.path_level(path)
	return {
		"day": sim.day(), "room": sim.room, "owned": owned, "levels": levels, "down": sim.lab_down(), "hum": _hum_for(sim.heat()),
		"extras": sim.upgrades.size() + sim.surfaces.size(), "internet": sim.internet, "devices": sim.devices.size(),
		"spots": sim.furniture.map(func(f): return [f.uid, f.x, f.y, f.rot]) + [str(sim.painted)],
		"signed": sim.stats.leases_signed, "gigs": sim.stats.gigs_done,
	}

## How loud the lab is, from the power its running hardware draws. Ten times the hardware is one step louder.
func _hum_for(watts: float) -> float:
	var a: Dictionary = _mix.ambience
	if watts <= 0.0:
		return 0.0
	var amount := clampf(inverse_lerp(log(a.quiet_watts), log(a.loud_watts), log(watts)), 0.0, 1.0)
	return db_to_linear(lerpf(a.quiet_db, a.loud_db, amount))

func _react() -> void:
	var was := _seen
	var now := _look()
	_seen = now
	var e := _events
	_events = {}
	if now.down and not was.down:
		e.power_down = true
		e.erase("problem")
	elif was.down and not now.down:
		e.power_up = true
		e.erase("fixed")
	if now.levels > was.levels: e.level_up = true
	if now.signed > was.signed: e.lease_signed = true
	if now.gigs > was.gigs: e.cash = true
	if now.room != was.room: e.room_move = true
	elif now.owned > was.owned or now.extras > was.extras or now.internet != was.internet: e.buy = true
	elif now.owned < was.owned: e.sell = true
	elif now.spots != was.spots: e.place_furniture = true
	elif now.devices != was.devices: e.place_device = true
	if e.has("achievement"):
		e.erase("goal")      # one fanfare at a time
	for id in e:
		play(id)
	if now.day != was.day and e.is_empty() and sim.history.size() > 0 and sim.history[-1] > 0.0 and Time.get_ticks_msec() >= _daily_ready:
		_daily_ready = Time.get_ticks_msec() + int(_mix.daily_cash.every * 1000.0)
		play("cash", _mix.daily_cash.db)

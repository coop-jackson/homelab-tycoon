extends Control
## Playing with a gamepad. The left stick moves a pointer through the room, and in panels a frame jumps from button to
## button. Nothing of it shows before a gamepad is used, and it goes away when the mouse moves or a key is pressed.
## Which button does what is listed in docs/DESIGN.md. Everything that can be seen is in pad_view.gd.

const PadView := preload("res://src/ui/pad_view.gd")
const UiKit := preload("res://src/ui/ui_kit.gd")
const MapView := preload("res://src/ui/map_view.gd")
const Content := preload("res://src/core/content.gd")

const DEAD := 0.2                  ## how far a stick rests from its middle without meaning anything
const FULL := 0.95                 ## from here on a stick counts as pushed all the way
const WAKE := 0.5                  ## a worn stick must not hide the mouse, so waking up takes a real push
const SPEED := 1050.0              ## of the pointer, in interface pixels per second
const FIRST_WAIT := 0.34           ## seconds until a held direction repeats
const NEXT_WAIT := 0.095
const SHAKE := 6.0                 ## pixels the mouse may tremble without taking over
const CARD_REST := 450             ## a card can pop up under a thumb, so it takes no press at first, in ms
const CLOSE := "Close"             ## tooltips of two buttons that B and Y press from anywhere
const SHEET := "What is inside"
const DIRS := {JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN, JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT}

var host: Node                     ## main.gd
var on := false                    ## a gamepad is in use right now
var where := ""                    ## the screen that listens: room, place, panel:shop:racks, menu:main, map, card ...
var ui := false                    ## true: the frame on a button is in use. false: the pointer in the room
var spot := {}                     ## the button with the frame: {node, rect, name, place, site}
var at := Vector2.ZERO             ## the pointer in the room, in interface pixels
var view: PadView

var _awake := true                 ## the window has the focus
var _seen := false                 ## a gamepad was used since the start
var _pad := 0                      ## the one used last, it gets the vibration
var _axes := {}                    ## gamepad -> axis -> value. Two of them never mix, the stronger one counts
var _held := {}                    ## buttons that are down
var _mouse := Vector2.ZERO         ## where the mouse was left
var _parking := false
var _world: Node = null
var _memory := {}                  ## screen -> the button that had the frame there
var _lost := {}                    ## the button that vanished because its panel was built again
var _rest := 0                     ## frames until a new panel has found its layout
var _since := 0                    ## when this screen opened
var _queued := false               ## A was pressed while the panel was being built
var _turn := Vector2i.ZERO         ## the direction that is held
var _wait := 0.0
var _pulled := {}                  ## triggers that are down
var _slid: Slider = null
var _pressed: Variant = null       ## the button that A holds down
var _anchor: Variant = null        ## the point in the room under the pointer, while nobody moves it
var _hit: Variant = null           ## the button under the free pointer
var _behind := false               ## the free pointer is over a panel
var _fed := []                     ## what the room was last told about the pointer
var _lifted := {}                  ## a machine that was taken out of its place to move it
var _last_tab := "shop"
var _clock := 0.0
var _scroll_tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	view = PadView.new()
	view.pad = self
	add_child(view)
	Input.joy_connection_changed.connect(_on_plug)
	host.audio.played.connect(func(id: String): if id in ["place_device", "place_furniture"]: tick())

## True when the settings should show something about gamepads.
func known() -> bool:
	return _seen or not Input.get_connected_joypads().is_empty()

## A soft tap in the hand.
func tick() -> void:
	if on and host.settings.get("rumble", true): Input.start_joy_vibration(_pad, 0.3, 0.0, 0.05)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_awake = false
		_let_go()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_awake = true

## Forgets everything that is held, for example when the window loses the focus.
func _let_go() -> void:
	_axes.clear()
	_held.clear()
	_pulled.clear()
	_turn = Vector2i.ZERO
	_release()

func _on_plug(device: int, connected: bool) -> void:
	if connected: return
	_axes.erase(device)
	if not on or device != _pad: return
	_let_go()
	_sleep()
	if host.playing and where != "show": host.show_menu()      # The battery is empty. The lab waits.


# --- Waking up and going away ---------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _parking: return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
		if _awake: _read(event)
	elif on and event is InputEventMouse:
		if event is InputEventMouseMotion and event.position.distance_to(_mouse) < SHAKE:
			get_viewport().set_input_as_handled()
			_park.call_deferred()
		else: _sleep()
	elif on and event is InputEventKey and event.pressed and not event.echo:
		_sleep()

func _wake(device: int) -> void:
	_pad = device
	_seen = true
	host._still = 0.0
	if on: return
	on = true
	visible = true
	where = ""
	view.ring = Rect2()
	_mouse = get_viewport().get_mouse_position()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_park()
	if at == Vector2.ZERO: at = size * 0.5
	_turn = _stick_way()       # The first push only shows where the frame is.
	_wait = FIRST_WAIT
	_notice()

func _sleep() -> void:
	_remember()
	_release()
	on = false
	visible = false
	view.dress_bar()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## The mouse waits outside of the window, so that nothing lights up under it.
func _park() -> void:
	if not on: return
	_parking = true
	var e := InputEventMouseMotion.new()
	e.position = Vector2(-50, -50)
	e.global_position = e.position
	get_viewport().push_input(e, true)
	_parking = false


# --- Reading the gamepad --------------------------------------------------------------------------

func _read(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		if not _axes.has(event.device): _axes[event.device] = {}
		_axes[event.device][event.axis] = event.axis_value
		if absf(event.axis_value) > (DEAD if on else WAKE): _wake(event.device)
	elif event.pressed:
		var fresh := not on
		_wake(event.device)
		_held[event.button_index] = true
		_down(event.button_index, fresh)
	else:
		_held.erase(event.button_index)
		if event.button_index == JOY_BUTTON_A: _release()

func _axis(id: int) -> float:
	var best := 0.0
	for device in _axes:
		var v: float = _axes[device].get(id, 0.0)
		if absf(v) > absf(best): best = v
	return best

## A stick without its dead middle. Small pushes are extra fine.
func _stick(x_axis: int) -> Vector2:
	var raw := Vector2(_axis(x_axis), _axis(x_axis + 1))
	var far := raw.length()
	if far < DEAD: return Vector2.ZERO
	return raw / far * pow(clampf((far - DEAD) / (FULL - DEAD), 0.0, 1.0), 1.6)

func _trigger(axis: int) -> float:
	return clampf((_axis(axis) - 0.1) / 0.85, 0.0, 1.0)

## The left stick as one of four directions, for lists.
func _stick_way() -> Vector2i:
	var raw := Vector2(_axis(JOY_AXIS_LEFT_X), _axis(JOY_AXIS_LEFT_Y))
	if raw.length() < (0.6 if _turn == Vector2i.ZERO else 0.45): return Vector2i.ZERO
	return Vector2i(int(signf(raw.x)), 0) if absf(raw.x) > absf(raw.y) else Vector2i(0, int(signf(raw.y)))

## fresh: this press woke the gamepad up. Then it only shows the frame, and the next one counts.
func _down(b: int, fresh: bool) -> void:
	_notice()
	if where == "show":
		if b in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]: host.moving.key(KEY_SPACE)
		return
	if DIRS.has(b):
		_turn = DIRS[b]
		_wait = FIRST_WAIT
		if not (fresh and ui): _step(DIRS[b])
		return
	match b:
		JOY_BUTTON_A: if not (fresh and ui): _act()
		JOY_BUTTON_B: _back()
		JOY_BUTTON_X: _put_away()
		JOY_BUTTON_Y: _grab()
		JOY_BUTTON_LEFT_SHOULDER: _shoulder(-1)
		JOY_BUTTON_RIGHT_SHOULDER: _shoulder(1)
		JOY_BUTTON_START:
			if in_lab(): host.show_menu()
			elif where != "card": _key(KEY_ESCAPE)
		JOY_BUTTON_BACK:
			if where.begins_with("map"): host.moving.close_map()
			elif in_lab(): _key(KEY_M)
		JOY_BUTTON_LEFT_STICK: if in_lab(): _key(KEY_SPACE)
		JOY_BUTTON_RIGHT_STICK: if in_lab(): host.world.focus_selection()

## The room is on screen and nothing covers it.
func in_lab() -> bool:
	return where in ["room", "place"] or where.begins_with("panel")

## Some buttons do exactly what a key does.
func _key(code: Key, to: Node = null) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	if to: to._unhandled_input(e)
	else: host._unhandled_key_input(e)


# --- Which screen listens -------------------------------------------------------------------------

func _screen() -> String:
	var hud: Control = host.hud
	var moving: Control = host.moving
	if host.menu.visible: return "menu:%s:%s" % ["title" if host.menu.is_title else "pause", host.menu.page]
	if moving.ride != null or moving.welcome != null: return "show"
	if moving.map != null: return "map:world" if is_instance_valid(moving.map._worlds) else "map"
	if not host.playing: return ""
	if hud.card.is_open(): return "card"
	if host.world.mode != "": return "place"
	if hud.visible and hud.tab_open(): return "panel:%s:%s" % [hud._open_tab, _filter()]
	return "room"

## Notices a new screen, and a panel that was built again with new buttons.
func _notice() -> void:
	if _world != host.world:
		_world = host.world
		_memory.clear()
		_lifted = {}
		_anchor = null
		_world.placement_changed.connect(_on_placement)
	var now := _screen()
	if now != where: _enter(now)
	elif ui and _rest == 0 and not spot.is_empty() and not _alive(spot): _lose()

func _enter(now: String) -> void:
	_remember()
	if now.begins_with("menu") and not where.begins_with("menu"):
		for id in _memory.keys(): if id.begins_with("menu"): _memory.erase(id)
	where = now
	ui = not (where in ["", "room", "place", "show"] or where.begins_with("panel:inspect"))
	_leave_spot()
	_lost = {}
	_queued = false
	_rest = 3
	_since = Time.get_ticks_msec()
	_wait = FIRST_WAIT
	_fed = []
	view.refresh()
	if where.begins_with("panel") and host.hud._dock_buttons.has(host.hud._open_tab): _last_tab = host.hud._open_tab
	if where == "place": _anchor = _start_spot()

func _lose() -> void:
	_lost = spot
	spot = {}
	_rest = 2

func _remember() -> void:
	if not spot.is_empty() and (where.begins_with("menu") or where.begins_with("panel")): _memory[where] = spot

## The new panel has its layout now. Puts the frame back where it was, or on the first useful button.
func _settle() -> void:
	var list := targets()
	var before := _lost
	var best := {}
	if not before.is_empty(): best = _nearest(list, before)
	elif _memory.has(where): best = _nearest(list, _memory[where])
	if best.is_empty(): best = _first(list)
	_lost = {}
	# What was fixed or signed is gone. In the room that means back to the pointer.
	if where == "room" and not before.is_empty() and (best.is_empty() or best.name != before.name):
		ui = false
		_queued = false
		return
	if not best.is_empty(): _go(best)
	if _queued and not best.is_empty() and (before.is_empty() or best.name == before.name): _press(best)
	_queued = false


# --- Buttons that can have the frame --------------------------------------------------------------

func _roots() -> Array:
	var hud: Control = host.hud
	if where.begins_with("menu"): return [host.menu]
	if where == "map:world": return [host.moving.map._worlds]
	if where == "map": return [host.moving.map]
	if where == "card": return [hud.card]
	if where.begins_with("panel"): return [hud._drawer, hud._toasts, hud._alerts]
	return [hud] if hud.visible else []

## Everything that can be pressed on this screen, from top to bottom. What has a button of its own is left out.
func targets() -> Array:
	var out := []
	for root in _roots(): _collect(root, out)
	return out.filter(func(t): return t.tip != CLOSE and t.tip != SHEET)

func _collect(n: Node, out: Array) -> void:
	for c in n.get_children():
		if not c is Control or not c.visible or c.is_queued_for_deletion(): continue
		if c == host.hud._camera_box or (c == host.hud._drawer and not host.hud.tab_open()): continue
		if c is MapView:
			for id in Content.sites(): out.append(_target(c, id))
		elif _usable(c): out.append(_target(c))
		_collect(c, out)

func _usable(c: Control) -> bool:
	if c.mouse_filter == MOUSE_FILTER_IGNORE: return false
	if c is BaseButton or c is Slider or c is LineEdit: return true
	return c.gui_input.has_connections() and c.mouse_default_cursor_shape != CURSOR_DRAG

func _target(c: Control, site := "") -> Dictionary:
	var r := _rect_of(c, site)
	return {"node": c, "site": site, "rect": r, "name": site if site != "" else _name(c), "place": r.get_center() + Vector2(0, _scrolled(c)), "tip": c.tooltip_text if c is Button else ""}

## What a button is called, to find it again after its panel was built anew.
func _name(c: Control) -> String:
	if c is Slider: return c.name
	if not c is Button: return c.get_class()
	if c.text != "": return c.text
	if c.icon: return c.icon.resource_path
	var words := c.find_children("*", "Label", true, false)
	return c.tooltip_text if words.is_empty() else words[0].text

func _alive(t: Dictionary) -> bool:
	return not t.is_empty() and is_instance_valid(t.node) and not t.node.is_queued_for_deletion() and t.node.is_visible_in_tree() and t.node.mouse_filter != MOUSE_FILTER_IGNORE

func _rect(t: Dictionary) -> Rect2:
	return _rect_of(t.node, t.site)

## The place of a button, or of a city on the world map.
func _rect_of(c: Control, site: String) -> Rect2:
	if site == "": return c.get_global_rect()
	return Rect2(c.global_position + c._at(MapView.Geo.site_spot(Content.sites()[site])), Vector2.ZERO).grow(9.0)

func _list_of(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p is Control:
		if p is ScrollContainer: return p
		p = p.get_parent()
	return null

func _scrolled(c: Control) -> float:
	var list := _list_of(c)
	return float(list.scroll_vertical) if list else 0.0

func _nearest(list: Array, to: Dictionary) -> Dictionary:
	var best := {}
	var least := INF
	for t in list:
		var far: float = t.place.distance_to(to.place) + (0.0 if t.name == to.name else 200.0)
		if far < least:
			least = far
			best = t
	return best

## Where the frame starts on a new screen: what the guide points at, or the first button that does something.
func _first(list: Array) -> Dictionary:
	var open := list.filter(func(t): return not t.node is LineEdit and not (t.node is BaseButton and t.node.disabled))
	if where == "map": return _first_on_map(open)
	if where.begins_with("panel"):
		var next: Variant = host.hud.guide.next() if host.hud.guide.on() else null
		var marks: Dictionary = host.hud._drawer.marks
		var tabs := marks.keys().filter(func(id): return id.begins_with("filter:") or id.begins_with("decor:")).map(func(id): return marks[id])
		for t in open: if next is Control and t.node == next: return t
		for t in open: if not tabs.has(t.node) and host.hud._drawer.is_ancestor_of(t.node): return t
		return {}
	return open[0] if not open.is_empty() else {}

## On the map: the button of the open card, or the pin of the place that comes next.
func _first_on_map(open: Array) -> Dictionary:
	var map: Control = host.moving.map
	var id: String = map.picked if map.picked != "" else map.suggested()
	for t in open: if is_instance_valid(map._card) and map._card.is_ancestor_of(t.node): return t
	for t in open: if t.node == map._pins[id]: return t
	return open[0] if not open.is_empty() else {}

func _leave_spot() -> void:
	if _alive(spot): spot.node.mouse_exited.emit()
	spot = {}

func _go(t: Dictionary) -> void:
	_leave_spot()
	spot = t
	spot.node.mouse_entered.emit()
	if t.site != "": t.node._over = t.site
	if not view.ring.has_area(): view.ring = t.rect.grow(12.0)
	_show_in_list(t.node)

## False when the player scrolled on and the button is out of sight. Then A brings it back first.
func _in_view(c: Control) -> bool:
	var list := _list_of(c)
	return list == null or list.get_global_rect().has_point(c.get_global_rect().get_center())

## Scrolls until the whole card of a button can be seen.
func _show_in_list(c: Control) -> void:
	var list := _list_of(c)
	if list == null: return
	var part := c
	while part.get_parent() != list and part.get_parent().size.y < list.size.y * 0.8: part = part.get_parent()
	var top := part.global_position.y - list.global_position.y
	var past := top + part.size.y - list.size.y
	if top < 0.0: _scroll(list, top - 8.0)
	elif past > 0.0: _scroll(list, minf(past + 8.0, top))

func _scroll(list: ScrollContainer, by: float) -> void:
	if _scroll_tween: _scroll_tween.kill()
	_scroll_tween = create_tween()
	_scroll_tween.tween_property(list, "scroll_vertical", int(list.scroll_vertical + by), 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


# --- Moving the frame -----------------------------------------------------------------------------

func _step(way: Vector2i) -> void:
	if where == "place": _nudge(way)
	elif ui: _step_frame(way)
	elif where == "room" and way.y != 0: host.set_speed(clampi(host.speed - way.y, 0, 3))
	elif where != "": _step_in(way)

## From the pointer to the buttons around the room. Problems come first.
func _step_in(way: Vector2i) -> void:
	var list := targets()
	var best := {}
	if where == "room":
		var urgent := list.filter(func(t): return host.hud._alerts.is_ancestor_of(t.node) and not t.node.disabled)
		# LB and RB open the main buttons, and nobody wants to land on the x of the goal by accident.
		var skip: Array = host.hud._dock_buttons.values().map(func(d): return d.button) + [host.hud._goal_quiet]
		list = list.filter(func(t): return not skip.has(t.node))
		best = urgent[0] if not urgent.is_empty() else _next(Rect2(at, Vector2.ZERO), way, list)
	else: best = _first(list)
	if best.is_empty(): return
	ui = true
	view.ring = Rect2(at, Vector2.ZERO).grow(10.0)
	_go(best)

func _step_frame(way: Vector2i) -> void:
	if _rest > 0: return
	if not spot.is_empty() and spot.node is Slider and way.x != 0:
		_slid = spot.node
		_slid.value += way.x * 0.05
		return
	if not spot.is_empty() and spot.node is LineEdit: spot.node.release_focus()
	var list := targets()
	var here := _rect(spot) if _alive(spot) else Rect2(Vector2(size.x * 0.5, 0), Vector2.ZERO)
	var best := _next(here, way, list)
	if way.y != 0 and _scroll_on(way.y, best): return
	# In menus the last button leads back to the first one.
	if best.is_empty() and way.y != 0 and (where.begins_with("menu") or where == "card"):
		best = _next(Rect2(here.get_center().x, -20.0 if way.y > 0 else size.y + 20.0, 0, 0), way, list)
	if not best.is_empty(): _go(best)

## Text without buttons is read by scrolling. Returns true when there was something to scroll to.
func _scroll_on(way: int, next: Dictionary) -> bool:
	var list := _long_list()
	if list == null: return false
	var bar := list.get_v_scroll_bar()
	var rest: float = list.scroll_vertical if way < 0 else bar.max_value - bar.page - list.scroll_vertical
	if rest < 4.0: return false
	if not next.is_empty():
		if not list.is_ancestor_of(next.node): return false
		var far: float = next.rect.get_center().y - list.get_global_rect().get_center().y
		if absf(far) < list.size.y: return false
	_scroll(list, way * minf(rest, list.size.y * 0.45))
	return true

## The list around the frame, or any other that is longer than its window.
func _long_list() -> ScrollContainer:
	var lists := []
	if _alive(spot): lists.append(_list_of(spot.node))
	for root in _roots(): lists.append_array(root.find_children("*", "ScrollContainer", true, false))
	for list in lists:
		if list and list.is_visible_in_tree() and list.get_v_scroll_bar().max_value > list.get_v_scroll_bar().page + 4.0: return list
	return null

## The closest button in a direction. What lies straight ahead wins over what is nearer but off to the side.
func _next(from: Rect2, way: Vector2i, list: Array) -> Dictionary:
	var best := {}
	var least := INF
	var axis := 0 if way.x != 0 else 1
	var strict := axis == 0 and (where.begins_with("panel") or where.begins_with("menu"))
	for t in list:
		if not spot.is_empty() and t.node == spot.node and t.site == spot.site: continue
		var r: Rect2 = t.rect
		var off: Vector2 = (r.get_center() - from.get_center()) * Vector2(way)
		if off[axis] <= 3.0: continue
		var gap := maxf(0.0, r.position[axis] - from.end[axis] if way[axis] > 0 else from.position[axis] - r.end[axis])
		var side := maxf(0.0, maxf(r.position[1 - axis] - from.end[1 - axis], from.position[1 - axis] - r.end[1 - axis]))
		if strict and side > 14.0 and host.hud._drawer.is_ancestor_of(t.node) == host.hud._drawer.is_ancestor_of(spot.get("node", self)): continue
		if side > off[axis] * 3.0: continue
		var score := gap + side * 2.5 + absf((r.get_center() - from.get_center())[1 - axis]) * 0.3
		if t.get("name", "").ends_with("minus.svg"): score += 60.0     # A quick press should launch something, not shut it down.
		if score < least:
			least = score
			best = t
	return best


# --- Pressing -------------------------------------------------------------------------------------

func _act() -> void:
	if where == "card" and Time.get_ticks_msec() - _since < CARD_REST: return
	if ui:
		if _rest > 0: _queued = true
		elif not _alive(spot): return
		elif _in_view(spot.node): _press(spot)
		else: _show_in_list(spot.node)
	elif _hit != null and is_instance_valid(_hit): _press(_target(_hit))
	elif not _behind and where != "": _click(false)

func _press(t: Dictionary) -> void:
	var c: Control = t.node
	if t.site != "": c.picked.emit(t.site)
	elif c is LineEdit:
		if c.has_focus(): c.release_focus()
		else: c.grab_focus()
	elif c is BaseButton:
		if c.disabled:
			view.refuse()
			return
		_pressed = c
		c.button_down.emit()
		c.pressed.emit()
		if where == "map" and is_instance_valid(c) and host.moving.map and c in host.moving.map._pins.values(): _look_again()
	elif not c is Slider: c.gui_input.emit(_mouse_click(c.size * 0.5, false))

## The same screen has something new to show, so the frame starts over.
func _look_again() -> void:
	_leave_spot()
	_lost = {}
	_rest = 4

func _release() -> void:
	if _pressed != null and is_instance_valid(_pressed): _pressed.button_up.emit()
	_pressed = null

func _mouse_click(point: Vector2, again: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = point
	e.shift_pressed = again
	return e

## A click into the room. again: buys the next one of what is in the hand.
func _click(again: bool) -> void:
	host.world._unhandled_input(_mouse_click(at, again))

func _back() -> void:
	match where:
		"place": host.world.cancel_placement()
		"map:world": host.moving.map.toggle_world()
		"map":
			var map: Control = host.moving.map
			if map.picked == "": host.moving.close_map()
			else:
				var pin: Control = map._pins[map.picked]
				map.pick("")
				_go(_target(pin))
		"card":
			var list := targets()
			if list.size() == 1: _press(list[0])
		"room":
			if ui:
				ui = false
				_leave_spot()
			elif not host.hud.visible: host.hud.visible = true
			else: host.world.select("", 0)
		_:
			if where.begins_with("panel"): host.hud.close_tab()
			elif not spot.is_empty() and spot.node is LineEdit and spot.node.has_focus(): spot.node.release_focus()
			else: _key(KEY_ESCAPE)

## LB and RB: turn what is in the hand, the next place on the map, or the next panel.
func _shoulder(way: int) -> void:
	if where == "place":
		for n in (1 if way > 0 else 3): _key(KEY_R, host.world)
	elif where == "map":
		host.moving.map.key(KEY_RIGHT if way > 0 else KEY_LEFT)
		_look_again()
	elif in_lab(): _next_panel(way)

func _next_panel(way: int) -> void:
	var hud: Control = host.hud
	var tabs: Array = hud.DOCK.map(func(d): return d[0]).filter(func(id): return id != "map" and hud._dock_buttons[id].button.visible)
	var i := tabs.find(hud._open_tab)
	var to: String = tabs[posmod(i + way, tabs.size())] if i >= 0 else _last_tab if _last_tab in tabs else "shop"
	if hud._open_tab == to: return
	hud.visible = true
	hud.open_tab(to)
	UiKit._pressed()

## The part of the panel that is open, like "racks" in the shop. "" when it has no parts.
func _filter() -> String:
	var d: Control = host.hud._drawer
	return {"shop": d.shop_filter, "services": d.path_filter, "upgrades": d.upgrade_filter}.get(d.tab, "")

func _next_part(way: int) -> void:
	var marks: Dictionary = host.hud._drawer.marks
	var parts := marks.keys().filter(func(id): return id.begins_with("filter:"))
	var i := parts.find("filter:" + _filter())
	if i >= 0: marks[parts[posmod(i + way, parts.size())]].pressed.emit()


# --- Things in the room ---------------------------------------------------------------------------

func _put_away() -> void:
	var w: Node = host.world
	if where == "place":
		if w.mode == "device": _key(KEY_ENTER, w)
	elif where == "room" or where.begins_with("panel:inspect"):
		# The first press selects, so that nothing disappears by accident.
		if w.selection.uid == 0 and w.hovered.uid != 0: w.select(w.hovered.kind, w.hovered.uid)
		else: host.hud._put_away_selection()

## Picks up what the pointer is on, or what is selected. While placing: buys the next one. In the shop: the data sheet.
func _grab() -> void:
	var w: Node = host.world
	if where == "place": _click(true)
	elif where == "room" or where.begins_with("panel:inspect"):
		var what: Dictionary = w.selection if w.hovered.uid == 0 or ui else w.hovered
		if what.kind == "device": _lift(what.uid)
		elif what.uid != 0: w.start_move(what.uid)
	elif _sheet_button(): _sheet_button().pressed.emit()

## The button for the data sheet on the card that has the frame.
func _sheet_button() -> Button:
	if not where.begins_with("panel:shop") or not _alive(spot): return null
	var card: Node = spot.node.get_parent()
	while card != host.hud._drawer.body and card is Control:
		for b in card.find_children("*", "Button", true, false): if b.tooltip_text == SHEET: return b
		card = card.get_parent()
	return null

## Takes a machine out of its place. It goes back when it is not put down anywhere else.
func _lift(uid: int) -> void:
	var sim: RefCounted = host.sim
	if not sim.devices.has(uid) or not sim.device_incident(uid).is_empty(): return
	var d: Dictionary = sim.devices[uid]
	var from := {"type": d.type, "holder": d.holder, "slot": d.slot}
	sim.unmount(uid)
	from.count = sim.inventory.get(d.type, 0)
	if host.world.start_placement(d.type): _lifted = from
	else: sim.mount(from.type, from.holder, from.slot)

func _on_placement(type: String) -> void:
	if not _lifted.is_empty():
		var from := _lifted
		_lifted = {}
		var placed: bool = host.sim.inventory.get(from.type, 0) < from.count
		if placed and type != "": host.world.cancel_placement()       # One was moved. The others stay in their boxes.
		elif not placed and type == "": host.sim.mount(from.type, from.holder, from.slot)
	elif on and where == "place" and type != "": _anchor = _start_spot()

func _on_screen(point: Vector3) -> Vector2:
	return host.world.to_screen(host.world.camera.unproject_position(point))

## Where the held thing appears first: a place where it fits, close to the pointer.
func _start_spot() -> Variant:
	var w: Node = host.world
	if w.mode == "move":
		if w.builtin.has(w.move_uid):
			var b: Array = w.builtin.bounds(w.move_uid)
			return b[0] * (b[1] as AABB).get_center() * (Vector3.ONE if w.holds_wall_thing() else Vector3(1, 0, 1))
		return w._art_nodes[w.move_uid].node.global_position if w._art_nodes.has(w.move_uid) else w._nodes[w.move_uid].node.global_position
	if w.mode == "device":
		var spots: Array = w._slots.map(func(s): return s.pos)
		spots.sort_custom(func(a, b): return _on_screen(a).distance_to(at) < _on_screen(b).distance_to(at))
		return spots[0] if not spots.is_empty() else null
	return _free_wall(w.place_type) if Content.is_art(w.place_type) else _free_tile(w.place_type)

func _free_tile(type: String) -> Variant:
	var w: Node = host.world
	var shape: Array = Content.furniture()[type].size
	var half := Vector3(shape[w.place_rot % 2], 0, shape[1 - w.place_rot % 2]) * 0.5
	var near: Vector3 = w._floor_point(at)
	var best: Variant = null
	for x in int(host.sim.room_data().size[0]):
		for y in int(host.sim.room_data().size[1]):
			var middle := Vector3(x, 0, y) + half
			if host.sim.can_place(type, x, y, w.place_rot) and (best == null or middle.distance_to(near) < best.distance_to(near)): best = middle
	return best

func _free_wall(type: String) -> Variant:
	var w: Node = host.world
	var info := Content.item(type)
	# Eye level first.
	for up in [1.5, 1.65, 1.35, 1.8, 1.2, 0.9]:
		for wall in w._walls:
			if not wall.node.visible: continue
			for n in 48:
				var along := (n + 1) / 2 * (0.1 if n % 2 == 0 else -0.1)
				if absf(along) > wall.len * 0.5 - info.w * 0.5 - 0.05: continue
				if host.sim.can_hang(type, wall.id, along, up) and w._space(wall.id).room_for(along, up, info.w, info.h) < INF:
					return wall.node.transform * Vector3(along, up, 0)
	return null

## The D-pad moves what is in the hand by one spot, one tile or a hand's width along the wall.
func _nudge(way: Vector2i) -> void:
	var w: Node = host.world
	if w.mode == "device":
		var list: Array = w._slots.map(func(s): return {"node": s.node, "site": "", "pos": s.pos, "rect": Rect2(_on_screen(s.pos), Vector2.ZERO).grow(3.0)})
		var best := _next(Rect2(at, Vector2.ZERO), way, list)
		if not best.is_empty(): _anchor = best.pos
	elif w._ghost == null or not w._ghost.visible: _anchor = _start_spot()
	elif w.holds_wall_thing():
		var held: Transform3D = w._ghost.global_transform
		if w.builtin.has(w.move_uid): held.origin = held * (w.builtin.list[w.move_uid].box as AABB).get_center()
		var from: Vector3 = _anchor if _anchor is Vector3 and _anchor.distance_to(held.origin) < 0.3 else held.origin
		_anchor = from + held.basis.x.normalized() * way.x * 0.1 - Vector3.UP * way.y * 0.1
	else:
		# The room is seen from a corner, so every direction belongs to the wall that comes closest.
		var yaw: float = roundf((w.yaw - 0.17) / (PI / 2.0)) * PI / 2.0
		var from: Vector3 = w._ghost.position
		if w.builtin.has(w.move_uid): from = w._ghost.transform * (w.builtin.list[w.move_uid].box as AABB).get_center() * Vector3(1, 0, 1)
		_anchor = from + (Vector3(cos(yaw), 0, -sin(yaw)) * way.x + Vector3(sin(yaw), 0, cos(yaw)) * way.y).round()


# --- Every frame ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not on: return
	delta = minf(delta, 0.1)
	_notice()
	if _rest > 0:
		_rest -= 1
		if _rest == 0 and ui: _settle()
	_repeat(delta)
	_triggers(delta)
	if in_lab():
		_look(delta)
		_point(delta)
		if ui and host.world.hovered.uid != 0: _leave_room()
	elif where.begins_with("menu"): _turn_character(delta)
	elif where == "map" and host.moving.map:
		var push := _stick(JOY_AXIS_RIGHT_X)
		if push != Vector2.ZERO: host.moving.map.pan(Vector2(push.x, -push.y) * delta * 16.0 / host.moving.map._zoom)
	_clock = 0.0 if _clock > 0.2 else _clock + delta
	view.update(delta)

## Holding a direction keeps going. In lists the left stick works like the D-pad.
func _repeat(delta: float) -> void:
	var way := Vector2i.ZERO
	for b in DIRS: if _held.has(b): way = DIRS[b]
	var by_stick := way == Vector2i.ZERO and ui and where != "room" and not where.begins_with("panel:inspect")
	if by_stick: way = _stick_way()
	if way == Vector2i.ZERO:
		if is_instance_valid(_slid): _slid.drag_ended.emit(true)
		_slid = null
	elif way != _turn:
		_step(way)
		_wait = FIRST_WAIT
	elif ui or where == "place":
		_wait -= delta
		if _wait <= 0.0:
			_wait = NEXT_WAIT
			_step(way)
	_turn = way

## Both triggers zoom. In a panel with several parts they switch between those.
func _triggers(delta: float) -> void:
	var parts := where.begins_with("panel") and _filter() != ""
	for axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var pull := _trigger(axis)
		var way := 1 if axis == JOY_AXIS_TRIGGER_RIGHT else -1
		if parts and pull > 0.5 and not _pulled.has(axis): _next_part(way)
		elif where == "map" and host.moving.map:
			if pull > 0.1: host.moving.map.zoom(exp(way * pull * delta * 1.7))
		elif in_lab() and not parts and not _pulled.has(axis):
			var w: Node = host.world
			w.dist_target = clampf(w.dist_target * exp(-way * pull * delta * 1.7), 4.0, maxf(32.0, host.sim.room_data().size[0] * 2.3))
		if parts and pull > 0.5: _pulled[axis] = true
		elif pull < 0.2: _pulled.erase(axis)

func _look(delta: float) -> void:
	var s := _stick(JOY_AXIS_RIGHT_X)
	if s == Vector2.ZERO: return
	var w: Node = host.world
	w.yaw_target += s.x * delta * 2.3
	w.pitch_target = clampf(w.pitch_target - s.y * delta * 1.1, 0.24, 1.4)

## In the wardrobe the right stick turns the character, in other menus it scrolls.
func _turn_character(delta: float) -> void:
	var s := _stick(JOY_AXIS_RIGHT_X)
	if s == Vector2.ZERO: return
	var editor: Control = host.menu.find_child("Character", true, false)
	if editor == null: editor = host.menu.find_child("Pet", true, false)
	if editor:
		editor.table.stand.rotation.y += s.x * delta * 4.0
		editor.table._wait = editor.table.WAIT_AFTER_DRAG
	elif absf(s.y) > 0.1 and _long_list(): _long_list().scroll_vertical += int(s.y * delta * 1400.0)

## The part of the screen that no open panel covers.
func _free() -> Rect2:
	var r := Rect2(Vector2.ZERO, size).grow(-10.0)
	if not host.hud.tab_open(): return r
	var d: Rect2 = host.hud._drawer.get_global_rect()
	if host.hud.drawer_side > 0.0: r.end.x = d.position.x - 14.0
	else: r = Rect2(d.end.x + 14.0, r.position.y, r.end.x - d.end.x - 14.0, r.size.y)
	return r

## Moves the pointer. Near the edge the camera comes along. At rest the pointer stays on its point in the room.
func _point(delta: float) -> void:
	var push := _stick(JOY_AXIS_LEFT_X)
	var w: Node = host.world
	if push != Vector2.ZERO and ui:
		if where != "room" and not where.begins_with("panel:inspect"): return
		if where == "room" and _alive(spot): at = _rect(spot).get_center()
		ui = false
		_leave_spot()
	if ui: return
	var free := _free()
	if push != Vector2.ZERO:
		_anchor = null
		var by := push * delta * SPEED * (0.6 if w.hovered.uid != 0 or _hit != null else 1.0)
		var calm := free.grow_individual(-free.size.x * 0.2, -free.size.y * 0.2, -free.size.x * 0.2, -free.size.y * 0.24)
		var out := Vector2.ZERO
		for i in 2: if (by[i] > 0.0 and at[i] + by[i] > calm.end[i]) or (by[i] < 0.0 and at[i] + by[i] < calm.position[i]): out[i] = by[i]
		at += by - _pan(out)
	elif _anchor is Vector3: at = _on_screen(_anchor)
	at = at.clamp(free.position, free.end)
	_tell_room()
	if push == Vector2.ZERO and _anchor == null and not _behind: _anchor = _point_in_room()

## The floor under the pointer. On a wall or outside: a point as far away as the middle of the picture.
func _point_in_room() -> Vector3:
	var w: Node = host.world
	var down: Vector3 = w._floor_point(at)
	var room: Array = host.sim.room_data().size
	if down != Vector3.INF and Rect2(0, 0, room[0], room[1]).has_point(Vector2(down.x, down.z)): return down
	var ray: Array = w._ray(at)
	return ray[0] + ray[1] * w.dist

## Moves the camera by pixels of the screen. Returns how many of them there was room for.
func _pan(by: Vector2) -> Vector2:
	var w: Node = host.world
	var room: Array = host.sim.room_data().size
	var metres: float = 2.0 * w.dist * tan(deg_to_rad(w.camera.fov) * 0.5) / size.y
	var ways := [Vector3(cos(w.yaw), 0, -sin(w.yaw)), Vector3(sin(w.yaw), 0, cos(w.yaw))]
	var long := [by.x * metres, by.y * metres / maxf(0.3, sin(w.pitch))]
	for i in 2:
		if long[i] == 0.0: continue
		var before: Vector3 = w.focus_target
		var to: Vector3 = before + ways[i] * long[i]
		w.focus_target = Vector3(clampf(to.x, 0, room[0]), to.y, clampf(to.z, 0, room[1]))
		by[i] *= (w.focus_target - before).dot(ways[i]) / long[i]
	return by

## The room treats the pointer like a mouse. Panels in front of it come first.
func _tell_room() -> void:
	var w: Node = host.world
	var now := [at, w.camera.global_transform, w.camera.h_offset, _clock == 0.0]
	if now == _fed: return
	_fed = now
	var top: Control = _under(host.hud, at) if host.hud.visible else null
	_behind = top != null
	_hit = null
	while top != null and top != host.hud:
		if _usable(top):
			_hit = top
			break
		if top.mouse_filter == MOUSE_FILTER_STOP: break
		top = top.get_parent() as Control
	if _behind:
		_leave_room()
		return
	var e := InputEventMouseMotion.new()
	e.position = at
	w._unhandled_input(e)

func _leave_room() -> void:
	host.world._mouse = Vector2(-999, -999)
	host.world._set_hovered({"kind": "", "uid": 0})

## The front part of the interface at a point, like Godot finds it for the mouse.
func _under(n: Node, point: Vector2) -> Control:
	var kids := n.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var c := kids[i] as Control
		if c == null or not c.visible or c.is_queued_for_deletion(): continue
		var inside := c.get_global_rect().has_point(point)
		if c.clip_contents and not inside: continue
		var deeper := _under(c, point)
		if deeper: return deeper
		if inside and c.mouse_filter != MOUSE_FILTER_IGNORE: return c
	return null

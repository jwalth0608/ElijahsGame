extends CanvasLayer
## Lets you play with a Steam Deck or a game controller. The right stick moves a pointer
## and the buttons press the same keys and mouse buttons a computer player would use.
## Also does full screen: by itself on a Steam Deck, with F11 everywhere else.
## game_menu.gd adds it.

const DEAD_ZONE := 0.2
const POINTER_SPEED := 950.0
const PAN_SPEED := 1.1
const ZOOM_SPEED := 1.5
const FAKE_MOUSE := 8 ## Marks our own mouse events, to tell them from a real mouse.
const FULL_SCREEN_HEIGHT := 680.0 ## Full screen makes everything bigger, as if it were this tall.
const KEYS := {
	JOY_BUTTON_B: KEY_ESCAPE, # cancel or let go
	JOY_BUTTON_X: KEY_F, # unfold the truck
	JOY_BUTTON_RIGHT_STICK: KEY_E, # hop on or off the truck
	JOY_BUTTON_Y: KEY_G, # fire
	JOY_BUTTON_BACK: KEY_N, # superweapon
	JOY_BUTTON_START: KEY_M, # menu
}
const HELP := "A: click   B: cancel   X: unfold   Y: fire   R2: turn building   L2: back to you   R3: truck\nLeft stick: walk or drive   Right stick: point   L1 / R1: zoom   Left / Right: tabs   Menu: bots"

static var _checked_deck := false

var menu: Node
var using := false ## True while the controller was used last.

var _spot := Vector2.ZERO
var _pointer: Polygon2D
var _help: Label
var _pulled := {}


## Where a stick points, from any controller. Left stick unless `right` is true.
static func stick(right := false) -> Vector2:
	var best := Vector2.ZERO
	for pad in 8:
		var way := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X),
				Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y))
		if way.length() > best.length():
			best = way
	if best.length() < DEAD_ZONE:
		return Vector2.ZERO
	return best.normalized() * minf((best.length() - DEAD_ZONE) / (0.95 - DEAD_ZONE), 1.0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # the menu pauses the game
	layer = 30
	_pointer = Polygon2D.new()
	_pointer.polygon = [Vector2(0, 0), Vector2(0, 26), Vector2(7, 20), Vector2(19, 19)]
	_pointer.color = Color("ffd65a")
	_pointer.visible = false
	add_child(_pointer)
	var edge := Line2D.new()
	edge.points = [Vector2(0, 0), Vector2(0, 26), Vector2(7, 20), Vector2(19, 19), Vector2(0, 0)]
	edge.width = 2.5
	edge.default_color = Color("12181d")
	_pointer.add_child(edge)
	_help = Label.new()
	_help.text = HELP
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.position += Vector2(14, -10)
	_help.add_theme_font_size_override("font_size", 14)
	_help.add_theme_color_override("font_color", Color("f3e3c3"))
	_help.add_theme_color_override("font_outline_color", Color("12181d"))
	_help.add_theme_constant_override("outline_size", 6)
	_help.visible = false
	add_child(_help)
	_spot = get_viewport().get_visible_rect().size / 2.0
	get_window().size_changed.connect(_fit_screen)
	if not _checked_deck:
		_checked_deck = true
		if OS.get_environment("SteamDeck") == "1":
			set_full_screen(true)
	_fit_screen()


func set_full_screen(on: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED
	_fit_screen()


func is_full_screen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _fit_screen() -> void:
	var bigger := maxf(get_window().size.y / FULL_SCREEN_HEIGHT, 1.0) if is_full_screen() else 1.0
	if not is_equal_approx(get_window().content_scale_factor, bigger):
		get_window().content_scale_factor = bigger


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		set_full_screen(not is_full_screen())
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != FAKE_MOUSE:
		if using and event.relative.length() > 2.0:
			_use(false)
	elif event is InputEventJoypadButton:
		_use(true)
		get_viewport().set_input_as_handled()
		if event.button_index == JOY_BUTTON_A:
			_mouse_button(MOUSE_BUTTON_LEFT, event.pressed)
		elif event.pressed:
			_press(event.button_index)


func _press(button: int) -> void:
	if KEYS.has(button):
		_tap(KEYS[button])
	match button:
		JOY_BUTTON_DPAD_LEFT:
			_next_tab(-1)
		JOY_BUTTON_DPAD_RIGHT:
			_next_tab(1)
		JOY_BUTTON_DPAD_UP:
			_scroll(MOUSE_BUTTON_WHEEL_UP)
		JOY_BUTTON_DPAD_DOWN:
			_scroll(MOUSE_BUTTON_WHEEL_DOWN)


func _process(delta: float) -> void:
	var in_menu: bool = not menu.started or menu._screen.visible
	var left := stick()
	var right := stick(true)
	if left != Vector2.ZERO or right != Vector2.ZERO:
		_use(true)
	var move := right
	if in_menu and right == Vector2.ZERO:
		move = left
	if move != Vector2.ZERO:
		# Pushing the stick a little moves slowly, for careful aiming.
		_move_pointer(move * move.length() * POINTER_SPEED * delta)
	if _trigger(JOY_AXIS_TRIGGER_RIGHT):
		_tap(KEY_R)
	if _trigger(JOY_AXIS_TRIGGER_LEFT):
		_tap(KEY_SPACE)
	if in_menu:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or not camera.has_method("zoom_by"):
		return
	if _held(JOY_BUTTON_RIGHT_SHOULDER):
		camera.zoom_by(exp(-ZOOM_SPEED * delta))
	if _held(JOY_BUTTON_LEFT_SHOULDER):
		camera.zoom_by(exp(ZOOM_SPEED * delta))
	# The left stick walks or drives; while you are knocked out, it looks around instead.
	var panel := menu.get_node(menu.panel_path)
	var truck: Node3D = get_tree().get_first_node_in_group("build_panel")._truck # it may be on a ferry
	var driving: bool = truck.drives_itself and truck.player_controlled and truck.state == truck.State.DRIVING
	if left != Vector2.ZERO and not is_instance_valid(panel.commander) and not driving:
		camera.pan(left * PAN_SPEED * delta)


func _use(controller: bool) -> void:
	if using == controller:
		return
	using = controller
	_pointer.visible = using
	_help.visible = using and menu.started
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if using else Input.MOUSE_MODE_VISIBLE
	if using:
		_move_pointer(Vector2.ZERO)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Called when the match starts, so the help does not cover the first menus.
func show_help() -> void:
	_help.visible = using


func _move_pointer(by: Vector2) -> void:
	var area := get_viewport().get_visible_rect().size
	_spot = (_spot + by).clamp(Vector2.ZERO, area - Vector2.ONE)
	_pointer.position = _spot
	var event := InputEventMouseMotion.new()
	event.relative = by
	_send(event)


func _mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_send(event)


func _scroll(way: MouseButton) -> void:
	_mouse_button(way, true)
	_mouse_button(way, false)


func _send(event: InputEventMouse) -> void:
	event.device = FAKE_MOUSE
	event.position = get_window().get_final_transform() * _spot
	event.global_position = event.position
	Input.parse_input_event(event)


func _tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)


func _next_tab(by: int) -> void:
	if not menu.started or menu._screen.visible:
		return
	var panel := menu.get_node(menu.panel_path)
	var names: Array = panel.TABS.keys()
	panel.show_tab(names[posmod(names.find(panel.tab) + by, names.size())])


func _held(button: JoyButton) -> bool:
	for pad in 8:
		if Input.is_joy_button_pressed(pad, button):
			return true
	return false


## True once each time a trigger is pulled.
func _trigger(axis: JoyAxis) -> bool:
	var pull := 0.0
	for pad in 8:
		pull = maxf(pull, Input.get_joy_axis(pad, axis))
	var was: bool = _pulled.get(axis, false)
	_pulled[axis] = pull > (0.3 if was else 0.6)
	if _pulled[axis]:
		_use(true)
	return _pulled[axis] and not was

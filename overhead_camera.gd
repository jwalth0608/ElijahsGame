extends Camera3D
## Overhead camera. Follows you or the selected tank; mouse wheel zooms, right-drag
## looks around, and Space goes back to you. The + and - keys zoom too.

@export var target_path: NodePath
@export var distance := 26.0
@export var min_distance := 12.0
@export var max_distance := 140.0

const YAW := 0.5
const PITCH := 0.85
const KEY_ZOOM_SPEED := 1.5 ## How fast holding + or - zooms.

var _truck: Node3D
var _home: Node3D ## You, or the truck while there is no Commander.
var _target: Node3D
var _focus := Vector3.ZERO
var _zoom := 26.0
var _following := true


func _ready() -> void:
	_truck = get_node(target_path)
	_home = _truck
	_target = _home
	_focus = _target.global_position
	_zoom = distance
	near = 0.5 # keeps the sea floor from flickering through the water far away
	get_viewport().msaa_3d = Viewport.MSAA_2X
	_update()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.1)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_following = false
		var move := Vector3(-event.relative.x, 0, -event.relative.y) * _zoom * 0.0016
		_focus += move.rotated(Vector3.UP, YAW)
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_SPACE:
		follow(_home if is_instance_valid(_home) else _truck)


## Below 1 zooms in, above 1 zooms out.
func zoom_by(amount: float) -> void:
	distance = clampf(distance * amount, min_distance, max_distance)


## Slides the view over the map. Used by the stick on a controller.
func pan(by: Vector2) -> void:
	_following = false
	_focus += Vector3(by.x, 0, by.y).rotated(Vector3.UP, YAW) * _zoom


## Looks at a spot on the map. Used by the mini map.
func look_at_spot(point: Vector3) -> void:
	_following = false
	_focus = Vector3(point.x, _focus.y, point.z)


## From now on this is where Space goes.
func set_home(node: Node3D) -> void:
	_home = node
	follow(node)


func follow(node: Node3D) -> void:
	_target = node
	_following = true


func _process(delta: float) -> void:
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		zoom_by(exp(-KEY_ZOOM_SPEED * delta))
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		zoom_by(exp(KEY_ZOOM_SPEED * delta))
	if not is_instance_valid(_home):
		_home = _truck
	if not is_instance_valid(_target):
		_target = _home
	if absf(_target.speed) > 0.5:
		_following = true
	if _following:
		_focus = _focus.lerp(_target.global_position, 1.0 - exp(-8.0 * delta))
	_zoom = lerpf(_zoom, distance, 1.0 - exp(-10.0 * delta))
	_update()


func _update() -> void:
	var back := Vector3(0, sin(PITCH), cos(PITCH)).rotated(Vector3.UP, YAW)
	global_position = _focus + back * _zoom
	look_at(_focus)
	h_offset = _zoom * 0.12 # keeps the truck centered beside the build panel


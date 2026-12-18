@tool
extends CharacterBody3D
## The Pangolin: a six-wheeled hauler that unfolds into the Bloomworks factory.
## WASD / arrow keys drive while the Commander is on it, F unfolds or packs up.

signal unfolded
signal packed_up
signal blocked

const Team := preload("res://team_style.gd")
const PadControls := preload("res://pad_controls.gd")

enum State { DRIVING, UNFOLDING, FACTORY, PACKING }

@export var max_speed := 9.0
@export var acceleration := 14.0
@export var turn_speed := 1.8
@export var unfold_time := 4.0
@export var player_controlled := true

var has_driver := false ## True while the Commander rides on it.
var drives_itself := false ## True when you play as a Builder: no driver needed.

const FACTORY_RADIUS := 3.9
const PETALS := 8
const DOOR_PETAL := 4 # the side facing the truck's nose stays open

var state := State.DRIVING
var speed := 0.0
## 0 = truck, 1 = factory. Everything is posed from this one number.
var unfold := 0.0:
	set(value):
		unfold = clampf(value, 0.0, 1.0)
		if _built:
			_apply_pose()

var _built := false
var _truck: Node3D
var _base: Node3D
var _tower: Node3D
var _pod: Node3D
var _ring: Node3D
var _lamp: OmniLight3D
var _wheels: Array[Node3D] = []
var _petals: Array[Node3D] = []
var _factory_shape: CollisionShape3D


func _ready() -> void:
	_build()
	_built = true
	_apply_pose()
	preload("res://editor_label.gd").add(self, "Pangolin truck (your start)", 5.0)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if state != State.DRIVING:
		velocity = Vector3.ZERO
		return # a factory stays put
	var throttle := 0.0
	var steer := 0.0
	if player_controlled and (has_driver or drives_itself):
		throttle = _axis(KEY_S, KEY_DOWN, KEY_W, KEY_UP)
		steer = _axis(KEY_D, KEY_RIGHT, KEY_A, KEY_LEFT)
		var stick := PadControls.stick()
		throttle = clampf(throttle - stick.y, -1.0, 1.0)
		steer = clampf(steer - stick.x, -1.0, 1.0)
	speed = move_toward(speed, throttle * max_speed, acceleration * delta)
	# Steering needs motion, and reverses when backing up, like a real truck.
	rotate_y(steer * turn_speed * clampf(speed / 4.0, -1.0, 1.0) * delta)
	var forward := -global_transform.basis.z.normalized()
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()
	for wheel in _wheels:
		wheel.rotate_object_local(Vector3.RIGHT, -speed * delta / 0.5)


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() and unfold > 0.8:
		_ring.rotate_y(delta * 1.5)


func _unhandled_key_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not player_controlled:
		return
	if event.pressed and not event.echo and event.physical_keycode == KEY_F:
		toggle()


func toggle() -> void:
	if state == State.DRIVING:
		_start_unfolding()
	elif state == State.FACTORY:
		_start_packing()


func _start_unfolding() -> void:
	if not is_on_floor() or not _has_room():
		blocked.emit()
		return
	state = State.UNFOLDING
	speed = 0.0
	preload("res://sfx.gd").play("unfold", global_position)
	_factory_shape.disabled = false
	var tween := create_tween()
	tween.tween_property(self, "unfold", 1.0, unfold_time)
	await tween.finished
	state = State.FACTORY
	unfolded.emit()


func _start_packing() -> void:
	state = State.PACKING
	preload("res://sfx.gd").play("unfold", global_position)
	var tween := create_tween()
	tween.tween_property(self, "unfold", 0.0, unfold_time)
	await tween.finished
	_factory_shape.disabled = true
	state = State.DRIVING
	packed_up.emit()


## True when nothing solid stands where the factory would go.
func _has_room() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = FACTORY_RADIUS
	shape.height = 3.5
	query.shape = shape
	query.transform = Transform3D(Basis(), global_position + Vector3.UP * 2.1)
	var ignore: Array[RID] = [get_rid()]
	for person in get_tree().get_nodes_in_group("commander"): # they step aside
		ignore.append(person.get_rid())
	query.exclude = ignore
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _axis(neg_a: Key, neg_b: Key, pos_a: Key, pos_b: Key) -> float:
	var value := 0.0
	if Input.is_physical_key_pressed(pos_a) or Input.is_physical_key_pressed(pos_b):
		value += 1.0
	if Input.is_physical_key_pressed(neg_a) or Input.is_physical_key_pressed(neg_b):
		value -= 1.0
	return value


func _apply_pose() -> void:
	var sink := smoothstep(0.0, 0.2, unfold)
	var spread := smoothstep(0.1, 0.4, unfold)
	var shrink := smoothstep(0.25, 0.5, unfold)
	var open := smoothstep(0.35, 0.7, unfold)
	var rise := smoothstep(0.55, 0.9, unfold)

	_truck.position.y = -0.45 * sink
	_truck.scale = Vector3.ONE * maxf(1.0 - shrink, 0.01)
	_truck.visible = shrink < 1.0

	_base.visible = spread > 0.0
	_base.scale = Vector3(lerpf(0.2, 1.0, spread), 1.0, lerpf(0.2, 1.0, spread))

	for petal in _petals:
		petal.visible = open > 0.0
		petal.rotation.x = lerpf(deg_to_rad(-85.0), deg_to_rad(14.0), open)
		petal.scale = Vector3.ONE * lerpf(0.3, 1.0, open)

	_tower.visible = rise > 0.0
	_tower.scale.y = maxf(rise, 0.01)
	# The pod rides on the truck bed, then becomes the dome on the tower.
	_pod.position = Vector3(0, 1.75 - 0.45 * sink, 0.9).lerp(Vector3(0, 4.4, 0), rise)
	_pod.scale = Vector3.ONE * lerpf(0.85, 1.7, rise)
	_ring.visible = rise > 0.0
	_ring.position.y = lerpf(0.6, 3.6, rise)
	_ring.scale = Vector3.ONE * maxf(rise, 0.01)
	_lamp.light_energy = 3.0 * smoothstep(0.85, 1.0, unfold)


func _build() -> void:
	var teal := Team.paint()
	var sand := _material(Color("e3c58f"))
	var coral := _material(Color("f2704e"), 0.4)
	var dark := _material(Color("272b33"))
	var glass := _material(Color("9be8f0"), 0.1)

	# Truck. The nose points along -Z.
	_truck = _group(self)
	_mesh(_truck, _box(1.7, 0.35, 4.4), dark, Vector3(0, 0.75, 0))
	_mesh(_truck, _box(1.9, 1.0, 1.3), teal, Vector3(0, 1.4, -1.5))
	_mesh(_truck, _box(1.6, 0.5, 0.1), glass, Vector3(0, 1.55, -2.16))
	_mesh(_truck, _box(1.9, 0.2, 2.7), sand, Vector3(0, 1.0, 0.8))
	for i in 4: # overlapping scales along the cab roof
		var scale_plate := _mesh(_truck, _box(1.5 - i * 0.15, 0.08, 0.55), sand,
				Vector3(0, 1.98 + i * 0.05, -1.95 + i * 0.3))
		scale_plate.rotation.x = deg_to_rad(12.0)
	for x in [-1.0, 1.0]:
		for z in [-1.5, 0.4, 1.6]:
			var wheel := _group(_truck, Vector3(x, 0.5, z))
			var tyre := _mesh(wheel, _cylinder(0.5, 0.5, 0.4, 16), dark)
			tyre.rotation.z = PI / 2.0
			_mesh(wheel, _box(0.44, 0.5, 0.14), coral)
			_wheels.append(wheel)

	# Factory.
	_base = _group(self)
	_mesh(_base, _cylinder(3.7, 3.9, 0.4, PETALS), sand, Vector3(0, 0.2, 0))
	_mesh(_base, _box(2.0, 0.06, 1.8), dark, Vector3(0, 0.42, -2.6))
	for i in PETALS:
		if i == DOOR_PETAL:
			continue
		var angle := TAU * i / PETALS
		var petal := _group(self, Vector3(sin(angle) * 3.0, 0.4, cos(angle) * 3.0))
		petal.rotation.y = angle
		_mesh(petal, _box(2.2, 1.9, 0.18), teal, Vector3(0, 0.95, 0))
		_mesh(petal, _box(1.4, 0.7, 0.18), sand, Vector3(0, 2.2, 0))
		_mesh(petal, _box(0.9, 0.25, 0.24), coral, Vector3(0, 1.2, 0))
		_petals.append(petal)
	_tower = _group(self, Vector3(0, 0.4, 0))
	_mesh(_tower, _cylinder(1.0, 1.8, 3.8, PETALS), dark, Vector3(0, 1.9, 0))
	_ring = _group(self)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.9
	torus.outer_radius = 2.15
	_mesh(_ring, torus, coral)
	for i in 3:
		var spoke := _mesh(_ring, _box(4.0, 0.1, 0.12), sand)
		spoke.rotation.y = PI * i / 3.0
	_pod = _group(self)
	var sphere := SphereMesh.new()
	sphere.radius = 0.75
	sphere.height = 1.3
	_mesh(_pod, sphere, coral)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ffc27a")
	_lamp.omni_range = 9.0
	_lamp.position = Vector3(0, 2.0, -3.0)
	add_child(_lamp)

	# Solid shapes.
	var truck_shape := CollisionShape3D.new()
	var truck_box := BoxShape3D.new()
	truck_box.size = Vector3(2.3, 1.9, 4.4)
	truck_shape.shape = truck_box
	truck_shape.position.y = 0.95
	add_child(truck_shape)
	_factory_shape = CollisionShape3D.new()
	var factory_cylinder := CylinderShape3D.new()
	factory_cylinder.radius = FACTORY_RADIUS
	factory_cylinder.height = 4.0
	_factory_shape.shape = factory_cylinder
	_factory_shape.position.y = 2.0
	_factory_shape.disabled = true
	add_child(_factory_shape)


func _group(parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


func _cylinder(top: float, bottom: float, height: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	return mesh


func _material(color: Color, roughness := 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

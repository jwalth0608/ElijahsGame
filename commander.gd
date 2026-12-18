extends "res://blocky_person.gd"
## You! The Commander walks with WASD, the arrow keys or the left stick, and shoots at
## enemies that come close. E hops on the truck to drive it, and off again.
## In an online game every player has one. build_panel.gd makes them.

const PadControls := preload("res://pad_controls.gd")
const CAPES := [Color("c93a3a"), Color("2f6fd0"), Color("d9b02c"), Color("4a9c45"), Color("dc6aa6")]
const HOP_ON_RANGE := 7.0 ## How close the truck must be to hop on.
const ROOF := Vector3(0, 2.2, -1.3) ## Where you stand on the truck.
const FACTORY_EDGE := 4.6 ## Nobody can stand closer to the middle of the factory.

signal says(text: String)

## Your choice: true plays as a Commander, false as a Builder with no character.
static var wanted := true

var player_id := 1 ## Whose Commander this is, in an online game. The host is 1.
var look := 0 ## Which cape.
var truck: Node3D
var mine := false ## True for the one you control on this computer.
var riding := false
var remote_way := Vector2.ZERO ## Where a friend wants to walk.

var _remote_time := 0.0
var _arrow: Node3D
var _cape: Node3D
var _age := 0.0


func _init() -> void:
	super("commander")
	max_health = 150.0
	health = max_health
	damage = 14.0
	reload_time = 0.5
	max_ammo = 12
	ammo = max_ammo
	load_time = 1.6
	attack_range = 17.0
	gun_reach = attack_range + 4.0
	max_speed = 8.0
	turn_speed = 12.0
	pickup = 45.0


## A free spot on the ground beside the truck or factory.
static func spot_near(near_truck: Node3D) -> Vector3:
	var space := near_truck.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.6, 1.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = UNIT_LAYER | SHORE_LAYER
	var start := 3.4 if near_truck.state == near_truck.State.DRIVING else 5.6
	for ring in 5:
		for i in 12:
			var way := Vector3(1, 0, 0).rotated(Vector3.UP, near_truck.rotation.y + TAU * i / 12.0)
			var above := near_truck.global_position + way * (start + ring * 2.0) + Vector3.UP * 10.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 40.0, GROUND_LAYER))
			if hit.is_empty():
				continue
			query.transform = Transform3D(Basis(), hit.position + Vector3.UP)
			if space.intersect_shape(query, 1).is_empty():
				return hit.position + Vector3.UP * 0.1
	return near_truck.global_position + Vector3.UP * 5.0


## Where you want to go: X is right and Y is down on the screen.
static func wanted_way() -> Vector2:
	var way := PadControls.stick()
	for pair in [[KEY_A, KEY_LEFT, Vector2.LEFT], [KEY_D, KEY_RIGHT, Vector2.RIGHT], [KEY_W, KEY_UP, Vector2.UP], [KEY_S, KEY_DOWN, Vector2.DOWN]]:
		if Input.is_physical_key_pressed(pair[0]) or Input.is_physical_key_pressed(pair[1]):
			way += pair[2]
	return way.limit_length(1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if mine and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		use_truck()
		get_viewport().set_input_as_handled()


func use_truck() -> void:
	if Team.guest:
		says.emit("The player who opened the game drives the truck.")
	elif riding:
		hop_off()
	elif truck.state != truck.State.DRIVING:
		says.emit("The truck is a factory now. Press F to pack it up first.")
	elif global_position.distance_to(truck.global_position) > HOP_ON_RANGE:
		says.emit("Walk closer to the truck first.")
	else:
		riding = true
		truck.has_driver = true
		collision_layer = 0


func hop_off() -> void:
	if not riding:
		return
	riding = false
	truck.has_driver = false
	global_position = spot_near(truck)
	velocity = Vector3.ZERO
	collision_layer = UNIT_LAYER


## A friend's computer tells the host which way they walk.
func walk_for_friend(way: Vector2) -> void:
	remote_way = way.limit_length(1.0)
	_remote_time = 0.5


func _ready() -> void:
	super()
	if not preview:
		add_to_group("commander")


func _exit_tree() -> void:
	if riding and is_instance_valid(truck):
		truck.has_driver = false


func _process(delta: float) -> void:
	super(delta)
	if preview:
		return
	_age += delta
	_arrow.visible = mine
	_arrow.position.y = 3.5 + sin(_age * 4.0) * 0.15
	_arrow.rotation.y += delta * 2.0
	var flap := clampf(speed / max_speed, 0.0, 1.0)
	_cape.rotation.x = lerpf(_cape.rotation.x, -0.12 - flap * (0.7 + sin(_age * 11.0) * 0.12), minf(delta * 8.0, 1.0))
	if mine and (wanted_way() != Vector2.ZERO and not riding or riding and absf(truck.speed) > 0.5):
		var camera := get_viewport().get_camera_3d()
		if camera and camera.has_method("follow"):
			camera.follow(self) # looks at you again when you move


func _physics_process(delta: float) -> void:
	_reload -= delta
	_shoot_nearest()
	_turn_turret(delta)
	if riding:
		if truck.state != truck.State.DRIVING:
			hop_off()
			return
		global_position = truck.to_global(ROOF)
		rotation.y = truck.rotation.y
		speed = 0.0
		return

	var way := Vector2.ZERO
	if mine:
		way = wanted_way()
	elif _remote_time > 0.0:
		_remote_time -= delta
		way = remote_way
	var camera_turn := 0.5 # the same as YAW in overhead_camera.gd, so up is up on the screen
	var heading := Vector3(way.x, 0, way.y).rotated(Vector3.UP, camera_turn)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(heading * max_speed, pickup * delta)
	if heading.length() > 0.05:
		rotation.y = rotate_angle(rotation.y, atan2(-heading.x, -heading.z), turn_speed * delta)
	velocity = Vector3(flat.x, 0.0 if is_on_floor() else velocity.y - 20.0 * delta, flat.z)
	var before := global_position
	move_and_slide()
	_stay_out_of_factory()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	speed = moved / delta
	_roll_tracks(moved)


## The truck may unfold right on top of you, so step aside.
func _stay_out_of_factory() -> void:
	if truck.state == truck.State.DRIVING:
		return
	var away := global_position - truck.global_position
	away.y = 0.0
	if away.length() < FACTORY_EDGE:
		if away.length() < 0.1:
			away = Vector3.RIGHT
		var edge: Vector3 = truck.global_position + away.normalized() * FACTORY_EDGE
		global_position = Vector3(edge.x, global_position.y, edge.z)


## Shoots at the closest enemy in range, also while walking.
func _shoot_nearest() -> void:
	var best: Node3D = null
	var nearest := attack_range
	for foe in get_tree().get_nodes_in_group(foes):
		var gap := global_position.distance_to(foe.global_position) - _width_of(foe)
		if gap < nearest:
			nearest = gap
			best = foe
	if best == null:
		_aiming = false
		return
	aim_at(best.aim_point())
	var local := to_local(_aim)
	if absf(wrapf(atan2(-local.x, -local.z) - _turret.rotation.y, -PI, PI)) < 0.08:
		fire()


func _build() -> void:
	super()
	var navy := _material(Color("26364f"))
	var gold := _material(Color("ffc94d"), 0.3)
	var dark := _material(Color("2b3038"))
	var cloth := _material(CAPES[look % CAPES.size()])
	# A captain's hat with a gold badge, gold shoulders and a belt.
	_mesh(_turret, Vector3(0.62, 0.14, 0.62), navy, Vector3(0, 1.2, 0))
	_mesh(_turret, Vector3(0.74, 0.2, 0.7), navy, Vector3(0, 1.36, 0))
	_mesh(_turret, Vector3(0.56, 0.06, 0.24), dark, Vector3(0, 1.15, -0.38))
	_mesh(_turret, Vector3(0.18, 0.18, 0.06), gold, Vector3(0, 1.34, -0.37))
	for side in [-1.0, 1.0]:
		_mesh(_turret, Vector3(0.28, 0.1, 0.36), gold, Vector3(side * 0.42, 0.72, 0))
		_mesh(_turret, Vector3(0.07, 0.09, 0.04), dark, Vector3(side * 0.12, 0.98, -0.24))
	_mesh(_turret, Vector3(0.79, 0.12, 0.46), gold, Vector3(0, 0.08, 0))
	# The blaster.
	_mesh(_barrel, Vector3(0.2, 0.24, 0.95), dark, Vector3(0, 0.42, -0.6))
	_mesh(_barrel, Vector3(0.28, 0.12, 0.3), gold, Vector3(0, 0.56, -0.5))
	_fresh = _mesh(_barrel, Vector3(0.24, 0.36, 0.26), _material(Color("8fe3d0"), 1.2), Vector3(-0.06, 0.34, -0.65))
	_fresh_home = _fresh.position
	_cape = Node3D.new()
	_cape.position = Vector3(0, 0.7, 0.26)
	_turret.add_child(_cape)
	_mesh(_cape, Vector3(0.78, 1.15, 0.07), cloth, Vector3(0, -0.55, 0))
	# The arrow over your own head, so you can always find yourself.
	_arrow = Node3D.new()
	_arrow.visible = false
	add_child(_arrow)
	var glow := _material(Color("ffd65a"), 1.5)
	for i in 3:
		var wide := 0.62 - i * 0.2
		_mesh(_arrow, Vector3(wide, 0.17, wide), glow, Vector3(0, -i * 0.17, 0))

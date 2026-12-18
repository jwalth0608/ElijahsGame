extends "res://cobble_tank.gd"
## Boats made of boxes. Boat.new() is the quick Minnow, Boat.new(true) the heavy Walrus.
## They steer and shoot with the tank's code, but never leave the water.

const SHORE_GAP := 4.5

var heavy := false

var _hull: Node3D
var _wake: Node3D
var _bob := 0.0
var _final := Vector3.ZERO # where it is going in the end
var _look_out := 0.0


func _init(is_heavy := false) -> void:
	heavy = is_heavy
	if heavy:
		max_health = 260.0
		damage = 45.0
		reload_time = 2.2
		max_speed = 5.0
		turn_speed = 1.1
		attack_range = 34.0
		body_size = Vector3(4.0, 2.4, 8.0)
	else:
		max_health = 110.0
		damage = 18.0
		reload_time = 0.8
		max_speed = 11.0
		turn_speed = 2.0
		attack_range = 26.0
		body_size = Vector3(2.4, 2.0, 5.0)
	gun_reach = attack_range + 8.0
	health = max_health


func _ready() -> void:
	super()
	collision_mask = UNIT_LAYER | SHORE_LAYER # floats, so it ignores the sea bed
	if not preview:
		add_to_group("boat")


func _start_driving(point: Vector3) -> void:
	_final = point
	var water := lake()
	super(water.next_step(global_position, point) if water else point)


func _physics_process(delta: float) -> void:
	_look_out -= delta
	if driving and _goal != _final and _look_out <= 0.0:
		# Still going around the islands, so keep moving the next step ahead.
		_look_out = 0.2
		var water := lake()
		_goal = water.next_step(global_position, _final) if water else _final
		_closest = INF
		_no_progress = 0.0
	super(delta)
	velocity.y = 0.0
	var above := global_position + Vector3.UP * 10.0
	var ray := PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 30.0, GROUND_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		global_position.y = hit.position.y


func _process(delta: float) -> void:
	_bob += delta
	_hull.position.y = sin(_bob * 1.6) * 0.06
	_hull.rotation.z = sin(_bob * 1.1) * 0.025
	_hull.rotation.x = speed / max_speed * 0.05 # the nose lifts at speed
	_wake.scale = Vector3(1.0, 1.0, maxf(absf(speed) / max_speed, 0.01))
	_wake.visible = absf(speed) > 0.5


## Paints the whole boat one see-through color (used while placing).
func tint(material: Material) -> void:
	for mesh in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material


func lake() -> Node3D:
	for water in get_tree().get_nodes_in_group("water"):
		if water.contains(global_position, -3.0):
			return water
	return null


func drive_to(point: Vector3) -> void:
	var water := lake()
	super(water.nearest_water(point, SHORE_GAP) if water else point)


## Sails to the closest water to the enemy, then shoots from there.
func _fight() -> void:
	aim_at(_target.aim_point())
	var gap := _target.global_position - global_position
	if Vector2(gap.x, gap.z).length() <= attack_range:
		super()
		return
	var water := lake()
	if water and not driving:
		var spot: Vector3 = water.nearest_water(_target.global_position, SHORE_GAP)
		if Vector2(spot.x - global_position.x, spot.z - global_position.z).length() > 2.0:
			_start_driving(spot)
		else:
			_target = null # this one is too far inland


func _build() -> void:
	var teal := Team.paint()
	var sand := _material(Color("d8b983"))
	var coral := _material(Color("f2704e"))
	var dark := _material(Color("2b3038"))
	var steel := _material(Color("59636e"))
	var glass := _material(Color("9be8f0"), 0.3)
	var foam := _material(Color("e4f4f2"))
	_hull = Node3D.new()
	add_child(_hull)
	_turret = Node3D.new()
	_hull.add_child(_turret)
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_muzzle = Node3D.new()
	_turret.add_child(_muzzle)
	_wake = Node3D.new()
	add_child(_wake)

	if heavy: # wide and stepped, with two tusk-like guns
		_mesh(_hull, Vector3(3.8, 1.0, 6.0), teal, Vector3(0, 0.55, 0.8))
		_mesh(_hull, Vector3(2.8, 1.0, 1.2), teal, Vector3(0, 0.6, -2.7))
		_mesh(_hull, Vector3(1.6, 0.9, 0.9), coral, Vector3(0, 0.7, -3.6))
		_mesh(_hull, Vector3(4.0, 0.2, 6.1), sand, Vector3(0, 1.1, 0.8))
		_mesh(_hull, Vector3(2.6, 1.2, 2.2), sand, Vector3(0, 1.8, 2.2))
		_mesh(_hull, Vector3(2.3, 0.4, 0.1), glass, Vector3(0, 2.0, 1.08))
		_mesh(_hull, Vector3(1.4, 0.6, 1.2), teal, Vector3(0, 2.7, 2.4))
		for x in [-0.8, 0.8]:
			_mesh(_hull, Vector3(0.5, 1.4, 0.5), dark, Vector3(x, 2.9, 3.2))
		_turret.position = Vector3(0, 1.2, -0.8)
		_mesh(_turret, Vector3(2.2, 0.8, 2.0), dark, Vector3(0, 0.4, 0))
		_mesh(_turret, Vector3(1.3, 0.3, 1.2), coral, Vector3(0, 0.95, 0.1))
		for x in [-0.55, 0.55]:
			_mesh(_barrel, Vector3(0.35, 0.35, 2.6), sand, Vector3(x, 0.45, -2.1))
		_muzzle.position = Vector3(0, 0.45, -3.5)
	else: # slim, with side floats and a tail fin
		_mesh(_hull, Vector3(1.4, 0.7, 3.8), coral, Vector3(0, 0.5, 0.3))
		_mesh(_hull, Vector3(0.9, 0.6, 1.0), coral, Vector3(0, 0.55, -2.0))
		_mesh(_hull, Vector3(1.5, 0.15, 3.9), sand, Vector3(0, 0.9, 0.3))
		for side in [-1.0, 1.0]:
			_mesh(_hull, Vector3(0.35, 0.4, 2.8), teal, Vector3(side * 1.05, 0.35, 0.5))
			_mesh(_hull, Vector3(0.5, 0.15, 0.4), dark, Vector3(side * 0.8, 0.6, 0.5))
		_mesh(_hull, Vector3(1.0, 0.7, 1.0), teal, Vector3(0, 1.3, 0.9))
		_mesh(_hull, Vector3(0.85, 0.3, 0.1), glass, Vector3(0, 1.4, 0.37))
		_mesh(_hull, Vector3(0.18, 1.0, 0.7), teal, Vector3(0, 1.4, 1.9))
		_turret.position = Vector3(0, 0.98, -0.7)
		_mesh(_turret, Vector3(0.8, 0.45, 0.8), dark, Vector3(0, 0.22, 0))
		_mesh(_barrel, Vector3(0.2, 0.2, 1.3), steel, Vector3(0, 0.28, -0.95))
		_muzzle.position = Vector3(0, 0.28, -1.7)

	# Foam trail, stretched by speed.
	var wide := body_size.x * 0.5
	for side in [-1.0, 1.0]:
		var trail := _mesh(_wake, Vector3(0.3, 0.08, 4.0), foam, Vector3(side * wide * 0.9, 0.16, body_size.z * 0.5 + 1.2))
		trail.rotation.y = side * 0.22
	_mesh(_wake, Vector3(wide, 0.08, 2.4), foam, Vector3(0, 0.15, body_size.z * 0.5 + 0.6))

	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	var glow := _material(Color("8fe3d0"), 1.5)
	for x in [-wide - 0.6, wide + 0.6]:
		for z in [-body_size.z * 0.55, body_size.z * 0.55]:
			_mesh(_marker, Vector3(0.6, 0.12, 0.6), glow, Vector3(x, 0.2, z))

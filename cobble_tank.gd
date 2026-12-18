extends CharacterBody3D
## The Cobble: a tank made only of boxes.
## build_panel.gd selects it and calls drive_to(), aim_at() and fire().

signal died

@export var max_speed := 7.0
@export var turn_speed := 2.2
@export var reload_time := 1.2

const Team := preload("res://team_style.gd")
const Shell := preload("res://blocky_shell.gd")
const Sfx := preload("res://sfx.gd")
const HealthBar := preload("res://health_bar.gd")
const UNIT_LAYER := 2
const GROUND_LAYER := 1
const SHORE_LAYER := 4
const CLEATS := 8
const TRACK_LENGTH := 4.0

## A preview has no collision: used for the panel picture.
var preview := false
var speed := 0.0
var driving := false
var team := "player"
var foes := "enemy"
var shell_color := Color("f2a04e")
var damage := 25.0
var max_health := 100.0
var attack_range := 20.0
var gun_reach := 30.0
var shell_arc := 0.0
var recoil := 0.45
var body_size := Vector3(3.0, 2.2, 4.2)
var pickup := 10.0 ## How quickly it speeds up and brakes.
var mod_speed_scale := 1.0 ## What a speed of 1 in a mod means for this unit.
var health := max_health
var shots := 0 ## Counted so a friend's screen can show them.
var shot_at := Vector3.ZERO

var _target: Node3D
var _bar: HealthBar
var _goal := Vector3.ZERO
var _aim := Vector3.ZERO
var _aiming := false
var _reload := 0.0
var _stuck := 0.0
var _closest := INF # nearest it has been to the goal
var _no_progress := 0.0
var _rolled := 0.0
var _look_again := 0.0
var _turret: Node3D
var _barrel: Node3D
var _muzzle: Node3D
var _marker: Node3D
var _cleats: Array[Node3D] = []


func _ready() -> void:
	_build()
	collision_layer = 0 if preview else UNIT_LAYER
	collision_mask = GROUND_LAYER | UNIT_LAYER | SHORE_LAYER
	if preview:
		set_physics_process(false)
		return
	add_to_group(team)
	_bar = HealthBar.new()
	add_child(_bar)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = body_size
	shape.shape = box
	shape.position.y = body_size.y / 2.0
	add_child(shape)


func set_selected(on: bool) -> void:
	_marker.visible = on
	if not on:
		_aiming = false


func drive_to(point: Vector3) -> void:
	_target = null
	_start_driving(point)


## Drives into range of an enemy and keeps shooting until it is gone.
func attack(enemy: Node3D) -> void:
	_target = enemy
	driving = false


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.2


func is_attacking() -> bool:
	return is_instance_valid(_target)


func take_hit(amount: float) -> void:
	if health <= 0.0 or Time.get_ticks_msec() < int(get_meta("iron_until", 0)): # Iron Curtain
		return
	health -= amount
	_bar.show_health(health / max_health)
	if amount > 0.0 and team == "player":
		get_tree().call_group("build_panel", "under_attack", get_meta("ally", ""), global_position)
	if health <= 0.0:
		Sfx.play("crash", global_position)
		remove_from_group(team)
		Shell.burst(get_parent(), global_position + Vector3.UP, 24, 2.5, Color("f2704e"))
		died.emit()
		queue_free()


func heal(amount: float) -> void:
	if Team.guest:
		return
	health = minf(health + amount, max_health)
	_bar.show_health(health / max_health)


func _start_driving(point: Vector3) -> void:
	_goal = point
	driving = true
	_stuck = 0.0
	_closest = INF
	_no_progress = 0.0


func aim_at(point: Vector3) -> void:
	_aim = point
	_aiming = true


## Returns false while the gun is still reloading.
func fire() -> bool:
	if _reload > 0.0 or not _aiming:
		return false
	_reload = reload_time
	var from := _muzzle.global_position
	var forward := -_turret.global_transform.basis.z.normalized()
	var flat := Vector2(_aim.x - from.x, _aim.z - from.z).length()
	var target := from + forward * clampf(flat, 2.0, gun_reach)
	target.y = _aim.y
	var ray := PhysicsRayQueryParameters3D.create(from, target + (target - from).normalized() * 0.5)
	ray.exclude = [get_rid()]
	ray.collision_mask = GROUND_LAYER | UNIT_LAYER
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		target = hit.position

	var kick := create_tween()
	kick.tween_property(_barrel, "position:z", recoil, 0.05)
	kick.tween_property(_barrel, "position:z", 0.0, 0.4)
	Shell.burst(get_parent(), from, 4, 0.5, Color("f2704e"))
	var victim: Node = null
	if not hit.is_empty() and hit.collider.is_in_group(foes):
		victim = hit.collider
	var shell := Shell.new()
	get_parent().add_child(shell)
	shell.launch(from, target, shell_arc, damage, foes, shell_color, victim)
	shots += 1
	shot_at = target
	return true


func _physics_process(delta: float) -> void:
	_reload -= delta
	if is_attacking():
		_fight()
	elif not driving and not _marker.visible:
		_guard(delta)
	var turn := 0.0
	var throttle := 0.0
	if driving:
		var to_goal := _goal - global_position
		to_goal.y = 0.0
		_no_progress += delta
		if to_goal.length() < _closest - 0.3:
			_closest = to_goal.length()
			_no_progress = 0.0
		if to_goal.length() < 0.6 or _stuck > 1.5 or _no_progress > 6.0:
			driving = false
		else:
			var wanted := _clear_heading(to_goal)
			var error := wrapf(atan2(-wanted.x, -wanted.z) - rotation.y, -PI, PI)
			turn = clampf(error * 4.0, -1.0, 1.0)
			# Turn on the spot first, then roll, easing off near the goal.
			if absf(error) < 0.6:
				throttle = _easing(to_goal.length())
	rotation.y += turn * turn_speed * delta
	speed = move_toward(speed, throttle * max_speed, pickup * delta)
	var forward := -global_transform.basis.z.normalized()
	velocity = Vector3(forward.x * speed, 0.0 if is_on_floor() else velocity.y - 20.0 * delta, forward.z * speed)
	var before := global_position
	move_and_slide()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if throttle > 0.0 and speed > 1.0 and moved < speed * delta * 0.2:
		_stuck += delta
	else:
		_stuck = 0.0
	_roll_tracks(moved)
	_turn_turret(delta)


## Left alone, it shoots at any enemy that comes into range.
func _guard(delta: float) -> void:
	_look_again -= delta
	if _look_again > 0.0:
		return
	_look_again = 0.5
	var nearest := attack_range
	for foe in get_tree().get_nodes_in_group(foes):
		var gap := global_position.distance_to(foe.global_position) - _width_of(foe)
		if gap < nearest:
			nearest = gap
			attack(foe)


func _fight() -> void:
	aim_at(_target.aim_point())
	var gap := _target.global_position - global_position
	if Vector2(gap.x, gap.z).length() - _width_of(_target) > attack_range:
		if not driving:
			_start_driving(_target.global_position)
		return
	driving = false
	var local := to_local(_aim)
	if absf(wrapf(atan2(-local.x, -local.z) - _turret.rotation.y, -PI, PI)) < 0.04:
		fire()


## Half the width of a giant building, 0 for everything else.
func _width_of(node: Node3D) -> float:
	return node.half_width if "half_width" in node else 0.0


## How hard to drive with this far to go, from 0 to 1.
func _easing(distance: float) -> float:
	return clampf(distance / 3.0, 0.25, 1.0)


func _look_ahead() -> float:
	return 6.0


## Looks ahead for buildings and units, and picks the nearest open direction.
func _clear_heading(to_goal: Vector3) -> Vector3:
	var straight := to_goal.normalized()
	var reach := minf(_look_ahead(), to_goal.length())
	var space := get_world_3d().direct_space_state
	for degrees in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0]:
		var heading := straight.rotated(Vector3.UP, deg_to_rad(degrees))
		var side := heading.cross(Vector3.UP) * 1.8
		var open := true
		for offset in [-side, Vector3.ZERO, side]:
			var from: Vector3 = global_position + Vector3.UP + offset
			var ray := PhysicsRayQueryParameters3D.create(from, from + heading * reach, UNIT_LAYER | SHORE_LAYER)
			ray.exclude = _see_past()
			ray.hit_from_inside = true
			if not space.intersect_ray(ray).is_empty():
				open = false
				break
		if open:
			return heading
	return straight


## Things it does not steer around.
func _see_past() -> Array[RID]:
	return [get_rid()]


func _turn_turret(delta: float) -> void:
	var wanted := 0.0
	if _aiming:
		var local := to_local(_aim)
		wanted = atan2(-local.x, -local.z)
	_turret.rotation.y = rotate_angle(_turret.rotation.y, wanted, 3.5 * delta)


func rotate_angle(from: float, to: float, step: float) -> float:
	return from + clampf(wrapf(to - from, -PI, PI), -step, step)


func _roll_tracks(moved: float) -> void:
	_rolled += moved
	var gap := TRACK_LENGTH / CLEATS
	for i in _cleats.size():
		var slot := fposmod((i % CLEATS) * gap + _rolled, TRACK_LENGTH)
		_cleats[i].position.z = slot - TRACK_LENGTH / 2.0




func _build() -> void:
	var teal := Team.paint()
	var sand := _material(Color("d8b983"))
	var coral := _material(Color("f2704e"))
	var dark := _material(Color("2b3038"))
	var steel := _material(Color("59636e"))

	# Tracks. The front points along -Z.
	for side in [-1.0, 1.0]:
		_mesh(self, Vector3(0.75, 0.85, TRACK_LENGTH), dark, Vector3(side * 1.1, 0.5, 0))
		_mesh(self, Vector3(0.85, 0.12, 3.2), sand, Vector3(side * 1.12, 1.06, 0.1))
		for i in 4:
			_mesh(self, Vector3(0.1, 0.42, 0.42), steel, Vector3(side * 1.49, 0.45, -1.35 + i * 0.9))
		for i in CLEATS:
			_cleats.append(_mesh(self, Vector3(0.8, 0.95, 0.16), steel, Vector3(side * 1.1, 0.5, 0)))

	# Stepped hull.
	_mesh(self, Vector3(1.5, 0.6, 4.0), teal, Vector3(0, 0.75, 0))
	_mesh(self, Vector3(1.9, 0.45, 2.9), teal, Vector3(0, 1.25, 0.3))
	_mesh(self, Vector3(1.3, 0.3, 0.5), sand, Vector3(0, 1.1, -1.5))
	_mesh(self, Vector3(0.3, 0.2, 0.12), coral, Vector3(-0.5, 0.85, -2.03))
	_mesh(self, Vector3(0.3, 0.2, 0.12), coral, Vector3(0.5, 0.85, -2.03))
	for x in [-0.55, 0.55]: # exhaust blocks
		_mesh(self, Vector3(0.35, 0.6, 0.35), dark, Vector3(x, 1.5, 1.75))

	# Turret: two offset blocks and a square gun.
	_turret = Node3D.new()
	_turret.position = Vector3(0, 1.48, 0.2)
	add_child(_turret)
	_mesh(_turret, Vector3(1.7, 0.6, 1.7), sand, Vector3(0, 0.3, 0))
	_mesh(_turret, Vector3(1.1, 0.35, 1.1), teal, Vector3(0.15, 0.77, 0.2))
	_mesh(_turret, Vector3(0.45, 0.15, 0.45), coral, Vector3(0.3, 1.02, 0.3))
	_mesh(_turret, Vector3(0.1, 0.9, 0.1), dark, Vector3(-0.65, 1.0, 0.65))
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_mesh(_barrel, Vector3(0.6, 0.45, 0.5), dark, Vector3(0, 0.32, -0.95))
	_mesh(_barrel, Vector3(0.28, 0.28, 2.0), steel, Vector3(0, 0.32, -2.0))
	_mesh(_barrel, Vector3(0.45, 0.45, 0.4), coral, Vector3(0, 0.32, -3.0))
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.32, -3.3)
	_turret.add_child(_muzzle)

	# Corner blocks shown while selected.
	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	var glow := _material(Color("8fe3d0"), 1.5)
	for x in [-1.9, 1.9]:
		for z in [-2.5, 2.5]:
			_mesh(_marker, Vector3(0.7, 0.1, 0.16), glow, Vector3(x - signf(x) * 0.27, 0.15, z))
			_mesh(_marker, Vector3(0.16, 0.1, 0.7), glow, Vector3(x, 0.15, z - signf(z) * 0.27))
	_roll_tracks(0.0)


func _mesh(parent: Node, size: Vector3, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


func _material(color: Color, glow := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	return material

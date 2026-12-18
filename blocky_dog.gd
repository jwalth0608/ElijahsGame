extends "res://blocky_person.gd"
## A fast dog made of boxes, trained at the barracks. It has no gun: it runs up and
## bites. One bite is enough for most people, but it hardly scratches metal and walls.
## The enemy has dogs too.

const Tank := preload("res://cobble_tank.gd")
const Person := preload("res://blocky_person.gd")
const BITE_PEOPLE := 60.0
const BITE_OTHERS := 8.0
const REACH := 1.6 ## How close its nose must be to what it bites.
const SUPER_SPEED := 10.0 ## How many times faster than a normal dog.

var bite := BITE_PEOPLE
var _stride := 0.0

var _whole: Node3D # everything that jumps forward in a bite
var _tail: Node3D
var _jaw: Node3D
var _wag := 0.0


func _init() -> void:
	super("dog")
	body_size = Vector3(0.9, 1.3, 1.6)
	max_health = 70.0
	health = max_health
	mod_speed_scale = SUPER_SPEED
	max_speed = 10.0 * SUPER_SPEED
	pickup = 400.0
	turn_speed = 14.0
	reload_time = 0.9
	attack_range = 16.0 # how far it notices enemies when left alone


## Returns false when there is nothing close enough to bite.
func fire() -> bool:
	if _reload > 0.0 or not is_attacking() or not _can_bite():
		return false
	_reload = reload_time
	shots += 1
	shot_at = _target.aim_point() if _target.has_method("aim_point") else _target.global_position
	lunge()
	preload("res://sfx.gd").play("bark", global_position)
	Shell.burst(get_parent(), shot_at, 5, 0.6, Color("f3e3c3"))
	_target.take_hit(bite if _target is Person else BITE_OTHERS)
	return true


## The biting animation. Also played on a friend's screen.
func lunge() -> void:
	var jump := create_tween()
	jump.tween_property(_whole, "position", Vector3(0, 0.35, -0.7), 0.08)
	jump.tween_property(_whole, "position", Vector3.ZERO, 0.25)
	var snap := create_tween()
	snap.tween_property(_jaw, "rotation:x", -0.8, 0.06)
	snap.tween_property(_jaw, "rotation:x", 0.0, 0.1)


func _can_bite() -> bool:
	var gap := _target.global_position - global_position
	return Vector2(gap.x, gap.z).length() < body_size.z / 2.0 + _half_width(_target) + REACH


## Half the size of something's box, so it can bite the edge of big buildings.
func _half_width(node: Node3D) -> float:
	for child in node.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return maxf(child.shape.size.x, child.shape.size.z) / 2.0
	return 1.0


func _fight() -> void:
	aim_at(_target.global_position)
	if not _can_bite():
		if not driving:
			_start_driving(_target.global_position)
		_goal = _target.global_position # keeps following when it runs away
		return
	driving = false
	var to := _target.global_position - global_position
	var facing := atan2(-to.x, -to.z)
	rotation.y = rotate_angle(rotation.y, facing, turn_speed * get_physics_process_delta_time())
	if absf(wrapf(facing - rotation.y, -PI, PI)) < 0.5:
		fire()


## What it is chasing is not something to walk around.
func _see_past() -> Array[RID]:
	var skip := super()
	if is_attacking() and _target is CollisionObject3D:
		skip.append(_target.get_rid())
	return skip


## Left alone, it chases people first, then anything else that moves.
func _guard(delta: float) -> void:
	_look_again -= delta
	if _look_again > 0.0:
		return
	_look_again = 0.4
	var best: Node3D = null
	var best_score := INF
	for foe in get_tree().get_nodes_in_group(foes):
		if not foe is Tank or foe.is_in_group("boat"):
			continue
		var gap := global_position.distance_to(foe.global_position)
		var score := gap if foe is Person else gap + 100.0
		if gap < attack_range and score < best_score:
			best_score = score
			best = foe
	if best:
		attack(best)


## At this speed it must brake early, or it slides past.
func _easing(distance: float) -> float:
	return clampf(sqrt(1.4 * pickup * distance) / max_speed, 0.02, 1.0)


func _look_ahead() -> float:
	return maxf(6.0, speed * 0.2)


func _turn_turret(delta: float) -> void:
	var wanted := 0.0
	if _aiming and is_attacking():
		var local := to_local(_aim)
		wanted = clampf(atan2(-local.x, -local.z), -0.9, 0.9)
	_turret.rotation.y = rotate_angle(_turret.rotation.y, wanted, 8.0 * delta)


func _process(delta: float) -> void:
	var run := clampf(speed / 3.0, 0.0, 1.0)
	_stride += minf(speed * 2.4, 30.0) * delta # any faster and the legs would blur
	for i in _legs.size(): # front left moves with back right
		_legs[i].rotation.x = sin(_stride + (PI if i in [1, 2] else 0.0)) * run * 0.8
	_wag += delta * (16.0 if is_attacking() else 8.0)
	_tail.rotation.y = sin(_wag) * 0.5


func _build() -> void:
	var friendly := team == "player" and not has_meta("ally") # allies keep their own colors
	var fur := _material(Color("e9d3a8") if friendly else Color("3a3344"))
	var patch := _material(Color("9a6238")) if friendly else _material(body)
	var dark := _material(Color("2b3038"))
	var pink := _material(Color("f08a94"))
	var eye := dark if friendly else _material(accent, 1.6)
	var collar: Material = Team.paint() if friendly else _material(accent, 0.8)

	_whole = Node3D.new()
	add_child(_whole)
	_mesh(_whole, Vector3(0.72, 0.62, 1.35), fur, Vector3(0, 0.85, 0.1))
	_mesh(_whole, Vector3(0.82, 0.5, 0.5), fur, Vector3(0, 0.9, -0.4)) # fluffy chest
	_mesh(_whole, Vector3(0.76, 0.3, 0.55), patch, Vector3(0, 1.05, 0.3))
	for z in [-0.45, 0.6]:
		for x in [-0.25, 0.25]:
			var leg := Node3D.new()
			leg.position = Vector3(x, 0.6, z)
			_whole.add_child(leg)
			_mesh(leg, Vector3(0.22, 0.5, 0.24), fur, Vector3(0, -0.25, 0))
			_mesh(leg, Vector3(0.26, 0.14, 0.32), patch, Vector3(0, -0.53, -0.04))
			_legs.append(leg)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 1.1, 0.75)
	_whole.add_child(_tail)
	_mesh(_tail, Vector3(0.18, 0.18, 0.4), fur, Vector3(0, 0.1, 0.15))
	_mesh(_tail, Vector3(0.22, 0.4, 0.22), patch, Vector3(0, 0.32, 0.35))

	_turret = Node3D.new() # the head
	_turret.position = Vector3(0, 1.3, -0.65)
	_whole.add_child(_turret)
	_mesh(_turret, Vector3(0.62, 0.16, 0.5), collar, Vector3(0, -0.14, 0.08))
	_mesh(_turret, Vector3(0.68, 0.6, 0.6), fur, Vector3(0, 0.22, -0.1))
	_mesh(_turret, Vector3(0.4, 0.22, 0.4), fur, Vector3(0, 0.16, -0.55))
	_mesh(_turret, Vector3(0.18, 0.13, 0.1), dark, Vector3(0, 0.24, -0.76))
	for side in [-1.0, 1.0]:
		_mesh(_turret, Vector3(0.16, 0.5, 0.3), patch, Vector3(side * 0.41, 0.22, -0.02)) # floppy ears
		_mesh(_turret, Vector3(0.12, 0.14, 0.06), eye, Vector3(side * 0.18, 0.34, -0.41))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, 0.04, -0.38)
	_turret.add_child(_jaw)
	_mesh(_jaw, Vector3(0.34, 0.1, 0.34), fur, Vector3(0, 0, -0.16))
	_mesh(_jaw, Vector3(0.18, 0.05, 0.3), pink, Vector3(0, 0.05, -0.22))
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.15, -0.8)
	_turret.add_child(_muzzle)

	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	var mint := _material(Color("8fe3d0"), 1.2)
	for i in 4:
		_mesh(_marker, Vector3(0.4, 0.08, 0.14), mint, Vector3(0, 0.1, 1.15).rotated(Vector3.UP, i * PI / 2.0))

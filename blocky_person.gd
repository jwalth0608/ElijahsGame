extends "res://cobble_tank.gd"
## Little people made of boxes, trained at the barracks. They use the tank's code to
## move and shoot. Kinds: "sprout" (quick shots), "lobber" (slow, big blasts) and
## "mender" (no weapon, heals people, vehicles and boats nearby).
## Shooters carry a few shots and stop to load more when they run out.

const HEAL_RANGE := 9.0
const HEAL_SPEED := 8.0
const AmmoBar := preload("res://ammo_bar.gd")
const TOP_UP_AFTER := 4.0 ## Seconds without shooting before they refill a half-used gun.

var kind := "sprout"
var body := Color("5d3c7d") ## Only the enemy's people use these two colors.
var accent := Color("b6f03c")
var max_ammo := 0 ## 0 means this person has no gun.
var ammo := 0
var load_time := 2.0 ## Seconds to load a full set of shots.

var _legs: Array[Node3D] = []
var _halo: Node3D
var _ammo_bar: AmmoBar
var _loading := 0.0 # seconds left
var _quiet := 0.0 # seconds since the last shot
var _left_arm: Node3D
var _fresh: Node3D # the block of ammo that gets swapped
var _fresh_home := Vector3.ZERO


func _init(which := "sprout") -> void:
	kind = which
	body_size = Vector3(0.9, 1.8, 0.9)
	turn_speed = 7.0
	max_speed = 5.5
	recoil = 0.12
	match kind:
		"sprout":
			max_health = 50.0
			damage = 7.0
			reload_time = 0.6
			max_ammo = 10
			load_time = 2.0
			attack_range = 15.0
		"lobber":
			max_health = 45.0
			damage = 32.0
			reload_time = 2.6
			max_ammo = 4
			load_time = 3.0
			attack_range = 21.0
			shell_arc = 3.0
			max_speed = 4.5
		"mender":
			max_health = 60.0
	health = max_health
	ammo = max_ammo
	gun_reach = attack_range + 4.0


## Makes this one of the enemy's people. Call it before adding it to the game.
func join_enemy(new_body: Color, new_accent: Color) -> void:
	team = "enemy"
	foes = "player"
	body = new_body
	accent = new_accent
	shell_color = accent


func _ready() -> void:
	super()
	if max_ammo > 0 and not preview:
		_ammo_bar = AmmoBar.new()
		_ammo_bar.slots = max_ammo
		add_child(_ammo_bar)


func attack(enemy: Node3D) -> void:
	if kind != "mender":
		super(enemy)


func fire() -> bool:
	if ammo <= 0 or is_loading() or not super():
		return false
	spend_shot()
	return true


## Also called on a friend's screen, which only gets told about the shots.
func spend_shot() -> void:
	if is_loading():
		_finish_loading()
	ammo -= 1
	_quiet = 0.0
	if ammo <= 0:
		_loading = load_time


func is_loading() -> bool:
	return _loading > 0.0


func _finish_loading() -> void:
	_loading = 0.0
	ammo = max_ammo
	_pose(0.0)


func _guard(delta: float) -> void:
	if kind != "mender":
		super(delta)


func _process(delta: float) -> void:
	var swing := sin(_rolled * 4.5) * clampf(speed / 2.0, 0.0, 1.0) * 0.7
	for i in _legs.size():
		_legs[i].rotation.x = swing if i == 0 else -swing
	if kind == "mender" and not preview:
		_mend(delta)
	if max_ammo > 0 and not preview:
		_load(delta)


## Counts down the loading, and starts it early when there is nothing to shoot at.
func _load(delta: float) -> void:
	_quiet += delta
	if is_loading():
		_loading -= delta
		if _loading <= 0.0:
			_finish_loading()
		else:
			_pose(1.0 - _loading / load_time)
	elif ammo < max_ammo and _quiet > TOP_UP_AFTER:
		_loading = load_time
	_ammo_bar.visible = ammo < max_ammo or _marker.visible
	var filled := ammo
	if is_loading():
		filled = maxi(ammo, int((1.0 - _loading / load_time) * (max_ammo + 1)))
	_ammo_bar.show_ammo(filled, is_loading())


## The loading animation, from 0 to 1: tip the gun up, throw away the old block of
## ammo, push in a new one, and lower the gun again.
func _pose(t: float) -> void:
	var tip := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.85, 1.0, t))
	_barrel.rotation.x = tip * 0.6
	_turret.position.y = 0.7 - tip * 0.12
	var away := smoothstep(0.15, 0.4, t) * (1.0 - smoothstep(0.5, 0.8, t))
	_fresh.position = _fresh_home + Vector3(-0.7, -0.35, 0.1) * away
	_fresh.visible = t < 0.38 or t > 0.5
	_left_arm.position = Vector3(-0.45, 0.42, -0.2) + Vector3(-0.2, -0.2, 0.15) * away
	_left_arm.rotation.x = away * 0.9


func _mend(delta: float) -> void:
	var busy := false
	for friend in get_tree().get_nodes_in_group(team):
		if friend == self or not friend is CharacterBody3D:
			continue
		if friend.health < friend.max_health and global_position.distance_to(friend.global_position) < HEAL_RANGE:
			friend.heal(HEAL_SPEED * delta)
			busy = true
	_halo.rotation.y += delta * (5.0 if busy else 0.8)
	_halo.scale = Vector3.ONE * (1.4 if busy else 1.0)


func _build() -> void:
	var friendly := team == "player" and not has_meta("ally") # allies keep their own colors
	var teal := Team.paint() if friendly else _material(body)
	var sand := _material(Color("d8b983"))
	var coral := _material(Color("f2704e") if friendly else Color("2e2936"))
	var dark := _material(Color("2b3038"))
	var skin := _material(Color("b98563") if friendly else Color("a79fb3"))
	var mint := _material(Color("8fe3d0") if friendly else accent, 1.2)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.18, 0.7, 0)
		add_child(leg)
		_mesh(leg, Vector3(0.26, 0.7, 0.3), dark, Vector3(0, -0.35, 0))
		_legs.append(leg)

	_turret = Node3D.new() # everything above the legs turns to aim
	_turret.position.y = 0.7
	add_child(_turret)
	_mesh(_turret, Vector3(0.75, 0.7, 0.42), sand if kind == "mender" else teal, Vector3(0, 0.35, 0))
	_mesh(_turret, Vector3(0.48, 0.45, 0.45), skin, Vector3(0, 0.93, 0))
	for side in [-1.0, 1.0]:
		var arm := _mesh(_turret, Vector3(0.2, 0.22, 0.6), sand, Vector3(side * 0.45, 0.42, -0.2))
		if side < 0.0:
			_left_arm = arm
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.42, -1.1)
	_turret.add_child(_muzzle)
	match kind:
		"sprout": # leaf-topped cap and a short blaster
			_mesh(_turret, Vector3(0.6, 0.18, 0.6), coral, Vector3(0, 1.22, 0))
			_mesh(_turret, Vector3(0.12, 0.3, 0.3), mint, Vector3(0, 1.45, 0))
			_mesh(_barrel, Vector3(0.16, 0.2, 0.9), dark, Vector3(0, 0.42, -0.6))
			_fresh = _mesh(_barrel, Vector3(0.22, 0.34, 0.24), mint, Vector3(-0.06, 0.36, -0.65))
		"lobber": # wide hat and a fat tube
			_mesh(_turret, Vector3(0.85, 0.12, 0.85), coral, Vector3(0, 1.2, 0))
			_mesh(_turret, Vector3(0.5, 0.2, 0.5), coral, Vector3(0, 1.35, 0))
			_mesh(_barrel, Vector3(0.38, 0.38, 1.2), dark, Vector3(0, 0.45, -0.5))
			_mesh(_barrel, Vector3(0.46, 0.46, 0.2), sand, Vector3(0, 0.45, -1.1))
			_fresh = _mesh(_barrel, Vector3(0.34, 0.34, 0.34), mint, Vector3(-0.12, 0.5, -0.6))
			_mesh(_turret, Vector3(0.55, 0.6, 0.35), dark, Vector3(0, 0.4, 0.38))
		"mender": # glowing pack and a floating ring of blocks
			_mesh(_turret, Vector3(0.55, 0.16, 0.55), teal, Vector3(0, 1.22, 0))
			_mesh(_turret, Vector3(0.5, 0.55, 0.3), mint, Vector3(0, 0.38, 0.35))
			_mesh(_barrel, Vector3(0.3, 0.3, 0.3), mint, Vector3(0, 0.42, -0.6))
	if _fresh:
		_fresh_home = _fresh.position
	_halo = Node3D.new()
	_halo.position.y = 2.3
	add_child(_halo)
	if kind == "mender":
		for i in 4:
			_mesh(_halo, Vector3(0.14, 0.14, 0.14), mint, Vector3(0.4, 0, 0).rotated(Vector3.UP, i * PI / 2.0))

	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	for i in 4:
		_mesh(_marker, Vector3(0.4, 0.08, 0.14), mint, Vector3(0, 0.1, 0.8).rotated(Vector3.UP, i * PI / 2.0))

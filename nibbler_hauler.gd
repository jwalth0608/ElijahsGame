extends "res://cobble_tank.gd"
## The Nibbler: digs ore, carries it to the nearest refinery and turns it into money.
## Works by itself. If you send it somewhere, it goes back to work once it arrives.

signal delivered(amount: float)

const CAPACITY := 200.0
const DIG_SPEED := 45.0
const UNLOAD_SPEED := 110.0

var cargo := 0.0

var _ore: Node3D
var _ordered := false
var _delivering := false
var _jaw: Node3D
var _cargo: Node3D
var _chew := 0.0


func _init() -> void:
	max_health = 150.0
	health = max_health
	max_speed = 7.5


func drive_to(point: Vector3) -> void:
	_ordered = true
	_start_driving(point)


## It has no gun.
func attack(_enemy: Node3D) -> void:
	pass


func fire() -> bool:
	return false


func _guard(_delta: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	super(delta)
	if preview:
		return
	if _ordered and driving:
		return
	_ordered = false
	if cargo >= CAPACITY:
		_delivering = true
	elif cargo <= 0.0:
		_delivering = false
	if _delivering:
		_deliver(delta)
	else:
		_dig(delta)
	_cargo.visible = cargo > 1.0
	_cargo.scale.y = maxf(cargo / CAPACITY, 0.05)


func _dig(delta: float) -> void:
	if not is_instance_valid(_ore) or _ore.amount < 5.0:
		_ore = _find_ore()
	if _ore == null:
		if cargo > 0.0:
			_delivering = true
		return
	if not _arrive(_ore.global_position, 3.4):
		return
	cargo += _ore.take(minf(DIG_SPEED * delta, CAPACITY - cargo))
	if CAPACITY - cargo < 0.01:
		cargo = CAPACITY
	_chew += delta * 9.0
	_jaw.rotation.x = absf(sin(_chew)) * 0.5


func _deliver(delta: float) -> void:
	var refinery := _find_refinery()
	if refinery == null:
		return
	if not _arrive(refinery.to_global(Vector3(0, 0, 6.5)), 4.0):
		return
	var amount := minf(UNLOAD_SPEED * delta, cargo)
	cargo -= amount
	delivered.emit(amount)
	if team == "player":
		preload("res://sfx.gd").play("coin", global_position)




## True once close enough; otherwise keeps driving there.
func _arrive(point: Vector3, near: float) -> bool:
	var gap := point - global_position
	if Vector2(gap.x, gap.z).length() < near:
		driving = false
		return true
	if not driving:
		_start_driving(point)
	return false


## It cannot swim, so only things on the same island count.
func _can_reach(thing: Node3D) -> bool:
	for water in get_tree().get_nodes_in_group("water"):
		if water.land_at(thing.global_position) != water.land_at(global_position):
			return false
	return true


## The lump with ore left that makes the shortest round trip.
func _find_ore() -> Node3D:
	var refinery := _find_refinery()
	var best: Node3D = null
	var shortest := INF
	for lump in get_tree().get_nodes_in_group("ore"):
		if lump.amount < 40.0 or not _can_reach(lump):
			continue
		var trip := global_position.distance_to(lump.global_position)
		if refinery:
			trip += refinery.global_position.distance_to(lump.global_position)
		if trip < shortest:
			shortest = trip
			best = lump
	return best


func _find_refinery() -> Node3D:
	var best: Node3D = null
	var nearest := INF
	for refinery in get_tree().get_nodes_in_group("refinery"):
		if not _can_reach(refinery):
			continue
		var gap := global_position.distance_to(refinery.global_position)
		if gap < nearest:
			nearest = gap
			best = refinery
	return best


func _build() -> void:
	var teal := Team.paint()
	var sand := _material(Color("d8b983"))
	var coral := _material(Color("f2704e"))
	var dark := _material(Color("2b3038"))
	var steel := _material(Color("59636e"))
	var amber := _material(Color("ffb02e"), 0.5)

	for side in [-1.0, 1.0]:
		_mesh(self, Vector3(0.7, 0.8, TRACK_LENGTH), dark, Vector3(side * 1.1, 0.45, 0))
		for i in CLEATS:
			_cleats.append(_mesh(self, Vector3(0.78, 0.9, 0.16), steel, Vector3(side * 1.1, 0.45, 0)))
	_mesh(self, Vector3(1.7, 0.4, 3.8), sand, Vector3(0, 0.9, 0))
	# Open bin at the back, with the ore showing inside.
	for side in [-1.0, 1.0]:
		_mesh(self, Vector3(0.2, 1.1, 2.4), coral, Vector3(side * 1.05, 1.6, 0.8))
	_mesh(self, Vector3(2.3, 1.1, 0.2), coral, Vector3(0, 1.6, 2.0))
	_mesh(self, Vector3(2.3, 1.3, 0.2), coral, Vector3(0, 1.7, -0.4))
	_cargo = Node3D.new()
	_cargo.position = Vector3(0, 1.1, 0.8)
	add_child(_cargo)
	_mesh(_cargo, Vector3(1.9, 1.1, 2.2), amber, Vector3(0, 0.55, 0))
	# Cab with two square eyes, and a toothed jaw that chews the ore.
	_mesh(self, Vector3(1.7, 1.0, 1.0), teal, Vector3(0, 1.6, -1.0))
	for side in [-1.0, 1.0]:
		_mesh(self, Vector3(0.45, 0.4, 0.1), amber, Vector3(side * 0.45, 1.75, -1.53))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, 0.8, -1.8)
	add_child(_jaw)
	_mesh(_jaw, Vector3(2.4, 0.3, 0.9), steel, Vector3(0, -0.2, -0.4))
	for i in 4:
		_mesh(_jaw, Vector3(0.3, 0.45, 0.3), sand, Vector3(-0.9 + i * 0.6, 0.0, -0.85))

	# The tank code expects these, but a Nibbler has no gun.
	_turret = Node3D.new()
	add_child(_turret)
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_muzzle = Node3D.new()
	_turret.add_child(_muzzle)
	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	for x in [-1.9, 1.9]:
		for z in [-2.9, 2.5]:
			_mesh(_marker, Vector3(0.5, 0.1, 0.5), _material(Color("8fe3d0"), 1.5), Vector3(x, 0.15, z))
	_roll_tracks(0.0)

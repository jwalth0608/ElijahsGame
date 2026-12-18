extends "res://blocky_boat.gd"
## The Otter Ferry: a flat boat with no gun that carries people, tanks and your packed-up
## truck over the water. Your things ride on its deck. With the ferry picked, click your
## units or truck to load them, and click land to drop everyone off there.
## Taking the truck along is how you move your base to another island.

const Truck := preload("res://pangolin_truck.gd")
const Person := preload("res://blocky_person.gd")
const Commander := preload("res://commander.gd")
const ROOM := 8 ## A person takes 1, a vehicle 2, the truck 4.
const BOARD_RANGE := 11.0 ## Things this close to the ferry step aboard.
const DECK := 1.15
const ISLAND_SIZE := 15.0 ## How big the islands it raises are.
const ISLAND_COST := 1500

var cargo: Array = []
var board_range := BOARD_RANGE ## The raft stays further out, so it reaches further.
var room := ROOM ## The raft has a different amount.
var cargo_z := 0.0 ## Where on the deck the riders stand.
var _waiting: Array = []
var _drop_at = null # where it is taking everyone, or null
var _saved := {} # collision layers of what is on board
var _deck: Node3D
var _call_again := 0.0


func _init() -> void:
	super(false)
	max_health = 240.0
	health = max_health
	damage = 0.0
	attack_range = 0.0
	gun_reach = 0.0
	max_speed = 8.5
	turn_speed = 1.4
	body_size = Vector3(4.6, 1.6, 9.4)


func _ready() -> void:
	super()
	if not preview:
		died.connect(_sink)


## How much room something takes on the deck.
static func size_of(node: Node) -> int:
	if node is Truck:
		return 4
	if node is Person:
		return 1
	return 2


func room_left() -> int:
	var used := 0
	for node in cargo + _waiting:
		if is_instance_valid(node):
			used += size_of(node)
	return room - used


## Calls something aboard. Gives back a problem, or "" when it is on its way.
func board(node: Node3D) -> String:
	if cargo.has(node) or _waiting.has(node):
		return ""
	if node.is_in_group("boat"):
		return "Boats cannot ride on the ferry."
	if node is Truck and node.state != Truck.State.DRIVING:
		return "Pack up your truck first (press F)."
	if size_of(node) > room_left():
		return "The ferry is full. Click land to drop everyone off."
	_waiting.append(node)
	_drop_at = null
	drive_to(node.global_position) # sails over to pick it up
	if node.has_method("drive_to") and not node is Commander:
		node.drive_to(global_position)
	return ""


## Sails to the land near this spot and lets everyone off. Gives back what to tell you.
func drop_off(point: Vector3) -> String:
	if cargo.is_empty():
		return "The ferry is empty. Click your units or packed truck to load them."
	_waiting.clear()
	_drop_at = point
	if Vector2(point.x - global_position.x, point.z - global_position.z).length() > 2.0:
		drive_to(point)
	return "Sailing there to drop everyone off."


# No gun.
func attack(_enemy: Node3D) -> void:
	pass


func fire() -> bool:
	return false


func _guard(_delta: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	super(delta)
	_call_again -= delta
	for node in _waiting.duplicate():
		if not is_instance_valid(node) or not node.is_inside_tree():
			_waiting.erase(node)
			continue
		var gap := Vector2(node.global_position.x - global_position.x, node.global_position.z - global_position.z).length()
		if gap < board_range + (4.0 if node is Truck else 0.0):
			_take(node)
		elif _call_again <= 0.0 and "driving" in node and not node.driving and not node is Commander:
			node.drive_to(global_position)
	if _call_again <= 0.0:
		_call_again = 1.0
		_go_to_nearest_waiting()
	if _drop_at != null and not driving:
		_drop_all()


## Sails up to the shore beside whoever is waiting, closest first.
func _go_to_nearest_waiting() -> void:
	if _waiting.is_empty() or driving:
		return
	var nearest: Node3D = null
	for node in _waiting:
		if is_instance_valid(node) and (nearest == null or node.global_position.distance_to(global_position) < nearest.global_position.distance_to(global_position)):
			nearest = node
	if nearest and nearest.global_position.distance_to(global_position) > board_range - 2.0:
		drive_to(nearest.global_position)


func _take(node: Node3D) -> void:
	_waiting.erase(node)
	get_tree().call_group("build_panel", "let_go", node)
	_saved[node] = [node.collision_layer, node.collision_mask]
	node.collision_layer = 0
	node.collision_mask = 0
	node.set_physics_process(false)
	if "driving" in node:
		node.driving = false
	node.speed = 0.0
	if node is Commander and node.riding:
		node.hop_off()
	node.reparent(_deck)
	cargo.append(node)
	_arrange()
	Sfx.play("unfold", global_position)
	get_tree().call_group("build_panel", "_say", "%s is on the ferry. Click land to drop it off." % _name_of(node))


## Lines everything up along the deck.
func _arrange() -> void:
	var lengths := {1: 1.1, 2: 4.4, 4: 5.4}
	var used := 0.0
	for node in cargo:
		used += lengths[size_of(node)]
	var z := cargo_z - used / 2.0
	var person := 0
	for node in cargo:
		var length: float = lengths[size_of(node)]
		var x := 0.0
		if node is Person:
			x = -0.8 if person % 2 == 0 else 0.8
			person += 1
		node.position = Vector3(x, DECK, z + length / 2.0)
		node.rotation = Vector3.ZERO
		z += length


func _drop_all() -> void:
	var target: Vector3 = _drop_at
	_drop_at = null
	var land = _land_near(target)
	if land == null:
		get_tree().call_group("build_panel", "_say", "No land close to the ferry. Sail nearer to the shore.")
		return
	var shore: Vector3 = land
	var inland := Vector3(shore.x - global_position.x, 0, shore.z - global_position.z).normalized()
	var i := 0
	for node in cargo.duplicate():
		if not is_instance_valid(node):
			continue
		var spot := shore + inland * 2.0 + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * (3.5 * sqrt(i) if i > 0 else 0.0)
		if node is Truck:
			spot = shore + inland * 10.0 # well in, with room to unfold
		elif size_of(node) > 1:
			spot += inland * 3.0 # big things a bit further in
		_put(node, spot)
		i += 1
	cargo.clear()
	Sfx.play("unfold", global_position)
	get_tree().call_group("build_panel", "_say", "Everyone is off the ferry.")


func _put(node: Node3D, spot: Vector3) -> void:
	var level := get_parent()
	node.reparent(level)
	var above := spot + Vector3.UP * 30.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 60.0, GROUND_LAYER))
	node.global_position = Vector3(spot.x, hit.position.y + 0.1 if not hit.is_empty() else global_position.y + 0.5, spot.z)
	var layers: Array = _saved.get(node, [UNIT_LAYER, GROUND_LAYER | UNIT_LAYER | SHORE_LAYER])
	_saved.erase(node)
	node.collision_layer = layers[0]
	node.collision_mask = layers[1]
	node.set_physics_process(true)
	node.speed = 0.0
	if "velocity" in node:
		node.velocity = Vector3.ZERO


## The first dry ground from the ferry towards the target, or anywhere near when the
## target is the ferry itself.
func _land_near(target: Vector3):
	var water := _water()
	if water == null:
		return null
	var ways := []
	var toward := Vector3(target.x - global_position.x, 0, target.z - global_position.z)
	if toward.length() > 2.0:
		ways.append(toward.normalized())
	for i in 16:
		ways.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0))
	for way in ways:
		for step in range(2, 30):
			var spot: Vector3 = global_position + way * float(step)
			if not water.contains(spot, -1.5): # dry, with a little room
				return spot
	return null


func _water() -> Node3D:
	return get_tree().get_first_node_in_group("water")


## Lost at sea: everyone on board goes down with it, except you and your truck,
## who make it back to the shore.
func _sink() -> void:
	var shore = _land_near(global_position)
	for node in cargo.duplicate():
		if not is_instance_valid(node):
			continue
		if (node is Truck or node is Commander) and shore != null:
			_put(node, shore)
		elif node.has_method("take_hit"):
			node.set_meta("iron_until", 0)
			node.take_hit(node.health + 1000.0)
	cargo.clear()


## The island maker: raises a new island just ahead of the ferry. Gives back what to tell you.
func raise_island() -> String:
	var water := _water()
	if water == null or not water.has_method("raise_island"):
		return "There is no sea here."
	var ahead := -global_transform.basis.z
	ahead.y = 0.0
	var radius := ISLAND_SIZE
	var spot := global_position + ahead.normalized() * (radius + 9.0)
	var problem: String = water.raise_island(spot, radius)
	if problem != "":
		return problem
	Sfx.play("splash", spot)
	Sfx.play("build", spot)
	return "A new island rose out of the sea!"


func _name_of(node: Node) -> String:
	if node is Truck:
		return "Your truck"
	if node is Commander:
		return "You"
	return "Your unit"


func _build() -> void:
	var teal := Team.paint()
	var sand := _material(Color("d8b983"))
	var wood := _material(Color("9a6b45"))
	var dark := _material(Color("2b3038"))
	var coral := _material(Color("f2704e"))
	var glass := _material(Color("9be8f0"), 0.3)
	var foam := _material(Color("e4f4f2"))
	_hull = Node3D.new()
	add_child(_hull)
	_turret = Node3D.new() # it has no gun, but the tank code wants these
	_hull.add_child(_turret)
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_muzzle = Node3D.new()
	_turret.add_child(_muzzle)
	_wake = Node3D.new()
	add_child(_wake)
	_deck = Node3D.new()
	_deck.name = "Deck"
	_hull.add_child(_deck)

	# A wide flat barge with low rails, ramps at both ends and a little cabin at the side.
	_mesh(_hull, Vector3(4.4, 0.8, 9.0), teal, Vector3(0, 0.45, 0))
	_mesh(_hull, Vector3(4.6, 0.12, 9.2), wood, Vector3(0, 0.95, 0))
	for side in [-1.0, 1.0]:
		_mesh(_hull, Vector3(0.2, 0.35, 8.6), sand, Vector3(side * 2.2, 1.2, 0))
		_mesh(_hull, Vector3(3.6, 0.15, 0.9), sand, Vector3(0, 0.85, side * 4.9)) # ramps
		_mesh(_hull, Vector3(0.5, 0.25, 0.5), coral, Vector3(side * 2.1, 0.5, -4.6))
	_mesh(_hull, Vector3(0.9, 1.3, 1.4), sand, Vector3(2.6, 1.5, 2.6))
	_mesh(_hull, Vector3(0.1, 0.4, 1.1), glass, Vector3(2.15, 1.7, 2.6))
	_mesh(_hull, Vector3(1.0, 0.15, 1.6), dark, Vector3(2.6, 2.2, 2.6))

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

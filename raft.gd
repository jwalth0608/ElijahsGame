extends "res://ferry.gd"
## The Lily Raft: a big, slow floating base. You can build one building on its back half
## (pick a building and point at the raft), and it carries units on the front half like
## the ferry: click your units to load them, click land to drop them off.

const BUILD_Z := 3.4 ## Where the building stands on the deck.
const MAX_SIZE := 8.0 ## The biggest building that fits.
const SHORE_ROOM := 9.0 ## It is wide, so it keeps further from the shore.

var building: Node3D


func _init() -> void:
	super()
	max_health = 520.0
	health = max_health
	max_speed = 4.0
	turn_speed = 0.7
	body_size = Vector3(12.0, 1.4, 15.0)
	room = 6
	board_range = 17.0
	cargo_z = -4.6


func _ready() -> void:
	super()
	if not preview:
		add_to_group("raft")


## Where a building goes, in the world.
func build_spot() -> Vector3:
	return _deck.to_global(Vector3(0, DECK, BUILD_Z))


## Empty text when a building this size can go on the raft.
func why_not(size: Vector3) -> String:
	if is_instance_valid(building):
		return "This raft already has a building on it."
	if maxf(size.x, size.z) > MAX_SIZE:
		return "That is too big for a raft."
	return ""


## Takes a new building onto the deck; from now on it floats along.
func carry(new_building: Node3D) -> void:
	building = new_building
	new_building.reparent(_deck)
	new_building.position = Vector3(0, DECK, BUILD_Z)
	new_building.rotation = Vector3.ZERO
	add_collision_exception_with(new_building)
	if new_building.has_signal("destroyed"):
		new_building.destroyed.connect(func(): building = null)


func drive_to(point: Vector3) -> void:
	var water := lake()
	_target = null
	_start_driving(water.nearest_water(point, SHORE_ROOM) if water else point)


func _sink() -> void:
	super()
	if is_instance_valid(building) and building.has_method("take_hit"):
		building.take_hit(100000.0)


func _build() -> void:
	var leaf := _material(Color("4f9a4a"))
	var leaf_dark := _material(Color("3b7a3a"))
	var wood := _material(Color("9a6b45"))
	var sand := _material(Color("d8b983"))
	var pink := _material(Color("f29ac0"))
	var teal := Team.paint()
	var foam := _material(Color("e4f4f2"))
	_hull = Node3D.new()
	add_child(_hull)
	_turret = Node3D.new() # no gun, but the tank code wants these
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

	# A giant lily pad made of blocks, with a plank floor and your color on the edge.
	_mesh(_hull, Vector3(12.0, 0.7, 13.0), leaf, Vector3(0, 0.4, 0))
	_mesh(_hull, Vector3(10.0, 0.7, 15.0), leaf, Vector3(0, 0.4, 0))
	_mesh(_hull, Vector3(1.2, 0.72, 3.0), leaf_dark, Vector3(0, 0.42, 6.4)) # the notch of the pad
	_mesh(_hull, Vector3(10.6, 0.12, 13.6), wood, Vector3(0, 0.82, 0))
	for side in [-1.0, 1.0]:
		_mesh(_hull, Vector3(0.25, 0.3, 12.0), teal, Vector3(side * 5.6, 1.0, 0))
		_mesh(_hull, Vector3(3.0, 0.15, 0.9), sand, Vector3(side * 2.6, 0.85, -7.3)) # ramps
	for x in [-4.6, 4.6]:
		_mesh(_hull, Vector3(0.6, 0.5, 0.6), pink, Vector3(x, 1.2, -6.2)) # flowers
		_mesh(_hull, Vector3(0.3, 0.3, 0.3), sand, Vector3(x, 1.55, -6.2))

	var wide := body_size.x * 0.5
	for side in [-1.0, 1.0]:
		var trail := _mesh(_wake, Vector3(0.4, 0.08, 5.0), foam, Vector3(side * wide * 0.9, 0.16, body_size.z * 0.5 + 1.5))
		trail.rotation.y = side * 0.22
	_mesh(_wake, Vector3(wide, 0.08, 2.4), foam, Vector3(0, 0.15, body_size.z * 0.5 + 0.6))

	_marker = Node3D.new()
	_marker.visible = false
	add_child(_marker)
	var glow := _material(Color("8fe3d0"), 1.5)
	for x in [-wide - 0.6, wide + 0.6]:
		for z in [-body_size.z * 0.55, body_size.z * 0.55]:
			_mesh(_marker, Vector3(0.6, 0.12, 0.6), glow, Vector3(x, 0.2, z))

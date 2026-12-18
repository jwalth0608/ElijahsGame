extends Node3D
## Prepares the map for the number of bots picked in the menu: places their bases in a
## ring around you, and grows the island, grass and boat range to match.

const EnemyBase := preload("res://enemy_base.gd")
const SmallIsland := preload("res://small_island.gd")
const Team := preload("res://team_style.gd")
const NEXT_TO_YOU := -1 ## For ally_start: the ally base goes beside yours.
const MAX_BOTS := 6
const RING := 75.0 ## How far each base is from your start with two or more bots.
const BOTS := [
	{"name": "Gloam", "body": Color("5d3c7d"), "accent": Color("b6f03c")},
	{"name": "Thistle", "body": Color("7d2f4e"), "accent": Color("ff7ab8")},
	{"name": "Frost", "body": Color("2f4a8a"), "accent": Color("5fd0ff")},
	{"name": "Dune", "body": Color("75692a"), "accent": Color("ffe45c")},
	{"name": "Ash", "body": Color("5a5a66"), "accent": Color("ffffff")},
	{"name": "Fern", "body": Color("2f6b3a"), "accent": Color("7dff8a")},
]

@export var first_base_path: NodePath
@export var truck_path: NodePath
@export var sea_path: NodePath
@export var scatter_path: NodePath
@export var panel_path: NodePath
@export var far_ore_path: NodePath


## The choice is kept on the window, so it survives starting a new game.
static func chosen(tree: SceneTree) -> Dictionary:
	return tree.root.get_meta("match", {"bots": 1, "mode": ""})


static func choose(tree: SceneTree, bots: int, mode: String) -> void:
	tree.root.set_meta("match", {"bots": bots, "mode": mode})


## How many of the bots are on your side. Only when you play by yourself.
static func allies(tree: SceneTree) -> int:
	return tree.root.get_meta("allies", 0)


static func set_allies(tree: SceneTree, count: int) -> void:
	tree.root.set_meta("allies", count)


## Where you start: 0 is the big island, 1 and up a small one. Only when you play by yourself.
static func island(tree: SceneTree) -> int:
	return tree.root.get_meta("island", 0)


static func set_island(tree: SceneTree, number: int) -> void:
	tree.root.set_meta("island", number)


## Where your allies start: 0 is their usual spot, NEXT_TO_YOU beside you, 1 and up a small island.
## Picked by you, or online by whoever starts the game.
static func ally_start(tree: SceneTree) -> int:
	return tree.root.get_meta("ally_start", 0)


static func set_ally_start(tree: SceneTree, where: int) -> void:
	tree.root.set_meta("ally_start", where)


## The small islands, in order.
static func islands(tree: SceneTree) -> Array:
	var sea := tree.get_first_node_in_group("water")
	return sea.get_children().filter(func(node): return node is SmallIsland) if sea else []


# Runs before the map pieces measure the ground, which they do a moment later.
func _ready() -> void:
	var count: int = clampi(chosen(get_tree()).bots, 1, MAX_BOTS)
	var first: EnemyBase = get_node(first_base_path)
	_dress(first, 0)
	if count > 1:
		_spread_out(count, first)
	get_node(sea_path).place_islands() # the small islands make room for a bigger big one
	_start_on_island()
	_place_allies()


## Moves your allies to where the menu says.
func _place_allies() -> void:
	var where := ally_start(get_tree())
	var bases := get_tree().get_nodes_in_group("bots")
	var friends := bases.filter(func(base): return base.ally)
	if where == 0 or friends.is_empty() or Team.guest:
		return
	var you: Vector3 = get_node(truck_path).global_position
	var isles := islands(get_tree())
	# Beside you means on the side away from the enemies.
	var middle := Vector3.ZERO
	var foes := bases.filter(func(base): return not base.ally)
	for foe in foes:
		middle += foe.global_position / foes.size()
	var away := you - middle
	away.y = 0.0
	away = away.normalized() if away.length() > 1.0 else Vector3.BACK
	for i in friends.size():
		var base: Node3D = friends[i]
		var spot: Vector3
		if where > 0 and not isles.is_empty():
			spot = isles[(where - 1 + i) % isles.size()].global_position # one island each
		else:
			var side := (i - (friends.size() - 1) / 2.0) * 34.0
			spot = you + away * 42.0 + away.cross(Vector3.UP) * side
		var way := spot - you
		way.y = 0.0
		# The gate (+Z) looks at you.
		base.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), Vector3(spot.x, base.global_position.y, spot.z))


## Drives your truck to the small island picked in the menu.
func _start_on_island() -> void:
	var number := island(get_tree())
	var isles := islands(get_tree())
	if number < 1 or number > isles.size() or Team.guest:
		return
	var isle: Node3D = isles[number - 1]
	var truck: Node3D = get_node(truck_path)
	var spot := isle.to_global(Vector3(0, 0, isle.radius * 0.3)) # the ore is on the other side
	truck.global_position = Vector3(spot.x, truck.global_position.y, spot.z)


func _spread_out(count: int, first: EnemyBase) -> void:
	var center: Vector3 = get_node(truck_path).global_position
	center.y = first.global_position.y
	var start := Vector3(-30, 0, -55).normalized()
	for i in count:
		var base := first
		if i > 0:
			base = EnemyBase.new()
			base.scatter_path = get_node(scatter_path).get_path()
			base.panel_path = get_node(panel_path).get_path()
			_dress(base, i)
			# The last ones are your allies, but never in an online game.
			base.ally = not Team.guest and i >= count - allies(get_tree())
		var way := start.rotated(Vector3.UP, TAU * i / count)
		# The gate (+Z) looks at you.
		base.transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), center + way * RING)
		if i > 0:
			add_child(base)

	var size := RING + 26.0
	var sea := get_node(sea_path)
	sea.global_position = center
	sea.half_size = Vector2(size, size)
	var scatter := get_node(scatter_path)
	scatter.grass_count = int(scatter.grass_count * pow(size / scatter.radius, 2.0))
	scatter.radius = size
	get_node(panel_path).boat_radius = size + 45.0
	# Keep the far ore field out of the bases: between the first two, closer to you.
	get_node(far_ore_path).global_position = center + start.rotated(Vector3.UP, PI / count) * 36.0


func _dress(base: EnemyBase, index: int) -> void:
	base.bot_name = BOTS[index].name
	base.body = BOTS[index].body
	base.accent = BOTS[index].accent

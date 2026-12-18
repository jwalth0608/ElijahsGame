@tool
extends Node3D
## A Gloam base that plays like you do: it earns credits, builds up and repairs its
## walls and turrets, and sends crawlers, soldiers and dogs, which go for your people
## first. The gate faces +Z. Destroy the core to win.

signal defeated

const Part := preload("res://enemy_part.gd")
const Crawler := preload("res://gloam_crawler.gd")
const Tank := preload("res://cobble_tank.gd")
const Person := preload("res://blocky_person.gd")
const Dog := preload("res://blocky_dog.gd")
const GROUND_LAYER := 1
const HALF := 14.0
const COSTS := {"vat": 200, "pit": 300, "spitter": 250, "pillar": 60, "wall": 40}
## What it sends, in this order, over and over. "max_crawlers" counts all of them.
const RAIDERS := ["crawler", "sprout", "dog"]
const RAIDER_COSTS := {"crawler": 250, "sprout": 150, "dog": 150}
const SEES_PEOPLE := 35.0 ## Attackers go for people this close before anything else.
## How the bot plays. Add a line here to make a new mode; the menu picks it up.
static var MODES := {
	"Peaceful": {"about": "Builds its base but never attacks you", "base_income": 8, "income_per_vat": 4,
			"think_time": 4.0, "rebuild_delay": 40.0, "first_crawler": 45.0, "crawler_every": 30.0, "max_crawlers": 0, "wave_size": 1},
	"Easy": {"about": "Slow builder, small attacks", "base_income": 8, "income_per_vat": 4,
			"think_time": 4.0, "rebuild_delay": 35.0, "first_crawler": 100.0, "crawler_every": 50.0, "max_crawlers": 2, "wave_size": 1},
	"Normal": {"about": "A fair fight", "base_income": 12, "income_per_vat": 6,
			"think_time": 2.5, "rebuild_delay": 20.0, "first_crawler": 60.0, "crawler_every": 30.0, "max_crawlers": 5, "wave_size": 2},
	"Hard": {"about": "Builds fast and attacks in big groups", "base_income": 24, "income_per_vat": 10,
			"think_time": 1.2, "rebuild_delay": 10.0, "first_crawler": 35.0, "crawler_every": 14.0, "max_crawlers": 9, "wave_size": 4},
}

## The menu overwrites these with the chosen mode from MODES.
@export var credits := 400
@export var base_income := 12
@export var income_per_vat := 6
@export var think_time := 2.5 ## Seconds between building decisions.
@export var rebuild_delay := 20.0 ## Seconds before a destroyed piece can be replaced.
@export var first_crawler := 45.0
@export var crawler_every := 30.0
@export var max_crawlers := 5
@export var wave_size := 2
@export var scatter_path: NodePath
@export var panel_path: NodePath

var core: Part
var over := false
var mode := "Normal"
var bot_name := "Gloam"
var body := Color("5d3c7d")
var accent := Color("b6f03c")
var ally := false ## On your side: it attacks the other bots instead of you.

## Places the base wants filled, most important first.
var _slots: Array[Dictionary] = []
var _crawlers: Array[Tank] = []
var _sent := 0
var _raiding := false
var _next_crawler := 0.0
var _clock := 0.0
var _think_timer: Timer
var _scatter: Node
var _panel: Node


## True once every bot has its base standing.
static func all_ready(tree: SceneTree) -> bool:
	var all := tree.get_nodes_in_group("bots")
	return not all.is_empty() and all.all(func(base): return base.core != null)


func _ready() -> void:
	add_to_group("bots")
	_scatter = get_node_or_null(scatter_path)
	_panel = get_node_or_null(panel_path)
	_next_crawler = first_crawler
	# Wait until the floor can be measured.
	await get_tree().physics_frame
	await get_tree().physics_frame
	core = _add("core", Vector3(0, 0, -4), 0.0, true)
	core.destroyed.connect(_on_core_destroyed)
	_plan()
	for i in 4: # a small base to begin with
		_fill(_slots[i], true)
	if Engine.is_editor_hint(): # only how it starts, so it can be seen in the editor
		preload("res://editor_label.gd").add(self, "Enemy base", 11.0)
		return
	if _scatter:
		while not _scatter.finished:
			await get_tree().process_frame
		_scatter.clear_area(global_position, HALF * 1.35)

	var earn := Timer.new()
	earn.timeout.connect(func(): credits += base_income + income_per_vat * _count("vat"))
	add_child(earn)
	earn.start(1.0)
	_think_timer = Timer.new()
	_think_timer.timeout.connect(_think)
	add_child(_think_timer)
	_think_timer.start(think_time)


## Can be called at any time, also in the middle of a game.
func set_mode(new_mode: String) -> void:
	mode = new_mode
	var settings: Dictionary = MODES.get(mode, MODES["Normal"])
	for key in settings:
		if key != "about":
			set(key, settings[key])
	_next_crawler = maxf(first_crawler, _clock + 5.0)
	if _think_timer:
		_think_timer.start(think_time)
	if max_crawlers == 0: # call off any attack
		_raiding = false
		for crawler in _crawlers:
			if is_instance_valid(crawler):
				crawler.drive_to(to_global(Vector3(0, 0, HALF + 8.0)))


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta


func _plan() -> void:
	_want("vat", Vector3(-8.5, 0, -7))
	_want("pit", Vector3(8.5, 0, -4))
	_want("spitter", Vector3(-HALF, 0, HALF))
	_want("spitter", Vector3(HALF, 0, HALF))
	_want("vat", Vector3(-8.5, 0, -1))
	for i in [1, -1, 2, -2, 3, -3]: # front wall, leaving the gate open
		_want("wall", Vector3(i * 3.95, 0, HALF))
	_want("spitter", Vector3(0, 0, -HALF))
	for i in [3, 2, 1, 0, -1, -2, -3]:
		_want("wall", Vector3(-HALF, 0, i * 3.95), PI / 2.0)
		_want("wall", Vector3(HALF, 0, i * 3.95), PI / 2.0)
	_want("pillar", Vector3(-HALF, 0, -HALF))
	_want("pillar", Vector3(HALF, 0, -HALF))
	for i in [-3, 3, -2, 2, -1, 1]:
		_want("wall", Vector3(i * 3.95, 0, -HALF))
	# Then it spreads outside the walls.
	_want("vat", Vector3(-21, 0, -4))
	_want("spitter", Vector3(-21, 0, 5))
	_want("vat", Vector3(21, 0, -4))
	_want("spitter", Vector3(21, 0, 5))


func _want(kind: String, spot: Vector3, turn := 0.0) -> void:
	_slots.append({"kind": kind, "spot": spot, "turn": turn, "part": null, "ready_at": 0.0})


## One decision: save for a crawler when one is due, otherwise fill the next empty slot.
func _think() -> void:
	if over:
		return
	_crawlers = _crawlers.filter(func(crawler): return is_instance_valid(crawler))
	_command_crawlers()
	if _clock >= _next_crawler and _count("pit") > 0 and _crawlers.size() < max_crawlers:
		if credits >= RAIDER_COSTS[RAIDERS[_sent % RAIDERS.size()]]:
			_build_crawler()
		return
	for slot in _slots:
		if is_instance_valid(slot.part) or _clock < slot.ready_at or not _is_free(slot):
			continue
		if credits >= COSTS[slot.kind]:
			credits -= COSTS[slot.kind]
			_fill(slot)
		return # cannot afford it yet, so save up


func _fill(slot: Dictionary, instant := false) -> void:
	var part := _add(slot.kind, slot.spot, slot.turn, instant)
	slot.part = part
	part.destroyed.connect(func(): slot.ready_at = _clock + rebuild_delay)
	if not instant and _scatter and _scatter.finished:
		_scatter.clear_area(part.global_position, 3.5)


func _add(kind: String, spot: Vector3, turn: float, instant: bool) -> Part:
	var part := Part.new()
	part.kind = kind
	part.instant = instant
	part.body = body
	part.accent = accent
	part.ally = ally
	part.bot_name = bot_name
	part.position = _on_ground(spot)
	part.rotation.y = turn
	add_child(part)
	return part


func _on_ground(spot: Vector3) -> Vector3:
	var above := to_global(spot) + Vector3.UP * 40.0
	var ray := PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 100.0, GROUND_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return spot if hit.is_empty() else to_local(hit.position)


## False while a unit or one of your buildings stands there.
func _is_free(slot: Dictionary) -> bool:
	var size: Vector3 = Part.CATALOG[slot.kind].size
	var turned := Basis(Vector3.UP, slot.turn)
	return _blockers(size, Transform3D(turned, _on_ground(slot.spot)), true).is_empty()


func _blockers(size: Vector3, local: Transform3D, ignore_parts: bool) -> Array:
	var box := BoxShape3D.new()
	box.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = global_transform * local.translated(Vector3.UP * (size.y / 2.0 + 0.3))
	query.collision_mask = Part.LAYER
	var found := get_world_3d().direct_space_state.intersect_shape(query, 16)
	return found.filter(func(hit): return not (ignore_parts and hit.collider is Part))


func _count(kind: String) -> int:
	var total := 0
	for slot in _slots:
		if slot.kind == kind and is_instance_valid(slot.part):
			total += 1
	return total


func _build_crawler() -> void:
	for x in [0.0, 5.0, -5.0, 10.0, -10.0]:
		var spot := _on_ground(Vector3(x, 0, HALF + 6.0))
		if not _blockers(Vector3(3.4, 2.0, 4.6), Transform3D(Basis(), spot), false).is_empty():
			continue
		var kind: String = RAIDERS[_sent % RAIDERS.size()]
		credits -= RAIDER_COSTS[kind]
		_sent += 1
		_next_crawler = _clock + crawler_every
		var crawler := _new_raider(kind)
		# Crawlers live beside the base, not inside it, so they move in world space.
		crawler.transform = global_transform * Transform3D(Basis(Vector3.UP, PI), spot + Vector3.UP * 0.2)
		get_parent().add_child(crawler)
		_crawlers.append(crawler)
		return


func _new_raider(kind: String) -> Tank:
	if kind == "crawler":
		var crawler := Crawler.new()
		crawler.body = body
		crawler.accent = accent
		crawler.shell_color = accent
		if ally:
			_join_you(crawler)
		return crawler
	var person: Person = Dog.new() if kind == "dog" else Person.new(kind)
	person.join_enemy(body, accent)
	if ally:
		_join_you(person)
	return person


## Raiders of an ally fight on your side, but keep their own colors.
func _join_you(raider: Tank) -> void:
	raider.team = "player"
	raider.foes = "enemy"
	raider.set_meta("ally", bot_name)


## Crawlers guard the gate until there are enough of them, then raid together.
func _command_crawlers() -> void:
	if _crawlers.is_empty() or max_crawlers == 0:
		_raiding = false
	elif not _raiding and _crawlers.size() >= wave_size and _nearest_target(global_position):
		_raiding = true
		if _panel:
			_panel.warn("Your ally %s is attacking the enemy!" % bot_name if ally else "%s is attacking!" % bot_name)
			if not ally:
				preload("res://sfx.gd").play("alarm")
	if not _raiding:
		return
	for crawler in _crawlers:
		if not (crawler.is_attacking() and crawler._target is Person):
			var prey := _nearest_person(crawler.global_position)
			if prey:
				crawler.attack(prey)
		if not crawler.is_attacking():
			var target := _nearest_target(crawler.global_position)
			if target:
				crawler.attack(target)


func _nearest_person(from: Vector3) -> Node3D:
	var best: Node3D = null
	var nearest := SEES_PEOPLE
	for node in get_tree().get_nodes_in_group(_foes()):
		var gap: float = from.distance_to(node.global_position)
		if node is Person and gap < nearest and _can_reach(from, node.global_position):
			nearest = gap
			best = node
	return best


func _foes() -> String:
	return "enemy" if ally else "player"


## Raiders cannot swim, so they leave things on the small islands alone.
func _can_reach(from: Vector3, to: Vector3) -> bool:
	for water in get_tree().get_nodes_in_group("water"):
		var land: int = water.land_at(to)
		if land > 0 and land != water.land_at(from):
			return false
	return true


func _nearest_target(from: Vector3) -> Node3D:
	var best: Node3D = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(_foes()):
		var gap: float = from.distance_to(node.global_position)
		if gap > 18.0 and (node.is_in_group("boat") or not _can_reach(from, node.global_position)):
			continue
		if gap < nearest:
			nearest = gap
			best = node
	return best


func _on_core_destroyed() -> void:
	over = true
	defeated.emit()
	if _panel and ally:
		_panel.announce("YOUR ALLY %s IS DOWN" % bot_name.to_upper())
	elif _panel:
		var left := get_tree().get_nodes_in_group("bots").filter(func(base): return not base.over and not base.ally).size()
		if left == 0:
			_panel.announce("%s DESTROYED\nYou win!" % bot_name.to_upper())
		else:
			_panel.announce("%s DESTROYED\n%d to go" % [bot_name.to_upper(), left])
	for crawler in _crawlers:
		if is_instance_valid(crawler):
			crawler.take_hit(INF)
	for slot in _slots:
		if is_instance_valid(slot.part):
			await get_tree().create_timer(0.08).timeout
		# It may have been shot during that pause, so check again.
		if is_instance_valid(slot.part) and slot.part.health > 0.0:
			slot.part.collapse()

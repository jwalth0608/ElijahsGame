@tool
extends StaticBody3D
## One piece of a Gloam base, made only of boxes. Set `kind` before adding it.

signal destroyed

const Shell := preload("res://blocky_shell.gd")
const HealthBar := preload("res://health_bar.gd")
const CATALOG := {
	"core": {"health": 400.0, "size": Vector3(8, 7, 8)},
	"spitter": {"health": 100.0, "size": Vector3(3, 4, 3)},
	"vat": {"health": 60.0, "size": Vector3(4, 3.5, 4)},
	"pit": {"health": 120.0, "size": Vector3(6, 3, 5)},
	"wall": {"health": 75.0, "size": Vector3(4, 2.6, 1.6)},
	"pillar": {"health": 100.0, "size": Vector3(2.4, 4, 2.4)},
}
var body := Color("5d3c7d")
var accent := Color("b6f03c")
const LAYER := 2

@export var attack_range := 22.0
@export var damage := 10.0
@export var reload_time := 1.8

var kind := "core"
var health := 100.0
var instant := false ## Skips the building animation.
var ally := false ## On your side: it shoots at the enemy instead of you.
var bot_name := ""

var _size := Vector3.ONE
var _bar: HealthBar
var _visual: Node3D
var _finished := false
var _head: Node3D
var _muzzle: Node3D
var _floater: Node3D
var _reload := 0.0
var _time := 0.0


func _ready() -> void:
	_size = CATALOG[kind].size
	if Engine.is_editor_hint(): # only its looks, so it can be seen in the editor
		_visual = Node3D.new()
		add_child(_visual)
		_build()
		return
	add_to_group("player" if ally else "enemy")
	if ally:
		set_meta("ally", bot_name)
	health = CATALOG[kind].health
	collision_layer = LAYER
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = _size
	shape.shape = box
	shape.position.y = _size.y / 2.0
	add_child(shape)
	_bar = HealthBar.new()
	_bar.height = _size.y + 1.2
	_bar.width = maxf(_size.x * 0.7, 2.0)
	add_child(_bar)
	_visual = Node3D.new()
	add_child(_visual)
	_build()
	if instant:
		_finished = true
	else:
		_visual.scale = Vector3(1.0, 0.02, 1.0)
		var tween := create_tween()
		tween.tween_property(_visual, "scale", Vector3.ONE, 2.0)
		tween.tween_callback(func(): _finished = true)
	_reload = randf() * reload_time


func aim_point() -> Vector3:
	return global_position + Vector3.UP * minf(_size.y * 0.5, 1.6)


func take_hit(amount: float) -> void:
	if health <= 0.0:
		return
	health -= amount
	_bar.show_health(health / CATALOG[kind].health)
	if ally and amount > 0.0:
		get_tree().call_group("build_panel", "under_attack", bot_name, global_position)
	if health <= 0.0:
		collapse()


func collapse() -> void:
	health = 0.0
	remove_from_group("player" if ally else "enemy")
	preload("res://sfx.gd").play("crash", global_position)
	for i in 3:
		Shell.burst(get_parent(), global_position + Vector3.UP * _size.y * (i + 0.5) / 3.0, 9, _size.x * 0.6, accent)
	destroyed.emit()
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	if _floater:
		_floater.position.y = 8.4 + sin(_time * 1.4) * 0.3
		_floater.rotation.y += delta * 0.8
	if _head and _finished and not Engine.is_editor_hint():
		_hunt(delta)


## Turrets track the nearest tank in range and lob cubes over the walls at it.
func _hunt(delta: float) -> void:
	_reload -= delta
	var target: Node3D = null
	var nearest := attack_range
	for tank in get_tree().get_nodes_in_group("enemy" if ally else "player"):
		var gap := global_position.distance_to(tank.global_position)
		if gap < nearest:
			nearest = gap
			target = tank
	if target == null:
		_head.rotation.y += delta * 0.4
		return
	var local := to_local(target.global_position)
	var off := wrapf(atan2(-local.x, -local.z) - _head.rotation.y, -PI, PI)
	_head.rotation.y += clampf(off, -2.5 * delta, 2.5 * delta)
	if _reload <= 0.0 and absf(off) < 0.15:
		_reload = reload_time
		var shell := Shell.new()
		get_parent().add_child(shell)
		shell.launch(_muzzle.global_position, target.global_position + Vector3.UP * 0.8, 2.5, damage, "enemy" if ally else "player", accent)


func _build() -> void:
	var coal := Shell.glow(Color("2e2936"), 0.0)
	var plum := Shell.glow(body, 0.0)
	var bone := Shell.glow(Color("a79fb3"), 0.0)
	var acid := Shell.glow(accent, 1.4)
	match kind:
		"core": # stepped tower with a floating cube
			for i in 4:
				var wide := 8.0 - i * 1.7
				_box(_visual, Vector3(wide, 1.8, wide), coal if i % 2 == 0 else plum, Vector3(0, 0.6 + i * 1.75, 0))
				for turn in 4:
					var face := _group(_visual, Vector3(0, 0.9 + i * 1.75, 0))
					face.rotation.y = turn * PI / 2.0
					_box(face, Vector3(wide * 0.3, 0.35, 0.1), acid, Vector3(0, 0, wide / 2.0))
			for x in [-3.3, 3.3]:
				for z in [-3.3, 3.3]:
					_box(_visual, Vector3(0.9, 3.6, 0.9), bone, Vector3(x, 1.8, z))
			_floater = _group(_visual, Vector3(0, 8.4, 0))
			_box(_floater, Vector3.ONE * 1.5, acid)
			_box(_floater, Vector3(2.3, 0.3, 2.3), plum)
		"spitter":
			_box(_visual, Vector3(3, 1.0, 3), coal, Vector3(0, 0.3, 0))
			_box(_visual, Vector3(1.9, 1.6, 1.9), plum, Vector3(0, 1.5, 0))
			_head = _group(_visual, Vector3(0, 2.9, 0))
			_box(_head, Vector3(2.0, 1.1, 2.0), coal)
			_box(_head, Vector3(0.9, 0.9, 1.1), bone, Vector3(0, 0.1, -1.4))
			_box(_head, Vector3(0.55, 0.55, 0.15), acid, Vector3(0, 0.1, -1.95))
			for x in [-0.8, 0.8]:
				_box(_head, Vector3(0.35, 0.9, 0.35), bone, Vector3(x, 0.8, 0.6))
			_muzzle = _group(_head, Vector3(0, 0.1, -2.2))
		"vat":
			_box(_visual, Vector3(4, 0.7, 4), coal, Vector3(0, 0.15, 0))
			_box(_visual, Vector3(3, 2.2, 3), plum, Vector3(0, 1.5, 0))
			_box(_visual, Vector3(2.4, 0.3, 2.4), acid, Vector3(0, 2.6, 0))
			for x in [-1.4, 1.4]:
				for z in [-1.4, 1.4]:
					_box(_visual, Vector3(0.6, 3.4, 0.6), bone, Vector3(x, 1.7, z))
		"pit":
			_box(_visual, Vector3(6, 0.8, 5), coal, Vector3(0, 0.2, 0))
			_box(_visual, Vector3(5.2, 1.8, 3.2), plum, Vector3(0, 1.4, -0.6))
			_box(_visual, Vector3(3.6, 0.7, 2.2), coal, Vector3(0, 2.6, -0.6))
			_box(_visual, Vector3(2.2, 1.4, 0.15), acid, Vector3(0, 1.2, 1.05))
			for x in [-1.5, 1.5]:
				_box(_visual, Vector3(0.6, 2.2, 0.7), bone, Vector3(x, 1.4, 1.2))
		"wall":
			_box(_visual, Vector3(4, 1.8, 1.4), coal, Vector3(0, 0.7, 0))
			for x in [-1.4, 0.0, 1.4]:
				_box(_visual, Vector3(0.9, 1.1, 1.6), plum, Vector3(x, 2.0, 0))
		"pillar":
			_box(_visual, Vector3(2.4, 3.2, 2.4), coal, Vector3(0, 1.4, 0))
			_box(_visual, Vector3(1.7, 0.8, 1.7), plum, Vector3(0, 3.3, 0))
			_box(_visual, Vector3(0.8, 0.5, 0.8), acid, Vector3(0, 3.9, 0))


func _group(parent: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO) -> void:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = material
	node.position = pos
	parent.add_child(node)

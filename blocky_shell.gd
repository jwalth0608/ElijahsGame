extends MeshInstance3D
## A flying cube that damages what it lands on, then bursts into little cubes.

const Team := preload("res://team_style.gd")
const Sfx := preload("res://sfx.gd")
const SPEED := 45.0

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _arc := 0.0
var _damage := 0.0
var _victims := ""
var _victim_id := 0
var _color := Color.WHITE
var _progress := 0.0


## `victims` is the group that can be hurt. Give `victim` for a direct hit; leave it
## out to hurt whatever is close to the landing spot, so a moving target can dodge.
func launch(from: Vector3, to: Vector3, arc: float, damage: float, victims: String, color: Color, victim: Node = null) -> void:
	_from = from
	_to = to
	_arc = arc
	_damage = damage
	_victims = victims
	_victim_id = victim.get_instance_id() if victim else 0
	_color = color
	mesh = BoxMesh.new()
	mesh.size = Vector3.ONE * 0.35
	material_override = glow(color, 2.0)
	global_position = from
	Sfx.play("shot", from)


func _process(delta: float) -> void:
	_progress += delta * SPEED / maxf(_from.distance_to(_to), 1.0)
	var t := minf(_progress, 1.0)
	global_position = _from.lerp(_to, t) + Vector3.UP * sin(t * PI) * _arc
	rotate_y(delta * 9.0)
	if t >= 1.0:
		_land()


func _land() -> void:
	Sfx.play("hit", _to)
	if Team.guest:
		burst(get_parent(), _to, 12, 1.6, _color)
		queue_free()
		return
	if _victim_id != 0:
		var victim := instance_from_id(_victim_id) as Node
		if victim and victim.is_in_group(_victims):
			victim.take_hit(_damage)
	else:
		for node in get_tree().get_nodes_in_group(_victims):
			if node.global_position.distance_to(_to) < 2.6:
				node.take_hit(_damage)
	burst(get_parent(), _to, 12, 1.6, _color)
	queue_free()


static func burst(parent: Node, at: Vector3, count: int, size: float, color: Color) -> void:
	var hot := glow(color, 1.5)
	var dust := glow(Color("8c7a63"), 0.0)
	for i in count:
		var cube := MeshInstance3D.new()
		cube.mesh = BoxMesh.new()
		cube.mesh.size = Vector3.ONE * randf_range(0.15, 0.35) * clampf(size, 0.5, 2.5)
		cube.material_override = hot if i % 2 == 0 else dust
		parent.add_child(cube)
		cube.global_position = at
		var push := Vector3(randf_range(-1, 1), randf_range(0.3, 1.4), randf_range(-1, 1)) * size
		var tween := cube.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(cube, "global_position", at + push, 0.6)
		tween.tween_property(cube, "rotation", Vector3(randf(), randf(), randf()) * 5.0, 0.6)
		tween.tween_property(cube, "scale", Vector3.ONE * 0.01, 0.6)
		tween.chain().tween_callback(cube.queue_free)


static func glow(color: Color, strength: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	if strength > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = strength
	return material

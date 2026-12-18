@tool
extends Node3D
## A patch of amber ore. Nibblers dig the lumps, which shrink and slowly grow back.

const GROUND_LAYER := 1

@export var lumps := 9
@export var radius := 6.0
@export var ore_per_lump := 300.0
@export var regrow := 1.5 ## Ore each lump grows back per second.
@export var scatter_path: NodePath


class Lump extends Node3D:
	var amount := 300.0
	var full := 300.0
	var regrow := 1.5

	func _process(delta: float) -> void:
		if Engine.is_editor_hint():
			return
		amount = minf(amount + regrow * delta, full)
		scale = Vector3.ONE * lerpf(0.25, 1.0, amount / full)

	func take(wanted: float) -> float:
		var got := minf(wanted, amount)
		amount -= got
		return got


func _ready() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = int(global_position.x * 13.0 + global_position.z * 7.0)
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color("ffb02e")
	amber.emission_enabled = true
	amber.emission = Color("d97a10")
	amber.emission_energy_multiplier = 0.7
	amber.roughness = 0.25
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color("5a4a3c")
	for i in lumps:
		# A sunflower spiral keeps the lumps evenly spread.
		var angle := i * 2.4
		var spot := Vector3(cos(angle), 0, sin(angle)) * radius * sqrt((i + 0.5) / lumps)
		var lump := Lump.new()
		lump.full = ore_per_lump
		lump.amount = ore_per_lump
		lump.regrow = regrow
		lump.position = _on_ground(spot)
		lump.rotation.y = rng.randf() * TAU
		lump.add_to_group("ore")
		add_child(lump)
		_box(lump, Vector3(1.5, 0.4, 1.4), rock, Vector3(0, 0.1, 0), Vector3.ZERO)
		for j in 4:
			var tall := rng.randf_range(0.6, 1.5)
			var lean := Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * PI, rng.randf_range(-0.35, 0.35))
			var place := Vector3(rng.randf_range(-0.45, 0.45), tall * 0.4, rng.randf_range(-0.45, 0.45))
			_box(lump, Vector3(0.4, tall, 0.4), amber, place, lean)
	if Engine.is_editor_hint():
		preload("res://editor_label.gd").add(self, "Ore field", 4.0)
		return
	var scatter := get_node_or_null(scatter_path)
	if scatter:
		while not scatter.finished:
			await get_tree().process_frame
		scatter.clear_area(global_position, radius)


func _on_ground(spot: Vector3) -> Vector3:
	var above := to_global(spot) + Vector3.UP * 40.0
	var ray := PhysicsRayQueryParameters3D.create(above, above + Vector3.DOWN * 100.0, GROUND_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return spot if hit.is_empty() else to_local(hit.position)


func _box(parent: Node3D, size: Vector3, material: Material, pos: Vector3, turn: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = material
	node.position = pos
	node.rotation = turn
	parent.add_child(node)

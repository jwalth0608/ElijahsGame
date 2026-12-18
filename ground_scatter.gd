@tool
extends Node3D
## Scatters grass tufts and stones on the floor around this node when the game starts.

@export var radius := 85.0
@export var grass_count := 14000
@export var stone_count := 450
@export var ground_material: ShaderMaterial

var grass_material: ShaderMaterial
var patches: Array[Dictionary] = [] ## Small islands that get plants too: "center" and "radius".

const GROUND_LAYER := 1

var finished := false

var _noise: Image
var _layers: Array[MultiMesh] = []


func _ready() -> void:
	var texture: Texture2D = ground_material.get_shader_parameter("noise_tex")
	_noise = texture.get_image()
	while _noise == null: # Godot makes the noise in the background
		await get_tree().process_frame
		_noise = texture.get_image()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for sea in get_tree().get_nodes_in_group("water"):
		for isle in sea.small:
			patches.append({"center": sea.to_global(Vector3(isle.at.x, 0, isle.at.y)), "radius": isle.radius})

	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	grass_material = ShaderMaterial.new()
	grass_material.shader = preload("res://grass.gdshader")
	_scatter(_tuft_mesh(), grass_material, grass_count, true, rng)
	var stone_material := StandardMaterial3D.new()
	stone_material.albedo_color = Color(0.5, 0.48, 0.45)
	stone_material.vertex_color_use_as_albedo = true
	stone_material.roughness = 0.9
	var stone := SphereMesh.new()
	stone.radius = 0.5
	stone.height = 0.8
	stone.radial_segments = 7
	stone.rings = 4
	_scatter(stone, stone_material, stone_count, false, rng)
	_plant_palms(rng)
	finished = true


## Blocky palm trees near the beach of every small island.
func _plant_palms(rng: RandomNumberGenerator) -> void:
	var spots: Array[Transform3D] = []
	for patch in patches:
		for i in 6:
			var angle := TAU * (i + rng.randf() * 0.6) / 6.0
			var away: float = patch.radius * rng.randf_range(0.62, 0.74)
			var from: Vector3 = patch.center + Vector3(cos(angle) * away, 60.0, sin(angle) * away)
			var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0, GROUND_LAYER)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty():
				var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25))
				spots.append(Transform3D(turn, to_local(hit.position)))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.9
	_show_all(_palm_mesh(), material, spots, true, rng)


func _palm_mesh() -> ArrayMesh:
	var boxes := [] # size, middle, turn, color
	for i in 5: # the trunk leans a little more with every block
		boxes.append([Vector3(0.5, 1.0, 0.5), Vector3(0.05 * i * i, 0.5 + i * 0.95, 0), Vector3.ZERO,
				Color("8a6138") if i % 2 else Color("a0744a")])
	var top := Vector3(0.9, 4.9, 0)
	for i in 6:
		var turn := Vector3(0, TAU * i / 6.0, 0)
		var way := Vector3(sin(turn.y), 0, cos(turn.y))
		var green := Color("4f9a3c") if i % 2 else Color("3f8434")
		boxes.append([Vector3(0.7, 0.14, 1.5), top + way * 0.8 + Vector3.UP * 0.1, turn, green])
		boxes.append([Vector3(0.5, 0.14, 1.3), top + way * 1.95 - Vector3.UP * 0.3, turn + Vector3(0.6, 0, 0), green])
	for x in [-0.3, 0.3]:
		boxes.append([Vector3(0.35, 0.35, 0.35), top + Vector3(x, -0.25, 0.25), Vector3.ZERO, Color("6b4426")])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in boxes:
		var box := BoxMesh.new()
		box.size = part[0]
		var shape := box.get_mesh_arrays()
		var place := Transform3D(Basis.from_euler(part[2]), part[1])
		for index in shape[Mesh.ARRAY_INDEX]:
			tool.set_color(part[3])
			tool.set_normal(place.basis * shape[Mesh.ARRAY_NORMAL][index])
			tool.add_vertex(place * shape[Mesh.ARRAY_VERTEX][index])
	return tool.commit()


## Removes plants and stones where something is being built.
func clear_area(center: Vector3, clear_radius: float) -> void:
	for layer in _layers:
		for i in layer.instance_count:
			var spot := layer.get_instance_transform(i)
			var offset := to_global(spot.origin) - center
			if Vector2(offset.x, offset.z).length() < clear_radius:
				layer.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), spot.origin))


func _scatter(mesh: Mesh, material: Material, count: int, on_grass: bool, rng: RandomNumberGenerator) -> void:
	var space := get_world_3d().direct_space_state
	var spots: Array[Transform3D] = []
	var tries: Array[Dictionary] = [] # which area each plant goes to, with the same spread everywhere
	for area in [{"center": global_position, "radius": radius}] + patches:
		for i in int(count * pow(area.radius / radius, 2.0)):
			tries.append(area)
	for area in tries:
		var angle := rng.randf() * TAU
		var distance: float = sqrt(rng.randf()) * area.radius
		var from: Vector3 = area.center + Vector3(cos(angle) * distance, 60.0, sin(angle) * distance)
		var cover := _cover(from.x, from.z)
		if on_grass and cover < 0.47 + rng.randf() * 0.06:
			continue
		if not on_grass and cover > 0.55:
			continue
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0, GROUND_LAYER)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var size := rng.randf_range(0.6, 1.3) if on_grass else 0.2 + pow(rng.randf(), 3.0) * 1.1
		var squash := Vector3(1.0, rng.randf_range(0.7, 1.2), 1.0) if on_grass else Vector3(1.2, 0.7, 0.85)
		var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(squash * size)
		spots.append(Transform3D(turn, to_local(hit.position)))
	_show_all(mesh, material, spots, not on_grass, rng)


func _show_all(mesh: Mesh, material: Material, spots: Array[Transform3D], shadows: bool, rng: RandomNumberGenerator) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = spots.size()
	for i in spots.size():
		multimesh.set_instance_transform(i, spots[i])
		var shade := rng.randf_range(0.7, 1.15)
		multimesh.set_instance_color(i, Color(shade * rng.randf_range(0.95, 1.15), shade, shade * 0.95))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_layers.append(multimesh)


## Same mix as ground.gdshader, so tufts grow on the green patches.
func _cover(x: float, z: float) -> float:
	return _sample(x * 0.004, z * 0.004) * 0.6 + _sample(x * 0.021, z * 0.021) * 0.4


func _sample(u: float, v: float) -> float:
	var px := mini(int(fposmod(u, 1.0) * _noise.get_width()), _noise.get_width() - 1)
	var py := mini(int(fposmod(v, 1.0) * _noise.get_height()), _noise.get_height() - 1)
	return _noise.get_pixel(px, py).r


func _tuft_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 9:
		var angle := TAU * i / 9.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-out.z, 0, out.x) * 0.028
		var root := out * rng.randf_range(0.02, 0.2)
		var tip := root + out * rng.randf_range(0.08, 0.25) + Vector3.UP * rng.randf_range(0.28, 0.55)
		for corner in [[root - side, 0.0], [root + side, 0.0], [tip, 1.0]]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(0.5, corner[1]))
			tool.add_vertex(corner[0])
	return tool.commit()


## Removes plants and stones wherever `inside` (a function given a world position) says so.
func clear_where(inside: Callable) -> void:
	for layer in _layers:
		for i in layer.instance_count:
			var spot := layer.get_instance_transform(i)
			if inside.call(to_global(spot.origin)):
				layer.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), spot.origin))

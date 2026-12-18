extends Node3D
## A blocky bar that floats over its parent and only shows once damaged.

var width := 2.5
var height := 3.0

var _fill: MeshInstance3D
var _material := StandardMaterial3D.new()


func _ready() -> void:
	top_level = true # stays level and facing the camera when the parent turns
	visible = false
	var back_material := StandardMaterial3D.new()
	back_material.albedo_color = Color("15181d")
	back_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_box(Vector3(width + 0.16, 0.36, 0.1), back_material, -0.06)
	_fill = _box(Vector3(width, 0.22, 0.1), _material, 0.02)


func _process(_delta: float) -> void:
	if not visible:
		return
	global_position = get_parent().global_position + Vector3.UP * height
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_transform.basis = camera.global_transform.basis


func show_health(ratio: float) -> void:
	visible = ratio < 1.0
	_fill.scale.x = clampf(ratio, 0.01, 1.0)
	_fill.position.x = -width * (1.0 - _fill.scale.x) / 2.0
	_material.albedo_color = Color("f2504e").lerp(Color("7fe06a"), ratio)


func _box(size: Vector3, material: Material, depth: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = material
	node.position.z = depth
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

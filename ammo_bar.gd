extends Node3D
## A row of little blocks over a person's head, one for each shot left.
## blocky_person.gd calls show_ammo() whenever the number changes.

const LOADED := Color("ffd65a")
const LOADING := Color("8fe3d0")
const EMPTY := Color("3a424b")

var slots := 10
var width := 2.2
var height := 2.55

var _blocks: Array[MeshInstance3D] = []
var _materials := {}


func _ready() -> void:
	top_level = true # stays level and facing the camera when the person turns
	visible = false
	for color in [LOADED, LOADING, EMPTY, Color("15181d")]:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[color] = material
	_box(Vector3(width + 0.14, 0.42, 0.1), Vector3(0, 0, -0.06), Color("15181d"))
	var step := width / slots
	for i in slots:
		_blocks.append(_box(Vector3(step * 0.72, 0.28, 0.1), Vector3((i + 0.5) * step - width / 2.0, 0, 0.02), LOADED))


func _process(_delta: float) -> void:
	if not visible:
		return
	global_position = get_parent().global_position + Vector3.UP * height
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_transform.basis = camera.global_transform.basis


func show_ammo(filled: int, loading: bool) -> void:
	for i in _blocks.size():
		var color := EMPTY
		if i < filled:
			color = LOADING if loading else LOADED
		_blocks[i].material_override = _materials[color]


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = _materials[color]
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

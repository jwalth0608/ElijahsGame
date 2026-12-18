extends Node3D
## Follows the truck with the camera and shows the controls.

@onready var truck = $PangolinTruck
@onready var camera: Camera3D = $Camera3D
@onready var label: Label = $HUD/Label


func _ready() -> void:
	truck.has_driver = true
	truck.unfolded.connect(_show.bind("Bloomworks factory ready  |  F: pack up"))
	truck.packed_up.connect(_show.bind("WASD / arrows: drive  |  F: unfold into factory"))
	truck.blocked.connect(_show.bind("Not enough room here. Drive to open ground, then press F"))
	_show("WASD / arrows: drive  |  F: unfold into factory")


func _process(_delta: float) -> void:
	camera.position = truck.position + Vector3(9, 10, -13)
	camera.look_at(truck.position + Vector3.UP * 1.5)


func _show(text: String) -> void:
	label.text = text

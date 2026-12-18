@tool
extends Node3D
## One small island in the sea. In the Godot editor you can move it, turn it (that
## changes its shape) and change its radius. The Sea (lake.gd) makes the beach and the
## water around it. Put your own things inside it: they move along with the island when
## a map with more bots spreads the islands out. The Sea can show up to 16 small islands.

const OreField := preload("res://ore_field.gd")

@export_range(8.0, 45.0, 0.5) var radius := 20.0 ## How big it is, in metres.
@export var has_ore := true ## Puts some ore on it to dig.

var home := Vector3.ZERO ## Where it was put in the editor.


func _ready() -> void:
	home = position
	preload("res://editor_label.gd").add(self, name, 3.0)
	if has_ore:
		var ore := OreField.new()
		ore.lumps = 5
		ore.radius = 3.5
		ore.position = Vector3(0, 0, -radius * 0.45)
		var sea := get_parent()
		if sea and "scatter_path" in sea and not sea.scatter_path.is_empty():
			ore.scatter_path = sea.get_node(sea.scatter_path).get_path()
		add_child(ore)

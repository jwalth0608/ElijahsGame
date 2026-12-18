extends RefCounted
## A floating name tag, shown only in the Godot editor, so you can tell the map's
## pieces apart there. It is never saved into the scene and never appears in a game.


static func add(node: Node3D, text: String, height := 6.0) -> void:
	if not Engine.is_editor_hint():
		return
	var label := Label3D.new()
	label.text = text
	label.position.y = height
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0015
	label.font_size = 24
	label.outline_size = 8
	label.modulate = Color("fff6d8")
	node.add_child(label)

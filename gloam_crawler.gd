extends "res://cobble_tank.gd"
## A Gloam crawler: a boxy six-legged walker. Drives and fights with the tank's code.

var body := Color("5d3c7d")
var accent := Color("b6f03c")

var _legs: Array[Node3D] = []


func _init() -> void:
	team = "enemy"
	foes = "player"
	shell_color = accent
	max_health = 75.0
	health = max_health
	damage = 12.0
	max_speed = 5.0
	reload_time = 1.6


func _process(_delta: float) -> void:
	for i in _legs.size():
		_legs[i].rotation.x = sin(_rolled * 2.2 + (i % 2) * PI) * 0.45


func _build() -> void:
	var coal := _material(Color("2e2936"))
	var plum := _material(body)
	var bone := _material(Color("a79fb3"))
	var acid := _material(accent, 1.4)

	_mesh(self, Vector3(1.9, 0.8, 3.0), coal, Vector3(0, 1.1, 0))
	_mesh(self, Vector3(1.4, 0.4, 2.2), plum, Vector3(0, 1.6, 0.2))
	_mesh(self, Vector3(1.2, 0.18, 0.1), acid, Vector3(0, 1.15, -1.53))
	for i in 6:
		var side := -1.0 if i < 3 else 1.0
		var leg := Node3D.new()
		leg.position = Vector3(side * 1.1, 1.1, -1.1 + (i % 3) * 1.1)
		add_child(leg)
		_mesh(leg, Vector3(0.5, 0.35, 0.4), bone, Vector3(side * 0.15, 0, 0))
		_mesh(leg, Vector3(0.3, 1.2, 0.35), coal, Vector3(side * 0.35, -0.5, 0))
		_legs.append(leg)

	_turret = Node3D.new()
	_turret.position = Vector3(0, 1.8, 0.3)
	add_child(_turret)
	_mesh(_turret, Vector3(1.0, 0.6, 1.0), plum, Vector3(0, 0.3, 0))
	_mesh(_turret, Vector3(0.3, 0.8, 0.3), bone, Vector3(0, 0.8, 0.4))
	_barrel = Node3D.new()
	_turret.add_child(_barrel)
	_mesh(_barrel, Vector3(0.5, 0.35, 1.2), coal, Vector3(0, 0.3, -1.0))
	_mesh(_barrel, Vector3(0.35, 0.25, 0.1), acid, Vector3(0, 0.3, -1.63))
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.3, -1.8)
	_turret.add_child(_muzzle)
	_marker = Node3D.new() # crawlers are never selected
	_marker.visible = false
	add_child(_marker)

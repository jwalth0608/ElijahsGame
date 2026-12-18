extends StaticBody3D
## One placeable building. Set `kind` to a key of CATALOG before adding it to the scene.

## To add a building: add a line here and a matching function in _build_visual().
signal destroyed

const Team := preload("res://team_style.gd")
const Shell := preload("res://blocky_shell.gd")
const HealthBar := preload("res://health_bar.gd")
const THORN_RANGE := 24.0
const THORN_DAMAGE := 15.0
const THORN_RELOAD := 1.2

static var CATALOG := {
	"sunbloom": {"name": "Sunbloom", "info": "Makes power", "cost": 300, "power": 20, "income": 0, "size": Vector3(5, 5, 5)},
	"refinery": {"name": "Ore Refinery", "info": "Ore into money, has a Nibbler", "cost": 800, "power": -10, "income": 0, "size": Vector3(7, 5, 6)},
	"mill": {"name": "Crystal Mill", "info": "Slow extra money", "cost": 600, "power": -5, "income": 5, "size": Vector3(6, 4, 5)},
	"hall": {"name": "Burrow Barracks", "info": "Trains people", "cost": 500, "power": -5, "income": 0, "size": Vector3(6, 3.5, 6)},
	"thorn": {"name": "Thornguard", "info": "Quick turret", "cost": 400, "power": -5, "income": 0, "size": Vector3(3, 3.5, 3)},
	"urchin": {"name": "Urchin", "info": "Long range, hits groups", "cost": 750, "power": -10, "income": 0, "size": Vector3(4, 3.5, 4)},
	"wall": {"name": "Shell Wall", "info": "Blocks the way", "cost": 50, "power": 0, "income": 0, "size": Vector3(4, 2, 1.5)},
	"silo": {"name": "Nuclear Silo", "info": "Mega nuke, up to 3 silos", "cost": 1000, "power": -100, "income": 0, "size": Vector3(6, 6, 6) * SILO_SCALE},
	"weather": {"name": "Weather Station", "info": "Calls a hail twister", "cost": 2500, "power": -20, "income": 0, "size": Vector3(6, 7, 6)},
	"curtain": {"name": "Iron Curtain", "info": "Your things can't be hurt for 2 min", "cost": 2500, "power": -50, "income": 0, "size": Vector3(6, 7, 6)},
	"teleport": {"name": "Teleport Station", "info": "Sends units anywhere at once", "cost": 2500, "power": -30, "income": 0, "size": Vector3(6, 7, 6)},
}
const BUILDING_LAYER := 2
const SILO_SCALE := 10.0 ## 10 times wider, longer and taller: 1,000 times bigger.
const ROCKET_SIZE := 1.5 ## How big the rocket in a silo is.
const CHARGE_TIME := 90.0 ## Seconds a superweapon needs before each strike.
const NUKE_CHARGE_TIME := 120.0 ## The same for a silo.
const CURTAIN_CHARGE_TIME := 180.0 ## Longer than the curtain lasts, so it cannot be kept up forever.
const SUPERS := ["silo", "weather", "curtain", "teleport"]

var kind := "sunbloom"
## A preview has no collision: used for the placement ghost and the panel pictures.
var preview := false

var _visual: Node3D
var _spinner: Node3D
var _head: Node3D
var _time := 0.0
var charge := 0.0 ## Superweapons: 1 is ready.
var _vane: Node3D
var _lift: Node3D # the rocket inside a silo
var _core: Node3D # the glowing heart of an Iron Curtain or Teleport Station
var _bar: HealthBar
var _reload := 0.0
var health := 200.0
var half_width := 0.0 ## Set for giant buildings, so attackers measure from the edge.
var _see_through := false
var _glass: StandardMaterial3D
var _paints := {}


func _ready() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_build_visual()
	collision_layer = 0 if preview else BUILDING_LAYER
	collision_mask = 0
	if preview:
		return
	var size: Vector3 = CATALOG[kind].size
	add_to_group("player")
	if kind == "silo":
		half_width = size.x / 2.0
	if SUPERS.has(kind):
		add_to_group("super")
	if kind == "hall":
		add_to_group("barracks")
	if kind == "refinery":
		add_to_group("refinery")
	_bar = HealthBar.new()
	_bar.height = size.y + 1.2
	_bar.width = maxf(size.x * 0.6, 2.0)
	add_child(_bar)
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = size.y / 2.0
	add_child(shape)
	_visual.scale = Vector3(1.0, 0.02, 1.0)
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_visual, "scale", Vector3.ONE, 1.2)


func _process(delta: float) -> void:
	_time += delta
	if _spinner:
		_spinner.rotate_object_local(Vector3.RIGHT, delta * 1.5)
	if _vane:
		_vane.rotation.y += delta * (0.6 + charge * 4.0)
	if _core: # pulses, and grows as it charges
		_core.scale = Vector3.ONE * (0.6 + charge * 0.4 + sin(_time * (2.0 + charge * 6.0)) * 0.05)
	if _lift and not preview:
		_lift.position.y = lerpf(-4.6 * ROCKET_SIZE, 0.0, charge)
	if not preview and is_in_group("super"):
		var wait := NUKE_CHARGE_TIME if kind == "silo" else CURTAIN_CHARGE_TIME if kind == "curtain" else CHARGE_TIME
		charge = minf(charge + delta / wait, 1.0)
	if _head:
		_hunt(delta)
	if half_width > 0.0:
		_set_see_through(_in_the_way())


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.2


func take_hit(amount: float) -> void:
	if health <= 0.0 or Time.get_ticks_msec() < int(get_meta("iron_until", 0)): # Iron Curtain
		return
	health -= amount
	_bar.show_health(health / 200.0)
	if amount > 0.0:
		get_tree().call_group("build_panel", "under_attack", "", global_position)
	if health <= 0.0:
		preload("res://sfx.gd").play("crash", global_position)
		remove_from_group("player")
		Shell.burst(get_parent(), global_position + Vector3.UP * 1.5, 26, 3.5, Color("f2704e"))
		destroyed.emit()
		queue_free()


## The Thornguard turns to the nearest enemy in range and fires; otherwise it looks around.
func _hunt(delta: float) -> void:
	_reload -= delta
	var target: Node3D = null
	var lobs := kind == "urchin"
	var nearest := 36.0 if lobs else THORN_RANGE
	if not preview:
		for foe in get_tree().get_nodes_in_group("enemy"):
			var gap := global_position.distance_to(foe.global_position)
			if gap < nearest:
				nearest = gap
				target = foe
	if target == null:
		_head.rotation.y += sin(_time * 0.6) * 0.7 * delta
		return
	var local := to_local(target.global_position)
	var off := wrapf(atan2(local.x, local.z) - _head.rotation.y, -PI, PI)
	_head.rotation.y += clampf(off, -3.0 * delta, 3.0 * delta)
	if _reload <= 0.0 and absf(off) < 0.1:
		_reload = 3.0 if lobs else THORN_RELOAD
		var shell := Shell.new()
		get_parent().add_child(shell)
		if lobs: # no single victim, so the blast hurts everything close to it
			shell.launch(_head.to_global(Vector3(0, 1.6, 1.0)), target.global_position + Vector3.UP * 0.5, 9.0, 35.0, "enemy", Color("f2a04e"))
		else:
			shell.launch(_head.to_global(Vector3(0, 0.05, 2.2)), target.aim_point(), 0.5, THORN_DAMAGE, "enemy", Color("f2a04e"), target)


## True when this giant building is between the camera and the ground you look at.
func _in_the_way() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var size: Vector3 = CATALOG[kind].size
	var box := AABB(Vector3(-size.x / 2.0, -1.0, -size.z / 2.0), size + Vector3.UP)
	var eye := to_local(camera.global_position)
	if box.has_point(eye):
		return true
	var way := to_local(camera.global_position - camera.global_transform.basis.z) - eye
	if way.y > -0.05:
		return false
	var ground := eye + way * (eye.y / -way.y)
	return not box.has_point(ground) and box.intersects_segment(eye, ground) != null


## Turns to glass and back. The build panel also clicks through it while it is glass.
func _set_see_through(on: bool) -> void:
	if on == _see_through:
		return
	_see_through = on
	if _glass == null:
		_glass = _material(Color(0.7, 0.9, 1.0, 0.1))
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for mesh in _visual.find_children("*", "MeshInstance3D", true, false):
			_paints[mesh] = mesh.material_override
	for mesh in _paints:
		mesh.material_override = _glass if on else _paints[mesh]
	if on:
		add_to_group("see_through")
	else:
		remove_from_group("see_through")


## Paints the whole building one see-through color (used while placing).
func tint(material: Material) -> void:
	for mesh in _visual.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material


func _build_visual() -> void:
	var teal := Team.paint()
	var sand := _material(Color("d8b983"))
	var coral := _material(Color("f2704e"), 0.4)
	var dark := _material(Color("2b3038"))
	var violet := _material(Color("a884f0"), 0.15)
	violet.emission_enabled = true
	violet.emission = Color("6a3fd0")
	violet.emission_energy_multiplier = 0.6
	match kind:
		"sunbloom": _sunbloom(teal, sand, coral, dark)
		"refinery": _refinery(teal, sand, coral, dark)
		"mill": _mill(teal, sand, coral, dark, violet)
		"hall": _hall(teal, sand, coral, dark)
		"thorn": _thorn(teal, sand, coral, dark)
		"urchin": _urchin(teal, sand, coral, dark)
		"silo": _silo(teal, sand, dark)
		"weather": _weather(teal, sand, coral, dark)
		"curtain": _curtain(teal, sand, dark)
		"teleport": _teleport(teal, sand, coral, dark)
		"wall": _wall(teal, sand, coral)


func _sunbloom(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	var panel := _material(Color("17375e"), 0.15)
	_mesh(_visual, _cylinder(2.1, 2.4, 0.5, 8), sand, Vector3(0, 0.1, 0))
	_mesh(_visual, _cylinder(0.25, 0.6, 3.2, 8), teal, Vector3(0, 1.8, 0))
	var flower := _group(_visual, Vector3(0, 3.5, 0))
	flower.rotation.x = deg_to_rad(28.0)
	_mesh(flower, _cylinder(0.75, 0.5, 0.35, 12), coral)
	for i in 8:
		var arm := _group(flower)
		arm.rotation.y = TAU * i / 8.0
		var petal := _group(arm, Vector3(0, 0.05, 0.7))
		petal.rotation.x = deg_to_rad(-18.0)
		_mesh(petal, _box(0.9, 0.07, 1.6), dark, Vector3(0, 0, 0.8))
		_mesh(petal, _box(0.78, 0.09, 1.45), panel, Vector3(0, 0.01, 0.8))


func _refinery(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	var amber := _material(Color("ffb02e"), 0.3)
	amber.emission_enabled = true
	amber.emission = Color("d97a10")
	_mesh(_visual, _box(7, 0.5, 6), sand, Vector3(0, 0.1, 0))
	_mesh(_visual, _box(3.4, 2.6, 3.6), teal, Vector3(-1.5, 1.6, -0.9))
	_mesh(_visual, _box(2.6, 0.5, 2.8), coral, Vector3(-1.5, 3.1, -0.9))
	_mesh(_visual, _box(1.9, 0.2, 2.1), amber, Vector3(-1.5, 3.4, -0.9))
	# Two glowing storage drums and a stepped chimney.
	for z in [-1.7, 0.5]:
		_mesh(_visual, _cylinder(0.95, 0.95, 2.6, 8), dark, Vector3(1.9, 1.6, z))
		_mesh(_visual, _cylinder(1.02, 1.02, 0.35, 8), amber, Vector3(1.9, 1.7, z))
		_mesh(_visual, _cylinder(0.5, 1.0, 0.4, 8), coral, Vector3(1.9, 3.1, z))
	_mesh(_visual, _box(0.9, 4.4, 0.9), dark, Vector3(-2.7, 2.4, -2.2))
	_mesh(_visual, _box(1.2, 0.4, 1.2), coral, Vector3(-2.7, 4.6, -2.2))
	# Unloading ramp at the front.
	var ramp := _mesh(_visual, _box(3.0, 0.25, 2.2), dark, Vector3(-1.5, 0.75, 1.9))
	ramp.rotation.x = deg_to_rad(18.0)
	for x in [-3.1, 0.1]:
		_mesh(_visual, _box(0.3, 1.5, 0.3), amber, Vector3(x, 1.0, 2.7))


func _mill(teal: Material, sand: Material, coral: Material, dark: Material, violet: Material) -> void:
	_mesh(_visual, _box(6, 0.5, 5), sand, Vector3(0, 0.1, 0))
	_mesh(_visual, _box(3.4, 2.0, 3.2), teal, Vector3(-0.9, 1.35, -0.3))
	_mesh(_visual, _cylinder(1.5, 0.7, 1.4, 8), dark, Vector3(-0.9, 3.0, -0.3))
	_mesh(_visual, _cylinder(1.6, 1.6, 0.15, 8), coral, Vector3(-0.9, 3.7, -0.3))
	_spinner = _group(_visual, Vector3(1.5, 1.6, -0.3))
	var drum := _mesh(_spinner, _cylinder(1.2, 1.2, 0.7, 10), dark)
	drum.rotation.z = PI / 2.0
	for i in 5:
		var paddle := _mesh(_spinner, _box(0.8, 2.75, 0.18), coral)
		paddle.rotation.x = PI * i / 5.0
	for spot in [Vector3(2.2, 0.7, 1.7), Vector3(1.5, 0.6, 1.9), Vector3(2.5, 0.55, 1.1), Vector3(-0.9, 3.9, -0.3)]:
		var crystal := _mesh(_visual, _cylinder(0.0, 0.32, 1.3, 5), violet, spot)
		crystal.rotation = Vector3(spot.z * 0.15, spot.x, spot.x * -0.12)


func _hall(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	_mesh(_visual, _cylinder(2.9, 3.0, 0.4, 16), dark, Vector3(0, 0.05, 0))
	for i in 4: # overlapping shells, smaller towards the back
		var shell := SphereMesh.new()
		shell.radius = 2.5 - i * 0.28
		shell.height = 2.9 - i * 0.2
		shell.is_hemisphere = true
		_mesh(_visual, shell, teal if i % 2 == 0 else sand, Vector3(0, 0.2, 0.5 - i * 0.55 + 0.2))
	_mesh(_visual, _box(1.9, 1.7, 1.2), sand, Vector3(0, 1.0, 2.3))
	_mesh(_visual, _box(1.3, 1.35, 0.1), dark, Vector3(0, 0.9, 2.92))
	_mesh(_visual, _box(2.1, 0.2, 1.4), coral, Vector3(0, 1.9, 2.3))
	# Flag pole and training posts, so it reads as a barracks.
	_mesh(_visual, _box(0.12, 4.2, 0.12), dark, Vector3(2.3, 2.1, 2.2))
	_mesh(_visual, _box(0.08, 0.8, 1.3), Team.flag_paint(0), Vector3(2.3, 3.7, 2.9))
	_mesh(_visual, _box(0.1, 0.3, 0.6), Team.flag_paint(1), Vector3(2.3, 3.7, 2.9))
	for x in [-2.6, -2.0]:
		_mesh(_visual, _box(0.3, 1.3, 0.3), sand, Vector3(x, 0.65, 2.5))
		_mesh(_visual, _box(0.45, 0.3, 0.45), coral, Vector3(x, 1.4, 2.5))


func _thorn(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	_mesh(_visual, _cylinder(1.2, 1.5, 0.7, 6), sand, Vector3(0, 0.2, 0))
	_mesh(_visual, _cylinder(0.55, 0.95, 1.5, 6), teal, Vector3(0, 1.25, 0))
	_head = _group(_visual, Vector3(0, 2.4, 0))
	var bulb := SphereMesh.new()
	bulb.radius = 0.8
	bulb.height = 1.2
	_mesh(_head, bulb, teal)
	for x in [-0.4, 0.0, 0.4]:
		var spike := _mesh(_head, _cylinder(0.05, 0.2, 1.7, 6), coral, Vector3(x, 0.05, 1.2))
		spike.rotation.x = PI / 2.0
	_mesh(_head, _box(0.2, 0.5, 1.0), dark, Vector3(0, 0.6, -0.2))


func _urchin(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	_mesh(_visual, _cylinder(1.6, 2.0, 0.8, 8), sand, Vector3(0, 0.25, 0))
	_head = _group(_visual, Vector3(0, 1.2, 0))
	var shell := SphereMesh.new()
	shell.radius = 1.3
	shell.height = 2.0
	_mesh(_head, shell, teal)
	for i in 9: # spines around the back and sides
		var angle := PI * 0.3 + i * PI * 1.4 / 8.0
		var spine := _group(_head)
		spine.rotation.y = angle
		var spike := _mesh(spine, _cylinder(0.02, 0.16, 1.1, 5), coral, Vector3(0, 0.45, 1.45))
		spike.rotation.x = deg_to_rad(60.0)
	var tube := _mesh(_head, _cylinder(0.42, 0.5, 1.9, 8), dark, Vector3(0, 0.9, 0.55))
	tube.rotation.x = deg_to_rad(32.0)


func _silo(teal: Material, sand: Material, dark: Material) -> void:
	var gold := _material(Color("ffc94d"), 0.3)
	var cream := _material(Color("f1e4c8"))
	var giant := _group(_visual)
	giant.scale = Vector3.ONE * SILO_SCALE
	_mesh(giant, _box(6, 0.6, 6), dark, Vector3(0, 0.15, 0))
	# A round hatch with a ring of blocks, and two doors that stand open.
	_mesh(giant, _cylinder(1.9, 1.9, 0.12, 16), _material(Color("101418")), Vector3(0, 0.46, 0))
	for i in 10:
		var block := _group(giant)
		block.rotation.y = TAU * i / 10.0
		_mesh(block, _box(1.25, 0.7, 0.6), gold if i % 2 == 0 else dark, Vector3(0, 0.7, 2.1))
	for side in [-1.0, 1.0]:
		var door := _group(giant, Vector3(side * 2.5, 0.9, 0))
		door.rotation.z = -side * deg_to_rad(62.0)
		_mesh(door, _box(2.0, 0.3, 3.6), sand, Vector3(side * 1.0, 0, 0))
		_mesh(door, _box(1.2, 0.34, 0.5), gold, Vector3(side * 1.0, 0, 0))
	for x in [-2.6, 2.6]:
		_mesh(giant, _box(0.5, 1.8, 0.5), teal, Vector3(x, 1.2, -2.6))
	_lift = _group(giant)
	_lift.scale = Vector3.ONE * ROCKET_SIZE
	_mesh(_lift, _cylinder(0.95, 0.95, 2.6, 8), cream, Vector3(0, 1.6, 0))
	_mesh(_lift, _cylinder(1.02, 1.02, 0.35, 8), gold, Vector3(0, 2.5, 0))
	_mesh(_lift, _cylinder(0.35, 0.95, 1.3, 8), teal, Vector3(0, 3.55, 0))


func _weather(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	var ice := _material(Color("dff6ff"), 0.2)
	ice.emission_enabled = true
	ice.emission = Color("7fd4f0")
	_mesh(_visual, _box(6, 0.6, 6), sand, Vector3(0, 0.15, 0))
	_mesh(_visual, _box(3.0, 1.8, 2.4), teal, Vector3(-1.1, 1.3, 1.2))
	_mesh(_visual, _box(3.3, 0.3, 2.7), coral, Vector3(-1.1, 2.3, 1.2))
	_mesh(_visual, _box(0.5, 5.4, 0.5), dark, Vector3(0.6, 3.0, -1.2))
	# Four scoops turning on the mast, under a little cloud of blocks.
	_vane = _group(_visual, Vector3(0.6, 4.6, -1.2))
	for i in 4:
		var arm := _group(_vane)
		arm.rotation.y = i * PI / 2.0
		_mesh(arm, _box(0.14, 0.14, 2.0), dark, Vector3(0, 0, 1.0))
		_mesh(arm, _box(0.7, 0.7, 0.35), coral, Vector3(0, 0, 2.0))
	for puff in [[Vector3(0, 0, 0), 1.5], [Vector3(1.0, -0.15, 0.2), 1.0], [Vector3(-1.0, -0.1, -0.2), 1.1], [Vector3(0.2, 0.2, 0.9), 0.9]]:
		_mesh(_visual, _box(puff[1] * 1.2, puff[1] * 0.7, puff[1]), ice, Vector3(0.6, 6.2, -1.2) + puff[0])


func _curtain(teal: Material, sand: Material, dark: Material) -> void:
	var iron := _material(Color("5a5f68"), 0.5)
	iron.metallic = 0.6
	var red := _material(Color("ff4a3a"), 0.2)
	red.emission_enabled = true
	red.emission = Color("e0201a")
	red.emission_energy_multiplier = 1.6
	_mesh(_visual, _box(6, 0.6, 6), dark, Vector3(0, 0.15, 0))
	_mesh(_visual, _box(4.6, 0.5, 4.6), sand, Vector3(0, 0.6, 0))
	# Two heavy iron towers with a beam across the top.
	for x in [-2.2, 2.2]:
		_mesh(_visual, _box(1.2, 5.6, 1.2), iron, Vector3(x, 3.4, 0))
		_mesh(_visual, _box(1.5, 0.4, 1.5), teal, Vector3(x, 1.2, 0))
		_mesh(_visual, _box(0.5, 0.5, 0.5), red, Vector3(x, 6.5, 0))
	_mesh(_visual, _box(5.6, 0.7, 1.0), iron, Vector3(0, 5.9, 0))
	# A red core between them, inside a turning cage of iron plates.
	_core = _group(_visual, Vector3(0, 3.2, 0))
	_mesh(_core, _box(1.3, 1.3, 1.3), red).rotation = Vector3(0.6, 0.6, 0.0)
	_vane = _group(_visual, Vector3(0, 3.2, 0))
	for i in 6:
		var arm := _group(_vane)
		arm.rotation.y = TAU * i / 6.0
		_mesh(arm, _box(0.8, 2.6, 0.18), iron, Vector3(0, 0, 1.4))
		_mesh(arm, _box(0.25, 2.2, 0.2), red, Vector3(0, 0, 1.5))


func _teleport(teal: Material, sand: Material, coral: Material, dark: Material) -> void:
	var blue := _material(Color("8ff0ff"), 0.1)
	blue.emission_enabled = true
	blue.emission = Color("2fc8f0")
	blue.emission_energy_multiplier = 1.8
	_mesh(_visual, _box(6, 0.6, 6), sand, Vector3(0, 0.15, 0))
	_mesh(_visual, _cylinder(2.6, 2.8, 0.5, 12), dark, Vector3(0, 0.65, 0))
	_mesh(_visual, _cylinder(2.2, 2.2, 0.12, 12), blue, Vector3(0, 0.95, 0))
	# Three posts around a glowing orb, with a ring of blocks circling it.
	for i in 3:
		var post := _group(_visual)
		post.rotation.y = TAU * i / 3.0
		_mesh(post, _box(0.7, 5.2, 0.7), teal, Vector3(0, 2.8, 2.4))
		_mesh(post, _box(0.9, 0.4, 0.9), coral, Vector3(0, 5.5, 2.4))
	_core = _group(_visual, Vector3(0, 3.0, 0))
	var orb := SphereMesh.new()
	orb.radius = 0.9
	orb.height = 1.8
	_mesh(_core, orb, blue)
	_vane = _group(_visual, Vector3(0, 3.0, 0))
	for i in 10:
		var arm := _group(_vane)
		arm.rotation.y = TAU * i / 10.0
		_mesh(arm, _box(0.45, 0.45, 0.45), blue if i % 2 == 0 else coral, Vector3(0, sin(i * 1.3) * 0.6, 1.8))


func _wall(teal: Material, sand: Material, coral: Material) -> void:
	_mesh(_visual, _box(4, 0.6, 1.4), sand, Vector3(0, 0.15, 0))
	for i in 4:
		var plate := _mesh(_visual, _box(1.15, 1.7, 0.35), teal, Vector3(-1.45 + i * 0.97, 1.1, 0))
		plate.rotation.y = deg_to_rad(14.0)
		_mesh(_visual, _box(0.5, 0.18, 0.45), coral, Vector3(-1.45 + i * 0.97, 1.98, 0))


func _group(parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


func _cylinder(top: float, bottom: float, height: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	return mesh


func _material(color: Color, roughness := 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

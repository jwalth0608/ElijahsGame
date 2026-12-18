extends Node3D
## A superweapon strike. "silo" sends the Mega Nuke: one giant rocket with
## one huge blast. "weather" drops a hail twister that roams around the target.
## Both only hurt enemies. "curtain" (Iron Curtain) makes your own units and
## buildings near the target unhurtable for a while. "teleport" moves your units
## from around `from` to around the target in a flash.

const Shell := preload("res://blocky_shell.gd")
const Team := preload("res://team_style.gd")
const Unit := preload("res://cobble_tank.gd")
const CURTAIN_REACH := 14.0
const CURTAIN_TIME := 120.0 ## Two minutes.
const TELEPORT_REACH := 12.0
const TELEPORT_MOST := 15 ## Units it can send at once.
const FLIGHT := 4.0
const BLAST := 24.0 ## How far the explosion reaches.
const ROCKET_SIZE := 8.0
const LAUNCH_SCALE := 2.0 ## It leaves the giant silo this much bigger still.
const DAMAGE := 449.0
const TWISTER_TIME := 12.0
const TWISTER_REACH := 7.0
const TWISTER_DAMAGE := 32.0 # per second

var kind := "silo"

var _from := Vector3.ZERO
var _target := Vector3.ZERO
var _clock := 0.0
var _rocket: Node3D
var _twister: Node3D
var _landed := false


func launch(which: String, from: Vector3, target: Vector3) -> void:
	add_to_group("strike")
	kind = which
	_from = from
	_target = target
	var Sfx := preload("res://sfx.gd")
	match kind:
		"silo":
			Sfx.play("siren", from)
			_rocket = _make_rocket(ROCKET_SIZE)
			_rocket.global_position = from
		"curtain":
			Sfx.play("zap", target)
			_raise_curtain()
		"teleport":
			Sfx.play("zap", target)
			_send_units()
		_:
			Sfx.play("wind", target)
			_make_twister()


func _process(delta: float) -> void:
	_clock += delta
	match kind:
		"silo": _fly()
		"weather": _spin(delta)


# --- Iron Curtain -------------------------------------------------------------

func _raise_curtain() -> void:
	var red := Shell.glow(Color("ff3b2e"), 2.5)
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red.albedo_color.a = 0.35
	var until := Time.get_ticks_msec() + int(CURTAIN_TIME * 1000.0)
	var covered: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("player"):
		var gap: Vector3 = node.global_position - _target
		if node.has_method("take_hit") and Vector2(gap.x, gap.z).length() < CURTAIN_REACH:
			node.set_meta("iron_until", until)
			covered.append(node)
			for mesh in node.find_children("*", "MeshInstance3D", true, false):
				mesh.material_overlay = red
			Shell.burst(self, node.global_position + Vector3.UP, 6, 1.5, Color("ff5a3c"))
	# A red wall of blocks rises around the spot and sinks away again.
	var wall := Node3D.new()
	add_child(wall)
	wall.global_position = _target
	var sheet := Shell.glow(Color("ff3b2e"), 2.0)
	sheet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheet.albedo_color.a = 0.6
	for i in 24:
		var at := Vector3(CURTAIN_REACH, 0, 0).rotated(Vector3.UP, TAU * i / 24.0)
		_box(wall, Vector3(3.4, 6.0 + (i % 3) * 1.5, 0.4), sheet, at + Vector3.UP * 3.0).rotation.y = -TAU * i / 24.0 + PI / 2.0
	wall.scale = Vector3(1, 0.02, 1)
	var tween := create_tween()
	tween.tween_property(wall, "scale", Vector3.ONE, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(sheet, "albedo_color:a", 0.0, 1.5).set_delay(0.8)
	await get_tree().create_timer(CURTAIN_TIME).timeout
	for node in covered:
		if is_instance_valid(node) and Time.get_ticks_msec() >= int(node.get_meta("iron_until", 0)):
			for mesh in node.find_children("*", "MeshInstance3D", true, false):
				mesh.material_overlay = null
	queue_free()


# --- Teleport -----------------------------------------------------------------

## Every unit near `_from` jumps to the same place around the target.
func _send_units() -> void:
	var blue := Color("8ff0ff")
	_flash(_from, TELEPORT_REACH, blue)
	_flash(_target, TELEPORT_REACH, blue)
	var sent := 0
	for node in get_tree().get_nodes_in_group("player"):
		if not node is Unit or node.is_in_group("boat") or sent >= TELEPORT_MOST:
			continue
		var gap: Vector3 = node.global_position - _from
		if Vector2(gap.x, gap.z).length() >= TELEPORT_REACH:
			continue
		sent += 1
		Shell.burst(self, node.global_position + Vector3.UP, 10, 1.6, blue)
		if not Team.guest: # the host moves them; a friend's screen just follows
			node.global_position = _target + Vector3(gap.x, 0.5, gap.z)
			node.velocity = Vector3.ZERO
			node.driving = false
			node._target = null
		Shell.burst(self, _target + Vector3(gap.x, 1.0, gap.z), 10, 1.6, blue)
	await get_tree().create_timer(2.0).timeout
	queue_free()


## A glowing column that shrinks into the ground.
func _flash(at: Vector3, reach: float, tone: Color) -> void:
	var beam := Shell.glow(tone, 3.0)
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.albedo_color.a = 0.5
	var column := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = reach
	tube.bottom_radius = reach
	tube.height = 30.0
	tube.radial_segments = 16
	column.mesh = tube
	column.material_override = beam
	add_child(column)
	column.global_position = at + Vector3.UP * 15.0
	var light := OmniLight3D.new()
	light.light_color = tone
	light.omni_range = reach * 3.0
	light.light_energy = 8.0
	add_child(light)
	light.global_position = at + Vector3.UP * 3.0
	var tween := create_tween().set_parallel()
	tween.tween_property(column, "scale", Vector3(0.05, 1.0, 0.05), 0.9).set_ease(Tween.EASE_IN)
	tween.tween_property(beam, "albedo_color:a", 0.0, 0.9)
	tween.tween_property(light, "light_energy", 0.0, 1.0)


# --- Mega Nuke ----------------------------------------------------------------

func _fly() -> void:
	if _landed:
		return
	var t := minf(_clock / FLIGHT, 1.0)
	var next := _from.lerp(_target, t * t) + Vector3.UP * sin(t * PI) * 45.0
	var way := next - _rocket.global_position
	_rocket.global_position = next
	_rocket.scale = Vector3.ONE * lerpf(LAUNCH_SCALE, 1.0, t)
	if way.length() > 0.01:
		_rocket.basis = Basis(Quaternion(Vector3.UP, way.normalized())).scaled(_rocket.scale)
	if t >= 1.0:
		_landed = true
		_rocket.queue_free()
		_explode()


func _explode() -> void:
	preload("res://sfx.gd").play("boom", _target)
	_blast(_target, BLAST, DAMAGE, 70)
	_shockwave(_target, BLAST)
	await get_tree().create_timer(3.0).timeout
	queue_free()


func _blast(at: Vector3, reach: float, damage: float, cubes: int) -> void:
	_hurt(at, reach, damage)
	Shell.burst(self, at + Vector3.UP, cubes, reach * 0.8, Color("ffb35c"))
	var light := OmniLight3D.new()
	light.light_color = Color("ffc27a")
	light.omni_range = reach * 3.0
	light.light_energy = 12.0
	add_child(light)
	light.global_position = at + Vector3.UP * 3.0
	# A stack of blocks puffs up and fades into a stepped cloud.
	var cloud := Node3D.new()
	add_child(cloud)
	cloud.global_position = at
	var smoke := Shell.glow(Color("cbb9a4"), 0.0)
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 5:
		var wide: float = [0.5, 0.32, 0.36, 0.95, 0.6][i] * reach
		_box(cloud, Vector3(wide, reach * 0.2, wide), smoke, Vector3(0, reach * (0.1 + i * 0.2), 0)).rotation.y = i * 0.4
	cloud.scale = Vector3.ONE * 0.1
	var tween := create_tween().set_parallel()
	tween.tween_property(cloud, "scale", Vector3.ONE, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(cloud, "rotation:y", 0.8, 2.4)
	tween.tween_property(light, "light_energy", 0.0, 1.0)
	tween.tween_property(smoke, "albedo_color:a", 0.0, 1.4).set_delay(1.0)
	tween.tween_callback(light.queue_free).set_delay(1.0)


## A glowing ring that races outwards and stops where the blast ends.
func _shockwave(at: Vector3, reach: float) -> void:
	var wave := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	wave.mesh = torus
	var fire := Shell.glow(Color("ffd08a"), 3.0)
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wave.material_override = fire
	add_child(wave)
	wave.global_position = at + Vector3.UP * 0.6
	wave.scale = Vector3.ONE * 0.1
	var tween := create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(wave, "scale", Vector3.ONE * reach, 0.9)
	tween.tween_property(fire, "albedo_color:a", 0.0, 0.5).set_delay(0.6)
	tween.chain().tween_callback(wave.queue_free)


func _make_rocket(size: float) -> Node3D:
	var rocket := Node3D.new()
	add_child(rocket)
	var paint := Team.paint()
	var cream := Shell.glow(Color("f1e4c8"), 0.0)
	var gold := Shell.glow(Color("ffc94d"), 0.6)
	_box(rocket, Vector3(1.6, 1.5, 1.6) * size, paint, Vector3(0, -0.6, 0) * size)
	_box(rocket, Vector3(1.75, 0.25, 1.75) * size, gold, Vector3(0, 0.25, 0) * size)
	_box(rocket, Vector3(1.3, 0.9, 1.3) * size, cream, Vector3(0, 0.8, 0) * size)
	_box(rocket, Vector3(0.8, 0.6, 0.8) * size, paint, Vector3(0, 1.5, 0) * size)
	_box(rocket, Vector3(0.9, 0.5, 0.9) * size, Shell.glow(Color("ff9d3c"), 3.0), Vector3(0, -1.6, 0) * size)
	return rocket


# --- Hail twister -------------------------------------------------------------

func _make_twister() -> void:
	_twister = Node3D.new()
	add_child(_twister)
	_twister.global_position = _target
	var mist := Shell.glow(Color("9fc4d4"), 0.2)
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color.a = 0.5
	var ice := Shell.glow(Color("dff6ff"), 0.9)
	for i in 9: # rings that widen towards the top
		var ring := Node3D.new()
		ring.position.y = 0.6 + i * 1.5
		_twister.add_child(ring)
		var reach := 1.0 + i * 0.62
		for j in 7:
			var at := Vector3(reach, 0, 0).rotated(Vector3.UP, TAU * j / 7.0)
			_box(ring, Vector3(0.9 + i * 0.12, 0.8, 0.5), ice if j % 3 == 0 else mist, at).rotation.y = -TAU * j / 7.0 + PI / 2.0
	_twister.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_twister, "scale", Vector3.ONE, 1.2)


func _spin(delta: float) -> void:
	if _landed:
		return
	var rings := _twister.get_children()
	for i in rings.size():
		rings[i].rotation.y += delta * (9.0 - i * 0.6)
		rings[i].position.x = sin(_clock * 2.0 + i * 0.5) * i * 0.12
	_twister.global_position = _target + Vector3(sin(_clock * 0.8) * 7.0, 0, sin(_clock * 1.25) * 6.0)
	if _clock > 1.0:
		_hurt(_twister.global_position, TWISTER_REACH, TWISTER_DAMAGE * delta)
	if randf() < delta * 9.0: # hailstones
		var spot := _twister.global_position + Vector3(randf_range(-7, 7), 0.2, randf_range(-7, 7))
		Shell.burst(self, spot, 4, 0.9, Color("dff6ff"))
	if _clock > TWISTER_TIME:
		_landed = true
		var fade := create_tween()
		fade.tween_property(_twister, "scale", Vector3.ONE * 0.02, 1.0)
		fade.tween_interval(1.0)
		fade.tween_callback(queue_free)


# --- Shared -------------------------------------------------------------------

func _hurt(at: Vector3, reach: float, damage: float) -> void:
	if Team.guest:
		return
	for node in get_tree().get_nodes_in_group("enemy"):
		var gap: Vector3 = node.global_position - at
		if Vector2(gap.x, gap.z).length() < reach:
			node.take_hit(damage)


func _box(parent: Node3D, size: Vector3, material: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	node.mesh.size = size
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node

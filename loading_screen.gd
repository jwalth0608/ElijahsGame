extends CanvasLayer
## Covers the game while the map is prepared. The truck unfolds as the bar fills, and
## a dog runs laps around it.

signal finished

const Truck := preload("res://pangolin_truck.gd")
const Dog := preload("res://blocky_dog.gd")
const EnemyBase := preload("res://enemy_base.gd")
const DOG_SPEED := 60.0
const DOG_PATH := Vector2(6.3, 4.6) ## Half the width and depth of its lap.
const STEPS := ["Shaping the ground", "Waking the bots", "Planting grass", "Filling the sea"]
const TIPS := [
	"Build a Sunbloom first. Most buildings need power.",
	"An Ore Refinery comes with a Nibbler that digs for you.",
	"Press F to turn your truck into a factory.",
	"Press E next to your truck to hop on and drive it.",
	"Click You: Commander to play as a Builder with no character.",
	"Once the factory is open, press B to build a boat.",
	"Sail a boat to a small island, then you can build there.",
	"Pick a small island in the menu to start somewhere safe from tanks.",
	"Right click a card to stop building it.",
	"An Otter Ferry carries your units and your packed truck to other islands.",
	"A Lily Raft is a floating base: build a building on it and sail it anywhere.",
	"Pick where your allies start in the menu: next to you, or on an island.",
	"Click the mini map in the corner to look somewhere else.",
	"In the menu you can make some bots your allies. They fight on your side.",
	"Walrus boats can hit the enemy base from the sea.",
	"Thornguards shoot at anything that comes close.",
	"Press M to change how the bot plays.",
]

@export var scatter_path: NodePath
@export var sea_path: NodePath
@export var shortest_time := 3.0 ## Seconds, so there is time to read a tip.
@export var tip_time := 3.0

var _shown := 0.0
var _closing := false
var _tip := 0
var _tip_clock := 0.0
var _screen: Control
var _truck: Node3D
var _dog: Dog
var _dog_angle := -1.3 # where it is on its lap
var _bar: ProgressBar
var _step: Label
var _tip_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # the menu pauses the game behind this
	layer = 20
	_tip = randi() % TIPS.size()
	_build_ui()
	_truck.set_physics_process(false) # only works once it is on the stage; keeps it from falling


func _process(delta: float) -> void:
	if _closing:
		return
	var done := _steps_done()
	# Follows the real loading steps, smoothed so the bar never jumps.
	_shown = move_toward(_shown, done.size() / 4.0, minf(delta, 0.05) / shortest_time)
	_bar.value = _shown
	_truck.unfold = _shown
	_truck.rotation.y += delta * 0.5
	_run_dog(delta)
	_step.text = "%s  %d%%" % [STEPS[mini(int(_shown * STEPS.size()), STEPS.size() - 1)], roundi(_shown * 100.0)]
	_tip_clock += delta
	if _tip_clock > tip_time:
		_tip_clock = 0.0
		_tip = (_tip + 1) % TIPS.size()
		_tip_label.text = "Tip: " + TIPS[_tip]
	if _shown >= 1.0:
		_close()


func _run_dog(delta: float) -> void:
	var along := Vector3(DOG_PATH.x * cos(_dog_angle), 0, -DOG_PATH.y * sin(_dog_angle))
	_dog_angle += DOG_SPEED * delta / along.length()
	_dog.position = Vector3(DOG_PATH.x * sin(_dog_angle), 0, DOG_PATH.y * cos(_dog_angle))
	_dog.rotation.y = atan2(-along.x, -along.z)
	_dog.speed = DOG_SPEED # moves its legs


func _steps_done() -> Array[String]:
	var scatter := get_node(scatter_path)
	var done: Array[String] = []
	if scatter._noise != null:
		done.append("ground")
	if EnemyBase.all_ready(get_tree()):
		done.append("base")
	if scatter.finished:
		done.append("grass")
	if get_node(sea_path).finished:
		done.append("sea")
	return done




func _close() -> void:
	_closing = true
	var fade := create_tween()
	fade.tween_interval(0.3)
	fade.tween_property(_screen, "modulate:a", 0.0, 0.5)
	await fade.finished
	finished.emit()
	queue_free()


func _build_ui() -> void:
	_screen = ColorRect.new()
	_screen.color = Color("12303a")
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_screen)

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	_screen.add_child(column)
	_label(column, "BLOOMTIDE", 56, Color("f2a07e"))
	column.add_child(_make_stage())

	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(520, 22)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.add_theme_stylebox_override("background", _style(Color("0b1d24"), Color("1f7a78")))
	_bar.add_theme_stylebox_override("fill", _style(Color("f2704e"), Color("f2a07e")))
	column.add_child(_bar)
	_step = _label(column, "", 16, Color("8fe3d0"))
	_tip_label = _label(column, "Tip: " + TIPS[_tip], 18, Color("f3e3c3"))


## A small 3D stage with the real truck model on it.
func _make_stage() -> Control:
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(520, 330)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stage := SubViewport.new()
	stage.size = Vector2i(520, 330)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.handle_input_locally = false
	holder.add_child(stage)

	_truck = Truck.new()
	_truck.player_controlled = false
	stage.add_child(_truck)
	_truck.rotation.y = 2.4
	_dog = Dog.new()
	_dog.preview = true
	_dog.scale = Vector3.ONE * 1.4
	stage.add_child(_dog)
	_run_dog(0.0)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var air := Environment.new()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.7, 0.85, 0.95)
	air.ambient_light_energy = 0.7
	var camera := Camera3D.new()
	camera.environment = air
	camera.fov = 40.0
	camera.position = Vector3(0, 8.6, 14.2)
	stage.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0, 2.0, 0))
	camera.current = true
	return holder


func _label(parent: Node, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style

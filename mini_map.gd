extends Control
## The mini map in the bottom left corner: the islands, and everyone on them in their own
## color, with a color key underneath. Squares are buildings, dots are units, and the
## white box is what you are looking at. Click or drag on the map to look somewhere else.
## Red rings show where something of yours or an ally's is being attacked.
## build_panel.gd adds it.

const Team := preload("res://team_style.gd")
const Camera := preload("res://overhead_camera.gd")
const MAP := 190.0 ## Width and height of the map, in pixels.
const EDGE := 8.0
const LINE := 17.0 ## Height of one line of the color key.
const WATER := Color("1d5468")
const SAND := Color("cdb47c")
const GRASS := Color("6b8a43")
const ORE := Color("ffb02e")
const NOBODY := Color("e0443a") ## For anything whose owner cannot be found.
const PING_TIME := 3.0

var _pings: Array = [] # [where, when]
var _wait := 0.0
var _center := Vector3.ZERO
var _scale := 1.0
var _lines := 1


func _ready() -> void:
	add_to_group("mini_map")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fit()


## Keeps it in the corner, tall enough for every line of the key.
func _fit() -> void:
	var tall := EDGE * 2.0 + MAP + 6.0 + _lines * LINE
	offset_left = 14.0
	offset_right = 14.0 + MAP + EDGE * 2.0
	offset_bottom = -14.0
	offset_top = -14.0 - tall


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.15
		queue_redraw()


## Marks a spot that is under attack.
func ping(where: Vector3) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for old in _pings:
		if now - old[1] < 1.5 and old[0].distance_to(where) < 15.0:
			return
	_pings.append([where, now])


func _gui_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var drag: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
	if not (click or drag):
		return
	accept_event()
	var box := _box()
	var camera := get_viewport().get_camera_3d()
	if box.has_point(event.position) and camera and camera.has_method("look_at_spot"):
		var off: Vector2 = (event.position - box.get_center()) / _scale
		camera.look_at_spot(_center + _right() * off.x - _ahead() * off.y)


func _box() -> Rect2:
	return Rect2(EDGE, EDGE, MAP, MAP)


## Turned like the camera, so up on the map is up on the screen.
func _right() -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, Camera.YAW)


func _ahead() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, Camera.YAW)


func _to_map(point: Vector3) -> Vector2:
	var away := point - _center
	var spot := _box().get_center() + Vector2(away.dot(_right()), -away.dot(_ahead())) * _scale
	return spot.clamp(_box().position, _box().end)


func _draw() -> void:
	var key := _key()
	if key.size() != _lines:
		_lines = key.size()
		_fit()
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b232be8"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("1f7a78"), false, 2.0)
	draw_rect(_box(), WATER)
	var sea := get_tree().get_first_node_in_group("water")
	if sea:
		_center = sea.global_position
		_scale = MAP / (2.0 * maxf(sea.half_size.x, sea.half_size.y) * sea.sea_limit)
		_draw_land(sea)
	for lump in get_tree().get_nodes_in_group("ore"):
		draw_rect(Rect2(_to_map(lump.global_position) - Vector2.ONE, Vector2.ONE * 2.0), ORE)
	_draw_everyone()
	_draw_pings()
	var camera := get_viewport().get_camera_3d()
	if camera and "_focus" in camera:
		var half := Vector2(camera._zoom * 0.9, camera._zoom * 0.6) * _scale
		var middle := _to_map(camera._focus)
		draw_rect(Rect2(middle - half, half * 2.0).intersection(_box()), Color(1, 1, 1, 0.8), false, 1.0)
	_draw_key(key)


func _draw_land(sea: Node3D) -> void:
	var shapes := [[], []] # beach, then grass a little further in
	for i in 64:
		var angle := TAU * i / 64.0
		shapes[0].append(_to_map(sea.to_global(sea._spot(angle, 0.0))))
		shapes[1].append(_to_map(sea.to_global(sea._spot(angle, -0.08))))
	draw_colored_polygon(PackedVector2Array(shapes[0]), SAND)
	draw_colored_polygon(PackedVector2Array(shapes[1]), GRASS)
	for isle in sea.small:
		var beach := PackedVector2Array()
		var grass := PackedVector2Array()
		for i in 24:
			var angle := TAU * i / 24.0
			beach.append(_to_map(sea.to_global(sea._small_spot(isle, angle, 0.0))))
			grass.append(_to_map(sea.to_global(sea._small_spot(isle, angle, -4.0))))
		draw_colored_polygon(beach, SAND)
		draw_colored_polygon(grass, GRASS)


## Every building and unit, in the color of whoever owns it.
func _draw_everyone() -> void:
	var bases := get_tree().get_nodes_in_group("bots")
	var owners := {} # a bot's units, by instance id
	var by_name := {}
	for base in bases:
		by_name[base.bot_name] = base
		for unit in base._crawlers:
			if is_instance_valid(unit):
				owners[unit.get_instance_id()] = base
	var you: Color = Team.COLORS.get(Team.color, Color.WHITE)
	for group in ["player", "enemy"]:
		for node in get_tree().get_nodes_in_group(group):
			if not node is Node3D or not node.is_inside_tree():
				continue
			var color := you
			if node.has_meta("ally") or group == "enemy":
				var base = by_name.get(node.get_meta("ally"), null) if node.has_meta("ally") else owners.get(node.get_instance_id(), null)
				if base == null and node.get_parent().is_in_group("bots"):
					base = node.get_parent()
				color = base.accent if base else NOBODY
			var spot := _to_map(node.global_position)
			if node is StaticBody3D: # a building
				draw_rect(Rect2(spot - Vector2(2.5, 2.5), Vector2(5, 5)), color)
			elif node.is_in_group("commander"):
				draw_circle(spot, 3.6, Color.WHITE)
				draw_circle(spot, 2.6, color)
			else:
				draw_circle(spot, 2.0, color)
	var truck: Node3D = get_parent()._truck if "_truck" in get_parent() else null
	if is_instance_valid(truck):
		var spot := _to_map(truck.global_position)
		draw_rect(Rect2(spot - Vector2(4.5, 4.5), Vector2(9, 9)), Color.WHITE)
		draw_rect(Rect2(spot - Vector2(3.5, 3.5), Vector2(7, 7)), you)


func _draw_pings() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_pings = _pings.filter(func(ping): return now - ping[1] < PING_TIME)
	for ping in _pings:
		var age: float = now - ping[1]
		var spot := _to_map(ping[0])
		for ring in 2: # two rings growing outwards
			var grow := fposmod(age * 1.6 + ring * 0.5, 1.0)
			draw_arc(spot, 3.0 + grow * 11.0, 0.0, TAU, 20, Color(1.0, 0.25, 0.2, (1.0 - grow) * (1.0 - age / PING_TIME)), 2.0)


## Who is who: [text, color] for you and every bot.
func _key() -> Array:
	var lines := [["You (%s)" % Team.country, Team.COLORS.get(Team.color, Color.WHITE)]]
	for base in get_tree().get_nodes_in_group("bots"):
		var text: String = base.bot_name + (" - your ally" if base.ally else " - enemy")
		if base.over:
			lines.append([base.bot_name + " - beaten", Color(0.5, 0.5, 0.5)])
		else:
			lines.append([text, base.accent])
	return lines


func _draw_key(lines: Array) -> void:
	var font := ThemeDB.fallback_font
	var top := EDGE + MAP + 6.0
	for i in lines.size():
		var y := top + i * LINE
		draw_rect(Rect2(EDGE, y + 2.0, 12, 12), lines[i][1])
		draw_rect(Rect2(EDGE, y + 2.0, 12, 12), Color(0, 0, 0, 0.6), false, 1.0)
		draw_string(font, Vector2(EDGE + 18.0, y + 13.0), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, MAP - 18.0, 13, Color("f3e3c3"))
